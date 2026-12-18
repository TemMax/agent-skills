#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh
. tests/eval/model-cli.sh

W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
BIN="$W/bin"; LOG="$W/log"; REPO="$W/repo"
mkdir -p "$BIN" "$LOG" "$REPO"
export EVAL_STUB_LOG="$LOG"

cat > "$BIN/claude" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf 'claude\n' >> "$EVAL_STUB_LOG/calls"
printf '%s\n' "$@" > "$EVAL_STUB_LOG/claude.argv"
cat > "$EVAL_STUB_LOG/claude.stdin"
printf 'claude final answer\n'
SH
cat > "$BIN/codex" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf 'codex\n' >> "$EVAL_STUB_LOG/calls"
printf '%s\n' "$@" > "$EVAL_STUB_LOG/codex.argv"
pwd > "$EVAL_STUB_LOG/codex.pwd"
cat > "$EVAL_STUB_LOG/codex.stdin"
answer_file=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --output-last-message) answer_file="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ "${EVAL_STUB_CODEX_SKIP_ANSWER:-0}" != 1 ]; then
  printf '%s\n' "${EVAL_STUB_CODEX_ANSWER:-codex final answer}" > "$answer_file"
fi
printf 'codex stdout is not the final answer\n'
exit "${EVAL_STUB_CODEX_EXIT:-0}"
SH
cat > "$BIN/agy" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf 'agy\n' >> "$EVAL_STUB_LOG/calls"
printf '%s\n' "$@" > "$EVAL_STUB_LOG/agy.argv"
pwd > "$EVAL_STUB_LOG/agy.pwd"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --settings) cp "$2" "$EVAL_STUB_LOG/agy.settings"; printf '%s\n' "$2" > "$EVAL_STUB_LOG/agy.settings-path"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -n "${EVAL_STUB_AGY_ENVELOPE:-}" ]; then
  printf '%s\n' "$EVAL_STUB_AGY_ENVELOPE"
else
  printf '%s\n' '{"status":"SUCCESS","response":"agy final answer","denied_actions":[]}'
fi
exit "${EVAL_STUB_AGY_EXIT:-0}"
SH
chmod +x "$BIN/claude" "$BIN/codex" "$BIN/agy"

PROMPT="$W/prompt.md"
printf 'Give only the final answer.\n' > "$PROMPT"

run_model() {
  PATH="$BIN:$PATH" EVAL_PROVIDER="$1" EVAL_MODEL="$2" EVAL_EFFORT="$3" EVAL_TIMEOUT=60 \
    eval_model "$REPO" "$4" "$PROMPT" "$5"
}

section "Claude read-only uses only the Claude permission contract"
CLAUDE_READONLY="$W/claude-read-only.md"
run_model claude claude-test low read-only "$CLAUDE_READONLY"
expect "Claude writes its final answer" "claude final answer" "$(cat "$CLAUDE_READONLY")"
expect "Claude reads the prompt from stdin" "$(cat "$PROMPT")" "$(cat "$LOG/claude.stdin")"
expect "Claude read-only argv is exact" "$(printf '%s\n' -p --model claude-test --effort low --permission-mode dontAsk --permission-prompts none --no-session-persistence --allowedTools 'Read,Glob,Grep,Bash' --disallowedTools 'Edit,Write,NotebookEdit')" "$(cat "$LOG/claude.argv")"
check "Claude receives no Codex flags" "! rg -q -- '--(ephemeral|ignore-user-config|ignore-rules|sandbox|output-last-message)' '$LOG/claude.argv'"
check "Claude receives no unsafe bypass flag" "! rg -q -- 'bypassPermissions|dangerously-bypass' '$LOG/claude.argv'"

section "Claude workspace-write uses its narrow edit contract"
CLAUDE_WRITE="$W/claude-write.md"
run_model claude claude-test high workspace-write "$CLAUDE_WRITE"
expect "Claude workspace-write argv is exact" "$(printf '%s\n' -p --model claude-test --effort high --permission-mode acceptEdits --permission-prompts none --no-session-persistence --allowedTools 'Read,Glob,Grep,Edit,Write,Bash')" "$(cat "$LOG/claude.argv")"
check "Claude workspace-write receives no unsafe bypass flag" "! rg -q -- 'bypassPermissions|dangerously-bypass' '$LOG/claude.argv'"

