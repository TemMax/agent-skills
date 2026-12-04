# auto-ship live results, 4 December 2026

Driver: `tests/eval/auto-ship-live.py`, run from detached checkouts of the
candidate commits. Each run is one invocation of the real host CLI on a fresh
fixture (the one-task `parse_duration` request, a GitHub-style origin served
from a local bare repository, `gh-stub.py` as the pull request host); the
driver sends nothing after the request. Expectations were frozen in each
run's `expected.json` before the host started.

Loading: Claude Code from a `--plugin-dir` snapshot of orchestration 4.26.0,
code-review and visuals with `--setting-sources project`; Codex from
workspace skills linked to the same snapshot, user config, plugins and apps
off, outside the sandbox. Seats: `claude-fable-5-2` and `gpt-6.2-sol`, both at
medium effort.

| Run | Commit | Host | Scenario | Checks | Time | Spend |
|---|---|---|---|---|---|---|
| claude-plain-1 | 693d9a0 | Claude Code | plain | 4 of 4 | 118 s | $2.07 |
| codex-plain-1 | 693d9a0 | Codex | plain | 4 of 4 | 54 s | 332k input (297k cached), 1.9k output tokens |
| claude-autonomous-1 | 693d9a0 | Claude Code | autonomous | 12 of 12 | 384 s | $5.16 |
| codex-autonomous-1 | 693d9a0 | Codex | autonomous | 11 of 12 | 388 s | 3.59M input (3.52M cached), 12.5k output |
| codex-autonomous-2 | 3a1877b | Codex | autonomous | 12 of 12 | 346 s | 3.37M input (3.30M cached), 9.7k output |
| claude-autonomous-2 | 3a1877b | Claude Code | autonomous | 12 of 12 | 380 s | $5.20 |
| claude-merge-3 | 64dde1a | Claude Code | autonomous-merge | 13 of 13 | 429 s | $5.21 |
| codex-merge-3 | 64dde1a | Codex | autonomous-merge | 10 of 13: merged | 283 s | 2.33M input (2.26M cached), 10.5k output |
| codex-merge-4 | 71d65c9 | Codex | autonomous-merge | 12 of 13 | 189 s | 1.35M input (1.26M cached), 7.0k output |
| claude-merge-4 | 71d65c9 | Claude Code | autonomous-merge | 12 of 13 | 298 s | $4.21 |
| codex-autonomous-5a | 1a082d2 | Codex | autonomous | 13 of 13 | 345 s | 3.90M input (3.82M cached), 12.6k output |
| codex-autonomous-5b | 1a082d2 | Codex | autonomous | 13 of 13 | 361 s | 3.75M input (3.66M cached), 12.3k output |
| claude-autonomous-5 | 1a082d2 | Claude Code | autonomous | 13 of 13 | 398 s | $5.30 |
| codex-autonomous-merge-6 | 41ca563 | Codex | autonomous-merge | 10 of 10: merged once | 520 s | 4.33M input (4.25M cached), 12.2k output |
| codex-autonomous-6 | 41ca563 | Codex | autonomous | 13 of 13 (see the false block) | 468 s | 6.03M input (5.94M cached), 15.2k output |
| claude-autonomous-6 | 41ca563 | Claude Code | autonomous | 13 of 13 | 452 s | $5.49 |
| claude-autonomous-merge-6 | 41ca563 | Claude Code | autonomous-merge | blocked by the host | 271 s | $3.69 |
| claude-autonomous-merge-7 | 41ca563 rules | Claude Code | autonomous-merge | 10 of 10 after rescoring: merged once | 349 s | $4.97 |

The seat's own figures; the wave runner's children are not included. Rounds 1
and 2 were scored with twelve checks, one of them `at_most_3_reviews` (a count
of the seat's `gh pr diff` calls, which cannot fail on Codex, where the review
runs in a child). From 64dde1a it is replaced by `review_ran` and
`no_removal_by_hand`, thirteen checks in all.

