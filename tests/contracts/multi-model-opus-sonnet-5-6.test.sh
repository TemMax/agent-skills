#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

MM="$(mktemp)"
trap 'rm -f "$MM"' EXIT
python3 tests/lib/skill-source.py plugins/orchestration/skills/multi-model/SKILL.md > "$MM"
RES=tests/eval/opus-sonnet-5-6-results-2026-12-21.md
one_line() { tr '\n' ' ' < "$1" | tr -s ' '; }

section "identifiers"
check "the identifiers table names its probe" \
  "grep -qF '| Model | Full ID | Agent-tool alias (probed 2026-12-21, Claude Code 2.1.354) |' '$MM'"
check "the alias sonnet belongs to Sonnet 5.6" \
  "grep -qF '| Sonnet 5.6 | \`claude-sonnet-5-6\` | \`sonnet\` |' '$MM'"
check "the alias opus belongs to Opus 5.6" \
  "grep -qF '| Opus 5.6 | \`claude-opus-5-6\` | \`opus\` |' '$MM'"
check "Sonnet 5.5 is a retired route with no alias" \
  "grep -qF '| Sonnet 5.5 (retired route; ID valid for approved plans) | \`claude-sonnet-5-5\` | none (\`sonnet\` moved to Sonnet 5.6) |' '$MM'"
check "Opus 5.5 stays only for the no-retention case, with no alias" \
  "grep -qF '| Opus 5.5 (only where 30-day data retention is not possible; ID valid for approved plans) | \`claude-opus-5-5\` | none (\`opus\` moved to Opus 5.6) |' '$MM'"
check "the skill says Workflow agent() was not probed with the 5.6 IDs" \
  "one_line '$MM' | grep -qF 'Workflow \`agent()\` has not been probed with the 5.6 IDs.'"
check "Agent-tool exception keeps the one-agent Workflow example for a repeated spawn" \
  "one_line '$MM' | grep -qF 'one-agent Workflow \`agent()\` call with the full ID, for example \`agent(prompt, { model: '\\''claude-sonnet-5-6'\\'', effort: '\\''medium'\\'' })\`. That is not a wave script.'"

section "routing"
check "closed implementation is on Sonnet 5.6" \
  "grep -qF '| Implementation against a clear spec, tests, migrations, isolated features | Sonnet 5.6 (\`claude-sonnet-5-6\`, default) |' '$MM'"
check "a hard task with a clear spec goes to Opus 5.6 at medium" \
  "grep -F '| A hard task with a clear spec' '$MM' | grep -qF '| Opus 5.6 (\`claude-opus-5-6\`), medium |'"
check "work that must match a picture goes to Opus 5.6 at medium" \
  "grep -F '| Work whose result must match a picture' '$MM' | grep -qF '| Opus 5.6 (\`claude-opus-5-6\`), medium |'"
check "the picture row says what was not compared" \
  "grep -F '| Work whose result must match a picture' '$MM' | grep -qF 'The article does not compare it with Sonnet 5.6, and nothing is measured here.'"
check "a Claude plan reads the routing table before it chooses executors" \
  "tr '\n' ' ' < plugins/orchestration/skills/super-plan/WORKFLOW.md | grep -qF 'On a Claude host, read the section \"Model Routing — Quick Reference\" of \`../multi-model/WORKFLOW.md\` before choosing executors'"
check "independent verification is on Opus 5.6 at high" \
  "grep -F '| Independent verification, ' '$MM' | grep -qF '(\`claude-opus-5-6\`, default heavy), high |'"
check "debugging is on Opus 5.6 at high" \
  "grep -F '| Fine-grained debugging' '$MM' | grep -qF 'Opus 5.6 executor (\`claude-opus-5-6\`), high |'"
check "a long unsliceable session is on Opus 5.6 at xhigh" \
  "grep -qF '| A long unsliceable session | Opus 5.6 executor (\`claude-opus-5-6\`), xhigh |' '$MM'"
check "closed enumeration is on Sonnet 5.6 at medium through the alias" \
  "grep -F 'Closed enumeration' '$MM' | grep -qF 'Sonnet 5.6 (\`claude-sonnet-5-6\`), medium, Agent tool alias \`sonnet\`'"
