#!/usr/bin/env bash
# Install chrome/ into the real LibreWolf profile, replacing what's there.
# The existing chrome/ is moved to chrome~ (any previous chrome~ is deleted
# first), so the last install can be restored by hand. Prefs are not touched;
# the ones the rice expects are printed at the end.
#
# Usage: scripts/install.sh [profile-dir]   (default: the default profile in ~/.librewolf)
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
profile=${1:-}
if [[ -z $profile ]]; then
  rel=$(awk -F= '/^\[Profile/{p=1} p&&/^Path=/{path=$2} p&&/^Default=1/{print path; exit}' ~/.librewolf/profiles.ini)
  [[ -n $rel ]] || { echo "no default profile in ~/.librewolf/profiles.ini" >&2; exit 1; }
  profile=~/.librewolf/$rel
fi
[[ -f $profile/prefs.js ]] || { echo "not a profile (no prefs.js): $profile" >&2; exit 1; }

dst=$profile/chrome
backup=$profile/chrome~
if [[ -e $dst || -L $dst ]]; then
  rm -rf "$backup"
  mv "$dst" "$backup"
  echo "moved old chrome to $backup"
fi
cp -r "$root/chrome" "$dst"
echo "installed $(find "$dst" -name '*.css' | wc -l) files to $dst"

cat <<'EOF'
Restart LibreWolf to apply. Prefs the rice expects (about:config):
  toolkit.legacyUserProfileCustomizations.stylesheets = true
  browser.nova.enabled = true
  sidebar.revamp = true
  sidebar.verticalTabs = false
Toolbar: remove the reload button and place the reset private browsing button
next to the URL bar via Customize Toolbar.
EOF
