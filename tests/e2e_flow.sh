#!/usr/bin/env bash
# One project from start to end, through the hooks only (the way Claude Code runs them).
set -euo pipefail; . "$(dirname "$0")/helpers.sh"; new_project
mkdir -p src/legacy src/new; : > src/legacy/a.js; : > src/new/b.js; git add -A; git commit -qm init2; git branch redesign

# Session 1: a decision in passing; Claude records it as the hook asks.
case "$(prompt "Don't touch src/legacy until the redesign branch is merged, the client demo uses it")" in *save-rule.sh*) ;; *) die "not noticed" ;; esac
save --project "$T" --text "Do not edit src/legacy" --why "the client demo uses it" --who "Alvaro" --scope src/legacy \
  --until "branch-merged:redesign" --avoid "src/legacy/**" --quote "Don't touch src/legacy until the redesign branch is merged" >/dev/null
[ -z "$(stop false)" ] || die "stop blocked after recording"

# Session 2: shown where it applies, blocked when broken, silent elsewhere.
start >/dev/null
denied "$(pre Edit "$T/src/legacy/a.js")" || die "legacy edit not blocked"
[ -z "$(pre Edit "$T/src/new/b.js")" ] || die "rule leaked to src/new"

# A failure teaches the project's real command.
fail_cmd "npm run tets" "npm ERR! Missing script: \"tets\"" >/dev/null
ok_cmd "npm run test" >/dev/null
grep -lq 'npm run test' "$D"/*.md || die "lesson missing"

# The redesign lands: the rule ends by itself and stops blocking.
git checkout -q redesign; echo x > src/new/c.js; git add -A; git commit -qm work; git checkout -q -; git merge -q --no-edit redesign
case "$(start)" in *"Rule ended on its own (branch-merged:redesign)"*) ;; *) die "end not reported" ;; esac
! denied "$(pre Edit "$T/src/legacy/a.js")" || die "ended rule still blocks"
grep -q 'Do not edit src/legacy | expired' "$D/INDEX.md" || die "INDEX not updated"
echo "PASS e2e_flow"
