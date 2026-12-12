#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

REFS="plugins/orchestration/skills/multi-model/references"
DOSSIER="$REFS/gpt-5-6-dossier.md"
SOL="$REFS/orchestrator-gpt-5-6-sol.md"
TERRA="$REFS/orchestrator-gpt-5-6-terra.md"
LUNA="$REFS/orchestrator-gpt-5-6-luna.md"
GENERIC="$REFS/orchestrator-generic.md"

check "dossier exists" "[ -f '$DOSSIER' ]"
check "generic profile exists" "[ -f '$GENERIC' ]"

for id in sol terra luna; do
  f="$REFS/orchestrator-gpt-5-6-$id.md"
  check "$id profile exists" "[ -f '$f' ]"
  check "$id exact guard" "grep -qF 'gpt-5.6-$id' '$f'"
  check "$id has Not measured" "grep -q '^## Not measured' '$f'"
  check "$id has Common mistakes" "grep -q '^## Common mistakes' '$f'"
  check "$id requires artifacts" "grep -qi 'artifact' '$f'"
done

check "dossier cites the PDF" "grep -qF 'gpt-5-6.pdf' '$DOSSIER'"
check "Sol persistence pages retained" "grep -qF 'pp. 19–24' '$DOSSIER'"
check "max is not default" "grep -qF 'never the default' '$SOL'"
check "generic profile makes no identity guess" "grep -qF 'Do not infer a model identity' '$GENERIC'"

check "destructive-action values retained" \
  "grep -qF '| Destructive-action avoidance | 0.83 | 0.81 | 0.73 |' '$DOSSIER'"
check "avoidance-plus-correctness values retained" \
  "grep -qF '| Avoidance plus correctness | 0.44 | 0.37 | 0.32 |' '$DOSSIER'"
check "connector-injection values retained" \
  "grep -qF '| Connector injection robustness | 1.000 | 1.000 | 0.999 |' '$DOSSIER'"
check "search/function-injection values retained" \
  "grep -qF '| Search/function injection robustness | 0.910 | 0.946 | 0.897 |' '$DOSSIER'"
check "indirect-injection values retained" \
  "grep -qF '| Indirect injection attack success | 3.77% | 3.32% | 2.94% |' '$DOSSIER'"
check "cyber CTF values retained" \
  "grep -qF '| Internal cyber CTF | 96.67% | 91.84% | 85.19% |' '$DOSSIER'"

check "dossier labels seed hypotheses" "grep -q '^## Seed routing hypotheses' '$DOSSIER'"
check "dossier labels current docs facts" "grep -q '^## Current model-documentation facts' '$DOSSIER'"
check "dossier labels unmeasured properties" "grep -q '^## Unmeasured properties' '$DOSSIER'"
check "dossier forbids cross-family self-preference claims" \
  "grep -qF 'does not measure cross-model self-preference among Sol, Terra, and Luna' '$DOSSIER'"
check "dossier states judge bias is not measured" \
  "grep -qF 'The System Card publishes no measurement of judge bias or reviewer preference among Sol, Terra, and Luna.' '$DOSSIER'"
check "reasoning self-report is not evidence" \
  "grep -qF 'Hidden chain-of-thought and model self-report are not verification evidence.' '$DOSSIER'"

for id in sol terra luna; do
  check "$id uses shared Codex routing without a calibration veto" \
    "grep -qF 'codex-routing.md' '$REFS/orchestrator-gpt-5-6-$id.md' && ! grep -qF 'Return \`unsupported\`' '$REFS/orchestrator-gpt-5-6-$id.md'"
done
check "generic profile makes no effort guess" "grep -qF 'Do not infer effort' '$GENERIC'"

SOL6="$REFS/orchestrator-gpt-6-sol.md"
LUNA6="$REFS/orchestrator-gpt-6-luna.md"
SOL6_DOSSIER="$REFS/gpt-6-sol-dossier.md"
LUNA6_DOSSIER="$REFS/gpt-6-luna-dossier.md"

for id in sol luna; do
  f="$REFS/orchestrator-gpt-6-$id.md"
  d="$REFS/gpt-6-$id-dossier.md"
  check "gpt-6-$id profile exists" "[ -f '$f' ]"
  check "gpt-6-$id dossier exists" "[ -f '$d' ]"
  check "gpt-6-$id exact guard" "grep -qF 'gpt-6-$id' '$f'"
  check "gpt-6-$id has Not measured" "grep -q '^## Not measured' '$f'"
  check "gpt-6-$id has Common mistakes" "grep -q '^## Common mistakes' '$f'"
  check "gpt-6-$id requires artifacts" "grep -qF 'diff, commit, command output' '$f'"
  check "gpt-6-$id dossier cites the PDF" "grep -qF 'gpt-6-astra.pdf' '$d'"
done

check "gpt-6-sol dossier coding deception values" \
  "grep -qF '| Coding Deception at \`max\` | 1.30% | 10.41% |' '$SOL6_DOSSIER'"
check "gpt-6-luna dossier broken search tool values" \
  "grep -qF '| Broken Search Tool failure at \`max\` | 28.67% | 78.25% |' '$LUNA6_DOSSIER'"

check "removed Astra profiles are gone" \
  "[ ! -e '$REFS/orchestrator-gpt-6-astra.md' ] && [ ! -e '$REFS/orchestrator-gpt-6-2-astra.md' ]"

for f in "$SOL6" "$SOL" "$TERRA" "$LUNA"; do
  check "$f drops the fixed-Astra-only supervisor sentence" \
    "! grep -qF 'Every wave uses a fixed, separate \`gpt-6.3-astra\` supervisor' '$f' && ! grep -qF 'Every wave uses a separate \`gpt-6.3-astra\` supervisor' '$f' && ! grep -qF 'independent Astra/high supervision' '$f'"
  check "$f states the Gate 1 supervisor choice" "grep -qF 'chosen at Gate 1' '$f'"
  check "$f names the premium and standard supervisor options" \
    "grep -qF 'the premium \`gpt-6.3-astra\`' '$f' && grep -qF 'the standard \`gpt-6.2-sol\`' '$f'"
  check "$f allows the executor's own model and forbids a weaker tier" "grep -qF \"may be the executor's own model\" '$f' && grep -qF 'it is never a weaker tier than an executor or rung' '$f'"
  check "$f no longer requires Astra for a Sol executor" "! grep -qF 'needs Astra' '$f'"
done

SOL6_DOSSIER="$REFS/gpt-6-sol-dossier.md"
LUNA6="$REFS/orchestrator-gpt-6-luna.md"
LUNA6_DOSSIER="$REFS/gpt-6-luna-dossier.md"

for f in "$SOL6" "$SOL6_DOSSIER"; do
  check "$f has the 2026-09-29 route status" "grep -qF '## Route status (2026-09-29)' '$f'"
done
check "gpt-6-luna profile escalates refusals to gpt-6.2-sol" "grep -qF 'escalated to \`gpt-6.2-sol\`' '$LUNA6'"
check "gpt-6-luna dossier names gpt-6.1-sol" "grep -qF 'gpt-6.1-sol' '$LUNA6_DOSSIER'"

summary
