#!/usr/bin/env bash
# Cases found by the second independent review. Each one used to fail.
set -euo pipefail; . "$(dirname "$0")/helpers.sh"; new_project
n() { nsit_active_rules | grep -c . || true; }
mkdir -p supabase/migrations scripts "docs/my notes"; : > supabase/migrations/0001_init.sql; : > "docs/my notes/a.md"
printf '#!/bin/sh\necho reset\n' > scripts/reset-db.sh; chmod +x scripts/reset-db.sh

# Feature requests and questions never trigger the Stop check.
for p in "the button should be blue" "users must be able to reset their password" "tests should pass now, run them" \
         "why does CI never run on forks?" "fix the bug where items always add twice" "I never use the mouse, add shortcuts"; do
  prompt "$p" >/dev/null; [ -z "$(stop false)" ] || die "Stop blocked after: $p"; done

# Saying a blocking rule again in other words keeps its place, end and block.
save --text "Do not edit the migrations until the seasons branch is merged" --scope supabase/migrations \
  --until date:2999-01-15 --avoid "supabase/migrations/**" >/dev/null
save --text "Do not edit migrations until seasons branch is merged" >/dev/null 2>&1
denied "$(pre Edit "$T/supabase/migrations/0001_init.sql")" || die "re-saving in other words dropped the block"

# save-rule (auto-approved) can never lift a block.
save --text "Do not run npm install" --avoid "npm install" --scope tool:Bash >/dev/null
save --text "Do not run npm install" --avoid "zzz" >/dev/null 2>&1
denied "$(pre Bash "" "npm install")" || die "avoid overwritten"
save --text "Run npm install" >/dev/null 2>&1
denied "$(pre Bash "" "npm install")" || die "a contradicting rule retired the block"
rc=0; save --text "Do not run npm install" --until date:2020-01-01 >/dev/null 2>&1 || rc=$?; [ "$rc" = 65 ] || die "past date accepted"
save --text "Do not run npm install" --until date:2999-01-01 >/dev/null 2>&1
grep -q '^until: ""' "$(grep -l '^text: "Do not run npm install"' "$D"/*.md)" || die "end condition added to a blocking rule"

# Reading the rule store is fine; changing it around the scripts is not.
for c in "cat .claude/nsit/INDEX.md 2>/dev/null" "ls -la .claude/nsit/ 2>&1 | head" "git add .claude/nsit && git commit -m rules 2>&1 | tail -3"; do
  ! denied "$(pre Bash "" "$c")" || die "read of the store blocked: $c"; done
for c in "cd .claude && rm -rf nsit" "git checkout -- .claude/nsit" "echo x > .claude/nsit/INDEX.md"; do
  denied "$(pre Bash "" "$c")" || die "store change allowed: $c"; done

# No lessons from ordinary build and test work.
b="$(n)"
{ fail_cmd "npm run build" "Module not found: Can't resolve './x'"; ok_cmd "npx tsc --noEmit"; ok_cmd "npm run build"
  fail_cmd "npx playwright test" "locator('#save') not found"; ok_cmd "npm run lint"; ok_cmd "npx playwright test"
  for i in 1 2 3; do fail_cmd "curl -s http://localhost:3000/api/health" "Failed to connect"; done; } >/dev/null
[ "$(n)" = "$b" ] || die "ordinary work became a lesson"

# Path blocks work from a subfolder, for script runs, and with spaces.
save --text "Do not change migrations by hand" --scope supabase --avoid "supabase/migrations/**" >/dev/null 2>&1 || true
CWD="$T/supabase" denied "$(CWD="$T/supabase" pre Bash "" "rm migrations/0001_init.sql")" || die "rm from a subfolder not blocked"
save --text "Never run the reset script" --avoid "scripts/reset-db.sh" >/dev/null
for c in "./scripts/reset-db.sh" "bash scripts/reset-db.sh" "sh ./scripts/reset-db.sh --force"; do denied "$(pre Bash "" "$c")" || die "script run not blocked: $c"; done
! denied "$(pre Bash "" "cat scripts/reset-db.sh")" || die "reading the script blocked"
save --text "Leave my notes alone" --scope "docs/my notes" --avoid "docs/my notes/**" >/dev/null
denied "$(pre Edit "$T/docs/my notes/a.md")" || die "path with a space never blocks"

