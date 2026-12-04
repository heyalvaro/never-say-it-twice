#!/usr/bin/env bash
# Mark active rules whose `until` condition is met as expired. Silent, never fails the caller.
# Usage: evaluate-until.sh   (used by SessionStart and PreToolUse)
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
dir="$(nsit_rules_dir)"
[ -d "$dir" ] || exit 0
for f in "$dir"/*.md; do
  [ -f "$f" ] || continue
  [ "$(nsit_field status "$f")" = "active" ] || continue
  u="$(nsit_field until "$f")"; [ -n "$u" ] || continue
  if nsit_until_met "$u"; then nsit_set_status "$f" expired; fi
done
exit 0
