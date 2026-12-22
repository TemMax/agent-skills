#!/usr/bin/env bash
# Places that state one rule must state the same rule as the code and as each other.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

O=plugins/orchestration
one_line() { tr '\n' ' ' < "$1" | tr -s ' '; }

section "ship: what follows a stopped wave"
for f in $O/skills/ship/WORKFLOW.md $O/skills-codex/ship/WORKFLOW.md; do
  check "$f: a first failed gets its continuation before a stop" \
    "one_line '$f' | grep -qF 'a task stopped as \`failed\` first gets its one continuation on the same code'"
  check "$f: no step sends the first failed straight to the user" \
    "! one_line '$f' | grep -qF '\`failed\`/\`error\` → stop'"
  check "$f: an environment fix recovers a committed candidate with --resume-from" \
    "[ \"\$(one_line '$f' | grep -oE 'relaunch the wave[^.;]*--resume-from. when every task left[^.;]*' | wc -l)\" -eq 2 ]"
  check "$f: a wave where only some tasks committed is kept, not reset" \
    "one_line '$f' | grep -qF 'Keep everything and stop with what each branch holds'"
done
check "Codex ship never resets after an environment fix without a condition" \
  "! one_line $O/skills-codex/ship/WORKFLOW.md | grep -qE 'sandbox roots\), \`--reset\`|re-run the wave after \`--reset\`'"

section "a missing paste under a green verifier run"
for f in $O/skills/multi-model/WORKFLOW.md $O/skills-codex/multi-model/WORKFLOW.md; do
  check "$f: it counts only when the command was red, as in the runners" \
    "one_line '$f' | grep -qE 'Missing pasted evidence (bounces|is a violation) only when the command was red'"
  check "$f: the contract block carries the exception too" \
    "one_line '$f' | grep -qF 'violation in its own right, unless the verifier ran the command itself and it was green'"
  check "$f: the claim rule carries the exception" \
    "one_line '$f' | grep -qF 'violation, unless the verifier ran that command itself and it was green'"
done

section "example plans follow the ladder rule"
python3 - <<'PY'
import json, re, sys
bad = []
for path in ('skills/multi-model', 'skills/super-plan', 'skills-codex/multi-model', 'skills-codex/super-plan'):
    text = open(f'plugins/orchestration/{path}/WORKFLOW.md').read()
    blocks = re.findall(r'```json wave-plan\n(.*?)\n *```', text, re.S)
    if not blocks:
        bad.append(f'{path}: no example plan')
    for block in blocks:
        for wave in json.loads(block)['waves']:
            for task in wave['tasks']:
                # Claude's runner fills in a missing ladder; Codex reads it as no escalation.
                model, ladder = task['executor']['model'], task.get('ladder')
                if ladder == [] or (model == 'gpt-6-luna' and ladder != ['gpt-6.2-sol']):
                    bad.append(f'{path}: {model} has the ladder {ladder}')
print('\n'.join(bad))
sys.exit(bool(bad))
PY
expect "no example plan switches escalation off" "0" "$?"

section "critical-review: the whole pull-request conversation"
for f in plugins/code-review/skills/critical-review/PR.md plugins/code-review/skills-codex/critical-review/PR.md; do
  check "$f: review verdicts are read past the first page" \
    "grep -qF \"gh api --paginate 'repos/{owner}/{repo}/pulls/<n>/reviews?per_page=100'\" '$f'"
  check "$f: a thread longer than one query is read whole, page by page" \
    "one_line '$f' | grep -qE 'node\(id:.id\)\{ \.\.\. on PullRequestReviewThread\{ comments\(first:100, after:.endCursor\)\{ totalCount pageInfo\{hasNextPage endCursor\}'"
done

summary
