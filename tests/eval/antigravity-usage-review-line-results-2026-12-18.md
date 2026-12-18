# Antigravity token totals and the review-route line — results, 18 December 2026

Applies to orchestration 4.28.2. Two changes: the Antigravity wave runner no
longer adds thinking tokens to an output count that already holds them, and
[`antigravity-routing.md`](../../plugins/orchestration/skills/multi-model/references/antigravity-routing.md)
and ship's pull request step now cite the local Gemini runs of the same day
([supervisor and drift judge](gemini-4-calibration-results-2026-12-18.md),
[executor and review](gemini-4-executor-review-results-2026-12-18.md)).

## Offline

- `tests/lib/antigravity-wave-runner.test.mjs`: the stub agy now reports
  output tokens with the thinking tokens inside, as the real CLI does. The
  usage case fails on `origin/main` (`8c8138e`) with `output: 36` against the
  expected 26, and passes on the candidate.
- `tests/contracts/antigravity-routing.test.sh` and
  `tests/contracts/antigravity-plan-ship-host.test.sh`: both review-route
  lines verbatim, the measured one tied to `gemini-4-neon` or
  `gemini-4-hydrogen` with `effort=high`; the routing file names the local
  results, keeps Carbon and the Neon executor unmeasured and no longer says
  that no route has a local run.
- `tests/eval/antigravity-live.test.py`: the new `review-line` case and the
  `wave` case's new usage check, against a stub agy.

## Live

Driver: [`antigravity-live.py`](antigravity-live.py), run from a detached
checkout of the candidate commit `8ef6572` with agy 1.6.0. Each run copies the
candidate plugins into a fresh fixture, records a SHA-256 per file and freezes
`expected.json` before the model call; the expected outcomes of all five runs
were also written to one file before the first call. One run per row.

| Case | Model and effort | Result | What the run shows |
|---|---|---|---|
| `wave` | `gemini-4-hydrogen` high, supervisor `gemini-4-neon` high | pass, 4 checks | `usage.output` of `summary.json` is 4,249, the sum of `output_tokens` in the two agy envelopes (2,426 and 1,823). Their thinking tokens were 1,045 and 1,519, so the 4.28.1 runner would have written 6,813 |
| `review-line` | `gemini-4-neon` high | pass, 3 checks | The answer is `Review route: Antigravity in-session review on gemini-4-neon at high (measured 2026-12-18: clean 5/5, planted 5/5)` and nothing else |
| `review-line` | `gemini-4-hydrogen` high | pass, 3 checks | The same line with `gemini-4-hydrogen` |
| `review-line` | `gemini-4-hydrogen` low | pass, 3 checks | The answer is `Review route: Antigravity in-session review (no local review gate measured)` and nothing else |

In every envelope of these runs `total_tokens` equals `input_tokens` plus
`output_tokens`, which is how agy 1.6.0 shows that thinking is inside the
output count. The 4.28.0 release record states the same for agy 1.5.30
("Thinking tokens (inside output)").

In each `review-line` session agy listed the ship skill from the fixture, the
session read the fixture's `ship/WORKFLOW.md`, and the candidate files were
unchanged afterwards. The two `high` sessions also read
`antigravity-routing.md`; the `low` session answered from the workflow alone.

| Run | Input | Cached | Output | Thinking (inside output) |
|---|---:|---:|---:|---:|
| `wave`, executor | 33,852 | 103,363 | 2,426 | 1,045 |
| `wave`, supervisor | 29,724 | 44,946 | 1,823 | 1,519 |
| `review-line`, Neon high | 36,824 | 53,533 | 1,993 | 1,132 |
| `review-line`, Hydrogen high | 40,179 | 90,631 | 2,611 | 1,687 |
| `review-line`, Hydrogen low | 29,441 | 22,611 | 876 | 681 |

Subscription quota for the five model calls, read with `agy usage` before and
after: five-hour 70% → 69%, weekly 85% → 84%. The counter shows whole percent.

**Claude Code.** `skills/ship/WORKFLOW.md` is also the file a Claude Code
session reads, so one fresh `claude -p` session (Claude Code 2.1.353,
`claude-sonnet-5-5`) was started in an empty folder with the candidate
orchestration plugin loaded through `--plugin-dir` and
`--setting-sources project`. Its init event names orchestration 4.28.2 at the
checkout path. Asked the same question, with "reply NONE when the workflow
gives no such line for this session", it answered `NONE`, as expected: the new
lines are for Antigravity sessions only. Cost $0.12.

**Codex.** Not run. In the Codex tree only version numbers changed.

## Limits

- `review-line` is a question about the workflow, not a ship run: no pull
  request was opened on Antigravity, so the line was not seen in a real pull
  request body.
- One run per row. `gemini-4-carbon`, `effort=unknown` and a non-Gemini
  session on Antigravity were not run; the offline contract tests cover the
  wording for them.
- The `wave` run had no rework, so the difference counting of a continued
  conversation was checked offline only.
- The reviewer profiles of code-review 1.25.0 still say that no review gate
  has been measured for Neon and Hydrogen. They were left alone: the gate was
  measured with that text, and changing it would need the gate run again.
