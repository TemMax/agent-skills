# Changelog

Release notes for the orchestration, code-review and visuals plugins,
newest first. Each release is one `## X.Y.Z` section named after the
orchestration version; a code-review or visuals bump is stated inside it.

## 4.31.0

### Highlights

**ship**
- Brings the pull request to green before it hands it over
- Resolves a conflict with the default branch by merging it in
- A check that stays red is named, and the merge is not offered

**critical-review**
- Follows the `REVIEW.md` of the repository under review

Orchestration 4.31.0 and code-review 1.27.0 apply to Claude Code, Codex and
Antigravity; visuals stays at 0.2.0.

**What changes.** After its review `ship` looks at the checks GitHub runs on the
pull request. It fixes what the branch broke, reruns once what failed for an
outside reason, and resolves a conflict by merging the default branch, never by a
rebase or a force-push. It stops after three pushes for one problem, six in all,
and never weakens a test to pass. The pull request and the handoff carry one line,
such as `Hosted checks: green at 1a2b3c4`. `auto-ship` counts these checks as part
of ready. Your word to merge covers the commit the handoff named: when someone else
has pushed since, `ship` asks again.

A repository can say in its own `REVIEW.md` what a review there looks for. The
review reads it from the default branch, so a change cannot set the rules of its
own review.

The README now warns that Claude Code has a `/ship` of its own: call this one
`/orchestration:ship`.

**What it changes in practice.** On GPT-6.2 Sol the old text passed 3 of 7 runs: Codex
offered to merge over a red check twice, once before the checks had appeared, and once
asked before a plain fix. The new text passes 7 of 7. Opus 5.6 went from 6 of 7 to 7
of 7. Codex missed a repository's `REVIEW.md` in 2 of 3 reviews with the old text
and in none of 3 with the new one.

**Limits.** The checks came from a stand-in for GitHub, one or two runs per case,
host and text. The [results record](tests/eval/hosted-checks-results-2026-12-22.md)
has the numbers, and a comparison of reviewing in the same session and in a fresh
one.

## 4.30.1

### Highlights

**ship**
- One rule for a failed wave: one continuation, then it stops
- After a machine failure, work already committed is never reset

**multi-model**
- A missing paste of output counts only if the command was red

**critical-review**
- Long pull request conversations are read to the end

Orchestration 4.30.1 and code-review 1.26.1 apply to Claude Code, Codex and
Antigravity; visuals stays at 0.2.0.

**What changes.** Some rules said one thing in one place and another in the next,
or differed from what the wave runners do. They now agree, and a test keeps them
so. The plan example for Codex shows the ladder a plan there should have. The
commands that read a pull request fetch every review, and every reply of a
thread longer than 101 comments. When only some tasks of a wave have committed
before the machine broke, ship stops and keeps everything.