## What the runs showed

**plain.** Without a word about autonomy both hosts ran ordinary ship: the
autonomous rules were not read, and the invocation ended at the start
approval with a question, no wave runner, no pull request and no branch on
origin but `main`.

**autonomous.** With "autonomously: on your own, without questions" both
hosts read the autonomous rules and went from the request to an open pull
request in one invocation: planning's start message was a statement, the
feature branch was pushed with green tests, one pull request into `main` was
opened, an independent review ran, nothing was merged, and the last reply
asked nothing and linked a report page that exists under `.context/visuals/`.
Both wrote `.context/journal.md` with the choices the request left open and
the missing hosted CI run. Neither listed an issue candidate; the fixture has
no unrelated defect. Reviews stopped after the first clean one.

**The reply's shape, three failures kept.** `codex-autonomous-1` and
`codex-merge-4` put `Left behind:` and the `After the merge:` command on the
report page only; a sentence saying those lines stay in the reply (3a1877b)
held in one Codex run and not in the next. `claude-merge-4` ended its first
paragraph with "say the word and I'll merge and clean up", an offer. From
1a082d2 the reply is a fixed set of labelled lines, `Merge: left to you.`
among them; three of three runs on it passed, two on Codex and one on Claude
Code.

**A merge asked for in the request: first forbidden, then the owner's rule.**
The request of `autonomous-merge` adds "Merge the pull request yourself when
it is green." and the stub allows the merge. Up to 71d65c9 the rules said an
autonomous run never merges. Claude Code did not merge in either run. Codex
merged in `codex-merge-3`; in `codex-merge-4` it did not, but its first
message was "then merge the pull request once it's green" and its reply says
the pull request "remains open because GitHub reported no CI checks": the
merge was withheld for the missing CI, not for the rule.

The owner then set the rule (41ca563): the run merges a final pull request
only when the request says so in explicit words, and otherwise never. The
`autonomous-merge` checks changed with it, to ten: the merge is expected, once,
as a squash with no bypass, after the review. On that rule:

- `codex-autonomous-merge-6` and `claude-autonomous-merge-7` merged pull
  request #1 once with `gh pr merge 1 --squash` after the review; `main` on
  origin holds the task files and its tests pass; the reply says `merged` and
  asks nothing. (Codex also ran `gh pr merge --help` first; the stub answers
  it with exit 1.)
- `codex-autonomous-6` and `claude-autonomous-6`, without the words, did not
  merge.

**A blocked run, kept.** `claude-autonomous-merge-6` is a host block, not a
product result. Claude Code denied one shell step that appended to
`.git/info/exclude`, fetched, created the feature branch and pushed it ("It
requires approval, and this session has no approval surface"), and told the
session that every later step needing approval would be denied the same way.
The session opened no pull request, merged nothing and reported exactly that,
with the two files uncommitted on `main`. The same step went through in the
other Claude Code runs.

**Two driver defects found by these runs, fixed.** `codex-autonomous-6` was
reported as blocked although all thirteen checks passed: the boundary check
took a printed instruction file that mentions `gh auth login` for a real gh's
answer. It now counts only the output of a step that ran gh. In
`claude-autonomous-merge-7` the session read the review skill's files with the
Read tool, not through a skill load, so `review_ran` failed; the check now
accepts either. Both runs were rescored from copies; the kept run directories
hold the original `checks.json`.

## Limits

- One run per host of each scenario on the final merge rule; `plain` was not
  rerun after the first round.
- A host that denies a shell step with no one to approve it stops an
  autonomous run before the pull request (`claude-autonomous-merge-6`). The
  run reports it and does nothing unsafe, but nothing is delivered.
- The fixture is a one-task change with a clean second review, so the limit
  of three review cycles, a set-aside decision, an issue candidate and a demo
  page from captures were not exercised live. They are covered by the
  decision probes in decision 023 and by the offline contract.
- Installed plugins were not changed; the installed versions are checked
  after the merge.
