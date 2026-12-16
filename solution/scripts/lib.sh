#!/usr/bin/env bash
# Shared helpers for the never-say-it-twice plugin.
# Portable: bash 3.2+ and BSD or GNU tools. jq is used when present, never required.

# ---------- project and storage ----------

# Project root: CLAUDE_PROJECT_DIR (set for hooks), then NSIT_PROJECT, then the nearest parent that
# already holds .claude/nsit, then the git top level, then the current directory.
nsit_project_dir() {
  if [ -n "${CLAUDE_PROJECT_DIR:-}" ]; then printf '%s' "$CLAUDE_PROJECT_DIR"; return; fi
  if [ -n "${NSIT_PROJECT:-}" ]; then printf '%s' "$NSIT_PROJECT"; return; fi
  local d="$PWD"
  while [ -n "$d" ] && [ "$d" != "/" ]; do
    [ -d "$d/.claude/nsit" ] && { printf '%s' "$d"; return; }
    d="$(dirname "$d")"
  done
  local g; g="$(git rev-parse --show-toplevel 2>/dev/null)"
  if [ -n "$g" ]; then printf '%s' "$g"; else printf '%s' "$PWD"; fi
}
nsit_rules_dir() { printf '%s/.claude/nsit' "$(nsit_project_dir)"; }
nsit_state_dir() { printf '%s/.claude/nsit/.state' "$(nsit_project_dir)"; }
nsit_root() { (cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd); }
nsit_today() { date +%Y-%m-%d; }   # the user's local day: date: rules end at their midnight

# ---------- JSON in and out (jq when available, a small awk reader otherwise) ----------

NSIT_HAVE_JQ=0; command -v jq >/dev/null 2>&1 && NSIT_HAVE_JQ=1

# nsit_jget <json> <key>: first scalar value of "key" anywhere in the document (hook inputs are small
# and their keys are distinct: prompt, tool_name, file_path, command, cwd, session_id, error...).
nsit_jget() {
  local json="$1" key="$2"
  if [ "$NSIT_HAVE_JQ" = 1 ]; then
    printf '%s' "$json" | jq -r --arg k "$key" '[.. | objects | select(has($k)) | .[$k] | select(type=="string" or type=="boolean" or type=="number") | tostring][0] // ""' 2>/dev/null
    return
  fi
  printf '%s' "$json" | awk -v key="$key" '
    BEGIN { RS = "\001" }
    {
      s = $0; pat = "\"" key "\"[ \t\r\n]*:[ \t\r\n]*"
      if (!match(s, pat)) exit
      s = substr(s, RSTART + RLENGTH)
      if (substr(s, 1, 1) != "\"") { if (match(s, /^[A-Za-z0-9.+-]+/)) printf "%s", substr(s, 1, RLENGTH); exit }
      s = substr(s, 2); out = ""
      while (length(s) > 0) {
        c = substr(s, 1, 1)
        if (c == "\"") break
        if (c == "\\") {
          n = substr(s, 2, 1)
          if (n == "n") out = out "\n"; else if (n == "t") out = out "\t"; else if (n == "r") out = out "\r";
          else if (n == "u") { out = out "?"; s = substr(s, 5) }
          else out = out n
          s = substr(s, 3); continue
        }
        out = out c; s = substr(s, 2)
      }
      printf "%s", out
    }'
}

