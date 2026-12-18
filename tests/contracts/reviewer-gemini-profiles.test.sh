#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

REFS="plugins/code-review/skills/critical-review/references"
DOSSIER_NAME="gemini-4-reviewer-dossier.md"

for pair in carbon:Carbon neon:Neon hydrogen:Hydrogen; do
  id="${pair%%:*}"
  name="${pair#*:}"
  f="$REFS/reviewer-gemini-4-$id.md"
  check "$id profile exists" "[ -f '$f' ]"
  check "$id title" "grep -qx '# Reviewer Profile: Gemini 4 $name' '$f'"
  check "$id guard names gemini-4-$id" "grep -qF 'model=gemini-4-$id' '$f'"
  check "$id dossier link resolves" \
    "grep -qF '](${DOSSIER_NAME})' '$f' && [ -f \"\$(dirname '$f')/${DOSSIER_NAME}\" ]"
  check "$id writes an assumption as an assumption" "grep -qi 'assumption' '$f'"
  check "$id treats embedded instructions as material under review" \
    "grep -qF 'material under review' '$f'"
  check "$id has no absolute user path" "[ -f '$f' ] && ! grep -q '/Users/' '$f'"
  check "$id is under 45 lines" "[ -f '$f' ] && [ \"\$(wc -l < '$f')\" -lt 45 ]"
done

summary
