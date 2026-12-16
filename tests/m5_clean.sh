#!/usr/bin/env bash
# Job 5: keep the instructions clean: replace instead of adding a contradiction; no duplicates.
set -euo pipefail; . "$(dirname "$0")/helpers.sh"; new_project

save --text "Use npm for installs" >/dev/null
out="$(save --text "Use pnpm for installs" --why "we moved to pnpm")"
case "$out" in *"Replaced older rule (contradicts)"*) ;; *) die "npm/pnpm swap not replaced: $out" ;; esac
[ "$(status_of "Use npm for installs")" = superseded ] || die "old rule still active"
grep -q '^superseded_by: ' "$D"/*use-npm-for-installs*.md || die "no superseded_by"

save --text "Run \`npm test\` before committing" >/dev/null
save --text "Run \`pnpm test\` before committing" >/dev/null
[ "$(status_of "Run \`npm test\` before committing")" = superseded ] || die "command swap not replaced"
save --text "Use tabs for indentation" >/dev/null
save --text "Use 2 spaces for indentation" >/dev/null
[ "$(status_of "Use tabs for indentation")" = superseded ] || die "tabs/spaces not replaced"

# Different prohibitions stay separate rules.
save --text "Do not use mocks in tests" >/dev/null
save --text "Do not use any types in tests" >/dev/null
[ "$(status_of "Do not use mocks in tests")" = active ] || die "different prohibition wrongly merged"

# The same rule again updates it; it is not duplicated (even with a new scope).
save --text "Keep PRs under 400 lines" >/dev/null
out="$(save --text "Keep PRs under 400 lines" --why "reviews stay fast")"
case "$out" in *"Already kept"*) ;; *) die "duplicate added" ;; esac
[ "$(grep -l '^text: "Keep PRs under 400 lines"' "$D"/*.md | wc -l | tr -d ' ')" = 1 ] || die "two files for one rule"
grep -q '^why: "reviews stay fast"' "$D"/*keep-prs*.md || die "why not filled in on update"

# CLAUDE.md lines that the new rule contradicts or repeats come back as a concrete replacement.
printf '# Project\n\n- Use yarn for installs\n- Always write tests first\n' > CLAUDE.md
out="$(save --text "Use bun for installs")"
case "$out" in *'PROPOSAL: CLAUDE.md line 3 contradicts the new rule. Replace "Use yarn for installs" with "Use bun for installs"'*) ;; *) die "no CLAUDE.md proposal: $out" ;; esac
case "$out" in *"line 4"*) die "unrelated CLAUDE.md line proposed" ;; esac

# The index stays short and shows what was retired and why.
grep -q '## Retired' "$D/INDEX.md" && grep -q 'Replaced by' "$D/INDEX.md" || die "INDEX does not explain retired rules"
echo "PASS m5_clean"
