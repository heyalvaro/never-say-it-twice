#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; S="$root/solution/scripts"
t="$(mktemp -d)"; export CLAUDE_PROJECT_DIR="$t"; cd "$t"
d="$t/.claude/nsit"
# Paths in scope must exist, or detect-stale marks the rule stale and it never fires.
mkdir -p gen src docs; : > gen/a.js; : > src/a.js
bash_call() { jq -n --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c}}' | "$S/pre-tool-use.sh"; }
edit_call() { jq -n --arg p "$1" '{tool_name:"Edit",tool_input:{file_path:$p}}' | "$S/pre-tool-use.sh"; }

"$S/save-rule.sh" --text "Use pnpm, never npm install" --why "lockfile is pnpm" --scope "tool:Bash" --avoid "npm install" >/dev/null
"$S/save-rule.sh" --text "Do not edit generated files" --why "overwritten by build" --scope "gen/**" --avoid "gen/**" >/dev/null
f1="$(grep -l '^avoid: "npm install"' "$d"/*.md)"
viol() { grep '^violations: ' "$1" | sed 's/violations: //'; }

# Not a violation: pnpm install is a different program; other commands are untouched.
out="$(bash_call "pnpm install")"; [ "$(viol "$f1")" = 0 ] || { echo "FAIL pnpm install counted"; exit 1; }
out="$(bash_call "ls")"; [ "$(viol "$f1")" = 0 ] || { echo "FAIL ls counted"; exit 1; }

# Violations 1 and 2 only remind.
out="$(bash_call "npm install left-pad")"; rc=$?
case "$out" in *"REMINDER 1/2"*) ;; *) echo "FAIL no reminder 1"; echo "$out"; exit 1;; esac
out="$(bash_call "cd app && npm install")"
case "$out" in *"REMINDER 2/2"*) ;; *) echo "FAIL no reminder 2"; echo "$out"; exit 1;; esac
[ "$(viol "$f1")" = 2 ] || { echo "FAIL counter not 2"; exit 1; }

# Third attempt: exit 2 with the reason on stderr.
rc=0; bash_call "npm install again" >"$t/o" 2>"$t/e" || rc=$?
[ "$rc" = 2 ] || { echo "FAIL expected exit 2, got $rc"; exit 1; }
grep -q 'Blocked by project rule' "$t/e" && grep -q 'lockfile is pnpm' "$t/e" || { echo "FAIL block reason"; cat "$t/e"; exit 1; }
# pnpm install is still allowed after the block.
rc=0; bash_call "pnpm install" >/dev/null 2>&1 || rc=$?
[ "$rc" = 0 ] || { echo "FAIL pnpm blocked"; exit 1; }

# Edit rule: a different scope (path outside gen/) is never blocked, inside gen/ it escalates.
for i in 1 2; do edit_call "$t/gen/a.js" >/dev/null; done
rc=0; edit_call "$t/src/a.js" >/dev/null 2>&1 || rc=$?
[ "$rc" = 0 ] || { echo "FAIL other path blocked"; exit 1; }
rc=0; edit_call "$t/gen/a.js" >/dev/null 2>&1 || rc=$?
[ "$rc" = 2 ] || { echo "FAIL gen edit not blocked, rc=$rc"; exit 1; }

# A rule whose scope does not match never blocks, even if avoid text matches.
"$S/save-rule.sh" --text "Docs only: avoid make clean" --why "slow" --scope "docs/**" --avoid "make clean" >/dev/null
for i in 1 2 3 4; do bash_call "make clean" >/dev/null 2>&1 || { echo "FAIL out-of-scope blocked"; exit 1; }; done

# Empty scope with avoid: applies project-wide, but only to the avoided action, never to other work.
"$S/save-rule.sh" --text "Never run terraform apply" --why "prod is shared" --scope "" --avoid "terraform apply" >/dev/null
for c in "ls" "git status" "terraform plan" "pnpm test"; do
  for i in 1 2 3; do bash_call "$c" >/dev/null 2>&1 || { echo "FAIL empty scope blocked: $c"; exit 1; }; done
done
for i in 1 2 3; do edit_call "$t/src/a.js" >/dev/null 2>&1 || { echo "FAIL empty scope blocked an edit"; exit 1; }; done
bash_call "terraform apply" >/dev/null 2>&1; bash_call "terraform apply" >/dev/null 2>&1
rc=0; bash_call "terraform apply" >/dev/null 2>&1 || rc=$?
[ "$rc" = 2 ] || { echo "FAIL empty scope avoid not blocked, rc=$rc"; exit 1; }
echo "PASS m6_block"
