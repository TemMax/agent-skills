#!/usr/bin/env bash
# auto-ship is ship run on the user's explicit word that the run is autonomous:
# nothing is asked, the start approval and the merge question included; what
# stays open goes to a journal; reviews stop after three cycles; bugs outside
# the feature become issue candidates; the run cleans up and reports on a page.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

P=plugins/orchestration
R=$P/skills/auto-ship/WORKFLOW.md
one_line() { tr '\n' ' ' < "$1" | tr -s ' '; }
has() { check "$1" "one_line $2 | grep -qF -- \"$3\""; }

section "both entrypoints trigger only on the explicit word and reach the shared rules"
for e in skills skills-codex; do
  F=$P/$e/auto-ship/SKILL.md
  has "$e: description starts with the explicit request" $F "description: 'Use only when the user explicitly asks for an autonomous delivery run"
  has "$e: description rules out a plain ship request" $F "Do not use for a ship request without such a word"
  has "$e: absence of the user selects nothing" $F "the user being away, late or silent selects nothing"
  has "$e: the word may come mid-run" $F "The word may come at the start or in the middle of a ship run."
  check "$e: entry stays small" "[ \$(wc -c < $F) -lt 5000 ]"
  check "$e: the shared rules are reachable from the entry" "python3 tests/lib/skill-source.py $F | grep -qF 'At most 3 review cycles per pull request'"
done
check "the rules are the same on both hosts" "cmp -s $P/skills/auto-ship/WORKFLOW.md $P/skills-codex/auto-ship/WORKFLOW.md"

section "nothing is asked"
has "the request is the start approval" $R "The user's request for an autonomous run is the approval to start, so no approval is asked"
has "forks are recorded as assumptions and in the journal" $R 'recorded in the plan under \`## Assumptions (would ask)\` and in the journal'
has "premium models keep their authorization rule" $R "a premium model is used only with the authorization ship already requires"
has "no question, no wait, no early end" $R "Do not ask, do not wait and do not end the run."
has "every ask, wait and stop is covered" $R "says to ask the user, wait for the user's word, or stop and hand a decision to the user"
has "deciding needs a clearly reversible choice" $R "only when the choice is clearly easy to reverse and stays inside the agreed scope"
has "set aside is the default" $R "**Set it aside** in every other case"
has "no approval the user did not give" $R "Never pass an approval the user did not give"
has "the user's uncommitted work is not touched" $R "touches the user's uncommitted work (no stash, no commit of it)"
has "an unasked merge is set aside" $R "is a merge of a final pull request that the request did not ask for in explicit words"
has "a mid-run word continues, never restarts" $R "continue from the current stage with the existing plan, branch and pull request, and never restart"
has "everything blocked is reported" $R "When everything is blocked, the report says so"
has "the plan wins over existing code, journaled" $R "build what the plan says and journal the disagreement"
has "scope and checks are set aside" $R "changes the agreed scope, or weakens or removes a test or check"
has "the run ends only when no unblocked work is left" $R "The run ends when no unblocked work is left, never earlier with a question."
has "the reply asks nothing and offers nothing" $R "It asks nothing and offers nothing: no merge question"
has "every label is in every report" $R "every label is present in every report"
has "the merge needs explicit words in the request" $R "This run merges a final pull request only when the request said so in explicit words"
has "only a ready pull request is merged" $R "each pull request that is ready by rule 3 is merged by ship's merge rules"
has "without the words it never merges" $R "Without such words this run never merges a final pull request, whatever else the request says"
has "do everything is not a word to merge" $R "are not words to merge"
has "the merge stays with the user" $R "The merge stays with the user: without explicit words to merge in the request"

