---
name: record-rule
description: Record a lasting decision or rule the user just stated (for example "from now on...", "don't touch X until Y") so it is remembered in future sessions. Use when a hook asks you to record a rule.
---

Save the decision with the local script, one rule per call:

```
"${CLAUDE_PLUGIN_ROOT}/scripts/save-rule.sh" --text "<rule in one line>" --why "<reason>" --scope "<path globs or empty>" --until "<end condition or empty>" --source "user message"
```

- `text`: the rule, short and imperative.
- `why`: the reason the user gave. Leave empty if none was given; do not invent one.
- `scope`: globs like `src/api/**`. Empty means the whole project.
- `until`: a date, a merged branch, or a file that appears or disappears. Empty if open-ended.
- `avoid` (optional, `--avoid`): for a "never do X" rule, the exact command (for Bash, e.g. `npm install`) or a path glob (for Edit/Write). After the rule is broken twice, the plugin blocks that action.
- If the script prints `PROPOSAL: ...` on stderr, show it to the user as a suggested `CLAUDE.md` edit. Never edit `CLAUDE.md` yourself without their approval.
- Never put secrets, tokens or `.env` values in any field. The script redacts known patterns, but do not rely on it.

Then tell the user in one line what was saved.
