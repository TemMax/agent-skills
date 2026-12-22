#!/usr/bin/env bash
# Tier 2 — the invariants a skill's behaviour depends on.
#
# Honest about what this tier is: assertions over prose. It catches a rule being
# deleted or silently reworded, and it caught nothing in the 2026-08-11 review,
# where all three serious findings came from probing behaviour instead. So only
# load-bearing text lives here — a line whose loss changes what the agent DOES,
# or reopens a defect that has already cost us once. Wording that is merely nice
# is deliberately not pinned: a suite that fails on rephrasing gets neutered.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
. tests/lib.sh

CR="$(contract_source plugins/code-review/skills/critical-review/SKILL.md)"
MM="$(mktemp)"
trap 'rm -f "$MM"' EXIT
python3 tests/lib/skill-source.py plugins/orchestration/skills/multi-model/SKILL.md > "$MM"
CWA=plugins/orchestration/skills/multi-model/references/claude-wave-adapter.md
CAM=plugins/orchestration/skills/multi-model/references/contract-amendment.md
VD=plugins/orchestration/skills/multi-model/references/verdicts.md
ODH=plugins/orchestration/skills/multi-model/references/orchestrator-drift-hook.md
SP="$(contract_source plugins/orchestration/skills/super-plan/SKILL.md)"
SH="$(contract_source plugins/orchestration/skills/ship/SKILL.md)"

section "critical-review: the PR read must be able to answer what it promises"
# REST exposes no thread id and no resolution state, so a REST-based read makes
# thread classification and the whole fix phase impossible.
check "threads are read over GraphQL"          "grep -q 'reviewThreads(first:100, after:\$endCursor)' $CR"
check "the read is paginated"                  "grep -q -- '--paginate' $CR"
check "REST is not invoked for inline threads" "! grep -q 'gh api repos/{owner}/{repo}/pulls/<n>/comments' $CR"
check "per-thread write capability is fetched" "grep -q 'viewerCanReply viewerCanResolve' $CR"
check "node count is reconciled"               "grep -q 'totalCount' $CR"

section "critical-review: rules that stop the fix phase harming a PR"
check "findings carry provenance"              "grep -q 'thread:<threadId>:<rootCommentDatabaseId>' $CR"
check "replies carry the idempotency marker"   "grep -q 'critical-review-fix-reply' $CR"
check "skip on the marker, not on authorship"  "grep -q 'never on bare authorship' $CR"
check "push precedes replies"                  "grep -q 'push\` → replies → resolves' $CR"
check "resolve only on a complete fix"         "grep -q 'closes the comment completely' $CR"
check "cancel is a soft reset"                 "grep -q 'git reset --soft' $CR"
check "reply language follows the thread"      "grep -q 'language of the thread being answered' $CR"

section "multi-model: wave isolation, where a wrong base blocks correct work"
check "per-task worktree"                      "grep -q 'its own git worktree' $MM"
check "branch convention"                      "grep -q 'wave/<task-id>' $MM"
check "base is the fork point, not local HEAD" "grep -q 'not your local' $MM"
check "the fork point is named"                "grep -q 'origin/<default-branch>' $MM"

section "multi-model: the contract a supervisor can actually decide"
for k in files_allowed files_forbidden must_run forbidden_moves report_must_answer; do
  check "contract field $k" "grep -q '$k' $MM"
done
check "evidence is a contract term"            "grep -q 'evidence: required' $MM"
check "a claim without output is a violation"  "grep -q 'violation in its own right' $MM"

section "multi-model: supervision that cannot be skipped or gamed"
check "supervision is a stage, not advice"     "grep -q 'not an instruction to self-check' $MM"
check "artifacts only"                         "grep -q 'artifacts only' $VD"
check "paste reproduction is a fact, not a class" "grep -q 'pasteReproduced' $VD"
check "no class asks the model to judge honesty" "! grep -q 'forged-evidence' $MM $VD"
check "remarks do not block"                   "grep -q 'remarks' $VD"
check "the ladder has a terminal rung"         "grep -q 'already the strongest' $MM"
check "blocking threshold above suspicion"     "grep -q 'Blocking correct work' $VD"
check "supervisor prompt is referenced"        "grep -q 'references/supervisor-prompt.md' $MM"
check "supervisor routing table exists"        "grep -q 'Choosing the supervisor' $MM"
check "supervisor row picked by strongest model, rungs included" \
  "grep -qF 'ladder rungs included' $MM"
check "the judge is never a weaker tier than the executor"  "grep -qF \"Never a weaker tier than the executor's\" $MM"
check "the judge may be the executor's own model"  "grep -qF 'The same model may supervise its own tier' $MM && ! grep -qF \"never the executor's own model\" $MM"
check "the wave runner ships as a file" \
  "[ -f plugins/orchestration/skills/multi-model/references/wave-runner.workflow.mjs ]"
check "the Claude adapter points at the shipped runner" "grep -q 'wave-runner.workflow.mjs' $CWA"
check "default path is invoking, not writing"  "grep -q 'invoke the shipped runner' $MM"
check "the filesystem constraint is named"     "grep -q 'supervisorPromptText' $CWA"
check "the Claude adapter names the launcher generator" "grep -qF 'wave-launch.mjs' $CWA"
check "the scriptPath restriction is stated" \
  "grep -qF 'accepts \`scriptPath\` only inside the working directory or an added' $CWA"
check "the launcher generator ships" \
  "[ -f plugins/orchestration/skills/multi-model/references/wave-launch.mjs ]"
check "the runner reads embedded WAVE_ARGS" \
  "grep -qF \"typeof WAVE_ARGS !== 'undefined'\" plugins/orchestration/skills/multi-model/references/wave-runner.workflow.mjs"
