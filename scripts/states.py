#!/usr/bin/env python3
"""Put the browser into each UI state the rice changes (hovers, focus, menus,
panels, find bar...) and save a cropped screenshot of each.

Run by scripts/shoot.sh as RICE_DRIVER (see scripts/reference.sh): it talks to
the test window over Marionette in chrome context and captures with grim, so
popups are included. Hover is forced with InspectorUtils pseudo-class locks on
the element and its ancestors, so the real pointer is never moved.

Env (set by shoot.sh): RICE_MARIONETTE_PORT, RICE_WINDOW ("x,y wxh" on screen),
RICE_OUT (the idle capture, retaken here without Marionette's striped URL
bar; state images go next to it as <name>.png).
Optional: RICE_STATES="name,name" to capture only some states.
"""
import json
import os
import socket
import subprocess
import sys
import time


class Marionette:
    """Minimal Marionette client: length-prefixed JSON over TCP."""

    def __init__(self, port):
        for _ in range(150):
            try:
                self.sock = socket.create_connection(("127.0.0.1", port))
                break
            except OSError:
                time.sleep(0.2)
        else:
            sys.exit(f"states: no Marionette on port {port}")
        self.buf = b""
        self.msg_id = 0
        self._recv()  # greeting

    def _recv(self):
        while b":" not in self.buf:
            self.buf += self.sock.recv(65536)
        size, rest = self.buf.split(b":", 1)
        size = int(size)
        while len(rest) < size:
            rest += self.sock.recv(65536)
        self.buf = rest[size:]
        return json.loads(rest[:size])

    def command(self, name, params=None):
        self.msg_id += 1
        data = json.dumps([0, self.msg_id, name, params or {}]).encode()
        self.sock.sendall(str(len(data)).encode() + b":" + data)
        _, _, error, result = self._recv()
        if error:
            raise RuntimeError(f"{name}: {error.get('message', error)}")
        return result

    def js(self, body):
        """Run an async function body in the browser window; return its value."""
        script = f"return (async () => {{ {body} }})();"
        return self.command("WebDriver:ExecuteScript", {"script": script, "args": []})["value"]


# Helpers defined once in the browser window.
PRELUDE = r"""
window.rice = {
  locked: [],
  // Force :hover on an element and its ancestors, as a real pointer would.
  hover(selector) {
    for (let el = document.querySelector(selector); el; el = el.parentElement) {
      InspectorUtils.addPseudoClassLock(el, ":hover");
      this.locked.push(el);
    }
  },
  unhover() {
    for (const el of this.locked) InspectorUtils.removePseudoClassLock(el, ":hover");
    this.locked = [];
  },
  // Union of the elements' boxes in window CSS px, padded. Popups report
  // window-relative boxes too, so panels and menus crop the same way.
  rect(els, pad = 0) {
    const boxes = els.filter(Boolean).map(e => e.getBoundingClientRect()).filter(b => b.width && b.height);
    if (!boxes.length) return null;
    const x1 = Math.min(...boxes.map(b => b.left)) - pad, y1 = Math.min(...boxes.map(b => b.top)) - pad;
    const x2 = Math.max(...boxes.map(b => b.right)) + pad, y2 = Math.max(...boxes.map(b => b.bottom)) + pad;
    return [x1, y1, x2 - x1, y2 - y1];
  },
  $(selector) { return document.querySelector(selector); },
  async closeAll() {
    this.unhover();
    for (const p of document.querySelectorAll("panel, menupopup")) {
      if (p.state == "open" || p.state == "showing") p.hidePopup();
    }
    gURLBar.view.close();
    gURLBar.handleRevert();
    gURLBar.blur();
    gBrowser.getCachedFindBar()?.close(true);
    setToolbarVisibility(document.getElementById("PersonalToolbar"), false, false);
    gBrowser.selectedBrowser.focus();
  },
};
// Marionette marks the window as remote-controlled (striped URL bar, robot icon).
document.documentElement.removeAttribute("remotecontrol");
"""

