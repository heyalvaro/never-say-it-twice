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
nsit_today() { date -u +%Y-%m-%d; }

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
nsit_emit_context() {  # <event> <text>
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
  find "$proj" -maxdepth 3 \( -name node_modules -o -name .git \) -prune -o -type f -name '.env*' -print 2>/dev/null |
  while IFS= read -r f; do
    while IFS= read -r line || [ -n "$line" ]; do
      line="${line%$'\r'}"; line="${line#export }"
      case "$line" in \#*|'') continue ;; *=*) ;; *) continue ;; esac
      key="${line%%=*}"; val="${line#*=}"
      case "$val" in \"*) val="${val#\"}"; val="${val%%\"*}" ;; \'*) val="${val#\'}"; val="${val%%\'*}" ;; *) val="${val%% \#*}"; val="${val%%[[:space:]]}" ;; esac
      [ "${#val}" -ge 6 ] || continue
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
    -e 's/(--password[= ])[^ ]+/\1[removed]/g' |
  awk '{
    # Long random-looking tokens (24+ chars with upper, lower and digits, no slash): treat as secrets.
    n = split($0, w, " "); out = ""
    for (i = 1; i <= n; i++) {
      t = w[i]
      if (length(t) >= 24 && t ~ /[A-Z]/ && t ~ /[a-z]/ && t ~ /[0-9]/ && t !~ /\//) t = "[removed]"
      else if (length(t) == 40 && t ~ /^[A-Za-z0-9\/+]+$/ && t ~ /[A-Z]/ && t ~ /[a-z]/ && t ~ /[0-9]/) t = "[removed]"   # AWS secret keys
      out = (i == 1 ? t : out " " t)
    }
    print out
  }'
}

# ---------- rule files ----------

# Read one frontmatter field: nsit_field <key> <file>
nsit_field() { awk -v k="$1" 'NR==1&&$0!="---"{exit} NR>1&&/^---$/{exit} NR>1{i=index($0,": "); if(substr($0,1,i-1)==k){v=substr($0,i+2); gsub(/^"|"$/,"",v); gsub(/\\"/,"\"",v); print v; exit}}' "$2"; }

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
nsit_active_rules() {
  local f
  nsit_rule_files | while IFS= read -r f; do [ "$(nsit_field status "$f")" = active ] && printf '%s\n' "$f"; done
}

# ---------- until: end conditions ----------
#   date:YYYY-MM-DD          ends the day after that date (UTC)
#   branch-merged:NAME       ends when commits made on NAME after the rule was saved are merged into HEAD
#   file-exists:PATH         ends when PATH exists in the project
#   file-missing:PATH        ends when PATH no longer exists
#   text-present:PATH::TEXT  ends when TEXT appears in PATH (file or folder)
# save-rule.sh refuses anything else, so an end condition is never silently ignored.

nsit_until_normalize() {  # prints the normalized condition, or fails
  local c; c="$(printf '%s' "$1" | sed -E 's/^ +| +$//g')"
  [ -n "$c" ] || return 0
  case "$c" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) c="date:$c" ;;
    merged:*|branch:*) c="branch-merged:${c#*:}" ;;
  esac
  case "$c" in
    date:[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
    branch-merged:?*|file-exists:?*|file-missing:?*) ;;
    text-present:?*::?*) ;;
    *) return 1 ;;
  esac
  printf '%s' "$c"
}

