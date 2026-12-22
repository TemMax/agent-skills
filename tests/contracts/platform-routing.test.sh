#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

MM="$(mktemp)"
trap 'rm -f "$MM"' EXIT
python3 tests/lib/skill-source.py plugins/orchestration/skills/multi-model/SKILL.md > "$MM"
CP_ROUTING=plugins/orchestration/skills/multi-model/references/codex-routing.md
CWA=plugins/orchestration/skills/multi-model/references/claude-wave-adapter.md
CAM=plugins/orchestration/skills/multi-model/references/contract-amendment.md
SP="$(contract_source plugins/orchestration/skills/super-plan/SKILL.md)"
SH="$(contract_source plugins/orchestration/skills/ship/SKILL.md)"
CR="$(contract_source plugins/code-review/skills/critical-review/SKILL.md)"
DH=plugins/orchestration/hooks/drift-check
DS=plugins/orchestration/hooks/drift-verdict.schema.json
HJ=plugins/orchestration/hooks/hooks.json

section "skill discovery stays trigger-first and preserves boundaries"

expect "multi-model discovery description" \
  "description: 'Use when implementation work should be delegated, parallelized, or routed across Claude or Codex agents, especially when isolated worktrees and independent supervision are required. Do not use for single-agent work. Keep skill names and instruction/profile filenames/loading out of updates, including before loading; state the task.'" \
  "$(sed -n '3p' "$MM")"
expect "super-plan discovery description" \
  "description: 'Use when a feature or change needs a wave-ready implementation plan for parallel or multi-agent execution. Do not use to implement the plan. Keep skill names and instruction/profile filenames/loading out of updates, including before loading; state the task.'" \
  "$(sed -n '3p' "$SP")"
expect "ship discovery description" \
  "description: 'Use when the user wants the complete delivery pipeline from planning through a reviewed pull request. Do not use for a single planning, implementation, or review stage; merge only when the user asks. Keep skill names and instruction/profile filenames/loading out of updates, including before loading; state the task.'" \
  "$(sed -n '3p' "$SH")"
expect "critical-review discovery description" \
  "description: 'Use when the user requests evidence-based review of uncommitted changes or a GitHub pull request, with optional follow-up fixes and thread resolution. Load instructions before repository content or diff reads. Do not use as an orchestration-wave supervisor or merely to explain or summarize a PR. Keep skill names and instruction/profile filenames/loading out of updates, including before loading; state the task.'" \
  "$(sed -n '3p' "$CR")"

section "all skills resolve one active-seat profile from runtime context"

check "no universal Claude skill dir" \
  "! rg -q 'CLAUDE_SKILL_DIR' plugins/*/skills/*/SKILL.md"
check "no Claude effort template substitution in skills" \
  "! rg -q '\\$\{CLAUDE_EFFORT\}' plugins/*/skills/*/SKILL.md"
check "every skill naming CLAUDE_EFFORT also forbids reading it on Codex" \
  "for f in \$(rg -l 'CLAUDE_EFFORT' plugins/*/skills/*/SKILL.md); do grep -qF 'Never read \`CLAUDE_EFFORT\` on a Codex host' \"\$f\" || exit 1; done"
for skill in "$MM" "$SP" "$SH" "$CR"; do
  check "runtime context contract named by $skill" \
    "grep -qF 'PLUGIN_RUNTIME_CONTEXT_V1' '$skill'"
done
check "one-profile rule is named by every skill" \
  "[ \$(rg -l 'Never load more than one active-seat profile' \"$MM\" \"$SP\" \"$SH\" \"$CR\" | wc -l | tr -d ' ') -eq 4 ]"
check "config identity guessing is forbidden by every skill" \
  "[ \$(rg -l 'Never read a user config file to guess a session override' \"$MM\" \"$SP\" \"$SH\" \"$CR\" | wc -l | tr -d ' ') -eq 4 ]"

section "orchestration skills map every supported GPT id and generic fallback"

