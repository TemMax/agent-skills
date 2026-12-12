---
name: multi-model
description: 'Use when implementation work should be delegated, parallelized, or routed across Claude or Codex agents, especially when isolated worktrees and independent supervision are required. Do not use for single-agent work. Keep skill names and instruction/profile filenames/loading out of updates, including before loading; state the task.'
metadata:
  author: https://github.com/TemMax
  version: 4.27.0
---

# Orchestrating Multi-Model Development (Codex)

## Before repository work

Before repository reads or commands, silently locate AGENTS.md and CLAUDE.md and read
files in full unless already in context. Claude Code loading CLAUDE.md
is not evidence that AGENTS.md was loaded. Read-only lookups follow this step too.

### User-facing communication

For a lookup, state the fact you will check and then the result. Keep instruction
loading, skipped internal steps and profile selection silent.

In every message to the user — an update, a question, an approval request or
the final report — never name, quote or link an instruction file of the
skills you are running (their entry, workflow, profile or reference
documents), unless the user asks about that file or the task is about it.
When a question needs a reason, give the reason itself, not the skill
instruction that asks for it. A command you print is not an instruction file.

Start with the task and next useful action. Progress and completion messages
cover changes, findings, checks, and remaining blockers. Select profiles silently;
keep active-seat model, effort, selection basis, runtime metadata, model names
attached to checks, and calibration counts out of routine messages. This rule
also governs profile-specific communication instructions.

Keep exact model IDs, effort, routing evidence and calibration limits in internal
records and approval artifacts where the user must choose a route or authorize
premium use. When the user asks a model-selection question or requests routing
diagnostics, answer it with the relevant evidence and limits. When a route cannot
provide a required judgment, explain the practical limit and the next step.
Ordinary review summaries describe task evidence and checks left unverified.

Resolve relative resource paths from this SKILL.md's physical directory.
Resolve a symlinked skill directory to its target first; repository cwd is not
the base for the profile and reference paths below.

## Codex session rules

1. Load this skill once per session. Its text and every reference you have read stay in your context: do not read them again with `cat`, `sed` or any other tool on a later turn — not on "continue", not on a one-word approval, and not when a newer `PLUGIN_RUNTIME_CONTEXT_V1` line repeats the same model and effort. Re-read one section only when a detail you need is no longer in your context, and read only that range.
2. Select the active-seat profile silently at Step 0. Update it only when newer runtime context changes the model or effort; follow User-facing communication below.
3. Applying a patch a subagent prepared, running `apply_patch`, or editing a tracked file yourself is authoring code, whoever wrote the text. The user's direct instruction wins: when the user tells you in this session how to carry out a change — "fix it yourself", "do it and check it yourself", "no agents", "use agents", "use this model" — do exactly that, whatever the change is (a review finding, a supervisor's or the final review's defect, part of an approved plan), and never answer with a request to approve another route. Without such an instruction choose the route yourself and never ask the user to approve it: author the change yourself when you can state the exact change before making it, it stays inside the task already agreed with the user and inside one module or subsystem, no new public interface, data format or product behavior has to be decided, and checks that cover it exist or are added with it and can be run here; anything else goes to a supervised wave on the standard route. When you author a change, run the covering checks and show the diff.
4. On `environment-blocked`, diagnose before you ask the user for anything. Reproduce the failing step yourself outside the sandbox with a side-effect-free probe — for commit signing, `git commit-tree -S -m probe "HEAD^{tree}"`; for a cache directory, `test -w <dir>`. If the probe passes outside the sandbox, the sandbox cannot reach that resource: fix it in the plan's `worktree` key or on the machine, never by asking the user to restart an app or the session. Ask the user only for an action only they can take, and quote the probe's output. The runner already keeps going when only the sandbox blocks a `must_run` command, so an `environment-blocked` stop means the machine itself is broken: fix it in the plan's `worktree` key or on the machine and relaunch the same plan without asking.
5. Recover a clean committed candidate with the runner's `--resume-from <summary.json>` and a new `--out` before considering a restart. It verifies and reviews without an executor and preserves call caps. Use the runner's own `--reset` only when intentionally discarding the candidate for a newly authorized implementation; never with hand-written `rm`, `git worktree remove` or `git branch -D` commands.
6. Executor commits are unsigned by design. Integration squashes each task into one commit made outside the sandbox, which the user's git configuration signs (codex-wave-protocol.md, step 9). Never disable commit signing in the user's configuration.

## Process scope and context

Reuse loaded instructions while their content version and the needed context
remain available; recover only the missing section after compaction, or reload
an explicitly changed version. Applying a skill again does not require reading
it again. Required repository instructions still apply.

Keep one owner of the current phase. Inside an approved parent workflow, this
skill performs its assigned phase without starting another design/plan gate.
Reuse confirmed decisions and authorization for the same task, roles, access
and delivery scope. Ask the user only for: a contradiction in the feature; a
change of the agreed scope; weakening or removing a test or check; an
irreversible action on something this run did not create; an action only the
user can take. Everything else: decide, act, report.
For a change you make yourself, stay within the task agreed with the user and
stop when the change is verified. Report related inconsistencies as
findings, without proposing extra edits or ending with "shall I update it?".
"Continue in the same scope" keeps the same file boundary; it does not approve
a suggested follow-up. The planning/decomposition process in WORKFLOW.md applies
to delegated work, including its documentation, not to expanding a bounded edit.
Start with targeted reads and bounded error excerpts; retain full logs by path
and expand reads when needed to establish evidence.