# nsit_json_str <text>: JSON string literal.
nsit_json_str() {
  local s="$1"
  s="${s//\\/\\\\}"; s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"; s="${s//$'\r'/\\r}"; s="${s//$'\t'/\\t}"
  s="$(printf '%s' "$s" | tr -d '\000-\010\013\014\016-\037')"
  printf '"%s"' "$s"
}
nsit_emit_context() {  # <event> <text>   (Claude Code keeps 10,000 characters of context; stay under it)
  local t="$2"
  [ "${#t}" -le 9000 ] || t="${t:0:8800}
(more rules than fit here: see .claude/nsit/INDEX.md)"
  set -- "$1" "$t"
  printf '{"hookSpecificOutput":{"hookEventName":%s,"additionalContext":%s}}\n' "$(nsit_json_str "$1")" "$(nsit_json_str "$2")"
}
nsit_emit_decision() {  # <allow|deny> <reason> [context]
  if [ -n "${3:-}" ]; then
    printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":%s,"permissionDecisionReason":%s,"additionalContext":%s}}\n' \
      "$(nsit_json_str "$1")" "$(nsit_json_str "$2")" "$(nsit_json_str "$3")"
  else
    printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":%s,"permissionDecisionReason":%s}}\n' \
      "$(nsit_json_str "$1")" "$(nsit_json_str "$2")"
  fi
}

# ---------- secrets ----------

# Values from .env files that look like secrets (key name says so, or the value looks random).
nsit_env_secrets() {
  local proj f line key val
  proj="$(nsit_project_dir)"
  find "$proj" -maxdepth 3 \( -name node_modules -o -name .git \) -prune -o -type f -name '.env*' ! -name '*.example' ! -name '*.sample' ! -name '*.template' ! -name '*.dist' -print 2>/dev/null |
  while IFS= read -r f; do
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line%$'\r'}"; line="${line#export }"
      case "$line" in \#*|'') continue ;; *=*) ;; *) continue ;; esac
      key="${line%%=*}"; val="${line#*=}"
      case "$val" in \"*) val="${val#\"}"; val="${val%%\"*}" ;; \'*) val="${val#\'}"; val="${val%%\'*}" ;; *) val="${val%% \#*}"; val="${val%%[[:space:]]}" ;; esac
      [ "${#val}" -ge 6 ] || continue
      # A plain word ("database", "github", "production") is a setting, unless the key says password or token.
      if printf '%s' "$val" | grep -Eq '^[a-z]+$' && ! printf '%s' "$key" | grep -Eqi 'pass|pwd|secret|token'; then continue; fi
      if printf '%s' "$key" | grep -Eqi 'key|token|secret|pass|pwd|auth|cred|private|dsn|cookie|session|signature|salt'; then printf '%s\n' "$val"; continue; fi
      if printf '%s' "$val" | grep -Eq '://[^/ ]*:[^/ ]*@'; then printf '%s\n' "$val"; continue; fi
      # Looks random: 12+ chars mixing letters and digits (plain words such as "production" stay).
      if [ "${#val}" -ge 12 ] && printf '%s' "$val" | grep -q '[0-9]' && printf '%s' "$val" | grep -q '[A-Za-z]'; then printf '%s\n' "$val"; fi
    done < "$f"
  done
}

# Redact secrets from stdin.
nsit_redact() {
  local text v
  text="$(cat)"
  while IFS= read -r v; do
    [ -n "$v" ] && text="${text//"$v"/[removed]}"
  done <<EOF
$(nsit_env_secrets)
EOF
  printf '%s' "$text" | sed -E \
    -e 's/-----BEGIN [A-Z ]*PRIVATE KEY-----.*/[removed]/' \
    -e 's/sk-(ant-|proj-)?[A-Za-z0-9_-]{16,}/[removed]/g' \
    -e 's/(sk|rk|pk)_(live|test)_[A-Za-z0-9]{8,}/[removed]/g' \
    -e 's/gh[pousr]_[A-Za-z0-9]{20,}/[removed]/g' \
    -e 's/github_pat_[A-Za-z0-9_]{20,}/[removed]/g' \
    -e 's/glpat-[A-Za-z0-9_-]{16,}/[removed]/g' \
    -e 's/npm_[A-Za-z0-9]{20,}/[removed]/g' \
    -e 's/xox[abprs]-[A-Za-z0-9-]{10,}/[removed]/g' \
    -e 's/(A3T[A-Z0-9]|AKIA|ASIA)[0-9A-Z]{16}/[removed]/g' \
    -e 's/AIza[0-9A-Za-z_-]{30,}/[removed]/g' \
    -e 's/eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{5,}/[removed]/g' \
    -e 's#(://[^/:@ ]+):[^/@ ]+@#\1:[removed]@#g' \
    -e 's/([Bb]earer )[A-Za-z0-9._~+/=-]{12,}/\1[removed]/g' \
    -e 's/(([Aa][Pp][Ii][_-]?[Kk][Ee][Yy]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Tt][Oo][Kk][Ee][Nn]|[Pp][Aa][Ss][Ss][Ww]([Oo][Rr])?[Dd]|[Pp][Ww][Dd]|[Cc][Oo][Nn][Tt][Rr][Aa][Ss][Ee][^ ]{1,2}[Aa]|[Cc][Ll][Aa][Vv][Ee])[A-Za-z0-9_]*[ ]*([=:]|[ ]+[Ii][Ss]:?|[ ]+[Ee][Ss]:?)[ ]*)[^ ,;]+/\1[removed]/g' \
    -e 's/((mysql|psql|mysqldump|mongo|mongosh|redis-cli)( [^ ]+)* -p)[^ ]+/\1[removed]/g' \
    -e 's/(--password[= ])[^ ]+/\1[removed]/g' \
    -e 's/(--(token|api-?key|secret|auth-token|access-token|client-secret|private-key)[= ]+)[^ ]+/\1[removed]/g' \
    -e 's/((docker|podman|sshpass|helm|oras|skopeo) ([^ ]+ ){0,4}-p ?)[^ -][^ ]*/\1[removed]/g' \
    -e 's/( -u ["'"'"']?[^ :"'"'"']+:)[^ "'"'"'@]+/\1[removed]/g' \
    -e 's/(sbp|sbs|shpat|shpss|dop_v1|vercel|pat|re)_[A-Za-z0-9_]{16,}/[removed]/g' |
  awk '{
    # Long random-looking tokens (24+ chars with upper, lower and digits, no slash): treat as secrets.
    n = split($0, w, " "); out = ""
    for (i = 1; i <= n; i++) {
      t = w[i]
      if (length(t) >= 24 && t ~ /[A-Z]/ && t ~ /[a-z]/ && t ~ /[0-9]/ && t !~ /\//) t = "[removed]"
      else if (length(t) == 40 && t ~ /^[A-Za-z0-9\/+]+$/ && t ~ /[A-Z]/ && t ~ /[a-z]/ && t ~ /[0-9]/) t = "[removed]"   # AWS secret keys
      # Hex keys of 32+ chars (a 40-char git sha stays). No regex intervals, for old awks.
      hx = t; gsub(/[^a-f0-9]/, " ", hx); m = split(hx, hp, " ")
      for (k = 1; k <= m; k++) if (length(hp[k]) >= 32 && length(hp[k]) != 40) { t = "[removed]"; break }
      out = (i == 1 ? t : out " " t)
    }
    print out
  }'
}

# ---------- rule files ----------

# Read one frontmatter field: nsit_field <key> <file>
nsit_field() { awk -v k="$1" 'NR==1&&$0!="---"{exit} NR>1&&/^---$/{exit} NR>1{i=index($0,": "); if(substr($0,1,i-1)==k){v=substr($0,i+2); sub(/^"/,"",v); sub(/"$/,"",v); gsub(/\\\\/,"\001",v); gsub(/\\"/,"\"",v); gsub(/\001/,"\\",v); print v; exit}}' "$2"; }

# All rules in one pass (fast with many rules). One line per rule, fields split by \037 (read with IFS=$'\037'):
#   file id status scope avoid until text why who when source violations
# nsit_load_rules [active|live|all]   (live = active and stale)
nsit_load_rules() {
  local dir want="${1:-active}"; dir="$(nsit_rules_dir)"
  set -- "$dir"/*.md
  [ -f "$1" ] || return 0
  awk -v want="$want" '
    function un(v) { sub(/^"/, "", v); sub(/"$/, "", v); gsub(/\\\\/, "\001", v); gsub(/\\"/, "\"", v); gsub(/\001/, "\\", v); gsub(/\t/, " ", v); return v }
    function flush() {
      if (fname == "" || fname ~ /\/INDEX\.md$/) return
      st = F["status"]
      if (want == "active" && st != "active") return
      if (want == "live" && st != "active" && st != "stale") return
      printf "%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\n", fname, F["id"], st, F["scope"], F["avoid"], F["until"], F["text"], F["why"], F["who"], F["when"], F["source"], F["violations"]
    }
    FNR == 1 { flush(); fname = FILENAME; split("", F); infm = ($0 == "---"); next }
    infm && /^---$/ { infm = 0; next }
    infm { i = index($0, ": "); if (i) F[substr($0, 1, i - 1)] = un(substr($0, i + 2)) }
    END { flush() }' "$@"
}

# Set (or add) one frontmatter field: nsit_set_field <file> <key> <value>
nsit_set_field() {
  local f="$1" k="$2" v="$3" tmp="$1.tmp.$$"
  awk -v k="$k" -v v="$v" '
    NR==1 { print; next }
    !done && /^---$/ { print k ": " v; print; done=1; next }
    !done && index($0, k ": ") == 1 { print k ": " v; done=1; next }
    { print }' "$f" > "$tmp" && mv "$tmp" "$f"
}

# Append a line to the body of a rule (its readable history).
nsit_note() { printf -- '- %s (%s)\n' "$2" "$(nsit_today)" >> "$1"; }

# Change status with a readable reason: nsit_set_status <file> <status> [reason]
nsit_set_status() {
  nsit_set_field "$1" status "$2"
  [ -z "${3:-}" ] || nsit_note "$1" "Status: $2. $3"
}

nsit_rule_files() {  # every rule file
  local f dir; dir="$(nsit_rules_dir)"
  for f in "$dir"/*.md; do
    [ -f "$f" ] || continue
    case "$f" in */INDEX.md) continue ;; esac
    printf '%s\n' "$f"
  done
}
nsit_live_rule_files() {  # active and stale rules (a stale rule can still be ended)
  local f
  nsit_rule_files | while IFS= read -r f; do
    case "$(nsit_field status "$f")" in active|stale) printf '%s\n' "$f" ;; esac
  done
}

