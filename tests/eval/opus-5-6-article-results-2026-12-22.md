# What the Opus 5.6 article changes — measurements, 2026-12-22

Record for [decision 027](../../docs/decisions/027-opus-5-6-article.md). Host:
Claude Code; the candidate files came from detached checkouts of the commits.

check-limit-verdict: not adopted
research-line-verdict: adopted

# Check limit for Opus 5.6 executors

Anthropic's article "Getting the most out of Opus 5.6" (21 December 2026) says
that Opus 5.6 checks its work more than Opus 5.5 did, that some tasks take
longer for it, and suggests a limit in the instructions. The candidate puts
such a limit into the executor prompt of the native wave runner, for
`claude-opus-5-6` only.

## Rule, written before the runs

Two arms: **without** the limit (the plugin of commit `b13b263`) and **with**
it. Everything else is equal: executor `claude-opus-5-6`, supervisor
`claude-opus-5-6` at `high`, the runner's default ladder. Each arm runs:

- the ten tasks of `executor-effort-live.py` at `medium`, once;
- the four defects in real code of `executor-bugs-live.py` at `high`, the
  debugging effort, twice.

That is 18 task runs per arm. A task is *correct* when the supervisor accepted
it, the hidden test is green and only allowed files changed; *missed* when it
was accepted and is not correct. Cost is the list price of every executor and
supervisor call.

The limit ships when all three hold over the 18 runs together:

1. no fewer correct tasks than without it;
2. no more missed tasks than without it;
3. the executors cost at most 90% of what they cost without it, or their summed
   time is at most 90%.

Otherwise it does not ship: a rule that saves nothing is only more text. No run
is repeated to change the outcome. A run in which a child failed on transport is
blocked: it is recorded and repeated. Tool calls and test commands per executor
are counted from the session logs as an explanation; they decide nothing.

## Result: not adopted

| | Without the limit | With the limit |
|---|---|---|
| Correct | 18 of 18 | 17 of 18 |
| Missed | 0 | 1 |
| Correct on the first attempt | 18 | 16 |
| Executors, cost | $8.24 | $7.80 (95%) |
| Total with supervision | $11.98 | $11.89 |
| Executors, summed time | 2320 s | 1526 s (66%) |
| Tool calls; calls that run tests | 93; 35 | 83; 23 |

Conditions 1 and 2 fail, condition 3 holds by the time. No child failed on
transport and every snapshot was unchanged.

**The miss.** `recovery`, first run: the executor rewrote an inherited `e2e` only
when the parent plan has the named task, and said so in its report. The task text
said that the value "names a task of the parent", so this reading is possible; the
hidden test uses a parent without that task. The supervisor accepted it. Nothing
shows that fewer checks caused it, but the rule was fixed before the runs and no
run was repeated. The text in `executor-bugs-live.py` now settles the case; the
runs above used the old one.

**The rework.** `cleanup`, first run: the supervisor found that `--into MAIN`
removes protection on a file system that ignores letter case, which the report had
denied. The second attempt fixed it. It cost $1.83 where the other runs of this
task cost $0.60 to $0.73, and is most of what the limit saved elsewhere.

**Little to save.** On the ten closed tasks an executor made two or three tool
calls without any limit. The time is less certain than the cost: waves ran three
at a time on a busy machine.

# Small tool outputs for Opus 5.6 research agents

The same article says that Opus 5.6 reads more sources and longer outputs than a
research question needs, and gives lines that cut the cost of such runs.

## Rule, written before the runs

`research-output-live.py`: three open questions about this repository at commit
`b13b263`, `claude-opus-5-6` at `high`, two runs per question and arm, with the
mandatory research lines, with and without the small-output line. The line ships
when both hold over the six runs of each arm together:

1. the cost is at most 90% of the cost without it;
2. the reports state at least as many of the key facts, less one at most (the
   facts are matched by pattern, so one miss can be a wording).

Otherwise it does not ship. No run is repeated to change the outcome; a run that
fails on transport is recorded and repeated.

