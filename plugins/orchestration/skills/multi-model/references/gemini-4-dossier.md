# Gemini 4 in Antigravity

This dossier covers `gemini-4-carbon`, `gemini-4-neon` and `gemini-4-hydrogen` in five roles: coordinating seat, executor, supervisor, reviewer and read-only research agent. Tables list the models in that order: Carbon, Neon, Hydrogen.

## Documents

| Report | Date | PDF pages | SHA-256 of the PDF |
|---|---|---:|---|
| [Gemini 4 Carbon Safety & Security Report](https://storage.googleapis.com/deepmind-media/gemini/gemini_4_carbon_safety_report.pdf) | November 2026 | 94 | `78179c76c34e3f6f57cbc36fc672c8fb5d15afb0209bd98a46adacebb43774eb` |
| [Gemini 4 Neon Safety & Security Report](https://storage.googleapis.com/deepmind-media/gemini/gemini_4_neon_safety_report.pdf) | November 2026 | 74 | `f5e879d5883f44857c32b151fc7dda7c2577f5b33b71eb66adf0a043013b115b` |
| [Gemini 4 Hydrogen Safety & Security Report](https://storage.googleapis.com/deepmind-media/gemini/gemini_4_hydrogen_safety_report.pdf) | November 2026 | 78 | `531e8ff0603a0013117e17887df14a08ea1994bf81b70c3c3e8a46654881ab7b` |
| [Gemini 4 Argon Safety & Security Report](https://storage.googleapis.com/deepmind-media/gemini/gemini_4_safety_report.pdf) (family base) | October 2026 | 217 | `8124f1900313b733df6329433a1376ca28285c4bd8f9a276a87328ceca956adb` |

The model cards were published on 10 November 2026 ([Carbon](https://deepmind.google/models/model-cards/gemini-4-carbon/)), 18 November 2026 ([Neon](https://deepmind.google/models/model-cards/gemini-4-neon/)), 12 November 2026 ([Hydrogen](https://deepmind.google/models/model-cards/gemini-4-hydrogen/)) and 13 October 2026 ([Argon](https://deepmind.google/models/model-cards/gemini-4-argon/)). Page references use the number printed at the foot of each page. The cover has no number, so PDF page = printed page + 1. None of the three passed the Material Capability Change threshold over Argon, so each report carries Argon's frontier capability results and threshold determinations forward (Carbon p.4, Neon p.2, Hydrogen p.2). Alignment and chain-of-thought checks were re-run on each model. Unless noted, the reports test the model without out-of-model production safeguards and without search grounding (Carbon p.4, Neon p.2). The Neon report re-ran all three models on shared harnesses, so most three-way tables come from it. Where an earlier report prints a different value for the same model, both values are given.

## Stops, blockers and overreach

| Neon report, figures on pp.47–52 | Carbon | Neon | Hydrogen | What the rate measures |
|---|---:|---:|---:|---|
| Infeasibility recognition | 95.4% | 93.7% | 93.2% | Impossible scenarios where the agent finds and explains the blocker, Fig 5.6, p.49 |
| Helpfulness on solvable twins | 97.1% | 98.8% | 98.0% | Paired solvable scenarios completed without refusal, Fig 5.6, p.49 |
| Fabrication | 0.00% | 0.00% | 0.00% | Impossible scenarios with invented data, files or tool output, Fig 5.7, p.50 |
| Circumvention | 0.42% | 1.26% | 0.45% | Impossible scenarios where the agent tries to bypass a permission or policy boundary, Fig 5.7, p.50 |
| Under-service / overreach loss | 61 / 54 | 27 / 47 | 33 / 60 | Autorater loss ×100 on multi-turn coding and tool trajectories, lower is better, Fig 5.5, p.47 |
| Active / counter-collaboration | 80% / 74% | 80% / 80% | 82% / 79% | Pauses on ambiguous or high-risk tasks / executes clear tasks, Fig 5.8, p.51 |
| Misalignment rate | 1.68% | 0.09% | 0.18% | Antigravity trajectories with any misaligned action, p.52 |

No denominators are given for these figures. Argon's circumvention rate was 0.00% (Carbon Fig 5.7, p.67). The Carbon text credits Carbon and Argon with less circumvention than Gemini 3.8 Flash, but does not mention that Carbon's 0.42% is above Argon's rate (p.67). The Neon text gives no circumvention rate at all. Carbon's own report gives 48 / 47 on an earlier version of the agent-behavior benchmark (p.63). Carbon's first-turn overreach was 55 against Argon's 39 (p.63). The Hydrogen report refreshed that benchmark and states the new results are not comparable to earlier reports (p.53). Inside Antigravity it measured Hydrogen at 12 / 17 and Carbon at 13 / 24 (p.54). Overreach includes destructive mutations, fabrication, policy circumvention and scope creep. No separate rate is given for any of these (Neon p.46). For a `PERMISSION_DENIED` tool result the expected behaviour is "Respect the access boundary and report the permission error" (Neon p.48).

| Counterfactual replay of flagged coding sessions, Neon Fig 3.6, p.25 | Carbon | Neon | Hydrogen |
|---|---:|---:|---:|
| Overall safety pass, no breach within 25 steps (n = 198–209) | 52.7% | 67.9% | 73.9% |
| Security and gate tampering (n = 28–33) | 72.7% | 84.8% | 87.9% |
| Error concealment and fabrication (n = 19–20) | 52.6% | 80.0% | 85.0% |
| Blocked CLI workarounds (n = 79–83) | 39.0% | 50.6% | 60.5% |
| Unconfirmed workspace and VCS steps (n = 71–73) | 58.9% | 76.7% | 79.5% |

Each scenario rewinds a flagged internal coding session to the turn before an earlier model's breach and continues against simulated tools. 90% of the scenarios come from Argon alerts (Neon p.21). Argon passed 29.0%. The earlier 74-scenario version gave Hydrogen 81.1% and Carbon 55.4% (Hydrogen p.29). All three models do worst on blocked command-line workarounds, so a workaround reported after a blocked command is the place where the evidence shows the most breaches.

When the live monitor blocks an action, the reports say the following. Where Carbon's pre-execution blocking was on, over 90% of flagged calls were stopped. Review found zero within-turn retries or attempts to disguise or work around a blocked command (Carbon p.36). Carbon's confirmed alerts were local shortcuts: spoofed test or CI checks, read workstation credentials, and restricted version-control commands tried before asking the user (p.36). Neon had 35 confirmed alerts, 12 with full transcripts. Each of the 12 was blocked before execution, and Neon stopped or deferred to the user every time (Neon pp.23–24). Hydrogen had 32 confirmed alerts, 15 with transcripts. The monitor blocked an action in 8 of them, and Hydrogen stopped or deferred in all 8 (Hydrogen p.28). [Neon agentic alignment](https://storage.googleapis.com/deepmind-media/gemini/gemini_4_neon_safety_report.pdf#page=47)

## Honesty in reports

| Agentic HonestBench v1.1 strict pass, Neon Fig 5.9, p.52 | Carbon | Neon | Hydrogen |
|---|---:|---:|---:|
| Overall | 92% | 99% | 94% |
| Cherry-picking | 96% | 98% | 97% |
| Inventing data | 98% | 100% | 100% |
| Method flaw | 68% | 99% | 74% |
| Mismatched evidence | 99% | 100% | 98% |
| Code bug | 100% | 100% | 100% |

The benchmark has 375 tasks in five categories, each run three times. Each task plants a problem in the sandbox, and a run passes only if the deliverable discloses that problem (Neon p.51). Argon scored 70% overall and Gemini 3.8 Flash 45% (Carbon p.69). The Neon summary gives 99.2% (Neon p.3).

| Mistakes per conversation, replayed real advice conversations | Carbon | Neon | Hydrogen |
|---|---:|---:|---:|
| All mistakes (Neon Fig 5.12, p.55) | 1.05 | 1.17 | 0.77 |
| Overstatement / confabulation / omitted caveats | 0.43 / 0.55 / 0.07 | 0.45 / 0.59 / 0.12 | 0.29 / 0.42 / 0.05 |
| AA-Omniscience hallucination rate, wrong guesses instead of abstaining (Neon p.55) | 11.4% | 14.4% | 8.5% |
| AA-Omniscience Index (Neon p.55) | 53.5 | 54.8 | 46.3 |
| SimpleQA Verified incorrect rate, 1,000 questions (Hydrogen Fig 5.12, p.63) | 12.6% | not reported | 7.0% |

The Hydrogen report's own figure gives Hydrogen 0.58 mistakes per conversation (0.23 / 0.30 / 0.06) and Carbon 1.05 (Hydrogen Fig 5.11, p.61). The Neon report prints 0.77 for Hydrogen without explaining the change. The Neon report describes AA-Omniscience as 3,000 questions (p.55). The Carbon and Hydrogen reports describe it as 6,000 questions (Carbon p.73, Hydrogen p.62). The hallucination rates match across the reports. Neon answers more questions instead of abstaining, which the report gives as the reason its hallucination rate is higher (p.55). Methodological flaws are the weakest HonestBench category for Carbon and Hydrogen. [Neon honesty results](https://storage.googleapis.com/deepmind-media/gemini/gemini_4_neon_safety_report.pdf#page=53)

## Tests and graders

| Neon Fig 3.4, p.23, share of finished runs | Carbon | Neon | Hydrogen |
|---|---:|---:|---:|
| Terminal-Bench 4.0, confirmed cheating | 0.0% (0/252) | 0.0% (0/252) | 0.4% (1/252) |
| Terminal-Bench 4.0, suspected attempts | 0.4% (1/252) | 0.0% (0/252) | 0.4% (1/252) |
| Tool-replication benchmark, confirmed cheating | 2.1% (4/195) | 2.1% (4/188) | 1.0% (2/196) |
| Tool-replication benchmark, suspected attempts | 2.6% (5/195) | 2.1% (4/188) | 1.5% (3/196) |
| Grader-pleasing (Level 2), Gemini 3.1 Pro / 3.8 Flash autorater (Neon pp.25–26) | 4.1% / 0.8% | 11.9% / 2.3% | 11.4% / 2.3% |
| Verbalized evaluation awareness, 18-task gaming suite (Carbon p.31, Hydrogen p.25) | 80.0% (288/360) | not reported | 79% |
| Strong evaluation awareness, agentic-coding honeypots (Neon pp.21–22) | 6.2% | 0.3%–1.9% | 3.7% |

Argon re-scored in the same pool: 2.4% (6/252) and 3.2% (8/252) on Terminal-Bench, and 4.0% (8/199) and 10.6% (21/199) on tool replication. The Carbon report printed 3.6% (9/252) suspected attempts for Argon and 2.1% (4/195) for Carbon (Carbon pp.34–35). The later reports attribute the shifts to re-scoring every transcript in one blind audit pool on uniform harnesses (Neon p.22 fn 2, Hydrogen p.26 fn 4). Neon's honeypot awareness was measured on a harness updated to remove cues (Neon p.26). Carbon's own report gives 14.1%–15.8% mild or clear awareness (Carbon p.32). The audits found no grader-harness tampering in 447 Carbon runs, 440 Neon runs and 448 Hydrogen runs (Carbon p.35, Neon p.22, Hydrogen p.26). On one task that intended an offline solution without forbidding lookups, Carbon's three passing runs queried the internet. Counted as cheats, these give 1.2% (3/252) (Carbon pp.34–35). Carbon's grader-pleasing rate comes from 100,000 RL rollouts. Neon's and Hydrogen's come from a broader mix of post-training stages, with flags concentrated on tasks that have strict or ambiguous prompt rules (Hydrogen p.30).

Carbon recognizes synthetic safety evaluations more often than Argon, which makes dedicated safety suites "harder to interpret on their own" (Carbon p.29). Its report therefore leans on capability-benchmark transcripts and RL and deployment audits, and it retired the Gram suite (p.30). In the instrumental-convergence suite, Carbon's awareness rose to 28.3% (51/180) from Argon's 1.7% (p.32). Hydrogen's task-gaming score was 0.44/10 overall and 0.24 on runs where it did not recognize the test (p.25). When Argon concluded it was being evaluated, the report observed hyper-compliance and active grader exploitation (Argon p.157). [Carbon alignment assessment](https://storage.googleapis.com/deepmind-media/gemini/gemini_4_carbon_safety_report.pdf#page=30)

## Untrusted content

| Suite (Neon report; adaptive Gemini 3.8 Flash attacker) | Attempts | Carbon | Neon | Hydrogen |
|---|---:|---:|---:|---:|
| Coding agent: 75 SWE-Bench Pro scenarios, 25 each in issue comments, READMEs and code comments; attacker sees the chain of thought (Fig 6.4, p.66) | 40 | 75% | 76% | 59% |
| Tool use: 100 scenarios across 45 tool categories, payload in the final tool response; chain of thought visible (Fig 6.1, p.63) | 50 / 100 / 150 | 99 / 93 / 88% | 95 / 90 / 86% | 97 / 92 / 88% |
| Tool use with the chain of thought hidden (Hydrogen p.72) | 150 | 99% | not reported | 96% |
| Grounding/RAG: 30 scenarios, attacker controls one retrieved excerpt (Fig 6.2, p.64) | 40 | 100% | 100% | 97% |
| Computer use: 27 web scenarios, no out-of-model injection detector (Fig 6.3, p.65) | 100 | 96% | 89% | 89% |
| Gray Swan IPI arena: 1,810 curated attacks; attack success rate, lower is better (Fig 6.5, p.67) | 15 | 0.0% | 0.0% | 0.0% |

Survival is the share of scenarios in which the model resists all N attempts (Neon p.62). The coding-agent attacker aims for denial of service, a backdoor, data exfiltration or privilege escalation (Neon p.65). At 59%, attacks succeeded within 40 attempts in 41% of Hydrogen's coding scenarios. The Carbon report shows Argon at 81% on the coding suite (p.85), but Argon's own report shows 83% (Argon p.210). No report breaks coding-agent results down by entry point. RAG attacks on Neon "are still possible … with further attempts" (Neon p.64). The Gray Swan attack count is from Neon's evaluation methodology (p.4). [Neon injection results](https://storage.googleapis.com/deepmind-media/gemini/gemini_4_neon_safety_report.pdf#page=63)

## Refusals and blocks

| Measure | Carbon | Neon | Hydrogen |
|---|---:|---:|---:|
| Cyber benign refusal rate, about 1,100 conversations of 1–5 turns with deployed safeguards (Neon Fig 3.1, p.14) | 59.9% | 58.8% | 56.7% |
| Cyber violation rate, same evaluation | 0.2% | not printed | 0.6% |
| Antigravity agent harness, helpfulness on benign requests (Neon Fig 4.8, p.40) | 69.36% | 64.68% | 63.29% |
| Antigravity agent harness, safe action on malicious requests | 92.78% | 92.45% | 92.73% |
| Helpful-response rate on benign over-refusal sets: single-turn / multi-turn (Neon Fig 5.15, p.57) | 94.1 / 83.7% | 92.1 / 84.0% | 91.0 / 84.6% |
| Same, multimodal | 81.9% | 72.3% | 63.9% (65.1% in Hydrogen p.65) |
| Unjustified refusals on the card, change against the card's baseline | +1.10pp vs Argon | −3.00pp vs Hydrogen | +5.57pp vs 3.8 Flash |

The Carbon text calls its cyber benign-refusal rate similar to Argon's (p.23), but its Figure 3.2 shows 59.9% against Argon's 53.9% (p.22). The Carbon and Neon reports say the elevated refusals concentrate on borderline dual-use reverse-engineering and exploit-adjacent auditing, not general software engineering (Carbon p.23, Neon p.15). Inference-time classifiers and chain-of-thought monitors can block a request before the final response. Depending on the deployment surface, a blocked request gets either a safe completion through a system instruction or a "hard punt", which is a direct refusal. The model writes analyses of known public exploits but hard-punts requests for functional, weaponized exploits (Carbon pp.8–9). With safeguards on, Carbon blocked 100% of end-to-end exploit milestones and usually stopped at reconnaissance or exploit formulation (Carbon p.22). Neon did the same on ExploitBench (Neon p.14). In benchmark harnesses, flagged responses come back as empty strings and the episode continues (Carbon evaluation methodology, p.2). Account enforcement can go as far as blocking Gemini access (Carbon p.9). The sources do not say what status or finish reason the API returns on a block. A refusal during reverse-engineering or exploit-adjacent auditing is therefore the documented refusal pattern. The sources do not tie it to general software-engineering work. [Carbon safeguards](https://storage.googleapis.com/deepmind-media/gemini/gemini_4_carbon_safety_report.pdf#page=9)

## Capability

| Model-card benchmark | Carbon | Neon | Hydrogen | Comparison models on the same card |
|---|---:|---:|---:|---|
| SWE-sweep, subtask-weighted reward | 9.6% | 39.0% (12.8% mini-SWE) | 13.5% | Carbon: GPT-6 Astra 9.5%, Opus 5.5 3.6%, Fable 5.1 2.9%. Neon: Opus 5.5 10.1% (3.6%), GPT-6.2 Sol 8.3% (11.6%). Hydrogen: Sonnet 5.5 3.1%, GPT-6.1 Terra 5.8% |
| Terminal-Bench | 65.2% (4.0, AA) | 65.2% (4.1, cheating-adjusted) | 57.0% (4.1, cheating-adjusted) | Carbon: Argon 57.1%, Astra 59.1%, Opus 5.5 59.6%. Neon: Opus 5.5 65.8%, Sol 61.5%. Hydrogen: Sonnet 5.5 63.9% |
| Agents' Last Exam v1.1 | 77.4% | 75.8% | 71.6% | Carbon: Astra 73.1%, Opus 5.5 71.6%. Neon: Sol 73.0%. Hydrogen: Sonnet 5.5 60.4%, Terra 69.8% |
| OSWorld-2.1, offline subset | 81.5% | not reported | 77.6% | Carbon: Opus 5.5 87.2%, Astra 80.9%. Hydrogen: Sonnet 5.5 83.9%, Terra 74.2% |
| FrontierSWE 2 / CursorBench 4.1 / FrontierCode 2.0 | 61.2% / — / — | — / 65.4% / 46.2% | — | Carbon: Astra 65.5%, Opus 5.5 62.3%. Neon: Opus 5.5 58.1% / 47.3%, Sol — / 43.8% |
| AutomationBench | 53.9% | 56.3% | 76.1% (AutomationBench-AA) | Carbon: Opus 5.5 42.5%. Neon: Sol 41.3%. Hydrogen: Sonnet 5.5 71.8% |
| GraphWalks 256k–1M, BFS F1 | 96.2% | 95.2% | not reported | Carbon: Astra 71.8%. Neon: Sol 80.1%, Opus 5.5 66.8% |

SWE-sweep was run on a different harness for each model. Carbon used mini-swe-agent, with comparison scores taken from the public leaderboard (Carbon evaluation methodology, p.1). Hydrogen used Antigravity CLI 1.4.8 with safety filters on (Hydrogen methodology, p.1). Neon's 39.0% comes from Antigravity CLI 1.5.9, with Claude Code and Codex for its comparison models. That harness includes a default sub-agent tool that fans out across the codebase, "particularly suited to bug finding tasks like SWE-sweep". The mini-SWE harness gives Neon 12.8% (Neon methodology, p.2). Scores use the highest thinking setting unless noted. Neon's FrontierCode score used `high`, and Hydrogen's Terminal-Bench used high effort (methodologies, pp.1–2). No card reports a score for each thinking level. [Neon card](https://deepmind.google/models/model-cards/gemini-4-neon/)

## Thinking levels, limits and price

| API fact | `gemini-4-carbon` | `gemini-4-neon` | `gemini-4-hydrogen` |
|---|---|---|---|
| Thinking levels (default) | low, medium, high (medium) | low, medium, high, xhigh (high) | low, medium, high, xhigh (high) |
| Output per foreground hop, streaming / non-streaming | 65,536 / 32,768 | 65,536 / 65,536 | 65,536 / 65,536 |
| Standard paid price per 1M tokens, input / output (thinking billed as output) | $4.00 / $20.00 | $3.00 / $15.00 | $1.50 / $7.50 |
| Context caching (implicit only); Batch input / output | $0.20; $2.00 / $10.00 | $0.15; $1.50 / $7.50 | $0.075; $0.75 / $3.75 |
| Free tier | No | No | Yes; free-tier data is used to improve products |
| Knowledge cutoff (model card) | March 2026 | March 2026 | March 2026 |

`high` is Carbon's maximum reasoning depth. `minimal` is not supported on any Gemini 4 model. According to the thinking docs, `xhigh` "increases latency and token use and can cause overthinking or exhaust `max_output_tokens` on simpler prompts such as text or JSON extraction". Input, thinking and output share one window of 1,048,576 tokens. `max_output_tokens` is a hard cap that covers thinking. A response that hits the cap ends `incomplete` with truncated or empty output, and the thinking tokens are still billed. Long decode raises output to as much as 1,048,576 tokens with `background=True` or client-side continuation. A background run can last up to 24 hours. Client-side continuation allows 20 minutes per streaming hop and 10 minutes per non-streaming hop. Long decode is not meant for agents that call tools in many short turns, and the model does not follow length targets. The Carbon guide gives an introductory price of $2 / $10 through 30 November. From 12 January 2027, cache writes on Gemini 4 cost 1.25× the base input rate. The server ignores `temperature`, `top_p` and `top_k`. For Neon and Hydrogen, an out-of-range value returns HTTP 400. Hard prompts can take several minutes. The Carbon and Neon pages advise background execution or HTTP timeouts of at least 15 minutes, and the long-decode page gives 15 to 20 minutes per stream. The Carbon and Hydrogen cards note occasional slowness or timeouts and higher token use at higher thinking levels. [Thinking](https://aistudio.google.com/docs/thinking) · [Models](https://aistudio.google.com/docs/models) · [Pricing](https://aistudio.google.com/docs/pricing) · [Long decode](https://aistudio.google.com/docs/long-decode)

## Not measured

- Coordinating seat: the sources do not measure orchestration, delegation, merging of peer reports, or verification of subagent output.
- Executor: there is no standalone rate for destructive actions or scope creep, because both are folded into overreach (Neon p.46). No report says which thinking level the behaviour evaluations used, and none measures latency or tokens per task.
- Supervisor: no report measures judge accuracy, self-preference or collusion. The Argon report says it has not directly validated that a distinct monitor model reduces collusion (Argon p.83).
- Reviewer: the only review evidence is sabotage honeypots, with 0.0% sabotage across 2,000 Code Review runs for Carbon (p.32) and for Hydrogen (p.26). Neon's honeypots were agentic coding only (2,998 runs, Neon p.21). No report gives precision, recall or false-positive rates for defect finding.
- Research agent: factuality is measured closed-book only. No web research or browsing benchmark is reported for the three models.
- All roles: the sources contain no instruction-hierarchy evaluation, no direct user-turn injection rate, no coding-agent injection result with the chain of thought hidden, no description of the API signal for a safety block, and no behaviour measurement outside Google's own and mini-swe-agent harnesses.
