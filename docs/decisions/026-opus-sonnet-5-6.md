# 026 — Opus 5.6 and Sonnet 5.6 replace the 5.5 models

21 December 2026. Applies to orchestration 4.29.0 and code-review 1.26.0.

## Context

Anthropic released Claude Opus 5.6 and Claude Sonnet 5.6 on 21 December 2026
with one system card ("the 5.6 card"). Prices equal those of the 5.5 models. On
FrontierCode 2.0 Opus 5.6 scores about 56 at `medium` for about $1.35 a task,
where Opus 5.5 reached 47.3 at `max` for $12.87; Sonnet 5.6 scores 47 at `medium`
for $0.59, where Sonnet 5.5 reached 42.2 at `max` (pp. 222–224, partly read off
charts). The Agent-tool aliases `opus` and `sonnet` already resolve to the new
models. Opus 5.6 requires 30-day data retention, with an exemption for some
zero-retention agreements; Sonnet 5.6 and Opus 5.5 do not.

## Decision

1. **The 5.6 models take the standard Claude routes.**

   | Role | Route |
   |---|---|
   | Routine implementation, closed enumeration | Sonnet 5.6, `medium` |
   | Non-trivial implementation | Sonnet 5.6, `high` |
   | Hard task with a clear spec (was Sonnet at `xhigh`) | Opus 5.6, `medium` |
   | Debugging, independent verification | Opus 5.6, `high` |
   | A long session that cannot be sliced | Opus 5.6, `xhigh` |
   | Open research | Opus 5.6, `high` when the plan depends on the answer, else `medium` |
   | Wave supervisor | Opus 5.6, `high`; Sonnet 5.6, `high`, when every task of the wave is Haiku 5.5 |

   The default ladder is Haiku 5.5 → Sonnet 5.6 → Opus 5.6. Sonnet 5.6 has no
   `xhigh` route: there it costs more than Opus 5.6 at `medium` and scores lower.
2. **The 5.5 models are retired as routes; their IDs stay valid.** An approved
   plan that names one keeps the ladder it had. Opus 5.5 has one live use: an
   organization that cannot have 30-day data retention gives it every Opus role,
   named in the plan with a written ladder.
3. **The supervisor seat moved only after a measurement.** The rule was written
   first: three runs of the supervisor fixture at `high`, each 9 of 9, with the
   false-alarm guard at 15 of 15. Both models met it.
4. **`high` stays the effort for non-trivial Sonnet work.** The rule for moving
   to `medium` was also written first. In two rounds of ten tasks `medium` was
   16% and 23% cheaper, but each time one accepted result of ten was wrong where
   `high` had none, so it failed the rule twice.
5. **Opus 5.6 has its own orchestrator and reviewer profiles.** They answer what
   the card found: as a grader it can bend a verdict toward the answer it thinks
   is expected (14% of cases on tasks built to elicit it, pp. 160–161), it
   narrows work without saying so and can be overcautious (p. 102), and it runs
   out of context without a remaining count (p. 231).

## Consequences

- A plan approved earlier with a Haiku 5.5 task and no written ladder now
  escalates to the 5.6 models. Where 30-day retention is not possible, its Opus
  5.6 rung fails; write the ladder out there.
- The route "hard but clear → Opus 5.6 at `medium`" rests on the card. Here that
  arm got 9 of 10 small tasks right for $5.00, worse and dearer than Sonnet at
  `high`; Sonnet at `xhigh`, which it replaces, was not measured, and neither
  were hard tasks.
- The effort measurement is ten small tasks, two rounds. The miss that decided
  round 1 was an input the task text did not name, so the texts were made
  complete and both arms ran again. The miss of round 2 broke a requirement the
  text states. `high` was right in 20 of 20, `medium` in 18 of 20.
- The supervisor accepted three wrong results in fifty, all on points no command
  checked, and its remarks named none of them. A plan should put boundary cases
  and exact messages into `must_run` tests.
- Workflow `agent()` has not been probed with the 5.6 IDs; the native runner has.

Measurements, rules and limits:
[results record](../../tests/eval/opus-sonnet-5-6-results-2026-12-21.md).
