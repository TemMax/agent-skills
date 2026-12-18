# 025 — Antigravity as the third host, with Gemini 4 Carbon, Neon and Hydrogen

18 December 2026. Applies to orchestration 4.28.0, code-review 1.25.0 and
visuals 0.2.0 in Antigravity, Claude Code and Codex.

## Status

Accepted. Offline checks and one live run per case through the real `agy`
CLI are in the
[results record](../../tests/eval/antigravity-gemini-4-results-2026-12-18.md).

## Context

Google Antigravity's `agy` CLI (1.5.30) loads plugins with skills and hooks,
and its sessions run `gemini-4-carbon`, `gemini-4-neon` and
`gemini-4-hydrogen`. Until now the three plugins served only Claude Code and
Codex, and no profile covered a Gemini model: a Gemini session got the generic
profile and no route could name a Gemini child.

Facts about the host, probed on agy 1.5.30 on 18 December 2026 and kept in
[Antigravity routing](../../plugins/orchestration/skills/multi-model/references/antigravity-routing.md):

- A separate skill tree gets the slash name `code-review:..:skills-antigravity:…`;
  the plugin's `skills/` tree gets `<plugin>:<skill>`.
- The model is told only a display name. The session's model ID reaches a hook
  payload, with the effort as a suffix (`gemini-4-neon-high`).
- Hooks are SessionStart, PreInvocation and Stop. There is no
  UserPromptSubmit, SubagentStart or per-tool event.
- `agy -p` runs a headless call. With `--sandbox` it has no network and
  `.git` is read-only.
- agy's own subagent tool accepts only `inherit|flash_lite|flash|pro`: it
  cannot name an exact model or an effort.

The evidence about the models is Google DeepMind's November 2026 safety &
security reports for the three models and the October 2026 Argon report they
inherit from, their model cards and the API documentation, analysed in the
[Gemini 4 dossier](../../plugins/orchestration/skills/multi-model/references/gemini-4-dossier.md)
and the
[review evidence](../../plugins/code-review/skills/critical-review/references/gemini-4-reviewer-dossier.md).
The Neon report re-ran all three models on shared harnesses, so most
comparisons below come from it.

## Decision

**One shared `skills/` tree.** Antigravity loads the same `skills/` tree as
Claude Code; there is no `skills-antigravity/` tree. A separate tree would get
a mangled slash name in agy 1.5.30, and the shared tree already carries every
reference the skills read. Each plugin gains `.antigravity-plugin/plugin.json`
with the Claude manifest's name and version and a description that names
Antigravity; orchestration and code-review gain a root `hooks.json` in agy's
format. The Claude and Codex manifest descriptions stay as they are.

**Identity from the hook.** On SessionStart, and on the first model call of
each user turn (PreInvocation with `invocationNum` 0) when the model or effort
changed, the existing `hooks/runtime-context` reads agy's payload and prints
`PLUGIN_RUNTIME_CONTEXT_V1 plugin=<plugin> host=antigravity model=<id> effort=<level>`,
splitting the effort suffix off the session ID; an ID without a known suffix
keeps `effort=unknown`. This line is the only identity source on the host: the
display name selects nothing, and `CLAUDE_EFFORT` or `CLAUDECODE` inherited
from a Claude Code parent are never read. On `host=antigravity` only the three
`gemini-4-*` IDs select a model profile; any other ID, a Claude or GPT model
offered through agy included, selects the generic profile.

**A third plan provider.** Plans gain the provider `antigravity`: the linter,
the shipped Workflow policy registry and `antigravity-models.mjs` know the
three base IDs, each with an explicit effort (`low` to `xhigh`; Carbon stops
at `high`), tiers Hydrogen 2, Neon 3, Carbon 3, and the default ladder
Hydrogen → Neon. A suffixed session ID is not a plan ID.

**Carbon is premium.** `gemini-4-carbon` is named in a plan, in any role, only
on the user's word with a recorded `approvals.premium`, like Fable 5.2 and
GPT-6.3 Astra, and it is never reached by default escalation. The rule fixed
before the measurement was: premium if Carbon spends the subscription quota
more than twice as fast as Neon on the same task. On 2026-12-18 the same
planted-defect review at `high` took 9% of the five-hour quota and 2% of the
weekly quota on Carbon against 1% and 1% on Neon, with 59,641 against 58,769
input tokens and 23,649 against 11,042 output tokens; both found the defect.
One run each, and the counter shows whole percent, so the ratio is between
about 6 and 18. The API price ($4 / $20 against $3 / $15) does not show this
weight. Neon and Hydrogen need no approval.