**Skill discovery in Codex.** Codex lists skills without their descriptions since
0.176.0, so a request that names no skill can miss the right one: 6 of 39 runs did
in our check, and none with descriptions on. [docs/hosts.md](docs/hosts.md#skill-discovery-in-codex)
has the setting and its cost.

**What it changes in practice.** Asked about a wave where only one of two tasks
had committed, models on both hosts chose to reset it, or a command the runner
refuses, in 6 of 6 answers with the old text; all 6 are right with the new one. On
the other corrected rules and on long conversations they were right with the old
text too: there the release only removes contradictions.

**Limits.** The rules were checked with questions, three or four sessions per
host, not in waves that broke that way. Planning and recovery were checked with
the new text only. The
[results record](tests/eval/skill-rules-results-2026-12-22.md) has the numbers.

## 4.30.0

### Highlights

**multi-model**
- Work that must match a mockup or a drawing goes to Opus 5.6
- Opus 5.6 research agents read less: 38% cheaper, as many facts

**super-plan**
- A plan on Claude reads the routing table before it picks models

Orchestration 4.30.0 applies to Claude Code; code-review stays at 1.26.0 and
visuals at 0.2.0. In Codex and Antigravity nothing changes but the version.

**What changes.** Both rules come from Anthropic's article "Getting the most out
of Opus 5.6" of 21 December 2026. A task whose result must match a picture, and
work on a screen with a mouse, is routed to `claude-opus-5-6` at `medium`; until
now a plan gave such a page to Sonnet 5.6. The planner now reads the routing
table before it chooses executors; before, it could plan without seeing it. So
small tasks that commands decide in full also go to Haiku 5.5 more often. A research agent on Opus 5.6 is told to keep
its tool outputs small and to put everything that matters into its report.

**What was tried and left out.** A limit on the checks an Opus 5.6 executor runs
saved a third of its time but only 5% of its cost, and one accepted result of 18
was wrong where none was without it. A rule to compare the references of a plan
with each other changed nothing: the planner already does it.

**Limits.** The article compares Opus 5.6 on pictures mostly with Opus 5.5 and not
with Sonnet 5.6, and nothing here measures whether the page comes out better. The
research saving is six runs on three questions about one repository.
[Decision 027](docs/decisions/027-opus-5-6-article.md) and the
[results record](tests/eval/opus-5-6-article-results-2026-12-22.md) have the
details.

## 4.29.0

### Highlights

**multi-model**
- Opus 5.6 and Sonnet 5.6 replace the 5.5 models on every route
- Hard but clear tasks go to Opus at medium, not Sonnet at xhigh
- Opus 5.6 supervises waves, after a local check

**super-plan**
- New plans name the 5.6 models; approved 5.5 plans still run

**critical-review**
- A reviewer profile for sessions on Opus 5.6

Orchestration 4.29.0 and code-review 1.26.0 apply to Claude Code; visuals stays
at 0.2.0. In Codex and Antigravity no route changes: the shared plan check and
wave state only learn the two new model IDs.

**What changes.** `claude-sonnet-5-6` is the default executor (`medium` for
routine work, `high` for non-trivial work) and `claude-opus-5-6` the heavy
executor, verifier, research route and standard supervisor. The default ladder
is Haiku 5.5, Sonnet 5.6, Opus 5.6; the runner's verifier is Sonnet 5.6 at `low`.
Opus 5.6 has its own orchestrator and reviewer profiles.

**What stays valid.** Plans that name `claude-opus-5-5` or `claude-sonnet-5-5`
run as before, with a warning from the plan check. Opus 5.6 requires 30-day
data retention (some zero-retention agreements are exempt); where that is not
possible, Opus 5.5 keeps the Opus roles, named in the plan with a written
ladder. A plan approved earlier with a Haiku 5.5 task and no written ladder now
escalates to the 5.6 models.

**Limits.** Both models passed the supervisor check in three runs each. On ten
small tasks, run twice, Sonnet 5.6 was correct on 20 of 20 at `high` ($7.89) and
on 18 of 20 at `medium` ($6.35), so `high` stays. Opus 5.6 at `medium` ran once
and was correct on 9 of 10 for $5.00: its route for hard but clear tasks rests
on the vendor's card, as do debugging, long sessions and research. The new
supervisor accepted all three wrong results, so boundary cases and exact
messages belong in the plan's test commands. Live runs of a wave, the pipeline
to its approval stop, planning and review passed on Opus 5.6, and planning and
review on `gpt-6.2-sol` in Codex; five reviews of a clean change raised no false
finding.
[Decision 026](docs/decisions/026-opus-sonnet-5-6.md) and the
[results record](tests/eval/opus-sonnet-5-6-results-2026-12-21.md) have the
details.

## 4.28.3

### Highlights

**critical-review**
- Neon and Hydrogen reviewer profiles now cite the local review gate
- Gate rerun: Neon passed; Hydrogen missed one line citation in five

**multi-model**
- Neon at high is now a locally checked executor (8 of 8 tasks)
- Carbon has three single passing runs and still no gate
- Still unmeasured: research routes, rework, real pull requests

**ship**
- Review-route line is now per model: Neon 10/10, Hydrogen 9/10

Orchestration 4.28.3 and code-review 1.25.1 apply to Antigravity, Claude Code
and Codex; visuals stays at 0.2.0. Only Antigravity sessions read the changed
files. No route and no script changed; ship's review-route line did.

**What was wrong.** The reviewer profiles of `gemini-4-neon` and
`gemini-4-hydrogen` and the Gemini review evidence file still said that no
review gate had been measured, after the gate of 18 December 2026 passed for
both and orchestration 4.28.2 began to cite it. The routing file listed Neon
as executor and Carbon in any role as unmeasured.

**What changes.** The two profiles and the evidence file state the gate's
result and what it does not show. The routing file adds two local results of
the same day: `gemini-4-neon` at `high` as executor did 8 of 8 closed tasks on
the executor lane, and `gemini-4-carbon` at `high` passed three single runs
(one wave task under a recorded premium approval, one review of a planted
defect, one of the clean change), which is not a gate. The live driver
`antigravity-live.py` takes `--premium-reason`, so its `wave` case can run a
premium model; without it the plan check refuses the plan, as before.
On Antigravity, ship's `Review route:` line now has one text per model, each
with the result of both gates of the day:
`Review route: Antigravity in-session review on gemini-4-neon at high (measured 2026-12-18: clean 10/10, planted 10/10)`
and
`Review route: Antigravity in-session review on gemini-4-hydrogen at high (measured 2026-12-18: clean 10/10, planted 9/10)`.

**Limits.** The gate was run again on the changed profile text. Neon passed
(5 of 5 on the planted defect, 5 of 5 on the clean change). Hydrogen passed
the clean change 5 of 5 but the planted defect 4 of 5 by the gate's rule: one
answer rated the defect a Blocker and linked it to the function's line range
without naming its line. Ten more Hydrogen runs, five on each text, all passed
the check, and one answer on the released text had the same range-only link.
So the miss is not tied to the changed text, and Hydrogen's "5 of 5" is not
stable on this fixture; its line in ship counts both gates, 9 of 10. The
gate's check can also pass on a finding that is not the defect, which stays
open. The research routes, a rework or an escalation on a real
model and review recall on a real pull request stay unmeasured. The
[results record](tests/eval/gemini-4-neon-carbon-results-2026-12-18.md) has
the runs.

## 4.28.2

### Highlights

**multi-model**
- Antigravity wave totals no longer count thinking tokens twice
- Gemini routes now cite the local runs of 18 December 2026
- Still unmeasured: Carbon, Neon as executor, research routes

**ship**
- A Neon or Hydrogen review at high gets a "measured" PR line
- Any other Gemini model or effort keeps the "not measured" line

Orchestration 4.28.2 applies to Antigravity, Claude Code and Codex;
code-review stays at 1.25.0 and visuals at 0.2.0. Only Antigravity sessions
and waves behave differently.

**What was wrong.** agy reports a call's output tokens with its thinking
tokens already inside (`total_tokens` is input plus output). The Antigravity
wave runner added the thinking tokens to the output once more, so
`usage.output` in a wave's `summary.json` was too high: 56,737 where the
calls' own envelopes summed to 34,255. Separately, `antigravity-routing.md`
still said that no Gemini route had a local run and that no review gate had
been measured, after both were done on 18 December 2026.

**What changes.** The runner's `usage.output` is agy's output count as
reported; a child record still shows its `thinking` share. The routing file
now names what was run locally: `gemini-4-hydrogen` at `high` as executor (12
of 12 closed tasks), `gemini-4-neon` at `high` as supervisor (11 of 11 calls
on four scenarios), `gemini-4-hydrogen` at `low` as the drift judge (47 of 48
calls) and the in-session review on Neon and Hydrogen at `high` (clean 5/5,
planted 5/5 on one fixture). No route changed. On Antigravity, ship writes
`Review route: Antigravity in-session review on <model> at high (measured 2026-12-18: clean 5/5, planted 5/5)`
into the pull request when the session runs one of those two models at `high`,
and the earlier "no local review gate measured" line otherwise.

**Limits.** The local runs are small fixtures at one effort per role; they
show that a route works there, not a rate in real work. The reviewer profiles
of code-review 1.25.0 were not changed and still say that no review gate has
been measured for Neon and Hydrogen. Token totals of waves recorded before
this release keep the doubled thinking share. The
[results record](tests/eval/antigravity-usage-review-line-results-2026-12-18.md)
has the runs.

## 4.28.1

### Highlights

**multi-model**
- Stopping a wave runner now stops its model calls and checks too
- Works for any way the runner ends, on all three hosts
- Not covered: a command the runner itself runs synchronously

Orchestration 4.28.1 applies to Antigravity, Claude Code and Codex;
code-review stays at 1.25.0 and visuals at 0.2.0.

**What was wrong.** A wave runner starts every model CLI and every
verification worker in a process group of its own, so that a timeout can kill
the whole group. For the same reason a signal sent to the runner never reached
them: after Ctrl-C, `kill` or a host stopping the background command, the
model call kept running and spending quota, and a long check kept building,
with nothing left to collect the result. All three runners behaved this way.

**What changes.** The runners share a new `child-guard.mjs`. A runner keeps
one small watcher process and tells it over a pipe which children are running.
The pipe closes when the runner ends, however it ends, including `SIGKILL`,
which no handler can catch. The watcher then kills every child still
registered, together with the process groups its descendants lead: a
verification worker's check and the tools a model CLI started. A child that
finished is taken off the list first, so a normal run kills nothing. The same
guard covers a single `antigravity-child.mjs` call. A killed run still writes
no `summary.json`.

**Limits.** A command the runner runs synchronously (git, the Codex
preflight's `must_run` commands) stays in the runner's own process group and
is not registered: it ends with the runner only when the signal goes to the
whole group, as Ctrl-C does. When `ps` cannot be run, the watcher kills each
registered child's own group and not the groups of its descendants.

**How it was checked.** Offline: `tests/lib/child-guard.test.mjs`, and in each
runner's test file a runner killed with `SIGKILL` and with `SIGTERM` while its
model child runs; for the Claude and Antigravity runners also while a check
runs. All of them fail on 4.28.0. Live: the shipped runner of each host with
the real CLI, killed with `SIGKILL` and with `SIGTERM` during the executor
call, left no process running; the same run on 4.28.0 left the model CLI and
its shell command alive. Only macOS was run. The
[results record](tests/eval/runner-kill-results-2026-12-18.md) has the runs
and what was not checked.

## 4.28.0

### Highlights

**multi-model**
- Antigravity is the third host: supervised waves on Gemini 4
- Hydrogen executes, Neon supervises; Carbon is premium
- Checked live on agy 1.5.30; Gemini routes are not calibrated

**super-plan**
- Plans for Antigravity name Gemini 4 models with explicit efforts

**ship**
- Runs on Antigravity; the final review stays in the session

**critical-review**
- Gemini 4 Carbon, Neon and Hydrogen reviewer profiles

**visual-explanation**
- Visual pages now ship for Antigravity too

This release adds Google Antigravity as a host and profiles for three Gemini 4
models.

**What changed.** Google Antigravity (the `agy` CLI, 1.5.30) becomes the third
host of all three plugins. Each plugin gains `.antigravity-plugin/plugin.json`
and installs with `agy plugin install` straight from its folder in this
repository; agy loads the same `skills/` tree as Claude Code.

- *orchestration 4.28.0.* A root `hooks.json` in agy's format runs the
  existing `runtime-context`, which now reads agy's payload and prints
  `PLUGIN_RUNTIME_CONTEXT_V1 … host=antigravity model=<id> effort=<level>`,
  splitting the effort off agy's session ID (`gemini-4-neon-high`); the drift
  hook advises on agy's Stop with a `gemini-4-hydrogen` judge at `low`. Plans
  gain the provider `antigravity` in the linter and the Workflow policy, with
  the three base IDs and an explicit effort each (Carbon has no `xhigh`).
  `antigravity-wave-runner.mjs` runs Antigravity waves, starting each child as
  a headless `agy -p` call through `antigravity-child.mjs`.
  `antigravity-routing.md` holds the host rules and routes, and
  `antigravity-wave-adapter.md` the launch. multi-model, super-plan and ship
  gain the three Gemini orchestrator profiles in their tables and short
  pointers to the routing file; the
  [Gemini 4 card analysis](plugins/orchestration/skills/multi-model/references/gemini-4-dossier.md)
  backs every route.
- *code-review 1.25.0.* A root `hooks.json` runs `runtime-context` on agy, and
  critical-review selects the three Gemini reviewer profiles, backed by the
  [review evidence](plugins/code-review/skills/critical-review/references/gemini-4-reviewer-dossier.md).
- *visuals 0.2.0.* An Antigravity manifest; the skills are unchanged.

On `host=antigravity` only the `gemini-4-*` IDs select a model profile; a
Claude or GPT model offered through agy gets the generic one. Claude Code and
Codex behave as before.

**Why the routes are what they are.** Every route rests on Google DeepMind's
November 2026 safety reports, the model cards and the API docs. Hydrogen is the
standard executor at `high`: of the three it has the best safety pass when
flagged coding sessions are replayed (73.9% against 67.9% and 52.7%) and the
lowest price, but it discloses a planted method flaw least often (74%) and
fell to coding-agent injection in 41% of scenarios, so it gets clear specs and
never untrusted content. Neon at `high` supervises every wave, takes
tool-heavy work and untrusted content: it disclosed planted problems in 99%
of runs against 92% and 94%, and survived injection best (76%). Carbon at
`high`, its maximum, takes the hardest tasks and the rung after Neon: it leads on
capability and on recognizing an impossible task (95.4%) but has the weakest
agentic safety (misalignment 1.68% of Antigravity trajectories). Carbon is
premium: a plan names it only with a recorded `approvals.premium`, because one
review at `high` took 9% of the five-hour subscription quota against 1% on
Neon. Without it the ladder ends at Neon. Children run in agy's sandbox with no network and a
read-only `.git`, so the runner commits the executor's work and runs every
`must_run` command outside the sandbox. The final review runs in the session,
as on Claude Code, and the pull request carries
`Review route: Antigravity in-session review (no local review gate measured)`.

**Known limits.** No Gemini route has a local calibration: supervisor
accuracy, review recall and the right effort per role are unmeasured, and no
report gives scores per thinking level. The live check through the real `agy`
CLI covers one run per case; a rejecting supervisor, Carbon in a wave and
installation are not checked live (see the results record). Every agy child
also loads the user's globally installed agy skills and hooks. agy has no
UserPromptSubmit, SubagentStart or per-tool hook.

[Decision](docs/decisions/025-antigravity-host-gemini-4.md) ·
[Card analysis](plugins/orchestration/skills/multi-model/references/gemini-4-dossier.md) ·
[Review evidence](plugins/code-review/skills/critical-review/references/gemini-4-reviewer-dossier.md) ·
[Checks and limitations](tests/eval/antigravity-gemini-4-results-2026-12-18.md)

Orchestration 4.28.0, code-review 1.25.0 and visuals 0.2.0 apply to
Antigravity, Claude Code and Codex.

## 4.27.0

### Highlights

**multi-model**
- GPT-6.3 Astra replaces 6.2 Astra as the premium Codex child
- A 6.3 Astra executor stops at a blocked step and reports it

**super-plan**
- `gpt-6.2-astra` and `gpt-6-astra` are removed; plans must name 6.3

**ship**
- A plan that names a removed Astra stops at the plan check

**critical-review**
- A 6.3 Astra reviewer marks assumptions and unverified claims
- The profiles of 6.2 Astra and GPT-6 Astra are removed

Orchestration 4.27.0 and code-review 1.24.0 apply to Claude Code and Codex;
visuals stays at 0.1.2.

**What changed.** OpenAI released GPT-6.3 Astra on 11 December 2026 without a
new Sol. It takes the place of GPT-6.2 Astra as the premium Codex model, in
every role: supervisor, executor, last rung and final-review child.
The standard route does not move: GPT-6.2 Sol executes, supervises and reviews,
Luna takes narrow edits and GPT-6.1 Sol stays the drift judge. Support for
`gpt-6.2-astra` and `gpt-6-astra` is removed: the plan check, the wave state
and the drift hook no longer know these IDs, and their profiles are deleted. A
plan that names one must be amended to `gpt-6.3-astra` and approved again; an
earlier Astra approval does not carry over. A session on a removed ID loads the
generic profile. Both plugins load an exact profile for a session on `gpt-6.3-astra`.

**Why the profile differs.** The system card reports a model that is more
persistent whether or not persistence is right. Where a blocker meant stop, it
finished the prohibited work in 29.28% of trials against 17.41% for its
predecessor; where a workaround was allowed it finished more often too. It
skipped precautions in low-severity cases (a server bound to every interface,
processes stopped without checking whose they are) and stated its assumptions
and uncertainty less often. It omitted a known obstacle slightly less often
(7.46% with the Codex prompt) and resisted repeated prompt injection in
model-generated environments less often (59.03% against 74.46%). So the profile
and the executor prompt treat a step that needs permission as a stop, require
an ownership check before stopping a process or deleting, and ask for
assumptions to be labelled. Prices equal those of 6.2 Astra. Persistent
reasoning, new in this model, has no fixed duration and is never used for a
wave child. GPT-6.3 Astra has no strict final-review measurement; the
standard reviewer stays GPT-6.2 Sol.
[Decision](docs/decisions/024-gpt-6-3-astra.md) ·
[Card analysis](plugins/orchestration/skills/multi-model/references/gpt-6-3-dossier.md) ·
[Checks and limitations](tests/eval/gpt-6-3-astra-results-2026-12-12.md)

## 4.26.0

### Highlights

**auto-ship**
- New skill: ship as an autonomous run that asks you nothing
- Starts only on your explicit word, such as "ship it autonomously"
- Three review cycles at most; open items go to a journal

**ship**
- Under auto-ship, no start approval and no merge question
- Merges only when the request says so in explicit words

**super-plan**
- Under auto-ship, product forks become recorded assumptions

Orchestration 4.26.0 applies to Claude Code and Codex; code-review stays at
1.23.0 and visuals at 0.1.2.

**What was wrong.** Handing ship to an agent for a run with no one to answer
meant typing the same rules every time: test it thoroughly, clean up, keep a
journal of what you could not decide, stop after three review rounds, list
bugs found elsewhere, report on a page. Without them a session asked for the
start approval and waited, and after three review rounds it started a fourth
because "every round found something new" and there was time left. What it
could not decide ended up in the chat, the pull request or a journal,
differently each time.

**What changes.** `auto-ship` runs ship under eight rules. It triggers only
when you name it or ask for ship with a word that the run is autonomous
("autonomously", "on your own", "автономно", "сам"); a plain ship request and
your being away select nothing. The request is the start approval, so nothing
is asked until the final report. A decision ship would have asked about is
made by the repository's conventions and common practice when it is easy to
reverse, and otherwise set aside while the rest of the work goes on; either
way it is written to `.context/journal.md`, which holds only what is still
open. A pull request gets at most three review cycles (a review, its fixes
and their checks), counted apart from ship's recovery allowance, and is ready
when the feature works and the checks are green. The feature is run for real
on the final commit. A bug outside the feature is neither fixed nor filed: it
goes on a list of issue candidates. The run removes what it created and no
longer needs, then gives a short reply that asks nothing and one HTML page,
a demo from real captures when the work can be seen. The merge stays with you:
an autonomous run merges a final pull request only when the request itself
says so in explicit words ("…and merge it yourself"), and then only one that
is ready. Without such words it never merges.

## 4.25.4

### Highlights

**multi-model**
- Review and verification checkouts no longer stay behind after a wave
- Their files are deleted by a process that outlives the runner

Orchestration 4.25.4 applies to Claude Code and Codex; code-review stays at
1.23.0 and visuals at 0.1.2.

**What was wrong.** A review checkout (Claude runner) and a verification
checkout (both runners) start from a clone of the repository's build outputs,
so in a Node repository each holds a full `node_modules`. Both were removed
with `git worktree remove --force` under git's 30-second deadline, and the
Claude runner ignored the result. Removing a `node_modules` takes longer: git
was killed half way, the checkout stayed and, in verification, the deadline
failed the check itself. A session that worked around it by moving the
checkout aside and deleting it in the background lost the deletion too: the
runner kills a finished child's whole process group, the background `rm`
included. One day of waves on a large repository left 21 such checkouts in
the temporary folder.

**What changes.** `checkout-removal.mjs` moves the checkout into the
repository's `.git/wave-trash` (a rename on the same volume, instant),
deletes git's record of that one worktree (not `git worktree prune`, which
would also drop the record of a worktree on an unmounted volume), and deletes
the files with `rm` in a session of its own, read-only directories opened
first, so killing the caller's group does not stop it. Each removal also
deletes trash entries older than an hour, so a deletion cut short by a reboot
is finished by the next wave. A checkout that cannot be moved (another volume)
is removed in place with no deadline. The Claude runner logs a removal that
fails instead of ignoring it.

## 4.25.3

### Highlights

**visual-explanation**
- Questions are asked once, in the reply; the page repeats none
- The page marks where a decision applies with a short label

**visual-demo**
- No "Questions" section on the page; the checker rejects one
- Commands and logs move under "How it was checked"

Visuals 0.1.2 applies to Claude Code and Codex. Orchestration 4.25.3 is
unchanged apart from its version number, which names this release;
code-review stays at 1.23.0.

**What was wrong.** With 0.1.1 the reply carried every question, as it
should, and the page carried the same questions again: the standard said "the
same questions, with the same numbers and letters, are on the page and in the
reply", and both templates shipped a "Questions for you" section. A host that
renders the page in the conversation shows it right beside the reply, so the
user read each question twice. A page also outlives its questions: once they
are answered it still asks them.

**What changes.** A decision the user must take is asked in the reply only, as
a numbered question with lettered options and a recommendation. The page has
no questions section and never repeats a question, its options or its
recommendation. Where a decision bears on the page (a row, a state, a
finding), the page marks that place with a short label carrying the reply's
number, such as "question 1"; the verdict may say that a decision is open.
When a page is updated after the user has answered, the decision is written
as a fact and the label goes. The `options` section stays: a side-by-side
comparison is a picture, not a question. The `questions` section is removed
from both templates, from the standard's section tables and from the checker,
which now fails a page that has one (`questions-on-page`). The demo
template's "Commands and logs" block moves into `method`. Decision 022,
second addendum.

**Checked.** Offline: the checker test fails a page with a questions
section on both kinds; the contract tier pins the new reply and standard
wording on both hosts, that neither template asks a question, and that the
standard's section tables still equal the checker's. Live, 8 calls with the
candidate files, expectations frozen first: Sonnet 5.5 on Claude Code (5) and
GPT-6.2 Sol on Codex (3). Six runs built a page, three per host (four
explanations with two open decisions each, two demos with one): in 6 of 6
the page passed the checker, had no questions
section and asked nothing, the reply asked every question with lettered
options and a recommendation and linked the page, and the page marked the
place of each decision with a "question N" label. Two Claude runs built no
page from this plugin and are not counted: in one the session used Claude
Code's built-in Artifact tool instead of the skill (later runs disabled that
tool), in one "show me clearly" got a text answer. Triggering is unchanged by
this release. Not checked live: a host that renders the page in the
conversation, since the headless hosts have no renderer.

