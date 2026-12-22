<div align="center">

# agent-skills

**From one request to a reviewed pull request, with a team of agents.**

Three plugins for Claude Code, Codex and Google Antigravity: a planned and
supervised delivery pipeline, a critical code review, and replies that show
their result as a page.

[![orchestration](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FTemMax%2Fagent-skills%2Fmain%2Fplugins%2Forchestration%2F.claude-plugin%2Fplugin.json&query=%24.version&label=orchestration&color=5b5bd6)](CHANGELOG.md)
[![code-review](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FTemMax%2Fagent-skills%2Fmain%2Fplugins%2Fcode-review%2F.claude-plugin%2Fplugin.json&query=%24.version&label=code-review&color=5b5bd6)](CHANGELOG.md)
[![visuals](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FTemMax%2Fagent-skills%2Fmain%2Fplugins%2Fvisuals%2F.claude-plugin%2Fplugin.json&query=%24.version&label=visuals&color=5b5bd6)](CHANGELOG.md)
![Claude Code](https://img.shields.io/badge/Claude_Code-supported-d97757)
![Codex](https://img.shields.io/badge/Codex-supported-10a37f)
![Antigravity](https://img.shields.io/badge/Antigravity-supported-4285f4)

[Install](#install) ·
[Quick start](#quick-start) ·
[Skills](#skills) ·
[How it works](#how-it-works) ·
[Hosts and models](#hosts-and-models) ·
[Documentation](#documentation) ·
[Changelog](CHANGELOG.md)

</div>

## What you get

| Plugin | What it does | Skills |
|---|---|---|
| **orchestration** | Takes a request to a reviewed pull request: a plan split into waves, every task done by an isolated agent in its own worktree and judged by a separate supervisor session. | `ship` · `auto-ship` · `super-plan` · `multi-model` |
| **code-review** | A critical, evidence-based review of uncommitted changes or a GitHub pull request, with fixes and thread replies when you ask for them. | `critical-review` |
| **visuals** | Adds one self-contained HTML page to a reply when a picture explains faster than text or the work has a result that can be seen. | `visual-explanation` · `visual-demo` |

Current versions: orchestration 4.31.0, code-review 1.27.0, visuals 0.2.0.
Release notes are in the [changelog](CHANGELOG.md).

## Install

### Claude Code

```
/plugin marketplace add TemMax/agent-skills
/plugin install orchestration@temmax
/plugin install code-review@temmax
/plugin install visuals@temmax
```

### Codex

Clone this repository, then register that checkout as the repository/team
marketplace (replace the path, but keep the selector name):

```bash
codex plugin marketplace add /absolute/path/to/agent-skills
codex plugin add orchestration@temmax --json
codex plugin add code-review@temmax --json
codex plugin add visuals@temmax --json
```

Do not use a personal marketplace for this repository.

### Antigravity

`agy` installs each plugin straight from its folder in this repository; there
is no marketplace step:

```bash
agy plugin install https://github.com/TemMax/agent-skills/tree/main/plugins/orchestration
agy plugin install https://github.com/TemMax/agent-skills/tree/main/plugins/code-review
agy plugin install https://github.com/TemMax/agent-skills/tree/main/plugins/visuals
```

### Check the install

| Host | Command | What you should see |
|---|---|---|
| Claude Code | `/plugin` | `orchestration`, `code-review` and `visuals` with their skills |
| Codex | `codex plugin list --marketplace temmax --json` | the three plugins as installed |
| Antigravity | `agy plugin list` | the three plugins with their versions |

Coming from `TemMax/claude-skills` or the `temmax-skills` marketplace? See
[Migration](docs/migration.md).

## Quick start

Ask in plain words, in any language. A matching request loads the skill
(Codex shows the agent only the names of skills; see
[how to show their descriptions](docs/hosts.md#skill-discovery-in-codex)):

```
Ship multi-currency support for the pricing module
Decompose this into agents and run in parallel: <task>
Review my uncommitted changes critically
Сделай критическое ревью ПР #42
Show me how the two retry strategies differ
```

Or name the skill, which guarantees that it loads. Everything after the name
is the task:

```
/orchestration:ship Add multi-currency support to the pricing module
/orchestration:super-plan Plan multi-currency support for the pricing module
/orchestration:multi-model Add multi-currency support to the pricing module
/code-review:critical-review 42
```

On Claude Code keep the prefix: `/ship` and `/code-review` without it are Claude
Code's own commands and do not run these skills.

Type `/orch` or `/code` and let autocomplete fill in the name. On Antigravity
the same names work as `orchestration:ship` and `code-review:critical-review`.

## Skills

| Skill | Use it when | What you get |
|---|---|---|
| `ship` | You want a feature delivered | A plan, supervised waves on a feature branch, and a pull request that is reviewed, free of conflicts and green on the repository's own checks, or a report of what is not. One approval, before the start. |
| `auto-ship` | You want the same without questions | Runs only on your explicit word ("ship it autonomously", «автономно»). Open decisions go to `.context/journal.md`, and you get a report page. |
| `super-plan` | You want only the plan | Research, questions only about real product forks, and a plan of tasks with machine-checkable contracts, grouped into waves. |
| `multi-model` | You have work to split across agents | Model and effort per task, executors in separate worktrees, a supervisor verdict on each, rework and escalation done by tested code. |
| `critical-review` | You want a change checked | One findings table from Blocker to Nit, each finding with evidence. Read-only until you ask for fixes. |
| `visual-explanation` | A picture is faster than text | One HTML page beside a complete text answer: the verdict, one main picture, the options. |
| `visual-demo` | The work can be seen | One HTML page of real renders, screenshots and recordings, with what was not verified. |

What each skill asks, when it stops and what it leaves behind is in
[Usage](docs/usage.md).

## How it works

```mermaid
flowchart TD
    R([Your request]) --> P[super-plan: research and plan]
    P --> A{{One start approval}}
    A --> W[multi-model: supervised waves]
    W --> PR[Pull request]
    PR --> CR[critical-review: findings and fixes]
    CR --> M([You merge])
```

Inside a wave, every task goes through the same loop:

```mermaid
flowchart LR
    E[Executor<br/>own worktree] --> V[Contract commands<br/>re-run]
    V --> S{Supervisor<br/>fresh session}
    S -- accept --> D([Integrated])
    S -- rework or escalate --> E
```

- **One profile per model.** Each skill reads the model its session runs on
  and loads the profile written for exactly that model: its effort guidance
  and its documented failure modes. Unknown models get a generic profile.
- **Nobody grades their own work.** An executor works alone in its own
  worktree. A separate supervisor session, never told which model wrote the
  work, re-runs the contract's commands and gives the verdict.
- **Rules are code.** The plan linter, the wave runners, the rework and
  escalation ladder and the cleanup ship as tested scripts, not as prose.
- **The merge stays with the user.** The agents open and review the pull
  request; they merge only when you ask.
- **Premium models only on your word.** No default route names one. You can
  give that word once, as a line in `AGENTS.md` or `CLAUDE.md`.
- **Your language.** Every skill replies in the language you write in.

## Hosts and models

All three hosts load the same plugin folders. These models have a profile of
their own; any other model works with the generic one.

| Host | Models with their own profile |
|---|---|
| **Claude Code** | Opus 5.6 (default heavy executor, verifier and supervisor), Opus 5.5, Opus 5, Opus 4.8, Fable 5.2 (premium), Fable 5.1 (deprecated), Fable 5 |
| **Codex** | GPT-6.3 Astra (premium), GPT-6.2 Sol, GPT-6.1 Sol, GPT-6 Sol, GPT-6 Luna; GPT-5.6 Sol, Terra and Luna have profiles but no supported route |
| **Antigravity** | Gemini 4 Hydrogen (standard executor), Gemini 4 Neon (heavy executor and supervisor), Gemini 4 Carbon (premium) |

Which model takes which role, at what effort and on what evidence:
[Model routing](docs/model-routing.md) and [Hosts](docs/hosts.md).

## Documentation

| Page | What is in it |
|---|---|
| [Usage](docs/usage.md) | How to invoke each skill, what it asks, where it stops, and the full skill reference |
| [Model routing](docs/model-routing.md) | Which profile a session loads, the reasoning behind each model's role, effort rules, full model IDs |
| [Hosts](docs/hosts.md) | Per-host model roster, lifecycle hooks, wave runners, and what is not verified |
| [Migration](docs/migration.md) | Moving from the old repository and marketplace names, and from 1.x |
| [Development](docs/development.md) | Running a plugin from a checkout, validation before publishing, repository layout |
| [Releasing](docs/releasing.md) | Version files, changelog highlights, the release announcement |
| [Tests](tests/README.md) | The offline suite and the live checks through the real host CLIs |
| [Decisions](docs/decisions/) | The design decisions, one record each |
| [Changelog](CHANGELOG.md) | Release notes, newest first |

## Development

```bash
# Run a plugin from a checkout
claude --plugin-dir /path/to/agent-skills/plugins/orchestration

# The offline suite
./tests/run.sh
```

A change to plugin behavior also needs a live check through the real host CLI
before it is called verified; see [AGENTS.md](AGENTS.md) and
[Development](docs/development.md).

## Credits

The planning discipline of `super-plan` is adapted from Jesse Vincent's
[superpowers](https://github.com/obra/superpowers) (MIT); the attribution
ships with the plugin.
