# Codex route selection

Execution controls are defined in [execution-cost-controls.md](execution-cost-controls.md):
explicit `supervision: "mechanical"` permits a deterministic green verdict;
other tasks retain the selected model supervisor. Artifact-cache opt-in and
per-task limits do not change model routes or premium authorization.

Read for Codex authoring in multi-model, super-plan and ship. This shared policy
governs child routing for all Codex seats. Each seat keeps its own identity guard. Unknown coordinator identity or
effort stays unknown; available exact child IDs can still establish a route.

## Authoring decision

Choose from the host's actually available children and supported efforts.
The wave's supervisor is chosen at Gate 1 by the coordinator, and is never
put to the user as a premium-or-standard choice: by default the standard
`gpt-6.2-sol` at `high`, for every wave whose executors and rungs are
`gpt-6-luna` or `gpt-6.2-sol` (see Verification and stops); the premium
`gpt-6.3-astra` at `high` only with authorization — the user's word in this session or a
standing authorization in instruction files (`AGENTS.md`, `CLAUDE.md`),
recorded in `approvals.premium` with the source in `reason`. Then use the
task table below. Availability is a
capability check, not a reliability claim. Missing historical reports or
pairings with no dated local measurement do not
require separate calibration permission. The one start approval, given
after the design and the lint-clean plan are written, still applies;
existing authorization remains valid.

| Task class | Initial executor | Effort | Optional ladder, in order |
|---|---|---|---|
| mechanical | `gpt-6-luna` | `medium` | `gpt-6.2-sol` |
| ordinary | `gpt-6.2-sol` | `medium` | none |
| difficult | `gpt-6.2-sol` | `high` | none |

The standard `gpt-6.2-sol` supervisor covers every row of this table, the
Luna→Sol rung and Sol executors included: the same model may judge its own
tier's work from a fresh session that is not told who wrote it (ADR 015,
`docs/decisions/015-same-model-supervision.md`). Route each task by what it
needs. Never cut work that needs reasoning into mechanical tasks to fit a
route: Luna is for narrow edits with complete instructions, and a task routed
below its class fails review and stops. `gpt-6.3-astra` stays premium — used
for an authorized role. An Astra executor or final rung needs a separate supervisor
with the same exact Astra ID.

Mechanical means a narrow edit with complete instructions and checkable output;
ordinary means a closed implementation across call sites; difficult means a
bounded bug or implementation requiring substantial reasoning. Resolve product
ambiguity before dispatch. Select the initial tier by task needs, not by the
coordinator's model. If it is unavailable, choose an available higher tier before
plan approval and record why; the task takes the initial effort of the row it moves to — a mechanical task moved to `gpt-6.2-sol` takes the ordinary row's `medium`; `high` only with a recorded task-needs reason — since this is initial selection, not runtime escalation. Omit unavailable optional rungs. If no suitable
executor exists, report that capability gap. Every rung is an exact model ID;
escalated rungs use `high`. Never default to `max`.

Read-only research uses Luna/medium for exact enumeration, GPT-6.2 Sol/medium for
closed codebase questions, or GPT-6.2 Sol/high for difficult investigation. Preserve the
mandatory evidence, missing-data and source-reading instructions in multi-model.
Research never replaces independent supervision or the coordinator's decisions.

GPT-5.6 Sol, Terra and Luna are no longer chosen for new plans: GPT-6 Sol and
Luna cost half as much per token and measure far lower on coding deception and
on inventing results when a tool is broken (dossiers `gpt-6-sol-dossier.md`,
`gpt-6-luna-dossier.md`). Already approved plans that name GPT-5.6 IDs still
execute unchanged.

GPT-6 Sol is no longer chosen for new executor routes: GPT-6.1 Sol has
the same $2/$10 per-million-token input/output price (cached input $0.10
against $0.20) and, in its card, fails to stop at an environment warning
far less often (23.5% against 64.4%) and produces fewer misaligned
outcomes in realistic work environments (1.94% against 4.93%) — dossier
`gpt-6-1-sol-dossier.md`. Its Coding Deception rate is slightly higher
(1.50% against 1.30%), so artifact checks stay mandatory. Already approved
plans that name `gpt-6-sol` still execute. The standard supervisor
of all-`gpt-6-luna` waves moved to `gpt-6.1-sol`
on 2026-09-29 (supervisor fixture 9/9, Codex CLI 0.159.0). The lower-cost final-review option moved to `gpt-6.1-sol` on 2026-09-30:
after a verdict-wording fix it passed the strict review gate (clean
10/10, planted 10/10, PR support 3/4); its first run on 2026-09-29 had
missed it (clean 4/5 and 5/5). `gpt-6-sol` stays valid as a review model
so that approved plans still run.

