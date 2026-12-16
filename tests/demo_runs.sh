#!/usr/bin/env bash
# ./demo (what a judge runs first) shows all six jobs working.
set -euo pipefail; root="$(cd "$(dirname "$0")/.." && pwd)"
out="$("$root/demo" 2>&1)"
for want in "Saved rule" "Blocked by a project rule: Do not edit src/legacy" "denied too" "Not an error: before your first change" "goes through" "nothing shown, nothing blocked" \
            "Lesson kept" "Replaced older rule (contradicts)" "PROPOSAL: CLAUDE.md line 1" "Rule ended on its own (branch-merged:redesign)" \
            "src/legacy can be edited again"; do
  case "$out" in *"$want"*) ;; *) echo "FAIL demo is missing: $want"; printf '%s\n' "$out"; exit 1 ;; esac
done
rm -rf "$(printf '%s' "$out" | sed -n 's/^Project left at \(.*\) (delete.*/\1/p')"
echo "PASS demo_runs"