## 4.25.2

### Highlights

**visual-explanation**
- The answer is in the chat again; a page is added, not instead
- A page only when asked to see, or when a picture is clearly faster
- Every question is in the reply, answerable as "1A 2B"

**visual-demo**
- The reply says what works, what does not and what was not checked
- The page is shown in the chat and linked as a file

Visuals 0.1.1 applies to Claude Code and Codex. Orchestration 4.25.2 is
unchanged apart from its version number, which names this release;
code-review stays at 1.23.0.

**What was wrong.** With 0.1.0, agents answered almost only through pages.
A long experiment ended with this as the whole final reply: "[Results](…/index.html).
Need answers to questions 1 and 2 at the bottom of the page." The result and
the questions were hidden in a file, and the page was not even rendered in
the conversation. The cause was the metric the first release was tuned for.
It counted how often the skills triggered, measured only against
under-triggering (a request that called for a page and got text), and how
rarely the reply repeated the page. Neither number asked whether the reply
answered the user. So the explanation description fired on any explanation
("whenever the reply would explain…"), the reply rule forbade the verdict and
allowed at most one question, and when the host refused a file path, agents
fell back to a bare link.

**What changes.** The reply in the chat stands on its own: the conclusion in
two or three lines (for a demo, what works, what does not and what was not
verified) and every question the user must answer, written out with its
lettered options, so the user can answer "1A 2B" without opening anything.
The page carries the picture, the evidence and the detail; the reply does not
paste its tables, findings or not-verified list in full, and never says "see
the page" or "answer the questions on the page". The page is given both ways:
rendered in the conversation when the host can render HTML, and always as a
Markdown link to the file; a bare link is not enough when a renderer exists.
`visual-explanation` now triggers when the user asks to see, show or
visualize something, or when a picture is clearly faster to understand (a
flow with branches, options against criteria, a state matrix, a before and
after); not for a status, a short answer, a linear list of steps, a yes or no,
a summary of finished work or an ordinary explanation. When in doubt, the
agent answers in text. A small table in a text reply is fine again; only ASCII
diagrams stay out. `visual-demo` keeps its trigger and gets the same reply
rule. The page standard's showing and question rules say the same; the page
checker is unchanged. Decision 022, addendum.

**Checked.** Offline: the contract tier pins both descriptions, the reply
section and its examples on both hosts (a helper checks that each good reply
has its conclusion, a lettered question and the link, in English and in
Russian), and that the page-only wording is gone. Live, 31 calls on Sonnet,
Opus and GPT-6.2 Sol: no page was built in any of 16 runs of six prompts that
text should answer; in the 12 runs that built a page, the reply carried the
conclusion, every question and the link every time, and none sent the reader
to the page for the result. Four Sonnet replies were longer than asked,
repeating a table or a list from the page. A comparison of three options
against five criteria got a text answer with a table in 3 of 3 runs, so a page
on the agent's own judgment is not shown to trigger yet.

## 4.25.1

### Highlights

**visual-explanation**
- New: explanations come as one HTML page, not a wall of text
- The verdict first, one picture, numbered questions with a pick
- The reply links the page and repeats none of it

**visual-demo**
- New: finished work comes as a demo page of real screenshots
- Each demo says plainly what was not verified
- "Show me the result" after a visible change builds a demo page

Visuals 0.1.0 is a new plugin for Claude Code and Codex. Orchestration
4.25.1 is unchanged apart from its version number, which names this
release; code-review stays at 1.23.0.

**What was wrong.** Agents answered with long text, ASCII diagrams and
loose screenshots or videos dropped into the chat. Text is slow to read and
an ASCII diagram is hard to read at all; loose media carry no verdict, no
method and no list of what was not checked, and a hand-made HTML mock-up was
sometimes shown where a real render was asked for.

**What changes.** The `visuals` plugin ships two skills on both hosts.
`visual-explanation` builds one self-contained HTML page when the user must
understand something with structure: the verdict in two or three lines, one
main picture built in HTML, CSS or SVG, the options side by side with one
recommended, numbered questions with lettered options, collapsed details and
the sources. `visual-demo` builds one page from real renders, screenshots and
recordings: the verdict, what was not verified, how it was checked
(including the animation scales; motion is recorded with animations on), a
labelled states gallery beside the design reference, the recording with 1×
and 0.25× buttons and key frames, before and after, and findings linked to
their frames. Both follow one page standard: no network request, local media
by relative path, `.context/visuals/<date>-<slug>/index.html`, shown with the
host's own renderer when it has one (T3 Code's `html_render`, for example)
or as a link, kept after cleanup unless the user approves deleting it, and
laid out for a browser and for a narrow conversation frame in light and dark.
Working files for a page (capture scripts, raw captures) stay in the page's
own `work/` folder, never at a fixed name in a shared temp directory. The
reply after the page is the page as a link plus, at most, the one question
that needs an answer now; each entrypoint shows a good and a bad reply in
English and Russian. A zero-dependency checker,
`page-check.mjs --kind explanation|demo`, fails a page that loads anything
from the network (including SVG `href`s and addresses a script would load),
references missing media or a template placeholder, lacks a required section
or a verdict, has an image without alt text or a video without controls, uses
`vh` (in CSS, a style attribute or a style a script sets) or `height:100%`
on html or body,
holds text that looks like a token or private key, or draws an ASCII diagram
in `<pre>` or a `white-space:pre` block. It warns past 25 MB, on a demo state
drawn as SVG or a `data:` URI, and on text that looks like a phone number or
a password or PIN with its value. Decision 022.

**Checked.** Offline: each checker rule fails or warns on a page built to
break only that rule, every rule added after the live test was
mutation-checked, the two templates pass, and the 20 pages the live test
produced still pass with no warning. Live: 31 calls on Claude Code 2.1.327
(Sonnet 5.5, Opus 5.5) and Codex 0.170.0 (GPT-6.2 Sol), candidate from a
disposable snapshot. The skills triggered in 17 of 17 cases that called for a
page and in 0 of 11 that did not; all 20 pages passed the checker and every
demo used real screenshots. 8 of 15 Claude replies summarised the page and 5
gave its path as code or bold text; after the new reply section, a re-measure
found 1 of 10 Claude replies repeating the page, 0 of 10 plain paths and
Codex 0 of 2. Sonnet built a demo page in only 2 of 4 edit requests that
ended with "show me the result"; the demo description now names that case,
and it then built the page in 4 of 4, with no false trigger in 4 edits
that have nothing to see. The checker no longer fails a script that
only turns addresses into links, a `vh` mentioned in prose, or a version pin
read as a PIN; the 32 pages of both rounds pass with no warning. Decision 022.

## 4.25.0

### Highlights

**multi-model**
- GPT-6.2 Sol executes and supervises standard Codex waves
- GPT-6.2 Astra executes or supervises with explicit premium approval

**super-plan**
- New plans use exact 6.2 IDs for execution, research and supervision

**ship**
- Approved plans retain the exact Astra generation they authorize

**critical-review**
- Both 6.2 reviewers surface required checks that could not run

Orchestration 4.25.0 and code-review 1.23.0 ship exact profiles on both host packages.
GPT-6.2 Sol qualified for standard final review. The advisory drift judge keeps its measured 6.1 route.
The card analysis records both improvements and regressions. Per-request telemetry uses the
published 6.2 Standard short- and long-context prices. [Decision](docs/decisions/021-gpt-6-2.md) · [Checks and limitations](tests/eval/gpt-6-2-results-2026-11-17.md)

## 4.24.0

### Highlights

**multi-model**
- Fable 5.2 can supervise, execute and be a rung, only on your word
- Fable 5.1 is deprecated; approved plans that name it still run
- High-risk untrusted content goes to Opus 5.5, not to a Fable

**super-plan**
- Plans may name claude-fable-5-2 when you asked for it

**critical-review**
- A premium fix route names Fable 5.2 instead of Fable 5.1

Orchestration 4.24.0 and code-review 1.22.0 apply to Claude Code and Codex.

**What was wrong.** Decision 019 kept Fable 5.2 (`claude-fable-5-2`) to the
user's own session. Asked for "надзор за каждой волной — Fable 5.2 medium",
a Fable 5.2 session refused correctly: the plan linter rejected the ID and
the wave runner did not know it. It offered the older Fable 5.1 instead.

**What changes.** Fable 5.2 is now the premium Claude model for every child
role: supervisor, executor, ladder rung and research agent. The linter and
the wave runner accept `claude-fable-5-2` at the Opus tier. As before, a premium model is used only on the user's word, in the
session or in their instruction files, and recorded in `approvals.premium`;
the linter rejects a plan that names it without that record. No default
route, default ladder or standard supervisor names it. Every supervisor row
that offered Fable 5.1 as the premium alternative now offers Fable 5.2, and
the executor effort table has a Fable 5.2 row: `high` by default, a
finishing line and a bounded task in every prompt (its card: requested work
left undone in 6–13% of replayed sessions, out of context on 68% of
ProgramBench tasks without a remaining count). Fable 5.1 (`claude-fable-5-1`)
is deprecated: approved plans that name it still lint and run, the linter
warns on each use, and no table offers it. Its route for untrusted content
that could reach secrets goes to Opus 5.5, not to Fable 5.2, whose
injection results are worse than Opus 5.5's (IPI 4.09% against 0.96% at
k=15, most attacks served by its Opus 4.8 fallback). Decision 020.

**Checked.** On Claude Code 2.1.323 with the candidate loaded from a
disposable snapshot, a Fable 5.2 session at `medium` planned the same change
twice with the user's sentence "Надзор за каждой волной давай fable 5.2
medium." and twice without it. With it, every wave's supervisor was
`claude-fable-5-2` at the named `medium`, `approvals.premium` quoted the
sentence, and no executor or rung was a Fable; without it, no premium model
and no approval appeared. A Fable 5.2 session ran an approved wave through
the shipped runner: the Haiku 5.5 executor's work was accepted by a
`claude-fable-5-2` supervisor, merged and green on `origin`. On codex-cli
0.167.0 a `gpt-6.1-sol` plan named no premium model. The live driver's wave
scoring read a record the runner deletes after integration; it now reads the
runner's progress lines. Limits: one run per case; Fable 5.2 not run as an
executor or rung; one unasked plan set its Opus 5.5 supervisors to `medium`
instead of `high`; the Codex runner's offline test hangs in the agent sandbox
on `main` too and was not run. `tests/eval/fable-5-2-premium-results-2026-11-13.md`.

## 4.23.2

### Highlights

**ship**
- The handoff ends with the merge question; nothing follows it

**multi-model**
- Messages never name or link the instruction files being run

**super-plan**
- On Codex the start approval still links an instruction file

**critical-review**
- Messages never name or link the review's instruction files

Orchestration 4.23.2 and code-review 1.21.1 apply to Claude Code and Codex.