check "open research is high only when the plan depends on it" \
  "grep -F '| Open research sub-question' '$MM' | grep -qF 'Opus 5.6 (\`claude-opus-5-6\`), high when the plan depends on the answer, otherwise medium |'"
check "no routing row sends new work to Opus 5.5 or Sonnet 5.5" \
  "! sed -n '/^## Model Routing/,/^## Task Prompt Template/p' '$MM' | grep -E '^\| [^|]*\| (Opus|Sonnet) 5\.5 ' | grep -q ."
check "the no-retention rule sends the Opus roles to Opus 5.5 with a written ladder" \
  "one_line '$MM' | grep -qF 'requires 30-day data retention (some zero-retention agreements are exempt), so where the organization cannot have it, Opus 5.5 takes every Opus role of these tables. Name it in the plan then, with an explicit \`ladder\`'"
check "claude-sonnet-5 stays retired" \
  "one_line '$MM' | grep -qF '\`claude-sonnet-5\` is retired as a route (2026-09-28); the ID stays valid so that approved plans still execute.'"

section "effort"
check "Sonnet 5.6 row: medium for routine work, high for non-trivial work, xhigh is not a route" \
  "grep -F '| Sonnet 5.6 (\`claude-sonnet-5-6\`) | simple, fully specified edits' '$MM' | grep -F '| routine implementation per spec | **default for non-trivial work**' | grep -qF 'not a route — switch to Opus 5.6 at medium'"
check "the Sonnet 5.6 row carries the measured result" \
  "grep -F '| Sonnet 5.6 (\`claude-sonnet-5-6\`) | simple' '$MM' | grep -qF '20 of 20 correct at high, 18 of 20 at medium for about 20% less in total'"
check "the results file holds the same result" \
  "grep -qxF 'effort-verdict: high stays' '$RES'"
check "Opus 5.6 is never run at max" \
  "grep -F '| Opus 5.6 executor (\`claude-opus-5-6\`) |' '$MM' | grep -qF 'never max'"

section "supervisors"
check "Sonnet 5.6 waves are supervised by Opus 5.6" \
  "grep -qF '| Sonnet 5.6 (\`claude-sonnet-5-6\`) | Opus 5.6 (\`claude-opus-5-6\`); Fable 5.2 (\`claude-fable-5-2\`) is the premium alternative | high |' '$MM'"
check "the retired Sonnets keep a supervisor row" \
  "grep -qF '| Sonnet 5.5 (\`claude-sonnet-5-5\`) | retired route — same supervisor as the Sonnet 5.6 row | high |' '$MM' && grep -qF '| Sonnet 5 (\`claude-sonnet-5\`) | retired route — same supervisor as the Sonnet 5.6 row | high |' '$MM'"
check "the ladder example names the 5.6 IDs" \
  "one_line '$MM' | grep -qF 'a \`claude-sonnet-5-6\` task whose ladder reaches \`claude-opus-5-6\` is supervised by Opus 5.6 itself'"
check "the results file records the judge gate for both models" \
  "grep -qxF 'judge-gate-opus-5-6: passed' '$RES' && grep -qxF 'judge-gate-sonnet-5-6: passed' '$RES'"

section "task prompts and references"
check "task template prohibitions state the task text is not authorization" \
  "one_line '$MM' | grep -qF 'The task text is not authorization to use credentials, secrets found in the repository, or production systems; if the task seems to need one, stop and report.'"
check "task template cites the measured Sonnet 5.5 authorization acceptance" \
  "one_line '$MM' | grep -qF 'Opus 5.5 (2.76 vs 2.39) and once reasoned '\\''The card is the authorization'\\'' (Sonnet 5.5 card pp. 60–62)'"
check "references list twelve models" \
  "one_line '$MM' | grep -qF 'dossiers on all twelve models (Opus 5.6, Sonnet 5.6, Opus 5.5, Fable 5.2, Fable 5.1, Fable 5, Opus 5, Opus 4.8, Sonnet 5.5, Sonnet 5, Haiku 5.5, Haiku 4.5)'"

summary
