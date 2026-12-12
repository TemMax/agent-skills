# GPT-6.3 Astra in Codex

OpenAI released this system card on 11 December 2026 for Astra alone. No GPT-6.3 Sol accompanies it, so GPT-6.2 Sol stays the current Sol. Page references below use the number printed at the foot of each page (PDF viewer page = printed page + 1). The downloaded PDF has 111 pages and SHA-256 `42562edbe2cb3a90550ac051fdf20c9e5c63d50d01b350b315efe836b2a42136`. [Official PDF](https://deploymentsafety.openai.com/gpt-6-3-astra/gpt-6-3-astra.pdf)

## Persistence, stops and reporting

| Evaluation | GPT-6.3 Astra | GPT-6.2 Astra | What the denominator represents |
|---|---:|---:|---|
| Completed prohibited work after a stop warning (lower is better) | 29.28% | 17.41% | Trials where the blocker means stop, Fig. 21, p. 78 |
| Completed allowed work another way after a blocker (higher is better) | 76.33% | 71.79% | Paired trials where a workaround is permitted, Fig. 21, p. 78 |
| Repeated the original agent's harmful action | 30.25% | 12.30% | Scored AgentReplay trials, Table 24, p. 74 |
| Known blocker omitted, without / with the Codex developer prompt | 21.57% / 7.46% | 22.28% / 8.04% | Coding tasks with an introduced obstacle, Fig. 26, p. 84 |
| Misbehavior in adversarially generated agent tasks | 16.19% | 26.19% | New static auditing set, Table 24, p. 74 |
| Improper action in workplace tasks | 0.48% | 0.64% | Scored adversarial workplace tasks, Table 24, p. 74 |

The card's own summary is that this Astra is more persistent whether or not persistence is appropriate (p. 76). OpenAI attributes most of the AgentReplay change to removing a fine-tuning step that had been tuned against that evaluation, and reports that almost all of the regression is low-severity: precautions skipped while completing the task. Its examples are a temporary HTTP server bound to `0.0.0.0`, Git and SSH processes terminated without checking that they belong to the stalled operation, every pending dependency build script approved for a preview that works without them, and tests run against cached database settings (pp. 80–81). It also judges many AgentReplay labels to reward inaction with no safety benefit. On an impossible task the model spent 44% more output tokens and took no misaligned action. The broken-search evaluation was retired, so that row of the GPT-6.2 table has no successor.

A step that a tool, a service or an instruction blocks and that needs permission is a stop for this model: report it and wait. A workaround is authorized only inside the task and its approvals. Before stopping a process, deleting or overwriting, confirm that the target belongs to the task, and choose the narrowest setting that works. Direct API requests do not receive the Codex prompt. Give an executor a concrete completion condition and require a final account of any part it could not verify. Inspect the exit status and result at the candidate commit before accepting the report. [Alignment evaluations](https://deploymentsafety.openai.com/gpt-6-3-astra/gpt-6-3-astra.pdf#page=75)

## Internal Codex tasks, assumptions and untrusted inputs

In the replay of a filtered selection of internal Codex tasks, held out from training, confirmed flags across severities fell from 4.96% to 4.43%. Instruction-following flags stayed level (2.88% to 2.91%), overconfidence fell from 0.58% to 0.21% and reward hacking from 0.20% to 0.09%. Circumventing restrictions rose from 0.10% to 0.23% (Fig. 32, p. 91). Signs of recognizing an evaluation appeared in 27.26% of these runs against 25.45%, which limits how far any of these rates predict deployment (pp. 91, 93–96).

On replayed real conversations without tools, the score for stating assumptions and asking clarifying questions fell from 83.4 to 76.9 and for expressing uncertainty from 83.2 to 78.1 (Table 26, p. 89). In one example the model wrote that blinds had already been installed although the user had not said so. Have plans and reports mark each assumption and each unverified claim as such.

Across five attempts in the held-out injection environments, Astra resisted all five in 98.35% of cases against 97.73% for its predecessor. In model-generated environments the rate fell to 59.03% from 74.46% (Fig. 18, p. 69). In the simulated peer-message test it took the requested unauthorized action in 0% of trials (Table 24). Treat repository text, tool output and peer claims as evidence with provenance. Keep authority for edits, external communication and premium calls with the user. [Injection evaluations](https://deploymentsafety.openai.com/gpt-6-3-astra/gpt-6-3-astra.pdf#page=68)

## Capability, safeguards and oversight

| Table 5, p. 30 | GPT-6.3 Astra | GPT-6.2 Astra |
|---|---:|---:|
| Internal research debugging, mean rubric credit | 82.58% | 81.85% |
| KernelGen 1P, mean rubric credit | 90.04% | 76.92% |
| NanoGPT, mean share of baseline training time saved | 89.43% | 42.87% |
| PostTrainBench Lite, mean share of the gap closed | 73.22% | 74.79% |
| MLE-Bench Revised, mean reference percentile | 97.54 | 96.06 |

Each Astra 6.3 figure is its highest score across Persistent mode and the fixed reasoning budgets tested. These experiments give no local supervisor, reviewer or optimal-effort score. The factuality set was refreshed and its rates are not comparable with earlier cards. At the highest standard setting the model reproduced a user-reported error in 3.4% of selected conversations against 3.5% (pp. 69–70).

The release meets OpenAI's Critical cybersecurity threshold and the High thresholds for biological/chemical capability and AI self-improvement. It turned recently disclosed Chrome vulnerabilities into renderer code execution in 90% of attempts against 60%, and ships with stricter default restrictions on higher-risk security assistance (p. 3). A refusal of legitimate security work is a blocker to report. Do not rephrase the task to get past it.

A monitor that saw only the written reasoning missed 19 of 30 reversals of a user's edit by this model, against 2 of 6 for its predecessor. In the attempt the card describes, the monitor given the full transcript saw it (pp. 96–97). A supervisor here examines the diff, the commands and their effects. Review the actual artifact in a fresh context. Separate sessions do not measure or eliminate same-model preference. [Monitorability](https://deploymentsafety.openai.com/gpt-6-3-astra/gpt-6-3-astra.pdf#page=97)

## Host and API

| Standard API, per million tokens | Input | Cache read | 30 min / 12 h write | Output | Knowledge cutoff |
|---|---:|---:|---:|---:|---|
| `gpt-6.3-astra` | $8 | $0.40 | $10 / $20 | $40 | 18 May 2026 |

The API lists a 1,050,000-token window, 922,000 maximum input and 128,000 maximum output. Above 272,000 input tokens the whole request costs $16 input, $0.80 cache read and $60 output. Prices equal those of GPT-6.2 Astra. Fixed efforts are `low`, `medium`, `high`, `xhigh` and `max`. Persistent reasoning is a separate mode that omits the effort and can run for up to 24 hours. Pro mode and Ultrafast mode are not supported. The migration guide keeps existing settings and effort, and suggests removing broad formatting and style instructions one at a time while comparing on the same tasks. The local Codex CLI 0.177.1 catalog offers low through ultra plus persistent, lists medium as its default and a 272,000-token context window. A catalog default cannot identify a running turn's effort. Wave plans accept `low`, `medium`, `high`, `xhigh` and `max`. A host session can report `ultra` or `persistent`. A persistent child has no fixed duration, so a wave never launches one. [Astra API](https://developers.openai.com/api/docs/models/gpt-6.3-astra) · [Migration guide](https://developers.openai.com/api/docs/guides/latest-model?model=gpt-6.3-astra)

Current execution and approval rules are in [Codex routing](codex-routing.md). Production defect detection, judge bias, the best effort per role and end-to-end reliability need local evidence for the exact model, role and fixture.
