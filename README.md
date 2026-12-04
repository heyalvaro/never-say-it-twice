# nsit: project memory for Claude Code

`never-say-it-twice` is a Claude Code plugin that learns your project while you work. It keeps the decisions you
make in passing (who said it, when and why), notices when a rule stops being true, brings each rule back only where
it applies, learns from commands that failed, keeps the rules free of duplicates, and blocks an action once a rule
has been broken twice.

Plain bash and `jq`. No network calls and no model calls of its own.

## Install

From Claude Code:

```
/plugin marketplace add heyalvaro/never-say-it-twice
/plugin install never-say-it-twice@never-say-it-twice
```

Requirements: macOS or Linux, `bash` (3.2 or newer) and `jq` (`brew install jq` or `apt install jq`).

## What it does

| Job | How |
|---|---|
| Remember what was agreed, and why | A `UserPromptSubmit` hook spots decisions ("from now on…", "don't touch X until Y", "because…", also in Spanish) and asks Claude to record them with the `record-rule` skill. Each rule keeps `text`, `why`, `who`, `when` and `source`. A `SessionStart` hook brings the active rules back in the next session. |
| Know when a rule stops applying | Each rule can carry an `until` condition: `date:YYYY-MM-DD`, `branch-merged:NAME`, `file-exists:PATH`, `file-missing:PATH` or `text-present:PATH::TEXT`. When it is met, the rule becomes `expired`. A rule that points at paths, scripts or globs that no longer exist becomes `stale`. Both are checked at session start and before tool calls. |
| Apply a rule only where it belongs | `scope` is a list of path globs (`src/api/**`) or `tool:NAME`. A `PreToolUse` hook on Edit, Write and Bash injects only the rules whose scope matches the file or command at hand. |
| Learn from what went wrong | When a Bash command fails and the next command with the same program succeeds, the plugin saves the working command as a rule and the failed one as something to avoid. The same command failing three times in a row also becomes a reminder. |
| Keep the instructions clean | Before saving, a new rule is compared with the active rules of the same scope. A similar or contradictory one is marked `superseded` instead of left beside it. If the old line also lives in `CLAUDE.md`, the plugin proposes the edit; it never changes `CLAUDE.md` by itself. |
| Stop a rule being broken again | A rule can name an action to `avoid` (a command or a path glob). The first two violations remind; the next one is blocked with the reason. `avoid: npm install` does not catch `pnpm install`, and a rule never blocks outside its scope. |

## What it writes, and where

Everything stays inside the project you use it in:

- `.claude/nsit/<id>.md`: one rule per file, a small front matter block with `id`, `text`, `why`, `who`, `when`,
  `source`, `scope`, `until`, `avoid`, `status` (`active`, `expired`, `stale`, `superseded`), `superseded_by` and
  `violations`.
- `.claude/nsit/.pending/last`: the last failed Bash command, kept until the next command tells whether it was fixed.

Secrets are never kept: values from `.env` files and known key and token patterns are redacted before anything is
written. `CLAUDE.md` is only ever changed by you, from a proposal the plugin shows.

## Try it

From this repo, on any project of your own:

```bash
./try-plugin ~/some-project
```

1. Tell Claude a rule in passing: "From now on run `npm test` before committing, because CI is slow."
2. Start a new session: the rule comes back, with who said it, when and why.
3. Add a scoped rule ("never edit files in `gen/`, they are generated") and edit something in `src/`: the rule stays
   out. Try to edit `gen/` three times: the third attempt is blocked.
4. Look in `.claude/nsit/` to see what was kept.

## Development

- Plugin code: `solution/` (hooks in `solution/hooks/hooks.json`, scripts in `solution/scripts/`, skill in
  `solution/skills/record-rule/`).
- Tests: `bash tests/<name>.sh`, one per job plus an end to end flow. They run on Linux and macOS in CI.
- `./check` checks the repo before hand-in.

## Limits

- Decision detection uses patterns, not a model: unusual phrasing can be missed, and Claude decides what to record.
- Similarity between rules is word based (Jaccard), so a contradiction phrased very differently may not be caught.
- A failed command and its fix are paired by program name only (the next successful command with the same program).
