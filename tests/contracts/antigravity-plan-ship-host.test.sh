#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

SP=plugins/orchestration/skills/super-plan/WORKFLOW.md
SH=plugins/orchestration/skills/ship/WORKFLOW.md
CODEX_SP=plugins/orchestration/skills-codex/super-plan/WORKFLOW.md
CODEX_SH=plugins/orchestration/skills-codex/ship/WORKFLOW.md

for file in "$SP" "$SH"; do
  dir="$(dirname "$file")"
  section "$file — Gemini 4 profile rows and host rules"
  for id in carbon neon hydrogen; do
    rel="../multi-model/references/orchestrator-gemini-4-$id.md"
    row="| \`gemini-4-$id\` | \`$rel\` |"
    check "gemini-4-$id row present" "grep -qxF '$row' '$file'"
    check "gemini-4-$id profile path resolves" "[ -f '$dir/$rel' ]"
    check "gemini-4-$id row sits above the unknown row" \
      "awk -v r='gemini-4-$id' 'index(\$0, \"| \`\" r \"\` |\")==1 {g=NR} /^\\| unknown \\|/ {u=NR} END {exit !(g && u && g<u)}' '$file'"
  done
  check "CLAUDE_EFFORT sentence names Antigravity" \
    "tr '\n' ' ' < '$file' | tr -s ' ' | grep -qF 'On Antigravity never read \`CLAUDE_EFFORT\`'"
  check "host=antigravity selects generic for non-gemini-4 IDs" \
    "tr '\n' ' ' < '$file' | tr -s ' ' | grep -qF 'On \`host=antigravity\` only the \`gemini-4-*\` rows select a model profile; any other ID selects generic.'"
done

section "super-plan — Antigravity plan host and routes"

check "Plan host table has the Antigravity row with the three IDs" \
  "grep -qF '| Antigravity | \`gemini-4-hydrogen\`, \`gemini-4-neon\`, \`gemini-4-carbon\` |' '$SP'"
check "super-plan names antigravity-routing.md" "grep -qF 'antigravity-routing.md' '$SP'"
check "antigravity-routing.md link resolves" \
  "[ -f plugins/orchestration/skills/multi-model/references/antigravity-routing.md ]"
check "super-plan names antigravity-child.mjs" "grep -qF 'antigravity-child.mjs' '$SP'"
check "antigravity-child.mjs path resolves" \
  "[ -f plugins/orchestration/skills/multi-model/references/antigravity-child.mjs ]"

section "ship — Antigravity review route"

check "ship carries the exact Antigravity review-route line for an unmeasured model" \
  "grep -qF '\`Review route: Antigravity in-session review (no local review gate measured)\`' '$SH'"
check "ship carries the exact Antigravity review-route line for Neon at high" \
  "grep -qF '\`Review route: Antigravity in-session review on gemini-4-neon at high (measured 2026-12-18: clean 10/10, planted 10/10)\`' '$SH'"
check "ship carries the exact Antigravity review-route line for Hydrogen at high" \
  "grep -qF '\`Review route: Antigravity in-session review on gemini-4-hydrogen at high (measured 2026-12-18: clean 10/10, planted 9/10)\`' '$SH'"
check "ship no longer carries one measured line for both models" \
  "! grep -qF 'on <model> at high' '$SH'"
check "ship ties the measured line to Neon or Hydrogen with effort=high" \
  "grep -qF '\`gemini-4-neon\` or \`gemini-4-hydrogen\` with \`effort=high\`' '$SH'"

section "Codex tree stays free of Gemini 4"

check "Codex super-plan has no gemini-4" "[ -f '$CODEX_SP' ] && ! grep -qF 'gemini-4' '$CODEX_SP'"
check "Codex ship has no gemini-4" "[ -f '$CODEX_SH' ] && ! grep -qF 'gemini-4' '$CODEX_SH'"

summary
