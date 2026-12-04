#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"; S="$root/solution/scripts"
t="$(mktemp -d)"; export CLAUDE_PROJECT_DIR="$t"; cd "$t"
d="$t/.claude/nsit"
save() { "$S/save-rule.sh" --text "$1" --why "r" --scope "${2:-}" 2>"$t/err" >/dev/null; }
st() { grep -l "^status: $1" "$d"/*.md 2>/dev/null | wc -l | tr -d ' '; }

# Similar rule in the same scope replaces the old one.
save "Run the tests with pnpm test before every commit"
save "Run the tests with pnpm test before each commit"
[ "$(st active)" = 1 ] && [ "$(st superseded)" = 1 ] || { echo "FAIL similar not replaced"; exit 1; }
old="$(grep -l '^status: superseded' "$d"/*.md)"
grep -q '^superseded_by: ' "$old" || { echo "FAIL no superseded_by"; exit 1; }
newid="$(basename "$(grep -l '^status: active' "$d"/*.md)" .md)"
grep -q "^superseded_by: $newid\$" "$old" || { echo "FAIL superseded_by wrong"; exit 1; }

# Contradictory rule marks the old one superseded.
save "Use npm for installing packages"
save "Never use npm for installing packages"
grep -l '^text: "Use npm' "$d"/*.md | xargs grep -q '^status: superseded' || { echo "FAIL contradiction"; exit 1; }

# Different scope never replaces; unrelated text never replaces.
before="$(st active)"
save "Never use npm for installing packages" "docs/**"
[ "$(st active)" = $((before+1)) ] || { echo "FAIL other scope replaced"; exit 1; }
before="$(st active)"
save "Keep API responses under 200ms"
[ "$(st active)" = $((before+1)) ] || { echo "FAIL unrelated replaced"; exit 1; }
# Similar word sets but different tool (pnpm vs npm install) must not be conflated.
save "Install dependencies with pnpm install"
before="$(st active)"
save "Deploy the staging site with make deploy"
[ "$(st active)" = $((before+1)) ] || { echo "FAIL deploy replaced"; exit 1; }

# Same wording but a different backticked path or command is another rule.
save 'Never edit `src/real.ts` by hand'
before="$(st active)"
save 'Never edit `src/gone.ts` by hand'
[ "$(st active)" = $((before+1)) ] || { echo "FAIL different path replaced"; exit 1; }

# CLAUDE.md proposal: printed, never applied.
printf '# Rules\n- Keep logs in /var/log/app\n' > "$t/CLAUDE.md"
cp "$t/CLAUDE.md" "$t/CLAUDE.md.bak"
save "Keep logs in /var/log/app"
save "Never keep logs in /var/log/app"
grep -q '^PROPOSAL: ' "$t/err" || { echo "FAIL no proposal"; cat "$t/err"; exit 1; }
cmp -s "$t/CLAUDE.md" "$t/CLAUDE.md.bak" || { echo "FAIL CLAUDE.md edited"; exit 1; }
echo "PASS m5_clean"
