{ writeShellApplication, python3, defaultProfile ? "" }:
writeShellApplication {
  name = "firefox-rice";
  runtimeInputs = [ python3 ];
  runtimeEnv.RICE_DEFAULT_PROFILE = defaultProfile;
  text = ''
    exec python3 ${../scripts/migrate.py} --settings ${../config/settings.json} --chrome ${../chrome} "$@"
  '';
}