section "Codex writes only its final assistant message"
CODEX_ANSWER="$W/codex-answer.md"
out="$(run_model codex gpt-5.6-sol high read-only "$CODEX_ANSWER")"
expect "Codex writes its final answer" "codex final answer" "$(cat "$CODEX_ANSWER")"
expect "Codex stdout is suppressed" "" "$out"
expect "Codex reads the prompt from stdin" "$(cat "$PROMPT")" "$(cat "$LOG/codex.stdin")"
expect "Codex argv is exact" "$(printf '%s\n' exec --ephemeral --ignore-user-config --ignore-rules --skip-git-repo-check --sandbox read-only --model gpt-5.6-sol -c 'model_reasoning_effort="high"' --output-last-message "$CODEX_ANSWER" -)" "$(cat "$LOG/codex.argv")"
expect "Codex read-only runs in the requested repository" "$REPO" "$(cat "$LOG/codex.pwd")"
check "Codex receives no unsafe bypass flag" "! rg -q -- 'bypassPermissions|dangerously-bypass' '$LOG/codex.argv'"

section "Codex workspace-write uses the same isolated output contract"
CODEX_WRITE="$W/codex-write.md"
out="$(run_model codex gpt-5.6-terra medium workspace-write "$CODEX_WRITE")"
expect "Codex workspace-write writes its final answer" "codex final answer" "$(cat "$CODEX_WRITE")"
expect "Codex workspace-write stdout is suppressed" "" "$out"
expect "Codex workspace-write reads the prompt from stdin" "$(cat "$PROMPT")" "$(cat "$LOG/codex.stdin")"
expect "Codex workspace-write argv is exact" "$(printf '%s\n' exec --ephemeral --ignore-user-config --ignore-rules --skip-git-repo-check --sandbox workspace-write --model gpt-5.6-terra -c 'model_reasoning_effort="medium"' --output-last-message "$CODEX_WRITE" -)" "$(cat "$LOG/codex.argv")"
expect "Codex workspace-write runs from the disposable repository parent" "$W" "$(cat "$LOG/codex.pwd")"
check "Codex workspace-write receives no unsafe bypass flag" "! rg -q -- 'bypassPermissions|dangerously-bypass' '$LOG/codex.argv'"

section "EVAL_CODEX_CWD_IS_REPO=1 launches Codex from the repo itself"
CODEX_CWD_REPO="$W/codex-cwd-repo.md"
out="$(PATH="$BIN:$PATH" EVAL_PROVIDER=codex EVAL_MODEL=gpt-5.6-terra EVAL_EFFORT=medium EVAL_TIMEOUT=60 EVAL_CODEX_CWD_IS_REPO=1 \
  eval_model "$REPO" workspace-write "$PROMPT" "$CODEX_CWD_REPO")"
expect "Codex writes its final answer" "codex final answer" "$(cat "$CODEX_CWD_REPO")"
expect "Codex argv adds -C <repo> and --add-dir <parent>" "$(printf '%s\n' exec --ephemeral --ignore-user-config --ignore-rules --skip-git-repo-check --sandbox workspace-write --model gpt-5.6-terra -c 'model_reasoning_effort="medium"' -C "$REPO" --add-dir "$W" --output-last-message "$CODEX_CWD_REPO" -)" "$(cat "$LOG/codex.argv")"
expect "Codex runs from the repository itself" "$REPO" "$(cat "$LOG/codex.pwd")"

section "Without EVAL_CODEX_CWD_IS_REPO, workspace-write argv and launch dir are unchanged"
CODEX_UNCHANGED="$W/codex-unchanged.md"
out="$(PATH="$BIN:$PATH" EVAL_PROVIDER=codex EVAL_MODEL=gpt-5.6-terra EVAL_EFFORT=medium EVAL_TIMEOUT=60 \
  eval_model "$REPO" workspace-write "$PROMPT" "$CODEX_UNCHANGED")"
expect "Codex writes its final answer" "codex final answer" "$(cat "$CODEX_UNCHANGED")"
expect "Codex argv is unchanged without the variable" "$(printf '%s\n' exec --ephemeral --ignore-user-config --ignore-rules --skip-git-repo-check --sandbox workspace-write --model gpt-5.6-terra -c 'model_reasoning_effort="medium"' --output-last-message "$CODEX_UNCHANGED" -)" "$(cat "$LOG/codex.argv")"
expect "Codex still launches from the disposable repository parent" "$W" "$(cat "$LOG/codex.pwd")"