# A stale rule can be ended; list shows it.
mkdir -p old; : > old/x; save --text "Old area rule" --scope old >/dev/null; rm -rf old; bash "$S/refresh.sh"
[ "$(status_of "Old area rule")" = stale ] || die "not stale"
bash "$S/nsit.sh" list | grep -q 'Old area rule' || die "stale rule not listed"
bash "$S/nsit.sh" end "Old area rule" "gone" >/dev/null || die "stale rule cannot be ended"

# The auto-allow covers ordinary rule text (backticks, semicolons, "end") in single quotes; never `end`.
case "$(pre Bash "" "bash \"$S/save-rule.sh\" --project '$T' --text 'Run \`npm test\`; then lint' --why 'CI is slow'")" in *'"allow"'*) ;; *) die "backticks in single quotes not auto-allowed" ;; esac
case "$(pre Bash "" "bash \"$S/save-rule.sh\" --project '$T' --text 'Put the cleanup at the end of each test'")" in *'"allow"'*) ;; *) die "the word end blocked the auto-allow" ;; esac
case "$(pre Bash "" "bash \"$S/save-rule.sh\" --text \"x \`rm -rf /\`\"")" in *'"allow"'*) die "command substitution auto-allowed" ;; esac
case "$(pre Bash "" "bash \"$S/nsit.sh\" --project '$T' end 'x'")" in *'"allow"'*) die "end auto-allowed" ;; esac

# Backslashes survive; code blocks in CLAUDE.md are not instructions; long text is capped; the deny text is firm.
save --text 'Match ids with \d+' >/dev/null
case "$(save --text 'Match ids with \d+')" in *"Already kept"*) ;; *) die "backslash rule duplicated" ;; esac
bash "$S/nsit.sh" list | grep -qF 'Match ids with \d+' || die "backslash doubled"
printf '# P\n```bash\nnpm install\n```\n' > CLAUDE.md
case "$(save --text "Run npm install before tests" 2>&1)" in *PROPOSAL*) die "code block line proposed" ;; esac
long="$(printf 'x%.0s' $(seq 1 2000))"; save --text "Long $long" >/dev/null
[ "$(grep -h '^text: "Long' "$D"/*.md | wc -c | tr -d ' ')" -lt 400 ] || die "long text not capped"
out="$(pre Bash "" "npm install")"
case "$out" in *"Do not work around"*"--project"*) ;; *) die "deny text: $out" ;; esac

# Third review (Grok): re-saving without --scope keeps the scope; a negated rule retires its positive version;
# a script run after cd is blocked; natural "remember that" phrasing is noticed.
mkdir -p api; : > api/a.ts
save --text "API handlers stay thin" --scope api >/dev/null; save --text "API handlers stay thin" >/dev/null
grep -q '^scope: "api/\*\*"' "$(grep -l '^text: "API handlers stay thin"' "$D"/*.md)" || die "re-save without scope widened the rule"
save --text "Always round money to cents" >/dev/null; save --text "Never round money" >/dev/null
[ "$(status_of "Always round money to cents")" = superseded ] || die "always/never round money both active"
denied "$(pre Bash "" "cd scripts && bash reset-db.sh")" || die "cd then script not blocked"
denied "$(CWD="$T/scripts" pre Bash "" "./reset-db.sh")" || die "script run from its folder not blocked"
for p in "Remember that the staging DB is shared with QA" "Recuerda que los montos van en centavos" "We never deploy on Fridays" "In this repo we don't use default exports"; do
  case "$(prompt "$p")" in *save-rule.sh*) ;; *) die "missed: $p" ;; esac; bash "$S/nsit.sh" dismiss >/dev/null; done

# 150 rules stay fast.
# (written directly: saving 150 rules one by one is slow and is not what this measures)
for i in $(seq 1 150); do
  printf -- '---\nid: perf-%s\ntext: "Rule number %s about area%s"\nwhy: ""\nwho: "user"\nwhen: 2026-12-05\nsource: "user message"\nscope: "tool:Bash"\nuntil: ""\navoid: ""\nrefs: ""\nscope_seen: no\nstatus: active\nviolations: 0\n---\n' "$i" "$i" "$i" > "$D/perf-$i.md"
done
pre Bash "" "ls" >/dev/null   # warm-up (runs the throttled refresh)
t0=$(date +%s); pre Bash "" "git status" >/dev/null; t1=$(date +%s)
[ $((t1 - t0)) -le 3 ] || die "PreToolUse took $((t1 - t0))s with 150 rules"
echo "PASS review2_regressions"
