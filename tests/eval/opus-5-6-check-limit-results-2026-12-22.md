# Check limit for Opus 5.6 executors — 2026-12-22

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
