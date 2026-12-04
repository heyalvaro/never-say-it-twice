#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
run() { jq -n --arg p "$1" '{prompt:$p}' | "$root/solution/scripts/detect-decision.sh"; }
for p in "De ahora en adelante usa pnpm porque npm falla" "No toques src/db hasta que se fusione la rama" "From now on, always run the linter first"; do
  run "$p" | jq -e '.hookSpecificOutput.additionalContext|test("record-rule")' >/dev/null || { echo "FAIL should detect: $p"; exit 1; }
done
for p in "Muéstrame el archivo README" "How does the parser work?"; do
  [ -z "$(run "$p")" ] || { echo "FAIL false positive: $p"; exit 1; }
done
echo "PASS m1_detect"
