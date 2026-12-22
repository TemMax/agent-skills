# Hosts, models, and lifecycle limits

[← Back to the README](../README.md)

Both marketplaces expose the same plugin folders. Claude Code reads `skills/`,
Codex reads `skills-codex/`, and the shared references live under `skills/`.
Antigravity, the third host, reads the same `skills/` tree as Claude Code.
Claude Code and Codex discover the four orchestration skills (`super-plan`, `ship`,
`auto-ship` and `multi-model`) plus the `critical-review` skill; Antigravity
discovers the same skills. The exact-profile roster
is deliberately narrower than a claim that every profile is a production route:

| Host | Exact model IDs with a profile | Role / effort conclusion |
|---|---|---|
| Claude Code | `claude-opus-5-6` | Orchestrator and reviewer profiles; default heavy executor, verifier and wave supervisor ([decision 026](decisions/026-opus-sonnet-5-6.md)). Requires 30-day data retention; some zero-retention agreements are exempt. |
| Claude Code | `claude-opus-5-5`, `claude-fable-5`, `claude-opus-5`, `claude-opus-4-8` | Profiles for a session on one of them. As routed models: Opus 5.5 only where 30-day data retention is not possible, Opus 4.8 only for compiled binaries, the others not for new plans. |
| Claude Code | `claude-fable-5-1` | Orchestrator and reviewer profiles for a session on it; deprecated as a routed model since 2026-11-13 — approved plans still run it, new plans never choose it ([decision 020](decisions/020-fable-5-2-premium-fable-5-1-deprecated.md)). |
| Claude Code | `claude-fable-5-2` | Orchestrator and reviewer profiles for the user's own session; as an executor, research agent, ladder rung or supervisor a premium route used only on the user's word, recorded in `approvals.premium` ([decision 020](decisions/020-fable-5-2-premium-fable-5-1-deprecated.md)). |
| Codex | `gpt-5.6-sol` | Exact profile exists; no executor, orchestrator, reviewer, or supervisor role/effort is production-supported by the 2026-09-04–05 UTC calibration. |
| Codex | `gpt-5.6-terra` | Exact profile exists; no executor, orchestrator, reviewer, or supervisor role/effort is production-supported by the 2026-09-04–05 UTC calibration. |
| Codex | `gpt-5.6-luna` | Exact profile exists; no executor, orchestrator, reviewer, or supervisor role/effort is production-supported by the 2026-09-04–05 UTC calibration. |
| Codex | `gpt-6-sol` | Retained for previously approved plans. Earlier executor, supervisor and reviewer measurements are in the [September calibration](../tests/eval/gpt-6-results-2026-09-23.md). |
| Codex | `gpt-6.2-sol` | Standard executor, Luna escalation rung, research agent, seam auditor, fresh wave supervisor and final reviewer. Both plugins recognize the exact active seat. |
| Codex | `gpt-6.3-astra` | Active orchestrator or reviewer, and the only premium Codex child. As a child it requires authorization for the exact model and role. An Astra executor needs a separate supervisor of the same generation. |
| Codex | `gpt-6.1-sol` | Advisory drift judge and a measured final reviewer for earlier approved plans. Approved earlier execution plans keep their exact IDs. [Review qualification](../tests/eval/gpt-6-1-sol-results-2026-09-29.md) |
| Codex | `gpt-6-luna` | Standard executor for narrow edits with complete instructions. The optional escalation rung for new plans is GPT-6.2 Sol. |
| Antigravity | `gemini-4-hydrogen` | Standard executor at `high` for clear specs; closed research lookups and the seam audit at `medium`; the drift judge at `low`. Checked locally on 18 December 2026 as executor and in-session reviewer at `high` and as drift judge at `low`. |
| Antigravity | `gemini-4-neon` | Heavy executor, the rung after Hydrogen and the last default rung, supervisor of every wave from a fresh session, untrusted content and open research, all at `high`. Checked locally on 18 December 2026 as executor, supervisor and in-session reviewer. |
| Antigravity | `gemini-4-carbon` | Premium, only on the user's word: hardest tasks and the rung after Neon at `high` (its maximum; `medium` for interactive work). Three single local runs on 18 December 2026, no gate. |
| Antigravity | any other model ID, Claude and GPT models offered through agy included | The generic profile applies. |
| Any | any other model ID | The generic profile applies; missing identity/effort stay unknown, and no model-specific reliability claim follows. |