For new waves, use the rows above: GPT-6.2 Sol stays the standard route, and the premium child is `gpt-6.3-astra` (released 2026-12-11 without a new Sol). Keep the exact IDs and recorded approvals of older plans, including `gpt-6.1-sol`. `gpt-6.2-astra` and `gpt-6-astra` are no longer supported: a plan that names one fails the plan check, and it runs only after it is amended to `gpt-6.3-astra` under a new approval for that ID. An approval for a removed Astra does not carry over. A wave already started on a removed ID cannot resume: start it again from the amended plan. Current seats and premium children are distinct choices. The advisory drift judge remains `gpt-6.1-sol`/high in a separate session. See the [GPT-6.3 Astra evidence](gpt-6-3-dossier.md) and the [GPT-6.2 evidence](gpt-6-2-dossier.md).

## Verification and stops

Every wave's fixed supervisor is a fresh separate child at explicit `high`:
the standard `gpt-6.2-sol`, or the premium `gpt-6.3-astra` with authorization.
It is never a weaker tier than an executor or rung of its wave (Luna, then
Sol, then Astra; the linter and the state helper reject a weaker one) and it
may be the same model as an executor. Give it the contract and actual artifacts
in a fresh context, without the executor's model identity or the coordinator's
preferred conclusion. A main seat is not a substitute for that child.
Use isolated executor worktrees from the recorded base, mechanical verification,
fresh command evidence, scoped diffs and committed-work proof, then the supervisor
verdict and integrated review. Do not skip the supervisor for a mechanical Codex
task. Historical [calibration evidence](gpt-calibration-evidence.md) motivates
these checks; it does not certify this pairing or disqualify a whole model family.

The **standard supervisor** is a fresh `gpt-6.2-sol` at `high`. Use premium `gpt-6.3-astra` only for the role and exact ID authorized in `approvals.premium`. An Astra executor or final rung requires its own reason and a separate supervisor on that same exact Astra ID.

If the required separate supervisor, native dispatch, isolation, or required
check cannot be provided, stop before launching and name the missing capability.
Do not silently substitute a supervisor, inherit defaults, use a mixed-provider
wave or waive checks. Prepare any viable alternative plan for the existing
approval flow. Claude availability is not a prerequisite for this Codex route.

After approval, the lint-clean plan's exact provider/model/effort fields govern
execution, including older valid pairings. A profile update or absent calibration
report cannot reroute or veto it. Actual unavailable capabilities still stop it.
Use the native state helper unchanged: at most two attempts per rung and six
executor attempts per task; terminal failure stops with verdicts. Unsatisfiable
contracts use the existing amendment flow. Never reset counters to obtain more
attempts. Astra execution still needs its separately approved reason and fresh
Astra supervisor; it is not an automatic fallback. Astra execution needs its
`astra_executor_reason` and `approvals.premium`.

This route grants no additional authority for out-of-task edits, discovered
credentials, destructive actions, publication, merge or deploy. Keep
super-plan's one start approval (its Gate 2; ship asks no branch approval of
its own), ship's feature-branch discipline,
and critical-review's fix/publication gates. A failed integration suite stops
publication. Ship merges the PR only when the user asks and never deploys. Ship's final critical-review
runs in a fresh child of the model the plan's `review` key names — chosen by
the coordinator at Gate 1, never by a question to the user: `gpt-6.3-astra`
(premium, only with authorization, recorded
in `approvals.premium`) or `gpt-6.2-sol` (measured 2026-11-17: clean 10/10,
planted 10/10, PR support 4/4; the PR says so), the standard route and the
default. If the plan has no `review`
key, use `gpt-6.2-sol` at `high`. Honor the model and effort recorded in
an existing plan. A premium review model requires the user's authorization. The fresh
child keeps a GPT-5.6 main seat
from selecting a GPT-5.6 consequential-reviewer profile and keeps the review
independent from the coordinator's context.
Its findings and fix gates remain owned by critical-review; the coordinator
retains its own integrated review and handoff responsibilities.
