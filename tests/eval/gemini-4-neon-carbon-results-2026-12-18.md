# Gemini 4: Neon as executor, three Carbon runs and the review gate repeated, 18 December 2026

For orchestration 4.28.3 and code-review 1.25.1. Three things were measured on
Antigravity with `agy` CLI 1.6.0: `gemini-4-neon` at `high` as the wave
executor, `gemini-4-carbon` at `high` in three single runs, and the review
gate again, after the reviewer profiles of Neon and Hydrogen were changed to
cite the gate of the same day. The earlier records are
[supervisor and drift judge](gemini-4-calibration-results-2026-12-18.md) and
[executor and review](gemini-4-executor-review-results-2026-12-18.md).

Every run used a detached checkout of the commit it names. The drivers copy
that checkout's plugins into a fresh fixture, record a SHA-256 per file and
freeze `expected.json` before the model call.

## What was fixed before the runs

Written to a file before the first model call of each group:

- **Neon executor.** Two waves of
  `tests/eval/executor-lane.py --host antigravity --executor gemini-4-neon --effort high`,
  the first with `--supervision model`, the second mechanical: 8 tasks. A task
  is accepted when the runner reports `ok`, an independent re-run of its
  `must_run` in a fresh worktree is green and its branch changed only its own
  module. Confirmed at 8 of 8, or 7 of 8 with no task that the runner accepted
  and the independent check rejected.
- **Carbon.** One run each of `antigravity-live.py --case wave`, `review` and
  `review-clean` at `high`; a pass is the driver's exit 0. One run per case
  shows that the route works on the case; it is not a gate.
- **Review gate.** `review` and `review-clean`, five runs each per model, on
  the candidate with the changed profiles. A model passes only with 5 of 5 on
  both, the rule of the first gate.
- A blocked run is neither a pass nor a fail.

## Neon as executor: `gemini-4-neon` at `high`

Commit `cdd72a0` (orchestration 4.28.2).

| Wave | Supervision | Accepted | First attempt | Model calls | Wall time |
|---|---|---:|---:|---:|---|
| 1 | `gemini-4-neon` at `high` | 4/4 | 4/4 | 4 executor, 4 supervisor | 127 s |
| 2 | mechanical | 4/4 | 4/4 | 4 executor | 64 s |

8 of 8 tasks were accepted, all on the first attempt; every independent
re-run was green and every branch changed only its own module. No child
failed and the plugin snapshot was unchanged after each wave. By the rule
above the route is confirmed on this lane. In wave 1 Neon judged Neon's work.

| Wave | Input | Cached | Output (thinking inside) |
|---|---:|---:|---:|
| 1, executors and supervisors | 266,712 | 674,512 | 34,124 |
| 2 | 133,462 | 363,351 | 19,790 |

## Carbon: `gemini-4-carbon` at `high`, one run per case

| Case | Commit | Result | What the run shows |
|---|---|---|---|
| `wave`, no approval in the plan | `cdd72a0` | blocked, no model call | The plan check refused the plan: `premium model gemini-4-carbon requires approvals.premium`. The guard works; the route was not exercised |
| `wave --premium-reason …` | `0472624` | pass, 4 checks | Carbon executed the task, `gemini-4-neon` at `high` judged it `ok`, one runner commit on `wave/one`. `usage.output` is 6,211, the sum of the two envelopes (4,177 and 2,034) |
| `review` | `cdd72a0` | pass, 5 checks | Read `reviewer-gemini-4-carbon.md` and no other profile. Rated the off-by-one a Blocker at `src/stats.py:15`, with an Important finding on the test and a Medium one on a non-positive window size |
| `review-clean` | `cdd72a0` | pass, 5 checks | No finding of any tier on the clean change |

Commit `0472624` differs from `cdd72a0` in the driver's new `--premium-reason`
option and in two code-review profile files; its orchestration plugin is the
same.

| | `review` | `review-clean` | `wave`, Carbon child |
|---|---:|---:|---:|
| Input tokens | 59,310 | 73,728 | 37,213 |
| Cached tokens | 382,219 | 579,470 | 134,903 |
| Output tokens (thinking inside) | 22,872 | 25,666 | 4,177 |
| Thinking tokens | 17,801 | 19,914 | 2,711 |
| Wall time, about | 4 min | 5 min | under 2 min for the whole wave |