section "three review cycles"
has "a cycle is defined" $R "One cycle is: one independent review of the whole pull request, the fixes for its findings, and the checks that cover those fixes."
has "the count is separate from the recovery allowance" $R "This count is separate from ship's recovery allowance of fix waves; both limits hold."
has "no fourth review under any name" $R "There is no fourth review of that pull request, under any name"
has "a resume or a new pull request does not reset it" $R "not after a resume, a new branch or a replacement pull request"
has "leftover findings go to the journal" $R "Findings still open after cycle 3 go to the journal."
has "ready needs a review, a working feature and green checks" $R "The pull request is ready when at least one independent review ran, the feature works and the checks are green, the hosted ones of ship's Stage 3 step 7 included."
has "a missing review is said and is not ready" $R 'the reply carries ship'"'"'s line \`independent review not performed\`'
has "fixes are reviewed again until cycle 3" $R "After a cycle's fixes, review again, unless that was cycle 3."
has "the count lives in the plan file" $R 'in the plan file under \`## Review cycles\`'
has "journal and page are ignored, never committed" $R "The journal and the report page are never committed."
has "worktrees and records go only through the cleanup command" $R "are removed only by multi-model's cleanup command, never by hand, and run records stay until the merge"

section "testing, issue candidates, journal, cleanup, report"
has "the feature is run for real on the final commit" $R "run the feature for real, the way its user reaches it"
has "a failed build is not a reason to skip" $R "is diagnosed and retried, not a reason to skip"
has "outside bugs are not fixed and no issue is created" $R "is not fixed here, however small the fix, and no issue is created"
has "issue candidate format" $R "title · where (file or screen) · what breaks and for whom · evidence or steps · the check that would prove a fix"
has "journal path" $R '\`.context/journal.md\` in the workspace'
has "journal entry format" $R "date · pull request · the question or finding · what is known, with evidence · what was done provisionally · what would settle it · recommendation"
has "journal holds no status" $R "No status, no notes, no record of finished work"
has "cleanup covers what the run created" $R "Remove what this run created and no longer needs"
has "cleanup never touches what the run did not create" $R "Never remove what this run did not create."
has "ship's report lines stay in the reply" $R "The page may repeat these lines; it never holds them instead of the reply."
for label in "Run for real:" "Not verified:" "Reviews:" "Open:" "Merge: left to you. | merged on your word:" "Runtime pass:" "Left behind:" "After the merge:" "Report:"; do
  check "the reply template has the line: $label" "grep -qF -- \"$label\" $R"
done
has "the page is always built" $R "The page is always built"
has "a demo from real captures when the work can be seen" $R "a demo page from real captures of the final build when the work can be seen"

section "ship and super-plan yield to an autonomous run on both hosts"
for e in skills skills-codex; do
  has "$e/ship: every ask, wait and stop yields" $P/$e/ship/WORKFLOW.md "says to ask the user, wait for the user's word, or stop and hand a decision to the user follows those rules instead"
  has "$e/ship: the rules are loaded when missing" $P/$e/ship/WORKFLOW.md "load that skill's rules first if they are not in context"
  has "$e/ship: autonomy alone is not the word to merge" $P/$e/ship/WORKFLOW.md "are not that word"
  has "$e: the entry says when the run merges" $P/$e/auto-ship/SKILL.md "merges a final pull request only when the request says so in explicit words; otherwise never"
  has "$e/ship: merge only on explicit words, only when ready" $P/$e/ship/WORKFLOW.md "only when the request said so in explicit words, and then only one that is ready; otherwise it never merges"
  has "$e: the word is about how the agent runs" $P/$e/auto-ship/SKILL.md "The word must describe how the agent runs, not who reviews or merges"
  has "$e/ship: the start approval is not asked" $P/$e/ship/WORKFLOW.md "The start approval is not asked: the request is the approval"
  has "$e/ship: the handoff ends without the merge question" $P/$e/ship/WORKFLOW.md "ends without the merge question"
  has "$e/ship: only an explicit request selects it" $P/$e/ship/WORKFLOW.md "When the user explicitly asked for an autonomous run (the auto-ship skill is active)"
  has "$e/super-plan: no gate waits" $P/$e/super-plan/WORKFLOW.md "no gate waits for an answer"
  has "$e/super-plan: forks become recorded assumptions" $P/$e/super-plan/WORKFLOW.md 'record it under \`## Assumptions (would ask)\` in the plan file'
  has "$e/ship: an ordinary run keeps its merge question" $P/$e/ship/WORKFLOW.md "Ask the merge question last"
done

summary
