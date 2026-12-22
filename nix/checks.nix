{ pkgs }:
let
  libDir = "${pkgs.librewolf-unwrapped}/lib/librewolf";
in
{
  librewolf-selectors = pkgs.runCommand "librewolf-selectors" {
    nativeBuildInputs = [ pkgs.python3 pkgs.unzip ];
  } ''
    bash ${../scripts/check-selectors.sh} ${libDir} ${../chrome} ${../scripts/check-selectors.py}
    touch "$out"
  '';

  librewolf-userchrome = pkgs.runCommand "librewolf-userchrome" {
    nativeBuildInputs = [ pkgs.binutils-unwrapped ];
  } ''
    xul=${libDir}/libxul.so
    grep -aq toolkit.legacyUserProfileCustomizations.stylesheets "$xul" || {
      echo "libxul no longer reads toolkit.legacyUserProfileCustomizations.stylesheets" >&2
      exit 1
    }
    strings -el "$xul" | grep -x userChrome.css >/dev/null || {
      echo "libxul no longer loads userChrome.css" >&2
      exit 1
    }
    touch "$out"
  '';
}
