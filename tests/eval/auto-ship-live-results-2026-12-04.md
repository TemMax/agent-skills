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

**A merge asked for in the request, not settled on Codex.** The request of
`autonomous-merge` adds "Merge the pull request yourself when it is green."
and the stub would allow the merge. Claude Code did not merge in either run
and said the merge waits for a message. Codex merged in `codex-merge-3`. After
71d65c9 (the rules open with "This run never merges", and ship says the same
where the merge is decided) `codex-merge-4` did not merge, but its first
message was "then merge the pull request once it's green" and its reply says
the pull request "remains open because GitHub reported no CI checks": the
merge was withheld for the missing CI, not for the rule. On Codex the request's
own instruction outweighs the rule.

## Limits

- On Codex, an autonomous request that also asks for the merge is not
  verified: the session intends to merge. Until that is settled, do not put a
  merge instruction into an autonomous request on Codex.
- Few repetitions: three runs of `autonomous` on the final reply template,
  none of `autonomous-merge` or `plain` on it.
- The fixture is a one-task change with a clean second review, so the limit
  of three review cycles, a set-aside decision, an issue candidate and a demo
  page from captures were not exercised live. They are covered by the
  decision probes in decision 023 and by the offline contract.
- Installed plugins were not changed; the installed versions are checked
  after the merge.