nsit_until_met() {  # <condition> [base-sha]
  local cond="$1" base="${2:-}" kind arg p t proj tip
  kind="${cond%%:*}"; arg="${cond#*:}"
  [ "$kind" != "$cond" ] || return 1
  proj="$(nsit_project_dir)"
  case "$kind" in
    date) [[ "$(nsit_today)" > "$arg" ]] ;;
    branch-merged)
      tip="$(git -C "$proj" rev-parse --verify -q "refs/heads/$arg^{commit}" 2>/dev/null)" || return 1
      [ -n "$tip" ] || return 1
      git -C "$proj" merge-base --is-ancestor "$tip" HEAD 2>/dev/null || return 1
      # Only work done after the rule counts: a fresh branch with no commits of its own is not "merged".
      if [ -n "$base" ]; then ! git -C "$proj" merge-base --is-ancestor "$tip" "$base" 2>/dev/null; else return 0; fi ;;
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
nsit_glob_to_regex() {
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
  printf '^%s$' "$out"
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

# Words of a Bash command, without quoted text.
nsit_cmd_words() { printf '%s' "$1" | sed -E "s/\"[^\"]*\"//g; s/'[^']*'//g"; }

# Does a scope apply to a tool call? nsit_scope_match <scope> <tool> <path> <command>
nsit_scope_match() {
  local scope="$1" tool="$2" path="$3" cmd="$4" proj g re w rc=1 words
  [ -n "${scope//[[:space:],]/}" ] || return 0
  proj="$(nsit_project_dir)"
  words="$path"
  local IFS=$' \t\n'
  for w in $(nsit_cmd_words "$cmd"); do words="$words"$'\n'"$w"; done
  IFS=','
  set -f
  for g in $scope; do
    case "$g" in
      tool:*) [ "$(printf '%s' "${g#tool:}" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$tool" | tr '[:upper:]' '[:lower:]')" ] && { rc=0; break; }; continue ;;
    esac
    re="$(nsit_glob_to_regex "$g")"
    while IFS= read -r w; do
      [ -n "$w" ] || continue
      w="${w#"$proj"/}"; w="${w#./}"
      if [[ "$w" =~ $re ]]; then rc=0; break 2; fi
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
      sudo\ *|command\ *|exec\ *|time\ *|nohup\ *|env\ *) s="${s#* }" ;;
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
  local cmd="$1" inner nl=$'\n' sep seg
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

nsit_avoid_is_path() { case "$1" in *" "*) return 1 ;; */*|*\**) return 0 ;; *) return 1 ;; esac; }

# Does an action repeat what a rule says to avoid? nsit_avoid_match <avoid> <tool> <path> <command>
# A command avoid ("npm install") matches a segment that starts with it, after normalization.
# A path avoid ("gen/**") matches Edit/Write paths and path words of Bash commands.
nsit_avoid_match() {
  local avoid="$1" tool="$2" path="$3" cmd="$4" seg a
  [ -n "$avoid" ] || return 1
  if nsit_avoid_is_path "$avoid"; then
    [ "$tool" = Read ] && return 1
    nsit_scope_match "$(nsit_scope_normalize "$avoid")" "$tool" "$path" "$cmd"
    return
  fi
  [ "$tool" = "Bash" ] || return 1
  a="$(nsit_cmd_norm "$avoid")"
  while IFS= read -r seg; do
    [ -n "$seg" ] || continue
    [ "$seg" = "$a" ] && return 0
    case "$seg" in "$a "*) return 0 ;; esac
  done <<EOF
$(nsit_cmd_segments "$cmd")
EOF
  return 1
}

# ---------- similarity between rules ----------
# Prints similar | contradicts | none.
#   similar:      same polarity, word overlap >= 0.6
#   contradicts:  opposite polarity with overlap >= 0.4, or an affirmative choice that swaps one or two
#                 words while sharing a content word ("Use npm for installs" vs "Use pnpm for installs").
#                 Two prohibitions about different things ("no mocks in tests", "no any types in tests")
#                 are different rules, never merged.
nsit_relation() {
  NSIT_A="$1" NSIT_B="$2" awk '
    function norm(s) { s = tolower(s); gsub(/[\047]/, "", s); gsub(/`/, " ", s); gsub(/[^a-z0-9]+/, " ", s); return s }
    function words(s, set, neg,   n, i, a, w) {
      n = split(norm(s), a, " ")
      for (i = 1; i <= n; i++) {
        w = a[i]
        if (w ~ /^(not|never|no|dont|cant|wont|avoid|without|stop|nunca|evita|evitar)$/) { neg[0] = 1; continue }
        set[w] = 1
      }
    }
    function stop(w) { return w ~ /^(the|a|an|to|for|of|in|on|at|with|and|or|is|be|use|run|always|please|we|our|this|that|it|el|la|los|las|de|en|para|con|y|o|usa|usar|siempre|un|una)$/ }
    BEGIN {
      words(ENVIRON["NSIT_A"], A, nA); words(ENVIRON["NSIT_B"], B, nB)
      inter = 0; na = 0; nb = 0; onlyA = 0; onlyB = 0; shared = 0
      for (k in A) { na++; if (k in B) { inter++; if (!stop(k)) shared++ } else onlyA++ }
      for (k in B) { nb++; if (!(k in A)) onlyB++ }
      uni = na + nb - inter; j = (uni == 0) ? 0 : inter / uni
      negA = nA[0] + 0; negB = nB[0] + 0
      if (negA != negB) { print (j >= 0.4 ? "contradicts" : "none"); exit }
      if (negA) { print ((j >= 0.6 && onlyA <= 1 && onlyB <= 1 && (onlyA + onlyB) <= 1) ? "similar" : "none"); exit }
      if (j >= 0.75) { print "similar"; exit }
      if (onlyA >= 1 && onlyA <= 2 && onlyB >= 1 && onlyB <= 2 && shared >= 1) { print "contradicts"; exit }
      print (j >= 0.6 ? "similar" : "none")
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
