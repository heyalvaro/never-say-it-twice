#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; S="$root/solution/scripts"
t="$(mktemp -d)"; export CLAUDE_PROJECT_DIR="$t"; cd "$t"
mkdir -p src; echo x > src/real.ts; echo '{"scripts":{"test":"x"}}' > package.json
mk() { "$S/save-rule.sh" --text "$1" --why w ${2:+--scope "$2"}; }
st() { sed -n 's/^status: //p' "$1"; }
check() { f="$(mk "$2" "${3:-}")"; "$S/detect-stale.sh"; [ "$(st "$f")" = "$4" ] || { echo "FAIL $1: got $(st "$f"), want $4"; exit 1; }; }
check path-ok      'Never edit `src/real.ts` by hand' "" active
check path-gone    'Never edit `src/gone.ts` by hand' "" stale
check script-ok    'Run `npm run test` first' "" active
check script-gone  'Run `npm run deploy` first' "" stale
check scope-ok     'Keep it small' "src/**/*.ts" active
check scope-gone   'Keep it small too' "legacy/**" stale
check plain-text   'Prefer small commits, e.g. npm/pnpm' "" active
check wildcard     'Applies anywhere' "**/*.md" active
check tool-scope   'Be careful with shell commands' "tool:Bash" active
# Stale rules are not recalled.
c="$("$S/session-recall.sh")"; c="$(echo "$c" | jq -r .hookSpecificOutput.additionalContext)"
case "$c" in *"src/gone.ts"*|*"npm run deploy"*|*"legacy/"*) echo "FAIL stale recalled"; exit 1;; esac
case "$c" in *"src/real.ts"*) ;; *) echo "FAIL active missing"; exit 1;; esac
echo "PASS m2_stale"