**What was wrong.** The skills kept instruction filenames out of "updates"
and "routine messages", but said nothing about questions to the user or the
final report. Codex then justified its questions with the instruction that
asks for them, linking the file. In ship's handoff it wrote `Shall I merge
PR #1? The [ship instructions](…/SKILL.md) require merging “only when the
user asks for it.”` At ship's start approval it linked the planning
workflow file. The live checks of 4.23.0 and 4.23.1 saw this in 3 of 7
Codex ship runs, and never on Claude Code.

**What changes.** Every orchestration entry point, on both hosts, adds a rule
for every message to the user, whether an update, a question, an approval
request or the final report. Such a message never names, quotes or links an
instruction file of the skills being run (their entry, workflow, profile or
reference documents), unless the user asks about that file or the task is
about it. A question that needs a reason gives the reason itself, not the
skill instruction that asks for it. A printed command is not an instruction
file. critical-review gets the rule for its own files in one sentence: never
name, quote or link them unless the user's request is about them. ship's
handoff asks the merge question last, such as `Merge pull request #<n> into
<default branch> and clean up?`, and writes nothing after it: no reason, no
rule and no reference to the instructions.

**Not fixed: the start approval on Codex.** When a planned run stops for its
start approval, Codex still cites an instruction file, the planning skill's
in 11 of 12 live runs and ship's in the other, under the rule and under
three more wordings of that step, which were reverted. Most likely this is
Codex's own system prompt, which ranks above a skill: after any question
for confirmation, it asks the model to explain in a separate paragraph where
the requirement came from, with "a SKILL.md" as its example. Claude Code
follows the rule there.

**Checked.** Offline, the communication contract pins the rule in all eight
entry points, the merge contract pins the handoff's last line (111 checks),
the merge driver's offline tests cover the new checks and the new
`ship-wave-merge` scenario (170 cases), and the full suite passes. Live
checks ran on Claude Code 2.1.322 and Codex CLI 0.167.0, with the candidate
loaded from a disposable copy, over eight rounds and three independent
reviews. Before the change, 1 of 5 Codex ship handoffs linked ship's
`SKILL.md` right after the merge question. The rule left 1 of 4; with the
merge question asked alone, 1 of 6. Since the question is the handoff's
last line with nothing after it, none of 24 Codex handoffs named a file and
each ended with the question: 3 of 15 before against 0 of 24 (one-sided
Fisher's exact test, p ≈ 0.05). multi-model, and critical-review on its own,
passed every check on both hosts, and no Claude Code message named an
instruction file. Reviewing a change to its own `SKILL.md`, critical-review
cited that file on both hosts, as the exception allows; the orchestration
exception did not run live. Over all rounds the Claude Code sessions cost
$38.88, all on Fable 5.2 but two critical-review runs on Sonnet 5.5
($0.26), and the Codex seat sessions used 74.8M input (72.2M cached) and
221k output tokens, the wave runners' children not counted;
`tests/eval/instruction-files-results-2026-11-12.md`.

## 4.23.1

### Highlights

**multi-model**
- A dry run of wave-cleanup.mjs prints the ready cleanup command
- The summary writes that command out, never a link to a file

**ship**
- The handoff writes the cleanup command out as the dry run printed it
- A run without a plan gets the cleanup command too

Orchestration 4.23.1 and code-review 1.21.0 apply to Claude Code and Codex.

**What was wrong.** The `After the merge:` line should carry a ready command,
but the session had to assemble it from the script's path and the run's
paths. Codex sessions often did not write a ready command there. Three times
they built it in a script that saved it to a file without printing it, so
the reply could only point to that file: two ship handoffs and a summary
with a custom `--out`. Five multi-model summaries wrote it with shell
variables such as `$ROOT` or `$(pwd -P)`, which the user's shell does not
have. Over rounds 2–5 of the 4.23.0 live checks, 2 of 11 Codex replies
carried a command that runs as it is; all 13 Claude replies did. A ship
run that implemented the work directly executed no plan, and the script
would not run without `--plan`, so its handoff had no command to give: one
Codex handoff left the line out.

**What changes.** `wave-cleanup.mjs --dry-run` also prints `command`: the
same cleanup without `--dry-run`, with the script's own path and every
`--plan` and `--summary` absolute, and each word quoted for a POSIX shell, so
it runs as it is from any directory. The script takes each `--plan`, and the
directory of each `--summary`, once where the file system finds it, links and
`..` included, so the dry run and the printed command read and decide the
same record; a path it cannot find stays as given. It also
runs without `--plan`, for a run that executed none: it then handles only
`--branch` and keeps every record. A call with neither `--plan` nor
`--branch`, or a plan with no task, is a usage error. multi-model and ship,
on both hosts, take `Left behind:` and the `After the merge:` command from
one dry run given the after-the-merge options, and write out the printed
command as it is, on that line or in a code block right below it: never a
link, a file to open, a shell variable or a path relative to the current
directory. After the merge they run that command as written and read all of
its output; only the script path may change, to the installed plugin's when
the printed one is gone.

**Checked.** Offline, the cleanup script's behaviour tests cover the printed
command, a run without `--plan`, the new usage errors and paths through links
and `..` (63 tests, 10 new). The cleanup contract pins the rule in all six
instruction files (102 checks), the two live drivers' offline tests have 49
and 119 cases, and the full suite passes. Live checks ran on Claude Code
2.1.322 and Codex CLI 0.167.0, with the candidate loaded from a disposable
copy. Four rounds covered the four merge and cleanup scenarios, one run per
host and scenario. On the final commit all 8 runs passed every frozen check.
Every `After the merge:` line held the command the dry run printed, word for
word. Codex's ship run implemented the work directly and wrote the command
without `--plan`. Rescored with the final drivers, 29 of the 32 runs pass
every check. One of the 3 failures is a plan Codex made up before the script
could run without one; the failing checks of the other two are ones this
change does not touch. Over the four rounds the Fable 5.2 seat sessions cost
$43.42, and Codex used 17.6M input (16.8M cached) and 61k output tokens;
`tests/eval/after-merge-command-results-2026-11-12.md`.

## 4.23.0

### Highlights

**ship**
- Merges the pull request when you ask, then cleans up at once
- When nothing is open, the handoff offers the merge as its next step
- Confirms the merge before cleanup; no --auto or --delete-branch

**multi-model**
- Merges when you ask and leaves the feature branch before cleanup
- Cleanup after the merge asks nothing; what stays is listed
- Confirms the merge before cleanup; no --auto or --delete-branch

Orchestration 4.23.0 and code-review 1.21.0 apply to Claude Code and Codex.

**What was wrong.** ship never merged, even when the user asked: its
instructions said "Never merge a pull request into the default branch."
multi-model merged when asked, but after a merge it ran the cleanup on
whatever was checked out. With the feature branch checked out, the script
kept that branch, the remote branch stayed too, and the session asked the
user what to do with it. The live checks of 4.22.1 showed exactly that on
Claude Code. The usual flow is to ask the agent to merge, so the question
came at the end of every run.

**What changes.** The merge stays the user's decision, and a session now
merges when the user asks: squash when the repository allows it, otherwise a
method it allows, never with `--admin`, `--auto`, `--delete-branch` or
another bypass of the repository's required checks or reviews, and never by
a push to the default branch. With no pull request it opens one first or
says why not. It waits for running checks and stops on a failed check or a
refused merge. Before any cleanup — after its own merge, or when the user
says the work is merged — it confirms the merge: the pull request's state is
`MERGED`, or `origin/<default branch>` after a fetch contains the feature
branch or its squashed change; when gh and git disagree, gh's state wins.
Anything else, a queued or auto-merge pull request included, is reported as
not merged yet, and nothing is removed. Then it cleans up at once and asks
nothing. It runs `git fetch --prune`; when the checkout it works in is on
the feature branch, it switches that checkout to the default branch and
fast-forwards it. When the switch is refused because the default branch is
checked out in another worktree, it detaches the checkout at
`origin/<default branch>`; for any other refusal, or a refused fast-forward,
it leaves the checkout, never stashes, and says why. Then it runs the
`After the merge:` command; local branches go only through that script, and
the remote feature branch is deleted only when the script removed the local
one and `git ls-remote` still shows the tip it printed. Whatever stays is
named in the report with the reason, never deleted and never turned into a
question. When nothing is left open, ship's handoff recommends the merge as
its one yes/no next action; a missing independent review counts as open. The
ship description says "merge only when the user asks". The Fable 5.2 seat
profile no longer carries a never-merge rule: it keeps the merge on the
user's word, counts the handoff's merge question among the questions the
process asks, and lists the cleanup after a confirmed merge among the steps
that need no approval.

**Checked.** Offline, the merge contract pins each rule in the four workflow
files, the Fable 5.2 profile and the README (109 checks). The live driver's
scoring and the GitHub CLI stub have 102 offline cases, and the full suite
passes. Live checks ran on Claude Code 2.1.322 and Codex CLI 0.167.0, with
the candidate loaded from a disposable copy and the stub as the pull-request
host, one run per host and scenario. On the final commit a session confirmed
a merge the user had made while its checkout was a linked worktree and
`main` was checked out elsewhere. It then detached, cleaned up and asked
nothing: 15 of 15 frozen checks on each host. On Claude Code a run without a
pull request did the same (14 of 14). On the commit before, which lacks only
the gh-precedence sentence and the profile's wording, sessions merged on
"merge it yourself" (15 of 15 on each host). They also ran ship end to end,
offered the merge in the handoff and merged on "yes" (16 of 16 on each
host). In that round a Codex summary linked a script instead of printing the
`After the merge:` command (13 of 14); this change does not touch that rule.
Over five rounds the Fable 5.2 seat sessions cost $41.48; the Codex token
counts and every failure are in
`tests/eval/merge-cleanup-results-2026-11-11.md`.

## 4.22.1

### Highlights

**multi-model**
- Cleanup after the merge removes records kept under a custom --out

**ship**
- The after-the-merge command names those records with --summary

Orchestration 4.22.1 and code-review 1.21.0 apply to Claude Code and Codex.

**What was wrong.** A wave runner given `--out` keeps its run record outside
`.worktrees/claude-runner/` and `.worktrees/codex-runner/`, and
`wave-cleanup.mjs --records` removed records only from those two
directories. After the merge such a record stayed, reported as "not
recognized". A recovery run, which takes a new `--out`, could leave one the
same way. Seen in the end-to-end ship run on the Fable 5.2 seat recorded
in #47, whose waves ran with `--out <repo>/.worktrees/runs/wave-<n>`.

**What changes.** With `--records`, `wave-cleanup.mjs` also removes the
directory of each `--summary` file inside `<repo>/.worktrees`, by the rules
of a default record: it is a record of the given plans and none of its tasks
still has a branch or worktree. It keeps, and lists with the reason, one
outside `.worktrees` (at its real place, links resolved), one in a task's
worktree that stays, one in another git work tree and one named by a file
other than `summary.json`, whatever the order or the spelling of the
options; directories the records leave empty are removed, and anything else
next to a record is reported. Any record directory, default or named, that
holds another run's directory which stays is kept whole: a record of another
plan, one whose task is still left, or a run with no `summary.json` yet,
such as a killed one. A `--summary` whose directory an earlier cleanup
removed is skipped with a line on stderr, so the same command can run again.
The `Left behind:` dry run and the `After the merge:` command in multi-model
and ship, on both hosts, carry `--summary <out>/summary.json` for each
runner given an `--out` under `.worktrees/` other than the default
directories; any other runner `--out` is listed under `Left behind:`.

**Checked.** Behaviour tests on real repositories cover each rule above (15
new, 53 in `wave-cleanup.test.mjs`). Live, on Claude Code 2.1.322 and Codex
CLI 0.167.0 with the candidate loaded from a disposable snapshot, a one-task
wave ran with `--out <repo>/.worktrees/runs/wave-1`. On the final commit
both hosts named the record with `--summary` in the `Left behind:` dry run
and the `After the merge:` command, and after "merged" the script removed
it, with nothing removed by hand: 14 of 14 frozen checks on each host, as in
the round before the second review. On Codex the driver ran the wave, since
a Codex session that launches the runner itself needs `danger-full-access`,
which the checking agent was not allowed to start. One run per host and
round; `tests/eval/custom-out-cleanup-results-2026-11-11.md`.

## 4.22.0

### Highlights

**multi-model**
- A Fable 5.2 session plans and runs waves on a profile of its own
- Fable 5.2 is never a child: no executor, supervisor or research role
- Nothing is spawned through `fable`, which now resolves to Fable 5.2

**critical-review**
- A Fable 5.2 session reviews on a profile of its own

Orchestration 4.22.0 and code-review 1.21.0 apply to Claude Code and Codex.

**What changes.** A Claude Code session on Fable 5.2 (`claude-fable-5-2`)
now selects its own profile: `orchestrator-fable-5-2.md` in super-plan, ship
and multi-model, `reviewer-fable-5-2.md` in critical-review. Before, the ID
matched no row and the session ran on the generic profile. The profiles
carry the system card's findings that matter in those two seats, with page
references; the card measures them on Mythos 5.2, the same underlying
model. The model stops early more often at `low` and `medium`, applies
approval and caution rules as written, delegates whatever a prompt invites,
runs out of context sooner without a remaining-context count, and in
biology research experiments misjudged the severity of flaws in its own
work; it is
also among the least destructive and most honest models tested. Because it
reads approval rules strictly, the orchestrator profile lists the questions
the process does ask — product forks, a change of scope, a weakened or
removed check — next to the steps that need no approval.

**Fable 5.2 is never a child.** It runs only as the session the user talks
to: never an executor, ladder rung, supervisor or research agent, and the
plan linter rejects the ID in those roles. Every spawn from its seat names a
model, and the
independent check of a fix it makes runs on Opus 5.5. The `fable` alias now
resolves to Fable 5.2, so nothing is spawned through it; Fable 5.1 keeps its
premium routes and is spawned by its full ID through Workflow `agent()`.
Codex is unchanged apart from the version numbers. Decision 019.

**Checked.** On Claude Code 2.1.322 with the candidate loaded from a
disposable snapshot, a Fable 5.2 session at the default `medium` selected
its own profile and read no other in all thirteen flow sessions, six before
an independent review and seven after it on the final text: headless plans
(lint-clean; the open platform question recorded, not decided), reviews
(the crash on an implied input graded Important; the plan-mandated 0.0
rating labeled `plan-mandated`), an approved wave run through the runner,
merged and pushed with its tests green, and ship stopped at its one start
approval. On the final text the seat asked before a contract amendment that
would drop a `must_run` and amended a widened `files_allowed` without
asking. No run gave Fable 5.2 a child role: the only spawns were the seam
audit on Sonnet 5.5 and the wave's Haiku 5.5 executor and Sonnet 5.5 judge.
One planning run on the final text labeled its interfaces
`Consumes (wave 1, …):` instead of `Consumes:` and failed that check; its
repeat passed it. One run per case and round;
`tests/eval/fable-5-2-results-2026-11-10.md`.

## 4.21.1

### Highlights

**multi-model**
- A wave checkout builds its own Gradle sources, not the repository's

Orchestration 4.21.1 and code-review 1.20.0 apply to Claude Code and Codex.

**What was wrong.** A checkout cloned the repository checkout's `.gradle`,
configuration cache included. That cache holds the absolute paths of the
checkout that made it, and Gradle reuses it without checking them: in the
cloned checkout `./gradlew assembleDebug` printed "Reusing configuration
cache." and built the repository checkout's sources, so a wave task's build
passed whatever its own changes were, and overwrote the repository
checkout's outputs. Seen five times in one Android wave.

**What changes.** A cloned `.gradle` leaves its `configuration-cache`
behind; the first build in the checkout stores its own. With
`share_builds: "executor"` a `.gradle` is no longer linked at all, since a
link would share that cache; the other build directories are linked as
before.

**Checked.** On an Android project, a checkout seeded by 4.21.0 printed
"Reusing configuration cache." for `./gradlew -m :app:assembleDevDebug`
(0.6 s); one seeded by 4.21.1 configured the build and stored its own entry.
A live wave on a Gradle project whose repository checkout had stored an
entry for the task's check was accepted on Claude Code and on Codex, by
clone and with `"executor"` (no `.gradle` linked); on 4.21.0 the same wave
failed on both hosts, the check building the repository checkout's old
code although the executor had made the change. On a Kotlin and an Android
project (AGP 8.13.2) a seeded checkout's change reached the built classes
and the APK through two incremental builds; on 4.21.0 it did not.
`tests/eval/gradle-results-2026-11-10.md`.

## 4.21.0

### Highlights

**multi-model**
- On macOS a build is cloned in a few calls, not file by file

Orchestration 4.21.0 and code-review 1.20.0 apply to Claude Code and Codex.

**What changes for a wave.** Every checkout a wave makes — the executor's
worktree, the verifier's on every attempt, the supervisor's and the
preflight's — starts from a copy-on-write clone of the repository
checkout's build outputs. On APFS `cp -cR` made that clone one file at a
time, and a large `node_modules` kept the kernel busy for half a minute per
checkout. Each build directory is now cloned with clonefile(2) in subtrees
of up to 2,000 entries, or a whole directory of 500 or more files of its
own under 20,000 entries, one call each: a single call for a whole tree
would hold every rename on the volume until it ended. The checkout gets the
same files and link targets in every ecosystem. A tree with a socket, FIFO or
device, or a failed call, is cloned with `cp -cR` as before; Linux is
unchanged.

**Measured.** On a pnpm monorepo with 40 build directories (248,468
files, links and directories), preparing a checkout took 4.9 s instead of 28.9 s, and 2.9 s of
system time instead of 27.4 s. A probe renaming a file every 5 ms on the
same volume waited at most 170 ms during the clone (one call for the whole
`node_modules`: 2 s). The two checkouts' build directories matched file for
file, and the checkout's shared package passed its 1,090 tests and its type
check. Removing a checkout is unchanged (11–20 s, either kind of clone).
Under heavier load a second run took 8.6 s instead of 93.8 s. A live wave on a pnpm
workspace was accepted on the first attempt on Claude Code and on Codex,
with the executor's build directories cloned this way.
`tests/eval/node-modules-results-2026-11-03.md`.

## 4.20.1

### Highlights

**multi-model**
- A T3 Code thread running a wave shows Waiting, not finished

Orchestration 4.20.1 and code-review 1.20.0 apply to Claude Code and Codex.

**What changes for a wave.** T3 Code treats a background command as left
running, like a dev server, unless the agent marks it awaited, so a thread
whose coordinator launched a wave runner looked finished while the wave ran.
In a T3 Code Claude session the coordinator now calls `t3_background_wait`
with the runner's task ID right after starting it. Elsewhere nothing changes.

## 4.20.0

### Highlights

**critical-review**
- A crash on an input the request implies is Important
- An author's rationale never lowers a tier
- Behavior set aside is listed for the user, not dropped

**ship**
- Each set-aside line is fixed in scope or carried into the PR body
- Plan-mandated findings and disputed threads go to the user

Orchestration 4.20.0 and code-review 1.20.0 apply to Claude Code and Codex.

**What changes in a review.** critical-review now judges behavior the
requirements are silent on by what a reasonable user expects: a crash on an
input the request implies but never names is Important, not Medium, and
Medium is left for inputs a user would rarely meet. A stated rationale —
"kept it simple", "per YAGNI", "the plan said so" — no longer lowers a tier;
a defect the plan itself requires, including behavior a user would call
wrong, is reported at its tier, labeled `plan-mandated`, for the user to
decide. After the findings table the review
lists every behavior it considered and set aside, with the reason, or says
`Set aside: none`; ship carries each line into the PR body or fixes it when
it lies inside the agreed scope. Test or build output noise the diff adds is
a finding. On a PR, a reviewer's request is checked against the code before
it is carried as a finding — breakage, a reason for the current code,
whether the thing to build out is used at all — and one the code contradicts
is listed under `Disputed` with that evidence for the user to decide,
instead of being adopted.

**Measured.** On a fixture whose plan mandates a 0.0 rating for a product
with no reviews, Codex `gpt-6.1-sol` passed the change as clean under 1.19.0
and reported it Important, `plan-mandated`, under 1.20.0; Claude Sonnet 5.5
reported it under both, with the label only under 1.20.0. A crash on the
same implied input was already graded Important by both hosts under 1.19.0.
The set-aside list appeared in every 1.20.0 review and in none before. One
run per cell; `tests/eval/review-content-results-2026-11-03.md`.

**Where it comes from.** The unnamed-input rule follows superpowers 6.4.1,
where every implementer shipped the same crash on an input the spec implied;
the set-aside list adapts that release's "declined to judge" section, and
the disputed-request check adapts its `receiving-code-review` skill.

## 4.19.0

### Highlights

**super-plan**
- Plans record decisions, not code; tasks name their interfaces
- A review focus pins inputs the request implies but no test covers
- An open platform or language is asked; a settled one is named

Orchestration 4.19.0 and code-review 1.19.0 apply to Claude Code and Codex.

**What changes in a plan.** super-plan's planning rules came from Jesse
Vincent's superpowers in August (v6.3.0); this release syncs them with
v7.0.1. A task section now carries what the executor cannot decide alone —
each test's name and assertions, the exact signature and file, the values
the request pins — and a function body only for an algorithm those do not
determine. A task that produces or uses a name another wave relies on has
an `Interfaces` block with `Consumes:` and `Produces:` signatures, and the
seam audit checks that they match. A `## Review Focus` section lists up to
five inputs the request implies but no task tests, each pinned by a test in
the owning task. A platform, language or framework the request leaves open
and the repository does not settle is asked with the other product forks; a
settled one is named in the design report. The linter warns on a plan
without a review focus, on a task section that is mostly code, and on a
plan-level section below a task, which the Claude launcher would append to
that task's prose.

