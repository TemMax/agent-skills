#!/usr/bin/env bash
# multi-model on an Antigravity host: Step 0 profile rows, the host adapter
# bullet, the routing pointers, and a Codex tree without Gemini.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

MM_DIR="plugins/orchestration/skills/multi-model"
SKILL="$MM_DIR/SKILL.md"
WF="$MM_DIR/WORKFLOW.md"
CODEX_DIR="plugins/orchestration/skills-codex/multi-model"

# Line number of the first line equal to / starting with a fixed string (0 if absent).
line_of() { awk -v s="$1" 'index($0, s) == 1 { print NR; found=1; exit } END { if (!found) print 0 }' "$2"; }
# Text of a section from a heading line to the next line starting with "## ", joined into one line.
section_text() { awk -v h="$1" '$0 == h { on=1; next } on && /^## / { exit } on { print }' "$2" | tr '\n' ' ' | tr -s ' '; }

section "SKILL.md — Gemini 4 profile rows"

unknown_line="$(line_of '| unknown |' "$SKILL")"
check "SKILL.md has the unknown row" "[ '$unknown_line' -gt 0 ]"
for id in carbon neon hydrogen; do
  row="| \`gemini-4-$id\` | \`references/orchestrator-gemini-4-$id.md\` |"
  row_line="$(line_of "$row" "$SKILL")"
  check "gemini-4-$id row is in the table" "[ '$row_line' -gt 0 ]"
  check "gemini-4-$id row is above the unknown row" "[ '$row_line' -gt 0 ] && [ '$row_line' -lt '$unknown_line' ]"
  check "gemini-4-$id profile path resolves" "[ -f '$MM_DIR/references/orchestrator-gemini-4-$id.md' ]"
done

check "SKILL.md is under 12,000 bytes" "[ \$(wc -c < '$SKILL') -lt 12000 ]"

STEP0="$(sed -n '/^## Step 0/,/^| Exact model id/p' "$SKILL" | tr '\n' ' ' | tr -s ' ')"
contains "Step 0 CLAUDE_EFFORT sentence names Antigravity" \
  'On Antigravity never read `CLAUDE_EFFORT`' "$STEP0"

SKILL_FLAT="$(tr '\n' ' ' < "$SKILL" | tr -s ' ')"
contains "SKILL.md: on host=antigravity only gemini-4-* rows select a profile" \
  'On `host=antigravity` only the `gemini-4-*` rows select a model profile; any other ID selects generic' "$SKILL_FLAT"
contains "SKILL.md: antigravity-routing.md is read before choosing children" \
  '`references/antigravity-routing.md` is read before choosing children' "$SKILL_FLAT"

section "WORKFLOW.md — Antigravity-only wave adapter bullet"

claude_line="$(line_of '- Claude-only wave:' "$WF")"
agy_line="$(line_of '- Antigravity-only wave' "$WF")"
mixed_line="$(line_of '- Mixed or unknown-provider wave:' "$WF")"
check "Antigravity-only bullet exists" "[ '$agy_line' -gt 0 ]"
check "Antigravity-only bullet comes after the Claude-only bullet" \
  "[ '$claude_line' -gt 0 ] && [ '$agy_line' -gt '$claude_line' ]"
check "Antigravity-only bullet comes before the mixed-wave bullet" \
  "[ '$agy_line' -gt 0 ] && [ '$mixed_line' -gt '$agy_line' ]"
AGY_BULLET="$(sed -n '/^- Antigravity-only wave/,/^- Mixed or unknown-provider wave:/p' "$WF" | sed '$d' | tr '\n' ' ' | tr -s ' ')"
contains "Antigravity-only bullet names the adapter" \
  '`references/antigravity-wave-adapter.md`' "$AGY_BULLET"
check "antigravity-wave-adapter.md exists" "[ -f '$MM_DIR/references/antigravity-wave-adapter.md' ]"

section "WORKFLOW.md — routing tables replaced on Antigravity"

MODEL_ROUTING="$(section_text '## Model Routing — Quick Reference' "$WF")"
RESEARCH_ROUTING="$(section_text '## Research Routing — Quick Reference' "$WF")"
contains "Model Routing table is replaced on an Antigravity host" \
  'On an Antigravity host this table is replaced by the Model Routing table of `references/antigravity-routing.md`' "$MODEL_ROUTING"
contains "Research Routing table is replaced on an Antigravity host" \
  'On an Antigravity host this table is replaced by the Research Routing section of `references/antigravity-routing.md`' "$RESEARCH_ROUTING"

section "Codex tree"

check "skills-codex/multi-model has no gemini-4" "[ -d '$CODEX_DIR' ] && ! grep -rqF 'gemini-4' '$CODEX_DIR'"

summary
