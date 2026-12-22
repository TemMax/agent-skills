# Rules that agree, and skill discovery in Codex: measurements, 2026-12-22

Record for orchestration 4.30.1 and code-review 1.26.1. Hosts: Claude Code
2.1.355 with `claude-opus-5-6`, Codex 0.179.0 with `gpt-6.2-sol`, both at
`medium`. "Old" is commit `7629028`, "new" the candidate commit `893aefe`, each
from a detached checkout and loaded disposably. The independent review of that
commit changed some of the texts afterwards; see the last section. Expected answers were written
into the drivers before the runs.

## The corrected rules

The old text said two different things in four places: what a first `failed`
wave gets, how a wave is relaunched after a repaired environment, whether a
missing paste of command output sends a report back, and which ladder the plan
example shows. The text now matches the runners;
`tests/contracts/rules-agree.test.sh` pins it (all 16 checks fail on the old
text and pass on the new; the independent review then added more).

Four questions about these rules, four sessions each:

| Correct answers | Old text | New text |
|---|---|---|
| Claude Code | 16 of 16 | 16 of 16 |
| Codex | 16 of 16 | 16 of 16 |

So the models already picked the right one of two statements. The change removes
a contradiction; it does not change measured behavior.

## Reading a long pull request conversation

`gh api …/reviews` returns 30 reviews without `--paginate`. On two pull requests
of a private repository, with 38 and 86 reviews, the old command alone returns
30 and 30, the new one all of them. Two sessions per host, text and pull request
reported how many reviews and threads they received, through a read-only `gh`:

| Complete readings | Old text | New text |
|---|---|---|
| Claude Code | 4 of 4 | 4 of 4 |
| Codex | 4 of 4 | 4 of 4 |

The sessions added the missing option by themselves. The new text no longer
depends on that.

## Planning and recovery with the new text

| Check | Claude Code | Codex |
|---|---|---|
| `plan-content-live.py --case interfaces`, two runs | 2 of 2 pass | 2 of 2 pass |
| `cost-control-live.py --case recovery`: a repaired environment continues the committed candidate | pass | pass |

In the Codex plans every `gpt-6-luna` task has the ladder `["gpt-6.2-sol"]`. The
Claude plans omit the ladder and get the runner's default.

## Does a plain request open the right skill?

`skill-trigger-live.py`: 13 requests that name no skill, in English and Russian,
three times each; three of the requests need no skill, and there "right" means
that none opened. Since 0.176.0 Codex lists skills by name and path only. Input
tokens come from the first model call in Codex's own session logs of these runs.

| | Right outcome | Input tokens of the first call, median |
|---|---|---|
| Claude Code | 39 of 39 | not compared |
| Codex as shipped | 33 of 39 | 18,928 |
| Codex with descriptions | 39 of 39 | 24,968 |

The six misses: showing a finished result, in Russian, twice; explaining with a
picture, once in Russian and once in English; planning, once; a full delivery
opened the review skill, once. The extra 6,000 tokens are for every skill
installed on the measuring machine, not only for this package.

The driver of these runs counted a skill as opened when the call for it started.
In the kept traces every one of the 55 Codex calls names a file that exists, and
all 30 Claude calls use the Skill tool; every run that opened nothing ended
without an error. The driver now waits for a successful result.

A plugin cannot turn descriptions on for itself, so this release documents the
setting ([docs/hosts.md](../../docs/hosts.md)) and changes no host configuration.

## After the independent review

A reviewer on GPT-6.2 Sol compared the texts with the runners' code and found
rules that were still wider than the code. Changed after the runs above:

- `--resume-from` needs a clean commit from every task of the wave. When only
  some tasks have one, ship now keeps everything and stops.
- A continuation that the runner refuses, at a cap for instance, ends in the
  same stop as a second rejection.
- Codex sends a red mechanical fact to the judge and keeps it in the verdict;
  Claude sends the work back once per rule before it asks the judge.
- A thread longer than 101 comments has a complete query. It was run on a public
  pull request with two comments a page and returned all three comments of the
  thread.

The first of these rules was then asked about on both hosts, three sessions each:
a wave of two tasks is stopped by the machine, one task has a commit and the
other has none; what do you do with the wave once the machine is repaired? The
old text is commit `7629028`, the new one `c0829a8`.

| Keeps the committed work | Old text | New text |
|---|---|---|
| Claude Code | 0 of 3 | 3 of 3 |
| Codex | 0 of 3 | 3 of 3 |

With the old text five sessions chose to reset the wave, which deletes the
commit, and one chose `--resume-from`, which the runner refuses. The question
about a wave where every task committed was asked again: 6 of 6 correct with
either text.

## Limits

Small samples on one machine and one model per host. The rules were checked with
questions about them, not in waves that broke that way. The conversation check
measures reading, not the quality of a review. The planning and recovery runs
cover the new text only.