nsit_active_rules() {
  local f
  nsit_rule_files | while IFS= read -r f; do [ "$(nsit_field status "$f")" = active ] && printf '%s\n' "$f"; done
}

# ---------- until: end conditions ----------
#   date:YYYY-MM-DD          ends the day after that date (local time)
#   branch-merged:NAME       ends when commits made on NAME after the rule was saved are merged into HEAD
#   file-exists:PATH         ends when PATH exists in the project
#   file-missing:PATH        ends when PATH no longer exists
#   text-present:PATH::TEXT  ends when TEXT appears in PATH (file or folder)
# save-rule.sh refuses anything else, so an end condition is never silently ignored.

nsit_until_normalize() {  # prints the normalized condition, or fails
  local c m d; c="$(printf '%s' "$1" | sed -E 's/^ +| +$//g')"
  [ -n "$c" ] || return 0
  case "$c" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) c="date:$c" ;;
    merged:*|branch:*) c="branch-merged:${c#*:}" ;;
  esac
  case "$c" in
    date:[0-9][0-9][0-9][0-9]-[0-1][0-9]-[0-3][0-9])
      m="${c:10:2}"; d="${c:13:2}"
      { [ "$m" -ge 1 ] 2>/dev/null && [ "$m" -le 12 ] && [ "$d" -ge 1 ] && [ "$d" -le 31 ]; } || return 1 ;;
    branch-merged:?*|file-exists:?*|file-missing:?*) ;;
    text-present:?*::?*) ;;
    *) return 1 ;;
  esac
  printf '%s' "$c"
}

