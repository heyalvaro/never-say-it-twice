#!/usr/bin/env bash
# SessionStart hook: bring back the active rules of this project.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib.sh"
dir="$(nsit_rules_dir)"
[ -d "$dir" ] || exit 0

"$here/evaluate-until.sh"; "$here/detect-stale.sh"

field() { nsit_field "$@"; }

out=""
for f in "$dir"/*.md; do
  [ -f "$f" ] || continue
  [ "$(field status "$f")" = "active" ] || continue
  line="- $(field text "$f")"
  w="$(field why "$f")"; [ -z "$w" ] || line="$line (why: $w)"
  s="$(field scope "$f")"; [ -z "$s" ] || line="$line [scope: $s]"
  u="$(field until "$f")"; [ -z "$u" ] || line="$line [until: $u]"
  out="$out$line"$'\n'
done
[ -n "$out" ] || exit 0
ctx="Rules agreed in earlier sessions of this project (do not make the user repeat them):"$'\n'"$out"
jq -n --arg c "$ctx" '{hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:$c}}'