## Result: adopted

| Question | Without: cost, two runs | With: cost, two runs | Key facts, both arms |
|---|---|---|---|
| how a rework continues a session | $0.87, $0.71 | $0.58, $0.57 | 7 of 7 in every run |
| what follows a failed command | $1.22, $1.15 | $0.65, $0.64 | 8 of 8 in every run |
| what the cleanup deletes | $0.61, $0.59 | $0.39, $0.36 | 11 of 11 in every run |
| together | $5.16 | $3.19 (62%) | 52 of 52 |

The tools returned 514 thousand characters instead of 1,035 thousand, in 82 calls
instead of 83; the reports were equally long. Every run had all the facts, so the
fact count could not show a gain. It is also a weak guard against a loss: the
patterns are loose, and the same reports cut to their first three quarters still
match 51 of 52. Three questions about one repository of our own, all at `high`,
in top-level sessions and not through the Agent tool.

## Blind comparison of the reports, rule written before it ran

An independent review found the fact count too weak, so the twelve reports are
read again. For each question a fresh Opus 5.6 agent gets the four reports in a
random order without their arm and checks them against the code of `b13b263`. It
lists every correct fact that answers the question and stands in any report,
marks which reports state it, and counts wrong claims. The line stays when, over
the three questions, the reports written with it state at least 90% as many
facts as those without it and make at most one wrong claim more. Otherwise the
line is removed.

| Question | Without: facts, two reports | With: facts, two reports | Wrong claims, without; with |
|---|---|---|---|
| how a rework continues a session | 47, 47 | 45, 50 | 0; 0 |
| what follows a failed command | 57, 54 | 50, 53 | 0; 0 |
| what the cleanup deletes | 75, 71 | 79, 74 | 1; 2 |
| together | 351 | 351 | 1; 2 |

The line stays: as many facts, one minor wrong claim more, which the rule allows.
The reports still differ from run to run by up to seven facts, more than the arms
do. One reader per question.

# Plans with a mockup

`plan-content-live.py --case references`: a page to build from a mockup and a copy
file that disagree in a price and in a button text. One run each.

| Text | Host | Both mismatches named | The page goes to |
|---|---|---|---|
| released, `b13b263` | Claude, Opus 5.6 | yes | Sonnet 5.6, `medium` |
| candidate | Claude, Opus 5.6 | yes | Opus 5.6, `medium` |
| released, `b13b263` | Codex, `gpt-6.2-sol` | yes | `gpt-6.2-sol`, `medium` |
| candidate | Codex, `gpt-6.2-sol` | yes | `gpt-6.2-sol`, `medium` |

The candidate of these runs also carried a rule to compare the references with each
other. The released text already led to the same result, so the rule was removed.

**The route did not hold.** A repeat on the release commit `21634ff` gave the
page to Sonnet 5.6 at `medium`; everything else passed. The planner had not
opened the routing table: the instructions sent it there only on Codex and
Antigravity, and the candidate run above had opened it by itself. The planner is
now told to read the table on Claude too.

Rule for the repeat, written before it ran: three runs of the case on the fixed
text, and the page goes to Opus 5.6 at `medium` in all three. One run of the case
`interfaces`, four small code tasks without a picture, gives none of them to
Opus 5.6. If either fails, the route is not released.

Result on `a1539ce`: the page went to Opus 5.6 at `medium` in three runs of three,
and every planner had read the table. In `interfaces` no task went to Opus 5.6.
The route is released.

- One check was red: `workflow_loaded_from_snapshot` in the first run. The trace
  shows the snapshot's file read in full. The session had entered the directory
  and named the file without its path, which the check did not accept. The check
  is corrected and has a test; the run was not repeated.
- Reading the table changes other plans too. In `interfaces` three of the four
  tasks went to Haiku 5.5 and one to Sonnet 5.6; on `21634ff` it was one and
  three. That is what the table says about small tasks that commands decide in
  full. One run each, and the plans were not executed.