## Codex model identity and routes

A bare family label such as **GPT-6** does not select any exact profile by
itself: Codex CLI 0.155.1 gives Astra, Sol, and Luna the identical host
instruction "You are Codex, an agent based on GPT-6" (verified 2026-09-23), so
that phrase cannot distinguish between them and the skills load the generic
profile instead. An exact ID takes priority; unsupported IDs or unresolved
conflicts select generic. Quotes and available child-model lists are not
session identity.

The `gpt-5.6` alias normalizes only to `gpt-5.6-sol`; it is not a plan model
ID. The dated record is
[`tests/eval/gpt-5-6-results-2026-09-04.md`](../tests/eval/gpt-5-6-results-2026-09-04.md):
the final post-fix regression recorded 87 default rows (63 pass, 24 fail) with
3/24 required skill cells passing; its critical run recorded 204 rows
(162 pass, 42 fail).
Therefore every GPT-5.6 seed route is **unsupported** and must delegate the
routing decision upward to a separately supported provider route or an
authorized calibration. The result does not turn invalid or failed cells into
support.

An Astra session can plan and review without purchasing an Astra child. New Codex waves assign mechanical work to Luna and ordinary or difficult work to GPT-6.2 Sol. Sol supervises from a fresh session at `high`. When the user authorizes Astra execution, record the exact ID in `approvals.premium`, the reason in `astra_executor_reason`, and a separate supervisor with that same ID. The only premium Codex child is `gpt-6.3-astra`. `gpt-6.2-astra` and `gpt-6-astra` are no longer supported: a plan that names one fails the plan check until it is amended to `gpt-6.3-astra` under a new approval, and a session on one gets the generic profile. [GPT-6.3 Astra decision](decisions/024-gpt-6-3-astra.md) · [GPT-6.2 routing decision](decisions/021-gpt-6-2.md)

The drift hook sends the 6.3 Astra seat and the 6.2 Sol seat to the existing `gpt-6.1-sol` judge at `high`. Claude Code uses `claude-haiku-5-5` at `low`. The system card describes the models' ability to carry out tasks. The project's review and supervision fixtures measure how they judge someone else's work. [GPT-6.3 Astra card analysis](../plugins/orchestration/skills/multi-model/references/gpt-6-3-dossier.md) · [GPT-6.2 card analysis](../plugins/orchestration/skills/multi-model/references/gpt-6-2-dossier.md) · [GPT-6.2 local evaluation](../tests/eval/gpt-6-2-results-2026-11-17.md)

## Lifecycle hooks

Claude Code 2.1.287+ loads a UI-free lifecycle mod with each plugin. It obtains
the main session model directly from the host, including headless sessions, and
refreshes runtime context at lifecycle starts or a changed-model prompt. Child
identity is explicitly unknown rather than borrowed from the parent. Effort
fallback and profile/calibration guards remain in force. Codex loads the separate
classic-only hook configuration. See the [live adapter checks](../tests/eval/claude-runtime-mod-results-2026-10-06.md)
for the tested scenarios and remaining limits. The mod uses the host memory loader
for applicable AGENTS.md files, preserving existing instructions and read rules.
The [quiet-review follow-up](../tests/eval/quiet-native-memory-results-2026-10-06.md)
records the final dual-host checks and all retained failed approaches.

