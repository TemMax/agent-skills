#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

R="plugins/orchestration/skills/multi-model/references"
CR="plugins/code-review/skills/critical-review"
one_line() { tr '\n' ' ' < "$1" | tr -s ' '; }

for f in orchestrator-opus-5-6 orchestrator-opus-5-5 orchestrator-fable-5-2; do
  check "$f does not route new work to the retired claude-sonnet-5-5" \
    "! grep -qF 'claude-sonnet-5-5' '$R/$f.md'"
done
check "the Opus 5.6 profile runs the session at high" \
  "grep -qF 'Run this orchestrator session at \`high\`' '$R/orchestrator-opus-5-6.md'"
check "the Opus 5.6 profile answers its overcaution: a rule names who asked for it" \
  "one_line '$R/orchestrator-opus-5-6.md' | grep -qF 'name who asked for it: the user, a file in the repository, or this skill.'"
check "the Opus 5.6 profile puts the user's decision above other agents" \
  "one_line '$R/orchestrator-opus-5-6.md' | grep -qF \"The user's word outranks any number of agents.\""
check "no file reads the grading result as unreported problems" \
  "! grep -rnE '14% of (three )?standard' plugins docs/decisions/026-opus-sonnet-5-6.md | grep -q ."
check "the Opus 5.5 seat sends untrusted content to Opus 5.6 unless retention forbids it" \
  "[ \$(grep -cE '^\| (Untrusted content that must|High-risk untrusted).*Opus 5\.6 executor .*where 30-day data retention is not possible' '$R/orchestrator-opus-5-5.md') -eq 2 ]"

check "fable-5-1 browser row routes to Opus 5.6 with card evidence" \
  "grep -F 'Live browser content without additional safeguards | Opus 5.6 |' '$R/orchestrator-fable-5-1.md' | grep -qF '1.9% vs Sonnet 5.6 10.8% and Opus 5.5 10.5%, known ones under 0.1% (5.6 card p. 96)'"
check "fable-5-1 browser row keeps the Fable-card citation as history" \
  "grep -F 'Live browser content without additional safeguards' '$R/orchestrator-fable-5-1.md' | grep -qF '0.28% against the documented Fable raw rate (p. 89)'"
check "fable-5-1 Fable-card mention of Sonnet 5 (p. 55) is untouched" \
  "grep -qF \"more often than Opus 5's or Sonnet 5's (p. 55)\" '$R/orchestrator-fable-5-1.md'"
check "opus-5 untrusted-content row routes to Opus 5.6 with card evidence and path advice" \
  "grep -F 'Anything reading untrusted external content' '$R/orchestrator-opus-5.md' | grep -F 'route to yourself or Opus 5.6 |' | grep -qF '2.0% / 1.9% (5.6 card p. 94); pass untrusted text by path'"

check "wave adapter verifier default is claude-sonnet-5-6" \
  "grep -F 'verifier: {' '$R/claude-wave-adapter.md' | grep -F 'this is the default' | grep -qF 'model: \"claude-sonnet-5-6\", effort: \"low\"'"
check "wave adapter executor example is claude-sonnet-5-6" \
  "grep -qF 'executor: { model: \"claude-sonnet-5-6\", effort: \"medium\" }' '$R/claude-wave-adapter.md'"
check "verdicts default verifier is claude-sonnet-5-6/low" \
  "grep -qF 'default \`claude-sonnet-5-6\`/\`low\`' '$R/verdicts.md'"

check "the reviewer profile and its dossier entry ship" \
  "[ -f '$CR/references/reviewer-opus-5-6.md' ] && grep -qxF '## Opus 5.6 as a reviewer of its own code' '$CR/references/reviewer-dossier.md'"
check "the reviewer dossier says every noticed problem is reported" \
  "one_line '$CR/references/reviewer-dossier.md' | grep -qF 'put every problem the analysis reached into the findings table or into the report as rejected, with the reason.'"

D="$R/model-dossiers.md"
check "the dossier has both 5.6 entries" \
  "grep -q '^## Opus 5.6 (default heavy executor' '$D' && grep -qF '## Sonnet 5.6 (the default executor — \`claude-sonnet-5-6\`)' '$D'"
check "the dossier marks the 5.5 entries as retired and no-retention" \
  "grep -qF '## Sonnet 5.5 (retired route — history; \`claude-sonnet-5-5\`)' '$D' && grep -qF '## Opus 5.5 (route only without 30-day data retention — \`claude-opus-5-5\`)' '$D'"
check "the live Haiku 5.5 entry names no retired neighbour as a route" \
  "! sed -n '/^## Haiku 5.5 /,/^## Haiku 4.5 /p' '$D' | grep -qE '→ Sonnet 5\.5|stays on (Sonnet|Opus) 5\.5'"
check "no unfilled placeholder is left in the plugins" \
  "! grep -rn '@@[A-Z0-9_]*@@' plugins | grep -q ."

summary