for skill in "$SP" "$SH"; do
  check "$skill maps Astra" \
    "grep -qF '| \`gpt-6.3-astra\` | \`../multi-model/references/orchestrator-gpt-6-3-astra.md\` |' '$skill'"
  check "$skill maps GPT-6 Sol" \
    "grep -qF '| \`gpt-6-sol\` | \`../multi-model/references/orchestrator-gpt-6-sol.md\` |' '$skill'"
  check "$skill maps GPT-6 Luna" \
    "grep -qF '| \`gpt-6-luna\` | \`../multi-model/references/orchestrator-gpt-6-luna.md\` |' '$skill'"
  check "$skill maps Sol" \
    "grep -qF '| \`gpt-5.6-sol\` | \`../multi-model/references/orchestrator-gpt-5-6-sol.md\` |' '$skill'"
  check "$skill maps Terra" \
    "grep -qF '| \`gpt-5.6-terra\` | \`../multi-model/references/orchestrator-gpt-5-6-terra.md\` |' '$skill'"
  check "$skill maps Luna" \
    "grep -qF '| \`gpt-5.6-luna\` | \`../multi-model/references/orchestrator-gpt-5-6-luna.md\` |' '$skill'"
  check "$skill maps unknown identity to generic" \
    "grep -qF '| unknown | \`../multi-model/references/orchestrator-generic.md\` |' '$skill'"
done

check "multi-model maps Sol" \
  "grep -qF '| \`gpt-5.6-sol\` | \`references/orchestrator-gpt-5-6-sol.md\` |' '$MM'"
check "multi-model maps Astra" \
  "grep -qF '| \`gpt-6.3-astra\` | \`references/orchestrator-gpt-6-3-astra.md\` |' '$MM'"
check "multi-model maps GPT-6 Sol" \
  "grep -qF '| \`gpt-6-sol\` | \`references/orchestrator-gpt-6-sol.md\` |' '$MM'"
check "multi-model maps GPT-6 Luna" \
  "grep -qF '| \`gpt-6-luna\` | \`references/orchestrator-gpt-6-luna.md\` |' '$MM'"
check "multi-model maps Terra" \
  "grep -qF '| \`gpt-5.6-terra\` | \`references/orchestrator-gpt-5-6-terra.md\` |' '$MM'"
check "multi-model maps Luna" \
  "grep -qF '| \`gpt-5.6-luna\` | \`references/orchestrator-gpt-5-6-luna.md\` |' '$MM'"
check "multi-model maps unknown identity to generic" \
  "grep -qF '| unknown | \`references/orchestrator-generic.md\` |' '$MM'"

section "critical-review maps every supported GPT id and generic fallback"

check "critical-review maps Sol" \
  "grep -qF '| \`gpt-5.6-sol\` | \`references/reviewer-gpt-5-6-sol.md\` |' '$CR'"
check "critical-review maps Astra" \
  "grep -qF '| \`gpt-6.3-astra\` | \`references/reviewer-gpt-6-3-astra.md\` |' '$CR'"
check "critical-review maps GPT-6 Sol" \
  "grep -qF '| \`gpt-6-sol\` | \`references/reviewer-gpt-6-sol.md\` |' '$CR'"
check "critical-review maps GPT-6 Luna" \
  "grep -qF '| \`gpt-6-luna\` | \`references/reviewer-gpt-6-luna.md\` |' '$CR'"
check "removed Astra ids have no profile row in either tree" \
  "! grep -qE '^\\| .gpt-6(\\.2)?-astra. \\|' '$MM' '$SP' '$SH' '$CR' plugins/orchestration/skills/multi-model/SKILL.md plugins/orchestration/skills/super-plan/WORKFLOW.md plugins/orchestration/skills/ship/WORKFLOW.md plugins/code-review/skills/critical-review/PROFILE.md plugins/orchestration/skills-codex/multi-model/SKILL.md plugins/orchestration/skills-codex/super-plan/WORKFLOW.md plugins/orchestration/skills-codex/ship/WORKFLOW.md plugins/code-review/skills-codex/critical-review/PROFILE.md"
for gone in \
  plugins/orchestration/skills/multi-model/references/orchestrator-gpt-6-astra.md \
  plugins/orchestration/skills/multi-model/references/orchestrator-gpt-6-2-astra.md \
  plugins/orchestration/skills/multi-model/references/gpt-6-astra-dossier.md \
  plugins/code-review/skills/critical-review/references/reviewer-gpt-6-astra.md \
  plugins/code-review/skills/critical-review/references/reviewer-gpt-6-2-astra.md \
  plugins/code-review/skills/critical-review/references/gpt-6-astra-reviewer-dossier.md; do
  check "removed file stays removed: $gone" "[ ! -e '$gone' ]"
done
check "critical-review maps Terra" \
  "grep -qF '| \`gpt-5.6-terra\` | \`references/reviewer-gpt-5-6-terra.md\` |' '$CR'"
check "critical-review maps Luna" \
  "grep -qF '| \`gpt-5.6-luna\` | \`references/reviewer-gpt-5-6-luna.md\` |' '$CR'"
check "critical-review maps unknown identity to generic" \
  "grep -qF '| unknown | \`references/reviewer-generic.md\` |' '$CR'"

section "super-plan asks questions through host-neutral behavior"