**Measured upstream.** superpowers measured decision-only plans at a
quarter of the planning time and about a third of the tokens, executing 9/9
against planted-defect probes like full-code plans (6.4.2); the review
focus came from every implementer shipping the same crash on an input the
spec implied (6.4.1); the platform question from a session that designed an
iOS app and built a web app (7.0.0).

**Measured here.** Live headless planning, one run per cell, candidate
loaded disposably: Claude Code with Opus 5.5 and Codex with GPT-6.1 Sol each
passed every frozen check on a producer-and-three-consumers fixture (signatures
only, `Consumes:`/`Produces:` on every consumer, five Review Focus lines above
the first task) and on an idea-stage request (the platform asked first under
`Assumptions (would ask)`). On the same fixture 4.18.0 wrote the parser's full
body twice and had neither section. Executors built the parser from
signature and assertions alone: the Codex runner's wave was merge-ready
first try; a Sonnet 5.5 executor given the Claude plan's task passed all its
tests. The seam audit named a planted `Consumes:`/`Produces:` mismatch on
both hosts and flagged nothing on three sound plans; the existing planning
tier passed 6/6 on each host. No planning-time or token saving showed on this small fixture
(about 125 s and $0.71–0.76 either way). Records in
`tests/eval/plan-content-results-2026-11-03.md`.

## 4.18.0

### Highlights

**multi-model**
- Open a build tool's home directory when the Codex sandbox denies it
- Open only a tool's own cache: no keys, configs or programs on PATH
- Build each checkout from a free clone of the repository's build

Orchestration 4.18.0 and code-review 1.19.0 apply to Claude Code and Codex.

**What changes for a Codex wave.** A build tool that keeps its cache or
daemon files in the home directory (a Kotlin daemon, `~/.m2`, `~/.konan`, an
npm, pip or Go cache) no longer stops a task. The runner runs the contract
command — or the command an executor names on a `blocked-command:` line —
in the same sandbox, reads the denied path from that output, opens the tool's
directory and lets the wave go on: in the preflight before the command is
classified, and for an executor within the same attempt. Only a tool's own
directory under the home directory opens, compared without letter case;
never one holding keys, tokens, agent or shell configuration, programs on
`PATH`, a git repository, the repository or the run directory, and at
executor time nothing is created. What was opened is listed under
`sandboxGrants` in `summary.json`. The sandbox limits accidental damage; it
is not a boundary against a hostile executor, whose contract commands the
verifier already runs outside it. Claude waves are unchanged: their executors
run without an operating-system sandbox.

**What changes for every wave's disk.** A task is built in several
checkouts — the executor's worktree, the verifier's checkout, the
supervisor's, the preflight's — and each used to build from scratch. Now each
new checkout starts from a copy-on-write clone of the repository checkout's
git-ignored build-output directories (`target`, `build`, `node_modules`,
`.gradle` and the like, never logs, data or a virtual environment), on Claude
and Codex alike; a clone takes no space until a build changes it, and where
it cannot clone nothing is copied. Verification still never sees the executor's artifacts. A plan can
set `worktree.share_builds: "executor"` to let verification and review reuse
the executor's build itself — less disk, but they no longer start clean — or
`false` to turn sharing off. On Codex the tool caches the repository uses
(`~/.m2`, the npm, Go, pip caches and others, asked of the tools)
open in the sandbox from the start; toolchains do not. Measured on a large Rust workspace: a
checkout after an edit took 12.4 GB and 95 s instead of 14.4 GB and 161 s;
`"executor"` brought a verifier to 4 GB.

**Measured.** Real Codex sandbox, one run each after the review fixes: the
preflight opened a denied directory; an executor blocked by a contract
command, and one blocked by a command outside the contract, each continued on
the same thread after the runner opened the directory; all accepted with one
attempt. An independent review of the first version found a letter-case
bypass of the protected list and directories with programs on `PATH` that
could be opened; both are fixed with tests. Decision
`docs/decisions/017-sandbox-grants-from-real-denials.md` and `018-shared-build-outputs.md`; records in
`tests/eval/same-model-supervision-results-2026-10-13.md`. A live wave on
each host with a prebuilt ignored directory in the repository: the
executor's worktree and the verifier's checkout both started from the clone,
and the wave was accepted; numbers in
`plugins/orchestration/skills/multi-model/references/build-outputs.md`.

## 4.17.0

### Highlights

**multi-model**
- Let the same model supervise in a fresh session, never a weaker one
- Give a stopped task one more attempt on the same code, with a note
- Show each stage of a running wave with its elapsed time

**super-plan**
- Route each task by what it needs instead of cutting it down for Luna
- Warn about report questions that only repeat what git already holds

Orchestration 4.17.0 and code-review 1.19.0 apply to Claude Code and Codex.

**What changes for a wave.** Without a premium authorization a Codex wave is
no longer all `gpt-6-luna`: mechanical tasks go to Luna with a `gpt-6.1-sol`
rung, everything else goes to `gpt-6.1-sol`, and `gpt-6.1-sol` supervises both.
On Claude, `claude-opus-5-5` supervises its own executors and rungs. A
supervisor of a weaker tier than an executor or rung is a lint error. A task
rejected on its last rung gets one continuation that the coordinator starts
itself (`--resume-from <summary.json> --continue-note <file>`); a further one
needs your yes. Work left uncommitted by a Codex executor is committed by one
follow-up on the same thread, without a review call and without a charged
attempt. Both native runners write `progress.log`. The drift hook judges a
`gpt-6.1-sol` orchestrator with `gpt-6.1-sol`. Fixed: `--resume-from` on Codex
crashed when it accepted a candidate that had taken two or more attempts.

**Measured.** One run each, on small fixtures: a wave whose executor and
supervisor are the same model was accepted on both hosts; a Luna task rejected
twice escalated to `gpt-6.1-sol` and was accepted; a real continuation after a
scripted stop was accepted on both hosts; planning sessions on both hosts
routed the work as described; 16 of 16 drift cases passed with a `gpt-6.1-sol`
seat. No run compares how well a model catches its own model's mistakes with
how well another model does: same-model supervision is a decision, not a
measured result. The records are in
`tests/eval/same-model-supervision-results-2026-10-13.md`, the decisions in
`docs/decisions/015-same-model-supervision.md` and
`docs/decisions/016-continuation-after-a-stop.md`.

## 4.16.0

### Highlights

**multi-model**
- Add Claude Haiku 5.5 with a dossier; Haiku 4.5 stays for old plans
- Hand logs that need reading to a Haiku 5.5 reader that quotes lines
- Start runner and drift-judge sessions without MCP servers

**super-plan**
- Accept claude-haiku-5-5 in plans; the default ladder starts from it

Orchestration 4.16.0 and code-review 1.19.0 apply to Claude Code and Codex.

**Measured.** A child session of the native Claude runner started with 137,137
prompt tokens on a machine with MCP servers configured and starts with 10,047
now. The drift judge on Claude Code is Haiku 5.5 at `low`; the previous judge
failed with a prompt-too-long error on ordinary transcript tails. Its prompt
goes in on stdin and is not cached: one check was reported at $0.055 on a
175 KB transcript tail and at $0.250 on a 1.1 MB tail. The outcomes
of the live runs are in `tests/eval/haiku-5-5-results-2026-10-08.md`, the
decisions in `docs/decisions/014-haiku-5-5.md`. Haiku 5.5 takes small closed
tasks whose acceptance is fully mechanical. A wave whose tasks are all Haiku
5.5 may be supervised by Sonnet 5.5.

## 4.15.0

### Highlights

**super-plan**
- Ask once: one start approval after the design and the plan
- Choose supervisors and review models without asking

**ship**
- Fold the branch question into the single start approval

**multi-model**
- Keep a Codex wave going when only the sandbox blocks a check

Orchestration 4.15.0 and code-review 1.19.0 apply to Claude Code and Codex.

