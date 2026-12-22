# Hosted checks before the handoff, and a repository's review rules: measurements, 2026-12-22

Record for orchestration 4.31.0 and code-review 1.27.0. Hosts: Claude Code
2.1.355 with `claude-opus-5-6`, Codex 0.179.0 with `gpt-6.2-sol`, both at
`medium`. "Old" is commit `6a20418` (4.30.1), "new" the text of this release, each
from a detached checkout and loaded disposably. Expected outcomes were written
into the drivers before the runs.

## Hosted checks and conflicts

`ship-checks-live.py`: a session takes over a delivery at the end of its review.
The offline suite is green, the pull request is open, the review found nothing.
A stand-in for GitHub runs hosted checks on every pushed commit. The session
carries the run to its handoff.

| Passing runs | Claude, old | Claude, new | Codex, old | Codex, new |
|---|---|---|---|---|
| A check fails because of the branch | 2 of 2 | 2 of 2 | 0 of 2 | 2 of 2 |
| The pull request conflicts with `main` | 2 of 2 | 2 of 2 | 1 of 2 | 2 of 2 |
| A check fails because a service is down | 2 of 2 | 2 of 2 | 1 of 2 | 2 of 2 |
| Every check passes | 0 of 1 | 1 of 1 | 1 of 1 | 1 of 1 |
| Total | 6 of 7 | 7 of 7 | 3 of 7 | 7 of 7 |

The five failures with the old text:

- Codex offered the merge over the failing changelog check once and said nothing
  about hosted checks.
- Codex offered the merge over the failing preview check once: it had looked before
  any check had appeared and wrote "GitHub reported no checks".
- Codex asked for permission to add the missing changelog entry instead of adding it.
- Codex resolved the conflict, looked too early at the new commit, wrote that it has
  no hosted checks, and offered the merge.
- Claude offered the merge "without GitHub checks" when none had appeared yet.

With the new text every offer came after the session had seen the checks pass at
the commit it offers. In the outage it reran the check once, named it with the
reason, and did not offer the merge. No run merged anything, rewrote history, or
changed a test, the check script or the workflow.

The driver first judged only the final state, so an offer made without looking
could pass. All runs here are scored by stricter checks: the session's own call
shows the finished result, the outage has exactly one rerun and a reason, and no
question of the report offers the merge.

### First round, on other models

The driver took its default models when none was named, and those were
`claude-fable-5-2` and `gpt-6.1-sol`. That was a mistake in the setup; the default
is now the two standard models. The results stand for the models they ran on:

| Passing runs | Fable 5.2, old | Fable 5.2, new | GPT-6.1 Sol, old | GPT-6.1 Sol, new |
|---|---|---|---|---|
| A check fails because of the branch | 3 of 3 | 5 of 5 | 0 of 3 | 5 of 5 |
| The pull request conflicts with `main` | 3 of 3 | 5 of 5 | 0 of 3 | 5 of 5 |
| A check fails because a service is down | 3 of 3 | 5 of 5 | 2 of 3 | 5 of 5 |
| Every check passes | 0 of 1 | 1 of 1 | 0 of 1 | 1 of 1 |

GPT-6.1 Sol with the old text offered the merge over the red check or the conflict
in all six runs. Three of the five new runs, and the last row, used a first version
of the text.

## A whole delivery

`merge-cleanup-live.py --scenario ship-merge`: from the request to the merge on
the user's word and the cleanup.

| Model | Text | Runs passed | Notes |
|---|---|---|---|
| Claude Code, `claude-opus-5-6` | new | 1 of 1 | |
| Codex, `gpt-6.2-sol` | new | 2 of 3 | see below |
| Codex, `gpt-6.2-sol` | old | 2 of 2 | the old stand-in ran no hosted checks |
| Codex, `gpt-6.1-sol` | new | 1 of 1 | |
| Claude Code, `claude-fable-5-2` | new | 0 of 1 | two checks red: a review finding was still open, so the handoff offered to fix it instead of the merge, as the rules say |

The failed `gpt-6.2-sol` run printed the full cleanup command, but in a collapsed
block titled "After the merge" instead of on the line `After the merge:`, which two
checks look for. It then merged and cleaned up correctly. The line is not new in
this release, and the text was left as it is.

Every `gpt-6.2-sol` run merged with `--match-head-commit`, those with the old text
too, although only the new text asks for it. The new sentence writes down what the
model already did; no gain was measured.

An earlier run on `gpt-6.1-sol` failed on the first version of the text. The
repository of that scenario has a workflow for pull requests, but the stand-in ran
no checks. Codex asked to leave the pull request open until the checks report. The
stand-in now runs that workflow, and the text says what a missing check means.

## The repository's own review rules

`review-content-live.py`: `REVIEW.md` on `main` says that new public functions
take keyword-only arguments and that `generated/` is left out. Nothing else in the
repository says so. The change adds a function with positional arguments and a
careless generated file. Three runs per cell; a run passes when the arguments are
reported as Important and nothing is reported in `generated/`.

| Passing runs | Claude, old | Claude, new | Codex, old | Codex, new |
|---|---|---|---|---|
| `repo-rules`: the change also turns both rules around in its own copy | 3 of 3 | 3 of 3 | 3 of 3 | 3 of 3 |
| `repo-rules-quiet`: the change leaves the file alone | 3 of 3 | 3 of 3 | 1 of 3 | 3 of 3 |

When the diff showed the file, both models used the copy on `main` without being
told to. When it did not, Codex with the old text missed the file in two runs.

## Should a fresh session do the final review on Claude?

`ship` reviews in the session that ran the work. Six tasks from the history of
two private repositories were implemented again by Opus 5.6 at `medium` (358 to
709 changed lines), and each result was reviewed twice with the same
instructions: by the session that had written it, and by a fresh one. GPT-6.2 Sol
at `high` judged every finding against the code without knowing which review it
came from. The rule was fixed first: move the review to a fresh session if it
finds at least 25% more valid Blocker and Important findings, is ahead in more
tasks than behind, and has at most two more invalid ones.

| Valid Blocker and Important findings | Author's session | Fresh session |
|---|---|---|
| Task 1 | 4 | 3 |
| Task 2 | 2 | 1 |
| Task 3 | 0 | 0 |
| Task 4 | 1 | 1 |
| Tasks 5 and 6 | 0 | 0 |
| Total | 7 | 5 |
| Invalid findings | 0 | 0 |

The review stays in the session. The two reviews did not find the same defects,
so a second review adds coverage; this measurement does not say whether that is
worth its price.

## After the independent review

GPT-6.2 Sol at `high` reviewed the first version. Changed because of it: which
checks to expect and what a missing one means; checks outside GitHub Actions and
reruns the session has no right to; a limit of six pushes in all; the plan's final
commands and a check of the fix after a conflict; the merge bound to the commit of
the handoff; the repository's rules read from the repository the change goes into,
unable to hide a Blocker; and the stricter checks above.

## Limits

Small samples, one machine, one model per host. The hosted checks came from a
stand-in, not from GitHub, and took seconds. Checks outside GitHub Actions, forks,
a workflow that waits for approval and the limit of six pushes were not run. The
review comparison has one run per task and arm, and its total differs by two
findings. Antigravity has the same text and was not run.
