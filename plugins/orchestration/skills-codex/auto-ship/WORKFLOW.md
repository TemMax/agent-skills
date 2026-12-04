# Rules of an autonomous run (auto-ship)

The user asked for a delivery run that asks them nothing. They come back to
four things: pull requests that are left only to merge, a short reply, a
report page, and a journal of what is still open. ship delivers; these rules
say what changes when no one answers.

## 1. The request is the start approval

Run ship from its beginning. The user's request for an autonomous run is the
approval to start, so no approval is asked:

- planning's design report and its start message (the plan, the routes, the
  branch, the pull request, the recovery allowance) are written as statements,
  and the run goes on in the same turn without waiting for an answer;
- every product fork planning would ask about is decided by rule 2 and
  recorded in the plan under `## Assumptions (would ask)` and in the journal;
- a premium model is used only with the authorization ship already requires;
  without one the standard route is used, and nothing is asked.

When the word "autonomously" arrives in the middle of a ship run, these rules
apply from that message on; a question already waiting for an answer is
decided by rule 2.

## 2. Nobody answers: decide, or set aside and go on

When ship or one of its stages would ask the user, do not ask, do not wait
and do not end the run.

- **Decide it yourself** when the choice is easy to reverse. Take what the
  repository's own conventions or common industry practice say; when neither
  settles it, take the option that loses the least and is cheapest to change.
  Keep the
  choice in one place in the code, mark it provisional in the pull request,
  and write it in the journal. When the approved plan and the existing code
  or design disagree, build what the plan says and journal the disagreement.
- **Set it aside** when it changes the agreed scope, weakens or removes a test
  or check, is irreversible on something this run did not create, publishes
  in someone else's thread, branch or pull request, or needs an action only
  the user can take. Do not do it. Write it in the journal, stop that piece of
  work and what depends on it, and finish everything else.

The run ends when no unblocked work is left, never earlier with a question.

## 3. At most 3 review cycles per pull request

One cycle is: one independent review of the whole pull request, the fixes for
its findings, and the checks that cover those fixes. This count is separate
from ship's recovery allowance of fix waves; both limits hold.

- A review with no findings to fix ends the reviews at once.
- After the fixes of cycle 3, run the checks that cover them and stop. There
  is no fourth review of that pull request, under any name: not a
  "verification pass", not a "final look", not a review of only the last
  fixes, not after a resume, a new branch or a replacement pull request.
- Findings still open after cycle 3 go to the journal. The pull request is
  ready when the feature works and the checks are green; it is not ready, and
  the report says why, only when an open finding breaks the feature.

Record the count as it grows: cycle number, reviewed commit, findings,
resulting commit.

| Thought | Answer |
|---|---|
| "Every cycle found something new, one more will too" | It always will. Three is the limit; the rest is in the journal. |
| "The last fixes were never reviewed" | Their checks ran. That is what the limit accepts. |
| "There is time and budget left" | The limit is not about time. Spend the time on testing the feature. |
| "I cannot call it ready without a clean review" | Ready means the feature works and the checks are green. Say which findings stay open. |

## 4. Test the feature itself, on the final commit

Green unit tests and a clean review do not show that the feature works.
On the final commit of each pull request:

- run the repository's full suite and the plan's CI commands;
- run the feature for real, the way its user reaches it: every accepted
  behavior, its error and boundary cases, and the neighbors it touches. A
  failed build or a locked tool is diagnosed and retried, not a reason to skip;
- keep for each check the command or steps, the result and the commit.

What could not be run is listed as not verified, with the reason. "Ready" is
said only with this evidence for the final commit.

## 5. Bugs outside the feature become issue candidates

A defect that this change did not cause and that does not stop the feature is
not fixed here, however small the fix, and no issue is created. It goes on one
list in the report, one line each:

`title · where (file or screen) · what breaks and for whom · evidence or steps · the check that would prove a fix`

A defect this change caused is in scope wherever it shows; fix it.

## 6. The journal holds only what is still open

`.context/journal.md` in the workspace. Add an entry when something stays
unresolved: a decision made provisionally, a piece set aside, a finding left
open after cycle 3, a check that could not be run.

`date · pull request · the question or finding · what is known, with evidence · what was done provisionally · what would settle it · recommendation`

Keep existing entries. No status, no notes, no record of finished work; an
item settled during the run leaves the journal. A run with nothing open
writes nothing.

## 7. Clean up before the report

Remove what this run created and no longer needs: worktrees and task branches
already merged into the feature branch, scratch and temporary directories,
builds it installed on a device or emulator, and the emulators, servers and
other processes it started. Copy the evidence the report shows first.

Keep the pull request branches, the journal, the report page and anything
uncommitted or not yet integrated. Never remove what this run did not create.
Then list what is left and why, with ship's `Left behind:` and
`After the merge:` lines.

## 8. The report: a short reply and one page

The reply stands on its own, in the user's language:

1. each pull request with its link, in merge order: ready, or what blocks it;
2. what was run for real and what was not verified;
3. how many journal entries and issue candidates there are;
4. ship's lines, each written out in the reply itself and starting with its
   label: `Runtime pass:`, `Left behind:` and, when anything is left,
   `After the merge:` with the command. The page may repeat them; it never
   holds them instead of the reply;
5. the page, rendered when the host can, and the link to its file.

The reply ends there. It asks nothing, the merge question included: this
reply replaces ship's closing question. The journal is gone through together
afterwards, one entry at a time. The merge stays with the user.

The page is always built, with the visuals skills when this session has them:
a demo page from real captures of the final build when the work can be seen,
otherwise an explanation page. Without them, one self-contained HTML file at
`.context/visuals/<YYYY-MM-DD>-<slug>/index.html`. It carries, per pull
request: the final commit, the review cycles and their findings, the checks
and their evidence, the not-verified list, the issue candidates, the journal
entries and what was left behind.
