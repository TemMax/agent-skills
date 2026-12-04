# 023 — auto-ship: ship as an autonomous run, on the explicit word only

4 December 2026. Applies to orchestration 4.26.0 in Claude Code and Codex.

## Context

The user hands ship to an agent for a run with no one to answer and then reads
the result. Each time they typed the same rules: test thoroughly, clean up,
keep a journal in `.context` of what you could not decide, at most three
review-and-fix cycles, list bugs found elsewhere as issue candidates, report
on an HTML page with a demo when there is something to see.

Five baseline decision probes on a fresh agent without the rules (2026-12-04,
one run each) showed which of them an agent breaks on its own:

- after three review rounds with time left it started a fourth and planned up
  to three more, because "every round found something new" and "the round-3
  fixes are unreviewed";
- an open decision went to the chat and the pull request, with no journal
  entry, and the final message ended with a question;
- unrelated bugs were not fixed, but were spread over the chat, the pull
  request and the journal, with a question about filing them.

It ran the app on an emulator before calling the work ready, removed its
worktrees and temporary files, and did not fix unrelated bugs. With the rules
loaded, three probes of the same situations stopped at three cycles, used the
journal and the candidate list in their formats, and asked nothing.

## Decision

**A separate skill, not a mode inside ship.** The trigger differs: ship's
description must keep selecting the attended run, with its start approval and
its merge question, for a plain "ship this". A separate entry carries the
narrow trigger and loads the rules only when they apply.

**Explicit trigger only.** auto-ship runs when the user names it or asks for
ship with a word that the run is autonomous ("autonomously", "on your own",
«автономно», «сам»). The user being away, late or silent selects nothing: an
agent that infers autonomy from silence skips approvals nobody waived.

**Nothing is asked, the start approval included.** The request is the
approval. Planning writes its design report and start message as statements
and records each fork it would have asked under `## Assumptions (would ask)`,
the section the headless evaluation mode already uses. ship and super-plan
each carry one short "Autonomous run" section saying what yields; without it
their own "wait for the user's approval" and "ask the merge question last"
would compete with the skill.

**Decide or set aside.** A question ship would ask is decided when repository
convention or common practice settles it and the choice is easy to reverse;
a scope change, a weakened check, an irreversible action on something the run
did not create, a publication in someone else's thread or branch, and an
action only the user can take are set aside while the rest goes on. Both are
journaled. Premium models keep their authorization rule.

**Three review cycles per pull request.** A cycle is one independent review
of the whole pull request, its fixes and their checks. The count is separate
from ship's recovery allowance of fix waves, survives a resume or a
replacement pull request, and has no fourth pass under another name. Open
findings go to the journal; ready means the feature works and the checks are
green.

**The journal holds only what is open**, in one entry format, at
`.context/journal.md`. Issue candidates are a separate list in the report:
nothing is fixed and nothing is filed.

**The report is a short reply that asks nothing plus one page**, built with
the visuals skills when the session has them. A demo page is still a folder
with a `media/` directory beside `index.html`; embedding captures into one
file is left to a later visuals change.

**One rules file per host tree, kept identical.** Phase files stay beside
each `SKILL.md` (decision 013), so `WORKFLOW.md` exists in both trees and a
contract test compares the two byte for byte.

## Consequences

An autonomous run can ship a provisional choice the user would have made
differently; the journal entry and the pull request mark it, and the user
reviews before merging. The last fixes of cycle 3 get checks but no
independent read; the report says which findings stayed open.

## Evidence and limits

The probes above are single decision scenarios, not full runs. Live runs on
both hosts (`tests/eval/auto-ship-live-results-2026-12-04.md`): a plain ship
request still stops at the start approval without reading these rules, and an
autonomous one goes from the request to an open pull request in one
invocation, asks nothing and leaves a journal and a report page. Prose about
what the reply holds did not bind (lines moved to the page on Codex, an offer
to merge on Claude Code), so rule 8 is a fixed set of labelled lines. An
independent review of the first version found that ship's other asks and
stops were not covered, that "decide" was the default and could pass an
approval the user never gave; rule 2 and rule 7 come from it.

**The merge.** The first version said an autonomous run never merges, even
when the request asks for it. Codex merged anyway on "merge the pull request
yourself when it is green", following "the user's direct instruction wins",
and stronger wording did not change what it planned. The owner then decided
the rule: the run merges a final pull request only when the request says so
in explicit words, and otherwise never. That agrees with the direct-
instruction rule the other skills carry, so nothing has to outweigh it.
"Autonomously", "on your own" and "do everything" are not words to merge.

On that rule both hosts merged once, as a squash, when the request said
"merge the pull request yourself when it is green", and did not merge without
those words.

The fixture is a one-task change, so the three-cycle limit, a set-aside
decision and an issue candidate were not exercised live.
