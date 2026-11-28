#!/usr/bin/env bash
# Launch LibreWolf with a throwaway profile using chrome/, screenshot the full
# window (chrome included), then quit and clean up.
#
# Usage: scripts/shoot.sh [output.png] [url ...]
# Env:   RICE_SIZE=1920x1080  size of the temporary sway output
#        RICE_WAIT=5          seconds to let the UI settle before capture
#        RICE_NO_CHROME=1     skip chrome/ (stock baseline)
#        RICE_KEEP=1          keep the temp profile for debugging
#        RICE_REBUILD=1       force a rebuild of the cached template profile
#        RICE_PREFS=...       extra user_pref() lines for this run only
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cache=$root/test/.cache
template=$cache/profile-template
out=${1:-$root/screenshots/latest.png}
shift || true
urls=("$@")
[[ ${#urls[@]} -gt 0 ]] || urls=("$root/test/page.html" "about:blank" "about:config")

size=${RICE_SIZE:-1920x1080}
wait_s=${RICE_WAIT:-5}
app_id=rice-test-$$

profile=""
output=""
pid=""

stop_browser() {
  [[ -n $pid ]] && kill -0 "$pid" 2>/dev/null || return 0
  swaymsg -q "[app_id=\"$app_id\"] kill" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
  for _ in $(seq 100); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  kill -KILL "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=""
}

cleanup() {
  stop_browser
  [[ -n $output ]] && swaymsg -q output "$output" unplug 2>/dev/null || true
  [[ -n $profile ]] || return 0
  if [[ ${RICE_KEEP:-0} == 1 ]]; then echo "profile kept: $profile" >&2; else rm -rf "$profile"; fi
}
trap cleanup EXIT

# --- Template profile ---------------------------------------------------------
# Sideloaded themes always install disabled, so the template is built once with
# a headless first run, then the theme named by extensions.activeThemeID in
# test/user.js is switched on in the add-on database. Rebuilt when its inputs
# (incl. the repo path: the profile stores absolute paths) change.
stamp=$( { echo "$root"; cat "$root/test/user.js" "$root/test/extensions.txt"; readlink -f "$(command -v librewolf)"; } | sha256sum | cut -c1-16)

build_template() {
  echo "building template profile ($stamp)..." >&2
  rm -rf "$template"
  mkdir -p "$template/extensions"
  cp "$root/test/user.js" "$template/user.js"

  local ids=()
  while read -r id url; do
    [[ -z $id || $id == \#* ]] && continue
    local xpi="$cache/${url##*/}"
    [[ -s $xpi ]] || curl -fsSL -o "$xpi" "$url"
    cp "$xpi" "$template/extensions/$id.xpi"
    ids+=("$id")
  done <"$root/test/extensions.txt"

  librewolf --headless --new-instance --no-remote --profile "$template" about:blank \
    >"$cache/template-build.log" 2>&1 &
  pid=$!
  local want=${#ids[@]}
  for _ in $(seq 300); do
    local have
    have=$(jq --argjson ids "$(printf '%s\n' "${ids[@]}" | jq -R . | jq -s .)" \
      '[.addons[] | select(.id as $i | $ids | index($i))] | length' "$template/extensions.json" 2>/dev/null || echo 0)
    [[ $have -ge $want ]] && break
    sleep 0.1
  done
  sleep 3 # let extensions finish first-run setup
  stop_browser

  local theme
  theme=$(sed -n 's/^user_pref("extensions.activeThemeID", "\(.*\)");/\1/p' "$root/test/user.js")
  if [[ -n $theme ]]; then
    jq --arg t "$theme" '.addons |= map(if .type == "theme"
        then (if .id == $t then .active = true | .userDisabled = false else .active = false | .userDisabled = true end)
        else . end)' "$template/extensions.json" >"$template/extensions.json.tmp"
    mv "$template/extensions.json.tmp" "$template/extensions.json"
  fi
  rm -rf "$template"/{addonStartup.json.lz4,lock,.parentlock,sessionstore*,chrome}
  echo "$stamp" >"$template/.stamp"
}

mkdir -p "$cache" "$(dirname "$out")"
if [[ ${RICE_REBUILD:-0} == 1 || ! -f $template/.stamp || $(cat "$template/.stamp") != "$stamp" ]]; then
  build_template
fi

# --- Per-run profile ----------------------------------------------------------
profile=$(mktemp -d "${TMPDIR:-/tmp}/rice-profile.XXXXXX")
cp -a "$template/." "$profile/"
mkdir -p "$profile/chrome"
[[ ${RICE_NO_CHROME:-0} == 1 ]] || cp -r "$root/chrome/." "$profile/chrome/"
# One-off pref overrides, e.g. RICE_PREFS='user_pref("browser.nova.enabled", false);'
[[ -z ${RICE_PREFS:-} ]] || printf '%s\n' "$RICE_PREFS" >>"$profile/user.js"

# Dedicated off-screen output so the user's workspaces are untouched.
before=$(swaymsg -t get_outputs | jq -r '.[].name' | sort)
swaymsg -q create_output
output=$(comm -13 <(echo "$before") <(swaymsg -t get_outputs | jq -r '.[].name' | sort) | head -n1)
[[ -n $output ]] || { echo "failed to create sway output" >&2; exit 1; }
swaymsg -q output "$output" mode "$size"

librewolf --new-instance --no-remote --profile "$profile" --name "$app_id" "${urls[@]}" \
  >"$profile/stdout.log" 2>&1 &
pid=$!

# Wait for the window to map, then move it to the test output.
for _ in $(seq 150); do
  swaymsg -t get_tree | jq -e --arg a "$app_id" '.. | objects | select(.app_id? == $a)' >/dev/null && break
  kill -0 "$pid" 2>/dev/null || { echo "librewolf exited early:" >&2; cat "$profile/stdout.log" >&2; exit 1; }
  sleep 0.1
done
swaymsg -q "[app_id=\"$app_id\"] move container to output $output"
# SwayFX dims unfocused windows; undo that for this window so colours are true.
swaymsg -q "[app_id=\"$app_id\"] dim_inactive 0" 2>/dev/null || true
sleep "$wait_s"

geom=$(swaymsg -t get_tree | jq -r --arg a "$app_id" \
  '.. | objects | select(.app_id? == $a) | .rect | "\(.x),\(.y) \(.width)x\(.height)"' | head -n1)
[[ -n $geom ]] || { echo "window not found" >&2; exit 1; }
grim -g "$geom" "$out"
echo "$out"
