#!/usr/bin/env bash
# Fails if a script uses GNU-only or bash 4+ features (must run on macOS bash 3.2 + BSD tools).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
pat='sed +(-[a-zA-Z]*i|--in-place)|0,/|date +-d|readlink +-f|grep +-[a-zA-Z]*P|stat +-c|mapfile|readarray|shopt +-s +[a-z ]*globstar|declare +-A|local +-A|\$\{[A-Za-z_]+(,,|\^\^)\}|/[Ig]*I[Ig]*'"'"'? *$'
bad=0
for f in solution/scripts/*.sh solution/hooks/*.sh tests/*.sh check try-plugin; do
  [ -f "$f" ] || continue
  [ "$f" = tests/portability.sh ] && continue
  # ignore comment lines and lines that only quote a command as test data
  hits="$(grep -nE "$pat" "$f" | grep -vE '^[0-9]+:[[:space:]]*#' | grep -v '"command":' || true)"
  [ -z "$hits" ] || { echo "FAIL $f:"; echo "$hits"; bad=1; }
done
[ "$bad" = 0 ] || exit 1
echo "PASS portability"