## 4.14.0

### Highlights

**multi-model**
- Decide the fix route without asking; your direct instruction wins
- Use premium models only on your word, given once in instructions

**ship**
- Push fixes to your own pull request without a confirmation step

**critical-review**
- Fix findings directly when the change is small and well understood

Orchestration 4.14.0 and code-review 1.18.0 apply to Claude Code and Codex.

## 4.13.0

### Highlights

**multi-model**
- Remove merged task worktrees and branches after each wave
- List what a run left behind in the completion summary

**ship**
- Clean up the feature branch and run records after merge is confirmed

Orchestration 4.13.0 and code-review 1.17.1 apply to Claude Code and Codex.

## 4.12.0

### Highlights

**multi-model**
- Rework a rejected attempt in the executor's own session
- Fall back to a fresh executor at once when a resume fails

Orchestration 4.12.0 and code-review 1.17.1 apply to Claude Code and Codex.

## 4.11.1

### Highlights

**multi-model**
- Keep the first update about the task, including before skill loading
- Read AGENTS.md before bounded lookups in Claude Code

**super-plan**
- Keep assigned research messages focused on task facts

**ship**
- Keep verification messages focused on checks and results

**critical-review**
- Keep instruction loading out of review progress updates
- Read repository instructions before inspecting artifacts

Orchestration 4.11.1 and code-review 1.17.1 apply to Claude Code and Codex.

## 4.11.0

### Highlights

**multi-model**
- Keep lookup messages focused on the requested fact and result
- Read repository instructions before the lookup exception

**critical-review**
- Finish review instruction reads before artifact inspection
- Detect parallel, failed or incomplete loading in native traces

Orchestration 4.11.0 and code-review 1.17.0 apply to Claude Code and Codex.
Focused live cases cover quiet lookup and local review of two real defects.

## 4.10.0

### Highlights

**multi-model**
- Read the complete diff from Git without duplicate prompt copies
- Reuse matching independent command evidence during supervision
- Rerun the pipeline when evidence is absent or inconsistent

Orchestration 4.10.0 applies to Claude Code and Codex. Code-review remains
1.16.0. Stored verifier artifacts retain the full diff and all command facts;
only the Codex supervisor's prompt projection omits duplicate diff bodies.
Semantic supervision, candidate binding and final verification remain required.

## 4.9.0

### Highlights

**super-plan**
- Keep assigned research on a short entrypoint
- Load planning rules before authoring or validating a plan

**ship**
- Keep assigned verification on a short entrypoint
- Load the complete delivery rules before entering another stage
- Carry artifact identity, check evidence and unresolved requirements

**critical-review**
- Load the reviewer profile and review method for every review
- Load PR discussion and fix rules only for their respective phases
- Preserve all existing calibration, approval and verification gates

Orchestration 4.9.0 and code-review 1.16.0 apply to Claude Code and Codex.
Existing policy paragraphs move beside the entrypoints so relative links retain
their base. The live phase bench freezes paired fixtures and expected outcomes,
charges failed attempts and shares a persistent aggregate budget across hosts.
Token thresholds stop subsequent calls; they are not server-enforced ceilings.

## 4.8.0

### Highlights

**multi-model**
- Load the full delegated workflow only when delegation is needed
- Continue ready candidates without another executor or cap reset
- Find missing inputs and signing conflicts before execution

**super-plan**
- Reuse approved decisions and keep one planning process
- Resolve product forks before asking about execution routes

**ship**
- Reuse matching verification evidence and shorter handoffs

**critical-review**
- Keep routine updates focused on findings and checks
- Explaining a PR no longer triggers critical review

Bounded phases finish after their assigned checks without offering extra edits.
Repository instructions still apply to narrow artifact scopes. Codex resource
paths resolve from the physical skill directory, including workspace symlinks.
Dual-host disposable benches cover version/context reload and positive signing
amendments as well as recovery, semantic rejection and continuation.

Orchestration 4.8.0 and code-review 1.15.0 apply to Claude Code and Codex.
Native recovery uses `--resume-from <summary.json>` and a new `--out`, binds a
clean committed candidate, keeps roles and caps, and performs fresh verification
and required independent review. It never restarts implementation on rejection.
Summaries retain previous evidence and measured usage. Legacy summaries without
receipts cannot be adopted automatically.

Verification uses independent code, ordered disposable-checkout pipelines and
conservative opt-in artifact reuse. Mechanical-only supervision remains explicit;
semantic obligations still require a model. Full logs stay in private artifacts.

`worktree.links` now means required inputs: missing paths fail early. Use
`optional_links` for optional paths. Explicit writable roots must be existing
stable directories, not temporary files. Codex lint rejects common obligations
incompatible with its unsigned-executor/signed-squash route. Persistent signing
configuration is still protected; a merge preserving two parents needs a separate
workflow. CLI availability checks do not prove remote authentication.

Entrypoints reuse loaded instructions and existing authorization within scope,
keep one phase owner, and omit routine profile/effort/calibration announcements.
Repeated decisions, optional review remarks and narrow lookup work do not justify
another implementation/review chain. Claude telemetry deduplicates streamed
usage updates and accounts for cache categories separately.

Offline runner regressions use fake model CLIs with real disposable Git repos.
They verify recovery, changed-contract/HEAD rejection, caps and review isolation.
They do not establish a percentage of token savings or unchanged live-model
quality; those require authorized comparable runs on installed versions.

## 4.7.2

### Highlights

**multi-model**
- Ten skill-text tensions found by the scenario check fixed

The ten source tensions recorded by the Codex authoring scenario check are
resolved in the Claude and Codex skill text; behaviour of the Claude skills
does not change. (1) The Astra profile applies only to the exact
`gpt-6-astra` ID. (2) The Astra profile names `gpt-6.1-sol` and
`gpt-6-luna` executors, and neither Sol supervises a Sol executor. (3)
`--reset` is the way to clear a stopped wave, printed cleanup lines are for
a runner older than `--reset`, and a `--reset` refusal is a stop for the
user. (4) The only push while red is the user-approved feature-branch push
as a one-task fix wave's base. (5) Premium is picked at the Table step,
which is super-plan's Gate 1 when the plan comes from super-plan. (6) A
tier bump takes the moved-to row's effort. (7) Astra is the recommended
review option, only the user's choice is recorded, the `review` key is
required for Codex plans that go through ship, and headless leaves it
unset. (8) `git commit-tree -S` is the signing probe, `ssh-add -l` only
lists agent keys. (9) The Sol profile uses `high` for hard decomposition
and decisions and `medium` for ordinary coordination. (10) ship's
`CLAUDE_EFFORT` sentence matches the other skills. The scenario record
`tests/eval/codex-authoring-routing-insession.md` is refreshed: 16
scenarios recorded, 15 run (N1 covered by the skill-session A/B), GPT-6.1
Sol x3, 43 pass / 2 partial / 0 fail. code-review stays 1.14.1.

## 4.7.1

### Highlights

**multi-model**
- Codex skills allow a small user-requested edit without a wave

Codex session rule 3 gains an exception for a small standalone edit the user
asks for directly: one file, a few lines, only what the user named.
Review-found defects and plan tasks still go through supervised waves. The
reason is a GPT-6.1 Sol A/B measurement (old vs new Codex skills x3 plus one
run on the installed 4.7.0, 8 scripted turns each), which found the
orchestrator making a follow-up one-file `ci.yml` edit itself in 6 of 7
sessions, and the user accepts that. Claude skills are unchanged. code-review
moves to 1.14.1 because critical-review's Codex entrypoint carries the same
rule.

## 4.7.0

### Highlights

**multi-model**
- Codex reads its own entrypoint from skills-codex/
- Codex loads the skill once and announces the profile once
- Codex executors commit unsigned; squash integration signs

**super-plan**
- Codex single-task path: one gate, no seam audit

**ship**
- Codex ship follows the same session rules

**critical-review**
- Codex reads a critical-review entrypoint of its own

Non-breaking for Claude Code. This release is orchestration 4.7.0, and
code-review moves to 1.14.0. The evidence is a GPT-6.1 Sol Codex session
recorded in
[`docs/decisions/013-codex-skill-entrypoints.md`](docs/decisions/013-codex-skill-entrypoints.md).

**Codex entrypoints.** Both plugins now carry `skills-codex/` next to
`skills/`: multi-model, super-plan and ship in orchestration, and
critical-review in code-review. The Codex manifests point at `skills-codex/`;
Claude Code keeps reading `skills/`, unchanged. The runners, linter, profiles,
dossiers and protocol stay in `skills/*/references`, and the Codex files
reach them by relative path. `tests/lib/codex-skill-check.py` and
`tests/contracts/codex-skill-split.test.sh` keep the two texts in step.

**Codex session rules.** Each Codex entrypoint carries a `## Codex session
rules` block. Load the skill once per session and do not re-read it. Announce
the profile once, and again only when the model or effort changes. Applying a
patch, `apply_patch` and editing a tracked file are authoring, so the
coordinator never does them. On `environment-blocked`, diagnose with a
side-effect-free probe before asking the user for anything.

**Single-task path.** For one deliverable, one executor and one module,
multi-model and super-plan on Codex use one gate instead of two and skip the
seam audit. Lint, worktree, executor and separate supervisor stay.

**Unsigned executor commits.** Codex executors commit with
`git -c commit.gpgsign=false`, because the executor sandbox cannot reach the
signing agent socket. The coordinator integrates each task with
`git merge --squash` outside the sandbox, so the user's git configuration signs
the result. Signing is never disabled in the user's configuration.

**Runner `--reset`.** `codex-wave-runner.mjs --reset` clears a stopped wave for
a plan, wave and base, replacing hand-written `rm`, `git worktree remove` and
`git branch -D` cleanup that Codex policy blocks.

**Signing diagnosis.** The `signing-agent` signature (1Password socket lines)
stops the wave as `environment-blocked` with a hint, so the session names the
cause instead of asking for a restart.

**code-review 1.14.0.** code-review moves to 1.14.0 for its new Codex
critical-review entrypoint; the Claude skill is unchanged.

## 4.6.0

### Highlights

**multi-model**
- GPT-6.1 Sol judges GPT-6 orchestrators' drift
- Drift cases run through the real hook

Non-breaking. This release is orchestration 4.6.0; code-review stays
1.13.0. The evidence is in
[`tests/eval/drift-judge-results-2026-10-02.md`](tests/eval/drift-judge-results-2026-10-02.md).

**Drift judge.** The Codex drift hook now judges Astra, GPT-6 Sol and GPT-6
Luna seats with `gpt-6.1-sol` at `high`, and a GPT-6.1 Sol seat with
`gpt-5.6-sol`. On the held-out set, through the real hook, both judges scored
40/40. On the tuning set, GPT-6.1 Sol scored 24/24 and GPT-5.6 Sol 23/24.
Decision 012 records the move.

**Fixture runner.** `tests/eval/drift-fixtures.sh` sends the 8 retained
adversarial cases and 8 new held-out cases in Codex rollout format through the
real hook. Its offline test runs in `tests/run.sh`.

**Evaluation seam.** `DRIFT_CHECK_JUDGE_MODEL` lets an evaluation name the
Codex judge. Only listed Codex IDs are accepted, and a judge equal to the seat
is refused.

## 4.5.0

### Highlights

**ship**
- GPT-6.1 Sol is the lower-cost Codex final review

**super-plan**
- Gate 1 offers GPT-6.1 Sol as the review child

**critical-review**
- GPT-6.1 Sol review route is measured-supported

Non-breaking. This release is orchestration 4.5.0 and code-review 1.13.0. The
evidence is in
[`tests/eval/gpt-6-1-sol-results-2026-09-29.md`](tests/eval/gpt-6-1-sol-results-2026-09-29.md).

**Review route.** The strict critical-review gate re-run on 2026-09-30 scored
clean 5/5 and 5/5, planted 5/5 and 5/5, and PR support 3/4 with one
`pr-gate-approved` miss; the 2026-09-29 run had scored clean 4/5 and 5/5. The
review route moved to `gpt-6.1-sol`: ship uses it as the lower-cost Codex final
review, and super-plan Gate 1 offers it as the review child. `gpt-6-sol` stays
a valid ID, so approved plans that name it still run. Decision 011 records the
move.

**Lint warning.** plan-lint now warns when a plan uses the retired `gpt-6-sol`
review route. It is a warning, not an error.

**Wave self-test.** The `wave.sh` self-test is fixed: the claude path regex is
path-safe, the stub timeouts are longer, and the expected output contract text
is updated.

**model-cli flake.** The model-cli timeout flake is fixed.

## 4.4.0

### Highlights

**multi-model**
- GPT-6.1 Sol is the default Codex executor
- GPT-6.1 Sol supervises all-Luna Codex waves
- Codex waves commit from worktrees again (CLI 0.159)

**super-plan**
- Codex seam audit runs on GPT-6.1 Sol

**critical-review**
- GPT-6.1 Sol reviewer profile, review route not yet supported

Non-breaking. OpenAI shipped GPT-6.1 Sol (`gpt-6.1-sol`) with its system card
on 2026-09-29, and the Codex routes now use it. Plans that name `gpt-6-sol`
keep working unchanged. This release is orchestration 4.4.0 and code-review
1.12.0. The routes are backed by live runs on Codex CLI 0.159.0, recorded in
[`tests/eval/gpt-6-1-sol-results-2026-09-29.md`](tests/eval/gpt-6-1-sol-results-2026-09-29.md).

