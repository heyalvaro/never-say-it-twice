---
name: record-rule
description: Record a lasting decision, preference, prohibition, correction or lesson from a failure so it is remembered (with who, when and why) in later sessions. Use when the user says things like "from now on", "we decided", "never", "don't touch X until Y", "instead of", or corrects how the project works.
---

# Keep a project rule

Run the plugin script with Bash, one rule per call, as a single command (no `&&`, no pipes), so it runs
without a permission prompt. Use the absolute paths given at session start and pass `--project` with the
project root. Put every value in single quotes; write an apostrophe as ’. Leave out the flags you do not need.

```
bash "<plugin>/scripts/save-rule.sh" --project '<project root>' \
  --text '<the rule, one short imperative line>' \
  --why '<the reason the user gave; leave out if none, never invent one>' \
  --who '<the person who decided, if named (Ana, the tech lead); else leave out>' \
  --quote '<the user’s own words, short>' \
  --scope '<where it applies>' --until '<when it ends>' --avoid '<what to block>'
```

## Fields

- `--scope`: where the rule applies: a folder or file that exists (`src/legacy`, read as `src/legacy/**`),
  a glob (`src/api/**`, `*.sql`, `src/payments/**` for a folder that does not exist yet), or `tool:Bash` for
  rules about commands. Leave out for the whole project. Anything else is refused (exit 65).
- `--until`: when the rule ends by itself. One of `date:YYYY-MM-DD` (a future date; ends the day after),
  `branch-merged:NAME`, `file-exists:PATH`, `file-missing:PATH`, `text-present:PATH::TEXT`. Anything else is
  refused (exit 65) with these examples. If there is no checkable end, leave it out.
- `--avoid`: only for prohibitions. The exact command (`npm install`, `git push --force`), a path glob
  (`gen/**`), a file (`CHANGELOG.md`) or a script (`scripts/reset-db.sh`, which blocks running it too).
  While the rule is active, that action is denied inside the rule's scope, with the reason.
- `--source`: defaults to `user message`. Use `correction` or `command failure` for lessons.

## After saving

- The script prints what was kept. Tell the user in one line.
- Exit 65: fix the value as the message says and run it again.
- `Already kept`: the same rule existed; it was updated. A rule that blocks something keeps its block and
  end condition; changing those is the user's call.
- `Replaced older rule`: the same rule in other words, or a clear contradiction, retired the old one. A
  restatement keeps the old rule's scope, end condition and block unless you gave new ones.
- `POSSIBLE CONFLICT`: both rules are kept. Ask the user whether the new one replaces the old one.
- `PROPOSAL:` points at a CLAUDE.md line that repeats or contradicts the new rule. Show the user the
  replacement and, if they agree, update that line, so the project keeps one instruction instead of two.

## When a rule blocks you

Do not look for another way to do the same thing. Tell the user what you needed and why. Only the user ends
a rule: `nsit.sh end <id> '<reason>'` asks for their permission.

## Other commands

- `nsit.sh list` shows active and stale rules with ids (`--all` also retired ones).
- `nsit.sh dismiss` when a message that looked like a rule was not one.

Never put secrets, tokens, passwords or `.env` values in any field. Known patterns are redacted, but do not
rely on it.
