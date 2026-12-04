#!/usr/bin/env bash
# Shared helpers for the never-say-it-twice plugin.

nsit_project_dir() { printf '%s' "${CLAUDE_PROJECT_DIR:-$PWD}"; }
nsit_rules_dir() { printf '%s/.claude/nsit' "$(nsit_project_dir)"; }

# Redact secrets from stdin: known token patterns, plus any value found in .env files.
nsit_redact() {
  local text; text="$(cat)"
  local f line val
  for f in "$(nsit_project_dir)"/.env "$(nsit_project_dir)"/.env.*; do
    [ -f "$f" ] || continue
    while IFS= read -r line; do
      case "$line" in \#*|'') continue ;; esac
      val="${line#*=}"; val="${val%\"}"; val="${val#\"}"; val="${val%\'}"; val="${val#\'}"
      [ "${#val}" -ge 6 ] && text="${text//"$val"/[removed]}"
    done < "$f"
  done
  printf '%s' "$text" | sed -E \
    -e 's/-----BEGIN [A-Z ]*PRIVATE KEY-----.*/[removed]/' \
    -e 's/sk-[A-Za-z0-9_-]{16,}/[removed]/g' \
    -e 's/gh[pousr]_[A-Za-z0-9]{20,}/[removed]/g' \
    -e 's/github_pat_[A-Za-z0-9_]{20,}/[removed]/g' \
    -e 's/xox[abprs]-[A-Za-z0-9-]{10,}/[removed]/g' \
    -e 's/AKIA[0-9A-Z]{16}/[removed]/g' \
    -e 's/AIza[0-9A-Za-z_-]{30,}/[removed]/g' \
    -e 's/eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{5,}/[removed]/g' \
    -e 's/([Bb]earer )[A-Za-z0-9._~+/=-]{16,}/\1[removed]/g' \
    -e 's/(([Aa][Pp][Ii][_-]?[Kk][Ee][Yy]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Tt][Oo][Kk][Ee][Nn]|[Pp][Aa][Ss][Ss][Ww]([Oo][Rr])?[Dd]|[Pp][Ww][Dd])[A-Za-z0-9_]*[ ]*[=:][ ]*)[^ ,;]+/\1[removed]/g'
}

# Read one frontmatter field of a rule file: nsit_field <key> <file>
nsit_field() { awk -v k="$1" 'NR>1&&/^---$/{exit} NR>1{i=index($0,": "); if(substr($0,1,i-1)==k){v=substr($0,i+2); gsub(/^"|"$/,"",v); gsub(/\\"/,"\"",v); print v; exit}}' "$2"; }

# Set the status of a rule file: nsit_set_status <file> <status>
nsit_set_status() {
  local tmp="$1.tmp.$$"
  awk -v st="$2" '!d && /^status: /{print "status: " st; d=1; next} {print}' "$1" > "$tmp" && mv "$tmp" "$1"
}

# Strict `until` grammar (exit 0 = the end condition is met, so the rule is over):
#   date:YYYY-MM-DD        today (UTC) is after that date
#   branch-merged:NAME     local branch NAME exists and is merged into HEAD
#   file-exists:PATH       PATH exists in the project
#   file-missing:PATH      PATH does not exist in the project
#   text-present:PATH::TXT TXT (fixed string) appears in PATH (file or directory)
# Anything else, or any error, counts as "not met": a broken condition never ends a rule.
nsit_until_met() {
  local cond="$1" kind arg p t
  kind="${cond%%:*}"; arg="${cond#*:}"
  [ "$kind" != "$cond" ] || return 1
  local proj; proj="$(nsit_project_dir)"
  case "$kind" in
    date)
      [[ "$arg" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
      [[ "$(date -u +%Y-%m-%d)" > "$arg" ]] ;;
    branch-merged)
      [ -n "$arg" ] || return 1
      git -C "$proj" rev-parse --verify -q "refs/heads/$arg" >/dev/null 2>&1 || return 1
      git -C "$proj" merge-base --is-ancestor "refs/heads/$arg" HEAD 2>/dev/null ;;
    file-exists) [ -n "$arg" ] && [ -e "$proj/$arg" ] ;;
    file-missing) [ -n "$arg" ] && [ ! -e "$proj/$arg" ] ;;
    text-present)
      p="${arg%%::*}"; t="${arg#*::}"
      [ "$p" != "$arg" ] && [ -n "$p" ] && [ -n "$t" ] && [ -e "$proj/$p" ] || return 1
      grep -rqF -- "$t" "$proj/$p" 2>/dev/null ;;
    *) return 1 ;;
  esac
}

# Convert one scope glob to an anchored regex: `**` crosses directories, `*` and `?` do not.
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