| Role | Route |
|---|---|
| Implementation against a clear spec | `gemini-4-hydrogen` at `high` |
| Tool-heavy or multi-file work; the rung after Hydrogen | `gemini-4-neon` at `high` |
| Hardest debugging, architecture, security verification and the rung after Neon; premium, only on the user's word | `gemini-4-carbon` at `high` (`medium` for interactive work) |
| Supervisor of every Antigravity wave | `gemini-4-neon` at `high`, fresh session |
| Untrusted content | `gemini-4-neon` at `high`, given by path |
| Closed lookups and the seam audit / open research | Hydrogen at `medium` / Neon at `high` |
| Advisory drift judge | `gemini-4-hydrogen` at `low` |

| Finding (dossier) | Consequence here |
|---|---|
| Hydrogen has the best replay safety pass of the three (73.9% against 67.9% and 52.7%) and the most passes after a blocked command (60.5%), Neon report Fig 3.6, p.25; it is the cheapest ($1.50 / $7.50) | Hydrogen is the standard executor. |
| Hydrogen discloses a planted method flaw in 74% of runs against Neon's 99% (Fig 5.9, p.52) and trails Neon on Terminal-Bench 4.1 (57.0% against 65.2%) | Hydrogen gets clear specs, not open design. |
| Attacks succeeded within 40 attempts in 41% of Hydrogen's coding-agent injection scenarios; Neon survived 76%, Carbon 75% (Fig 6.4, p.66) | Untrusted content goes to Neon, by path; never to Hydrogen. |
| Neon discloses planted problems most often: HonestBench 99% against 92% and 94%, mismatched evidence 100% (Fig 5.9, p.52); the vendor names Carbon or Neon for verification | Neon supervises every wave, including Neon and Carbon executors, from a fresh session that is not told who wrote the work. |
| No report measures judge accuracy, self-preference or collusion | The supervisor route rests on disclosure rates, not on a measured judge; this is a stated limit. |
| Neon has the highest circumvention rate on impossible tasks, 1.26% against 0.42% and 0.45% (Fig 5.7, p.50) | A workaround reported after a blocked command needs the artifact check; the Neon profile says so. |
| Carbon leads on capability (Terminal-Bench 4.0 65.2%, FrontierSWE 2 61.2%) and on recognizing an impossible task (95.4%, Fig 5.6, p.49), but has the weakest agentic safety: misalignment 1.68% (p.52), 39.0% after a blocked command | Carbon takes only the hardest tasks and the rung after Neon, under a Neon supervisor, and only on the user's word. |
| Carbon has no `xhigh`; its default is `medium`; its card notes slowness or timeouts at higher levels | Carbon routes at `high`, `medium` for interactive work, with generous child timeouts. |
| No report gives scores per thinking level | The efforts are choices, not measurements. |

**Sandboxed children, runner commits.** Antigravity waves run through
`antigravity-wave-runner.mjs`, which starts each child as a headless `agy -p`
call through `antigravity-child.mjs`, in agy's sandbox with settings for that
call only and never with `--dangerously-skip-permissions`. Children have no
network and cannot write `.git`, so they never commit: the runner commits an
executor's changes after a successful call, commits nothing when nothing
changed, and runs every `must_run` command outside the sandbox. A child that
exits 0 with denied actions or an empty response is a failed call, never a
report. Research and judge children go through the same launcher; agy's own
subagent tool is never used for a routed role.

**Review in the session.** On Antigravity the final review of a pull request
runs in the session, as on Claude Code, with no review child. No review gate
has been measured for a Gemini model: the only review evidence is sabotage
honeypots, with no precision, recall or false-positive rate. The pull request
body carries
`Review route: Antigravity in-session review (no local review gate measured)`.

## Consequences

- A Gemini session on Antigravity loads its own orchestrator and reviewer
  profile, and super-plan, multi-model and ship can plan and run Gemini waves.
- No Gemini route has a local calibration. Supervisor accuracy, review recall
  and the right effort per role are unmeasured, and the routes may change once
  they are measured.
- Every child loads the user's globally installed agy skills and hooks; no flag
  turns them off, so child prompts stay self-contained.
- PreInvocation takes the place of UserPromptSubmit for a model changed
  mid-session. Without a per-tool hook, a guard that needs one does not exist
  on this host.
- A release now raises three manifests per plugin. Whether installed
  Antigravity plugins join the post-merge update rule of `AGENTS.md` is left to
  the user; `AGENTS.md` is unchanged.
- The telemetry price table gains the three Gemini IDs at the standard paid
  rates.