# (name, what it shows, setup JS, crop JS returning [x, y, w, h] in window px).
# Order matters: states that navigate or bookmark the test page run last.
STATES = [
    ("navbar", "Nav bar at rest: no Back/Forward, extensions collapsed, soft URL bar fill.",
     "", "return rice.rect([rice.$('#nav-bar')])"),
    ("urlbar-hover", "URL bar hovered: stronger fill, page actions (star, reader...) shown.",
     "rice.hover('#urlbar')", "return rice.rect([rice.$('#urlbar-container')], 6)"),
    ("urlbar-focused", "URL bar focused.",
     "gURLBar.focus()", "return rice.rect([rice.$('#urlbar-container')], 6)"),
    ("urlbar-dropdown", "URL bar dropdown: no 'This time, search with' row.",
     "gURLBar.focus(); gURLBar.search('rice'); await new Promise(r => setTimeout(r, 800));",
     "return rice.rect([rice.$('#urlbar'), rice.$('.urlbarView')], 8)"),
    ("navbar-end-hover", "Right end of the nav bar hovered: pinned extensions and the Extensions button revealed (grayscale).",
     "rice.hover('#PanelUI-menu-button')",
     "const nb = rice.$('#nav-bar').getBoundingClientRect(); const r = rice.rect([rice.$('#urlbar-container')]);"
     "return [r[0] + r[2] - 40, nb.top, nb.right - (r[0] + r[2] - 40), nb.height]"),
    ("extensions-panel", "Extensions panel (pinned extensions live in the nav bar, so it lists none here): no border.",
     "await gUnifiedExtensions.togglePanel(); await new Promise(r => setTimeout(r, 800));",
     "return rice.rect([rice.$('#unified-extensions-panel'), rice.$('#unified-extensions-button')], 8)"),
    ("app-menu", "☰ menu: borderless panel, ☰ button off the window edge.",
     "PanelUI.show(); await new Promise(r => setTimeout(r, 800));",
     "return rice.rect([rice.$('#appMenu-popup'), rice.$('#PanelUI-menu-button')], 8)"),
    ("context-menu", "A popup menu (toolbar context menu): no border.",
     "rice.$('#toolbar-context-menu').openPopup(rice.$('#urlbar-container'), 'after_start'); await new Promise(r => setTimeout(r, 800));",
     "return rice.rect([rice.$('#toolbar-context-menu'), rice.$('#urlbar-container')], 8)"),
    ("findbar", "Find bar: borderless field with the match count inside, icon toggles.",
     """
     const fb = await gBrowser.getFindBar(); fb.open(); fb._findField.value = 'userChrome';
     fb._find(); await new Promise(r => setTimeout(r, 800));
     """,
     "return rice.rect([gBrowser.getCachedFindBar()], 4)"),
    ("sidebar-splitter-hover", "Sidebar/page splitter hovered: the revamp highlight on a single hairline.",
     "rice.hover('#sidebar-splitter')",
     "const s = rice.$('#sidebar-splitter').getBoundingClientRect(); return [s.left - 80, s.top, s.width + 160, 160]"),
    ("bookmarks-toolbar", "Bookmarks toolbar (off in the real profile): rounded top corners, compact buttons.",
     """
     const tb = PlacesUtils.bookmarks.toolbarGuid;
     for (const [title, url] of [['Rice', 'about:logo'], ['Flexoki', 'about:license'], ['Sidebery', 'about:credits']])
       await PlacesUtils.bookmarks.insert({parentGuid: tb, title, url});
     setToolbarVisibility(rice.$('#PersonalToolbar'), true, false);
     await new Promise(r => setTimeout(r, 800));
     """,
     "return rice.rect([rice.$('#nav-bar'), rice.$('#PersonalToolbar')])"),
    ("navbar-back-forward", "Back and Forward slide in once there is history.",
     """
     const b = gBrowser.selectedBrowser;
     const go = async url => { b.loadURI(Services.io.newURI(url), {triggeringPrincipal: Services.scriptSecurityManager.getSystemPrincipal()});
                               await new Promise(r => setTimeout(r, 800)); };
     await go('about:robots'); await go('about:mozilla');
     gBrowser.goBack(); await new Promise(r => setTimeout(r, 800));
     """,
     "return rice.rect([rice.$('#nav-bar')])"),
    ("bookmark-panel", "Bookmark star panel: the page actions stay shown while it is open.",
     "gBrowser.goBack(); await new Promise(r => setTimeout(r, 800));"
     "rice.$('#star-button-box').click(); await new Promise(r => setTimeout(r, 1200));",
     "return rice.rect([rice.$('#editBookmarkPanel'), rice.$('#urlbar-container')], 8)"),
]


def main():
    port = int(os.environ["RICE_MARIONETTE_PORT"])
    pos, size = os.environ["RICE_WINDOW"].split()
    win_x, win_y = map(int, pos.split(","))
    win_w, win_h = map(int, size.split("x"))
    out_dir = os.path.dirname(os.path.abspath(os.environ["RICE_OUT"]))
    only = set(filter(None, os.environ.get("RICE_STATES", "").split(",")))

    m = Marionette(port)
    m.command("WebDriver:NewSession", {"capabilities": {}})
    m.command("Marionette:SetContext", {"value": "chrome"})
    m.js(PRELUDE)
    # Retake the idle window now that the remote-control styling is gone.
    time.sleep(0.5)
    subprocess.run(["grim", "-g", os.environ["RICE_WINDOW"], os.environ["RICE_OUT"]], check=True)
    index = []
    for name, about, setup, crop in STATES:
        if only and name not in only:
            continue
        m.js("await rice.closeAll()")
        time.sleep(0.3)
        m.js(setup)
        time.sleep(1.2)  # reveal delays and transitions (--rice-reveal-delay)
        rect = m.js(crop)
        if not rect:
            print(f"states: {name}: nothing to crop", file=sys.stderr)
            continue
        x, y, w, h = (round(v) for v in rect)
        x, y = max(x, 0), max(y, 0)
        w, h = min(w, win_w - x), min(h, win_h - y)
        path = os.path.join(out_dir, f"{name}.png")
        subprocess.run(["grim", "-g", f"{win_x + x},{win_y + y} {w}x{h}", path], check=True)
        print(path)
        index.append((name, about))
    m.js("await rice.closeAll()")
    write_index(out_dir, os.path.basename(os.environ["RICE_OUT"]), index)


def write_index(out_dir, idle, index):
    """README.md listing every image with what it shows."""
    version = subprocess.run(["librewolf", "--version"], capture_output=True, text=True).stdout.strip()
    lines = [
        "# UI reference",
        "",
        f"The rice in every state it changes. {version}, test profile with",
        "`config/settings.json` applied and no real session. Regenerate with",
        "`scripts/reference.sh`.",
        "",
        "## Window at rest",
        "",
        f"![window at rest]({idle})",
        "",
    ]
    for name, about in index:
        lines += [f"## {name}", "", about, "", f"![{name}]({name}.png)", ""]
    with open(os.path.join(out_dir, "README.md"), "w") as f:
        f.write("\n".join(lines))


if __name__ == "__main__":
    main()
