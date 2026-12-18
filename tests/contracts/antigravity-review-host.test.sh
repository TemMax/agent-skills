#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

SKILL_DIR="plugins/code-review/skills/critical-review"
PROFILE="$SKILL_DIR/PROFILE.md"
CODEX_PROFILE="plugins/code-review/skills-codex/critical-review/PROFILE.md"

section "critical-review on Antigravity — Gemini 4 rows"

for id in carbon neon hydrogen; do
  row="| \`gemini-4-$id\` | \`references/reviewer-gemini-4-$id.md\` |"
  check "gemini-4-$id row present" "grep -qxF '$row' '$PROFILE'"
  check "gemini-4-$id profile path resolves" \
    "[ -f '$SKILL_DIR/references/reviewer-gemini-4-$id.md' ]"
  check "gemini-4-$id row sits above the unknown row" \
    "awk -v r='gemini-4-$id' 'index(\$0, \"| \`\" r \"\` |\")==1 {g=NR} /^\\| unknown \\|/ {u=NR} END {exit !(g && u && g<u)}' '$PROFILE'"
done

section "critical-review on Antigravity — host rules"

check "Antigravity line says never read near CLAUDE_EFFORT" \
  "grep -i 'antigravity' '$PROFILE' | grep -i 'never read' | grep -qF 'CLAUDE_EFFORT'"
check "host=antigravity selects generic for non-gemini-4 IDs" \
  "grep -A1 -F 'On \`host=antigravity\` only the \`gemini-4-*\` rows select a model profile' '$PROFILE' | tr '\n' ' ' | grep -qF 'other ID selects generic'"
check "Codex critical-review profile has no gemini-4" \
  "[ -f '$CODEX_PROFILE' ] && ! grep -qF 'gemini-4' '$CODEX_PROFILE'"

summary
