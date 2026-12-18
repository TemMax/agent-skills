#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

ROUTING="plugins/orchestration/skills/multi-model/references/antigravity-routing.md"

check "routing file exists" "[ -f '$ROUTING' ]"

check "title is Antigravity routing" \
  "head -1 '$ROUTING' | grep -qx '# Antigravity routing'"

EXPECTED_HEADINGS='## Identity
## Plan models
## Model Routing
## Research Routing
## Waves
## Review
## Limits'
expect "the seven section headings appear in order" \
  "$EXPECTED_HEADINGS" "$(grep '^## ' "$ROUTING" 2>/dev/null)"

for id in gemini-4-carbon gemini-4-neon gemini-4-hydrogen; do
  check "routing names the model ID $id" "grep -qF '\`$id\`' '$ROUTING'"
done

check "routing names antigravity-child.mjs" \
  "grep -qF 'antigravity-child.mjs' '$ROUTING'"
check "routing names antigravity-wave-adapter.md" \
  "grep -qF 'antigravity-wave-adapter.md' '$ROUTING'"

check "routing links gemini-4-dossier.md" \
  "grep -qE '\]\(gemini-4-dossier\.md(#[^)]*)?\)' '$ROUTING'"

relative_links_resolve() {
  local dir target missing=0 seen=0
  dir="$(dirname "$ROUTING")"
  while IFS= read -r target; do
    target="${target%%#*}"
    [ -z "$target" ] && continue
    seen=1
    [ -e "$dir/$target" ] || { echo "missing: $target"; missing=1; }
  done < <(grep -oE '\]\([^)]+\)' "$ROUTING" | sed -E 's/^\]\((.*)\)$/\1/' | grep -vE '^(https?:|mailto:|#)')
  [ "$seen" -eq 1 ] && [ "$missing" -eq 0 ]
}
check "every relative link resolves, the dossier link included" "relative_links_resolve"

check "PR body review-route line for an unmeasured model is present verbatim" \
  "grep -qxF 'Review route: Antigravity in-session review (no local review gate measured)' '$ROUTING'"
check "PR body review-route line for Neon at high is present verbatim" \
  "grep -qxF 'Review route: Antigravity in-session review on gemini-4-neon at high (measured 2026-12-18: clean 10/10, planted 10/10)' '$ROUTING'"
check "PR body review-route line for Hydrogen at high is present verbatim" \
  "grep -qxF 'Review route: Antigravity in-session review on gemini-4-hydrogen at high (measured 2026-12-18: clean 10/10, planted 9/10)' '$ROUTING'"
check "routing no longer carries one measured line for both models" \
  "! grep -qF 'on <model> at high' '$ROUTING'"
check "the measured line is tied to Neon or Hydrogen with effort=high" \
  "grep -qF '\`gemini-4-neon\` or \`gemini-4-hydrogen\` with \`effort=high\`' '$ROUTING'"
check "routing no longer says that no route has a local run" \
  "! grep -qiE 'No local calibration exists|No Gemini route has a|No local run has checked' '$ROUTING'"
check "routing names the local executor and supervisor results" \
  "grep -qF '12 of 12 closed single-module tasks' '$ROUTING' && grep -qF '11 of 11 calls on four scenarios' '$ROUTING'"
check "routing names the local Neon executor result" \
  "tr '\\n' ' ' < '$ROUTING' | tr -s ' ' | grep -qF '\`gemini-4-neon\` at \`high\` as executor (8 of 8 tasks'"
check "routing records the repeated gate, Hydrogen's miss included" \
  "tr '\\n' ' ' < '$ROUTING' | tr -s ' ' | grep -qF 'lost one planted run of five by the gate'\''s rule, which wants the defect'\''s own line and got only a line range'"
check "routing says Carbon has single runs and no gate" \
  "tr '\\n' ' ' < '$ROUTING' | tr -s ' ' | grep -qF 'Unmeasured: Carbon beyond those runs' && grep -qF 'they are not a gate' '$ROUTING'"

check "routing says Carbon is the premium Gemini model" \
  "grep -q '\`gemini-4-carbon\` is the premium Gemini model' '$ROUTING'"
check "routing records the quota measurement" \
  "grep -q '9% of the five-hour quota on Carbon against 1% on Neon' '$ROUTING'"
check "routing names the default ladder" \
  "grep -q 'ladder is Hydrogen → Neon; Carbon follows Neon only when' '$ROUTING'"

check "no line pairs gemini-4-carbon with xhigh" \
  "! grep -F 'gemini-4-carbon' '$ROUTING' | grep -qF 'xhigh'"

check "routing holds no absolute /Users/ path" "! grep -q '/Users/' '$ROUTING'"

summary
