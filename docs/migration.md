# Migration

[← Back to the README](../README.md)

## From the old repository and marketplace names

The repository was `TemMax/claude-skills` and the marketplace `temmax-skills`.
GitHub redirects the old repository URL, but the marketplace rename is not
redirected: `...@temmax-skills` selectors stop resolving, so re-register once.

Claude Code:

```
/plugin marketplace remove temmax-skills
/plugin marketplace add TemMax/agent-skills
/plugin install orchestration@temmax
/plugin install code-review@temmax
```

Codex (after `git pull` in your checkout, or a fresh clone):

```bash
codex plugin remove orchestration@temmax-skills --json
codex plugin remove code-review@temmax-skills --json
codex plugin marketplace remove temmax-skills --json
codex plugin marketplace add /absolute/path/to/agent-skills
codex plugin add orchestration@temmax --json
codex plugin add code-review@temmax --json
```

## From 1.x

The orchestration 1.4.0 / code-review 1.1.0 releases collapsed the per-model
skill variants and dropped the sonnet-only experiment:

| Before | After |
|---|---|
| `multi-model`, `multi-model-opus` | `multi-model` (loads its own profile) |
| `critical-review`, `critical-review-opus` | `critical-review` (loads its own profile) |
| `sonnet-only`, `sonnet-only-opus` | removed |

The `-opus` slash commands no longer exist. Use the base name on any model.
