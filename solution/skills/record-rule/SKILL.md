---
name: record-rule
description: Record a lasting decision, preference, prohibition, correction or lesson from a failure so it is remembered (with who, when and why) in later sessions, and end rules that no longer apply. Use when the user says things like "from now on", "we decided", "never", "don't touch X until Y", "instead of", corrects how the project works, or says something is merged or no longer needed.
---

# Keep a project rule

Run the plugin script with Bash, one rule per call. Use the absolute paths given at session start
(`.../scripts/save-rule.sh`, `.../scripts/nsit.sh`) and pass `--project` with the project root.

```
bash "<plugin>/scripts/save-rule.sh" --project "<project root>" \
  --text "<the rule, one short imperative line>" \
  --why "<the reason the user gave; empty if none, never invented>" \
  --who "<the person who decided, if named (\"Ana\", \"the tech lead\"); else user>" \
  --quote "<the user's own words, short>" \
  --scope "<where it applies>" --until "<when it ends>" --avoid "<what to block>"
```

## Fields

- `--scope`: where the rule applies. Folder globs separated by commas (`src/api/**`, `**/*.sql`), a folder
  (`src/legacy`, read as `src/legacy/**`), or `tool:Bash` for rules about commands. Empty means the whole
  project. Scoped rules are only shown when work touches that place.
- `--until`: when the rule ends by itself. One of:
  - `date:YYYY-MM-DD` (ends the day after)
  - `branch-merged:NAME` (ends when the work on that branch is merged)
  - `file-exists:PATH` / `file-missing:PATH`
  - `text-present:PATH::TEXT`
  Anything else is refused with these examples. If the end has no checkable condition, leave it empty
  and end the rule later with `nsit.sh end`.
- `--avoid`: only for prohibitions. The exact command (`npm install`, `git push --force`) or a path glob
  (`gen/**`). While the rule is active, that action is blocked inside the rule's scope, with the reason.
- `--source`: defaults to `user message`. Use `correction` or `command failure` for lessons.

## After saving

- The script prints what was kept. Tell the user in one line.
- `Replaced older rule` means a contradicting or repeated rule was retired automatically.
- `PROPOSAL:` lines point at CLAUDE.md lines that repeat or contradict the new rule. Show the user the
  replacement and update that line, so the project keeps one instruction instead of two.

## Other commands

- `nsit.sh list` shows the active rules with ids.
- `nsit.sh end <id or words> "<reason>"` ends a rule now (branch merged, the user said so, it was wrong).
- `nsit.sh dismiss` when a message that looked like a rule was not one.

Never put secrets, tokens, passwords or `.env` values in any field. Known patterns are redacted, but do not
rely on it.
