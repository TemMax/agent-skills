#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

MM="$(mktemp)"
trap 'rm -f "$MM"' EXIT
python3 tests/lib/skill-source.py plugins/orchestration/skills/multi-model/SKILL.md > "$MM"

section "Research Routing mandatory lines cover zsh globs, build-tool listings and read-only agents"

check "SKILL.md warns unquoted globs fail with no matches found on zsh" \
  "grep -qF 'no matches found' '$MM'"
check "SKILL.md requires a read-only agent to never write files" \
  "grep -qF 'never writes files' '$MM'"
check "an Opus 5.6 research agent is told to keep its tool outputs small, an executor is not" \
  "tr '\n' ' ' < '$MM' | tr -s ' ' | grep -F -- '- only for an agent on Opus 5.6: \"Keep each tool output small' | grep -qF 'so they never go into an executor'"
check "the research line and the check limit follow their measured verdicts" \
  "grep -qxF 'research-line-verdict: adopted' tests/eval/opus-5-6-article-results-2026-12-22.md && grep -qxF 'check-limit-verdict: not adopted' tests/eval/opus-5-6-article-results-2026-12-22.md"

section "Task Prompt Template appends the Secrets sentence after Prohibitions without reordering it"

check "SKILL.md's Secrets sentence names local.properties as untracked build configuration" \
  "grep -qF 'local.properties' '$MM'"
check "Secrets sentence follows the existing Prohibitions secrets sentence, not before it" \
  "sed -n '/^4\. \*\*Prohibitions:\*\*/,/overriding goal.*\.\$/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'if the task needs a secret, stop and report. That includes untracked build configuration a worktree links — \`local.properties\`'"

section "Task Prompt Template adds the Long-command sentence"

check "SKILL.md tells executors never to end a turn on a still-running command" \
  "grep -qF 'ScheduleWakeup' '$MM'"

section "Task Prompt Template adds the dead-end environment-blocked instruction"

check "SKILL.md's dead-end protocol names the environment-blocked report marker" \
  "grep -qF 'environment-blocked:' '$MM'"

summary