Both Codex manifests intentionally retain their `hooks` fields, including the
orchestration advisory drift hook. Lifecycle behavior is host-dependent;
**ChatGPT surfaces do not run Codex lifecycle hooks**. Treat hooks as advisory
where supported, never as a substitute for the plan, worktree, contract, and
independent-supervisor safety model. The generic plugin validator bundled with
some tooling is not authoritative for these manifests because it rejects the
approved `hooks` field when PyYAML is unavailable; repository contracts and a
real disposable Codex install rehearsal are the release checks.

## Skill discovery in Codex

Since 0.176.0 Codex lists skills by name and location only, without their
descriptions, so a request that does not resemble a skill's name may miss it.
Measured on 22 December 2026 (Codex 0.179.0, `gpt-6.2-sol` at `medium`, 13 plain
requests three times each, three of the 13 needing no skill): 33 of 39 runs
opened what they should with the default list, 39 of 39 with descriptions. The
visuals skills missed most.
To show descriptions, add this to `~/.codex/config.toml` and restart Codex:

```toml
[features]
omit_skill_descriptions = false
```

It applies to every installed skill, not only to these, and costs context in
every session: about 6,000 tokens on the machine of the measurement. Naming the
skill (`$ship`, `$super-plan`) works either way.
[Runs](../tests/eval/skill-rules-results-2026-12-22.md)

## Codex waves

Codex waves default to `codex-wave-runner.mjs`, a deterministic, model-free
driver that runs the native protocol's own state machine
(`codex-wave-state.mjs`) one task per worktree under a shared `--jobs` limit,
so an orchestrator model no longer spends its wall time on the protocol's
tool-call round trips. It shells out to `codex exec`, which needs the repository's `.git` writable
and network access to reach the model API — in a sandboxed Codex session,
grant `.git` as a writable root (`--add-dir <repo>/.git`) and network access,
or use full access — and never bypasses the state machine it drives.
The native `codex-wave-protocol.md` action loop — the orchestrator model
driving `codex-wave-state.mjs` directly, one tool call at a time — remains the
fallback for a host or session that cannot run the runner script.

## Antigravity

On Antigravity, orchestration and code-review register their hooks in a root
`hooks.json` in agy's format. agy 1.5.30 offers three hook events, SessionStart,
PreInvocation and Stop: `runtime-context` prints the identity line on
SessionStart and, on the first model call of each user turn (PreInvocation),
again only when the model or effort changed; orchestration's drift hook runs on
Stop with a `gemini-4-hydrogen` judge. There is no UserPromptSubmit or
SubagentStart event and no per-tool hook. Antigravity waves run through
`antigravity-wave-runner.mjs`, which starts each child as a headless `agy -p`
call through `antigravity-child.mjs`. Every child runs in agy's sandbox: no
network, and `.git` is read-only, so children never commit; the runner commits
the executor's changes after the child exits and runs every `must_run` command
outside the sandbox. The final review of a pull request runs in the session, as
on Claude Code, and the pull request says so with one line. For a session on
`gemini-4-neon` or `gemini-4-hydrogen` at `high` it is that model's line,
`Review route: Antigravity in-session review on gemini-4-neon at high (measured 2026-12-18: clean 10/10, planted 10/10)`
or
`Review route: Antigravity in-session review on gemini-4-hydrogen at high (measured 2026-12-18: clean 10/10, planted 9/10)`;
for any other model or effort it is
`Review route: Antigravity in-session review (no local review gate measured)`.
Every child also loads the user's globally installed agy skills and hooks; no
flag turns them off. [Antigravity routing](../plugins/orchestration/skills/multi-model/references/antigravity-routing.md)

**Not verified on Antigravity.** The local runs are small: one lane of four
closed tasks for each executor, four scenarios for the supervisor, one fixture
for the review and 16 cases for the drift judge. Carbon has three single runs
and no gate. The research routes, a rework or an escalation on a real model,
review recall on a real pull request and the right effort per role are
unmeasured. The live check of the first Antigravity release through the real
`agy` CLI ran once per case; the
[results record](../tests/eval/antigravity-gemini-4-results-2026-12-18.md) lists
the runs and what was not run live.
