#!/usr/bin/env bash
# End-to-end flow in one fixture: decision -> recall -> scope -> failure lesson -> block -> until expires.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; S="$root/solution/scripts"
t="$(mktemp -d)"; export CLAUDE_PROJECT_DIR="$t"; cd "$t"
d="$t/.claude/nsit"
mkdir -p src/legacy src/new; : > src/legacy/a.js; : > src/new/b.js

pre() { jq -n --arg n "$1" --arg p "$2" --arg c "$3" '{tool_name:$n,tool_input:{file_path:$p,command:$c}}' | "$S/pre-tool-use.sh"; }
ctx() { jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null; }
fail() { jq -n --arg c "$1" --arg e "$2" '{tool_name:"Bash",tool_input:{command:$c},error:$e}' | "$S/post-bash-failure.sh"; }
ok() { jq -n --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c},tool_response:{}}' | "$S/post-bash-success.sh"; }
die() { echo "FAIL $1"; exit 1; }

# 1) The user states a decision; the hook asks Claude to record it; Claude saves it with scope and until.
out="$(jq -n '{prompt:"From now on do not touch src/legacy until the redesign lands, because the client demo uses it"}' | "$S/detect-decision.sh" | ctx)"
case "$out" in *record-rule*) ;; *) die "decision not detected";; esac
"$S/save-rule.sh" --text "Do not edit src/legacy" --why "client demo uses it" --who "alvaro" \
  --scope "src/legacy/**" --until "file-exists:REDESIGN_MERGED" >/dev/null

# 2) A new session recalls it with the reason.
out="$("$S/session-recall.sh" | ctx)"
case "$out" in *"Do not edit src/legacy"*"client demo uses it"*) ;; *) die "not recalled: $out";; esac

# 3) Scope: shown for legacy files, silent elsewhere.
out="$(pre Edit "$t/src/legacy/a.js" "" | ctx)"
case "$out" in *"Do not edit src/legacy"*) ;; *) die "rule missing in scope";; esac
out="$(pre Edit "$t/src/new/b.js" "" | ctx)"
[ -z "$out" ] || die "rule leaked out of scope: $out"

# 4) A failing command that is later fixed becomes a rule with `avoid`.
fail "pnpm tset" "ERR_PNPM_NO_SCRIPT Missing script"
ok "pnpm test"
grep -lq '^avoid: "pnpm tset"' "$d"/*.md || die "failure lesson not saved"

# 5) Two violations remind, the third is blocked.
out="$(pre Bash "" "pnpm tset" | ctx)"; case "$out" in *"REMINDER 1/2"*) ;; *) die "no reminder 1";; esac
out="$(pre Bash "" "pnpm tset" | ctx)"; case "$out" in *"REMINDER 2/2"*) ;; *) die "no reminder 2";; esac
rc=0; pre Bash "" "pnpm tset" >/dev/null 2>"$t/err" || rc=$?
[ "$rc" = 2 ] || die "third violation not blocked, rc=$rc"
grep -q 'Blocked by project rule' "$t/err" || die "block reason missing"
rc=0; pre Bash "" "pnpm test" >/dev/null 2>&1 || rc=$?
[ "$rc" = 0 ] || die "correct command blocked"

# 6) The until condition is met: the rule expires and no longer appears.
: > REDESIGN_MERGED
out="$(pre Edit "$t/src/legacy/a.js" "" | ctx)"
case "$out" in *"Do not edit src/legacy"*) die "expired rule still shown";; esac
f="$(grep -l '^text: "Do not edit src/legacy"' "$d"/*.md)"
[ "$(awk -F': ' '/^status:/{print $2; exit}' "$f")" = expired ] || die "status not expired"
out="$("$S/session-recall.sh" | ctx)"
case "$out" in *"Do not edit src/legacy"*) die "expired rule recalled";; esac
echo "PASS e2e_flow"