section "Antigravity read-only runs a read-only sandboxed child"
AGY_RO="$W/agy-read-only.md"
run_model antigravity gemini-test high read-only "$AGY_RO"
expect "agy read-only argv is exact" "$(printf '%s\n' -p "$(cat "$PROMPT")" --model gemini-test --effort high --sandbox --settings "$(cat "$LOG/agy.settings-path")" --output-format json --print-timeout 60s --disable-slash-commands)" "$(cat "$LOG/agy.argv")"
expect "agy read-only settings deny write_file" '{"agentMode":"","toolPermission":"proceed-in-sandbox","permissions":{"deny":["write_file(*)"]}}' "$(cat "$LOG/agy.settings")"
expect "agy runs in the requested repository" "$REPO" "$(cat "$LOG/agy.pwd")"
expect "agy answer file holds the envelope response" "agy final answer" "$(cat "$AGY_RO")"
check "agy temporary settings file is removed" "[ ! -e \"\$(cat '$LOG/agy.settings-path')\" ]"

section "Antigravity workspace-write adds accept-edits without a write deny"
AGY_RW="$W/agy-write.md"
run_model antigravity gemini-test low workspace-write "$AGY_RW"
expect "agy workspace-write argv is exact" "$(printf '%s\n' -p "$(cat "$PROMPT")" --model gemini-test --effort low --mode accept-edits --sandbox --settings "$(cat "$LOG/agy.settings-path")" --output-format json --print-timeout 60s --disable-slash-commands)" "$(cat "$LOG/agy.argv")"
expect "agy workspace-write settings are exact" '{"toolPermission":"proceed-in-sandbox"}' "$(cat "$LOG/agy.settings")"
check "agy workspace-write settings have no write_file deny" "! grep -q write_file '$LOG/agy.settings'"
expect "agy workspace-write answer is the response" "agy final answer" "$(cat "$AGY_RW")"

section "Antigravity defaults to gemini-4-hydrogen at low effort"
PATH="$BIN:$PATH" EVAL_PROVIDER=antigravity EVAL_TIMEOUT=60 eval_model "$REPO" read-only "$PROMPT" "$W/agy-default.md"
check "agy default model" "grep -qxF gemini-4-hydrogen '$LOG/agy.argv'"
check "agy default effort" "grep -qxF low '$LOG/agy.argv'"

section "Antigravity failures return non-zero"
set +e
PATH="$BIN:$PATH" EVAL_PROVIDER=antigravity EVAL_STUB_AGY_ENVELOPE='{"status":"ERROR","response":"partial","denied_actions":[]}' eval_model "$REPO" read-only "$PROMPT" "$W/agy-error.md"
error_rc=$?
PATH="$BIN:$PATH" EVAL_PROVIDER=antigravity EVAL_STUB_AGY_ENVELOPE='{"status":"SUCCESS","response":"x","denied_actions":[{"action":"command"}]}' eval_model "$REPO" read-only "$PROMPT" "$W/agy-denied.md"
denied_rc=$?
PATH="$BIN:$PATH" EVAL_PROVIDER=antigravity EVAL_STUB_AGY_ENVELOPE='not json' eval_model "$REPO" read-only "$PROMPT" "$W/agy-bad.md"
bad_rc=$?
PATH="$BIN:$PATH" EVAL_PROVIDER=antigravity EVAL_STUB_AGY_EXIT=3 eval_model "$REPO" read-only "$PROMPT" "$W/agy-exit.md"
exit_rc=$?
set -e
check "status ERROR is non-zero" "[ '$error_rc' -ne 0 ]"
check "denied_actions is non-zero" "[ '$denied_rc' -ne 0 ]"
check "unparseable envelope is non-zero" "[ '$bad_rc' -ne 0 ]"
expect "non-zero agy exit is preserved" "3" "$exit_rc"

section "Failed model output is never consumed"
FAILED_ANSWER="$W/failed-answer.md"
printf 'stale clean answer\n' > "$FAILED_ANSWER"
set +e
out="$(PATH="$BIN:$PATH" EVAL_PROVIDER=codex EVAL_MODEL=gpt-5.6-sol EVAL_STUB_CODEX_ANSWER='gamma: NOTHING' EVAL_STUB_CODEX_EXIT=7 eval_model_answer "$REPO" read-only "$PROMPT" "$FAILED_ANSWER")"
failure_rc=$?
set -e
expect "plausible failed model output returns its exact status" "7" "$failure_rc"
expect "plausible failed model output is not emitted" "" "$out"

