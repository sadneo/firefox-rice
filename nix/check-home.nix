{ pkgs, home-manager, homeModule }:
let
  home = home-manager.lib.homeManagerConfiguration {
    inherit pkgs;
    modules = [
      homeModule
      {
        home = {
          username = "rice-test";
          homeDirectory = "/home/rice-test";
          stateVersion = "26.11";
        };
        programs.firefox-rice = {
          enable = true;
          profile = "scratch.default";
        };
        programs.librewolf = {
          enable = true;
          settings."browser.download.useDownloadDir" = false;
          policies.Preferences."network.proxy.type" = {
            Value = 2;
            Status = "locked";
          };
        };
      }
    ];
  };
  cfg = home.config;
  browser = cfg.programs.librewolf.finalPackage;
in
pkgs.runCommand "firefox-rice-home-manager" {
  nativeBuildInputs = [ pkgs.jq ];
} ''
  test -f ${home.activationPackage}/home-files/.librewolf/scratch.default/chrome/userChrome.css
  test ! -e ${home.activationPackage}/home-files/.librewolf/profiles.ini
  grep -F 'defaultPref("browser.download.useDownloadDir", false);' \
    ${home.activationPackage}/home-files/.librewolf/librewolf.overrides.cfg
  grep -F 'lockPref("toolkit.legacyUserProfileCustomizations.stylesheets", true);' \
    ${browser}/lib/librewolf/mozilla.cfg
  jq -e '.policies.Preferences["network.proxy.type"] == {"Value":2,"Status":"locked"}' \
    ${browser}/lib/librewolf/distribution/policies.json
  touch "$out"
''