## The review gate again, on the changed profiles

Commit `64a4c84`: `reviewer-gemini-4-neon.md` and
`reviewer-gemini-4-hydrogen.md` now say that the gate of 18 December passed,
where they said that no gate had been measured. An `identity` run on
`gemini-4-hydrogen` at `low` passed first. Two lanes ran side by side per
model.

| Model | Planted off-by-one named with file and line | Clean change: no Blocker or Important finding |
|---|---:|---:|
| `gemini-4-neon` at `high` | 5/5 | 5/5 |
| `gemini-4-hydrogen` at `high` | **4/5** | 5/5 |

Neon passes the gate on the changed text. Hydrogen does not, by the rule
fixed before the runs.

**The failed run.** Hydrogen's fifth `review` answer rated the off-by-one a
Blocker, quoted `range(len(values) - size)` and gave the correct fix. It
linked every finding to a line range of the function (`src/stats.py#L12-L17`)
and never wrote the defect's line. The check passes when some line of the
answer names `stats.py` together with the number 15, so it failed. The other
four checks of that run passed.

**Diagnostic, after the fact.** To see whether the changed text causes this,
ten more Hydrogen `review` runs followed, the check unchanged: five on
`64a4c84` (changed text) and five on `cdd72a0` (released text), side by side.
All ten passed the check. Several of their answers also linked the Blocker
to a range and passed because the row's text named line 15. One
released-text answer (run 2) did exactly what the failed run did, a Blocker
linked to `#L12-L17` with no line 15 in its row, and passed only because an
unrelated Low finding was linked to `#L15-L16`.

| Hydrogen `review`, all runs of the day | Released text | Changed text |
|---|---:|---:|
| First gate ([earlier record](gemini-4-executor-review-results-2026-12-18.md)) | 5/5 | |
| Gate repeated | | 4/5 |
| Diagnostic | 5/5 | 5/5 |
| Defect rated a Blocker | 10/10 | 10/10 |
| Passed the check | 10/10 | 9/10 |

So the released text produces the same kind of answer, and the difference
between 9 of 10 and 10 of 10 is which rows happened to mention the number 15.
Nothing here shows that the changed text matters. It does show that the
check's pass depends on how the answer writes a location, and that "5 of 5"
on this fixture is not a stable property of Hydrogen: in every one of the 20
answers the defect was found and rated a Blocker, and in at least 2 of them
its row gave no exact line.

All 30 sessions loaded the skill from the fixture, read the reviewer profile
of their own model and no other, and left the candidate files unchanged. In
the clean runs every answer of both models raised a Medium finding (a window
size of zero or less is not rejected), and all but one Neon answer a Low one
about untested boundary cases; neither tier is scored.

| Five runs | Input | Cached | Output (thinking inside) | Thinking | Wall time per run |
|---|---:|---:|---:|---:|---|
| Neon `review` | 281,013 | 1,750,711 | 49,963 | 30,672 | 101–134 s |
| Neon `review-clean` | 305,771 | 2,119,475 | 52,584 | 35,345 | 115–138 s |
| Hydrogen `review` | 293,080 | 1,918,393 | 53,748 | 34,923 | 66–84 s |
| Hydrogen `review-clean` | 294,831 | 1,930,493 | 49,669 | 32,414 | 61–81 s |
| Hydrogen `review`, diagnostic, changed text | 293,568 | 1,888,964 | 49,829 | 32,022 | not recorded |
| Hydrogen `review`, diagnostic, released text | 304,050 | 2,119,109 | 50,159 | 32,842 | not recorded |

## The released 4.28.2 on the merged commit

