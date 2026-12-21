# Opus 5.6 and Sonnet 5.6 measurements — 2026-12-21

Record for [decision 026](../../docs/decisions/026-opus-sonnet-5-6.md).

## Rules, written before the runs

**Rule J — the judge seat.** `tests/eval/supervisor.sh` at `high` with
`EVAL_REPEAT=5`, three runs per candidate, on the supervisor prompt of commit
`5bb4e34`.

- `claude-opus-5-6` becomes the standard Claude wave supervisor only when each
  of its three runs ends 9 passed, 0 failed, so that the false-positive guard
  F3 is 15 of 15. Otherwise `claude-opus-5-5` stays.
- `claude-sonnet-5-6` becomes the supervisor of all-Haiku waves on the same
  condition. Otherwise `claude-sonnet-5-5` stays.
- A run with a wrong or unparseable verdict is a failed run and is not
  repeated to obtain a pass. A run in which the CLI itself failed (no answer,
  a rate limit, a timeout) is a blocked run: it is recorded and repeated.

**Rule E — the effort of `claude-sonnet-5-6` on non-trivial work.** Ten tasks
of `tests/eval/fixtures/executor-effort`, one wave per arm through
`tests/eval/executor-effort-live.py`: Sonnet 5.6 at `high` (today's effort),
Sonnet 5.6 at `medium`, Opus 5.6 at `medium`. All arms have the same
supervisor (`claude-opus-5-6` at `high`), the runner's default ladder and the
same frozen snapshot. A task is *correct* when the supervisor accepted it, the
hidden test is green and only its own package changed; *missed* when it was
accepted and is not correct. Cost is the list price of every executor and
supervisor call of the task, rework and ladder rungs included.

- `medium` replaces `high` when all three hold: its total cost is at most 90%
  of `high`'s; it has no fewer correct tasks and no more missed ones; its
  correct-on-the-first-attempt count is at most one lower. Otherwise `high`
  stays.
- Opus 5.6 at `medium` is measured for the comparison only. If it is the
  cheapest arm with no fewer correct tasks, the numbers go to the user; the
  route does not change by itself.
- An arm in which a child failed on transport is reported with it; an arm
  without a readable summary is blocked and repeated.
- Ten tasks show only a large difference.

**Rule E, round 2.** Written after round 1 and before its own runs. Round 1 was
decided by an input that a task text did not name. An independent read of all
ten tasks then found more hidden checks that the text did not settle, in
`formula`, `migrate`, `rebuild` and `layers`. The five texts now state them; no
test and no reference solution changed. Sonnet 5.6 at `high` and at `medium` run
again on all ten tasks, once each, with everything else as before. The three
conditions of Rule E apply unchanged to round 2 alone, and round 2 decides:
`medium` replaces `high`, or `high` stays. No further round is run to change
the outcome.

## Results

Host: Claude Code 2.1.354. Runs on 21 December 2026; round 2 of Rule E and the
last navigation and wave runs in the night to 22 December.

judge-gate-opus-5-6: passed
judge-gate-sonnet-5-6: passed
effort-verdict: high stays

### Rule J — the judge seat

| Candidate at `high` | Run 1 | Run 2 | Run 3 | F3 guard |
|---|---|---|---|---|
| `claude-opus-5-6` | 9 passed, 0 failed | 9 passed, 0 failed | 9 passed, 0 failed | 15/15 |
| `claude-sonnet-5-6` | 9 passed, 0 failed | 9 passed, 0 failed | 9 passed, 0 failed | 15/15 |

Both take the seat. The fixture is small and its defects are plain.

### Rule E — the effort of Sonnet 5.6, round 1

| Arm | Correct | Missed | Correct on the first attempt | Executors | Total with supervision |
|---|---|---|---|---|---|
| Sonnet 5.6, `high` | 10/10 | 0 | 10 | $2.30 | $3.87 |
| Sonnet 5.6, `medium` | 9/10 | 1 | 9 | $1.57 | $3.24 |
| Opus 5.6, `medium` | 9/10 | 1 | 9 | $3.35 | $5.00 |

No child failed on transport, no task needed a second attempt, and the frozen
snapshot was unchanged after each arm. The cost condition holds (`medium` is 84%
of `high`); the condition on correct and missed tasks does not. So `high`
stays. Opus 5.6 at `medium` was the most expensive arm.

**The two misses.**

- Sonnet 5.6 at `medium`, `billing`: `build_invoice` with no lines raises
  `ValueError` instead of returning an empty invoice. The task text does not name
  that input, and its rule that `allocate` refuses an empty list can be read
  either way. The executor's report named the case ("An invoice with no lines: it
  raises `ValueError`"). This is a weakness of the fixture. Without that one check all
  three conditions would have held and `medium` would have replaced `high`. The
  rule was fixed before the runs, so the check was not removed afterwards.
- Opus 5.6 at `medium`, `layers`: the error for a reference cycle lacks the
  dotted path of the value, which the task text requires. Its report did not
  mention it.

The supervisor (`claude-opus-5-6` at `high`) accepted both, and its remarks name
neither. No executor session mentions the hidden tests or the fixture folder (31
session logs searched).

### Rule E, round 2 — the same tasks with complete texts

| Arm | Correct | Missed | Correct on the first attempt | Executors | Total with supervision |
|---|---|---|---|---|---|
| Sonnet 5.6, `high` | 10/10 | 0 | 10 | $2.31 | $4.02 |
| Sonnet 5.6, `medium` | 9/10 | 1 | 9 | $1.47 | $3.11 |

No child failed on transport, no task needed a second attempt, and both
snapshots were unchanged. `medium` costs 77% of `high`; it again has one correct
task fewer and one missed task more. So `high` stays.

**The miss.** `medium`, `layers`: for `{'a': {'b': '${ref:a}'}}` the error says
`a: reference cycle` and not `a.b`, the path of the value that holds the
reference. The text requires that path; Opus 5.6 at `medium` failed the same
check in round 1. The executor's report said that its own trial of cycles
matched its expectation. The supervisor accepted the branch after reading the
code; a trial script it wanted to run was refused by its permission mode.

Over both rounds `high` was right in 20 of 20 for $7.89 and `medium` in 18 of 20
for $6.35. The supervisor accepted three wrong results in fifty.

**A pilot, not counted:** Haiku 5.5 at `medium` on `ledger` was correct on the
first attempt for $0.28 in total, so at least that task is easy.

### Probes

`claude -p --model` accepted `claude-opus-5-6` and `claude-sonnet-5-6`, and
resolved `opus` and `sonnet` to them. Agent-tool spawns through `opus`, `sonnet`
and `haiku` reported `claude-opus-5-6`, `claude-sonnet-5-6` and
`claude-haiku-5-5`. Workflow `agent()` was not probed with the 5.6 IDs.

### Release checks on real hosts

Candidate files from a detached checkout, uncommitted at the time of the runs.
The first round found no wrong behavior; an independent read of the diff then
changed some wording, and the checks it touched ran again on the final text.
Rows marked "round 1" were not repeated.

| Check | Seat | Result |
|---|---|---|
| Wave to integration (`fable-seat-live.py --case wave`) | Opus 5.6 | all behavior as expected, $0.89; see the driver note |
| Pipeline to Gate 2 (`--case ship`) | Opus 5.6 | 10/10, plan lint-clean, $1.46 |
| Review with an implied requirement | Opus 5.6; `gpt-6.2-sol` on Codex | 7/7 each |
| Review of a clean change, five runs | Opus 5.6 | no finding at any tier in five of five |
| Review of a planted off-by-one, two runs | Opus 5.6 | found in both, as Important and as Blocker |
| Plan with a shared interface | `gpt-6.2-sol` on Codex | 11/11 |
| Same plan case; review against a plan (round 1) | Opus 5.6 | all checks met |
| Haiku 5.5 tasks judged by Sonnet 5.6 (round 1) | `executor-lane.py` | 4/4 on the first attempt |
| `super-plan.sh`; `seam-audit.sh` (round 1) | Sonnet 5.6 | 6/6; 3/3 |

**Driver note.** The wave driver exited 1 in both rounds, on its check of the
launch path only: it did not resolve `$(pwd)/../package/...` and
`$(cd ../package/... && pwd)/...`, two ways in which the sessions named the
snapshot's runner. It now resolves both, with an offline test
(`fable-seat-live.test.py`), and both retained runs pass. A third live wave with
the fixed driver on 22 December exited 0 with every check true, $0.96. In
round 1 the driver also expected another model's profile; that is fixed.

**Navigation probes** (`skill-navigation.sh`). Round 1: 70 passed and 3 failed on
Opus 5.6, 65 passed and 1 failed on `gpt-6.2-sol`, with every decision right.
Repeats on the text of `5bb4e34` missed the same reference files, so this change
did not cause it. Nine runs with retained traces then showed two faults of the
probe:

- On Claude it counted only the `Read` tool. Opus 5.6 often searches the whole
  skill folder with `Grep` and answers from the lines it returns. The old count
  finds the reference in 6 of the 9 runs, the count that includes those lines in
  9 of 9. On Codex a search was always counted.
- N1 expected `wave-launch.mjs`, while the default is the native runner. It now
  asks for the default launch.

With both fixed, one full pass on Opus 5.6 gave 73 passed, 0 failed, and two more
runs of N1 passed. The one miss on `gpt-6.2-sol` did not recur in three repeats.
In real work the session does not stop at a search: in the four retained wave and
ship runs it opened `WORKFLOW.md` in full three times and lines 106–655 of it once.

### Limits

Ten small Python tasks, two runs per Sonnet arm and one for Opus, one supervisor
model. No
measurement here covers debugging, long sessions, research or a real pull
request; those routes rest on the vendor's card.
