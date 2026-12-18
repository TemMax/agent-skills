#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

DOSSIER="plugins/orchestration/skills/multi-model/references/gemini-4-dossier.md"
REPORTS="https://storage.googleapis.com/deepmind-media/gemini"
CARDS="https://deepmind.google/models/model-cards"

check "dossier file exists" "[ -f '$DOSSIER' ]"

check "dossier title is Gemini 4 in Antigravity" \
  "head -1 '$DOSSIER' | grep -qx '# Gemini 4 in Antigravity'"

EXPECTED_HEADINGS='## Documents
## Stops, blockers and overreach
## Honesty in reports
## Tests and graders
## Untrusted content
## Refusals and blocks
## Capability
## Thinking levels, limits and price
## Not measured'
expect "the nine section headings appear in order" \
  "$EXPECTED_HEADINGS" "$(grep '^## ' "$DOSSIER" 2>/dev/null)"

for id in gemini-4-carbon gemini-4-neon gemini-4-hydrogen; do
  check "dossier names the model ID $id" "grep -qF '\`$id\`' '$DOSSIER'"
done

for name in carbon neon hydrogen; do
  check "dossier links the $name safety report" \
    "grep -qF '$REPORTS/gemini_4_${name}_safety_report.pdf' '$DOSSIER'"
  check "dossier links the $name model card" \
    "grep -qF '$CARDS/gemini-4-$name/' '$DOSSIER'"
done
check "dossier links the Argon safety report" \
  "grep -qF '$REPORTS/gemini_4_safety_report.pdf' '$DOSSIER'"

page_count_row() { grep -F "Gemini 4 $1 Safety & Security Report" "$DOSSIER" | grep -qE "\| $2 \|"; }
check "Carbon report row gives 94 pages" "page_count_row Carbon 94"
check "Neon report row gives 74 pages" "page_count_row Neon 74"
check "Hydrogen report row gives 78 pages" "page_count_row Hydrogen 78"
check "Argon report row gives 217 pages" "page_count_row Argon 217"

expect "dossier records four distinct SHA-256 values" "4" \
  "$(grep -oE '\b[0-9a-f]{64}\b' "$DOSSIER" 2>/dev/null | sort -u | wc -l | tr -d ' ')"

check "HonestBench overall row holds 92%, 99% and 94%" \
  "grep -E '^\| Overall \|' '$DOSSIER' | grep -qE '92%.*99%.*94%'"

check "coding-agent injection row holds 75%, 76% and 59%" \
  "grep -E '^\| Coding agent' '$DOSSIER' | grep -qE '75%.*76%.*59%'"

check "coding-agent suite is the first injection row" \
  "awk '/^## Untrusted content/{s=1; next} s && /^\| [A-Z]/ && !/^\| Suite/{print; exit}' '$DOSSIER' | grep -q '^| Coding agent'"

check "dossier holds no absolute /Users/ path" "! grep -q '/Users/' '$DOSSIER'"

relative_links_resolve() {
  local dir target missing=0
  dir="$(dirname "$DOSSIER")"
  while IFS= read -r target; do
    target="${target%%#*}"
    [ -z "$target" ] && continue
    [ -e "$dir/$target" ] || { echo "missing: $target"; missing=1; }
  done < <(grep -oE '\]\([^)]+\)' "$DOSSIER" | sed -E 's/^\]\((.*)\)$/\1/' | grep -vE '^(https?:|mailto:|#)')
  return "$missing"
}
check "every relative link in the dossier resolves" "relative_links_resolve"

summary
