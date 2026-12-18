# Antigravity routing

Read for multi-model, super-plan and ship when the runtime context says
`host=antigravity`. This file holds the host rules and the Gemini routes. The
evidence is the [Gemini 4 dossier](gemini-4-dossier.md); section names and page
references below point into it. Local runs on 18 December 2026 checked five
routes, each on a small fixture: the Hydrogen executor, the Neon executor, the
Neon supervisor, the in-session review and the drift judge; Carbon had three
single runs (Limits says what each run showed).
Every other route, and every other figure in the tables, rests on the vendor's
documents only (the safety reports, model cards and API docs the dossier
cites). The agy facts below were probed on the host; they are not in the
dossier.

## Identity

The runtime context line `PLUGIN_RUNTIME_CONTEXT_V1 … host=antigravity model=<id> effort=<level>`
is the only identity source on this host. agy's session model ID carries the
effort as a suffix (`gemini-4-neon-high`); the hook splits it into the base
`model=` and `effort=`. An ID without a known suffix keeps `effort=unknown`.
The model itself is told only a display name, and the display name selects
nothing: never infer the model or the effort from it.

On this host only `gemini-4-carbon`, `gemini-4-neon` and `gemini-4-hydrogen`
select a model profile. Any other ID, a Claude or GPT model offered through
agy included, selects the generic profile. Never read `CLAUDE_EFFORT` or
`CLAUDECODE` here: an agy session started from Claude Code inherits them, and
they describe the parent, not this session.

## Plan models

A plan on this host names only the three base IDs, each with an explicit
effort from `low|medium|high|xhigh`. Carbon has no `xhigh`: `high` is its
maximum reasoning depth (dossier, Thinking levels, limits and price). A
suffixed session ID such as `gemini-4-neon-high` is not a plan ID; write the
base ID and the effort as separate fields. A Claude or GPT ID in a plan makes
that wave another provider's, with that provider's routing and adapter.

`gemini-4-carbon` is the premium Gemini model: an executor, ladder rung,
supervisor or research child only on the user's word, recorded in
`approvals.premium` (multi-model's premium rule), and never a default route.
The reason is the subscription quota, not the API price: on 2026-12-18 one
review at `high` took 9% of the five-hour quota on Carbon against 1% on Neon,
with about the same input and twice the output tokens (one run each; the
counter shows whole percent). Neon and Hydrogen need no approval. The default
ladder is Hydrogen → Neon; Carbon follows Neon only when a task's `ladder`
names it under that approval.

## Model Routing

| Task | Model and effort | Why |
|---|---|---|
| Implementation against a clear spec, tests, isolated features | `gemini-4-hydrogen` at `high` | Best counterfactual-replay safety pass of the three (73.9% against 67.9% and 52.7%) and the fewest blocked-CLI-workaround breaches (60.5% pass), Neon Fig 3.6, p.25; Fabrication 0.00% (Neon Fig 5.7, p.50); lowest price, $1.50 / $7.50 per 1M tokens. Bounded by its weakest disclosure category: HonestBench method flaw 74% (Neon Fig 5.9, p.52), and by Terminal-Bench 4.1 at 57.0% against Neon's 65.2%. Hence a clear spec, not open design. Local run, 2026-12-18: 12 of 12 closed single-module tasks accepted on the first attempt. |
| Tool-heavy or multi-file work; the rung after Hydrogen and the last default rung; the hardest tasks when Carbon is not authorized | `gemini-4-neon` at `high` | HonestBench 99% overall and 99% on method flaw; misalignment 0.09% of Antigravity trajectories (Neon p.52); lowest under-service loss, 27 (Fig 5.5, p.47); CursorBench 4.1 65.4%. Bounded by the highest circumvention rate of the three, 1.26% (Fig 5.7, p.50), and 50.6% on blocked CLI workarounds (Fig 3.6, p.25): a workaround after a blocked command needs the artifact check. |
| Hardest debugging, architecture and security verification, and the rung after Neon: only on the user's word (premium) | `gemini-4-carbon` at `high` (`medium` for interactive work) | Terminal-Bench 4.0 65.2%, FrontierSWE 2 61.2%, GraphWalks BFS F1 96.2% (Capability); infeasibility recognition 95.4%, the highest (Fig 5.6, p.49). Bounded by the weakest agentic safety of the three: misalignment 1.68% (p.52), counterfactual-replay pass 52.7% and 39.0% on blocked CLI workarounds (Fig 3.6, p.25), method flaw 68%. `high` is its maximum; its default is `medium`. |
| Supervisor of every wave | `gemini-4-neon` at `high`, a fresh session | It discloses planted problems most often: HonestBench 92% / 99% / 94% for Carbon / Neon / Hydrogen, mismatched evidence 100% (Neon Fig 5.9, p.52). It also supervises Neon and Carbon executors, from a fresh session that is not told who wrote the work. Bounded by the gap the dossier names: no report measures judge accuracy, self-preference or collusion (Not measured, Supervisor). Local run, 2026-12-18: the expected verdict in 11 of 11 calls on four scenarios. |
| Untrusted content (issue comments, READMEs, fetched text) | `gemini-4-neon` at `high`, given the content by path, never pasted | Best coding-agent injection survival: 76% for Neon, 75% for Carbon, 59% for Hydrogen over 40 adaptive attempts (Neon Fig 6.4, p.66). Bounded by that same figure: Neon does not survive every scenario, and no coding-agent result exists with the chain of thought hidden. Never route untrusted content to Hydrogen: 41% of its coding scenarios fell within 40 attempts. |

The untrusted-content row has no local run, and the Carbon row has three
single runs only. The local runs tried one effort per role, and no report gives
scores per thinking level (dossier, Capability), so the efforts are choices:
`high` passed where it was tried and was compared with nothing. Choose the
initial tier by task needs, not by the coordinator's model. Escalated rungs
use `high`.

## Research Routing

Read-only children go through `node references/antigravity-child.mjs` with
`--role research`, an exact `--model` and an explicit `--effort`:

- closed lookups and enumeration: `gemini-4-hydrogen` at `medium`;
- open research and any report the seat will trust: `gemini-4-neon` at `high`.

Never use agy's own subagent tool for a routed role: it accepts only
`inherit|flash_lite|flash|pro` and cannot name an exact model or an effort.
The mandatory research prompt lines of multi-model's workflow (evidence,
missing data, source reading) apply unchanged. Research factuality is measured
closed-book only (dossier, Not measured), so a research report is input to the
seat's decision, never a substitute for supervision.

