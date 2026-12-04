#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
t="$(mktemp -d)"; export CLAUDE_PROJECT_DIR="$t"
gh=gh"p"; sk=s"k"
echo 'DB_PASS=hunter2hunter2' > "$t/.env"
f="$("$root/solution/scripts/save-rule.sh" --text "Do not touch src/db until migration, token=${gh}_abcdefghijklmnopqrstuvwxyz0123456789" --why "pass is hunter2hunter2 ${sk}-abcdefghijklmnop1234" --scope "src/db/**" --until "branch migrate merged")"
for k in text why who when source scope until status violations; do grep -q "^$k:" "$f" || { echo "FAIL missing $k"; exit 1; }; done
grep -q '^status: active' "$f" && grep -q '^violations: 0' "$f" || { echo "FAIL defaults"; exit 1; }
if grep -Eq "abcdefghijklmnop|hunter2" "$f"; then echo "FAIL secret leaked"; cat "$f"; exit 1; fi
echo "PASS m1_save"
