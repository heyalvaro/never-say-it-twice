# nsit: project memory for Claude Code that enforces itself

`never-say-it-twice` is a Claude Code plugin for the moment you catch yourself typing the same correction again.
It keeps the decisions you make in passing (who said it, when, why, and your exact words), ends them when their
condition is met, shows each rule only where it applies, learns the project's real commands from failures, keeps
the rules free of duplicates and contradictions, and **blocks** an action that breaks a rule instead of reminding
Claude once more.

Plain bash. `jq` is used when present, never required. No network calls, no model calls. Known secret patterns are removed before anything is written.

## Why

Memory files are advice: Claude reads `CLAUDE.md` and still forgets half of it in a long session, and nothing tells
you when a line in it stopped being true. nsit treats each rule as a small record with a reason, an owner, a place
where it applies and an end, and uses hooks (which always run) where advice is not enough.

## Install

```
/plugin marketplace add heyalvaro/never-say-it-twice
/plugin install never-say-it-twice@never-say-it-twice
```

Requirements: macOS or Linux, `bash` 3.2 or newer, `git` (optional, for branch and rename checks).

## What it does

| Job | How |
|---|---|
| Remember what was agreed, and why | A `UserPromptSubmit` hook spots decisions in English and Spanish ("from now on", "we agreed with Ana", "hold off on X till Y", "no toques...") and gives Claude the exact command to record one. For clear decisions ("from now on", "we agreed", "always/never ..."), if Claude forgets, the `Stop` hook asks once to record or dismiss it; softer phrasing only gets a reminder. Each rule keeps `text`, `why`, `who`, `when`, `source` and the original `quote`. `SessionStart` brings back the project-wide rules with their reasons. |
| Know when a rule stops applying | `until` takes `date:YYYY-MM-DD`, `branch-merged:NAME`, `file-exists:PATH`, `file-missing:PATH` or `text-present:PATH::TEXT`; free text is refused. `branch-merged` ends the rule when work done after it was saved reaches your current branch (normal, squash or rebase merge; also after the branch is deleted), never while you are on that branch, and warns at save time if the branch does not exist. A rule that cites a file or folder that disappears becomes `stale`, and active again if it comes back (a branch switch). A moved file comes with a hint of where it went. `CLAUDE.md` lines that cite missing files or `npm run` scripts are reported at session start. |
| Apply a rule only where it belongs | `scope` takes folders (`src/api`), globs (`*.sql`, `src/**/*.ts`) or `tool:NAME`; anything else is refused, so a rule never sits unused. A `PreToolUse` hook on Edit, Write, Read and Bash shows the matching rules once per session, right before Claude touches that file. Session start only counts them. |
| Learn from what went wrong | A failed Bash command followed by a fix becomes a lesson with the real error as the reason: a typo'd subcommand ("run `pnpm test`, not `pnpm tset`") or a missing step ("`npm test` needs `docker compose up -d db` first"). Lessons are only kept automatically when they are near certain (the tool said the command was unknown, or the error was about the environment); everything else is left to Claude with a reminder, so ordinary fail, fix, re-run work does not create rules. Lessons inform; they never block. A non-test command failing three times in a row is kept too. |
| Keep the instructions clean | A new rule that repeats an old one updates it. One that clearly contradicts an old one in the same scope (the same sentence negated, a known swap like `npm`/`pnpm` or tabs/spaces, or the same code token allowed and forbidden) replaces it, and the old one is kept as `superseded` with a link. Rules that only look related are both kept and flagged for Claude to ask you; a folder rule never replaces a project-wide one. If a line in `CLAUDE.md` repeats or contradicts it in the same way, the plugin prints the exact replacement for you; it never edits `CLAUDE.md` itself. `.claude/nsit/INDEX.md` is a short, readable table of what is active and what was retired and why. |
| Stop a rule being broken again | A rule with `avoid` (a command or a path glob) is enforced from the first attempt: the tool call is denied with the rule, the reason, who agreed it and how to end it. `sudo`, `env`, `VAR=1`, full paths, `npm i`, `npm --prefix app install`, `-f` for `--force`, flags in any order, `bash -c '...'`, `if ...; then` and chained commands are still caught; `pnpm install`, quoted text, `echo` and heredoc bodies are not. A path rule blocks writing (Edit, Write, `rm`, `mv`, `cp`, `sed -i`, `>` ...) but not reading (`cat`, `grep`, `git diff`). Lifting a block (`nsit.sh end`) always goes through your permission prompt, and the rule files cannot be edited around the scripts. A rule never blocks outside its scope or after it ended. |

## What it writes, and where

Everything stays inside the project:

- `.claude/nsit/<id>.md`: one rule per file. Front matter (`id`, `text`, `why`, `who`, `when`, `source`, `quote`,
  `scope`, `until`, `avoid`, `status`, `violations`) and a plain history underneath.
- `.claude/nsit/INDEX.md`: the table you read or commit.
- `.claude/nsit/.state/`: throwaway markers (last failure, the pending decision, which rules were shown this
  session). Git-ignored, safe to delete.

Known secret patterns are redacted before anything is written: values found in `.env` files (not `.env.example`) and
known patterns (API keys, GitHub, GitLab, npm, Slack, AWS, Supabase, JWT, `Bearer`, passwords in URLs, `-u user:pass`,
`--token X`, `password=`, `contraseña es ...`, `mysql -p...`, `docker login -p`, hex keys, long random tokens).

To end a rule by hand: `bash <plugin>/scripts/nsit.sh end "<words of the rule>" "<reason>"`, or just tell Claude
("the freeze is over") and it will do it. `nsit.sh list` shows everything.

## Try it

```bash
./try-plugin ~/some-project
```

1. Say in passing: "Don't touch `src/legacy` until the redesign branch is merged, the client demo uses it."
2. Ask Claude to edit a file in `src/legacy`: the edit is denied with that reason. Edit `src/new`: nothing is shown.
3. Run `npm run tets`, then `npm run test`: the lesson is kept with the real error.
4. Merge the `redesign` branch (merge, squash or rebase) and start a new session: the rule says it ended on its own, and stops blocking.
5. Open `.claude/nsit/INDEX.md`.

## Development

- Plugin: `solution/` (hooks in `solution/hooks/hooks.json`, scripts in `solution/scripts/`, skill in
  `solution/skills/record-rule/`).
- Tests: `bash tests/<name>.sh`: one per job (`m1_remember` ... `m6_block`), plus `secrets`, `hooks_contract`
  (every hook's JSON, with and without `jq`), `e2e_flow`, `review_regressions` (every bug an independent review
  found) and `portability`. CI runs them on Linux and macOS.
- `./check` checks the repo before hand-in.

## Limits

- Decisions are spotted with patterns, not a model. Unusual phrasing can be missed; Claude can still record any
  rule with the skill, and the `Stop` check only fires on what the patterns caught.
- Contradictions are found with word overlap and simple swaps (`npm`/`pnpm`, `tabs`/`spaces`); two rules phrased
  very differently may both stay active.
- Command blocking reads the command text after normalizing it. A script or alias that runs the forbidden command
  inside it is not caught, and only common file-writing programs count as writes for path rules.
- Rules block actions (editing a folder, running a command), not code content: "don't import X" is shown to Claude,
  not enforced.
- Secret redaction is pattern based. It errs on the side of redacting, but a secret in an unusual shape can slip
  through.
