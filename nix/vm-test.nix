# Boots a Home Manager user with the rice, sideloads Sidebery and the theme,
# migrates the profile and checks how LibreWolf behaves. Not under `checks`:
# it is slow and needs KVM. The output holds screenshots for review; pixels
# are never compared.
{ pkgs, home-manager, homeModule }:
let
  inherit (pkgs) lib;
  profile = "/home/alice/.librewolf/scratch.default";

  extensions = map (line: lib.splitString " " line) (
    builtins.filter (line: line != "" && !lib.hasPrefix "#" line) (
      lib.splitString "\n" (builtins.readFile ../test/extensions.txt)
    )
  );
  # Sideloaded add-ons start disabled unless these prefs say otherwise.
  userJs = pkgs.writeText "user.js" ''
    user_pref("extensions.autoDisableScopes", 0);
    user_pref("extensions.enabledScopes", 15);
    user_pref("extensions.startupScanScopes", 15);
    user_pref("browser.shell.checkDefaultBrowser", false);
    user_pref("browser.aboutwelcome.enabled", false);
  '';
  xpis = pkgs.linkFarm "rice-test-extensions" (
    map (e: {
      name = "${builtins.elemAt e 0}.xpi";
      path = pkgs.fetchurl {
        name = "extension.xpi";
        url = builtins.elemAt e 1;
        hash = builtins.elemAt e 2;
      };
    }) extensions
  );
in
pkgs.testers.runNixOSTest {
  name = "firefox-rice";

  nodes.machine = {
    imports = [
      "${pkgs.path}/nixos/tests/common/user-account.nix"
      "${pkgs.path}/nixos/tests/common/x11.nix"
      home-manager.nixosModules.home-manager
    ];
    virtualisation = {
      memorySize = 4096;
      cores = 4;
      resolution = {
        x = 1920;
        y = 1080;
      };
    };
    test-support.displayManager.auto.user = "alice";
    environment.systemPackages = [ pkgs.python3 ];
    home-manager.users.alice = {
      imports = [ homeModule ];
      home.stateVersion = "26.11";
      programs.firefox-rice = {
        enable = true;
        profile = "scratch.default";
      };
      programs.librewolf = {
        settings."browser.download.useDownloadDir" = false;
        policies.Preferences."network.proxy.type" = {
          Value = 5;
          Status = "locked";
        };
      };
    };
  };

  testScript = ''
    import shlex

    profile = "${profile}"

    def alice(command):
        return machine.succeed(f"su - alice -c {shlex.quote(command)}")

    def expect_status(code):
        actual, out = machine.execute("su - alice -c 'firefox-rice status' 2>&1")
        print(out)
        assert actual == code, f"status exited {actual}, expected {code}"

    def launch():
        alice(
            "DISPLAY=:0 MOZ_REMOTE_ALLOW_SYSTEM_ACCESS=1 librewolf --marionette --new-instance "
            f"--no-remote --profile {profile} about:license >/tmp/librewolf.log 2>&1 &"
        )

    def drive(step):
        print(machine.succeed(
            "PYTHONPATH=${../scripts} PYTHONDONTWRITEBYTECODE=1 timeout 180 "
            f"python3 ${../test/behaviour.py} {step} ${../config/settings.json} 2>&1"
        ))

    def quit_browser():
        drive("quit")
        machine.wait_until_fails("pgrep -u alice -f librewolf", timeout=60)

    machine.wait_for_x()
    machine.wait_for_unit("home-manager-alice.service")
    alice(f"test -L {profile}/chrome")

    with subtest("first switch: an old chrome/ directory must be moved aside"):
        alice(f"rm {profile}/chrome && mkdir {profile}/chrome && touch {profile}/chrome/old.css")
        machine.fail("systemctl restart home-manager-alice.service")
        alice(f"test -f {profile}/chrome/old.css")
        alice(f"mv {profile}/chrome {profile}/chrome.before-nix")
        machine.succeed("systemctl restart home-manager-alice.service")
        alice(f"test -L {profile}/chrome && test -f {profile}/chrome/userChrome.css")

    alice(f"install -m 600 ${userJs} {profile}/user.js")
    alice(f"mkdir -p {profile}/extensions && cp -L --no-preserve=mode ${xpis}/* {profile}/extensions/")

    with subtest("migrate refuses while LibreWolf runs"):
        launch()
        drive("wait-addons")
        out = machine.fail("su - alice -c 'firefox-rice migrate' 2>&1")
        assert "LibreWolf is running" in out, out
        quit_browser()

    with subtest("migrate applies once"):
        expect_status(1)
        alice("firefox-rice migrate --dry-run")
        expect_status(1)
        print(alice("firefox-rice migrate"))
        expect_status(0)
        snapshot = f"cd {profile} && find . -type f -exec sha256sum {{}} + | sort"
        before = alice(snapshot)
        assert "already up to date" in alice("firefox-rice migrate")
        assert before == alice(snapshot), "a second run changed files"

    with subtest("behaviour"):
        launch()
        drive("idle")
        machine.screenshot("idle")
        drive("history")
        machine.screenshot("history")
        quit_browser()

    with subtest("LibreWolf keeps the migrated settings"):
        expect_status(0)
  '';
}