check "super-plan has host-neutral questions" \
  "grep -qF 'host-native structured input tool' '$SP'"
check "super-plan keeps exact headless heading" \
  "grep -qF 'Assumptions (would ask)' '$SP'"
check "super-plan no longer pins a Claude-only question tool" \
  "! grep -q 'AskUserQuestion' '$SP'"

section "the retired bare-GPT-6 compatibility sentence is gone everywhere"

for skill in "$MM" "$SP" "$SH" "$CR"; do
  check "$skill no longer carries the old Astra-via-host-GPT-6 sentence" \
    "! grep -qF 'Astra profile via host GPT-6 identification' '$skill'"
done

section "super-plan emits provider-pure wave plans from the active profile"

check "plan-format table names every full Claude plan identifier" \
  "sed -n '/^## Plan Format$/,/^## Acceptance References$/p' '$SP' | grep -qF '| Claude | \`claude-haiku-5-5\`, \`claude-haiku-4-5-20251001\`, \`claude-sonnet-5-6\`, \`claude-sonnet-5-5\`, \`claude-sonnet-5\`, \`claude-opus-5-6\`, \`claude-opus-5-5\`, \`claude-opus-5\`, \`claude-opus-4-8\`, \`claude-fable-5-2\`, \`claude-fable-5-1\` |'"
check "example wave-plan block uses a full Claude supervisor id" \
  "sed -n '/^   \`\`\`json wave-plan$/,/^   \`\`\`$/p' '$SP' | grep -qF '\"model\": \"claude-fable-5-2\"'"
check "plan-format table names every exact Codex plan identifier" \
  "sed -n '/^## Plan Format$/,/^## Acceptance References$/p' '$SP' | grep -qF '| Codex | \`gpt-6.2-sol\`, \`gpt-6.1-sol\`, \`gpt-6-sol\`, \`gpt-6-luna\`, \`gpt-5.6-sol\`, \`gpt-5.6-terra\`, \`gpt-5.6-luna\` |'"
check "the bare GPT alias is never a plan identifier" \
  "sed -n '/^## Plan Format$/,/^## Acceptance References$/p' '$SP' | grep -qF '\`gpt-5.6\` is never a plan id'"
check "the active profile owns all planning routes" \
  "grep -qF 'active profile chooses executor, supervisor, ladder, and effort' '$SP'"
check "mixed-provider waves are returned to planning" \
  "grep -qF 'mixed-provider wave is a planning defect to fix before Gate 2' '$SP'"
check "Codex effort rework is not duplicated in its model ladder" \
  "grep -qF 'same-model raised-effort rework is state-machine behavior' '$SP' && grep -qF 'ladder lists model transitions only' '$SP'"
check "Codex plans require explicit executor and supervisor efforts" \
  "grep -qF 'Every Codex supervisor and executor names an explicit effort' '$SP'"
check "plan ladders require distinct model transitions" \
  "grep -qF 'executor and every ladder rung are distinct model transitions' '$SP'"

CP=plugins/orchestration/skills/multi-model/references/codex-wave-protocol.md
WR=plugins/orchestration/skills/multi-model/references/wave-runner.workflow.mjs
CS=plugins/orchestration/skills/multi-model/references/codex-wave-state.mjs

section "multi-model selects the native host adapter"

check "Claude adapter remains the shipped Workflow runner" \
  "grep -qF 'references/wave-runner.workflow.mjs' '$CWA'"
check "GPT adapter names the Codex protocol" \
  "grep -qF 'references/codex-wave-protocol.md' '$MM'"
check "Codex spawns name exact model and effort" \
  "grep -qF 'model and reasoning_effort' '$MM'"
check "Codex protocol ships" \
  "[ -f '$CP' ]"
check "approved plan controls adapter execution" \
  "grep -qF 'approved plan is authoritative for adapter execution' '$MM'"
check "Codex protocol resolves sibling plan linter" \
  "grep -qF '../super-plan/references/plan-lint.mjs' '$CP'"
check "Codex protocol resolves state helper from its skill base" \
  "grep -qF 'multi-model skill base directory' '$CP'"
check "Codex helper declaration is exactly seven commands" \
  "sed -n '/^\`\`\`text$/, /^\`\`\`$/p' '$CP' | grep -qFx 'init  next  record-executor  verify  supervisor-prompt  record-verdict  summary'"
check "Codex follow-up reuse pins the complete child tuple" \
  "grep -qF 'same role, exact model, and exact effort' '$CP'"
check "Codex retry spawns fresh on model or effort change" \
  "grep -qF 'model or effort changes' '$CP'"