# Does a rule scope apply to this tool call? nsit_scope_match <scope> <tool> <path> <command>
# scope is comma-separated; empty = whole project. Entries: `tool:NAME` (tool name, case-insensitive)
# or a path glob (relative to the project; matched against file_path for Edit/Write, and against
# every path-like word of a Bash command).
nsit_scope_match() {
  local scope="$1" tool="$2" path="$3" cmd="$4" proj g re w
  [ -n "${scope//[[:space:],]/}" ] || return 0
  proj="$(nsit_project_dir)"
  local -a words=()
  if [ -n "$path" ]; then words+=("$path"); fi
  for w in $cmd; do words+=("$w"); done
  local IFS=',' rc=1 noglob=0
  case $- in *f*) noglob=1 ;; esac
  set -f   # scope globs must not expand against the cwd
  for g in $scope; do
    g="$(printf '%s' "$g" | sed -E 's/^ +| +$//g')"; [ -n "$g" ] || continue
    case "$g" in
      tool:*) [ "$(printf '%s' "${g#tool:}" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$tool" | tr '[:upper:]' '[:lower:]')" ] && { rc=0; break; }; continue ;;
    esac
    g="${g#./}"; re="$(nsit_glob_to_regex "$g")"
    for w in "${words[@]+"${words[@]}"}"; do
      w="${w#\"}"; w="${w%\"}"; w="${w#\'}"; w="${w%\'}"
      w="${w#"$proj"/}"; w="${w#./}"
      [[ "$w" =~ $re ]] && { rc=0; break 2; }
    done
  done
  [ "$noglob" = 1 ] || set +f
  return $rc
}

# Program of a Bash command (first word, no directory): pairs a failed command with its fix.
nsit_cmd_key() {
  local a
  read -r a _ <<<"$1"
  [ -n "$a" ] || return 0
  basename -- "$a" | tr -c 'A-Za-z0-9_\n-' '_' | cut -c1-60
}

# Relation between a new rule text and an old one: prints similar | contradicts | none.
#   similar:      word overlap (Jaccard) >= 0.6 and both negated or both not negated
#   contradicts:  one is negated (not, never, dont, avoid...) and the other is not, with overlap >= 0.4
#                 over the remaining (content) words
nsit_relation() {
  NSIT_A="$1" NSIT_B="$2" awk '
    function words(s, set, neg,   n, i, a, w, c) {
      s = tolower(s); gsub(/[\047`]/, "", s); gsub(/[^a-z0-9]+/, " ", s)
      n = split(s, a, " "); c = 0
      for (i = 1; i <= n; i++) {
        w = a[i]
        if (w ~ /^(not|never|no|dont|cant|wont|avoid|without|stop|nunca)$/) { neg[0] = 1; continue }
        if (!(w in set)) { set[w] = 1; c++ }
      }
      return c
    }
    function jacc(x, y,   k, inter, uni, nx, ny) {
      inter = 0; nx = 0; ny = 0
      for (k in x) { nx++; if (k in y) inter++ }
      for (k in y) ny++
      uni = nx + ny - inter
      return uni == 0 ? 0 : inter / uni
    }
    # Backticked fragments (paths, commands) joined in order: different fragments mean a different rule.
    function ticks(s,   r, p, q) {
      r = ""
      while ((p = index(s, "`")) > 0) {
        s = substr(s, p + 1); q = index(s, "`")
        if (q == 0) break
        r = r "|" substr(s, 1, q - 1); s = substr(s, q + 1)
      }
      return r
    }
    BEGIN {
      if (ticks(ENVIRON["NSIT_A"]) != ticks(ENVIRON["NSIT_B"])) { print "none"; exit }
      words(ENVIRON["NSIT_A"], A, negA); words(ENVIRON["NSIT_B"], B, negB)
      j = jacc(A, B)
      if ((negA[0] + 0) != (negB[0] + 0)) print (j >= 0.4 ? "contradicts" : "none")
      else print (j >= 0.6 ? "similar" : "none")
    }'
}

# Mark a rule superseded: nsit_supersede <file> <new-id>
nsit_supersede() {
  local tmp="$1.tmp.$$"
  awk -v by="$2" '!d && /^status: /{print "status: superseded"; print "superseded_by: " by; d=1; next} {print}' "$1" > "$tmp" && mv "$tmp" "$1"
}

# Increment the violations counter of a rule file and print the new value.
nsit_bump_violations() {
  local v tmp="$1.tmp.$$"
  v="$(nsit_field violations "$1")"; case "$v" in ''|*[!0-9]*) v=0 ;; esac
  v=$((v+1))
  awk -v v="$v" '!d && /^violations: /{print "violations: " v; d=1; next} {print}' "$1" > "$tmp" && mv "$tmp" "$1"
  printf '%s' "$v"
}

# Does an action repeat what a rule says to avoid? nsit_avoid_match <avoid> <tool> <path> <command>
# Bash: `avoid` is command text; it must start the command or follow a separator (; & | ( `), then end
# or be followed by a space. So `npm install` matches `cd x && npm install y`, never `pnpm install`.
# Other tools: `avoid` is a path glob, matched against file_path.
nsit_avoid_match() {
  local avoid="$1" tool="$2" path="$3" cmd="$4" segs seg sep nl=$'\n'
  [ -n "$avoid" ] || return 1
  if [ "$tool" = "Bash" ]; then
    segs="$cmd"
    for sep in ';' '&' '|' '(' ')' '`'; do segs="${segs//"$sep"/$nl}"; done
    while IFS= read -r seg; do
      seg="${seg#"${seg%%[![:space:]]*}"}"
      [ "$seg" = "$avoid" ] && return 0
      case "$seg" in "$avoid "*) return 0 ;; esac
    done <<<"$segs"
    return 1
  fi
  [ -n "$path" ] || return 1
  nsit_scope_match "$avoid" "$tool" "$path" ""
}