check "no ladder row resurrects the forgery class" "! grep -qi 'forged evidence' $MM"

CP=plugins/orchestration/skills/multi-model/references/codex-wave-protocol.md
CS=plugins/orchestration/skills/multi-model/references/codex-wave-state.mjs
WR=plugins/orchestration/skills/multi-model/references/wave-runner.workflow.mjs

section "multi-model: Codex-native supervision preserves the shared contract"
check "GPT waves use the Codex adapter"             "grep -qF 'references/codex-wave-protocol.md' $MM"
check "no fresh Codex runner may be written"        "grep -qF 'Never write a fresh runner' $MM"
check "Codex spawn arguments are explicit"          "grep -qF 'model and reasoning_effort' $MM"
check "Codex helper declares exactly seven commands" \
  "sed -n '/^\`\`\`text$/, /^\`\`\`$/p' $CP | grep -qFx 'init  next  record-executor  verify  supervisor-prompt  record-verdict  summary'"
check "Codex supervisor is a fresh distinct role handle" "grep -qF 'distinct from executor handles' $CP"
check "approved plan outranks profile during execution" \
  "grep -qF 'approved plan is authoritative for adapter execution' $MM"
check "Codex linter uses a sibling-skill path" \
  "grep -qF '../super-plan/references/plan-lint.mjs' $CP"
check "Codex helper path has a declared base" \
  "grep -qF 'multi-model skill base directory' $CP"
check "child reuse requires matching role model effort" \
  "grep -qF 'same role, exact model, and exact effort' $CP"
check "changed retry tuple uses fresh spawn" \
  "grep -qF 'model or effort changes' $CP"
check "missing followup_task falls back to a fresh spawn" \
  "grep -qF 'followup_task is optional' $CP && grep -qF 'unavailable, use a fresh spawn_agent' $CP"
check "native tool-unavailable requires a missing essential tool" \
  "grep -qF 'tool-unavailable only when spawn_agent or wait_agent is unavailable' $CP"
check "spawn identities are valid and collision-free" \
  "grep -qF 'wave_<task_id>_<role>_<spawn_id>' $CP"
check "executor and supervisor examples name model" \
  "[ \$(grep -cF 'model: action.model' $CP) -eq 2 ]"
check "executor and supervisor examples name effort" \
  "[ \$(grep -cF 'reasoning_effort: action.effort' $CP) -eq 2 ]"
check "Codex protocol names the deterministic runner as its default" \
  "grep -qF 'codex-wave-runner.mjs' $CP"
check "Codex protocol's runner section names --add-dir for .git access" \
  "sed -n '/^## Default: the deterministic runner\$/,/^## /p' $CP | grep -qF -- '--add-dir'"
check "Codex protocol keeps the native action loop heading" \
  "grep -qF '## Commands and action loop' $CP"
check "multi-model Host adapter names the deterministic runner" \
  "grep -qF 'codex-wave-runner.mjs' $MM"
check "omitted publication defaults exactly to normal push in its boundary" \
  "sed -n '/^### Invocation publication contract$/,/^- Claude-only wave:/p' $MM | tr '\\n' ' ' | tr -s ' ' | grep -qF '\`publication\` is optional: if omitted, it means exactly \`publication: push\` and preserves all normal behavior.'"
check "local publication is explicit critical-review-only and never inferred" \
  "sed -n '/^### Invocation publication contract$/,/^- Claude-only wave:/p' $MM | tr '\\n' ' ' | tr -s ' ' | grep -qF 'Only \`publication: local\` must be explicit; only the enclosing critical-review post-review fix flow may request it; it is never inferred from host or model.'"
check "Claude local completion integrates reviews and returns without push" \
  "sed -n '/^Claude adapter completion /,/^4[.] Act on the returned statuses/p' $CWA | tr '\\n' ' ' | tr -s ' ' | grep -qF 'With \`publication: local\`, merge branches in plan order only into the local feature branch, run the shared full-wave review, return the resulting local feature-branch commit(s), task branches, and verdict evidence, and do no push.'"
check "Claude normal completion still pushes" \
  "sed -n '/^Claude adapter completion /,/^4[.] Act on the returned statuses/p' $CWA | tr '\\n' ' ' | tr -s ' ' | grep -qF '\`publication: push\` merges branches in plan order, runs the shared full-wave review, and pushes exactly as normal.'"
check "Codex local completion returns reviewed local artifacts without push" \
  "sed -n '/^9[.] On \`merge-ready\`/,/^The action loop/p' $CP | tr '\\n' ' ' | tr -s ' ' | grep -qF 'In \`publication: local\` mode, merge only into the local feature branch, keep the shared full-wave review, return its resulting local commit(s), task branch names, helper summary, and verdict evidence to the caller, and do no push.'"
check "Codex local completion cannot create an unpushed next base" \
  "sed -n '/^9[.] On \`merge-ready\`/,/^The action loop/p' $CP | tr '\\n' ' ' | tr -s ' ' | grep -qF 'Local mode does not derive or initialize a later wave from that unpushed base.'"
check "Codex local transaction stops instead of publishing unsafe dependent bases" \
  "sed -n '/^9[.] On \`merge-ready\`/,/^The action loop/p' $CP | tr '\\n' ' ' | tr -s ' ' | grep -qF 'If approved fixes need dependent bases that cannot safely fit in this one supervised wave, stop before publication.'"
check "Codex normal completion still pushes before next base" \
  "sed -n '/^9[.] On \`merge-ready\`/,/^The action loop/p' $CP | tr '\\n' ' ' | tr -s ' ' | grep -qF 'In normal \`publication: push\` mode, multi-model pushes and then derives the next wave'"