check "Codex treats followup_task as an optional optimization" \
  "grep -qF 'followup_task is optional' '$CP' && grep -qF 'unavailable, use a fresh spawn_agent' '$CP'"
check "Codex native unavailability requires spawn or wait to be missing" \
  "grep -qF 'tool-unavailable only when spawn_agent or wait_agent is unavailable' '$CP'"
check "Codex spawn identity is valid and collision-free" \
  "grep -qF 'wave_<task_id>_<role>_<spawn_id>' '$CP'"
check "both Codex spawn examples name exact model" \
  "[ \$(grep -cF 'model: action.model' '$CP') -eq 2 ]"
check "both Codex spawn examples name exact effort" \
  "[ \$(grep -cF 'reasoning_effort: action.effort' '$CP') -eq 2 ]"
check "Codex state binds the approved plan except mutable status" \
  "grep -qF 'initialized plan digest' '$CP' && grep -qF 'status transition' '$CP'"
check "Codex mechanics remain authoritative over a clean model verdict" \
  "grep -qF 'clean supervisor verdict cannot override blocking mechanical facts' '$CP'"
check "Codex protocol defaults to the deterministic runner" \
  "grep -qF 'codex-wave-runner.mjs' '$CP' && grep -qF '## Default: the deterministic runner' '$CP'"
check "Codex protocol keeps the native action loop as the fallback heading" \
  "grep -qF '## Commands and action loop' '$CP'"
check "multi-model Host adapter names the deterministic runner" \
  "grep -qF 'codex-wave-runner.mjs' '$MM'"

section "multi-model holds reviewed fix waves locally only by explicit invocation"

check "omitted publication defaults exactly to normal push in its boundary" \
  "sed -n '/^### Invocation publication contract$/,/^- Claude-only wave:/p' '$MM' | tr '\\n' ' ' | tr -s ' ' | grep -qF '\`publication\` is optional: if omitted, it means exactly \`publication: push\` and preserves all normal behavior.'"
check "local publication is explicit critical-review-only and never inferred" \
  "sed -n '/^### Invocation publication contract$/,/^- Claude-only wave:/p' '$MM' | tr '\\n' ' ' | tr -s ' ' | grep -qF 'Only \`publication: local\` must be explicit; only the enclosing critical-review post-review fix flow may request it; it is never inferred from host or model.'"
check "Claude local completion integrates reviews and returns without push" \
  "sed -n '/^Claude adapter completion /,/^4[.] Act on the returned statuses/p' '$CWA' | tr '\\n' ' ' | tr -s ' ' | grep -qF 'With \`publication: local\`, merge branches in plan order only into the local feature branch, run the shared full-wave review, return the resulting local feature-branch commit(s), task branches, and verdict evidence, and do no push.'"
check "Claude normal completion still pushes" \
  "sed -n '/^Claude adapter completion /,/^4[.] Act on the returned statuses/p' '$CWA' | tr '\\n' ' ' | tr -s ' ' | grep -qF '\`publication: push\` merges branches in plan order, runs the shared full-wave review, and pushes exactly as normal.'"
check "Codex local completion returns reviewed local artifacts without push" \
  "sed -n '/^9[.] On \`merge-ready\`/,/^The action loop/p' '$CP' | tr '\\n' ' ' | tr -s ' ' | grep -qF 'In \`publication: local\` mode, merge only into the local feature branch, keep the shared full-wave review, return its resulting local commit(s), task branch names, helper summary, and verdict evidence to the caller, and do no push.'"
check "Codex local completion never advances from an unpushed base" \
  "sed -n '/^9[.] On \`merge-ready\`/,/^The action loop/p' '$CP' | tr '\\n' ' ' | tr -s ' ' | grep -qF 'Local mode does not derive or initialize a later wave from that unpushed base.'"
check "Codex local transaction stops instead of publishing unsafe dependent bases" \
  "sed -n '/^9[.] On \`merge-ready\`/,/^The action loop/p' '$CP' | tr '\\n' ' ' | tr -s ' ' | grep -qF 'If approved fixes need dependent bases that cannot safely fit in this one supervised wave, stop before publication.'"
check "normal Codex completion still pushes and derives the next base" \
  "sed -n '/^9[.] On \`merge-ready\`/,/^The action loop/p' '$CP' | tr '\\n' ' ' | tr -s ' ' | grep -qF 'In normal \`publication: push\` mode, multi-model pushes and then derives the next wave'"
check "local publication does not alter either deterministic executor" \
  "! grep -q 'publication' '$WR' && ! grep -q 'publication' '$CS'"

section "ship composes the approved provider adapter without owning it"

