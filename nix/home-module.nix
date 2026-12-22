{ config, lib, pkgs, ... }:
let
  cfg = config.programs.firefox-rice;
  groups = (builtins.fromJSON (builtins.readFile ../config/settings.json)).prefs;
  prefs = lib.mergeAttrsList (builtins.attrValues groups);
  autoConfig = lib.concatStrings (lib.mapAttrsToList (name: pref:
    lib.optionalString (pref.mode != "migrate") ''
      ${if pref.mode == "locked" then "lockPref" else "defaultPref"}(${builtins.toJSON name}, ${builtins.toJSON pref.value});
    ''
  ) prefs);
in
{
  options.programs.firefox-rice = {
    enable = lib.mkEnableOption "the firefox-rice LibreWolf configuration";
    profile = lib.mkOption {
      type = lib.types.strMatching "[A-Za-z0-9_][A-Za-z0-9_.-]*";
      example = "ydeakady.default";
      description = "Existing LibreWolf profile directory name under ~/.librewolf.";
    };
  };

  # Transform the selected wrapped package before Home Manager applies policies.
  options.programs.librewolf.package = lib.mkOption {
    apply = package:
      if cfg.enable && package != null then package.override (old: {
        extraPrefs = (old.extraPrefs or "") + "\n" + autoConfig;
      }) else package;
  };

  config = lib.mkIf cfg.enable {
    programs.librewolf.enable = lib.mkDefault true;
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.isLinux && lib.versionAtLeast config.home.stateVersion "19.09";
        message = "firefox-rice requires Linux and Home Manager stateVersion 19.09 or later.";
      }
      {
        assertion = config.programs.librewolf.enable && config.programs.librewolf.package != null;
        message = "firefox-rice requires programs.librewolf with a wrapped browser package.";
      }
    ];
    # A string keeps this the same store path `firefox-rice status` compares with.
    home.file.".librewolf/${cfg.profile}/chrome".source = "${../chrome}";
    home.packages = [
      (pkgs.callPackage ./package.nix { defaultProfile = cfg.profile; })
    ];
  };
}