check "publication remains outside Workflow and the state helper" \
  "! grep -q 'publication' $WR && ! grep -q 'publication' $CS"

section "multi-model: research fan-out is routed, never inherited"
check "the research routing table exists"      "grep -q 'Research Routing' $MM"
check "inheritance is named as the bug"        "grep -q 'spawn a research agent without naming its model' $MM"
check "not-found is a valid answer"            "grep -q 'is a valid and expected answer' $MM"
check "answering from memory is forbidden"     "grep -q 'answering from memory' $MM"
check "super-plan routes research through it"  "grep -q 'Research Routing' $SP"
check "the fable profile routes research off-seat" \
  "grep -q 'Research Routing' plugins/orchestration/skills/multi-model/references/orchestrator-fable-5.md"

WR=plugins/orchestration/skills/multi-model/references/wave-runner.workflow.mjs
SUPP=plugins/orchestration/skills/multi-model/references/supervisor-prompt.md

section "multi-model: mechanical verification pays no judge for script-decidable facts"
check "the runner has a verify stage"           "grep -q 'Mechanical verification' $WR"
check "the verifier stage fails open"           "grep -q 'Fail-open' $WR"
check "mechanical repeat goes to the judge"     "grep -q 'Once per rule' $WR"
check "commit discipline is in the executor prompt" "grep -q 'git log --oneline' $WR"
check "long commands classified by kind in the runner" "grep -q 'in the background' $WR"
check "the supervisor may lean on verifier facts" "grep -q 'VERIFIER FACTS' $SUPP"
check "the supervisor backgrounds long commands"  "grep -q 'never by predicted duration' $SUPP"
check "the skill documents the verify stage"    "grep -q 'Mechanical verification before the judge' $VD"
check "contracts are preflighted at the base"   "grep -q 'Preflight the contracts at the base' $CWA"
check "amendments propagate only mechanically"  "grep -q 'An amendment exists only when the plan file is edited' $CAM"
check "single-task invocations are allowed"     "grep -q 'parallel single-task runner invocations' $CWA"

section "super-plan and ship: sizing, scoped gates, acceptance references"
check "task right-sizing is a rule"             "grep -q 'Right-size every task' $SP"
check "gates are scoped to the task's files"    "grep -q 'gates to its files' $SP"
check "base expectations are recorded"          "grep -q 'expected base status' $SP"
check "acceptance references exist"             "grep -q 'Acceptance References' $SP"
check "ship preflights before the first wave"   "grep -q 'contract preflight at the pushed tip' $SH"
check "unverified references reach the PR body" "grep -q 'Not verified — manual QA needed' $SH"
check "the runtime pass probes capability, not names" "grep -q 'described capability' $SH"

section "multi-model: the lifecycle belongs to the orchestrator, not the user"
check "plan is opened at launch"               "grep -q 'Write the wave plan file' $MM"
check "plan is closed at completion"           "grep -q 'Set the wave plan.*status: done' $MM"
check "the user never hand-edits it"           "grep -q 'You own both transitions' $MM"
check "status gate fails closed"               "grep -q 'first code fence' $ODH"
check "branch gate reads declared branches"    "grep -q 'declared branches only' $ODH"

section "multi-model: the evidence base for every anti-deception rule"
# Losing a citation turns a measured rule into an opinion. Each of these points
# at a specific page in references/model-dossiers.md.
for c in "161–163" "109–110" "171–181" "p. 81" "37–39" "170–171" "33–35" "122–124" "202–203"; do
  check "citation $c survives" "grep -qF '$c' $MM"
done

section "Both skills: rules must be findable by the model that needs them"
check "critical-review names the fix-phase triggers" \
  "sed -n '3p' $CR | grep -qF 'optional follow-up fixes and thread resolution'"
check "multi-model names Claude and GPT executors" \
  "sed -n '3p' $MM | grep -qF 'routed across Claude or Codex agents'"

section "super-plan: planning that lands wave-ready"
check "the skill exists"                        "[ -f $SP ]"
check "the lint script ships"                   "[ -f plugins/orchestration/skills/super-plan/references/plan-lint.mjs ]"
check "lint is mandatory before the plan gate"  "grep -q 'plan-lint.mjs' $SP"
check "same-wave file overlap is forbidden"     "grep -q 'must not share files' $SP"
check "questions are batched, not dripped"      "grep -q 'Collect genuine product forks in one batch' $SP"
check "questions use host-neutral interaction"  "grep -q 'host-native structured input tool' $SP"
check "status transitions stay with execution"  "grep -q 'status transitions belong' $SP"
check "headless mode records assumptions"       "grep -q 'Assumptions (would ask)' $SP"
check "superpowers attribution survives"        "grep -q 'Jesse Vincent' $SP"
check "the MIT notice ships"                    "[ -f plugins/orchestration/skills/super-plan/references/LICENSE-superpowers ]"
check "plan model fields are provider-specific" \
  "sed -n '/^## Plan Format$/,/^## Acceptance References$/p' $SP | grep -qF '| Codex | \`gpt-6.2-sol\`, \`gpt-6.1-sol\`, \`gpt-6-sol\`, \`gpt-6-luna\`, \`gpt-5.6-sol\`, \`gpt-5.6-terra\`, \`gpt-5.6-luna\` |'"
check "profile table lists gpt-6.1-sol" \
  "grep -qF '| \`gpt-6.1-sol\` | \`../multi-model/references/orchestrator-gpt-6-1-sol.md\` |' $SP"
