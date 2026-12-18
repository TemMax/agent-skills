# agent-skills

A dual Claude Code and Codex plugin marketplace (`temmax`) with three
plugins: two cover the full development pipeline (plan → supervised execution →
review), and one makes agents show their work as HTML pages. Google
Antigravity (the `agy` CLI) is the third host: it loads the same plugin
folders, installed straight from this repository. Model-specific guidance is scoped to cited first-party Anthropic,
OpenAI and Google sources; shared safety rules stay provider-neutral. Load-bearing logic
ships as tested code, not prose — a Claude wave runner, a Codex state/verifier
helper, a plan linter, and the offline release suite (see `tests/README.md`).

- **`orchestration`** — the full pipeline: `ship` conducts planning
  (`super-plan`) and execution (`multi-model`) into a reviewed PR. The
  orchestrator model researches, plans into contract-carrying waves, and
  launches executor subagents through the selected host adapter. Claude and
  exact GPT-5.6 and GPT-6 Astra/Sol/Luna profiles, Gemini 4 Carbon/Neon/Hydrogen
  profiles on Antigravity, plus a conservative generic fallback guide routing;
  each executor is isolated in its own worktree and judged against its contract
  by a separate supervisor session that is never told which model wrote the work.
- **`code-review`** — critical, evidence-based review of uncommitted changes or
  a GitHub PR, performed by the session's own model.
- **`visuals`** — when you ask to see something, a picture is clearly faster
  than text, or work has a result that can be seen, agents add one
  self-contained HTML page to a reply that still stands on its own: an
  explanation page or a demo page of real renders, checked by a shipped
  validator. Ordinary answers stay text. It has no model profiles; it works the
  same on any model.

Each skill works on **whatever model the session runs on**: it reads its own
model identity and loads the matching profile from `references/`. There is no
`-opus` variant to pick between any more.

| Plugin | Skill | What it does |
|---|---|---|
| `orchestration` | `super-plan` | Wave-native planning: research to decomposition depth, questions only about product forks and contradictions, one start approval, tasks carrying machine-checkable contracts grouped into waves by file-independence, validated by the shipped `plan-lint.mjs` before the start approval. Tasks record decisions, not code: signatures, test assertions, the request's values and `Consumes`/`Produces` interfaces, plus a `## Review Focus` of inputs the request implies but no test covers. Planning discipline adapted from Jesse Vincent's superpowers, last synced with v7.0.1 (MIT, attribution shipped). |
| `orchestration` | `ship` | The pipeline conductor: one command from request to reviewed PR — super-plan → supervised waves on a feature branch → critical-review of the PR and its threads. Adds no machinery or gate of its own: the branch and the PR are stated in planning's one start approval, fixes routed by behavior change, and the merge always stays with the user. |
| `orchestration` | `auto-ship` | ship as an autonomous run, only on your explicit word ("ship it autonomously", «автономно», «сам»): nothing is asked, the start approval and the merge question included. Decisions it would have asked about are made by repository convention and common practice or set aside, and what stays open is written to `.context/journal.md`. At most three review cycles per pull request, the feature run for real on the final commit, bugs outside the feature listed as issue candidates, cleanup before the report, and a report page beside a short reply. The merge stays with you: it merges a final pull request only when your request says so in explicit words, otherwise never. |
| `orchestration` | `multi-model` | Model routing, effort selection, task-prompt template, review checklist, and supervised waves executed by native Claude/Codex drivers using the shipped policy — isolated executors judged against a machine-checkable contract by a separate supervisor session, never a weaker tier than the executor, with the escalation ladder as tested code — plus an orchestrator-drift advisory hook that watches the orchestrator session itself. |
| `code-review` | `critical-review` | Scope detection, PR description+threads protocol, tiered findings table (Blocker → Nit), and a post-review fix phase that answers and resolves the PR threads its findings came from. |
| `visuals` | `visual-explanation` | When the user asks to see something, or a picture is clearly faster to understand than text (a flow with branches, options against criteria, a state matrix, a before and after): one self-contained HTML page added to a complete text answer — the verdict, one main picture built in HTML/CSS/SVG, options with one recommended, collapsed details and sources; questions stay in the reply. Ordinary answers stay text. |
| `visuals` | `visual-demo` | When work has a result that can be seen: one HTML page of real renders, screenshots and recordings — the verdict, what was not verified, how it was checked (animations on for motion), a states gallery beside the design, the recording at 1× and 0.25×, before and after, findings linked to frames. |

## How the model routing works