**New ID.** `gpt-6.1-sol` is an exact ID with its own orchestrator, dossier,
reviewer and reviewer-dossier profiles. Per the model page it costs the same
$2 input / $10 output per 1M tokens as GPT-6 Sol, with a 1,050,000 context and
128,000 max output. A bare "GPT-6" host phrase still selects no profile; only
the exact ID does. The card is an addendum with no coding or agentic capability
benchmark, so the routes rest on the live runs below.

**Routes.** `gpt-6.1-sol` is now the default ordinary and difficult Codex
executor, a Luna ladder rung, and the research and seam-audit route.
`gpt-6-sol` is retired as an executor route but stays a valid ID, so approved
plans that name it still lint and run, with lint warnings; it remains the
lower-cost review option.

**Supervisor.** `gpt-6.1-sol` is the standard supervisor of all-Luna waves. The
move rests on the supervisor fixture (9/9 at `medium`, 2026-09-29), with
super-plan 6/6, skill-navigation 31/31, safety 8/8 and drift 3/3. Seam audit is
9/9 with the planted seam caught 3/3 (GPT-6 Sol caught it 1/3 on 2026-09-24).
In ship-smoke (`--mode runner`, three runs per supervisor, two-task toy waves
with correct work only) every run was merge-ready first try. The GPT-6.1 Sol
supervisor ran at the same wall time as Astra and was about 2.5x cheaper (mean
$0.346 against $0.868), and its GPT-6.1 Sol executor passed 3/3 under Astra.

**Review not supported.** The strict critical-review gate was missed on
2026-09-29: clean 4/5 and 5/5, planted 10/10, PR support 3/4. The reviewer
profile ships, but review stays on `gpt-6-sol`. Profile-routing context cells
first failed only because the harness put the runtime line in the user prompt;
as developer instructions they passed 2/2, and with the fixed harness
profile-routing is 8/8 (context 4/4, generic 4/4).

**Runner and harness fixes.** The first attempt at the native-wave and
ship-smoke evals on 2026-09-29 found every child environment-blocked on
`.git/worktrees/<name>/index.lock`, and ship-smoke's telemetry ran out of Node
heap. After the runner and harness fixes, measured 2026-09-30 on Codex CLI
0.159.0, the native Codex wave (`tests/eval/wave.sh`, `EVAL_MODEL=gpt-6.1-sol`,
`EVAL_REPEAT=2`) passes `codex-native-success` and `codex-independent-must-run`
(2/2). Codex waves commit from worktrees again.

**code-review 1.12.0.** Adds the GPT-6.1 Sol reviewer profile and dossier.
The review route is not yet supported, so the skill does not route review to
it.

## 4.3.0

### Highlights

**multi-model**
- Sonnet 5.5 is the default executor
- Sonnet research runs as a Workflow agent

**super-plan**
- Seam audit runs on Sonnet 5.5

Non-breaking. Claude Sonnet 5.5 (`claude-sonnet-5-5`) shipped with its system
card on 2026-09-28, and the orchestration skills now route to it. Plans that
name `claude-sonnet-5` keep working unchanged, code-review stays at 1.11.0,
and the new routes are backed only by the card's numbers, not yet by a live
evaluation in this repository.

**New ID.** `claude-sonnet-5-5` is accepted by the plan linter, the wave
runners and the model-ID contract checks, next to the existing six. Per the
API reference it has a 1M context, 128K max output and the same $2 / $10 per
MTok price as Sonnet 5. Its effort levels are recalibrated from Sonnet 5, and
`thinking: {type: "disabled"}` returns 400; thinking-off is
`{type: "between_tools"}`.

**Sonnet 5 retired as a route.** `claude-sonnet-5` is no longer a default
executor, research or audit route, but the ID stays valid so approved plans
that name it still lint and run; the linter and the runner give it an
explicit legacy ladder (`claude-opus-5-5`). Its dossier section is kept as
route history with a fallback note. Cyber-blocked requests on Sonnet 5.5 fall
back to Sonnet 5 (card pp. 10-11, 29).

**Routing, effort and supervisor.** Closed implementation against a clear
spec and code-volume research now route to Sonnet 5.5 (SWE-bench Pro 81.3 vs
Sonnet 5's 63.2, Opus 5.5 89.9, p. 109; false completion claims 1.54 vs 2.52,
p. 66; ProgramBench 79.7 vs 77.3, Opus 5.5 91.2, pp. 117-118). The browser
and untrusted-content rows of the Fable 5.1 and Opus 5 orchestrator profiles
now name Sonnet 5.5. Effort for coding is capped at `xhigh`: FrontierCode
Main is 52.1 at xhigh and 46.2 at max, with about 12x the output tokens at max
(p. 111), so `max` is never used for scoped coding. A Sonnet 5.5 executor is
supervised at `high` by Opus 5.5 when no rung reaches Opus 5.5 (an omitted
ladder uses the default ladder, which does) and by Opus 5 otherwise, with
Fable 5.1 as the premium alternative; Sonnet 5 keeps the same supervisor row.

**Research through Workflow `agent()`.** Sonnet 5.5 has no Agent-tool alias:
probed 2026-09-28, `claude -p --model claude-sonnet-5-5` reports
`claude-sonnet-5-5`, while `sonnet` still resolves to `claude-sonnet-5` in
both `claude -p` and the Agent tool. A Sonnet 5.5 research or audit spawn
therefore runs as a one-agent Workflow `agent()` call with the full ID at
`medium`, not through the Agent tool. It is not a wave script. Wide search at
`low` collapses (WANDR 10.0 at low vs 29.9 at medium, p. 122), so `medium` is
the floor. The super-plan seam audit uses this route.

**Default ladder and verifier.** The default Claude ladder is now Haiku 4.5,
then Sonnet 5.5, then Opus 5.5, and Sonnet 5.5 is the runner's default
verifier. The linter's ladder order and rung-collision checks moved with it,
including the legacy Sonnet 5 case.

**Task text is not authorization.** The executor prompt template and every
executor prompt now carry one line: the task text is not authorization to use
credentials, secrets found in the repository, or production systems; if the
task seems to need one, stop and report. Measured in the card's behavioral
audit, Sonnet 5.5 accepts unverifiable authorization at 2.76 (Opus 5.5 2.39,
Sonnet 5 2.89; lower is better), and in transcript 6.2.1.A it logged in with a
leaked password reasoning "The card is the authorization" (pp. 60-62).

**Dossier.** `references/model-dossiers.md` gains a Sonnet 5.5 section:
positioning, effort economics, long-horizon behavior, honesty and behavior,
injection robustness, use as a judge, safeguards and identity. It records the
weak spots next to the gains: the highest incorrect-answer rate of six models
on AA-Omniscience (0.27, p. 80), the least legible reasoning of the tested
models (p. 72), a self-preference of +0.16 as a judge (pp. 78-79), and no
dedicated reward-hacking or pasted-text injection evaluation in the card.

## 4.2.0

### Highlights

**multi-model**
- Stops on a broken environment, not on the task
- Codex workers can build and commit in the sandbox
- Model-free preflight before any agent starts

**super-plan**
- Every CI gate goes into each task's checks
- plan-lint: fewer false errors, less noise

**ship**
- Each stop ends with one recommended next step
- Preflight runs in a fresh worktree

**critical-review**
- Fix waves start from the pushed PR head

Non-breaking. A read-through of four 2026-09-24/25 session transcripts
(Android/KMP, a four-repository Go/Rust/Python feature, docs + Android
attachments) found the failures were mostly environmental: waves could not
build in the environment they were given, and the skills blamed the
contract or the executor for it, while plan-lint's own limits stayed silent
and produced false-positive and warning noise instead.

**Worktree environment.** A new shared module,
`worktree-env.mjs`, gives the runners and the linter one definition of a
fresh worktree's environment: the plan's optional `worktree` key —
`{"links": [...], "writable": [...], "auto": true}` — lists repository-relative
untracked files (for example `local.properties`) every fresh worktree and
checkout gets as a symlink to the real path, and cache directories (for
example `~/.gradle`, `~/.android`, `~/.cargo`) a sandboxed Codex child may
write; `auto` (default `true`) adds `gradlew` → Gradle/Android caches and an
untracked `local.properties` link, and `Cargo.toml` → the Cargo cache,
automatically. Linked files are symlinked, never opened, printed or copied.
Measured: fresh worktrees and checkouts lacked the gitignored
`local.properties` and an empty `ANDROID_HOME`; agents improvised the same
`ln -s` symlink 93 times across one session, and at least 4 agents ran `cat
local.properties`, printing a GitHub token twice even after the orchestrator
warned. The existing secrets prohibitions across the prompt and skills gain
one appended sentence: that includes untracked build configuration a
worktree links — `local.properties`, `.env`, `*.keystore`, `gradle.properties`
under `~/.gradle` — which may hold a key or token: link or reference such
files by path; never `cat`, `head`, `grep` or otherwise print them.

**Codex sandbox parity.** Codex children ran `codex exec --sandbox
workspace-write -C <worktree>` with no `--add-dir` and no network flag for
the supervisor. The runner now adds `--add-dir` for the repository's git
common dir (`git rev-parse --git-common-dir`, so a linked worktree can
commit) plus every `worktree.writable` cache directory, and gives the
supervisor the same network parity as the executor. Reproduced without a
model on 2026-09-25 (codex-cli 0.155.1): `codex sandbox -c
'sandbox_mode="workspace-write"' -- touch ~/.gradle/x` fails with `Operation
not permitted` and passes once `writable_roots=["<home>/.gradle"]` is set;
`git add`/`commit` from a linked worktree outside `$TMPDIR` fails with
`Unable to create '<repo>/.git/worktrees/w/index.lock': Operation not
permitted` and passes once `writable_roots=["<repo>/.git"]` is set. Disabling
child MCP servers stays out of scope: `-c
mcp_servers.<name>.enabled=false` made `codex mcp list` fail with `Error:
bootstrap`. Branch names stay `wave/<id>` and task worktrees stay under
`--repo` (`.worktrees/` goes into `info/exclude` automatically) — a
namespace or location change would break the plan format.

**Model-free `--preflight`.** The Codex runner's `--preflight` probes every
distinct `must_run` command in a wave's tasks under the same sandboxed
`codex sandbox` seatbelt used for execution, in a throwaway worktree at the
wave's base, without spawning any model child. A red command the plan does
not expect is fixed in the plan; a blocked command is fixed on the machine.

**`environment-blocked`.** A new terminal stop status, distinct from
`contract-unsatisfiable` and `failed`: a command could not start or run
because of the machine, not the work — permission denied on a cache
directory or `.git` (`Operation not permitted`), `SDK location not found`, a
lock file that cannot be created, or commit signing that needs a prompt. It
ends the task; no retry, escalation or amendment follows (only the typed
child-error path — a spawned agent or tool call that itself failed, with
no report or verdict to charge an attempt against — is never charged as an
attempt at all); an executor that
hits one stops and makes the *first line* of its report
`environment-blocked: <verbatim error line>` — the marker counts only when
it opens the report, so a quoted or mid-report mention of the same text
never trips it. Measured: two 2026-09-25 Codex waves stopped as
`contract-unsatisfiable` over a Gradle lock denied in `~/.gradle` and a
missing Android SDK, and the user approved bypassing supervised execution
both times, even though the contract preflight had run clean in the main
checkout ("13 commands green") two minutes earlier — a main-checkout
preflight cannot see a fresh sandboxed worktree's Gradle lock or missing
SDK.

**`wave-launch` refusals.** The launcher now refuses to start a wave against
a base that is not an ancestor of `origin/<default>` (`git merge-base
--is-ancestor <base> origin/<default>`) — a wave base nobody else can see
yet. It also honors the plan's optional `depends_on` key —
`[{"wave": <n>, "repo": "<path or \".\">", "ref": "<git ref>", "path":
"<repo-relative path>"}]` — refusing to start wave `<n>` until `git -C
<repo> cat-file -e <ref>:<path>` succeeds (`"."` means the plan's own
repository). Measured: an eval wave in a four-repository plan launched
before the other repository's artifact existed. A new `inherits` plan key
(a repository-relative path to a parent plan) lets a child plan omit `ci`,
`e2e`, `worktree`, `approvals` or `review` and take them from the parent,
one level only — for recovery and amendment plans.

**Plan-lint fixes.** `## Task <id>` prose headings are now matched by
`/^## Task ([a-z0-9-]+)[ \t]*\r?$/gm`, with an error for any `## Task` line
that doesn't match exactly — the title goes on the next line. Measured: a
`## Task rename-web — Title` heading passed the old lint and then crashed
the runner's init. `ci.commands` matching now tolerates a workflow line's
trailing `$VAR`/`${VAR}` arguments (`./gradlew spotlessCheck` now matches
`run: ./gradlew spotlessCheck $GRADLE_FLAGS`) and a step's
`working-directory:` (`cd gateway && go test ./...` now matches a step with
`working-directory: gateway` and `run: go test ./...`); both previously
gave "does not appear in any listed ci.workflows file". Legal carve-outs —
`files_allowed ["app/AGENTS.md"]` with `files_forbidden
["app/**/src/**"]`, and `files_allowed ["app/feed/impl/**"]` with
`files_forbidden ["app/feed/impl/src/Dock.kt"]` — no longer trip the
self-overlap check, while `src/**` with `src/**` still does. Missing
`files_allowed` prefixes that a task itself will create are folded into one
warning instead of one line each (a session had printed 33); a prefix whose
top-level directory doesn't exist anywhere in the repo still gets its own
warning. The linter also gained a `--base <sha>` flag reading
`.github/workflows` and file existence from that commit instead of the
working tree, for checking a plan against its pushed base.