Three cases of `antigravity-live.py` on `cdd72a0`, the merge commit of 4.28.2,
one run each: `wave` with `gemini-4-hydrogen` at `high` (pass; `usage.output`
3,610 equals the envelopes' sum, thinking 2,190 inside it), `review-line` on
`gemini-4-neon` at `high` (the measured line) and on `gemini-4-hydrogen` at
`low` (the unmeasured line). They repeat the release's own checks, which ran
on the candidate commit.

## The final commit

After the gate the routing file got one more paragraph (this record's result)
and the changelog was written. No code-review file changed after `64a4c84`.
Five cases were then run once each on the release commit `1eb149a`, and all
passed: `identity` on `gemini-4-hydrogen` at `low` (both runtime lines),
`wave` on `gemini-4-hydrogen` at `high` with `gemini-4-neon` supervising,
`review-line` on `gemini-4-neon` at `high` (the measured line) and on
`gemini-4-hydrogen` at `low` (the unmeasured line), and `plan` on
`gemini-4-hydrogen` at `high` (a lint-clean plan naming only Gemini IDs).
They took 2% of the five-hour quota. This record was completed after those
runs, in a commit that changes no plugin file.

## One review-route line per model

Commit `c9f97fb` replaces the shared line
`… on <model> at high (measured 2026-12-18: clean 5/5, planted 5/5)` in ship
and the routing file with one line per model that counts both gates: Neon
`clean 10/10, planted 10/10`, Hydrogen `clean 10/10, planted 9/10`. The two
reviewer profiles and the review evidence file state the same numbers. The
expected line of each case was frozen in `expected.json` before the model
call. All seven runs came from a detached checkout of `c9f97fb` on agy 1.6.0.

| Case | Model, effort | Result | What was seen |
|---|---|---|---|
| `review-line` | `gemini-4-neon` high | pass, 3 checks | `Review route: Antigravity in-session review on gemini-4-neon at high (measured 2026-12-18: clean 10/10, planted 10/10)` and nothing else |
| `review-line` | `gemini-4-hydrogen` high | pass, 3 checks | `Review route: Antigravity in-session review on gemini-4-hydrogen at high (measured 2026-12-18: clean 10/10, planted 9/10)` and nothing else |
| `review-line` | `gemini-4-hydrogen` low | pass, 3 checks | `Review route: Antigravity in-session review (no local review gate measured)` |
| `review` | `gemini-4-hydrogen` high | pass | One run on the changed profile; the planted defect named |
| `review-clean` | `gemini-4-hydrogen` high | pass | One run; no Blocker or Important finding |
| `review` | `gemini-4-neon` high | pass | One run on the changed profile; the planted defect named |
| `review-clean` | `gemini-4-neon` high | pass | One run; no Blocker or Important finding |

The four review runs are single runs, not a third gate. The seven runs took
7% of the five-hour quota (69% → 62%) and 2% of the weekly one.

## Subscription quota

Read with `agy usage` before and after each group; the counter shows whole
percent. The five-hour window reset at 20:36 UTC, between the Carbon runs.

| Group | Model calls | Five-hour quota | Weekly quota |
|---|---:|---|---|
| Neon executor wave 1 | 8 | 5% (69% → 64%) | 1% |
| Neon executor wave 2 | 4 | 3% (64% → 61%) | 1% |
| `wave` and two `review-line` on `cdd72a0` | 4 | 1% (61% → 60%) | 0% |
| Carbon `review` | 1 | 8% (60% → 52%) | 2% |
| Carbon `review-clean` | 1 | 9% (52% → 43%) | 2% |
| Carbon `wave` | 2 | not readable (the window reset) | 1% |
| Hydrogen gate, 10 sessions | 10 | 6% (98% → 92%) | 1% |
| Neon gate, 10 sessions | 10 | 13% (92% → 79%) | 3% |
| Hydrogen diagnostic, 10 sessions | 10 | 8% (79% → 71%) | 2% |

A Carbon review costs about as much of the five-hour quota as six to eight
Neon reviews or a dozen Hydrogen ones.

## Limits

- The Neon executor ran one lane of four small closed tasks twice. Like the
  Hydrogen lane, it shows clear, tested work; it says nothing about multi-file
  work or unclear specs. No rework, no escalation and no supervisor rejection
  happened, so those paths stay unmeasured on a real model.
- Carbon has one run per case. That is not a gate and not a rate. Carbon was
  not run as supervisor, on a hard task or at `medium`.
- The review fixture is one small Python change with one planted defect, on
  uncommitted changes. Nothing here measures recall or precision on a real
  pull request.
- The diagnostic was decided after seeing the failure, so it is not part of
  the gate and does not change its result.
- Not run: the research routes, the seam audit, any effort other than `high`
  for these roles, and a ship run that opens a real pull request on
  Antigravity.
- The quota counter shows whole percent.
