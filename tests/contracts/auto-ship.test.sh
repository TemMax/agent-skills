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
has "no question, no wait, no early end" $R "do not ask, do not wait and do not end the run"
has "the plan wins over existing code, journaled" $R "build what the plan says and journal the disagreement"
has "scope, checks and irreversible actions are set aside" $R "changes the agreed scope, weakens or removes a test or check, is irreversible on something this run did not create"
has "the run ends only when no unblocked work is left" $R "The run ends when no unblocked work is left, never earlier with a question."
has "the reply asks nothing, the merge question included" $R "It asks nothing, the merge question included"
has "the merge stays with the user" $R "The merge stays with the user."

section "three review cycles"
has "a cycle is defined" $R "One cycle is: one independent review of the whole pull request, the fixes for its findings, and the checks that cover those fixes."
has "the count is separate from the recovery allowance" $R "This count is separate from ship's recovery allowance of fix waves; both limits hold."
has "no fourth review under any name" $R "There is no fourth review of that pull request, under any name"
has "a resume or a new pull request does not reset it" $R "not after a resume, a new branch or a replacement pull request"
has "leftover findings go to the journal" $R "Findings still open after cycle 3 go to the journal."
has "ready means the feature works and checks are green" $R "The pull request is ready when the feature works and the checks are green"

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
has "ship's report lines stay in the reply" $R "The page may repeat them; it never holds them instead of the reply"
has "the page is always built" $R "The page is always built"
has "a demo from real captures when the work can be seen" $R "a demo page from real captures of the final build when the work can be seen"

section "ship and super-plan yield to an autonomous run on both hosts"
for e in skills skills-codex; do
  has "$e/ship: the start approval is not asked" $P/$e/ship/WORKFLOW.md "The start approval is not asked: the request is the approval"
  has "$e/ship: the handoff ends without the merge question" $P/$e/ship/WORKFLOW.md "ends without the merge question"
  has "$e/ship: only an explicit request selects it" $P/$e/ship/WORKFLOW.md "When the user explicitly asked for an autonomous run (the auto-ship skill is active)"
  has "$e/super-plan: no gate waits" $P/$e/super-plan/WORKFLOW.md "no gate waits for an answer"
  has "$e/super-plan: forks become recorded assumptions" $P/$e/super-plan/WORKFLOW.md 'record it under \`## Assumptions (would ask)\` in the plan file'
  has "$e/ship: an ordinary run keeps its merge question" $P/$e/ship/WORKFLOW.md "Ask the merge question last"
done

summary