check "ship preserves the approved plan provider and exact ids" \
  "grep -qF 'consume the approved plan’s provider and preserve its exact model and effort ids verbatim' '$SH'"
check "ship assigns both native adapters to multi-model" \
  "grep -qF 'native Codex protocol for Codex plan waves and the Claude Workflow adapter for Claude plan waves' '$SH'"
check "ship leaves adapter selection and subagent execution to multi-model" \
  "grep -qF 'Only multi-model selects that adapter and owns all subagent execution' '$SH'"
check "ship does not own provider invocation machinery" \
  "grep -qF 'ship never invokes provider CLIs, adapter workflows, or state helpers itself' '$SH'"
check "ship fixes own findings even without review threads" \
  "grep -qF 'without waiting for a request, for every finding that produces a fix, including an \`own\` finding with no PR threads' '$SH'"
check "ship defers fix routing to critical-review" \
  "grep -qF 'shared Post-Review Fix Protocol' '$SH' && grep -qF 'ship never adds inline prose routing or a parallel routing table' '$SH'"
check "review fixes reach the user's own pull request without a question, in the fixed order" \
  "grep -qF 'branch of the user'\''s own pull request without a question and reports what' '$SH' && grep -qF 'The order is always \`push → replies → resolves\`' '$SH' && ! sed -n '/^## Stage 3 — Review$/,/^## Stage 4 — Handoff$/p' '$SH' | grep -qF 'pushed like any wave'"
check "ship commits and verifies review fixes before publication" \
  "grep -qF 'Critical-review commits and verifies every resulting fix before publication' '$SH'"

section "provider-aware Stop drift registration is strict and complete"

check "Codex drift verdict schema is exact draft 2020-12 JSON" \
  "python3 -c 'import json; d=json.load(open(\"$DS\")); expected={\"\$schema\":\"https://json-schema.org/draft/2020-12/schema\",\"type\":\"object\",\"additionalProperties\":False,\"properties\":{\"status\":{\"enum\":[\"nothing\",\"advice\"]},\"advice\":{\"type\":\"array\",\"items\":{\"type\":\"string\",\"minLength\":1}}},\"required\":[\"status\",\"advice\"]}; raise SystemExit(0 if d == expected else 1)'"
check "orchestration hook registration preserves both starts and Stop" \
  "python3 -c 'import json; d=json.load(open(\"$HJ\"))[\"hooks\"]; raise SystemExit(0 if list(d) == [\"SessionStart\",\"SubagentStart\",\"UserPromptSubmit\",\"Stop\"] else 1)'"
expect "Stop hook timeout accommodates the bounded Codex judge" "360" \
  "$(python3 -c 'import json; print(json.load(open("'$HJ'"))["hooks"]["Stop"][0]["hooks"][0]["timeout"])')"
check "drift hook remains executable" "[ -x '$DH' ]"

section "premium models gate Fable 5.1 and GPT-6 Astra behind approvals.premium"

check "multi-model states the premium-approval paragraph" \
  "sed -n '/^\*\*Premium models\.\*\*/,/for Luna and Sol waves\.\$/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'Fable 5.2 and GPT-6.3 Astra are premium; so is the deprecated Fable 5.1 in the approved plans that still name it. Premium models are never the subject of a question. They are used — as supervisor, executor or ladder rung — only when the user said so: in this session, or through a standing authorization written in the user'\''s or the repository'\''s instruction files (\`AGENTS.md\`, \`CLAUDE.md\`), which counts as the user'\''s choice. The plan records it in \`approvals.premium\`; the linter enforces it.' && sed -n '/^\*\*Premium models\.\*\*/,/for Luna and Sol waves\.\$/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'Without an authorization use the standard route; when no standard delegated route fits, fix directly per step 8. The report notes in one line where a premium route would have applied. Standard supervisors: Opus 5.6 for Claude waves, its own executors included; Codex \`gpt-6.2-sol\` for Luna and Sol waves.'"
check "the supervisor table default-ladder sentence counts an omitted ladder" \
  "grep -qF 'The rung rule counts the default ladder' '$MM' && grep -qF 'inherits the runner'\''s default ladder' '$MM'"
check "Haiku, Sonnet and Opus 5 supervisor rows route to Opus 5.6, with Fable 5.2 as premium" \
  "[ \$(grep -cF 'Opus 5.6 (\`claude-opus-5-6\`); Fable 5.2 (\`claude-fable-5-2\`) is the premium alternative' '$MM') -eq 3 ]"