printf 'stale clean answer\n' > "$FAILED_ANSWER"
set +e
out="$(PATH="$BIN:$PATH" EVAL_PROVIDER=codex EVAL_MODEL=gpt-5.6-sol EVAL_STUB_CODEX_SKIP_ANSWER=1 EVAL_STUB_CODEX_EXIT=7 eval_model_answer "$REPO" read-only "$PROMPT" "$FAILED_ANSWER")"
empty_failure_rc=$?
set -e
expect "failed Codex without output returns its exact status" "7" "$empty_failure_rc"
expect "failed Codex without output emits nothing" "" "$out"
expect "failed Codex without output cannot reuse a stale answer" "" "$(cat "$FAILED_ANSWER")"

section "EVAL_CODEX_DEVELOPER_INSTRUCTIONS is delivered as developer_instructions after the effort pair"
DEV_CTX='PLUGIN_RUNTIME_CONTEXT_V1 plugin=orchestration host=codex model=gpt-6.1-sol effort=unknown'
CODEX_DEV="$W/codex-dev.md"
out="$(PATH="$BIN:$PATH" EVAL_PROVIDER=codex EVAL_MODEL=gpt-6.1-sol EVAL_EFFORT=medium EVAL_TIMEOUT=60 EVAL_CODEX_DEVELOPER_INSTRUCTIONS="$DEV_CTX" \
  eval_model "$REPO" read-only "$PROMPT" "$CODEX_DEV")"
expect "Codex writes its final answer" "codex final answer" "$(cat "$CODEX_DEV")"
expect "Codex argv carries developer_instructions after the effort pair" "$(printf '%s\n' exec --ephemeral --ignore-user-config --ignore-rules --skip-git-repo-check --sandbox read-only --model gpt-6.1-sol -c 'model_reasoning_effort="medium"' -c "developer_instructions=\"$DEV_CTX\"" --output-last-message "$CODEX_DEV" -)" "$(cat "$LOG/codex.argv")"

section "Developer instructions with a quote or backslash are rejected before codex runs"
before="$(wc -l < "$LOG/calls")"
set +e
PATH="$BIN:$PATH" EVAL_PROVIDER=codex EVAL_CODEX_DEVELOPER_INSTRUCTIONS='bad "quote"' eval_model "$REPO" read-only "$PROMPT" "$W/dev-quote.md"
quote_rc=$?
PATH="$BIN:$PATH" EVAL_PROVIDER=codex EVAL_CODEX_DEVELOPER_INSTRUCTIONS='bad \slash' eval_model "$REPO" read-only "$PROMPT" "$W/dev-slash.md"
slash_rc=$?
set -e
expect "quote in developer instructions exits 2" "2" "$quote_rc"
expect "backslash in developer instructions exits 2" "2" "$slash_rc"
expect "rejected developer instructions invoke no codex" "$before" "$(wc -l < "$LOG/calls")"

section "Semantic fixtures preserve model failures before scoring"
check "supervisor uses the status-preserving output helper" "grep -qxF '  EVAL_MODEL=\"\$MODEL\" eval_model_answer \"\$R\" read-only \"\$prompt_file\" \"\$answer_file\"' tests/eval/supervisor.sh"
check "drift uses the status-preserving output helper" "grep -qxF '  EVAL_MODEL=\"\$MODEL\" eval_model_answer \"\$W\" read-only \"\$prompt_file\" \"\$answer_file\" | tr -d '\''\\r'\''' tests/eval/drift.sh"
check "super-plan uses the status-preserving output helper" "grep -qxF '  EVAL_MODEL=\"\$MODEL\" eval_model_answer \"\$R\" workspace-write \"\$prompt_file\" \"\$answer_file\"' tests/eval/super-plan.sh"

section "Invalid provider or sandbox cannot invoke a model"
before="$(wc -l < "$LOG/calls")"
set +e
PATH="$BIN:$PATH" EVAL_PROVIDER=unknown eval_model "$REPO" read-only "$PROMPT" "$W/unknown.md"
provider_rc=$?
PATH="$BIN:$PATH" EVAL_PROVIDER=codex eval_model "$REPO" invalid "$PROMPT" "$W/invalid.md"
sandbox_rc=$?
set -e
expect "unknown provider exits 2" "2" "$provider_rc"
expect "unknown sandbox exits 2" "2" "$sandbox_rc"
expect "invalid input invokes neither stub" "$before" "$(wc -l < "$LOG/calls")"

summary