# The tip of a branch: local, else origin's copy, else the tip remembered at the last check.
nsit_branch_tip() {  # <name> [remembered-sha]
  local proj; proj="$(nsit_project_dir)"
  git -C "$proj" rev-parse --verify -q "refs/heads/$1^{commit}" 2>/dev/null ||
    git -C "$proj" rev-parse --verify -q "refs/remotes/origin/$1^{commit}" 2>/dev/null ||
    { [ -n "${2:-}" ] && git -C "$proj" rev-parse --verify -q "$2^{commit}" 2>/dev/null; }
}

nsit_until_met() {  # <condition> [base-sha] [remembered-tip]
  local cond="$1" base="${2:-}" kept="${3:-}" kind arg p t proj tip
  kind="${cond%%:*}"; arg="${cond#*:}"
  [ "$kind" != "$cond" ] || return 1
  proj="$(nsit_project_dir)"
  case "$kind" in
    date) [[ "$(nsit_today)" > "$arg" ]] ;;
    branch-merged)
      # Working on the branch itself is not "merged".
      [ "$(git -C "$proj" rev-parse --abbrev-ref HEAD 2>/dev/null)" != "$arg" ] || return 1
      tip="$(nsit_branch_tip "$arg" "$kept")" || return 1
      [ -n "$tip" ] || return 1
      # Only work done after the rule counts: a branch with no commits of its own is not "merged".
      if [ -n "$base" ] && git -C "$proj" merge-base --is-ancestor "$tip" "$base" 2>/dev/null; then return 1; fi
      git -C "$proj" merge-base --is-ancestor "$tip" HEAD 2>/dev/null && return 0
      # Squash or rebase merge: merging the branch again would change nothing.
      t="$(git -C "$proj" merge-tree --write-tree HEAD "$tip" 2>/dev/null | head -n 1)"
      [ -n "$t" ] && [ "$t" = "$(git -C "$proj" rev-parse -q --verify 'HEAD^{tree}' 2>/dev/null)" ] ;;
    file-exists) [ -e "$proj/$arg" ] ;;
    file-missing) [ ! -e "$proj/$arg" ] ;;
    text-present)
      p="${arg%%::*}"; t="${arg#*::}"
      [ -e "$proj/$p" ] || return 1
      grep -rqF -- "$t" "$proj/$p" 2>/dev/null ;;
    *) return 1 ;;
  esac
}

# ---------- scope and paths ----------

# One glob to an anchored regex: `**` crosses folders, `*` and `?` do not.
nsit_glob_to_regex() { nsit_g2r "$1"; printf '%s' "$NSIT_RE"; }
nsit_g2r() {
  local g="$1" out="" i c n=${#1}
  for ((i=0;i<n;i++)); do
    c="${g:i:1}"
    case "$c" in
      '*')
        if [ "${g:i+1:1}" = '*' ]; then
          if [ "${g:i+2:1}" = '/' ]; then out+='(.*/)?'; i=$((i+2)); else out+='.*'; i=$((i+1)); fi
        else out+='[^/]*'; fi ;;
      '?') out+='[^/]' ;;
      '.'|'+'|'('|')'|'['|']'|'{'|'}'|'^'|'$'|'|'|'\') out+="\\$c" ;;
      *) out+="$c" ;;
    esac
  done
  NSIT_RE="^$out\$"
}

# Normalize a scope list: "src/api" or "src/api/" (a folder) -> "src/api/**"; "*.sql" -> "**/*.sql";
# absolute paths inside the project become relative; "all", "*", "**" mean the whole project (empty).
nsit_scope_normalize() {
  local scope="$1" proj g out="" IFS=','
  proj="$(nsit_project_dir)"
  set -f
  for g in $scope; do
    g="$(printf '%s' "$g" | sed -E 's/^ +| +$//g')"; [ -n "$g" ] || continue
    case "$g" in all|everywhere|'*'|'**'|'**/*'|.|./) out=""; break ;; esac
    case "$g" in tool:*) out="${out:+$out,}$g"; continue ;; esac
    g="${g#"$proj"/}"; g="${g#./}"
    case "$g" in
      */) g="${g}**" ;;
      \*.*) g="**/$g" ;;
      *[\*\?]*) ;;
      *) [ -d "$proj/$g" ] && g="$g/**" ;;
    esac
    out="${out:+$out,}$g"
  done
  set +f
  printf '%s' "$out"
}