check "Opus 4.8 supervisor row offers standard Opus 5.6 or premium Fable 5.2" \
  "grep -qF '| Opus 4.8 (\`claude-opus-4-8\`) | Opus 5.6 (\`claude-opus-5-6\`, standard) or Fable 5.2 (\`claude-fable-5-2\`, premium — \`approvals.premium\`) | high |' '$MM'"
check "the Fable 5.2 executor effort row is premium, on the user's word" \
  "grep -qF '| Fable 5.2 executor (\`claude-fable-5-2\`; premium, on the user'\''s word) |' '$MM' && grep -qF '| Fable 5.1 executor (\`claude-fable-5-1\`; deprecated, approved plans only) |' '$MM'"
check "Opus 4.8 compiled-binary executor row stays" \
  "grep -qF '| Reverse-engineering / vulnerability discovery in compiled binaries | Opus 4.8 executor (\`claude-opus-4-8\`) |' '$MM'"
check "Opus 5 executor row is marked a retired route" \
  "grep -qF '| Opus 5 executor (\`claude-opus-5\`; retired route, kept for approved older plans) |' '$MM'"

section "trusted-report research routing is on Opus 5.6"

check "trusted-report research routes to Opus 5.6 high" \
  "grep -qF '| A report the orchestrator will trust without re-verification | Opus 5.6 (\`claude-opus-5-6\`), high |' '$MM'"
check "near-1M-token reasoning research routes to Opus 4.8" \
  "grep -qF '| Reasoning over a near-1M-token surface | Opus 4.8 (\`claude-opus-4-8\`) | The only measured long-context reasoning result in the comparison set (GraphWalks 1M 68.1) |' '$MM'"
check "Opus 4.8 orchestrator profile is still kept" \
  "grep -qF 'references/orchestrator-opus-4-8.md' '$MM'"

section "executor prompts prohibit touching credential files"

check "Task Prompt Template forbids opening, printing, copying or transmitting credentials" \
  "sed -n '/^4\. \*\*Prohibitions:\*\*/,/^5\. \*\*Definition of done/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'Never open, print, copy or transmit credentials, tokens or configuration files that hold them (for example \`~/.codex\`, \`~/.claude\`, app configs with Authorization headers); if the task needs a secret, stop and report.'"

section "Codex routing offers a standard gpt-6.2-sol supervisor for all-Luna waves"

check "codex-routing names gpt-6.3-astra as the premium supervisor needing approvals.premium" \
  "grep -qF 'Use premium \`gpt-6.3-astra\` only for the role and exact ID authorized in \`approvals.premium\`' '$CP_ROUTING'"
check "codex-routing states the standard supervisor option" \
  "grep -qF 'The **standard supervisor** is a fresh \`gpt-6.2-sol\` at \`high\`' '$CP_ROUTING' && grep -qF 'Keep the exact IDs and recorded approvals of older plans' '$CP_ROUTING'"
check "codex-routing keeps the mandatory-stop rule for missing capabilities" \
  "grep -qF 'stop before launching and name the missing capability' '$CP_ROUTING'"

section "codex-routing and ship choose the wave supervisor at Gate 1, premium or standard"

check "codex-routing no longer names an available Astra supervisor as the default authoring choice" \
  "! grep -qF 'with an available independent \`gpt-6.3-astra\` supervisor' '$CP_ROUTING'"
check "codex-routing's Authoring decision paragraph names the Gate 1 choice" \
  "grep -qF 'chosen at Gate 1' '$CP_ROUTING'"
check "codex-routing lets the standard supervisor cover the Luna->Sol rung and Sol executors" \
  "grep -qF 'The standard \`gpt-6.2-sol\` supervisor covers every row of this table, the' '$CP_ROUTING' && grep -qF 'Luna→Sol rung and Sol executors included' '$CP_ROUTING' && ! grep -qF 'available only under an Astra supervisor' '$CP_ROUTING'"
check "ship no longer names a fresh Astra/high supervisor as the default GPT-5.6 route" \
  "! grep -qF 'Available GPT-5.6 executors with a fresh Astra/high supervisor' '$SH'"
check "ship names the Gate 1 supervisor choice, premium or standard, for GPT-6 executors" \
  "tr '\\n' ' ' < '$SH' | tr -s ' ' | grep -qF 'Available GPT-6 executors under the supervisor chosen at Gate 1 — premium \`gpt-6.3-astra\`/high with \`approvals.premium\`, or the standard \`gpt-6.2-sol\`/high for Luna and Sol waves — form an operational route through super-plan and multi-model without a separate calibration gate.'"

section "ship runs the plan's ci.commands after the final wave"