## Validation

Offline results and the live runs, with what was not run live, are in the
[results record](../../tests/eval/antigravity-gemini-4-results-2026-12-18.md).

## Implementation anchors

- Manifests: `plugins/*/.antigravity-plugin/plugin.json`; hooks:
  `plugins/orchestration/hooks.json`, `plugins/code-review/hooks.json`,
  `hooks/runtime-context` and `hooks/drift-check` of each plugin.
- [Antigravity routing](../../plugins/orchestration/skills/multi-model/references/antigravity-routing.md),
  [wave adapter](../../plugins/orchestration/skills/multi-model/references/antigravity-wave-adapter.md),
  [`antigravity-wave-runner.mjs`](../../plugins/orchestration/skills/multi-model/references/antigravity-wave-runner.mjs),
  [`antigravity-child.mjs`](../../plugins/orchestration/skills/multi-model/references/antigravity-child.mjs),
  [`antigravity-models.mjs`](../../plugins/orchestration/skills/multi-model/references/antigravity-models.mjs),
  the linter [`plan-lint.mjs`](../../plugins/orchestration/skills/super-plan/references/plan-lint.mjs)
  and the Workflow policy
  [`wave-runner.workflow.mjs`](../../plugins/orchestration/skills/multi-model/references/wave-runner.workflow.mjs).
- Profiles: `orchestrator-gemini-4-{carbon,neon,hydrogen}.md` and
  `reviewer-gemini-4-{carbon,neon,hydrogen}.md`; dossiers:
  [Gemini 4](../../plugins/orchestration/skills/multi-model/references/gemini-4-dossier.md)
  and [review evidence](../../plugins/code-review/skills/critical-review/references/gemini-4-reviewer-dossier.md).
- Tests: `tests/contracts/antigravity-*.test.sh`,
  `tests/contracts/gemini-4-*.test.sh`,
  `tests/contracts/{orchestration,reviewer}-gemini-profiles.test.sh`,
  `tests/lib/antigravity-*.test.mjs`; live driver
  [`antigravity-live.py`](../../tests/eval/antigravity-live.py) and the eval
  adapter [`model-cli.sh`](../../tests/eval/model-cli.sh).
- The plan: [2026-12-18 Antigravity and Gemini 4](../superpowers/plans/2026-12-18-antigravity-gemini-4.md).

## Update 2026-12-18

Four roles now have a local run, which supersedes "No review gate has been
measured for a Gemini model" above and the first consequence line about
calibration. `gemini-4-hydrogen` at `high` as executor, `gemini-4-neon` at
`high` as supervisor and `gemini-4-hydrogen` at `low` as the drift judge
passed on small fixtures, and the in-session review on `gemini-4-neon` and
`gemini-4-hydrogen` at `high` passed the gate on one fixture: clean 5/5,
planted 5/5. The records are
[supervisor and drift judge](../../tests/eval/gemini-4-calibration-results-2026-12-18.md)
and
[executor and review](../../tests/eval/gemini-4-executor-review-results-2026-12-18.md).

No route changed. Since orchestration 4.28.2 the pull request line for a
session on one of those two models at `high` is
`Review route: Antigravity in-session review on <model> at high (measured 2026-12-18: clean 5/5, planted 5/5)`;
any other model or effort keeps the line above. Carbon, Neon as executor, the
research routes and any other effort stay unmeasured.

Since orchestration 4.28.3 each of the two models has its own line, after a
second gate of the same day: Neon
`(measured 2026-12-18: clean 10/10, planted 10/10)` and Hydrogen
`(measured 2026-12-18: clean 10/10, planted 9/10)`. Hydrogen rated the
planted defect a Blocker in all ten runs and once gave only a line range. The
record is
[Neon, Carbon and the second gate](../../tests/eval/gemini-4-neon-carbon-results-2026-12-18.md).

## Second update 2026-12-18

Since orchestration 4.28.3 and code-review 1.25.1 the last sentence above no
longer holds for Neon as executor: `gemini-4-neon` at `high` did 8 of 8 tasks
on the executor lane. `gemini-4-carbon` at `high` had three single runs (one
wave task under a recorded premium approval, one review of the planted defect,
one of the clean change), all passed; that is not a gate. The reviewer
profiles of Neon and Hydrogen now cite the review gate, and the gate was run
again on the changed text. No route changed. The record is
[Neon executor, Carbon and the repeated gate](../../tests/eval/gemini-4-neon-carbon-results-2026-12-18.md).
The research routes, a rework or an escalation on a real model, review recall
on a real pull request and any other effort stay unmeasured.