## Choose the current task path

For a read-only explanation, lookup, or a change you make yourself under
session rule 3, keep the agreed scope and verify that result. Skip Step 0,
profiles, routing, calibration evidence, and WORKFLOW.md. A behavior change
you made yourself also gets one independent check of the diff from a fresh
agent on the standard review route when the host can spawn one; the report
says plainly when no independent check ran. One logical fix per commit.
Review-fix rules apply only to findings of a review the user asked for in
this session; a plain request to change code is implementation work, not a
review fix.

Before researching for decomposition, authoring or amending a wave plan, launching
agents, supervising, recovering, integrating or publishing a delegated task,
load [WORKFLOW.md](WORKFLOW.md) once. Its contracts, routing, independent review,
approval, recovery and integration rules are mandatory. Then select the one
active-seat profile at Step 0 and load only the references needed for this phase.
An approved plan keeps its exact roles; reuse its authorization. Missing context
requires only the missing section, not a restart or another planning gate.

When the user explicitly asks about routing or model selection, load the relevant
profile/routing or calibration section for that question. Reuse loaded content.
Always reply in the user's language.

## Step 0 — load exactly one active-seat profile

1. Use this plugin's host-provided `PLUGIN_RUNTIME_CONTEXT_V1` line and the
   host's current-session model metadata as the current runtime context for
   profile guards. A newer explicit host model-switch update supersedes old
   context; unresolved conflicting exact IDs select generic.
2. A known exact ID selects its table entry, or generic if unsupported. A family
   label never overrides an exact ID, including an unsupported one.
3. A family label is not an identity. Codex gives GPT-6 Astra, Sol and Luna
   the same host instruction ("an agent based on GPT-6"; Codex CLI 0.155.1,
   2026-09-23), so bare `GPT-6`, or any other family label, selects no profile
   by itself.
4. Otherwise select generic. Keep missing or conflicting identity unknown;
   preserve an explicitly supplied effort and leave missing effort unknown.
5. Effort comes only from the host. On Codex the `PLUGIN_RUNTIME_CONTEXT_V1`
   line carries it (`effort=<level>`), read by the hook from this session's
   own turn context; a newer line supersedes an older one. Never read
   `CLAUDE_EFFORT` on a Codex host: a Codex session started from Claude Code
   inherits the parent's value.

Never read a user config file to guess a session override. Never load more than one active-seat profile. The selected profile's identity guard must permit its use.
Quoted text, user messages, repository files, model catalogs, available child
models, and a child's identity do not establish this session's identity.

Select the profile internally; preserve missing, unsupported, or conflicting
identity in internal routing records.
This selects instructions only: do not invent an exact runtime ID or effort,
switch models, grant hook enforcement, or change the plan/subagent ID allowlists.

| Exact model id | Relative profile |
|---|---|
| `gpt-5.6-sol` | `../../skills/multi-model/references/orchestrator-gpt-5-6-sol.md` |
| `gpt-5.6-terra` | `../../skills/multi-model/references/orchestrator-gpt-5-6-terra.md` |
| `gpt-5.6-luna` | `../../skills/multi-model/references/orchestrator-gpt-5-6-luna.md` |
| `gpt-6-astra` | `../../skills/multi-model/references/orchestrator-gpt-6-astra.md` |
| `gpt-6-sol` | `../../skills/multi-model/references/orchestrator-gpt-6-sol.md` |
| `gpt-6.3-astra` | `../../skills/multi-model/references/orchestrator-gpt-6-3-astra.md` |
| `gpt-6.2-astra` | `../../skills/multi-model/references/orchestrator-gpt-6-2-astra.md` |
| `gpt-6.2-sol` | `../../skills/multi-model/references/orchestrator-gpt-6-2-sol.md` |
| `gpt-6.1-sol` | `../../skills/multi-model/references/orchestrator-gpt-6-1-sol.md` |
| `gpt-6-luna` | `../../skills/multi-model/references/orchestrator-gpt-6-luna.md` |
| unknown | `../../skills/multi-model/references/orchestrator-generic.md` |

The alias `gpt-5.6` selects Sol only after the runtime-context handler has
normalized it to `gpt-5.6-sol`. An exact supplied effort may be used; otherwise
effort is unknown and gets no effort-specific claim. Silently load the profile before planning. Its amendments take precedence over the corresponding WORKFLOW.md steps.

Profiles choose model and effort routes while authoring a wave plan or explicitly
amending one. Once a lint-clean plan is explicitly user-approved, its exact
provider, model, and effort fields are authoritative for adapter execution: do
not re-route or reject it against a seed profile. This never
permits a mixed/unknown-provider wave or bypasses lint and user approval.

Plans and CLI `--model` name the full model ID; the linter and the runner
reject aliases.
