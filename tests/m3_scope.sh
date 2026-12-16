#!/usr/bin/env bash
# Job 3: apply a rule only where it belongs.
set -euo pipefail; . "$(dirname "$0")/helpers.sh"; new_project
mkdir -p src/api src/web db; : > src/api/a.ts; : > src/web/b.tsx; : > db/1.sql; : > db/2.sql

# Scopes written loosely are normalized: folder, folder/, *.ext.
save --text "API returns typed errors" --scope "src/api" >/dev/null
save --text "Web uses CSS modules" --scope "src/web/" >/dev/null
save --text "SQL keywords uppercase" --scope "*.sql" >/dev/null
save --text "Write commit messages in English" >/dev/null
grep -q '^scope: "src/api/\*\*"' "$D"/*api-returns*.md || die "folder scope not normalized"
grep -q '^scope: "src/web/\*\*"' "$D"/*web-uses*.md || die "folder/ scope not normalized"
grep -q '^scope: "\*\*/\*\.sql"' "$D"/*sql-keywords*.md || die "*.sql not normalized"

# Shown only where they apply, once per session, with the reason. Before the first change in a place the
# change is refused once with the rules (context added before a tool reaches Claude only after it ran).
out="$(pre Edit "$T/src/api/a.ts")"
gated "$out" || die "first edit in src/api not gated: $out"
case "$out" in *"API returns typed errors"*) ;; *) die "api rule missing in src/api" ;; esac
case "$out" in *"CSS modules"*|*"SQL keywords"*|*"commit messages"*) die "other rules leaked into src/api: $out" ;; esac
[ -z "$(pre Edit "$T/src/api/a.ts")" ] || die "repeated in the same session (the retry must go through)"
SID=s2 pre Read "$T/src/api/a.ts" | grep -q "typed errors" || die "not shown again in a new session / on Read"
case "$(pre Write "$T/db/2.sql")" in *"SQL keywords"*) ;; *) die "sql rule missing" ;; esac
[ -z "$(pre Edit "$T/README.md")" ] || die "rule shown outside every scope"
case "$(pre Bash "" "cat src/web/b.tsx")" in *"CSS modules"*) ;; *) die "scope not matched from a Bash path" ;; esac

# Session start gives project-wide rules only; scoped ones are just counted.
out="$(start)"
case "$out" in *"Write commit messages in English"*) ;; *) die "global rule missing at start" ;; esac
case "$out" in *"API returns typed errors"*) die "scoped rule dumped at session start" ;; esac
case "$out" in *"3 more rule(s) apply only in specific folders"*) ;; *) die "scoped count missing" ;; esac
# Reads get the rules as context, never a refusal.
case "$(SID=s3 pre Read "$T/db/1.sql")" in *'"deny"'*) die "a read was refused" ;; *"SQL keywords"*) ;; *) die "no context on read" ;; esac

# A message that names a folder brings its rules before Claude starts, and the first edit there then goes through.
out="$(printf '{"session_id":"s4","cwd":%s,"prompt":%s}' "$(js "$T")" "$(js "Please refactor the handlers in src/api/ a bit")" | bash "$S/detect-decision.sh")"
case "$out" in *"API returns typed errors"*) ;; *) die "rules of a named folder not shown with the message: $out" ;; esac
case "$out" in *"CSS modules"*) die "rules of another folder shown" ;; esac
[ -z "$(SID=s4 pre Edit "$T/src/api/a.ts")" ] || die "gated again after the message showed the rules"
echo "PASS m3_scope"