# Words of a Bash command, with quote characters removed (a quoted path is still a path) and redirections
# split off ("2>/dev/null" -> "/dev/null").
nsit_cmd_words() { printf '%s' "$(nsit_strip_heredocs "$1")" | tr -d "\"'" | sed -E 's/[0-9]*>>?|<</ /g; s/[;&|()]/ /g'; }

# A command without the bodies of its heredocs (text written to a file is not a command).
nsit_strip_heredocs() {
  printf '%s\n' "$1" | awk '
    term != "" { if ($0 == term || $0 ~ ("^[\t ]*" term "$")) term = ""; next }
    { print; if (match($0, /<<-?[ ]*["\047]?[A-Za-z_][A-Za-z0-9_]*/)) { t = substr($0, RSTART, RLENGTH); gsub(/^<<-?[ ]*["\047]?/, "", t); term = t } }'
}

# Strip the worktree part of a path, so .claude/worktrees/<name>/src/x is treated as src/x.
nsit_rel_path() {
  local w="$1" proj="${NSIT_PROJ:-}"; [ -n "$proj" ] || proj="$(nsit_project_dir)"
  w="${w#"$proj"/}"; w="${w#./}"
  case "$w" in .claude/worktrees/*/*) w="${w#.claude/worktrees/*/}" ;; esac
  printf '%s' "$w"
}

# Does a scope apply to a tool call? nsit_scope_match <scope> <tool> <path> <command>
nsit_scope_match() { nsit_scope_match_w "$1" "$2" "$(nsit_words_of "$3" "$4")"; }

# The words to compare with scopes: the file path, and the words of a Bash command (relative to the project).
nsit_words_of() {  # <path> <command>
  local w out
  out="$(nsit_rel_path "$1")"
  set -f
  for w in $(nsit_cmd_words "$2"); do out="$out"$'\n'"$(nsit_rel_path "$w")"; done
  set +f
  printf '%s' "$out"
}

nsit_scope_match_w() {  # <scope> <tool> <words, one per line>
  local scope="$1" tool="$2" words="$3" g w rc=1 lt
  [ -n "${scope//[[:space:],]/}" ] || return 0
  lt="$(printf '%s' "$tool" | tr '[:upper:]' '[:lower:]')"
  local IFS=','
  set -f
  for g in $scope; do
    case "$g" in
      tool:*) [ "$(printf '%s' "${g#tool:}" | tr '[:upper:]' '[:lower:]')" = "$lt" ] && { rc=0; break; }; continue ;;
    esac
    nsit_g2r "$g"
    while IFS= read -r w; do
      [ -n "$w" ] || continue
      if [[ "$w" =~ $NSIT_RE ]]; then rc=0; break 2; fi
    done <<EOF
$words
EOF
  done
  set +f
  return $rc
}

# Is there any file or folder in the project matching this regex? Heavy folders are pruned; awk decides
# and pipefail is off in this subshell, so an early exit never turns a match into a "no".
nsit_any_path_matches() {
  local re="$1" proj; proj="$(nsit_project_dir)"
  (
    set +o pipefail 2>/dev/null
    cd "$proj" 2>/dev/null || exit 1
    if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
      git ls-files -co --exclude-standard 2>/dev/null | awk -F/ '{ print; p = ""; for (i = 1; i < NF; i++) { p = p (i > 1 ? "/" : "") $i; print p } }'
    else
      find . \( -name .git -o -name node_modules -o -name .venv -o -name venv -o -name dist -o -name build -o -name vendor -o -name target -o -name .next \) -prune -o -print 2>/dev/null | sed -e 's|^\./||'
    fi | awk -v re="$re" '$0 ~ re { found = 1; exit } END { exit found ? 0 : 1 }'
  )
}

# ---------- commands ----------

# Normalize one command segment: drop sudo, env assignments, leading paths, extra spaces, aliases.
nsit_cmd_norm() {
  local s="$1" first rest
  s="$(printf '%s' "$s" | tr '\t' ' ' | sed -E 's/  +/ /g; s/^ +| +$//g')"
  while :; do
    case "$s" in
      sudo\ *|command\ *|exec\ *|time\ *|nohup\ *|env\ *|then\ *|do\ *|else\ *|if\ *|while\ *|until\ *|!\ *|xargs\ *) s="${s#* }" ;;
      [A-Za-z_]*=*\ *) first="${s%% *}"; case "$first" in *=*) s="${s#* }" ;; *) break ;; esac ;;
      *) break ;;
    esac
  done
  first="${s%% *}"; rest=""; [ "$first" = "$s" ] || rest=" ${s#* }"
  first="${first##*/}"
  s="$first$rest"
  s="$(printf '%s' "$s" | sed -E 's/^(npm|pnpm|cnpm) (i|isntall)( |$)/\1 install\3/; s/^(npm|pnpm) t( |$)/\1 test\2/; s/^npm run-script /npm run /')"
  printf '%s' "$s"
}

