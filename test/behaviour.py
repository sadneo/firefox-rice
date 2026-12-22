"""Drive the VM test's LibreWolf over Marionette and assert how the rice behaves.

Usage: behaviour.py <step> <settings.json>   (run by nix/vm-test.nix)
"""

import json
import sys
import time

from states import Marionette

SIDEBERY = "{3c078156-979c-498b-8990-85f7987dd929}"


def check(label, actual, expected):
    if actual != expected:
        sys.exit(f"FAIL {label}: got {actual!r}, expected {expected!r}")
    print(f"ok   {label}")


def eventually(label, get, expected, timeout=60):
    deadline = time.monotonic() + timeout
    while (actual := get()) != expected and time.monotonic() < deadline:
        time.sleep(0.5)
    check(label, actual, expected)


def width(m, selector):
    return m.js(f"return document.querySelector({json.dumps(selector)}).getBoundingClientRect().width")


def wait_addons(m, settings):
    ids = [SIDEBERY, settings["prefs"]["look"]["extensions.activeThemeID"]["value"]]
    eventually(
        "Sidebery and the theme are installed",
        lambda: m.js(f"""
          const {{AddonManager}} = ChromeUtils.importESModule("resource://gre/modules/AddonManager.sys.mjs");
          return (await AddonManager.getAddonsByIDs({json.dumps(ids)})).every(Boolean)"""),
        True,
    )
    time.sleep(5)  # the add-on database is saved with a delay


def idle(m, settings):
    for group in settings["prefs"].values():
        for name, pref in group.items():
            value = m.js(f"""
              const name = {json.dumps(name)}, p = Services.prefs;
              return {{[p.PREF_BOOL]: () => p.getBoolPref(name), [p.PREF_INT]: () => p.getIntPref(name),
                       [p.PREF_STRING]: () => p.getStringPref(name)}}[p.getPrefType(name)]?.() ?? null""")
            check(f"{name} = {value!r}", value, pref["value"])
            locked = m.js(f"return Services.prefs.prefIsLocked({json.dumps(name)})")
            check(f"{name} locked: {locked}", locked, pref["mode"] == "locked")

    check("policy still applies", m.js(
        "return [Services.prefs.getIntPref('network.proxy.type'), Services.prefs.prefIsLocked('network.proxy.type')]"
    ), [5, True])
    check("Home Manager setting still applies", m.js(
        "return Services.prefs.getBoolPref('browser.download.useDownloadDir')"), False)

    theme = settings["prefs"]["look"]["extensions.activeThemeID"]["value"]
    check("active theme", m.js("""
      const {AddonManager} = ChromeUtils.importESModule("resource://gre/modules/AddonManager.sys.mjs");
      return (await AddonManager.getAddonsByTypes(["theme"])).filter(a => a.isActive).map(a => a.id)"""), [theme])

    wanted = settings["shortcuts"][SIDEBERY]["keys"]
    eventually("Sidebery shortcuts", lambda: m.js(f"""
      const ext = WebExtensionPolicy.getByID({json.dumps(SIDEBERY)})?.extension;
      if (!ext?.shortcuts) return null;
      const all = Object.fromEntries((await ext.shortcuts.allCommands()).map(c => [c.name, c.shortcut || ""]));
      return Object.fromEntries({json.dumps(list(wanted))}.map(name => [name, all[name] ?? null]))"""), wanted)

    for key in settings["keys"]:
        check(f"{key} cleared", m.js(f"""
          const el = document.getElementById({json.dumps(key)});
          return !!el && !(el.getAttribute("key") || el.getAttribute("keycode"))"""), True)

    check("tab strip hidden", m.js("""
      const strip = document.getElementById("TabsToolbar");
      return getComputedStyle(strip).visibility == "collapse" && strip.getBoundingClientRect().height == 0"""), True)
    eventually("Back hidden without history", lambda: width(m, "#back-button"), 0)
    eventually("Forward hidden without history", lambda: width(m, "#forward-button"), 0)
    command = "_3c078156-979c-498b-8990-85f7987dd929_-sidebar-action"
    m.js(f"await SidebarController.show({json.dumps(command)})")
    eventually("Sidebery opens in the sidebar", lambda: m.js("""
      const box = document.getElementById("sidebar-box");
      return [SidebarController.isOpen, SidebarController.currentID, box.getBoundingClientRect().width > 0]"""),
      [True, command, True])
    time.sleep(5)  # let Sidebery draw for the screenshot


def history(m, _settings):
    m.js("""
      gBrowser.selectedBrowser.loadURI(Services.io.newURI("about:mozilla"),
        {triggeringPrincipal: Services.scriptSecurityManager.getSystemPrincipal()});""")
    eventually("Back appears once there is history", lambda: width(m, "#back-button") > 0, True)
    check("Forward still hidden", width(m, "#forward-button"), 0)


def quit_browser(m, _settings):
    m.command("Marionette:Quit", {"flags": ["eAttemptQuit"]})


STEPS = {"wait-addons": wait_addons, "idle": idle, "history": history, "quit": quit_browser}


def main():
    step, settings = sys.argv[1:]
    with open(settings) as stream:
        settings = json.load(stream)
    m = Marionette(2828)
    m.command("WebDriver:NewSession", {"capabilities": {}})
    m.command("Marionette:SetContext", {"value": "chrome"})
    STEPS[step](m, settings)
    if step != "quit":
        m.command("WebDriver:DeleteSession")


main()