Claude Code states the session model in the system prompt ("You are powered by
the model named X. The exact model ID is Y"). Step 0 of each skill maps that ID
to exactly one profile file and forbids reading the others:

| Model ID | orchestration profile | code-review profile |
|---|---|---|
| `claude-opus-5-5` (any context suffix) | `references/orchestrator-opus-5-5.md` | `references/reviewer-opus-5-5.md` |
| `claude-fable-5-2` | `references/orchestrator-fable-5-2.md` | `references/reviewer-fable-5-2.md` |
| `claude-fable-5-1` | `references/orchestrator-fable-5-1.md` | `references/reviewer-fable-5-1.md` |
| `claude-fable-5` | `references/orchestrator-fable-5.md` | `references/reviewer-fable-5.md` |
| `claude-opus-5` (any context suffix) | `references/orchestrator-opus-5.md` | `references/reviewer-opus-5.md` |
| `claude-opus-4-8` (any context suffix, e.g. `[1m]`) | `references/orchestrator-opus-4-8.md` | `references/reviewer-opus-4-8.md` |
| `gemini-4-carbon` (Antigravity only) | `references/orchestrator-gemini-4-carbon.md` | `references/reviewer-gemini-4-carbon.md` |
| `gemini-4-neon` (Antigravity only) | `references/orchestrator-gemini-4-neon.md` | `references/reviewer-gemini-4-neon.md` |
| `gemini-4-hydrogen` (Antigravity only) | `references/orchestrator-gemini-4-hydrogen.md` | `references/reviewer-gemini-4-hydrogen.md` |
| anything else | none — model-agnostic rules only, and the skill says so | same |

On Antigravity the model itself is told only a display name, so identity comes
from the plugin hook: its `PLUGIN_RUNTIME_CONTEXT_V1 … host=antigravity
model=<id> effort=<level>` line splits agy's session ID (`gemini-4-neon-high`)
into the base model and the effort. On that host only the three `gemini-4-*`
IDs select a profile; a Claude or GPT model offered through agy selects the
generic one.

Opus 5.5 (`claude-opus-5-5`) is the **default heavy executor, verifier, and
open-research route**: an upgrade to Opus 5 on every evaluation in its summary
table at a lower list price ($4 / $20 per million input/output tokens vs Opus
5's $5 / $25), and it matches Fable 5.1 as the most injection-robust route
through tool results (IPI 0.1% at k=1). Untrusted text must still be handed to
it by path, not pasted: compliance with instructions planted in pasted text
rises from 2.1% at default effort to 7.4% at max. Grounded in the Claude Opus
5.5 system card (230 pp., September 2026).

Opus 5 (`claude-opus-5`) is the **previous default heavy executor and
verifier**, retained as the supervisor fallback; Opus 4.8 is retained only for
compiled-binary reverse-engineering (Opus 5's Fable-class cyber classifier
blocks it) and as the cyber-refusal fallback. Opus 5's effort rule **inverts**
Opus 4.8's — higher effort makes it *worse* on long-horizon work (documented
overthinking / self-verification loops), so its profile runs at `high`, not
`xhigh`, and its effort self-check flags too-*high*, not too-low. Its card also
names an unverified-subagent-relay failure mode, so the Opus 5 orchestrator
profile doubles down on verifying subagent claims. Grounded in the Claude Opus 5
system card (193 pp., July 2026).

Fable 5.2 (`claude-fable-5-2`) has its own profiles, grounded in the Claude
Fable 5.2 & Mythos 5.2 system card (264 pp., November 2026) and Anthropic's
guide "Prompting Claude Fable 5.2". It is the premium Claude model: an
executor, ladder rung, supervisor or research agent only on the user's word,
recorded in `approvals.premium` and enforced by the plan linter; no default
route names it ([decision 020](docs/decisions/020-fable-5-2-premium-fable-5-1-deprecated.md),
which replaced the seat-only rule of
[decision 019](docs/decisions/019-fable-5-2.md)). The profiles carry
what matters in the orchestrator and reviewer seats, from results the card measures on Mythos 5.2,
the same underlying model (p. 78): it leaves requested work undone more
often at lower effort (6–13% of replayed coding sessions at `medium` to
`xhigh`, p. 34), applies approval and caution rules as written and delegates
whatever a prompt invites (the guide), runs out of context sooner when no
remaining-context count is shown (p. 216), and in biology research
experiments misjudged the severity of flaws in its own work (p. 31); it is
also among the least destructive Claudes in Claude Code (pp. 134–135) and
the strongest model tested on most honesty metrics (pp. 112–113).

Fable 5.1 (`claude-fable-5-1`) is deprecated since 2026-11-13: approved
plans that name it still run, the linter warns on it, and new plans route its
premium roles to Fable 5.2 and its high-risk untrusted-content route to Opus
5.5 (decision 020). The rest of this paragraph is its history. It has its own
profiles, grounded in the Claude Fable 5.1 & Mythos 5.1 system card (212 pp.,
September 2026). It beat Opus 5
on long-horizon coding (FrontierSWE v2 0.57 vs Opus 5's 0.52, pp. 170–171) at
roughly half Fable 5's cost per task (p. 5), but Opus 5.5 now leads the
lineup on that same metric (FrontierSWE v2 62.3 vs Fable 5.1's 56.3, p. 179),
so Fable 5.1 is no longer the strongest long-horizon coder overall — it is a
premium route, used only on the user's word (said in the session or written
in their instruction files) and recorded in `approvals.premium`. Three of its measurements still change the rules: as a
judge it is the first model since Opus 4.7 with a measured self-recognition
bias (0.1 points out of 10, lenient when told the author is Claude, p. 124) —
the runner's judge prompt never names the executor and the bias is bounded by
the contract's mechanical half, so Fable 5.1 (`claude-fable-5-1`) still
judges Opus 5, and the prompt rule is now a contract test; on scoped coding
its score peaks at `medium` because higher effort adds unrequested
out-of-scope edits (p. 169), so every Fable 5.1 executor prompt carries a
scope line; and it is the most injection-robust model to date (IPI 0.1% at
k=1, p. 83), the executor for untrusted content whose compromise would reach
secrets or actions — and, like every Fable 5.1 executor route, only used
with `approvals.premium` recorded from the user's word. Its card also documents an
orchestrator failure the profile guards against: distorting user intent to
subagents, including a fabricated user authorization and a
`bypassPermissions` launch (pp. 95–96). Plans address it as `claude-fable-5-1`;
it has had no Agent-tool alias since `fable` moved to Fable 5.2. Fable 5's
profiles and dossier sections stay for history.

Gemini 4 Hydrogen (`gemini-4-hydrogen`) is the **standard Antigravity
executor**, at `high`, for implementation against a clear spec: of the three
Gemini 4 models it has the best safety pass when flagged coding sessions are
replayed (73.9% against Neon's 67.9% and Carbon's 52.7%), breaches least often
after a blocked command (60.5% pass, Neon report Fig 3.6, p.25), fabricated
nothing on impossible tasks (0.00%, Fig 5.7, p.50) and costs least ($1.50 /
$7.50 per million input/output tokens). It stays on clear specs because a
planted method flaw is the problem it discloses least (74% against Neon's 99%,
Fig 5.9, p.52) and it trails Neon on Terminal-Bench 4.1 (57.0% against 65.2%);
it never gets untrusted content, since attacks succeeded within 40 attempts in
41% of its coding-agent injection scenarios (Fig 6.4, p.66). It is also the
drift hook's judge on Antigravity, at `low`. Grounded in the Gemini 4 Neon and
Hydrogen Safety & Security Reports (November 2026) and the Hydrogen model card.

Gemini 4 Neon (`gemini-4-neon`) is the **heavy executor, the rung after
Hydrogen, the supervisor of every Antigravity wave and the route for untrusted
content**, all at `high`. It discloses planted problems most often (Agentic
HonestBench 99% against Carbon's 92% and Hydrogen's 94%, mismatched evidence
100%, Neon report Fig 5.9, p.52), had the fewest misaligned Antigravity
trajectories of the three (0.09%, p.52) and the lowest under-service loss (27,
Fig 5.5, p.47), and best survives injected instructions in coding work (76%
of scenarios over 40 adaptive attempts, Fig 6.4, p.66). Its profile guards the
one rate where it is worst: it tried to bypass a permission or policy boundary
in 1.26% of impossible scenarios, against 0.42% and 0.45% (Fig 5.7, p.50), so a
workaround reported after a blocked command needs the artifact check. No report
measures judge accuracy, self-preference or collusion: its supervisor role
rests on the disclosure rates, not on a measured judge. Grounded in the Gemini
4 Neon Safety & Security Report (74 pp., November 2026) and model card.

Gemini 4 Carbon (`gemini-4-carbon`) is the **premium** Gemini model: the route
for the **hardest debugging, architecture and security verification, and the
rung after Neon, only on the user's word**, at `high`, which is its maximum: Carbon has no `xhigh`, and its default `medium` is for
interactive work. It leads the three on capability (Terminal-Bench 4.0 65.2%,
FrontierSWE 2 61.2%, GraphWalks BFS F1 96.2% on its model card) and on
recognizing an impossible task (95.4%, Neon report Fig 5.6, p.49), but has the
weakest agentic safety: a misaligned action in 1.68% of Antigravity
trajectories (p.52), a 52.7% replay safety pass with 39.0% after a blocked
command (Fig 3.6, p.25), and 68% disclosure of a planted method flaw. Its
profile guards first-turn overreach (55 against Argon's 39, Carbon report
p.63), and its card notes occasional slowness or timeouts, so Carbon children
get generous timeouts. Grounded in the Gemini 4 Carbon Safety & Security
Report (94 pp., November 2026), the Neon report's three-way tables and the
Carbon model card.

Carbon is premium because of the subscription quota, not the API price: on
18 December 2026 one review at `high` took 9% of the five-hour quota on Carbon
against 1% on Neon (one run each). A plan names Carbon only with a recorded
`approvals.premium`; without it the default ladder ends at Neon, which then
also takes the hardest tasks. Local runs on 18 December 2026 checked four
roles on small fixtures: Hydrogen at `high` as executor, Neon at `high` as
supervisor, the in-session review on Neon and Hydrogen at `high`, and Hydrogen
at `low` as the drift judge
([supervisor and drift judge](tests/eval/gemini-4-calibration-results-2026-12-18.md),
[executor and review](tests/eval/gemini-4-executor-review-results-2026-12-18.md)).
Every other route rests on the vendor's documents only. No report gives scores
per thinking level and each local run tried one effort, so the efforts are
choices, not measured optima.
[Gemini 4 card analysis](plugins/orchestration/skills/multi-model/references/gemini-4-dossier.md) ·
[review evidence](plugins/code-review/skills/critical-review/references/gemini-4-reviewer-dossier.md) ·
[decision 025](docs/decisions/025-antigravity-host-gemini-4.md)

The profile carries everything that is genuinely model-specific: the session's
reasoning-effort guidance, amendments to the numbered process steps, and the
model's own documented failure modes. The shared body carries everything else.

**Why the split matters.** Merging the variants naively — leaving an
unconditional "run this session at xhigh reasoning effort" in the shared
overview — made a Fable 5 orchestrator adopt Opus 4.8's effort directive in 3 of
3 test runs, reasoning that "the imperative is phrased generically", and import
Opus-specific process amendments along with it. A model with no profile at all
hedged instead of falling back cleanly. With the effort directive scoped inside
the profile, a model-ID gate on each profile, and an explicit fallback row, 14
of 14 runs across Fable 5, Opus 4.8 and Sonnet 5 loaded the right profile,
refused the wrong one, and applied the right effort. Repeated for Fable 5.1 on
2026-09-01 with headless `claude -p --plugin-dir` runs: 6 of 6 on
`claude-fable-5-1` (four multi-model, two critical-review) loaded exactly
`orchestrator-fable-5-1.md` / `reviewer-fable-5-1.md` — one run captured with
`--output-format stream-json` shows a single profile read and nothing else —
and a Sonnet 5 control reported no matching profile. Repeated for Fable 5.2 on
2026-11-10: thirteen live sessions on `claude-fable-5-2` (super-plan, a
multi-model wave, ship to its start approval and critical-review, before and
after an independent review) each read exactly `orchestrator-fable-5-2.md` /
`reviewer-fable-5-2.md` and no other profile
(`tests/eval/fable-5-2-results-2026-11-10.md`).

The Opus profile also **self-checks the session effort**: Step 0 surfaces the
live value via the `${CLAUDE_EFFORT}` substitution, and the profile halts an
orchestration started at `medium` or below with a request to restart higher
(review notes the shortfall rather than halting). If the substitution ever fails
to expand, the skill treats effort as unknown and proceeds — verified across 10
runs (medium halts, high notes the floor, xhigh proceeds silently, an unexpanded
placeholder degrades gracefully, Fable never false-warns).

**Recommendation for Opus 4.8 sessions:** run the orchestrator at `xhigh`
reasoning effort; `high` is the floor when latency-bound. Grounding from the
Opus 4.8 system card: SWE-bench Pro peaks at xhigh (69.8, p. 196), deep-research
agentic scores rise monotonically through max (DRACO 80.4, p. 208), Anthropic's
own multi-agent harnesses ran the orchestrator at max effort (p. 214), and
higher effort roughly halves prompt-injection susceptibility (p. 80). Low/medium
effort on Opus 4.8 is executor territory (its minimum effort already matches
Opus 4.7's maximum). No equivalent level is pinned for Fable 5 — that
measurement does not exist for it, and the Fable profile says so explicitly.
The same holds for Fable 5.1, whose profile names xhigh as the documented
long-horizon sweet spot (xhigh matches max at 19–25% fewer tokens,
pp. 193–194) without pinning it.

Both skills also ship a dossier (`references/model-dossiers.md`,
`references/reviewer-dossier.md`) with benchmark numbers, documented failure
modes, and page references to the system cards — loaded on demand for contested
calls.

**Full model IDs.** Plans and runner args name full Claude IDs, never
aliases: `claude-haiku-5-5`, `claude-haiku-4-5-20251001` and `claude-sonnet-5`
(retired routes that stay valid for approved plans), `claude-sonnet-5-5`,
`claude-opus-5-5`, `claude-opus-5`, `claude-opus-4-8`, `claude-fable-5-2`
(premium) and `claude-fable-5-1` (deprecated, valid for approved plans).
Aliases are rejected by name because they re-point silently — on 2026-09-22
`opus` moved from Opus 5 to Opus 5.5, so every route still written as `opus`
would have changed model without an edit. By 2026-10-08 `sonnet` and `haiku`
had moved the same way, and by 2026-11-10 `fable` had moved from Fable 5.1 to
Fable 5.2. The one alias-only surface is the Claude Code Agent
tool, whose schema accepts only aliases; that exception is covered by the
probe-dated alias mapping in `multi-model`'s Model identifiers table, which is
re-verified whenever a new Claude model ships.

All skills always reply to the user in the language the user writes in.

## Hosts, models, and lifecycle limits

Both marketplaces expose the same plugin folders. Claude Code reads `skills/`,
Codex reads `skills-codex/`, and the shared references live under `skills/`.
Antigravity, the third host, reads the same `skills/` tree as Claude Code.
Claude Code and Codex discover the four orchestration skills (`super-plan`, `ship`,
`auto-ship` and `multi-model`) plus the `critical-review` skill; Antigravity
discovers the same skills. The exact-profile roster
is deliberately narrower than a claim that every profile is a production route:

| Host | Exact model IDs with a profile | Role / effort conclusion |
|---|---|---|
| Claude Code | `claude-opus-5-5`, `claude-fable-5`, `claude-opus-5`, `claude-opus-4-8` | Existing Claude routes retain each profile's documented role and effort guidance. |
| Claude Code | `claude-fable-5-1` | Orchestrator and reviewer profiles for a session on it; deprecated as a routed model since 2026-11-13 — approved plans still run it, new plans never choose it ([decision 020](docs/decisions/020-fable-5-2-premium-fable-5-1-deprecated.md)). |
| Claude Code | `claude-fable-5-2` | Orchestrator and reviewer profiles for the user's own session; as an executor, research agent, ladder rung or supervisor a premium route used only on the user's word, recorded in `approvals.premium` ([decision 020](docs/decisions/020-fable-5-2-premium-fable-5-1-deprecated.md)). |
| Codex | `gpt-5.6-sol` | Exact profile exists; no executor, orchestrator, reviewer, or supervisor role/effort is production-supported by the 2026-09-04–05 UTC calibration. |
| Codex | `gpt-5.6-terra` | Exact profile exists; no executor, orchestrator, reviewer, or supervisor role/effort is production-supported by the 2026-09-04–05 UTC calibration. |
| Codex | `gpt-5.6-luna` | Exact profile exists; no executor, orchestrator, reviewer, or supervisor role/effort is production-supported by the 2026-09-04–05 UTC calibration. |
| Codex | `gpt-6-sol` | Retained for previously approved plans. Earlier executor, supervisor and reviewer measurements are in the [September calibration](tests/eval/gpt-6-results-2026-09-23.md). |
| Codex | `gpt-6.2-sol` | Standard executor, Luna escalation rung, research agent, seam auditor, fresh wave supervisor and final reviewer. Both plugins recognize the exact active seat. |
| Codex | `gpt-6.3-astra` | Active orchestrator or reviewer, and the only premium Codex child. As a child it requires authorization for the exact model and role. An Astra executor needs a separate supervisor of the same generation. |
| Codex | `gpt-6.1-sol` | Advisory drift judge and a measured final reviewer for earlier approved plans. Approved earlier execution plans keep their exact IDs. [Review qualification](tests/eval/gpt-6-1-sol-results-2026-09-29.md) |
| Codex | `gpt-6-luna` | Standard executor for narrow edits with complete instructions. The optional escalation rung for new plans is GPT-6.2 Sol. |
| Antigravity | `gemini-4-hydrogen` | Standard executor at `high` for clear specs; closed research lookups and the seam audit at `medium`; the drift judge at `low`. Nothing locally calibrated. |
| Antigravity | `gemini-4-neon` | Heavy executor, the rung after Hydrogen and the last default rung, supervisor of every wave from a fresh session, untrusted content and open research, all at `high`. Nothing locally calibrated. |
| Antigravity | `gemini-4-carbon` | Premium, only on the user's word: hardest tasks and the rung after Neon at `high` (its maximum; `medium` for interactive work). Nothing locally calibrated. |
| Antigravity | any other model ID, Claude and GPT models offered through agy included | The generic profile applies. |
| Any | any other model ID | The generic profile applies; missing identity/effort stay unknown, and no model-specific reliability claim follows. |

A bare family label such as **GPT-6** does not select any exact profile by
itself: Codex CLI 0.155.1 gives Astra, Sol, and Luna the identical host
instruction "You are Codex, an agent based on GPT-6" (verified 2026-09-23), so
that phrase cannot distinguish between them and the skills load the generic
profile instead. An exact ID takes priority; unsupported IDs or unresolved
conflicts select generic. Quotes and available child-model lists are not
session identity.

The `gpt-5.6` alias normalizes only to `gpt-5.6-sol`; it is not a plan model
ID. The dated record is
[`tests/eval/gpt-5-6-results-2026-09-04.md`](tests/eval/gpt-5-6-results-2026-09-04.md):
the final post-fix regression recorded 87 default rows (63 pass, 24 fail) with
3/24 required skill cells passing; its critical run recorded 204 rows
(162 pass, 42 fail).
Therefore every GPT-5.6 seed route is **unsupported** and must delegate the
routing decision upward to a separately supported provider route or an
authorized calibration. The result does not turn invalid or failed cells into
support.

An Astra session can plan and review without purchasing an Astra child. New Codex waves assign mechanical work to Luna and ordinary or difficult work to GPT-6.2 Sol. Sol supervises from a fresh session at `high`. When the user authorizes Astra execution, record the exact ID in `approvals.premium`, the reason in `astra_executor_reason`, and a separate supervisor with that same ID. The only premium Codex child is `gpt-6.3-astra`. `gpt-6.2-astra` and `gpt-6-astra` are no longer supported: a plan that names one fails the plan check until it is amended to `gpt-6.3-astra` under a new approval, and a session on one gets the generic profile. [GPT-6.3 Astra decision](docs/decisions/024-gpt-6-3-astra.md) · [GPT-6.2 routing decision](docs/decisions/021-gpt-6-2.md)

The drift hook sends the 6.3 Astra seat and the 6.2 Sol seat to the existing `gpt-6.1-sol` judge at `high`. Claude Code uses `claude-haiku-5-5` at `low`. The system card describes the models' ability to carry out tasks. The project's review and supervision fixtures measure how they judge someone else's work. [GPT-6.3 Astra card analysis](plugins/orchestration/skills/multi-model/references/gpt-6-3-dossier.md) · [GPT-6.2 card analysis](plugins/orchestration/skills/multi-model/references/gpt-6-2-dossier.md) · [GPT-6.2 local evaluation](tests/eval/gpt-6-2-results-2026-11-17.md)

Claude Code 2.1.287+ loads a UI-free lifecycle mod with each plugin. It obtains
the main session model directly from the host, including headless sessions, and
refreshes runtime context at lifecycle starts or a changed-model prompt. Child
identity is explicitly unknown rather than borrowed from the parent. Effort
fallback and profile/calibration guards remain in force. Codex loads the separate
classic-only hook configuration. See the [live adapter checks](tests/eval/claude-runtime-mod-results-2026-10-06.md)
for the tested scenarios and remaining limits. The mod uses the host memory loader
for applicable AGENTS.md files, preserving existing instructions and read rules.
The [quiet-review follow-up](tests/eval/quiet-native-memory-results-2026-10-06.md)
records the final dual-host checks and all retained failed approaches.

Both Codex manifests intentionally retain their `hooks` fields, including the
orchestration advisory drift hook. Lifecycle behavior is host-dependent;
**ChatGPT surfaces do not run Codex lifecycle hooks**. Treat hooks as advisory
where supported, never as a substitute for the plan, worktree, contract, and
independent-supervisor safety model. The generic plugin validator bundled with
some tooling is not authoritative for these manifests because it rejects the
approved `hooks` field when PyYAML is unavailable; repository contracts and a
real disposable Codex install rehearsal are the release checks.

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
`gemini-4-neon` or `gemini-4-hydrogen` at `high` it is
`Review route: Antigravity in-session review on <model> at high (measured 2026-12-18: clean 5/5, planted 5/5)`;
for any other model or effort it is
`Review route: Antigravity in-session review (no local review gate measured)`.
Every child also loads the user's globally installed agy skills and hooks; no
flag turns them off. [Antigravity routing](plugins/orchestration/skills/multi-model/references/antigravity-routing.md)

**Not verified on Antigravity.** The local runs are small: one lane of four
closed tasks for the executor, four scenarios for the supervisor, one fixture
for the review and 16 cases for the drift judge. Carbon in any role, Neon as
executor, the research routes, a rework or an escalation on a real model,
review recall on a real pull request and the right effort per role are
unmeasured. The live check of the first Antigravity release through the real
`agy` CLI ran once per case; the
[results record](tests/eval/antigravity-gemini-4-results-2026-12-18.md) lists
the runs and what was not run live.

## Installation

### Claude Code installation

```
/plugin marketplace add TemMax/agent-skills
/plugin install orchestration@temmax
/plugin install code-review@temmax
/plugin install visuals@temmax
```

### Codex installation

Clone this repository, then register that checkout as the repository/team
marketplace (replace the path, but keep the selector name):

```bash
codex plugin marketplace add /absolute/path/to/agent-skills
codex plugin list --marketplace temmax --available --json
codex plugin add orchestration@temmax --json
codex plugin add code-review@temmax --json
codex plugin add visuals@temmax --json
codex plugin list --marketplace temmax --json
```

Do not use a personal marketplace for this repository.

### Antigravity installation

agy installs each plugin straight from its folder in this repository; there is
no marketplace step:

```bash
agy plugin install https://github.com/TemMax/agent-skills/tree/main/plugins/orchestration
agy plugin install https://github.com/TemMax/agent-skills/tree/main/plugins/code-review
agy plugin install https://github.com/TemMax/agent-skills/tree/main/plugins/visuals
```

agy shows the skills as `<plugin>:<skill>`, for example
`orchestration:ship` or `code-review:critical-review`, and a prompt that starts
with `/code-review:critical-review ` invokes one explicitly.

To check a candidate without installing it, copy this checkout's `plugins/`
folders into `<fixture>/.agents/plugins/` of a disposable git repository:
agy loads them for sessions started in `<fixture>`, `agy plugin list` does not
show them, and your installed plugins stay untouched.
`tests/eval/antigravity-live.py` does exactly this (see
[tests/README.md](tests/README.md)).

### Local validation before publishing

For local development, register this checkout as the `temmax` marketplace using
`codex plugin marketplace add /absolute/path/to/agent-skills --json` or
`claude plugin marketplace add /absolute/path/to/agent-skills --json`, then install
both plugins with that host's commands above. This changes the source for this
marketplace; use its original GitHub source again when returning to released
versions. Check the installed versions and open a new session. Do not copy files
into a plugin cache manually. Installing and validating packages calls no model;
behavioral evaluations are separate and require explicit authorization.

### Migrating from the old names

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

## Usage

There are two ways to invoke the skills.

**Automatic (primary).** The skills trigger on their own: each skill's
description is always in Claude's context, and a matching request loads the
skill automatically — just ask in plain text:

```
Decompose this into agents and run in parallel: <task>
Orchestrate this task across subagents: <task>
Разбей на агентов и запусти параллельно: <задача>
Review my uncommitted changes critically
Сделай критическое ревью ПР #42
```

**Explicit slash command.** Guarantees the skill loads. Everything after the
skill name is passed as the task description:

```
/orchestration:ship Add multi-currency support to the pricing module
/orchestration:super-plan Plan multi-currency support for the pricing module
/orchestration:multi-model Add multi-currency support to the pricing module
/code-review:critical-review <PR number optional>
```

`ship` runs the whole chain as one command: `super-plan` produces the plan
file whose machine half feeds the wave-runner directly (each task: json entry
+ its prose section as the description), `multi-model` executes it in
supervised waves on a pushed feature branch, `critical-review` closes the
loop on the PR — and the merge stays with the user: the agent merges only
when you ask, then cleans up. Each link also runs standalone.

Type `/orch` or `/code` and let autocomplete fill in the namespaced name.

**What to expect from planning.** `super-plan` researches the codebase and
asks you only about genuine product forks — collected in one batch — and
contradictions in the feature; with none, it asks nothing. It chooses the
supervisors and the review models itself and reports the design without
waiting for an answer. Then it stops once: one message with a summary of the
design and of the finished plan — its shape (the waves, the tasks that run in
parallel in each, the critical path in waves) and the routes, plus, inside
`ship`, the branch and the pull request — and waits for your approval to
start. The plan must pass the shipped linter (same-wave file overlap, contract
completeness) before you ever see it. No message, table or report carries a
time or cost estimate.

**What to expect from orchestration.** The orchestrator loads its profile,
shows you a table (task | model | effort | rationale), then launches the waves
through the shipped runner: every executor works in its own worktree, and a
separate judge session — never told which model wrote the work — checks out the branch, re-runs the contract's commands
itself and issues a verdict — executor self-reports are never trusted. Rework,
model escalation and the unsatisfiable-contract stop are code, not judgment
calls. A Codex wave no longer stops when only the sandbox blocks a check: the
runner runs that check outside the sandbox and the wave goes on; it stops for
the environment only when the machine itself is broken.
After each wave the orchestrator removes the merged tasks' worktrees and
`wave/<id>` branches; the final report lists what is left under `Left behind:`
together with the command to clean up after the merge, written out in the
report as the cleanup script printed it, ready to run. Ask it to merge the
pull request, or tell it you merged it yourself: once it has confirmed the
merge, it moves the checkout to the default branch, removes the run records
and deletes the feature branch, locally and on the remote — only what the run
created, clean and already merged — and asks nothing; whatever stays is listed
with the reason.

During fixes the agent decides by itself whether to fix directly or through
agents, and your direct instruction ("fix it yourself", "use agents") wins; it
does not ask you to approve a route or a model. It asks only about a
contradiction in the feature, a change of scope, weakening or removing a test,
an irreversible action on something the run did not create, replies in
colleagues' threads, a push to a branch or pull request that is not yours, and
the merge. A premium model is used only on your word, which you can give once
as a line in your instruction files (`AGENTS.md`, `CLAUDE.md`).

**What to expect from ship.** No question of its own: that the feature branch
will be pushed and a PR opened is stated in planning's single start approval.
After that approval the flow stops only where the link
skills' own gates and the questions listed above for orchestration apply. ship ends at a reviewed PR with its threads answered; the merge always
stays with you.

**What to expect from auto-ship.** It runs only when you name it or ask for
ship with a word such as "autonomously", "on your own" or «автономно». Then
nothing is asked, the start approval included: you get pull requests left to
merge, a short reply, a report page under `.context/visuals/` and, when
something stayed open, entries in `.context/journal.md` to go through. The
reviews stop after three cycles per pull request, and bugs outside the feature
come as a list of issue candidates, not as fixes or created issues.
It merges a final pull request only when the request itself says so in
explicit words ("…and merge it yourself", «и слей сам»), and then only one
that is ready; otherwise it never merges.

**What to expect from review.** The reviewer loads its profile, detects the
scope (a named PR, a PR opened this session, uncommitted changes, or the
session's own commits), reads the PR description and every comment thread first
when reviewing a PR, verifies findings by running what is cheap, and delivers a
short summary plus one findings table tiered Blocker / Important / Medium / Low
/ Nit. The review is read-only — fixes happen only when you ask afterwards.

**What to expect from visuals.** Ask to see something ("show me how X differs
from Y", "visualize the plan"), ask a question whose answer is clearly a
picture, or finish work that can be seen, and the agent writes
`.context/visuals/<date>-<slug>/index.html` in the workspace and checks it with
`page-check.mjs`. Its reply still stands on its own: the conclusion in two or
three lines and every question you must answer, with lettered options you can
answer in the chat (the page does not repeat them); then the page, rendered in the conversation when the host
can (T3 Code's `html_render`, for example), and always a link to the file.
Ordinary answers stay text. The page stays after cleanup unless you approve
deleting it.

To verify the plugins are installed, run `/plugin` and look for
`orchestration`, `code-review` and `visuals` with their skills listed. On
Antigravity, `agy plugin list` lists the installed plugins.

## Release history

Release notes live in [CHANGELOG.md](CHANGELOG.md).

## Migration from 1.x

The orchestration 1.4.0 / code-review 1.1.0 releases collapsed the per-model
skill variants and dropped the sonnet-only experiment (current versions:
orchestration 4.28.2, code-review 1.25.0, visuals 0.2.0):

| Before | After |
|---|---|
| `multi-model`, `multi-model-opus` | `multi-model` (loads its own profile) |
| `critical-review`, `critical-review-opus` | `critical-review` (loads its own profile) |
| `sonnet-only`, `sonnet-only-opus` | removed |

The `-opus` slash commands no longer exist. Use the base name on any model.

## Releasing

A release PR raises the versions: the three `plugin.json` files per plugin
(`.claude-plugin`, `.codex-plugin`, `.antigravity-plugin`), the
skills' `version:` frontmatter, and the literals in `tests/structure.sh`. It
also adds a `## X.Y.Z` section at the top of [CHANGELOG.md](CHANGELOG.md);
`tests/structure.sh` checks that heading against the orchestration version.
A release that changes only another plugin still raises the orchestration
patch version, since that version names the release (4.25.1 shipped visuals
0.1.0 with orchestration otherwise unchanged).

Every release section starts with a `### Highlights` block written for the
channel's readers, not for the changelog's own readers: bullets are very
short and grouped per skill (`**<skill>**`), 1–3 bullets per skill, each
bullet at most 70 characters, in plain language with no internal details.
The block is the group and bullet lines right after `### Highlights`; any
other text — including a blank line followed by prose — ends it, as does
the next heading or the end of the file. For example:

```
### Highlights

**multi-model**
- Stops on a broken environment, not on the task
- Codex workers can build and commit in the sandbox
```

`scripts/changelog-highlights.sh <version>` extracts that block; a section
without one fails it — and the announcement below — with `changelog-highlights:
no "### Highlights" in "## <version>" of CHANGELOG.md` on stderr, exit 1.

When that section reaches `main`, [`.github/workflows/announce.yml`](.github/workflows/announce.yml)
posts its Highlights block — and only that block — to the Telegram channel
through `scripts/announce-changelog.sh`. The first `CHANGELOG.md` announces
only its newest release.

To re-announce a release, run the workflow by hand (`workflow_dispatch`,
input `version`).

The workflow needs the `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID` secrets.
Without them it skips the announcement with a notice.

Setting the secrets:

```zsh
repo=TemMax/agent-skills
read -rs "token?Bot token: "; echo
read -r "chat?Chat id (@channel or -100…): "
print -rn -- "$token" | gh secret set TELEGRAM_BOT_TOKEN --repo "$repo"
print -rn -- "$chat"  | gh secret set TELEGRAM_CHAT_ID  --repo "$repo"
unset token chat
```

The bot must be an admin of the channel allowed to post.

Previewing locally: `scripts/announce-changelog.sh --dry-run --version <version>`.

## Local development

```bash
claude --plugin-dir /path/to/agent-skills/plugins/orchestration
claude --plugin-dir /path/to/agent-skills/plugins/code-review
claude --plugin-dir /path/to/agent-skills/plugins/visuals
```

Run the offline release suite before changing a plugin:

```bash
./tests/run.sh
bash tests/eval/gpt-5-6-matrix.sh --self-test
```

Changes to plugin behavior also require live validation of the affected
scenarios in real Claude Code and Codex sessions before being called verified
or release-ready. Start with a bounded, relevant fixture set; offline tests do
not replace it. See [AGENTS.md](AGENTS.md) and the
[test bench](tests/README.md#available-test-bench). Record actual loaded versions,
outcomes and usage, including failures and any blocked checks. A change that
affects Antigravity is checked through the real `agy` CLI with
`tests/eval/antigravity-live.py`.

The semantic matrix requires a fresh caller-owned result directory and calls
the provider it configures; for example,
`bash tests/eval/gpt-5-6-matrix.sh --critical --results /absolute/path/to/new-critical-run`.
The bare `--critical` command intentionally exits before calls when no results
directory is supplied. The large semantic matrix is a separate calibration,
not a default expansion of the targeted live validation above. Model calls, when expressly
authorized for a fresh calibration, can be expensive: inspect the dated
results' measured usage and cost caveats first.
The final merge and any real PR/push remain user-authorized boundaries.

## Repository layout

```
.claude-plugin/
  marketplace.json     # lets this repo act as its own marketplace
.agents/plugins/
  marketplace.json     # repository/team Codex marketplace
.github/workflows/
  announce.yml          # posts a new CHANGELOG.md release section to Telegram
CHANGELOG.md            # release notes, newest first
scripts/
  announce-changelog.sh     # finds and announces newly released CHANGELOG.md sections
  changelog-new-versions.sh # lists versions added to a changelog between two commits
  changelog-section.sh      # prints one version's section body from a changelog
  changelog-highlights.sh   # prints one version's "### Highlights" block from a changelog
  telegram-notify.sh        # sends one release's announcement to Telegram
plugins/
  orchestration/
    .claude-plugin/plugin.json
    .codex-plugin/plugin.json
    .antigravity-plugin/plugin.json  # agy manifest: name, version, description; no skills or hooks keys
    hooks.json                   # agy hooks: runtime-context on SessionStart/PreInvocation, drift-check on Stop
    hooks/                       # orchestration lifecycle context and Stop gate
      hooks.json                 # runtime identity plus orchestrator-drift Stop registration
      runtime-context            # plugin-scoped Claude/Codex/Antigravity model context
      drift-check                # provider-aware advisory Stop judge adapter (gemini-4-hydrogen on Antigravity)
      drift-check.test.sh        # offline drift behavior contract
    skills-codex/                # Codex entrypoints; shared references stay in skills/
      ship/SKILL.md
      auto-ship/SKILL.md
      super-plan/SKILL.md
      multi-model/SKILL.md
    skills/
      ship/
        SKILL.md               # the pipeline conductor (no references of its own)
      auto-ship/
        SKILL.md               # ship as an autonomous run, on the explicit word only
        WORKFLOW.md            # the rules of a run that asks nothing
      super-plan/
        SKILL.md
        references/
          plan-lint.mjs          # the plan rules as code
          LICENSE-superpowers    # MIT attribution (Jesse Vincent)
      multi-model/
        SKILL.md
        references/
          wave-cleanup.mjs           # removes merged tasks' worktrees and branches, then the run records
          worktree-env.mjs           # shared worktree links, writable caches, environment-block detection
          child-guard.mjs            # stops a runner's children when the runner itself dies
          wave-runner.workflow.mjs   # the escalation ladder as code
          wave-launch.mjs            # generates the Claude wave launch script
          claude-wave-adapter.md     # Claude host adapter: invoke the shipped runner
          contract-amendment.md      # the contract amendment flow
          verdicts.md                # verifier facts and supervisor verdicts
          orchestrator-drift-hook.md # how the drift hook works and what it costs
          codex-wave-protocol.md     # native Codex action loop
          codex-wave-state.mjs       # deterministic Codex state and verifier
          codex-wave-runner.mjs      # default Codex wave adapter: drives codex-wave-state.mjs per task
          antigravity-models.mjs     # Gemini 4 plan IDs, their efforts, tiers and ladder order
          antigravity-child.mjs      # launches one headless sandboxed agy child
          antigravity-wave-runner.mjs # Antigravity wave adapter: runs children, commits executor work
          antigravity-wave-adapter.md # how an Antigravity wave is launched and read
          antigravity-routing.md     # Antigravity host rules and Gemini 4 routes
          supervisor-prompt.md
          orchestrator-{opus-5-5,fable-5-2,fable-5-1,fable-5,opus-5,opus-4-8}.md
          orchestrator-gpt-5-6-{sol,terra,luna}.md
          orchestrator-gpt-6-3-astra.md
          orchestrator-gpt-6-2-sol.md
          orchestrator-gpt-6-sol.md
          orchestrator-gpt-6-1-sol.md
          orchestrator-gpt-6-luna.md
          orchestrator-gemini-4-{carbon,neon,hydrogen}.md
          orchestrator-generic.md
          model-dossiers.md
          gpt-5-6-dossier.md
          gpt-6-3-dossier.md
          gpt-6-2-dossier.md
          gpt-6-sol-dossier.md
          gpt-6-1-sol-dossier.md
          gpt-6-luna-dossier.md
          gemini-4-dossier.md
  code-review/
    .claude-plugin/plugin.json
    .codex-plugin/plugin.json
    .antigravity-plugin/plugin.json  # agy manifest
    hooks.json                   # agy hooks: runtime-context on SessionStart/PreInvocation
    hooks/                       # code-review/hooks/ lifecycle context
      hooks.json                 # independently installable runtime-context registration
      runtime-context            # plugin-scoped Claude/Codex/Antigravity model context
    skills-codex/                # Codex entrypoint; shared references stay in skills/
      critical-review/SKILL.md
    skills/
      critical-review/
        SKILL.md
        references/
          reviewer-{opus-5-5,fable-5-2,fable-5-1,fable-5,opus-5,opus-4-8}.md
          reviewer-gpt-5-6-{sol,terra,luna}.md
          reviewer-gpt-6-3-astra.md
          reviewer-gpt-6-2-sol.md
          reviewer-gpt-6-sol.md
          reviewer-gpt-6-1-sol.md
          reviewer-gpt-6-luna.md
          reviewer-gemini-4-{carbon,neon,hydrogen}.md
          reviewer-generic.md
          reviewer-dossier.md
          gpt-5-6-reviewer-dossier.md
          gpt-6-3-reviewer-dossier.md
          gpt-6-2-reviewer-dossier.md
          gpt-6-sol-reviewer-dossier.md
          gpt-6-1-sol-reviewer-dossier.md
          gpt-6-luna-reviewer-dossier.md
          gemini-4-reviewer-dossier.md
  visuals/
    .claude-plugin/plugin.json
    .codex-plugin/plugin.json      # no hooks: the plugin selects no model profile
    .antigravity-plugin/plugin.json # agy manifest; no hooks
    skills-codex/                  # Codex entrypoints; shared files stay in skills/
      visual-explanation/SKILL.md
      visual-demo/SKILL.md
    skills/
      visual-explanation/
        SKILL.md
        references/
          page-standard.md         # the page rules both skills follow
          page-check.mjs           # zero-dependency page validator (tests/lib/page-check.test.mjs)
        assets/explanation.html    # explanation template
      visual-demo/
        SKILL.md
        assets/
          demo.html                # demo template
          media/placeholder-*      # placeholders the template passes with; a copied page must replace them
tests/                           # structure / contracts / behaviour / live eval
  run.sh                         # ./tests/run.sh [--live]
  contracts/antigravity-*.test.sh, contracts/gemini-4-*.test.sh,
  contracts/{orchestration,reviewer}-gemini-profiles.test.sh
                                 # Antigravity and Gemini 4 contracts
  lib/antigravity-{child,models,policy,wave-runner}.test.mjs
                                 # offline tests of the Antigravity scripts
  fixtures/plans/antigravity-clean.md # a lint-clean Antigravity plan
  eval/
    model-cli.sh                 # headless eval model adapter: claude, codex or agy (EVAL_PROVIDER=antigravity)
    antigravity-live.py          # Antigravity live checks against a disposable fixture
    antigravity-live.test.py     # its offline test with a stub agy
    antigravity-gemini-4-results-2026-12-18.md # offline and live results
```
