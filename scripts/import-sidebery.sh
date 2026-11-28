#!/usr/bin/env bash
# Snapshot Sidebery's data (settings, panels, styles, tab tree) and the browser session from the real
# LibreWolf profile into test/.cache/sidebery/, for shoot.sh to seed into the
# test profile. Read-only on the real profile. Re-run to refresh.
#
# Usage: scripts/import-sidebery.sh [real-profile-dir]
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
src=${1:-}
if [[ -z $src ]]; then
  rel=$(awk -F= '/^\[Profile/{p=1} p&&/^Path=/{path=$2} p&&/^Default=1/{print path; exit}' ~/.librewolf/profiles.ini)
  src=~/.librewolf/$rel
fi
addon_id='{3c078156-979c-498b-8990-85f7987dd929}'

uuid=$(grep -o 'extensions.webextensions.uuids", "[^)]*' "$src/prefs.js" | sed 's/\\"/"/g' \
  | grep -o "\"$addon_id\":\"[^\"]*\"" | cut -d'"' -f4)
[[ -n $uuid ]] || { echo "Sidebery not found in $src" >&2; exit 1; }

dst=$root/test/.cache/sidebery
rm -rf "$dst"
mkdir -p "$dst/storage"
cp -a "$src/storage/default/moz-extension+++$uuid" "$src/storage/default/moz-extension+++$uuid^userContextId=4294967295" "$dst/storage/" 2>/dev/null || true
[[ -n $(ls "$dst/storage") ]] || { echo "no Sidebery storage under $src" >&2; exit 1; }
# Browser session, so Sidebery can match its stored tab tree to real tabs and
# show every panel. Running browsers keep the live session in recovery.jsonlz4.
for f in "$src/sessionstore.jsonlz4" "$src/sessionstore-backups/recovery.jsonlz4"; do
  [[ -s $f ]] && { cp "$f" "$dst/sessionstore.jsonlz4"; break; }
done
echo "$uuid" >"$dst/uuid"
echo "imported Sidebery ($uuid) from $src"
