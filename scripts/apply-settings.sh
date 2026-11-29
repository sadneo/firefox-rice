#!/usr/bin/env bash
# Apply config/settings.json to a LibreWolf profile: about:config prefs
# (prefs.js), about:keyboard overrides (customKeys.json) and extension
# shortcuts (extension-settings.json). Entries not listed are left alone.
#
# Changes are one-shot, as if made by hand in the browser; they don't come
# back if changed later (unlike user.js). The browser must be closed, since it
# rewrites these files on exit. Each changed file is first copied to <file>~
# (replacing any previous one).
#
# Usage: scripts/apply-settings.sh [-n|--dry-run] [profile-dir]
#   default profile: the default one in ~/.librewolf
#   --dry-run: only list what would change
# Lines starting "extra" are shortcuts set in the profile but missing from
# settings.json: add them to the file to keep it current.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
settings=$root/config/settings.json
dry=0
profile=
for arg; do
  case $arg in
    -n|--dry-run) dry=1 ;;
    -h|--help) awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; exit 0 ;;
    *) profile=$arg ;;
  esac
done
if [[ -z $profile ]]; then
  rel=$(awk -F= '/^\[Profile/{p=1} p&&/^Path=/{path=$2} p&&/^Default=1/{print path; exit}' ~/.librewolf/profiles.ini)
  [[ -n $rel ]] || { echo "no default profile in ~/.librewolf/profiles.ini" >&2; exit 1; }
  profile=~/.librewolf/$rel
fi
[[ -f $profile/prefs.js ]] || { echo "not a profile (no prefs.js): $profile" >&2; exit 1; }
jq -e . "$settings" >/dev/null

# A live browser holds a lock symlink pointing at "<ip>:+<pid>".
if ((!dry)) && [[ -L $profile/lock ]]; then
  pid=$(readlink "$profile/lock"); pid=${pid##*+}
  if kill -0 "$pid" 2>/dev/null; then
    echo "LibreWolf is running on this profile (pid $pid); quit it first, or use --dry-run" >&2
    exit 1
  fi
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
changed=()

# Replace $1 with $2 if they differ; back up the original first.
commit() {
  local dst=$1 new=$2
  if [[ -f $dst ]] && cmp -s "$dst" "$new"; then return; fi
  changed+=("$dst")
  ((dry)) && return
  [[ -f $dst ]] && cp -p "$dst" "$dst~"
  cp "$new" "$dst"
}

echo "profile: $profile"

# about:config -> prefs.js
prefs=$profile/prefs.js
cp "$prefs" "$tmp/prefs.js"
while IFS=$'\t' read -r name value; do
  line="user_pref(\"$name\", $value);"
  old=$(grep -F "user_pref(\"$name\", " "$tmp/prefs.js" || true)
  [[ $old == "$line" ]] && continue
  echo "  pref  $name: ${old:+$(sed -E 's/^user_pref\("[^"]+", (.*)\);$/\1/' <<<"$old")}${old:-(default)} -> $value"
  grep -vF "user_pref(\"$name\", " "$tmp/prefs.js" >"$tmp/p" || true
  printf '%s\n' "$line" >>"$tmp/p"
  mv "$tmp/p" "$tmp/prefs.js"
done < <(jq -r '.prefs | to_entries[] | "\(.key)\t\(.value.value | tojson)"' "$settings")
commit "$prefs" "$tmp/prefs.js"

# about:keyboard -> customKeys.json (an entry without key/keycode clears it)
keys=$profile/customKeys.json
[[ -f $keys ]] && cp "$keys" "$tmp/keys.json" || echo '{}' >"$tmp/keys.json"
jq --slurpfile s "$settings" '
  . as $cur
  | reduce ($s[0].keys | to_entries[]) as $e ($cur; .[$e.key] = ($e.value | del(.why)))
' "$tmp/keys.json" >"$tmp/keys.new"
jq -r --slurpfile old "$tmp/keys.json" '
  to_entries[] | select($old[0][.key] != .value)
  | "  key   \(.key): \(if .value == {} then "cleared" else (.value | tojson) end)"
' "$tmp/keys.new"
jq -r --slurpfile s "$settings" '
  to_entries[] | select($s[0].keys[.key] == null)
  | "  extra key \(.key) = \(if .value == {} then "cleared" else (.value | tojson) end) (not in settings.json; left alone)"
' "$tmp/keys.json"
if ! jq -e --slurpfile old "$tmp/keys.json" '. == $old[0]' "$tmp/keys.new" >/dev/null; then
  commit "$keys" "$tmp/keys.new"
fi

# Extension shortcuts -> extension-settings.json ("commands" store). Firefox
# stores only the user's overrides of the manifest; no shortcut key = default.
# Each entry needs the extension's install date, taken from extensions.json.
ext=$profile/extension-settings.json
[[ -f $ext ]] && cp "$ext" "$tmp/ext.old" || echo '{"version":3}' >"$tmp/ext.old"
[[ -f $profile/extensions.json ]] && cp "$profile/extensions.json" "$tmp/addons.json" || echo '{}' >"$tmp/addons.json"
jq --slurpfile s "$settings" --slurpfile addons "$tmp/addons.json" '
  reduce ($s[0].shortcuts | to_entries[]) as $x (.;
    $x.key as $id
    | ([$addons[0].addons[]? | select(.id == $id) | .installDate] | first) as $date
    | if $date == null then . else
        reduce ($x.value.keys | to_entries[]) as $k (.;
          .commands[$k.key].precedenceList |= (
            (. // [])
            | if any(.[]; .id == $id) then . else . + [{id: $id, installDate: $date, value: {}, enabled: true}] end
            | map(if .id == $id then
                (if $k.value == null then .value |= del(.shortcut) else .value.shortcut = $k.value end)
              else . end)))
      end)
' "$tmp/ext.old" >"$tmp/ext.json"
jq -r --slurpfile s "$settings" --slurpfile old "$tmp/ext.old" --slurpfile addons "$tmp/addons.json" '
  . as $new
  | $s[0].shortcuts | to_entries[] | .key as $id | .value.name as $label
  | if ([$addons[0].addons[]? | select(.id == $id)] | length) == 0
    then "  !     \($label) is not installed; skipped its shortcuts"
    else .value.keys | to_entries[]
      | ([$old[0].commands[.key].precedenceList[]? | select(.id == $id) | .value.shortcut] | first) as $was
      | select($was != .value)
      | "  short \($label) \(.key): \($was // "default") -> \(if .value == "" then "cleared" else (.value // "default") end)"
    end
' "$tmp/ext.json"
jq -r --slurpfile s "$settings" '
  .commands // {} | to_entries[] | .key as $cmd
  | .value.precedenceList[]? | .id as $id | select(.value.shortcut != null)
  | $s[0].shortcuts[$id] as $x | select($x != null and ($x.keys | has($cmd) | not))
  | "  extra short \($x.name) \($cmd) = \(if .value.shortcut == "" then "cleared" else .value.shortcut end) (not in settings.json; left alone)"
' "$tmp/ext.old"
if ! jq -e --slurpfile old "$tmp/ext.old" '. == $old[0]' "$tmp/ext.json" >/dev/null; then
  commit "$ext" "$tmp/ext.json"
fi

if ((${#changed[@]} == 0)); then
  echo "already up to date"
elif ((dry)); then
  echo "dry run: would change ${changed[*]##*/}"
else
  echo "changed ${changed[*]##*/} (originals saved with a ~ suffix). Start LibreWolf to use them."
fi