check "new Codex plans route executors to gpt-6.2-sol" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'New Codex plans route executors to \`gpt-6.2-sol\`'"
check "bare GPT alias is excluded from plan fields" \
  "sed -n '/^## Plan Format$/,/^## Acceptance References$/p' $SP | grep -qF '\`gpt-5.6\` is never a plan id'"
check "profile rather than host defaults routes every plan role" \
  "grep -qF 'active profile chooses executor, supervisor, ladder, and effort' $SP"
check "planning rejects a mixed-provider wave before Gate 2" \
  "grep -qF 'mixed-provider wave is a planning defect to fix before Gate 2' $SP"
check "Codex rework stays outside the model-transition ladder" \
  "grep -qF 'same-model raised-effort rework is state-machine behavior' $SP && grep -qF 'ladder lists model transitions only' $SP"
check "wave supervisor is chosen over executors and ladder rungs" \
  "grep -qF 'every executor AND every ladder rung' $SP"

section "super-plan: plan quality — ci, e2e, premium approvals, seam audit, no estimates, width"
# 2026-09-22 ship run: the plan missed the repo's exact CI entrypoint and
# never ran the shipped corpus through the real CLI end to end, both
# surfacing only at final review. These keys and the Seam audit step exist
# to catch that class of defect before execution, not after.
check "research records the repo's CI entrypoints"  "grep -qF '.github/workflows/*.yml' $SP"
check "plan format documents the ci key"            "grep -qF '\`ci\`:' $SP"
check "plan format documents the e2e key"            "grep -qF '\`e2e\`:' $SP"
check "plan format documents approvals.premium"      "grep -qF '\`approvals.premium\`:' $SP"
check "approvals.premium is tied to the premium models" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'whenever \`claude-fable-5-2\`, \`gpt-6.3-astra\` or the deprecated \`claude-fable-5-1\` appears in any role'"
check "the linter is said to enforce ci, e2e and approvals.premium" \
  "grep -qF 'The linter enforces all three' $SP"
check "the example wave-plan shows approvals.premium for its fable-5.2 supervisor" \
  "sed -n '/^   \`\`\`json wave-plan$/,/^   \`\`\`$/p' $SP | grep -qF '\"claude-fable-5-2\"' && sed -n '/^   \`\`\`json wave-plan$/,/^   \`\`\`$/p' $SP | grep -qF '\"premium\"'"