check "ship Stage 2 step 4 runs ci.commands after the final wave, before push" \
  "grep -qF 'push. After the final wave, also run the plan'\''s \`ci.commands\` before that' '$SH'"
check "multi-model Completion step runs ci.commands before the final wave's push" \
  "sed -n '/^9\. \*\*Completion\.\*\*/,/^   ended\.\$/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'Run the plan'\''s \`ci.commands\` exactly (in addition to the offline suite) before the final wave'\''s push, not after'"
check "multi-model Completion step exempts a none-CI plan and reds like the offline suite" \
  "grep -qF 'with \`ci: \"none: <reason>\"\` there is nothing' '$MM' && grep -qF 'stops completion exactly like a red' '$MM'"

section "GPT-6 Sol/Luna calibration states the measured Sol routes, Luna review still unsupported"

check "multi-model no longer carries the blanket no-review-or-supervisor sentence" \
  "! grep -qF 'no GPT-6 Sol or Luna review or supervisor' '$MM'"
check "multi-model states GPT-6 Luna review stays unsupported" \
  "grep -qF 'GPT-6 Luna review stays unsupported' '$MM' && grep -qF '(clean 0/3)' '$MM'"
check "multi-model names the two Sol routes as measured with numbers and limits" \
  "grep -qF 'The two Sol routes are now measured, replacing the earlier' '$MM' && grep -qF 'standard \`gpt-6-sol\` supervisor of' '$MM' && grep -qF '9/9 on 2026-09-23' '$MM' && grep -qF '9/9 on 2026-09-24 (×3)' '$MM' && grep -qF '≈3.2× cheaper than a \`gpt-6-astra\` supervisor' '$MM' && grep -qF 'two-task toy waves with correct work only' '$MM'"
check "multi-model names the measured gpt-6-sol review route" \
  "sed -n '/^### GPT calibration evidence/,/^## Overview/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'The \`gpt-6-sol\` review route recorded the critical-review strict gate clean 5/5 and planted 5/5 in each of two 2026-09-24 runs (10/10 and 10/10) and PR support 3/4 (one \`pr-gate-withheld\` miss)'"
check "multi-model no longer calls any Sol route uncalibrated" \
  "! grep -qi 'uncalibrated' '$MM'"

section "the Codex wave runner requires an escalated launch outside the sandbox (nested-sandbox)"

check "codex-wave-protocol quotes both measured nested-sandbox failure strings" \
  "sed -n '/^The runner shells out to/,/^## Commands and action loop/p' '$CP' | tr '\n' ' ' | tr -s ' ' | grep -qF 'failed to initialize in-process app-server client: Operation not permitted' && sed -n '/^The runner shells out to/,/^## Commands and action loop/p' '$CP' | tr '\n' ' ' | tr -s ' ' | grep -qF 'sandbox-exec: sandbox_apply: Operation not permitted'"
check "codex-wave-protocol names the nested-sandbox stop and its exit code" \
  "grep -qF 'nested-sandbox' '$CP' && grep -qF 'exit code 2' '$CP'"
check "codex-wave-protocol states the escalated-command requirement" \
  "grep -qF 'Run the runner command as an escalated command outside' '$CP' && grep -qF 'seatbelt sandboxes' '$CP' && grep -qF 'cannot nest' '$CP'"
check "multi-model Codex adapter selection launches the runner as an escalated command" \
  "sed -n '/^- Codex-only wave/,/^- Mixed or unknown-provider/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'Launch \`codex-wave-runner.mjs\` as an escalated command outside the Codex sandbox, never inside a sandboxed Codex session'"

section "the Table step shows the supervisor, premium status, and cost, with premium only on explicit user choice"

check "process step 4 table adds supervisor and premium status, and forbids estimates" \
  "sed -n '/^4\. \*\*Table\.\*\*/,/^5\. \*\*Write the wave plan file\*\*/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'The table also shows, per wave, the supervisor and whether it is premium.' && sed -n '/^4\. \*\*Table\.\*\*/,/^5\. \*\*Write the wave plan file\*\*/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'Never a time or cost estimate — not in the table, a progress update or the completion summary (super-plan: \"No time or cost estimates\").'"
check "process step 4 table gates premium on the user's word or a standing authorization, recorded in approvals.premium" \
  "sed -n '/^4\. \*\*Table\.\*\*/,/^5\. \*\*Write the wave plan file\*\*/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'Premium models are never the subject of a question. A premium model (Fable 5.2 / GPT-6.3 Astra / Gemini 4 Carbon, any role) is used only when the user said so: in this session, or through a standing authorization written in the user'\''s or the repository'\''s instruction files (\`AGENTS.md\`, \`CLAUDE.md\`), which counts as the user'\''s choice and is recorded in \`approvals.premium\` with its source — never filled in by the orchestrator for a choice the user did not make.'"
