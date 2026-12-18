#!/usr/bin/env bash
# Shared headless model adapter for disposable semantic-evaluation fixtures.

eval_model() {
  local cwd="$1" sandbox="$2" prompt_file="$3" answer_file="$4"
  local provider="${EVAL_PROVIDER:-claude}"
  local model effort
  if [ "$provider" = antigravity ]; then
    model="${EVAL_MODEL:-gemini-4-hydrogen}"
    effort="${EVAL_EFFORT:-low}"
  else
    model="${EVAL_MODEL:-claude-haiku-5-5}"
    effort="${EVAL_EFFORT:-medium}"
  fi
  local limit="${EVAL_TIMEOUT:-600}"

  case "$sandbox" in
    read-only|workspace-write) ;;
    *) return 2 ;;
  esac
  case "$provider" in
    claude|codex|antigravity) ;;
    *) return 2 ;;
  esac

  : > "$answer_file"

  case "$provider" in
    claude)
      case "$sandbox" in
        # Not plan mode: plan mode injects the host's own plan-mode system
        # prompt, and models discard the harness's EVAL MODE instruction as an
        # injection (measured 2026-09-22: Haiku 4.5 F3 0/5 in plan mode, 5/5
        # with this allowlist). "read-only" here means no file-editing tools;
        # Bash stays because the supervisor fixture must run commands.
        read-only)
          (cd "$cwd" && timeout "$limit" claude -p --model "$model" --effort "$effort" \
            --permission-mode dontAsk --permission-prompts none --no-session-persistence \
            --allowedTools 'Read,Glob,Grep,Bash' --disallowedTools 'Edit,Write,NotebookEdit' \
            < "$prompt_file" > "$answer_file")
          ;;
        workspace-write)
          (cd "$cwd" && timeout "$limit" claude -p --model "$model" --effort "$effort" \
            --permission-mode acceptEdits --permission-prompts none --no-session-persistence \
            --allowedTools 'Read,Glob,Grep,Edit,Write,Bash' \
            < "$prompt_file" > "$answer_file")
          ;;
      esac
      ;;
    codex)
      local dev="${EVAL_CODEX_DEVELOPER_INSTRUCTIONS:-}"
      local dev_args=()
      if [ -n "$dev" ]; then
        case "$dev" in
          *'"'*|*'\'*) return 2 ;; # embedded in a TOML string
        esac
        dev_args=(-c "developer_instructions=\"$dev\"")
      fi
      local launch_cwd="$cwd"
      if [ "$sandbox" = workspace-write ]; then
        launch_cwd="$(dirname "$cwd")"
      fi
      if [ "$sandbox" = workspace-write ] && [ "${EVAL_CODEX_CWD_IS_REPO:-0}" = 1 ]; then
        (cd "$cwd" && timeout "$limit" codex exec --ephemeral --ignore-user-config --ignore-rules \
          --skip-git-repo-check --sandbox "$sandbox" --model "$model" \
          -c "model_reasoning_effort=\"$effort\"" \
          ${dev_args[@]+"${dev_args[@]}"} \
          -C "$cwd" --add-dir "$(dirname "$cwd")" \
          --output-last-message "$answer_file" - < "$prompt_file" >/dev/null)
      else
        (cd "$launch_cwd" && timeout "$limit" codex exec --ephemeral --ignore-user-config --ignore-rules \
          --skip-git-repo-check --sandbox "$sandbox" --model "$model" \
          -c "model_reasoning_effort=\"$effort\"" \
          ${dev_args[@]+"${dev_args[@]}"} \
          --output-last-message "$answer_file" - < "$prompt_file" >/dev/null)
      fi
      ;;
    antigravity)
      local settings envelope rc=0 mode_args=()
      settings="$(mktemp)" || return 1
      envelope="$(mktemp)" || { rm -f "$settings"; return 1; }
      if [ "$sandbox" = workspace-write ]; then
        mode_args=(--mode accept-edits)
        printf '%s\n' '{"toolPermission":"proceed-in-sandbox"}' > "$settings"
      else
        printf '%s\n' '{"agentMode":"","toolPermission":"proceed-in-sandbox","permissions":{"deny":["write_file(*)"]}}' > "$settings"
      fi
      (cd "$cwd" && timeout "$limit" agy -p "$(cat "$prompt_file")" --model "$model" --effort "$effort" \
        ${mode_args[@]+"${mode_args[@]}"} --sandbox --settings "$settings" --output-format json \
        --print-timeout "${limit}s" --disable-slash-commands > "$envelope") || rc=$?
      if [ "$rc" -eq 0 ]; then
        if jq -e '.status == "SUCCESS" and ((.denied_actions // []) | length == 0) and (.response | type == "string")' \
          "$envelope" >/dev/null 2>&1; then
          jq -j '.response' "$envelope" > "$answer_file" || rc=1
        else
          rc=1
        fi
      fi
      rm -f "$settings" "$envelope"
      return "$rc"
      ;;
  esac
}

# Print an answer only when its model invocation completed successfully.
eval_model_answer() {
  local answer_file="$4"
  eval_model "$@" || return $?
  cat "$answer_file"
}
