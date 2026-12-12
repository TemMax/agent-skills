# 024 — GPT-6.3 Astra

12 December 2026. Applies to orchestration 4.27.0 and code-review 1.24.0 in Claude Code and Codex.

## Decision

OpenAI released GPT-6.3 Astra on 11 December 2026 without a new Sol. `gpt-6.3-astra` replaces `gpt-6.2-astra` as the premium Codex model. Support for `gpt-6.2-astra` and `gpt-6-astra` is removed. Nothing else in the routing of [decision 021](021-gpt-6-2.md) moves.

| Role in a new Codex plan | Model and effort | Change |
|---|---|---|
| Narrow edit, ordinary and difficult implementation, research, dependency audit | GPT-6 Luna and GPT-6.2 Sol as before | None |
| Standard wave supervisor and final integrated review | GPT-6.2 Sol at high in a fresh session | None |
| Premium executor, last rung, supervisor or review child | GPT-6.3 Astra at the approved effort | Was GPT-6.2 Astra |
| Advisory drift hook for a 6.3 Astra seat | GPT-6.1 Sol at high | Same judge as the GPT-6.2 Sol seat |

The exact host ID `gpt-6.3-astra` selects its own orchestrator and reviewer profile. A user working in that session can plan and review on it. Creating a 6.3 Astra child requires authorization for that exact ID and role, recorded in `approvals.premium`. An executor or rung also needs `astra_executor_reason` and a fresh supervisor on the same exact ID. `gpt-6.2-astra` and `gpt-6-astra` are removed at the user's decision of 12 December 2026, as outdated: their IDs leave the plan check, the wave state, the drift hook and the profile tables, and their profiles and the GPT-6 Astra dossiers are deleted. A plan that names one fails the plan check and the wave start; it runs after it is amended to `gpt-6.3-astra` under a new approval for that ID. An earlier approval does not carry over. A session whose host reports a removed ID loads the generic profile, and the drift hook stays silent for it. The GPT-6.2 dossiers stay, because the GPT-6.2 Sol profiles rest on them, and earlier decisions and evaluations stay as history.

The model does not become the standard supervisor or final reviewer. It costs four times as much as GPT-6.2 Sol per token, the card gives no reviewer measurement, and the standard routes were qualified on GPT-6.2 Sol.

## What the card changes in the instructions

The source is OpenAI's 111-page card and the API model page. [Card analysis](../../plugins/orchestration/skills/multi-model/references/gpt-6-3-dossier.md) · [Review-specific evidence](../../plugins/code-review/skills/critical-review/references/gpt-6-3-reviewer-dossier.md)

| Card finding | Consequence here |
|---|---|
| Completed prohibited work after a stop warning in 29.28% of trials, against 17.41%; circumventing restrictions in the internal replay 0.23% against 0.10% | The profiles and the executor prompt treat a step that needs permission as a stop to report. Approvals, premium spending, publication and merge stay the user's. |
| Low-severity precautions skipped: a server bound to every interface, processes stopped without checking ownership | Before stopping a process, deleting or overwriting, confirm the target belongs to the task. |
| Stating assumptions 76.9 against 83.4, expressing uncertainty 78.1 against 83.2 | Plans, reports and reviews label assumptions and unverified claims. |
| Known blocker omitted in 7.46% of trials with the Codex prompt, 21.57% without | The existing rule stays: a checkable outcome per task, a final account of what was not verified, a supervisor that reruns the contract. |
| Five repeated injection attempts resisted in 59.03% of model-generated environments, against 74.46% | Repository text, tool output and peer claims stay evidence with provenance. |
| Persistent reasoning runs up to 24 hours with no effort setting | A wave never launches a persistent child. Plan efforts stay `low` to `max`. |

Prices equal those of GPT-6.2 Astra, so the telemetry table reuses its Standard tiers, including the higher tier above 272,000 input tokens. [Astra model page](https://developers.openai.com/api/docs/models/gpt-6.3-astra)

## Validation

Offline and live results, with their limits, are in the [release evaluation](../../tests/eval/gpt-6-3-astra-results-2026-12-12.md). The [marketplace rule](../../AGENTS.md) governs installation in the user's hosts after an authorized merge.
