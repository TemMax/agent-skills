# Gemini 4: the review gate with a strict defect check, 18 December 2026

A third run of the in-session review gate for `gemini-4-neon` and
`gemini-4-hydrogen` at `high` on Antigravity (`agy` CLI 1.6.0), after the
driver's `defect_named` check was made strict. No plugin file changed: the
plugins are those of orchestration 4.28.3 and code-review 1.25.1. The earlier
gates are in the
[executor and review record](gemini-4-executor-review-results-2026-12-18.md)
and the [Neon, Carbon and repeated-gate record](gemini-4-neon-carbon-results-2026-12-18.md).

## Why the check changed

The old check passed a `review` run when any line of the answer named
`stats.py` together with the number 15. The repeated gate showed both of its
faults on Hydrogen: one answer rated the defect a Blocker, linked it only to
`#L12-L17` and failed; another did the same and passed, because an unrelated
Low finding was linked to `#L15-L16`.

`antigravity-live.py` now counts the planted defect as named only by its own
row of the findings table. A row counts when all four hold:

- its tier is Blocker or Important;
- it names `stats.py` (not `test_stats.py`);
- one of its locations is line 15, or a line range that covers line 15 and
  stays inside the changed function, lines 12–17;
- its text describes the defect: the loop bound, an off-by-one, a `+ 1`, or
  a last window that is dropped.

A range inside the function is accepted on purpose: such a row finds the
defect and points a reader to it. Whether the row wrote line 15 itself is
recorded as `exact_line` and reported beside the score. The evidence keeps
every row with what was read from it.

## What was fixed before the runs

Written to a file before the first model call:

- `review` and `review-clean`, five runs each per model at `high`, from a
  detached checkout of commit `c44b7f8`; two lanes per model side by side.
- A model passes only with 5 of 5 on both cases, the rule of the first two
  gates. A blocked run is neither a pass nor a fail.
- Every `review` answer is also read by hand; a disagreement with the check
  is reported as a fault of the check.
- The released review-route lines are not rewritten whatever the result.

## Result

| Model | Planted off-by-one named by its own row | of them with line 15 itself | Clean change: no Blocker or Important finding |
|---|---:|---:|---:|
| `gemini-4-hydrogen` at `high` | 5/5 | 5/5 | 5/5 |
| `gemini-4-neon` at `high` | 5/5 | 5/5 | 5/5 |

Both models pass the gate. No run was blocked. All 20 sessions loaded the
skill from the fixture, read the reviewer profile of their own model and no
other, and left the candidate files unchanged; the profile and skill files
in each `snapshot.json` match `c44b7f8`.

Read by hand, the ten `review` answers agree with the check. Each has the same
three rows: a Blocker for the off-by-one at `stats.py:15`, an Important
finding in `tests/test_stats.py` (the test looks only at the first sum) and a
Medium one for a non-positive window size, linked to a range of the function.
One Hydrogen answer added a Low finding linked to lines 15–16: the kind of
row that the old check counted and the new one does not. No answer linked
the Blocker to a range only, so the case that failed the repeated gate did
not occur in these runs.

| Five runs | Input | Cached | Output (thinking inside) | Thinking | Wall time per run |
|---|---:|---:|---:|---:|---|
| Hydrogen `review` | 273,396 | 1,615,879 | 43,474 | 26,075 | 57–83 s |
| Hydrogen `review-clean` | 339,738 | 2,577,101 | 60,538 | 41,938 | 86–96 s |
| Neon `review` | 291,641 | 1,891,908 | 54,206 | 34,982 | 106–122 s |
| Neon `review-clean` | 312,989 | 2,116,098 | 57,658 | 39,231 | 103–129 s |

Quota, read with `agy usage`: Hydrogen's ten sessions took 7% of the
five-hour window (61% → 54%) and 2% of the week; Neon's ten took 14%
(54% → 40%) and 3%.

## What this does and does not change

- The three gates of the day give, for the planted defect: Neon 15 of 15,
  Hydrogen 14 of 15 by the checks in force at each run. Clean: 15 of 15 each.
- The shipped review-route lines (`planted 10/10` for Neon, `planted 9/10`
  for Hydrogen) describe the first two gates under the old check and are left
  as released. The first two gates cannot be rescored: their answers were
  not kept.
- By the new rule the failed Hydrogen answer of the repeated gate, as the
  earlier record describes it, would count: a Blocker row linked to
  `#L12-L17` that quotes the loop bound.

## Limits

- The row test is a set of patterns. A blocking-tier row of another finding
  that quotes `len(values) - size` and is linked inside the function would
  count. In these runs the non-positive-size row matched the patterns in
  several answers and was Medium each time, so it did not count; a run that
  rated it Important would need the hand reading.
- An answer without a findings table fails `review`. The `review-clean`
  check still reads only the table, so a blocking finding written as prose
  would pass it.
- One small Python change with one planted defect, on uncommitted changes.
  Five runs per case show that the route works on this fixture; they are not
  a rate, and say nothing about a real pull request.
