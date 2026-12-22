#!/usr/bin/env bash
# Usage: check-selectors.sh /path/to/lib/librewolf [chrome-directory]
set -euo pipefail

lib_dir=${1:?usage: check-selectors.sh /path/to/lib/librewolf [chrome-directory]}
root=$(cd "$(dirname "$0")/.." && pwd)
exec python3 "${3:-$root/scripts/check-selectors.py}" "$lib_dir" "${2:-$root/chrome}"
