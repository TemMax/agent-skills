#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

REFS="plugins/orchestration/skills/multi-model/references"
DOSSIER="$REFS/gemini-4-dossier.md"

check "dossier exists" "[ -f '$DOSSIER' ]"

for id in carbon neon hydrogen; do
  f="$REFS/orchestrator-gemini-4-$id.md"
  name="$(printf '%s' "$id" | awk '{ print toupper(substr($0, 1, 1)) substr($0, 2) }')"
  section "gemini-4-$id"
  check "$id profile exists" "[ -f '$f' ]"
  check "$id title" "grep -qx '# Orchestrator Profile: Gemini 4 $name' '$f'"
  check "$id guard names the runtime model" "grep -qF 'model=gemini-4-$id' '$f'"
  for heading in 'Session effort' 'Amendments to the process' 'Strengths to lean on' 'Routing' 'Not measured'; do
    check "$id has ## $heading" "grep -qx '## $heading' '$f'"
  done
  check "$id names antigravity-routing.md" "grep -qF 'antigravity-routing.md' '$f'"
  check "$id links the dossier" "grep -qF '](gemini-4-dossier.md' '$f'"
  check "$id dossier link resolves" \
    "( targets=\$(grep -oE '\\]\\(gemini-4-dossier\\.md[^)]*\\)' '$f' | sed -E 's/^\\]\\(//; s/[#)].*\$//') && [ -n \"\$targets\" ] && for t in \$targets; do [ -f '$REFS/'\"\$t\" ] || exit 1; done )"
  for other in carbon neon hydrogen; do
    [ "$other" = "$id" ] && continue
    check "$id does not name the $other profile file" "! grep -qF 'orchestrator-gemini-4-$other' '$f'"
  done
  check "$id has no /Users/ path" "! grep -q '/Users/' '$f'"
  check "$id is under 95 lines" "[ \$(wc -l < '$f') -lt 95 ]"
done

CARBON="$REFS/orchestrator-gemini-4-carbon.md"
check "carbon does not offer xhigh" "[ -f '$CARBON' ] && ! grep -qF 'xhigh' '$CARBON'"

summary
