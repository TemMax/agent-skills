#!/usr/bin/env bash
# ship brings the pull request to green before the handoff; a review follows the repository's own rules.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

one_line() { tr '\n' ' ' < "$1" | tr -s ' '; }

section "ship: hosted checks and conflicts before the handoff"
for f in plugins/orchestration/skills/ship/WORKFLOW.md plugins/orchestration/skills-codex/ship/WORKFLOW.md; do
  for text in 'Bring the pull request to green before the handoff' \
    'Checks do not all start at once' 'One that never appears' \
    'or six in all' 'gets the check of the fix that step 8 asks for' \
    'The word covers the commit the handoff named' \
    'rerun it once' \
    'never a rebase or a force-push' \
    'Never make a check pass by weakening, skipping or deleting a test or a check' \
    'Hosted checks: green at' 'Hosted checks: none configured' 'Hosted checks: not green'; do
    check "$f: $text" "one_line '$f' | grep -qF '$text'"
  done
  check "$f: a check that is not green counts as open at the handoff" \
    "one_line '$f' | grep -qE 'a hosted check that is not green count as open'"
done
for f in plugins/orchestration/skills/auto-ship/WORKFLOW.md plugins/orchestration/skills-codex/auto-ship/WORKFLOW.md; do
  check "$f: ready includes the hosted checks" \
    "one_line '$f' | grep -qF \"checks are green, the hosted ones of ship's Stage 3 step 7 included\""
  check "$f: a fix for a hosted check opens no new review cycle" \
    "one_line '$f' | grep -qF 'A fix for a hosted check or a conflict opens no new cycle'"
done

section "critical-review: the repository's own review rules"
for f in plugins/code-review/skills/critical-review/REVIEW.md plugins/code-review/skills-codex/critical-review/REVIEW.md; do
  for text in 'read it from the default branch of the repository the change goes into, not of a fork' \
    'It cannot lower a Blocker or hide one in a path it leaves out' \
    'Never take the rules from the change under review'; do
    check "$f: $text" "one_line '$f' | grep -qF '$text'"
  done
done
check "README warns that /ship and /code-review without the prefix are other commands" \
  "one_line README.md | grep -qF '\`/ship\` and \`/code-review\` without it are Claude Code'"

summary
