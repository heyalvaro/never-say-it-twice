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
- Never put secrets, tokens or `.env` values in any field. The script redacts known patterns, but do not rely on it.

Then tell the user in one line what was saved.