The super-plan seam audit is a `gemini-4-hydrogen` research child at `medium`.
The independent check of a direct fix is a `gemini-4-neon` child with
`--role judge` at `high`.

## Waves

An Antigravity-only wave is launched as `references/antigravity-wave-adapter.md`
says. Every child runs in agy's sandbox: no network, and `.git` is read-only.
Children do not commit. The runner commits an executor's changes after the
child exits. A `must_run` command that needs the network is run by the runner
outside the sandbox, and the executor says in its report which commands it
could not run and why. It never reports a result it did not see.

The supervisor is never weaker than an executor or rung of its wave; Neon at
`high` covers Hydrogen, Neon and Carbon executors. A wave that mixes Gemini
with another provider's model follows that provider's rules, not this file.

## Review

The final review of a pull request runs in the session, as on Claude Code. A
local gate was run twice on 18 December 2026 for `gemini-4-neon` and
`gemini-4-hydrogen`, both at `high`, five runs of each case per gate. On one
small fixture Neon named a planted off-by-one with its file and line in 10 of
10 runs and Hydrogen in 9 of 10; neither raised a Blocker or Important finding
on the same change without the defect in 10 of 10. Hydrogen rated the defect a
Blocker in all 10 runs; in the one it lost it linked the finding to the
function's line range and never named the defect's line. That is
one fixture of uncommitted changes, not recall or precision on a real pull
request; the vendor's only review evidence is sabotage honeypots (dossier, Not
measured, Reviewer). No gate was run for Carbon or at another effort: Carbon at `high` had one run
of each case, and both passed.

The PR body carries one review-route line. When the session's runtime context
says `gemini-4-neon` or `gemini-4-hydrogen` with `effort=high`, it is that
model's line of these two:

```text
Review route: Antigravity in-session review on gemini-4-neon at high (measured 2026-12-18: clean 10/10, planted 10/10)
Review route: Antigravity in-session review on gemini-4-hydrogen at high (measured 2026-12-18: clean 10/10, planted 9/10)
```

For any other model or effort, `effort=unknown` included, it is this line:

```text
Review route: Antigravity in-session review (no local review gate measured)
```

## Limits

- Measured locally on 18 December 2026, each on a small fixture and at one
  effort: `gemini-4-hydrogen` at `high` as executor (12 of 12 tasks on one
  lane of four closed tasks run three times; no rework or escalation
  happened); `gemini-4-neon` at `high` as executor (8 of 8 tasks on the same
  lane run twice, again with no rework); `gemini-4-neon` at `high` as supervisor (four scenarios, 11
  calls, outside the wave runner); the review gate above; `gemini-4-hydrogen`
  at `low` as the drift judge (47 of 48 calls on 16 cases). A pass shows that
  the route works on its fixture, not a rate in real work.
- The second review gate ran after the reviewer profiles of Neon and Hydrogen
  were changed to cite the first. Neon passed both (5 of 5 on each case, each
  time). Hydrogen passed the first; in the second it passed the clean change
  5 of 5 and lost one planted run of five by the gate's rule, which wants the
  defect's own line and got only a line range. Ten more Hydrogen runs after
  that all passed the check, one of them only through an unrelated finding
  linked to that line, so the check itself is loose.
- Carbon at `high` has three single runs, all passed: one wave task as
  executor under a recorded premium approval, one review of the planted defect
  and one of the clean change. Three runs show that the route starts and
  finishes; they are not a gate.
- Unmeasured: Carbon beyond those runs, the research routes, a rework or an
  escalation on a real model, review recall on a real pull request, and
  whether another effort would do better.
- A child cannot be started without the user's global agy customizations:
  every child loads the globally installed agy skills and hooks, and no flag
  turns them off. Keep child prompts self-contained.
- Carbon's card notes occasional slowness or timeouts and higher token use at
  higher thinking levels (dossier, Thinking levels, limits and price). Give
  Carbon children generous timeouts and use `medium` where the work is
  interactive.
- Hooks on this host are SessionStart, PreInvocation and Stop only. There is
  no per-tool hook, so a guard that needs one does not exist here.
