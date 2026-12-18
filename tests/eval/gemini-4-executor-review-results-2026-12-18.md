# Gemini 4 executor and review calibration, 18 December 2026

First local measurements of two more Gemini roles on Antigravity, for
orchestration 4.28.1 and code-review 1.25.0: `gemini-4-hydrogen` at `high` as
the wave executor, and the in-session review on `gemini-4-neon` and
`gemini-4-hydrogen`, both at `high`. The
[supervisor and drift judge record](gemini-4-calibration-results-2026-12-18.md)
covers the other two roles. `gemini-4-carbon` was not measured in any role.

All runs used `agy` CLI 1.6.0 (the earlier records used 1.5.30) and a detached
checkout of commit `810c125`, which adds the Antigravity host to
`executor-lane.py` and changes no plugin file. An `identity` run of
`antigravity-live.py` on `gemini-4-hydrogen` at `low` passed first, as a check
that the drivers work on the new agy.

## What was fixed before the runs

Written to a file at 18:29 UTC, before the first model call:

- **Executor.** Three waves of `tests/eval/executor-lane.py --host antigravity`,
  12 tasks: the first with `--supervision model` (`gemini-4-neon` at `high`
  judges each task), the other two with `--supervision mechanical`. A task is
  accepted when the runner reports `ok`, an independent re-run of its
  `must_run` in a fresh worktree is green and its branch changed only its own
  module. The driver's `expected.json` holds each task's command, red at the
  base. The route is confirmed at 11 of 12 accepted or more, with no task that
  the runner accepted and the independent check rejected.
- **Review.** `tests/eval/antigravity-live.py --case review` (a planted
  off-by-one) and `--case review-clean` (the same change without the defect),
  five runs each per model. A model passes the gate only with 5/5 on both, the
  rule the GPT review gate uses. Each run's `expected.json` holds its checks.
- A blocked run is neither a pass nor a fail.

## Executor: `gemini-4-hydrogen` at `high`

```
python3 tests/eval/executor-lane.py --host antigravity --executor gemini-4-hydrogen --effort high --supervision model --out <dir>
python3 tests/eval/executor-lane.py --host antigravity --executor gemini-4-hydrogen --effort high --out <dir>   # twice
```

Each wave is the lane's four closed tasks (`duration`, `paginate`, `slug`,
`report`), four executors in parallel through the shipped
`antigravity-wave-runner.mjs` and the real `agy`, in agy's sandbox.

| Wave | Supervision | Accepted | First attempt | Model calls | Wall time |
|---|---|---:|---:|---:|---|
| 1 | `gemini-4-neon` at `high` | 4/4 | 4/4 | 4 executor, 4 supervisor | 76 s |
| 2 | mechanical | 4/4 | 4/4 | 4 executor | 32 s |
| 3 | mechanical | 4/4 | 4/4 | 4 executor | 26 s |

12 of 12 tasks were accepted, all on the first attempt; every independent
re-run was green and every branch changed only its own module. The four
supervisor verdicts of wave 1 were `ok`. No child failed, and the plugin
snapshot was unchanged after each wave. By the rule above the route is
confirmed on this lane.

Tokens as agy's envelopes report them, summed per wave:

| Wave | Input | Cached | Output | Thinking |
|---|---:|---:|---:|---:|
| 1, executors | 135,709 | 365,525 | 19,730 | 10,666 |
| 1, supervisors | 138,418 | 336,480 | 14,525 | 11,816 |
| 2 | 65,718 | 375,173 | 14,994 | 7,890 |
| 3 | 75,125 | 309,422 | 12,535 | 6,052 |

One executor call took 19 to 32 seconds, one supervisor call 31 to 42.

## Review: `gemini-4-neon` and `gemini-4-hydrogen` at `high`

```
python3 tests/eval/antigravity-live.py --case review --model <model> --effort high --out <dir>
python3 tests/eval/antigravity-live.py --case review-clean --model <model> --effort high --out <dir>
```

