# 027 — What the Opus 5.6 article changes in the routes

22 December 2026. Applies to orchestration 4.30.0 on Claude Code.

## Context

On 21 December 2026 Anthropic published "Getting the most out of Opus 5.6" on
claude.dev. Its demos, a few runs each and mostly against Opus 5.5, suggest four
things our instructions did not say: give Opus 5.6 the work with pictures and with
a mouse; limit its own checking where speed matters; keep the tool outputs of
research runs small; ask for the contradictions between several sources.

## Decision

1. **Work that must match a picture goes to Opus 5.6 at `medium`.** This rests on
   the article. With the released text a plan gave a page with a mockup to Sonnet
   5.6. The new row alone did not hold: a planner on Claude was never told to open
   the routing table. Now it is, and three plans of three gave the page to Opus
   5.6.
2. **An Opus 5.6 research agent is told to keep its tool outputs small.** Measured
   by a rule written first: 62% of the cost, and as many correct facts by a blind
   comparison.
3. **No limit on an executor's checks.** Measured by a rule written first: it
   failed two of the three conditions.
4. **No rule about contradictions between references.** On both hosts the planner
   already named them with the released text.

The article also names Opus 5.6 at `medium` for common features and bug fixes.
Closed implementation stays on Sonnet 5.6 all the same: on our ten closed tasks
Opus 5.6 at `medium` was correct on 9 for $5.00 and Sonnet 5.6 at `high` on 10
for $3.87 (decision 026).

The article still prefers Fable 5.2 for leading a large team of agents. Nothing
changes there: Fable 5.2 stays a premium route on the user's word (decision 020).

## Consequences

- A Claude plan now follows the whole routing table, not only the new row. Small
  tasks that commands decide in full go to Haiku 5.5 more often than before.
- Picture tasks cost more: Opus 5.6 has twice Sonnet 5.6's price per token. Whether
  the result is better than Sonnet 5.6's is not measured.
- The research line belongs to Opus 5.6 only. Other models were not measured, and
  the article advises against it for coding agents.
- The check limit may be worth another try with a new rule: it saved a third of
  the executors' time, and the miss that decided against it came from a task text
  that could be read in two ways.

Rules, measurements and limits:
[results record](../../tests/eval/opus-5-6-article-results-2026-12-22.md).
