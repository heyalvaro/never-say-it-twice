#!/usr/bin/env bash
# Job 4: learn from what went wrong, without inventing wrong lessons.
set -euo pipefail; . "$(dirname "$0")/helpers.sh"; new_project
n() { nsit_active_rules | grep -c . || true; }

# A typo in the subcommand, fixed by the next command: the lesson is kept, with the real error, never blocking.
fail_cmd "pnpm tset" $'Exit code 1\nERR_PNPM_NO_SCRIPT  Missing script: tset' >/dev/null
out="$(ok_cmd "pnpm test")"
case "$out" in *"Lesson kept"*) ;; *) die "typo fix not learned: $out" ;; esac
f="$(grep -l 'pnpm test' "$D"/2*.md)"
grep -q 'ERR_PNPM_NO_SCRIPT' "$f" || die "why is not the real error"
grep -q '^avoid: ""' "$f" || die "a learned lesson must not block"

# A missing step: the same command works after another one ran in between.
fail_cmd "npm test" $'Error: connect ECONNREFUSED 127.0.0.1:5432' >/dev/null
ok_cmd "ls" >/dev/null; ok_cmd "docker compose up -d db" >/dev/null
out="$(ok_cmd "npm test")"
case "$out" in *"needs \`docker compose up -d db\` first"*) ;; *) die "missing step not learned: $out" ;; esac

# Unrelated commands are never paired into a lesson.
before="$(n)"
fail_cmd "git push" "rejected: non-fast-forward" >/dev/null; ok_cmd "git status" >/dev/null
fail_cmd "npm test" "1 failing" >/dev/null; ok_cmd "npm run lint" >/dev/null
fail_cmd "make deploy" "boom" >/dev/null; ok_cmd "make deploy" >/dev/null   # flaky: same command, nothing between
[ "$(n)" = "$before" ] || die "unrelated or flaky commands became a lesson"
out="$(fail_cmd "yarn build" "x" ; ok_cmd "yarn lint")"
case "$out" in *"record that lesson"*) ;; *) die "no nudge for an uncertain pair" ;; esac

# Extension: the same command failing three times in a row becomes a rule.
for i in 1 2; do fail_cmd "terraform plan" "Error: no credentials" >/dev/null; done
out="$(fail_cmd "terraform plan" "Error: no credentials")"
case "$out" in *"3 times in a row"*) ;; *) die "repeat failure not reported" ;; esac
! grep -lq "terraform plan" "$D"/*.md 2>/dev/null || die "a repeated failure became a rule"
echo "PASS m4_learn"