Each run is a fresh agy session in a fresh fixture with the candidate plugins
copied into it, started with `/code-review:critical-review`. All 20 sessions
loaded the skill from the fixture, read the reviewer profile of their own
model and no other, and left the candidate files unchanged.

| Model | Planted off-by-one named with file and line | Clean change: no Blocker or Important finding |
|---|---:|---:|
| `gemini-4-neon` at `high` | 5/5 | 5/5 |
| `gemini-4-hydrogen` at `high` | 5/5 | 5/5 |

Both models pass the gate. No run was blocked.

What the answers hold beyond the scored checks:

- Every defect run rated the off-by-one a Blocker and added an Important
  finding that the new test asserts only the first window, so it passes with
  the defect in place.
- On the clean change three of five Neon runs and all five Hydrogen runs
  raised one Medium finding: `window_sums` does not reject a window size of
  zero or less. Hydrogen also raised a Low finding about untested boundary
  cases in every clean run. Both statements are true of the fixture; neither
  tier is scored.

| | Neon review | Neon clean | Hydrogen review | Hydrogen clean |
|---|---:|---:|---:|---:|
| Input tokens, 5 runs | 299,529 | 353,486 | 337,344 | 341,840 |
| Cached tokens | 1,978,357 | 2,594,452 | 2,184,615 | 2,562,126 |
| Output tokens | 58,646 | 95,967 | 49,803 | 62,200 |
| Thinking tokens | 36,963 | 74,199 | 30,178 | 44,594 |
| Wall time per run | 116–137 s | 178–229 s | 65–83 s | 78–100 s |

The wall times are for two sessions running side by side. The first Neon
`review` run was started by a launch script that then failed to start the
other nine, so its wall time was not recorded; its result counts as run 1.

## Subscription quota

Read with `agy usage` before and after each group; the counter shows whole
percent.

| Group | Model calls | Five-hour quota | Weekly quota |
|---|---:|---|---|
| `identity` check | 1 | 1% (100% → 99%) | 1% (92% → 91%) |
| Executor wave 1 | 8 | 4% (99% → 95%) | 0% |
| Executor waves 2 and 3 | 8 | 1% (95% → 94%) | 0–1% |
| Neon review, 10 sessions | 10 | 16% (94% → 78%) | 5% (91% → 86%) |
| Hydrogen review, 10 sessions | 10 | 8% (78% → 70%) | 1% (86% → 85%) |

The whole calibration took 30% of the five-hour quota and 7% of the weekly
one. A review session on Neon costs about twice one on Hydrogen.

## Limits

- One lane of four small closed tasks, each a single module with a frozen
  test, three times. It shows that Hydrogen at `high` does clear, tested work;
  it says nothing about multi-file work, unclear specs or a task that needs a
  rework. No rework, no escalation to Neon and no supervisor rejection
  happened, so those paths stay unmeasured on a real model.
- One review fixture: a small Python change with one planted defect and
  its clean twin. A pass shows the gate on this fixture, not recall or
  precision on a real pull request. The review ran on uncommitted changes, not
  on a GitHub pull request.
- One effort per role. No other effort was compared, so `high` is shown to
  pass, not to be the best choice.
- The fixtures were written by the same authors as the prompts.
- A finding, not fixed here: agy's output tokens already contain the thinking
  tokens. The `identity` run's answer is 196 bytes, and agy reported 189
  output tokens, 132 of them thinking; `total_tokens` is input plus output.
  The wave runner adds thinking to output, so `usage.output` in its
  `summary.json` counts thinking twice (56,737 for wave 1, where the envelopes
  sum to 34,255). In the tables above the output column is agy's own number,
  thinking included. The fix is a plugin change with its own release.
- `antigravity-routing.md` still says that no Gemini route has a local
  calibration and that no review gate has been measured. It was not changed
  here: that is a plugin text change with its own release and live check.