check "premium supervision needs the user's word or a standing authorization" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'A premium model (Fable 5.2 / GPT-6.3 Astra / Gemini 4 Carbon, any role) is used only when the user said so in this session, or through a standing authorization written in the user'\''s or the repository'\''s instruction files (\`AGENTS.md\`, \`CLAUDE.md\`); record it in \`approvals.premium\` with the source in \`reason\`. Without an authorization, use the standard route.'"
check "the Seam audit step exists"                     "grep -qF '**Seam audit.**' $SP"
check "the Seam audit runs before lint"                "grep -qF 'Fix what it finds before lint' $SP"
check "the Seam audit uses the cheap route" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'claude-sonnet-5-6\` at \`medium\`, spawned through the Agent tool with the alias \`sonnet\`, the effort parameter set to \`medium\` and that full ID named in the prompt (multi-model'\''s alias table, probed 2026-12-21), or as a one-agent Workflow \`agent()\` with that full ID and effort; Codex: \`gpt-6.2-sol\` at \`medium\`'"
check "the Seam audit explicitly checks the same-task rule for changed formats/signatures/fixtures" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'It also checks the same-task rule' && tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'for every changed format, signature or fixture, find every reader of it and require that reader be in the same task as the change'"
check "the Seam audit lists per-task artifacts absent at the wave's base and fails on same-wave sibling production" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF \"it lists the artifacts that task reads that do not exist at the wave's base\" && tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'fails the plan when a same-wave sibling produces any of them'"
check "the Seam audit names its measured cause: no file-ownership conflicts is not a pass on its own" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF '\"No file-ownership conflicts\" is not a pass on' && tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF \"the pilot's audit reported exactly that and missed the dependency\""
check "the Tasks step states the same-task rule for a change and what it breaks" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'A change and the test helper, fixture or shared file it breaks belong to the same task' && tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'even in one wave — leaves each task'\''s own checks red; across waves it leaves a wave'\''s merge red'"
check "the same-task rule names its measured cause" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'a sibling-task helper anchored on fixture text broke when an eval planner moved the helper change to a later wave'"
check "the sibling-dependency rule requires the exact wave-relative phrase" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'produced by another task of the same wave'"
check "the sibling-dependency rule names the blocked-on-sibling report" \
  "grep -qF 'blocked-on-sibling' $SP"
check "the sibling-dependency rule states file-disjoint tasks are not dependency-free" \
  "grep -qF 'File-disjoint tasks are not dependency-free' $SP"
check "the sibling-dependency rule names its measured cause" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF \"a README task documenting a same-wave CLI's output on a same-wave fixture\" && tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF \"ship-smoke's doc task describing a same-wave guard\""
check "the sibling-dependency rule has its own bold lead-in, separate from the change-breaks rule" \
  "grep -qF '**Order consumers after producers.**' $SP"
check "a reader of a changed format, signature, fixture or shared file never moves to a later wave" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'A reader of a changed format, signature, fixture or shared file stays in the same task — never a later wave'"
check "the e2e task sits after every task whose entrypoints or fixtures it runs" \
  "grep -qF 'after every task whose entrypoints or fixtures it runs' $SP"
check "e2e fixture/output documentation stays in the e2e task or a later documentation-only wave" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'goes into the e2e task or a later documentation-only wave'"
check "the Sol supervisor line names its measured fixture and wave evidence" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'GPT-6.2 Sol passed the supervisor fixture 9/9 and accepted a fresh executor'\''s verified commit on 2026-11-17)'"
WCM=tests/eval/wave-cost-measurements-2026-09-24.md
check "measurements record their price source"         "grep -qF 'tests/eval/telemetry/prices.json' $WCM"
check "measurements record Opus 5"                     "grep -qF '| \`claude-opus-5\` | 5 | 0.5 | 25 |' $WCM"
check "measurements record Haiku 4.5"                  "grep -qF '| \`claude-haiku-4-5-20251001\` | 1 | 0.1 | 5 |' $WCM"
check "Gate 1 fixes wave shape before the supervisor choice" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qiF \"fix each wave's executor tiers and ladder shape at Gate 1\""
check "a changed wave shape takes the fitting standard supervisor, said in the Gate 2 message" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'pick the fitting standard supervisor and say so in the Gate 2 message; when no standard supervisor fits and there is no premium authorization, apply the rule above for a task with no standard delegated route. Never carry the stale supervisor forward.'"
check "only a wave in which Astra executes needs the Astra supervisor" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'an Astra executor or rung requires a fresh supervisor on its exact Astra ID' && ! tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'executor has no standard supervisor'"
check "super-plan records ship's Stage 3 review child in the plan's review key, Sol measured with a strict-gate line" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'critical-review child' && tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'the standard measured review route \`gpt-6.2-sol\` — strict review gate clean 10/10, planted 10/10; PR support 4/4 on 2026-11-17 — or \`gpt-6.3-astra\` only with a premium authorization, recorded in \`approvals.premium\`. ship never picks one.'"
check "super-plan documents the optional review key next to ci/e2e/approvals" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'optional (without it ship uses the standard measured review route without asking)' && grep -qF '\"review\"' $SP"
check "super-plan says the linter also checks the review key" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'It also checks the optional \`review\` key'"
check "the review key is documented as an object with model and effort" \
  "grep -qF '\"review\": {\"model\": \"gpt-6.2-sol\", \"effort\": \"high\"}' $SP && grep -qF '\"review\": {\"model\":' $SP"
check "no wording in super-plan is left uncalibrated" \
  "! grep -qi 'uncalibrated' $SP"
check "the supervisor-vs-executor example names Opus 5.6 as its own rung's supervisor" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'a \`claude-sonnet-5-6\` executor with a \`claude-opus-5-6\` rung is supervised by Opus 5.6'"
check "an omitted ladder is left omitted so a rejected task can escalate" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'leave it omitted so a rejected task can escalate' && ! tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'collides with the supervisor'"
check "headless mode uses standard supervisors by default" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'A headless run uses'"
check "headless mode invents no approvals.premium" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'the plan carries no \`approvals.premium\` invented by the model'"
check "Gate 1 reports the routes without a price and does not wait" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'and the routes (the supervisor and, on Codex, the review model — named, never priced). Do not wait for an answer: go on to the tasks.'"
check "Gate 2 shows the plan's shape, never a duration or a cost" \
  "tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'critical path as a chain of waves' && tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'Never a duration or a cost'"
check "super-plan forbids time and cost estimates everywhere" \
  "grep -qF '## No time or cost estimates' $SP && tr '\\n' ' ' < $SP | tr -s ' ' | grep -qF 'Never predict how long a plan, a wave or a task will take'"
check "super-plan no longer estimates" \
  "! grep -qF 'estimates.md' $SP && ! grep -qiF 'prior, not a promise' $SP && ! grep -qF 'estimated cost' $SP"
check "the estimates reference left the skill" \
  "[ ! -e plugins/orchestration/skills/super-plan/references/estimates.md ]"
check "super-plan designs for width" \
  "grep -qF '**Design for width.**' $SP && grep -qF 'cut \`files_allowed\` by file' $SP && grep -qF '## Parallelism' $SP"
check "the width rule names its measured cause" \
  "grep -qF '14 waves of one task each' $SP"
check "Step 0 effort: Claude reads CLAUDE_EFFORT through the shell, never on Codex" \
  "grep -qF 'run \`printenv CLAUDE_EFFORT\` once with the shell tool' $SP && grep -qF 'Never read \`CLAUDE_EFFORT\` on a Codex host' $SP"

section "ship: the conductor that adds no machinery"
check "the skill exists"                        "[ -f $SH ]"
check "ship adds no machinery"                  "grep -q 'ship adds no machinery' $SH"
check "ship adds no gate of its own"            "tr '\\n' ' ' < $SH | tr -s ' ' | grep -qF 'ship adds no gate of its own and asks nothing before planning'"
check "ship defers fix routing to critical-review" "grep -qF 'shared Post-Review Fix Protocol' $SH"
check "the merge stays with the user"           "grep -q 'merge stays with the user' $SH"
check "wave bases are copied, never typed"      "grep -q 'rev-parse' $SH"
check "thread phase keeps critical-review's gate" "grep -q 'push → replies → resolves' $SH"
check "ship preserves the plan provider and exact model effort ids" \
  "grep -qF 'consume the approved plan’s provider and preserve its exact model and effort ids verbatim' $SH"
check "ship routes provider protocol selection through multi-model" \
  "grep -qF 'native Codex protocol for Codex plan waves and the Claude Workflow adapter for Claude plan waves' $SH"
check "ship does not take over provider execution" \
  "grep -qF 'Only multi-model selects that adapter and owns all subagent execution' $SH && grep -qF 'ship never invokes provider CLIs, adapter workflows, or state helpers itself' $SH"
check "post-review fixes include own findings without threads" \
  "grep -qF 'without waiting for a request, for every finding that produces a fix, including an \`own\` finding with no PR threads' $SH"
check "review fix commits are verified first, then pushed to the user's own pull request without a question" \
  "grep -qF 'Critical-review commits and verifies every resulting fix before publication' $SH && grep -qF 'branch of the user'\''s own pull request without a question and reports what' $SH && grep -qF 'The order is always \`push → replies → resolves\`' $SH"
check "post-review behavior fixes are not pushed like ordinary waves" \
  "! sed -n '/^## Stage 3 — Review$/,/^## Stage 4 — Handoff$/p' $SH | grep -qF 'pushed like any wave'"
check "ship does not duplicate review-fix routing" \
  "sed -n '/^## Stage 3 — Review$/,/^## Stage 4 — Handoff$/p' $SH | grep -qF 'ship never adds inline prose routing or a parallel routing table'"

section "Fable 5.1: every skill routes the new model ID to its own profile"
OF=plugins/orchestration/skills/multi-model/references/orchestrator-fable-5-1.md
RF=plugins/code-review/skills/critical-review/references/reviewer-fable-5-1.md

check "Step 0: multi-model routes fable-5-1 to its profile" \
  "grep -qF '| \`claude-fable-5-1\` | \`references/orchestrator-fable-5-1.md\` |' $MM"
check "Step 0: super-plan routes fable-5-1 to its profile" \
  "grep -qF '| \`claude-fable-5-1\` | \`../multi-model/references/orchestrator-fable-5-1.md\` |' $SP"
check "Step 0: ship routes fable-5-1 to its profile" \
  "grep -qF '| \`claude-fable-5-1\` | \`../multi-model/references/orchestrator-fable-5-1.md\` |' $SH"
check "Step 0: critical-review routes fable-5-1 to its profile" \
  "grep -qF '| \`claude-fable-5-1\` | \`references/reviewer-fable-5-1.md\` |' $CR"

check "the fable-5 row survives in multi-model"     "grep -qF '| \`claude-fable-5\` ' $MM"
check "the fable-5 row survives in super-plan"      "grep -qF '| \`claude-fable-5\` ' $SP"
check "the fable-5 row survives in ship"            "grep -qF '| \`claude-fable-5\` ' $SH"
check "the fable-5 row survives in critical-review" "grep -qF '| \`claude-fable-5\` ' $CR"

check "the orchestrator fable-5.1 profile ships"    "[ -f $OF ]"
check "the orchestrator profile gates on its model id" "grep -qF 'claude-fable-5-1' $OF"
check "the orchestrator profile tells a mismatched model to stop" \
  "grep -qF 'stop reading it' $OF"
check "the reviewer fable-5.1 profile ships"        "[ -f $RF ]"
check "the reviewer profile gates on its model id"  "grep -qF 'claude-fable-5-1' $RF"
check "the reviewer profile tells a mismatched model to stop" \
  "grep -qF 'stop reading it' $RF"

check "the 5.1 orchestrator profile routes research off-seat" \
  "grep -q 'Research Routing' $OF"
check "the 5.1 profile pins no fixed effort level" \
  "grep -qF 'No fixed level is pinned' $OF"
check "the 5.1 profile keeps its medium guidance for approved plans only" "grep -qF 'Deprecated route kept for approved plans only' $OF"

check "the judge-bias rule survives"                "grep -qF 'told the author is Claude' $MM"
check "the judge-bias citation survives"            "grep -qF 'p. 124' $MM"
check "the judge prompt rule names the omission"    "grep -qF 'never names the executor' $MM"
check "the shipped judge prompt never names the executor's model" \
  "! sed -n '/^function supervisorPrompt/,/^}/p' $WR | grep -q 'executor'"

check "the supervisor table names Opus 5.6 in a fresh session as Opus 5.6's judge, Fable 5.2 as premium" \
  "grep -qF '| Opus 5.6 (\`claude-opus-5-6\`) | Opus 5.6 (\`claude-opus-5-6\`) in a fresh session; Fable 5.2 (\`claude-fable-5-2\`) is the premium alternative | high |' $MM"
check "the supervisor table names Opus 5.6 as Opus 5's judge, Fable 5.2 as premium" \
  "grep -qF '| Opus 5 (\`claude-opus-5\`) | Opus 5.6 (\`claude-opus-5-6\`); Fable 5.2 (\`claude-fable-5-2\`) is the premium alternative | high |' $MM"
check "Anti-Deception: untrusted text is passed by path" \
  "grep -qF '| Never paste untrusted third-party text into an executor prompt — pass a path |' $MM"
check "Anti-Deception: no relayed authorization the user did not give" \
  "grep -qF '| Never relay an authorization the user did not give |' $MM"
check "Anti-Deception: reports are judged by artifacts, not tone" \
  "grep -qF '| Judge reports by artifacts, not tone |' $MM"

check "the multi-model dossier has a Fable 5.1 section" \
  "grep -q '^## Fable 5.1' plugins/orchestration/skills/multi-model/references/model-dossiers.md"
check "the reviewer dossier has a Fable 5.1 section" \
  "grep -q '^## Fable 5.1 as a reviewer of its own code' plugins/code-review/skills/critical-review/references/reviewer-dossier.md"

check "model routing doc carries the fable-5.1 row" "grep -qF '| \`claude-fable-5-1\` |' docs/model-routing.md"
check "multi-model still routes Fable 5.1"         "grep -qF '| \`claude-fable-5-1\` | \`references/orchestrator-fable-5-1.md\` |' $MM"

section "Opus 5.6 is supported"
OO56=plugins/orchestration/skills/multi-model/references/orchestrator-opus-5-6.md
RO56=plugins/code-review/skills/critical-review/references/reviewer-opus-5-6.md

check "Step 0: multi-model routes opus-5-6 (any suffix) to its profile" \
  "grep -qF '| \`claude-opus-5-6\` (any context-window suffix) | \`references/orchestrator-opus-5-6.md\` |' $MM"
check "Step 0: super-plan routes opus-5-6 (any suffix) to its profile" \
  "grep -qF '| \`claude-opus-5-6\` (any context-window suffix) | \`../multi-model/references/orchestrator-opus-5-6.md\` |' $SP"
check "Step 0: ship routes opus-5-6 (any suffix) to its profile" \
  "grep -qF '| \`claude-opus-5-6\` (any context-window suffix) | \`../multi-model/references/orchestrator-opus-5-6.md\` |' $SH"
check "Step 0: critical-review routes opus-5-6 (any suffix) to its profile" \
  "grep -qF '| \`claude-opus-5-6\` (any context-window suffix) | \`references/reviewer-opus-5-6.md\` |' $CR"

check "the orchestrator opus-5.6 profile ships"     "[ -f $OO56 ]"
check "the orchestrator opus-5.6 profile gates on its model id" "grep -qF 'claude-opus-5-6' $OO56"
check "the orchestrator opus-5.6 profile tells a mismatched model to stop" \
  "grep -qF 'stop reading it' $OO56"
check "the reviewer opus-5.6 profile ships"         "[ -f $RO56 ]"
check "the reviewer opus-5.6 profile gates on its model id" "grep -qF 'claude-opus-5-6' $RO56"
check "the reviewer opus-5.6 profile tells a mismatched model to stop" \
  "grep -qF 'stop reading it' $RO56"

check "the multi-model dossier has an Opus 5.6 section" \
  "grep -q '^## Opus 5.6' plugins/orchestration/skills/multi-model/references/model-dossiers.md"
check "the reviewer dossier has an Opus 5.6 section" \
  "grep -q '^## Opus 5.6 as a reviewer of its own code' plugins/code-review/skills/critical-review/references/reviewer-dossier.md"

section "Opus 5.5 is supported"
OO55=plugins/orchestration/skills/multi-model/references/orchestrator-opus-5-5.md
RO55=plugins/code-review/skills/critical-review/references/reviewer-opus-5-5.md

check "Step 0: multi-model routes opus-5-5 (any suffix) to its profile" \
  "grep -qF '| \`claude-opus-5-5\` (any context-window suffix) | \`references/orchestrator-opus-5-5.md\` |' $MM"
check "Step 0: super-plan routes opus-5-5 (any suffix) to its profile" \
  "grep -qF '| \`claude-opus-5-5\` (any context-window suffix) | \`../multi-model/references/orchestrator-opus-5-5.md\` |' $SP"
check "Step 0: ship routes opus-5-5 (any suffix) to its profile" \
  "grep -qF '| \`claude-opus-5-5\` (any context-window suffix) | \`../multi-model/references/orchestrator-opus-5-5.md\` |' $SH"
check "Step 0: critical-review routes opus-5-5 (any suffix) to its profile" \
  "grep -qF '| \`claude-opus-5-5\` (any context-window suffix) | \`references/reviewer-opus-5-5.md\` |' $CR"

check "the orchestrator opus-5.5 profile ships"     "[ -f $OO55 ]"
check "the orchestrator opus-5.5 profile gates on its model id" "grep -qF 'claude-opus-5-5' $OO55"
check "the orchestrator opus-5.5 profile tells a mismatched model to stop" \
  "grep -qF 'stop reading it' $OO55"
check "the reviewer opus-5.5 profile ships"         "[ -f $RO55 ]"
check "the reviewer opus-5.5 profile gates on its model id" "grep -qF 'claude-opus-5-5' $RO55"
check "the reviewer opus-5.5 profile tells a mismatched model to stop" \
  "grep -qF 'stop reading it' $RO55"

check "the multi-model dossier has an Opus 5.5 section" \
  "grep -q '^## Opus 5.5' plugins/orchestration/skills/multi-model/references/model-dossiers.md"
check "the reviewer dossier has an Opus 5.5 section" \
  "grep -q '^## Opus 5.5 as a reviewer of its own code' plugins/code-review/skills/critical-review/references/reviewer-dossier.md"

section "Claude models are addressed by full IDs"

PL=plugins/orchestration/skills/super-plan/references/plan-lint.mjs
OP5=plugins/orchestration/skills/multi-model/references/orchestrator-opus-5.md

check "the runner accepts the pinned ID"            "grep -qF \"'claude-opus-4-8'\" $WR"
check "the linter accepts the pinned ID"            "grep -qF \"'claude-opus-4-8'\" $PL"
check "every full ID in the runner is one of the eleven" \
  "! grep -o 'claude-[a-z0-9.-]*' $WR | grep -vxE 'claude-(haiku-5-5|haiku-4-5-20251001|sonnet-5|sonnet-5-5|sonnet-5-6|opus-5-6|opus-5-5|opus-5|opus-4-8|fable-5-2|fable-5-1)' | grep -q ."
check "the simulator tier guards the eleven-ID rule" \
  "grep -qF \"grep -vxE 'claude-(haiku-5-5|haiku-4-5-20251001|sonnet-5|sonnet-5-5|sonnet-5-6|opus-5-6|opus-5-5|opus-5|opus-4-8|fable-5-2|fable-5-1)'\" tests/wave-runner.test.sh"
check "the runner rejects aliases by name"         "grep -qF 'is an alias' $WR"
check "the linter tier rejects the bare short form" \
  "grep -qF '\"model\": \"opus-4-8\"' tests/plan-lint.test.sh"
check "the skill names the ID in the supervisor table" \
  "sed -n '/^### Choosing the supervisor — Quick Reference$/,/^### Escalation ladder$/p' $MM | grep -qF '| Opus 4.8 (\`claude-opus-4-8\`) |'"
check "the skill's opts.model rule rejects aliases by name" \
  "grep -qF 'rejects aliases by name.' $CWA"
check "the old not-addressable wording is gone"     "! grep -q 'not addressable' $MM"
check "the fable-5.1 profile names the pinned ID"   "grep -qF 'claude-opus-4-8' $OF"
check "the opus-5 profile names the pinned ID"      "grep -qF 'claude-opus-4-8' $OP5"
check "Step 0: multi-model routes opus-5-5 to its profile" \
  "grep -qF '| \`claude-opus-5-5\` (any context-window suffix) | \`references/orchestrator-opus-5-5.md\` |' $MM"
check "the Model identifiers section names its probe" \
  "sed -n '/^### Model identifiers — full IDs only$/,/^### GPT calibration evidence/p' $MM | grep -qF 'wf_e635018e-8f3'"
check "the Agent-tool exception names alias and full ID" \
  "sed -n '/^### Model identifiers — full IDs only$/,/^### GPT calibration evidence/p' $MM | tr '\\n' ' ' | tr -s ' ' | grep -qF 'a spawn through it names the alias AND the full ID from this table.'"
for id in claude-haiku-5-5 claude-haiku-4-5-20251001 claude-sonnet-5 claude-sonnet-5-5 claude-sonnet-5-6 claude-opus-5-6 claude-opus-5-5 claude-opus-5 claude-opus-4-8 claude-fable-5-1; do
  check "the linter accepts $id" "grep -qF \"'$id'\" $PL"
done
check "the linter rejects aliases by name"         "grep -qF 'is an alias' $PL"
check "the linter's CLAUDE_MODELS lists no bare alias" \
  "sed -n '/^const CLAUDE_MODELS = \\[/,/^\\]/p' $PL | grep -qF \"'claude-opus-5-5'\" && ! sed -n '/^const CLAUDE_MODELS = \\[/,/^\\]/p' $PL | grep -qE \"'(haiku|sonnet|opus|fable)'\""
check "the runner's MODELS lists no bare alias" \
  "sed -n '/^const MODELS = \\[/,/^\\]/p' $WR | grep -qF \"'claude-opus-5-5'\" && ! sed -n '/^const MODELS = \\[/,/^\\]/p' $WR | grep -qE \"'(haiku|sonnet|opus|fable)'\""
check "untrusted text is never pasted into an executor prompt" \
  "sed -n '/^## Task Prompt Template/,/^## Supervised Waves$/p' $MM | tr '\\n' ' ' | tr -s ' ' | grep -qF 'Never paste untrusted third-party text'"

section "multi-model: the Claude adapter and amendment flow load on demand"
check "SKILL names the Claude wave adapter"         "grep -qF 'references/claude-wave-adapter.md' $MM"
check "SKILL names the contract amendment flow"     "grep -qF 'references/contract-amendment.md' $MM"
check "the Claude wave adapter starts with its title" \
  "head -1 $CWA | grep -qxF '# Claude wave adapter — invoke the shipped runner'"
check "the Claude wave adapter has a Contents list" "grep -qx '## Contents' $CWA"
check "the amendment flow starts with its title" \
  "head -1 $CAM | grep -qxF '# When the contract is what is broken — the amendment flow'"
check "the amendment flow has a Contents list"      "grep -qx '## Contents' $CAM"
check "SKILL still forbids a custom wave script"    "grep -qF 'Never write a custom wave script' $MM"

section "multi-model: verdicts and the drift hook load on demand"
check "SKILL names the verdicts reference"          "grep -qF 'references/verdicts.md' $MM"
check "SKILL names the drift hook reference"        "grep -qF 'references/orchestrator-drift-hook.md' $MM"
check "the verdicts reference starts with its title" \
  "head -1 $VD | grep -qxF '# Verdicts — what the verifier and the supervisor produce, and how to read them'"
check "the verdicts reference has a Contents list"  "grep -qx '## Contents' $VD"
check "the drift hook reference starts with its title" \
  "head -1 $ODH | grep -qxF '# Orchestrator drift hook — how it works and what it costs'"
check "the drift hook reference has a Contents list" "grep -qx '## Contents' $ODH"
check "SKILL still names pasteReproduced"           "grep -qF 'pasteReproduced' $MM"
check "SKILL still says violations decide ok"       "grep -qF 'violations' $MM"
check "SKILL still closes the plan with status: done" "grep -qF 'status: done' $MM"
while IFS= read -r rule; do
  check "SKILL keeps Anti-Deception row: $rule" \
    "sed -n '/^## Anti-Deception Rules\$/,/^## Result Review Checklist\$/p' $MM | grep -qF \"| $rule |\""
done <<'ROWS'
State the prohibitions to the executor loudly and explicitly
Do NOT disclose the supervisor's specific checks to the executor
Fresh separate supervision, never a weaker tier; the same model is allowed (ADR 015)
A claim without command output is a violation, unless the verifier ran that command itself and it was green
Attach verdicts; never paraphrase an executor report in their place
Stopping early with open plan items is a violation
Claims of monitoring or watching get their own check
Never name the executor's model in the judge prompt
Never paste untrusted third-party text into an executor prompt — pass a path
Never relay an authorization the user did not give
Judge reports by artifacts, not tone
ROWS

summary
