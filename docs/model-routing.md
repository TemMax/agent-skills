# How the model routing works

[← Back to the README](../README.md)

Each skill works on **whatever model the session runs on**: it reads its own
model identity and loads the matching profile from `references/`.

## Which profile a session loads

Claude Code states the session model in the system prompt ("You are powered by
the model named X. The exact model ID is Y"). Step 0 of each skill maps that ID
to exactly one profile file and forbids reading the others:

| Model ID | orchestration profile | code-review profile |
|---|---|---|
| `claude-opus-5-6` (any context suffix) | `references/orchestrator-opus-5-6.md` | `references/reviewer-opus-5-6.md` |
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

## Claude models

Opus 5.6 (`claude-opus-5-6`) is the **default heavy executor, verifier,
open-research route and wave supervisor** since 21 December 2026, at Opus 5.5's
prices ($4 / $20 per million input/output tokens). On FrontierCode 2.0 it scores
about 56 at `medium` for about $1.35 a task, where Opus 5.5 reached 47.3 at
`max` for $12.87 (5.6 card, pp. 222–224). Quality on scoped coding is almost
flat across effort levels, so the effort follows the cost of a miss: `medium`
for hard but clear work and for work that must match a picture, `high` for
debugging, verification and judging, `xhigh` for one long session
([decision 027](decisions/027-opus-5-6-article.md) for pictures). It requires
30-day data retention; some zero-retention agreements are exempt.

Sonnet 5.6 (`claude-sonnet-5-6`) is the **default executor**, at Sonnet 5.5's
prices ($2 / $10): `medium` for routine work, `high` for non-trivial work. At
`xhigh` it costs more than Opus 5.6 at `medium` and scores lower, so a task that
hard goes to Opus. It also supervises waves whose every task is Haiku 5.5.
Both models passed the local supervisor check before they took those seats
([decision 026](decisions/026-opus-sonnet-5-6.md),
[measurements](../tests/eval/opus-sonnet-5-6-results-2026-12-21.md)).

Opus 5.5 (`claude-opus-5-5`) was the default heavy route until then. New plans
name it only where 30-day data retention is not possible; approved plans still
run. Sonnet 5.5 (`claude-sonnet-5-5`) is retired as a route on the same terms as
Sonnet 5. What follows is Opus 5.5's own record: an upgrade to Opus 5 on every evaluation in its summary
table at a lower list price ($4 / $20 per million input/output tokens vs Opus
5's $5 / $25), and it matches Fable 5.1 as the most injection-robust route
through tool results (IPI 0.1% at k=1). Untrusted text must still be handed to
it by path, not pasted: compliance with instructions planted in pasted text
rises from 2.1% at default effort to 7.4% at max. Grounded in the Claude Opus
5.5 system card (230 pp., September 2026).

Opus 5 (`claude-opus-5`) is the **previous default heavy executor and
verifier**, kept for approved plans; Opus 4.8 is retained only for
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
route names it ([decision 020](decisions/020-fable-5-2-premium-fable-5-1-deprecated.md),
which replaced the seat-only rule of
[decision 019](decisions/019-fable-5-2.md)). The profiles carry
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
(decision 020; Opus 5.6 since decision 026). The rest of this paragraph is its history. It has its own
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

## Gemini 4 models on Antigravity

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
also takes the hardest tasks. Local runs on 18 December 2026 checked five
routes on small fixtures: Hydrogen and Neon at `high` as executors, Neon at
`high` as supervisor, the in-session review on Neon and Hydrogen at `high`,
and Hydrogen at `low` as the drift judge; Carbon at `high` had three single
runs, which is not a gate
([supervisor and drift judge](../tests/eval/gemini-4-calibration-results-2026-12-18.md),
[executor and review](../tests/eval/gemini-4-executor-review-results-2026-12-18.md),
[Neon executor, Carbon and the repeated gate](../tests/eval/gemini-4-neon-carbon-results-2026-12-18.md)).
Every other route rests on the vendor's documents only. No report gives scores
per thinking level and each local run tried one effort, so the efforts are
choices, not measured optima.
[Gemini 4 card analysis](../plugins/orchestration/skills/multi-model/references/gemini-4-dossier.md) ·
[review evidence](../plugins/code-review/skills/critical-review/references/gemini-4-reviewer-dossier.md) ·
[decision 025](decisions/025-antigravity-host-gemini-4.md)

## What a profile carries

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

## Effort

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

## Full model IDs

Plans and runner args name full Claude IDs, never
aliases: `claude-haiku-5-5`, `claude-sonnet-5-6`, `claude-opus-5-6`,
`claude-haiku-4-5-20251001`, `claude-sonnet-5` and `claude-sonnet-5-5` (retired
routes that stay valid for approved plans), `claude-opus-5-5` (only where 30-day
data retention is not possible, and approved plans), `claude-opus-5`, `claude-opus-4-8`, `claude-fable-5-2`
(premium) and `claude-fable-5-1` (deprecated, valid for approved plans).
Aliases are rejected by name because they re-point silently — on 2026-09-22
`opus` moved from Opus 5 to Opus 5.5, so every route still written as `opus`
would have changed model without an edit. By 2026-10-08 `sonnet` and `haiku`
had moved the same way, by 2026-11-10 `fable` had moved from Fable 5.1 to
Fable 5.2, and by 2026-12-21 `opus` and `sonnet` had moved to the 5.6 models. The one alias-only surface is the Claude Code Agent
tool, whose schema accepts only aliases; that exception is covered by the
probe-dated alias mapping in `multi-model`'s Model identifiers table, which is
re-verified whenever a new Claude model ships.

All skills always reply to the user in the language the user writes in.
