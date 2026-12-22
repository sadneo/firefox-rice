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
#        RICE_SETTINGS=1      apply config/settings.json (prefs and shortcuts) to the profile
#        RICE_NO_SESSION=1    skip the imported real session (use test tabs)
#        RICE_KEYS="ctrl+e ..." after the first capture, focus the window, press
#                             each combo (wtype) and capture again as <out>-N.png
#        RICE_KEY_WAIT=1.5    seconds to wait after each key press
#        RICE_DRIVER="cmd ..." after the first capture, run cmd with Firefox under
#                             Marionette (RICE_MARIONETTE_PORT, RICE_WINDOW="x,y wxh"
#                             of the window on screen, RICE_OUT=<out>), e.g.
#                             scripts/states.py; see scripts/reference.sh
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cache=$root/test/.cache
template=$cache/profile-template
out=${1:-$root/screenshots/latest.png}
shift || true
urls=("$@")
session=$cache/sidebery/sessionstore.jsonlz4 # from scripts/import-sidebery.sh
[[ ${RICE_NO_SESSION:-0} == 1 ]] && session=""
# With a real session the restored tabs are the test content; otherwise open the
# test page (set once the profile exists, see below).
test_tabs=0
[[ ${#urls[@]} -gt 0 || -s $session ]] || test_tabs=1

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
sidebery=$cache/sidebery # from scripts/import-sidebery.sh (optional)
stamp=$( { echo "$root"; cat "$root/test/user.js" "$root/test/extensions.txt"; readlink -f "$(command -v librewolf)";
  if [[ -f $sidebery/uuid ]]; then find "$sidebery" -type f -printf '%P %s %T@\n' | sort; fi; } | sha256sum | cut -c1-16)

build_template() {
  echo "building template profile ($stamp)..." >&2
  rm -rf "$template"
  mkdir -p "$template/extensions"
  cp "$root/test/user.js" "$template/user.js"

  # Seed real Sidebery data under the same moz-extension UUID it was stored with.
  if [[ -f $sidebery/uuid ]]; then
    printf 'user_pref("extensions.webextensions.uuids", "{\\"{3c078156-979c-498b-8990-85f7987dd929}\\":\\"%s\\"}");\n' \
      "$(cat "$sidebery/uuid")" >>"$template/user.js"
    mkdir -p "$template/storage/default"
    cp -a "$sidebery/storage/." "$template/storage/default/"
  fi

  local ids=()
  while read -r id url _; do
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
# Restore the imported session lazily: only the selected tab loads.
if [[ -s $session ]]; then
  cp "$session" "$profile/sessionstore.jsonlz4"
  printf '%s\n' 'user_pref("browser.startup.page", 3);' \
    'user_pref("browser.sessionstore.restore_on_demand", true);' >>"$profile/user.js"
fi
# One-off pref overrides, e.g. RICE_PREFS='user_pref("browser.nova.enabled", false);'
[[ -z ${RICE_PREFS:-} ]] || printf '%s\n' "$RICE_PREFS" >>"$profile/user.js"
if [[ ${RICE_SETTINGS:-0} == 1 ]]; then
  jq -r '.prefs[] | to_entries[] | "user_pref(\(.key | tojson), \(.value.value | tojson));"' \
    "$root/config/settings.json" >>"$profile/user.js"
  python3 "$root/scripts/migrate.py" --settings "$root/config/settings.json" --chrome "$root/chrome" \
    migrate --profile "$profile" >&2
fi
# Serve the test page from the temp profile so the URL bar shows no home path.
if (( test_tabs )); then
  cp "$root/test/page.html" "$profile/page.html"
  urls=("file://$profile/page.html" "about:blank" "about:config")
fi

# Dedicated off-screen output so the user's workspaces are untouched.
before=$(swaymsg -t get_outputs | jq -r '.[].name' | sort)
swaymsg -q create_output
output=$(comm -13 <(echo "$before") <(swaymsg -t get_outputs | jq -r '.[].name' | sort) | head -n1)
[[ -n $output ]] || { echo "failed to create sway output" >&2; exit 1; }
swaymsg -q output "$output" mode "$size"

# Marionette (remote control) only when a driver will use it. Chrome-context
# scripts need MOZ_REMOTE_ALLOW_SYSTEM_ACCESS since Firefox 159.
marionette=()
if [[ -n ${RICE_DRIVER:-} ]]; then
  export RICE_MARIONETTE_PORT=$((20000 + $$ % 10000))
  printf 'user_pref("marionette.port", %d);\n' "$RICE_MARIONETTE_PORT" >>"$profile/user.js"
  marionette=(--marionette)
  export MOZ_REMOTE_ALLOW_SYSTEM_ACCESS=1
fi
librewolf --new-instance --no-remote --profile "$profile" --name "$app_id" "${marionette[@]}" "${urls[@]}" \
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
# No title bar or border: the window fills the output, matching reference/goal.png.
swaymsg -q "[app_id=\"$app_id\"] border none"
# swaybar docks on every output; grow the output by what it takes so the
# window itself is exactly RICE_SIZE.
win_h() { swaymsg -t get_tree | jq -r --arg a "$app_id" '.. | objects | select(.app_id? == $a) | .rect.height' | head -n1; }
want_h=${size#*x}
have_h=$(win_h)
if (( have_h < want_h )); then
  swaymsg -q output "$output" mode "${size%x*}x$((2 * want_h - have_h))"
fi
sleep "$wait_s"

shoot() {
  local geom
  geom=$(swaymsg -t get_tree | jq -r --arg a "$app_id" \
    '.. | objects | select(.app_id? == $a) | .rect | "\(.x),\(.y) \(.width)x\(.height)"' | head -n1)
  [[ -n $geom ]] || { echo "window not found" >&2; exit 1; }
  grim -g "$geom" "$1"
  echo "$1"
}
shoot "$out"

if [[ -n ${RICE_DRIVER:-} ]]; then
  RICE_WINDOW=$(swaymsg -t get_tree | jq -r --arg a "$app_id" \
    '.. | objects | select(.app_id? == $a) | .rect | "\(.x),\(.y) \(.width)x\(.height)"' | head -n1) \
    RICE_OUT=$out $RICE_DRIVER
fi

# Key presses: focus the test window, send each combo, capture after each as
# <out>-1.png, <out>-2.png, ... then give focus back to the previous window.
if [[ -n ${RICE_KEYS:-} ]]; then
  wtype=$(command -v wtype || echo "$(nix build nixpkgs#wtype --no-link --print-out-paths)/bin/wtype")
  prev=$(swaymsg -t get_tree | jq -r '.. | objects | select(.focused? == true) | .id' | head -n1)
  swaymsg -q "[app_id=\"$app_id\"] focus"
  sleep 0.5
  n=0
  for combo in $RICE_KEYS; do
    IFS=+ read -ra parts <<<"$combo"
    key=${parts[-1]}
    mods=("${parts[@]:0:${#parts[@]}-1}")
    args=()
    for m in "${mods[@]}"; do args+=(-M "$m"); done
    args+=(-k "$key")
    for m in "${mods[@]}"; do args+=(-m "$m"); done
    "$wtype" "${args[@]}"
    sleep "${RICE_KEY_WAIT:-1.5}"
    shoot "${out%.png}-$((++n)).png"
  done
  [[ -n $prev ]] && swaymsg -q "[con_id=$prev] focus" 2>/dev/null || true
fi