# Split a command into normalized segments, one per line. Quoted text is removed first so a commit
# message never counts as a command; the body of `bash -c '...'` / `sh -c "..."` is inspected too.
nsit_cmd_segments() {
  local cmd inner nl=$'\n' sep seg
  cmd="$(nsit_strip_heredocs "$1")"
  inner="$(printf '%s' "$cmd" | sed -nE "s/.*(bash|sh|zsh) +-l?c +'([^']*)'.*/\\2/p; s/.*(bash|sh|zsh) +-l?c +\"([^\"]*)\".*/\\2/p")"
  cmd="$(printf '%s' "$cmd" | sed -E "s/'[^']*'/''/g; s/\"[^\"]*\"/\"\"/g")"
  [ -z "$inner" ] || cmd="$cmd$nl$inner"
  for sep in ';' '&' '|' '(' ')' '`' '{' '}'; do cmd="${cmd//"$sep"/$nl}"; done
  while IFS= read -r seg; do
    seg="$(nsit_cmd_norm "$seg")"
    [ -n "$seg" ] && printf '%s\n' "$seg"
  done <<EOF
$cmd
EOF
}

# Program of a command (normalized first word).
nsit_cmd_key() { local s; s="$(nsit_cmd_norm "$1")"; printf '%s' "${s%% *}"; }

# Is `avoid` a path glob (rather than a command)?
# Was this path ever part of the project? nsit_was_project_path <relative path>
nsit_was_project_path() {
  local p="${1%/}" proj top; proj="$(nsit_project_dir)"
  if git -C "$proj" rev-parse --git-dir >/dev/null 2>&1; then
    git -C "$proj" check-ignore -q "$p" 2>/dev/null && return 1
    [ -n "$(git -C "$proj" log -n 1 --format=%h -- "$p" 2>/dev/null)" ]
  else
    top="${p%%/*}"; [ -d "$proj/$top" ] || return 1
    case "${p##*/}" in *.*) return 0 ;; *) return 1 ;; esac
  fi
}

