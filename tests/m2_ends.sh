#!/usr/bin/env bash
# Job 2: know when a rule stops applying: end conditions, and instructions gone stale because code moved.
set -euo pipefail; . "$(dirname "$0")/helpers.sh"; new_project
mkdir -p src/legacy src/api; echo a > src/legacy/a.js; echo b > src/api/old.ts; echo '{"scripts":{"test:unit":"x"}}' > package.json
git add -A; git commit -qm files

# Free-text end conditions are refused with the grammar, so they are never silently ignored.
rc=0; save --text "Freeze checkout" --until "when the redesign is merged" >/dev/null 2>"$T/e" || rc=$?
[ "$rc" = 65 ] && grep -q 'branch-merged:NAME' "$T/e" || die "free-text until accepted"
rc=0; save --text "Old flag" --until "2020-01-01" >/dev/null 2>&1 || rc=$?; [ "$rc" = 65 ] || die "past date accepted"
save --text "Old flag" --until "2999-01-01" >/dev/null   # bare date is normalized
grep -q '^until: "date:2999-01-01"' "$D"/*old-flag*.md || die "bare date not normalized"
nsit_set_field "$(ls "$D"/*old-flag*.md)" until '"date:2020-01-01"'   # time passes
bash "$S/refresh.sh"; [ "$(status_of "Old flag")" = expired ] || die "past date did not expire"
save --text "Wait for the new module" --until "file-exists:src/new/index.ts" >/dev/null
bash "$S/refresh.sh"; [ "$(status_of "Wait for the new module")" = active ] || die "file-exists ended early"
mkdir -p src/new; : > src/new/index.ts; bash "$S/refresh.sh"
[ "$(status_of "Wait for the new module")" = expired ] || die "file-exists did not end"

# branch-merged: a fresh branch with no commits of its own does not end the rule; merged work does.
git branch redesign
save --text "Do not touch src/legacy" --scope src/legacy --until "branch-merged:redesign" >/dev/null
bash "$S/refresh.sh"; [ "$(status_of "Do not touch src/legacy")" = active ] || die "ended by an empty branch"
git checkout -q redesign; echo c > c.txt; git add c.txt; git commit -qm redesign; git checkout -q -
git merge -q --no-edit redesign; bash "$S/refresh.sh"
[ "$(status_of "Do not touch src/legacy")" = expired ] || die "merge did not end the rule"
grep -q 'End condition met: branch-merged:redesign' "$D"/*do-not-touch-src-legacy*.md || die "no reason in history"
case "$(start)" in *"Rule ended on its own (branch-merged:redesign)"*) ;; *) die "no notice at session start" ;; esac

# Stale: a rule citing a file that was moved; the notice names where it went.
save --text "Validate input in \`src/api/old.ts\` with zod" >/dev/null
git mv src/api/old.ts src/api/handlers.ts; git commit -qm move; bash "$S/refresh.sh"
[ "$(status_of "Validate input in \`src/api/old.ts\` with zod")" = stale ] || die "moved file not stale"
case "$(start)" in *"no longer exists (it seems to have moved to \`src/api/handlers.ts\`)"*) ;; *) die "no rename hint" ;; esac

# Backticked words that are not paths (or never existed) never make a rule stale.
save --text "Use \`logger.info\` instead of \`console.log\`" >/dev/null
save --text "Copy \`.env.example\` to \`.env.local\` first" >/dev/null
bash "$S/refresh.sh"
[ "$(status_of "Use \`logger.info\` instead of \`console.log\`")" = active ] || die "console.log rule went stale"
[ "$(status_of "Copy \`.env.example\` to \`.env.local\` first")" = active ] || die ".env rule went stale"

# A scoped rule stays active in a big project (thousands of files); goes stale only when its folder is gone.
save --text "API handlers stay thin" --scope "src/api" >/dev/null
mkdir -p node_modules; for i in $(seq 1 4000); do : > "node_modules/m$i.js"; done
bash "$S/refresh.sh"; [ "$(status_of "API handlers stay thin")" = active ] || die "scoped rule stale in a big project"
git rm -rq src/api; rm -rf src/api; git commit -qm rm; bash "$S/refresh.sh"
[ "$(status_of "API handlers stay thin")" = stale ] || die "deleted folder not detected"

# CLAUDE.md lines that cite things that no longer exist are reported at session start.
mkdir -p config; : > config/app.yml; git add config; git commit -qm config; git rm -q config/app.yml; git commit -qm rmconfig
printf 'node_modules/\n' > .gitignore
printf '# Project\n- Run `npm run test:e2e` before pushing\n- Config lives in `config/app.yml`\n- Do not use `next/font/google`; dates in `America/Costa_Rica`; docs in `node_modules/next/dist/docs/`\n' > CLAUDE.md
out="$(start)"
case "$out" in *"CLAUDE.md line 2 cites \`npm run test:e2e\`"*) ;; *) die "stale script in CLAUDE.md not reported" ;; esac
case "$out" in *"CLAUDE.md line 3 cites \`config/app.yml\`, which no longer exists"*) ;; *) die "stale path in CLAUDE.md not reported" ;; esac
case "$out" in *"line 4"*) die "module name, time zone or ignored folder reported as a missing path: $out" ;; esac

# Ending a rule by hand (the user says it is done).
save --text "Do not deploy on Fridays" >/dev/null
bash "$S/nsit.sh" end "deploy on fridays" "the freeze is over" >/dev/null
[ "$(status_of "Do not deploy on Fridays")" = ended ] || die "end by words failed"
grep -q 'the freeze is over' "$D/INDEX.md" || die "end reason not in INDEX"
echo "PASS m2_ends"
