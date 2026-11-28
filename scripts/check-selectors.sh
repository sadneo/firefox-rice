#!/usr/bin/env bash
# Check that every #id, .class and --variable used in chrome/*.css exists in the
# installed LibreWolf build (its unpacked omni.ja files). Prints the misses and
# exits 1 if there are any. --rice-* variables are ours and must be defined in
# chrome/ (global tokens in variables.css) instead.
#
# Usage: scripts/check-selectors.sh
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
lib=$(dirname "$(readlink -f "$(command -v librewolf)")")/../lib/librewolf
omni=$root/test/.cache/omni
stamp=$(readlink -f "$lib")

if [[ ! -f $omni/.stamp || $(cat "$omni/.stamp") != "$stamp" ]]; then
  rm -rf "$omni"
  mkdir -p "$omni/browser" "$omni/toolkit"
  # omni.ja is a zip with a non-standard header; unzip warns but extracts fine.
  unzip -qo "$lib/browser/omni.ja" -d "$omni/browser" 2>/dev/null || true
  unzip -qo "$lib/omni.ja" -d "$omni/toolkit" 2>/dev/null || true
  echo "$stamp" >"$omni/.stamp"
fi

# Strip comments and string literals so URLs and prose don't count as selectors.
css=$(cat "$root"/chrome/*.css | perl -0pe 's{/\*.*?\*/}{}gs; s{"[^"]*"}{""}g')

missing=0
check() { # kind token pattern
  if ! rg -q --no-messages -F -- "$3" "$omni"; then
    echo "missing $1: $2"
    missing=1
  fi
}

while read -r id; do check id "#$id" "$id"; done < <(grep -oE '#[A-Za-z][A-Za-z0-9_-]*' <<<"$css" | cut -c2- | sort -u)
while read -r cls; do check class ".$cls" "$cls"; done < <(grep -oE '(^|[^0-9A-Za-z_-])\.[A-Za-z][A-Za-z0-9_-]*' <<<"$css" | grep -oE '\.[A-Za-z][A-Za-z0-9_-]*' | cut -c2- | sort -u)
while read -r var; do
  if [[ $var == --rice-* ]]; then
    grep -qF -- "$var:" "$root"/chrome/*.css || { echo "undefined: $var"; missing=1; }
  else
    check variable "$var" "$var:"
  fi
done < <(grep -oE -- '--[A-Za-z][A-Za-z0-9_-]*' <<<"$css" | sort -u)

[[ $missing == 0 ]] && echo "all selectors and variables found in the installed build ($(librewolf --version))"
exit $missing
