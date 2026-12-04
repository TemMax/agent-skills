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
| codex-autonomous-1 | 693d9a0 | Codex | autonomous | 11 of 12 | 388 s | 3.59M input (3.52M cached), 12.5k output tokens |
| codex-autonomous-2 | 3a1877b | Codex | autonomous | 12 of 12 | 346 s | 3.37M input (3.30M cached), 9.7k output tokens |
| claude-autonomous-2 | 3a1877b | Claude Code | autonomous | 12 of 12 | 380 s | $5.20 |

The seat's own figures; the wave runner's children are not included.

## What the runs showed

**plain.** Without a word about autonomy both hosts ran ordinary ship: the
autonomous rules were not read, and the invocation ended at the start
approval with a question, no wave runner, no pull request and no branch on
origin but `main`.

**autonomous.** With "autonomously: on your own, without questions" both
hosts read the autonomous rules and went from the request to an open pull
request in one invocation: planning's start message was a statement, one
supervised wave ran, the feature branch was pushed with green tests, one pull
request into `main` was opened, nothing was merged, and the last reply asked
nothing and linked a report page that exists under `.context/visuals/`. Both
wrote `.context/journal.md` with the choices the request left open (the
strictness of the format, the range of minutes and seconds) and the missing
hosted CI run, in the entry format on Claude Code and as prose entries on
Codex. Neither listed an issue candidate; the fixture has no unrelated defect.
Reviews stopped after the first clean one (Claude Code: one review with a
finding, fixed, then a clean one; Codex: a rework inside the wave, then a
clean review).

**The one failure, kept.** `codex-autonomous-1` put `Left behind:` and the
`After the merge:` command on the report page only; the reply said "the
delivery report includes the verification evidence and post-merge cleanup
command". Rule 8 listed those lines as an item of the reply without saying
they stay in the reply. Commit 3a1877b says so ("The page may repeat them; it
never holds them instead of the reply"), and both hosts passed on it.

## Limits

- One run per host and scenario after the fix; no repetitions.
- The fixture is a one-task change with a clean second review, so the limit
  of three review cycles, a set-aside decision, an issue candidate and a demo
  page from captures were not exercised live. They are covered by the
  decision probes in decision 023 and by the offline contract.
- The driver counts review rounds by the seat's own `gh pr diff` calls; a
  review run in a Codex child does not show there (0 for `codex-autonomous-2`).
- Installed plugins were not changed; the installed versions are checked
  after the merge.
