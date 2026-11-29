#!/usr/bin/env bash
# Capture the rice's reference screenshots: the idle window plus every state
# the rice changes (hovers, focus, menus, panels, find bar...; see
# scripts/states.py), cropped, with a README.md index. Uses the test profile
# with config/settings.json applied and no real session, so the images carry
# no personal info and can be committed.
#
# Usage: scripts/reference.sh <dir>     e.g. reference/v2
#        RICE_STATES="findbar,app-menu" scripts/reference.sh <dir>   (only some)
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
dir=${1:?usage: scripts/reference.sh <dir>}
mkdir -p "$dir"
RICE_NO_SESSION=1 RICE_SETTINGS=1 \
  RICE_DRIVER="nix shell nixpkgs#python3 --command python3 -I $root/scripts/states.py" \
  "$root/scripts/shoot.sh" "$dir/window.png" >/dev/null
echo "wrote $(find "$dir" -name '*.png' | wc -l) images and $dir/README.md"