nsit_avoid_is_path() {
  local base="${1%/\*\*}"
  [ -n "$1" ] || return 1
  [ -e "$(nsit_project_dir)/$base" ] && return 0
  case "$1" in *" "*) return 1 ;; */*|*\**) return 0 ;; .*|*.[A-Za-z0-9]*) return 0 ;; esac
  return 1
}

# Does a Bash command run this file? (./x.sh, bash x.sh, sh scripts/x.sh, python3 x.py, source x.sh)
nsit_bash_runs_path() {  # <command> <cwd relative to the project> <path>
  local cmd seg w1 w2 nl=$'\n' sep p rel="$2" want="$3"
  cmd="$(nsit_strip_heredocs "$1" | sed -E "s/[\"']//g")"
  for sep in ';' '&' '|' '(' ')' '`'; do cmd="${cmd//"$sep"/$nl}"; done
  while IFS= read -r seg; do
    set -f; set -- $seg; set +f
    while [ $# -gt 0 ]; do case "$1" in sudo|env|then|do|else|time|exec|nohup|[A-Za-z_]*=*) shift ;; *) break ;; esac; done
    w1="${1:-}"; w2="${2:-}"
    if [ "$w1" = cd ]; then   # follow cd, so `cd scripts && bash reset-db.sh` is about scripts/reset-db.sh
      case "$w2" in /*) rel="$(nsit_rel_path "$w2")" ;; ''|.) ;; ..) rel="${rel%/*}"; [ "$rel" != "$2" ] || rel="" ;; *) rel="${rel:+$rel/}${w2%/}" ;; esac
      continue
    fi
    case "$w1" in bash|sh|zsh|source|.|python|python3|node|ruby|perl|deno|bun) w1="$w2" ;; esac
    [ -n "$w1" ] || continue
    case "$w1" in /*) p="$(nsit_rel_path "$w1")" ;; *) p="${w1#./}"; [ -z "$rel" ] || p="$rel/$p" ;; esac
    [ "$p" = "$want" ] && return 0
  done <<EOF
$cmd
EOF
  return 1
}

# Paths a Bash command writes to: arguments of file-changing programs and redirect targets.
# Reading (cat, grep, ls, git diff, eslint...) is not writing.
nsit_bash_write_targets() {  # <command> [cwd relative to the project]
  local cmd seg w prog sub dir="${2:-}" nl=$'\n' sep args d
  cmd="$(nsit_strip_heredocs "$1" | sed -E "s/[\"']//g")"
  # redirect targets anywhere
  printf '%s' "$cmd" | grep -oE '[0-9&]?>>?[ ]*[^ ;&|<>]+' | sed -E 's/^[0-9&]?>>?[ ]*//' | grep -vE '^(/dev/|&)' |
    while IFS= read -r w; do case "$w" in /*) printf '%s\n' "$w" ;; *) printf '%s\n' "${dir:+$dir/}$w" ;; esac; done
  for sep in ';' '&' '|' '(' ')' '`'; do cmd="${cmd//"$sep"/$nl}"; done
  while IFS= read -r seg; do
    seg="$(nsit_cmd_norm "$seg" | sed -E 's/[0-9&]?>>?[ ]*[^ ]+//g')"
    [ -n "$seg" ] || continue
    prog="${seg%% *}"; args="${seg#"$prog"}"
    case "$prog" in
      cd) d="$(printf '%s' "$args" | awk '{print $1}')"; d="${d%/}"
          case "$d" in /*) dir="$(nsit_rel_path "$d")" ;; ..) dir="${dir%/*}"; [ "$dir" != "${2:-}" ] || dir="" ;; ''|.) ;; *) dir="${dir:+$dir/}$d" ;; esac
          continue ;;
      rm|rmdir|unlink|mv|cp|tee|touch|truncate|ln|mkdir|chmod|chown|install|rsync|dd|patch|shred) ;;
      sed|perl) case " $args " in *" -i"*|*" -pi"*|*" --in-place"*) ;; *) continue ;; esac ;;
      git) sub="$(printf '%s' "$args" | awk '{print $1}')"
           case "$sub" in rm|mv|checkout|restore|clean|apply|am) args="${args#*"$sub"}" ;; *) continue ;; esac ;;
      *) continue ;;
    esac
    for w in $args; do
      case "$w" in -*|of=*) case "$w" in of=*) w="${w#of=}" ;; *) continue ;; esac ;; esac
      case "$w" in /*) printf '%s\n' "$w" ;; *) printf '%s\n' "${dir:+$dir/}$w" ;; esac
    done
  done <<EOF
$cmd
EOF
}

# Does an action repeat what a rule says to avoid? nsit_avoid_match <avoid> <tool> <path> <command>
# A command avoid ("npm install") matches a segment that starts with it, after normalization.
# A path avoid ("gen/**") matches Edit/Write paths and path words of Bash commands.
nsit_avoid_match() {
  local avoid="$1" tool="$2" path="$3" cmd="$4" seg a
  [ -n "$avoid" ] || return 1
  if nsit_avoid_is_path "$avoid"; then
    case "$tool" in
      Edit|Write|MultiEdit|NotebookEdit) nsit_scope_match_w "$(nsit_scope_normalize "$avoid")" "$tool" "$(nsit_rel_path "$path")" ;;
      Bash) local t base="${avoid%/\*\*}"
            case "$base" in *[\*\?]*) ;; *) [ -f "$(nsit_project_dir)/$base" ] && nsit_bash_runs_path "$cmd" "${NSIT_CWD_REL:-}" "$base" && return 0 ;; esac
            t="${NSIT_TARGETS-$(nsit_bash_write_targets "$cmd" "${NSIT_CWD_REL:-}")}"
            [ -n "${t//[[:space:]]/}" ] && nsit_scope_match_w "$(nsit_scope_normalize "$avoid")" Bash "$t" ;;
      *) return 1 ;;
    esac
    return
  fi
  [ "$tool" = "Bash" ] || return 1
  a="$(nsit_cmd_norm "$avoid")"
  # Same program, and every other word of the avoided command present (flags in any order;
  # -f and --force are the same flag).
  local ap="${a%% *}" arest w ok
  arest="$(printf '%s' "${a#"$ap"}" | sed -E 's/(^| )-f( |$)/\1--force\2/g')"
  while IFS= read -r seg; do
    [ -n "$seg" ] || continue
    [ "${seg%% *}" = "$ap" ] || continue
    seg=" $(printf '%s' "$seg" | sed -E 's/(^| )-f( |$)/\1--force\2/g') "
    ok=1
    for w in $arest; do case "$seg" in *" $w "*|*" $w="*) ;; *) ok=0; break ;; esac; done
    [ "$ok" = 1 ] && return 0
  done <<EOF
$(nsit_cmd_segments "$cmd")
EOF
  return 1
}

# ---------- similarity between rules ----------
# Prints similar | contradicts | related | none.
#   similar:      the same instruction again (same polarity, nearly the same words)
#   contradicts:  the same statement negated ("Use mocks in tests" / "Do not use mocks in tests"), the same
#                 code token allowed by one and forbidden by the other, or one known alternative swapped for
#                 another (npm/pnpm, tabs/spaces, 2/4, jest/vitest...)
#   related:      about the same thing but not clearly opposite: kept side by side, flagged for Claude to ask
nsit_relation() {
  NSIT_A="$1" NSIT_B="$2" awk '
    function norm(s) { s = tolower(s); gsub(/[\047]/, "", s); gsub(/`/, " ", s); gsub(/[^a-z0-9]+/, " ", s); return s }
    function codes(s, set,   t) { s = tolower(s); while (match(s, /[a-z0-9_@-]+[\/.][a-z0-9_\/.@-]*[a-z0-9]/)) { t = substr(s, RSTART, RLENGTH); set[t] = 1; s = substr(s, RSTART + RLENGTH) } }
    function words(s, set, neg,   n, i, a, w) {
      n = split(norm(s), a, " ")
      for (i = 1; i <= n; i++) {
        w = a[i]
        if (w ~ /^(not|never|no|dont|cant|wont|avoid|without|stop|nunca|evita|evitar|prohibido)$/) { neg[0] = 1; continue }
        set[w] = 1
      }
    }
    function stop(w) { return w ~ /^(the|a|an|to|for|of|in|on|at|with|and|or|is|be|use|uses|run|always|please|we|our|this|that|it|do|el|la|los|las|de|en|para|con|y|o|usa|usar|uses|siempre|un|una)$/ }
    function alt(w) { return w ~ /^([0-9]+|npm|pnpm|yarn|bun|deno|tabs|tab|spaces|space|jest|vitest|mocha|ava|zod|joi|yup|valibot|prettier|biome|eslint|single|double|camelcase|snakecase|kebabcase|english|spanish|ingles|espanol|rest|graphql|grpc|postgres|mysql|sqlite|mongo|pip|poetry|uv|conda|react|vue|svelte|axios|fetch|ky|true|false|on|off|main|master|develop|dev|cjs|esm|js|ts|javascript|typescript|tailwind|css|scss|sass)$/ }
    BEGIN {
      words(ENVIRON["NSIT_A"], A, nA); words(ENVIRON["NSIT_B"], B, nB)
      codes(ENVIRON["NSIT_A"], CA); codes(ENVIRON["NSIT_B"], CB)
      inter = 0; na = 0; nb = 0; onlyA = 0; onlyB = 0; shared = 0
      allalt = 1
      for (k in A) { na++; if (k in B) { inter++; if (!stop(k)) shared++ } else { onlyA++; if (!alt(k)) allalt = 0 } }
      for (k in B) { nb++; if (!(k in A)) { onlyB++; if (!alt(k)) allalt = 0 } }
      uni = na + nb - inter; j = (uni == 0) ? 0 : inter / uni
      negA = nA[0] + 0; negB = nB[0] + 0
      sharedcode = 0; for (k in CA) if (k in CB) sharedcode = 1
      # content words of each side (not stop words), and whether one side is all inside the other
      ca = 0; cb = 0; ina = 1; inb = 1
      for (k in A) if (!stop(k)) { ca++; if (!(k in B)) ina = 0 }
      for (k in B) if (!stop(k)) { cb++; if (!(k in A)) inb = 0 }
      if (negA != negB) {
        if (sharedcode || (onlyA + onlyB <= 1 && shared >= 1)) { print "contradicts"; exit }
        # "Never round money" vs "Always round money to cents": the negated one says no to all of the other
        if (shared >= 2 && ((negA && ca >= 2 && ina) || (negB && cb >= 2 && inb))) { print "contradicts"; exit }
        print (j >= 0.4 ? "related" : "none"); exit
      }
      if (onlyA + onlyB <= 1 && shared >= 1) { print "similar"; exit }
      if (j >= 0.85) { print "similar"; exit }
      if (!negA && onlyA >= 1 && onlyA <= 2 && onlyB >= 1 && onlyB <= 2 && shared >= 1 && allalt) { print "contradicts"; exit }
      if (onlyA <= 2 && onlyB <= 2 && shared >= 2) { print "related"; exit }
      print "none"
    }'
}

# ---------- index ----------

# Rebuild .claude/nsit/INDEX.md: the readable view of everything kept.
nsit_reindex() {
  local dir f st t w who when src sc un av out_a="" out_r="" n_a=0 n_r=0
  dir="$(nsit_rules_dir)"; [ -d "$dir" ] || return 0
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    st="$(nsit_field status "$f")"; t="$(nsit_field text "$f")"; w="$(nsit_field why "$f")"
    who="$(nsit_field who "$f")"; when="$(nsit_field when "$f")"; src="$(nsit_field source "$f")"
    sc="$(nsit_field scope "$f")"; un="$(nsit_field until "$f")"; av="$(nsit_field avoid "$f")"
    t="${t//|/\\|}"; w="${w//|/\\|}"; av="${av//|/\\|}"
    if [ "$st" = active ]; then
      n_a=$((n_a+1))
      out_a="$out_a| $t | ${w:-not given} | $who, $when, $src | ${sc:-whole project} | ${un:-no end condition} | ${av:+blocks \`$av\`} |"$'\n'
    else
      n_r=$((n_r+1))
      out_r="$out_r| $t | $st | $(grep -E '^- Status: ' "$f" | tail -n 1 | sed -E 's/^- Status: [a-z]+\. ?//') |"$'\n'
    fi
  done <<EOF
$(nsit_rule_files)
EOF
  {
    echo "# Project rules kept by never-say-it-twice"
    echo
    echo "Generated file, rebuilt on every change. Each rule lives in its own file in this folder."
    echo
    echo "## Active ($n_a)"
    echo
    echo "| Rule | Why | Said by, when, source | Applies to | Ends | Enforcement |"
    echo "|---|---|---|---|---|---|"
    printf '%s' "$out_a"
    echo
    echo "## Retired ($n_r)"
    echo
    echo "| Rule | Status | Reason |"
    echo "|---|---|---|"
    printf '%s' "$out_r"
  } > "$dir/INDEX.md"
}