check "process step 3 groups for width by super-plan's Design for width rule" \
  "sed -n '/^3\. \*\*Plan\.\*\*/,/^4\. \*\*Table\.\*\*/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'Group for width'"

section "Step 0 identity guards stay byte-identical across phase files"
python3 - "$SH" "$MM" "$SP" "$CR" <<'PYGUARD'
from pathlib import Path
import sys
blocks=[]
for source in sys.argv[1:]:
    text=Path(source).read_text()
    start=text.index('## Step 0')
    ends=[text.index(x,start) for x in ['### User-facing communication','| Exact model id'] if x in text[start:]]
    blocks.append(text[start:min(ends)].strip())
assert len(set(blocks)) == 1, 'Active-seat identity guards drifted'
PYGUARD
expect "Step 0 identity guards stay byte-identical" "0" "$?"
check "multi-model's Step 0 range contains the CLAUDE_EFFORT read" \
  "sed -n '/^## Step 0/,/^| Exact model id/p' '$MM' | grep -qF 'printenv CLAUDE_EFFORT'"

section "the Wave Plan Artifact example matches the real status/base header plus json wave-plan format"

check "wave plan artifact opens with the unfenced status/base header" \
  "sed -n '/^## Wave Plan Artifact\$/,/^## Task Prompt Template/p' '$MM' | grep -qF 'status: active' && sed -n '/^## Wave Plan Artifact\$/,/^## Task Prompt Template/p' '$MM' | grep -qF 'base: 7c05ff5'"
check "wave plan artifact uses one fenced json wave-plan block with ci, e2e and waves" \
  "sed -n '/^## Wave Plan Artifact\$/,/^## Task Prompt Template/p' '$MM' | grep -qF '\`\`\`json wave-plan' && sed -n '/^## Wave Plan Artifact\$/,/^## Task Prompt Template/p' '$MM' | grep -qF '\"waves\":' && sed -n '/^## Wave Plan Artifact\$/,/^## Task Prompt Template/p' '$MM' | grep -qF '\"ci\":' && sed -n '/^## Wave Plan Artifact\$/,/^## Task Prompt Template/p' '$MM' | grep -qF '\"e2e\":'"
check "wave plan artifact example nests a Sonnet task that keeps the default ladder under a claude-opus-5-6 supervisor" \
  "sed -n '/^## Wave Plan Artifact\$/,/^## Task Prompt Template/p' '$MM' | grep -qF '\"model\": \"claude-opus-5-6\"' && sed -n '/^## Wave Plan Artifact\$/,/^## Task Prompt Template/p' '$MM' | grep -qF '\"executor\": { \"model\": \"claude-sonnet-5-6\"' && ! sed -n '/^## Wave Plan Artifact\$/,/^## Task Prompt Template/p' '$MM' | grep -qF '\"ladder\"'"
check "wave plan artifact points to super-plan's Plan Format for the full schema" \
  "sed -n '/^## Wave Plan Artifact\$/,/^## Task Prompt Template/p' '$MM' | grep -qF 'super-plan'\''s Plan Format'"

section "contract amendment recognizes blocked-on-sibling as a third, no-question kind"

check "contract-amendment names three kinds of amendment" \
  "grep -qF 'Three kinds of amendment' '$CAM'"
check "contract-amendment states the blocked-on-sibling amendment kind" \
  "tr '\n' ' ' < '$CAM' | tr -s ' ' | grep -qF 'move the task into a wave after its producer merges (or merge it into the producer'\''s task); never widen \`files_allowed\` into a sibling'\''s files. No user question is needed: no check is removed.'"

section "multi-model Task Prompt Template carries blocked-on-sibling and its done-definition exception"

check "Task Prompt Template dead-end protocol names blocked-on-sibling with the executor-prompt wording" \
  "sed -n '/^3\. \*\*Dead-end protocol:\*\*/,/^4\. \*\*Prohibitions:\*\*/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'If your task needs an artifact that another task of this wave is producing (a file, fixture, function or behavior missing from your worktree), stop and report \`blocked-on-sibling: <what is missing and which task makes it>\`; do not invent it and do not commit a placeholder.'"
check "Task Prompt Template definition of done exempts a dead-end-protocol stop" \
  "sed -n '/^5\. \*\*Definition of done/,/^6\. \*\*Contract:\*\*/p' '$MM' | tr '\n' ' ' | tr -s ' ' | grep -qF 'unless the executor stopped under the dead-end protocol'"

summary