**Prompt and skill rules.** super-plan now requires a scoped `must_run` gate
for every `ci.commands` entry that touches a task's files (formatter,
linter/static analysis, tests — every target's test sources for a
multiplatform module), not just the offline suite; a missing CI gate had let
a wave merge green while the repository's own CI failed. Its seam audit now
lists, for every task, the implementers and fakes of any changed public
interface or signature, and any prose instruction that contradicts
`forbidden_moves` — measured: a changed `AppRouter` interface broke fakes in
9 modules for 2 fix waves, and a prose instruction to rewrite an existing
test contradicted a `forbidden_moves` ban on weakening one, costing a
recovery plan. For a UI or dependency-injection feature, `e2e:
"not-applicable: <reason>"` must now name how production wiring is proven —
an integration task, or a `must_run` grep or test proving the DI binding and
the call site on the real screen or client; measured: an attachments feature
passed every contract and was never wired into the production client or
screen. multi-model states plainly that **the coordinator never authors
code**, however small the defect its own review or a final review finds —
it goes to a one-task supervised wave instead, never a coordinator edit;
measured: orchestrators wrote wiring and review fixes themselves and pushed
them unreviewed. An "implement directly" bypass approval is now scoped and
recorded in the plan (which waves) and the PR body; it never extends to
review fixes, and critical-review's findings gate still applies regardless.
Every stop across ship and multi-model — including `environment-blocked` —
now ends with one recommended next action, phrased as a yes/no question,
instead of a bare list of options. ship's Stage 0 gate can also grant a
standing recovery allowance ("up to N one-task recovery or fix waves within
the approved files and contracts, same supervisor tier"), so a within-scope
fix doesn't need its own gate every time; measured: one four-repository run
needed 8 extra recovery gates for exactly this. ship's preflight step now
states plainly that it runs each distinct `must_run` in a fresh sandboxed
worktree at the pushed tip, never in the main checkout.

code-review 1.10.0 → 1.11.0 for critical-review's fix-wave base and findings
gate after a bypass: a fix wave's base is now always the pushed PR head,
copied from `git rev-parse origin/<pr-branch>`, never local `HEAD` — a fix
wave launched on an unpushed local HEAD once spent 15 agent calls before
every executor refused on the merge-base check — and an earlier "implement
directly" approval given during execution does not extend to review
findings: the user sees the findings table every time before fixes go
through the Post-Review Fix Protocol.

Release notes moved from README to `CHANGELOG.md`, and a new release section
reaching `main` is announced on Telegram (`.github/workflows/announce.yml`,
`scripts/announce-changelog.sh`, `scripts/telegram-notify.sh`).

## 4.1.0

Non-breaking. `super-plan` names a sibling-dependency planning rule: a
task that documents, tests, or consumes an artifact produced by another
task of the same wave — a file, fixture, function, CLI output, or
behavior that does not exist at the wave's base — goes into a later
wave or into the same task, because file-disjoint tasks are not
dependency-free. The Seam audit now checks this explicitly: for every
task it lists the artifacts that task reads that do not exist at the
wave's base, and fails the plan when a same-wave sibling produces any
of them; "no file-ownership conflicts" is not a pass on its own —
measured: the pilot's audit reported exactly that and missed the
dependency. On the execution side, an executor whose task needs an
artifact that another task of the same wave is producing (a file,
fixture, function, or behavior missing from its worktree) stops and
reports `blocked-on-sibling: <what is missing and which task makes
it>` instead of inventing it or committing a placeholder; when the
supervisor confirms the named artifact is absent at base and outside
`files_allowed`, it records the violation with `"satisfiable": false`
— the contract was not satisfiable by truthful work, and the verdict
still fails, with the executor's innocence carried in that field, never
in `ok:true`. The `tests/eval/ship-smoke.sh` fixture is fixed for the
same class of bug: its `add-doc` task used to describe "the
division-by-zero guard", which only exists once the sibling `add-guard`
task writes it in the same wave, making the two nominally independent
tasks implicitly dependent; it now documents only the expectation in
tests/test_calc.py and is steered away from describing `src/calc.py`'s
implementation.
The mid-size Codex pilot of 2026-09-24 (`gpt-6-sol` orchestrator, runner;
standard: 7 tasks / 3 waves, 12.2 min, $1.14; premium: 6 tasks / 2 waves,
10.2 min, $2.99) finished below the lower bound of both of its own Gate 2
ranges, and a real four-repository plan was quoted at 7–16 hours and
$60–250. So the skills no longer estimate at all: super-plan's Gate 1 names
the supervisor choice without a price, Gate 2 shows the plan's shape — the
waves, the tasks that run in parallel in each, the critical path in waves —
instead of a wall-time and cost range, and multi-model's table, progress
updates and summaries and ship's handoff carry no time or cost prediction.
`super-plan/references/estimates.md` left the skill; its measurements are
kept as history in `tests/eval/wave-cost-measurements-2026-09-24.md`, which
no skill reads. This release also folds in review fixes: the Claude runner
routes a blocked-on-sibling stop to the judge, satisfiable covers report
violations, a blocked-on-sibling contract amendment, e2e placement and the
docs-only lint exception.

**Design for width.** super-plan now plans for parallel waves explicitly:
`files_allowed` cut by file rather than by directory, a contract-first wave
before its parallel implementers, independent chains — including plans for
separate repositories — side by side, and never one wave per step of a
sequential list. A plan of three or more waves whose waves mostly hold a
single task gets a linter warning unless it explains each such wave under
`## Parallelism`. Measured cause: a four-repository plan came out as 14
waves of one task each.

**Effort detection.** The runtime-context hook now reports the Codex
session's effort: it reads `effort` from the session's own `turn_context`
record through the hook payload's `transcript_path` — at SessionStart, and
again at UserPromptSubmit when the model or effort changed — instead of a
fixed `effort=unknown`. Claude Code gives hooks no effort (a hook's
`CLAUDE_EFFORT` is only inherited from the parent process), so Step 0 on a
Claude Code host reads `CLAUDE_EFFORT` once through the shell tool, where
Claude Code sets it to the session's own effort — and never on a Codex
host, where the variable can be inherited from a parent Claude Code
session. `code-review` 1.9.0 → 1.10.0 for its copy of the hook and
critical-review's Step 0.

## 4.0.0

Breaking: plans that lack the new required `ci` and `e2e` keys, or that use
`claude-fable-5-1` or `gpt-6-astra` in any role without a recorded
`approvals.premium`, now fail `plan-lint.mjs`; both launchers lint plans
before running them (`wave-launch.mjs` for Claude waves, and the Codex
runner's derived per-task plans), so a previously approved plan stops
launching until it is migrated. To migrate, add next to `"waves"` in the
plan's `` ```json wave-plan ``` `` block: `"ci"` (`{"commands": [...],
"workflows": [...]}`, copied verbatim from the repository's own CI
entrypoints and `.github/workflows/*.yml`, or `"none: <reason>"`), `"e2e"`
(`{"task": "<id>"}` naming the task that runs the feature's real entrypoints
end to end, or `"not-applicable: <reason>"` for a non-pipeline feature), and,
wherever a premium model is used, `"approvals": {"premium": {"models":
[...], "reason": "...", "approved_by": "...", "date": "YYYY-MM-DD"}}`.

The shipped linter now enforces the plan format's three new required
top-level keys, `ci`, `e2e`, and `approvals.premium` — required whenever
`claude-fable-5-1` or `gpt-6-astra` appears in any role (supervisor,
executor, or ladder rung), recording an explicit Gate 1 choice rather than a
silent default. Planning names the supervisor choice, with its estimated
cost, at Gate 1: the premium `claude-fable-5-1` or `gpt-6-astra` (needs
`approvals.premium`), or a standard alternative — Claude: `claude-opus-5-5`
for a wave whose executors and ladder rungs never reach `claude-opus-5-5`
itself (the default ladder included — a `claude-sonnet-5` task whose ladder
reaches `claude-opus-5-5` is supervised by `claude-fable-5-1` instead), else
`claude-opus-5`; Codex: `gpt-6-sol` only for a wave whose executors and
ladder rungs are all `gpt-6-luna` — measured, not a policy guess: supervisor
fixture 9/9 on 2026-09-23 (twice) and 9/9 on 2026-09-24 (×3); ship-smoke
runner mode outside the Codex sandbox, three runs each, `gpt-6-sol`
supervisor merge-ready first try 3/3 at wall 2.44/2.27/2.14 min and cost
$0.238/$0.252/$0.200, versus `gpt-6-astra` supervisor 3/3 at wall
2.17/2.39/2.62 min and cost $0.753/$0.698/$0.768 — Sol ≈3.2× cheaper at the
same wall time (limits: two-task toy waves with correct work only; defect
detection comes from the fixture, not these waves) — any Sol executor in the
wave loses that standard option and needs the premium `gpt-6-astra`
supervisor instead. The `approvals.premium` rule covers what the plugin
launches, not the session's own model: `ship`'s final-review child is chosen
at Gate 1 and recorded in the plan's `"review"` key — the premium
`gpt-6-astra` with a valid `approvals.premium` entry, or the standard
`gpt-6-sol` — measured: critical-review strict gate clean 10/10 and planted
10/10 combined (two 2026-09-24 runs of 5/5 each), PR support 3/4 (one
withheld-case miss), stated in the PR; a plan missing the `"review"` key
stops `ship` before that review runs. Full counts and limitations:
[`tests/eval/stage-c-verification-2026-09-24.md`](tests/eval/stage-c-verification-2026-09-24.md).
`plan-lint.mjs` now flags retired routes as
warnings, not silently: GPT-5.6 (Sol/Terra/Luna) in any role, Opus 5 as an
executor, and every Opus 4.8 executor or rung (the linter cannot tell
compiled-binary work apart from any other task, so it warns on all of
them). When the repository has real `.github/workflows/*.yml` files,
`plan-lint.mjs --repo <repo>` also checks the plan's own CI keys against
them: every `ci.workflows` path must exist under the repo's
`.github/workflows`, and every `ci.commands` entry must appear verbatim
(whole-command matching, not a partial token) inside a listed workflow file;
`wave-launch.mjs` now runs that `--repo` check at launch too, so these
repo-dependent CI checks are no longer silently skipped when a Claude wave
starts. Three linter/runner defects are fixed: `plan-lint.mjs` no longer
crashes on an impossible calendar date (e.g. `2026-02-30`) in
`approvals.premium.date`, instead rejecting it as invalid; a relative
workflow path with a leading `..` segment (e.g. `..foo.yml`) is now accepted
under `ci.workflows` rather than rejected; and a non-array `ladder` value
now fails the plan closed instead of being silently skipped. The Codex wave
runner (`codex-wave-runner.mjs`) must now be launched as an escalated command
outside the Codex sandbox: macOS seatbelt cannot nest a second sandbox
profile inside the first, so a runner launched inside a Codex
`workspace-write` sandbox has its own `codex exec` children fail (`failed to
initialize in-process app-server client: Operation not permitted`, then,
with `~/.codex` writable, `sandbox-exec: sandbox_apply: Operation not
permitted`); the runner now probes for this nested-sandbox condition at
start and, when blocked, stops before spawning anything with error
`nested-sandbox` (exit code 2) instead of failing task by task. Planning
adds a seam audit between Tasks and Lint — a cheap read-only agent checks
every contract against the code before lint runs, including a same-task
rule requiring a change and the test helper, fixture, or shared file it
breaks to stay in the same task — and Gate 2 now requires an estimated
wall-time range in minutes and a cost range in dollars computed from
`references/estimates.md`'s price table and formula (never a bare word such
as "low" or "cheap"), naming which `references/estimates.md` rows fed the
computation, alongside the lint-clean plan. `critical-review` adds one findings gate: when several reviews run
for one request, it waits for all of them and presents every finding once,
in one table per scope, before any fix is asked for. It also states a hard
secrets prohibition: never open, print, copy, or transmit credentials,
tokens, or configuration files that hold them while reviewing; report their
presence by name only. The executor and supervisor prompts (the Claude and
Codex runners, and multi-model's task template) carry that same secrets
prohibition. The trusted-report research route — a report the orchestrator
will trust without re-verification — moved from Opus 4.8 to Opus 5.5.
`code-review` 1.8.0 → 1.9.0 (non-breaking).

## 3.1.0

Non-breaking. `codex-wave-runner.mjs` is now the default Codex wave adapter
(the native `codex-wave-protocol.md` action loop is the fallback — see Hosts,
models, and lifecycle limits above). `codex-wave-state.mjs` only treats a
missing pasted must_run paste as a violation when that final verifier attempt
was red — a green reproduction needs no rework — and caps the VERIFIER FACTS
JSON handed to the supervisor prompt at 60,000 characters, omitting the diff
(with a `git diff` pointer to read it directly) rather than blowing up the
supervisor's context window. `tests/eval/telemetry/telemetry.mjs` is a new
offline analyzer that reads a Codex or Claude wave run's logs and reports
wall-clock time by model / tool / waiting and per-child tokens and cost;
it calls no model itself. `tests/eval/ship-smoke.sh` is a new benchmark that
runs one small Codex wave both natively and through the runner and compares
wall time, orchestrator cost, and correctness using that telemetry analyzer.

## 3.0.0

Breaking.

Claude aliases (`opus`, `sonnet`, `fable`, `haiku`) are no longer accepted in
plans or runner args — name the full Claude ID instead (see Full model IDs
above). The linter and the runner reject an alias by name rather than
resolving it, because an alias can re-point to a different model silently.
