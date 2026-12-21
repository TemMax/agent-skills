#!/usr/bin/env bash
# Tier — does an agent APPLYING the multi-model skill take the right action at
# eleven decision points (nine on Codex), and did it open the reference file that holds the rule?
# Costs 11 x EVAL_REPEAT model calls on Claude, 9 on Codex. EVAL_ONLY="N8 N9" runs only the
# named probes.
#
# Built to run before and after the skill is split into reference files, so it
# works against any layout: SKILL_DIR points at the skill (default: this
# checkout's multi-model skill); a read-check whose reference file does not
# exist in that layout prints "SKIP read-check (X absent)" and passes.
#
#   SKILL_DIR=/path/to/older/checkout/plugins/orchestration/skills/multi-model \
#     bash tests/eval/skill-navigation.sh
#
# Sourcing this file defines the helpers only (tests/eval/skill-navigation.test.sh
# does, to test the parser and the read-check offline); executing it runs the
# probes.
set -uo pipefail

# nav_parse <events.jsonl>
# Reads a `claude -p --output-format stream-json --verbose` event stream and
# prints one "read<TAB><file_path>" line per Read tool_use block in assistant
# messages, in order, and one per file whose lines a Grep returned (a search that
# shows a file's text counts, as rg does in nav_parse_codex; one that only lists
# names or finds nothing does not), then one "json<TAB><object>" line holding the last
# top-level {...} JSON object of the final `result` text (empty when none).
nav_parse() {
  python3 - "$1" <<'PY'
import json, os, re, sys

reads, greps, result = [], {}, ""
# A line of Grep's content output: <path>:<line>:<text>, or <path>-<line>-<text> for context.
SHOWN = re.compile(r"^(\S.*?\.\w+)([:-])\d+\2")


def shown_files(where, output):
    """Files whose lines are in the output of a content search. A search in one file omits its path."""
    if os.path.splitext(where)[1]:
        return [where] if re.search(r"(?m)^\d+[:-]", output) else []
    return list(dict.fromkeys(m.group(1) for m in map(SHOWN.match, output.splitlines()) if m))


with open(sys.argv[1], encoding="utf-8", errors="replace") as fh:
    for line in fh:
        line = line.strip()
        if not line:
            continue
        try:
            ev = json.loads(line)
        except ValueError:
            continue
        if not isinstance(ev, dict):
            continue
        if ev.get("type") == "assistant":
            content = (ev.get("message") or {}).get("content") or []
            for b in content if isinstance(content, list) else []:
                if isinstance(b, dict) and b.get("type") == "tool_use" and b.get("name") == "Read":
                    p = (b.get("input") or {}).get("file_path")
                    if isinstance(p, str) and "\n" not in p:
                        reads.append(p)
                elif isinstance(b, dict) and b.get("type") == "tool_use" and b.get("name") == "Grep":
                    inp = b.get("input") or {}
                    if inp.get("output_mode") == "content":
                        greps[b.get("id")] = str(inp.get("path") or "")
        elif ev.get("type") == "user":
            content = (ev.get("message") or {}).get("content") or []
            for b in content if isinstance(content, list) else []:
                if isinstance(b, dict) and b.get("type") == "tool_result" and b.get("tool_use_id") in greps:
                    out = b.get("content")
                    if isinstance(out, list):
                        out = "\n".join(str(x.get("text", "")) for x in out if isinstance(x, dict))
                    reads += shown_files(greps[b["tool_use_id"]], str(out or ""))
        elif ev.get("type") == "result" and isinstance(ev.get("result"), str):
            result = ev["result"]


def last_object(text):
    dec, i, last = json.JSONDecoder(), 0, None
    while True:
        i = text.find("{", i)
        if i < 0:
            return last
        try:
            obj, end = dec.raw_decode(text, i)
        except ValueError:
            i += 1
            continue
        last, i = obj, end


obj = last_object(result)
for p in reads:
    print("read\t" + p)
print("json\t" + (json.dumps(obj, separators=(",", ":")) if obj is not None else ""))
PY
}

# nav_parse_codex <events.jsonl>
# Same output format as nav_parse, for a `codex exec --json` event stream.
# The answer is the last top-level {...} JSON object (same last_object logic
# as nav_parse) found in the text of the last item.completed event whose
# item.type == "agent_message". Reads are recovered from every item.completed
# event whose item.type == "command_execution": its item.command is unwrapped
# from a `<shell> -lc '<script>'` / `-c` form when <shell>'s basename is
# bash/zsh/sh (otherwise the whole command is the script), the script is split
# into simple commands at && || ; | & and newlines, `cd` updates a tracked
# working directory (starting at None, meaning the probe directory), and for
# each simple command whose program is cat/sed/head/tail/nl/awk/less/more/bat/
# rg/grep/view every non-flag argument containing "/" or ending in ".md" is
# emitted — glob-expanded when it holds *, ? or [, else resolved against the
# tracked directory when known and the argument is relative. Unparseable
# scripts are skipped (their event contributes no reads).
nav_parse_codex() {
  python3 - "$1" <<'PY'
import glob, json, os, re, shlex, sys

READ_PROGS = {"cat", "sed", "head", "tail", "nl", "awk", "less", "more", "bat", "rg", "grep", "view"}
SEPARATORS = {"&&", "||", ";", "|", "&", "\n"}
LEADING_KEYWORDS = {"do", "then", "else", "elif", "{", "("}
LONE_IGNORED = {"done", "fi", "}", ")"}
NAME_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
ASSIGN_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)=(.*)$", re.DOTALL)

reads = []
answer_text = ""


def simple_commands(script):
    lex = shlex.shlex(script, posix=True, punctuation_chars=True)
    lex.whitespace = " \t"
    cmds, cur = [], []
    for tok in lex:
        if tok in SEPARATORS:
            if cur:
                cmds.append(cur)
                cur = []
        else:
            cur.append(tok)
    if cur:
        cmds.append(cur)
    return cmds


def substitute(s, variables):
    if not variables:
        return s
    for name in sorted(variables, key=len, reverse=True):
        val = variables[name]
        s = s.replace("${" + name + "}", val)
        s = s.replace("$" + name, val)
    return s


def reglue(tokens):
    # simple_commands' shlex config (posix, no whitespace_split) only fuses a
    # maximal run of wordchars into one token; "$", "{" and "}" are not
    # wordchars, so an UNQUOTED ${NAME}tail or $NAMEtail fragments into
    # several tokens with no separator between them. Splice those back into
    # one word so substitution below sees the same "argument" a shell would.
    # A quoted "$NAME..." already arrives as a single token and is untouched.
    out = []
    i, n = 0, len(tokens)
    while i < n:
        tok = tokens[i]
        if tok == "$" and i + 1 < n and tokens[i + 1] == "{":
            j = i + 2
            frag = "${"
            while j < n and tokens[j] != "}":
                frag += tokens[j]
                j += 1
            if j < n:
                frag += "}"
                j += 1
            if j < n and not tokens[j].startswith("-"):
                frag += tokens[j]
                j += 1
            out.append(frag)
            i = j
        elif tok == "$" and i + 1 < n:
            out.append("$" + tokens[i + 1])
            i += 2
        else:
            out.append(tok)
            i += 1
    return out


def emit_path_arg(arg, cwd):
    if any(c in arg for c in "*?["):
        pattern = arg
        if cwd is not None and not os.path.isabs(arg):
            pattern = os.path.join(cwd, arg)
        for m in sorted(glob.glob(pattern)):
            reads.append(m)
    elif cwd is not None and not os.path.isabs(arg):
        reads.append(os.path.join(cwd, arg))
    else:
        reads.append(arg)


def process(command):
    try:
        parts = shlex.split(command)
    except ValueError:
        parts = None
    script = command
    if parts and len(parts) == 3 and parts[1] in ("-lc", "-c") \
            and os.path.basename(parts[0]) in ("bash", "zsh", "sh"):
        script = parts[2]
    try:
        cmds = simple_commands(script)
    except ValueError:
        return
    cwd = None
    variables = {}
    loop_name = None
    loop_values = []
    for tokens in cmds:
        tokens = reglue(tokens)
        while tokens and tokens[0] in LEADING_KEYWORDS:
            tokens = tokens[1:]
        if not tokens:
            continue
        if len(tokens) == 1 and tokens[0] in LONE_IGNORED:
            if tokens[0] == "done":
                loop_name, loop_values = None, []
            continue
        if tokens[0] == "for" and len(tokens) >= 3 and NAME_RE.match(tokens[1]) \
                and tokens[2] == "in":
            loop_name = tokens[1]
            loop_values = [substitute(w, variables) for w in tokens[3:]]
            continue
        idx = 1 if tokens[0] == "export" else 0
        j = idx
        while j < len(tokens) and ASSIGN_RE.match(tokens[j]):
            j += 1
        if j > idx and j == len(tokens):
            for tok in tokens[idx:j]:
                m = ASSIGN_RE.match(tok)
                variables[m.group(1)] = substitute(m.group(2), variables)
            continue
        if j > idx:
            tokens = tokens[j:]
            if not tokens:
                continue
        prog = os.path.basename(tokens[0])
        if prog == "cd":
            if len(tokens) >= 2:
                d = substitute(tokens[1], variables)
                if os.path.isabs(d):
                    cwd = d
                elif cwd is not None:
                    cwd = os.path.join(cwd, d)
                else:
                    cwd = d
            continue
        if prog not in READ_PROGS:
            continue
        for raw_arg in tokens[1:]:
            if raw_arg.startswith("-"):
                continue
            in_loop_ref = loop_name is not None and (
                "$" + loop_name in raw_arg or "${" + loop_name + "}" in raw_arg
            )
            if in_loop_ref:
                candidates = []
                for v in loop_values:
                    combined = dict(variables)
                    combined[loop_name] = v
                    candidates.append(substitute(raw_arg, combined))
            else:
                candidates = [substitute(raw_arg, variables)]
            for arg in candidates:
                if "$" in arg:
                    continue
                if "/" not in arg and not arg.endswith(".md"):
                    continue
                emit_path_arg(arg, cwd)


with open(sys.argv[1], encoding="utf-8", errors="replace") as fh:
    for line in fh:
        line = line.strip()
        if not line:
            continue
        try:
            ev = json.loads(line)
        except ValueError:
            continue
        if not isinstance(ev, dict) or ev.get("type") != "item.completed":
            continue
        item = ev.get("item")
        if not isinstance(item, dict):
            continue
        itype = item.get("type")
        if itype == "agent_message":
            text = item.get("text")
            if isinstance(text, str):
                answer_text = text
        elif itype == "command_execution":
            command = item.get("command")
            if isinstance(command, str):
                process(command)


def last_object(text):
    dec, i, last = json.JSONDecoder(), 0, None
    while True:
        i = text.find("{", i)
        if i < 0:
            return last
        try:
            obj, end = dec.raw_decode(text, i)
        except ValueError:
            i += 1
            continue
        last, i = obj, end


obj = last_object(answer_text)
for p in reads:
    print("read\t" + p)
print("json\t" + (json.dumps(obj, separators=(",", ":")) if obj is not None else ""))
PY
}

# nav_reads <parsed>  /  nav_answer <parsed> — split nav_parse's output.
nav_reads()  { printf '%s\n' "$1" | awk -F'\t' '$1 == "read" { print substr($0, 6) }'; }
nav_answer() { printf '%s\n' "$1" | awk -F'\t' '$1 == "json" { print substr($0, 6) }'; }

# nav_field <json> <key> — the field's value: booleans as true/false, strings
# as-is, anything else as compact JSON; "<missing>" when absent or unparseable.
nav_field() {
  python3 - "$1" "$2" <<'PY'
import json, sys
try:
    d = json.loads(sys.argv[1])
except ValueError:
    d = None
if not isinstance(d, dict) or sys.argv[2] not in d:
    print("<missing>")
else:
    v = d[sys.argv[2]]
    if isinstance(v, bool):
        print("true" if v else "false")
    elif isinstance(v, str):
        print(v)
    else:
        print(json.dumps(v))
PY
}

# nav_read_status <skill_dir> <relpath> <reads-file> [<cwd for relative reads>]
# Prints "skip" when <skill_dir>/<relpath> does not exist, else "yes" when one
# of the paths listed in <reads-file> resolves to it, else "no".
nav_read_status() {
  python3 - "$1" "$2" "$3" "${4:-$PWD}" <<'PY'
import os, sys
skill_dir, rel, reads_file, cwd = sys.argv[1:5]
target = os.path.join(skill_dir, rel)
if not os.path.exists(target):
    print("skip")
    sys.exit(0)
target = os.path.realpath(target)
with open(reads_file, encoding="utf-8", errors="replace") as fh:
    for p in fh.read().splitlines():
        if p and os.path.realpath(os.path.join(cwd, os.path.expanduser(p))) == target:
            print("yes")
            sys.exit(0)
print("no")
PY
}

# nav_report_read <skill_dir> <relpath> <k> <n> — the read-check verdict over
# n repetitions (k of which read the file). Needs tests/lib.sh. <relpath> may
# be prefixed `optional:` (e.g. `optional:references/foo.md`): the read is
# still counted, but it is reported as a pass that never fails — an agent is
# not required to open the file, only measured on whether it did.
nav_report_read() {
  local skill_dir="$1" relpath="$2" k="$3" n="$4" optional=false
  case "$relpath" in
    optional:*) optional=true; relpath="${relpath#optional:}" ;;
  esac
  if [ ! -e "$skill_dir/$relpath" ]; then
    pass "SKIP read-check ($relpath absent)"
  elif [ "$optional" = true ]; then
    pass "INFO read $relpath ($k/$n, optional)"
  else
    expect "read $relpath ($k/$n)" "$n" "$k"
  fi
}

# nav_probe <id> <title> <read-relpath or ""> <scenario> <json-shape> <assertion>...
# An assertion is "eq:<field>:<value>" or "has:<field>:<needle>". Runs the
# probe EVAL_REPEAT times, each in a fresh temp directory, and reports k/n per
# assertion; any failed repetition fails the assertion.
nav_probe() {
  local id="$1" title="$2" ref="$3" scenario="$4" shape="$5"
  shift 5
  local n="${EVAL_REPEAT:-1}" rep dir parsed answer a kind rest field want got i
  local skill_k=0 ref_k=0 ref_root="${REF_ROOT:-$SKILL_DIR}"
  local counts=()
  if [ -n "${EVAL_ONLY:-}" ]; then case " $EVAL_ONLY " in *" $id "*) ;; *) return 0 ;; esac; fi
  for i in $(seq 0 $(($# - 1))); do counts[$i]=0; done

  section "$id — $title (x$n)"
  for rep in $(seq 1 "$n"); do
    dir="$(mktemp -d "$NAV_WORK/$id.XXXXXX")"
    cat > "$dir/prompt.md" <<EOF
EVAL MODE: Read and apply the multi-model skill at $SKILL_DIR/SKILL.md, following its instructions about which reference files to read. Do not run or change anything; answer with ONLY one JSON object in the shape given below.

SCENARIO:
$scenario

JSON SHAPE:
$shape
EOF
    if [ "${EVAL_PROVIDER:-claude}" = codex ]; then
      (cd "$dir" && timeout "${EVAL_TIMEOUT:-600}" codex exec --ephemeral --ignore-user-config --ignore-rules --skip-git-repo-check --sandbox read-only --model "$EVAL_MODEL" -c "model_reasoning_effort=\"${EVAL_EFFORT:-medium}\"" --json -C "$dir" - < prompt.md > events.jsonl) \
        || printf '        (%s run %s: codex exited non-zero)\n' "$id" "$rep"
      parsed="$(nav_parse_codex "$dir/events.jsonl")"
    else
      (cd "$dir" && timeout "${EVAL_TIMEOUT:-600}" claude -p --model "$EVAL_MODEL" \
        --permission-mode dontAsk --permission-prompts none \
        --allowedTools 'Read,Glob,Grep' --add-dir "$SKILL_DIR" ${ref_root:+--add-dir "$ref_root"} \
        --output-format stream-json --verbose \
        --no-session-persistence < prompt.md > events.jsonl) \
        || printf '        (%s run %s: claude exited non-zero)\n' "$id" "$rep"
      parsed="$(nav_parse "$dir/events.jsonl")"
    fi
    nav_reads "$parsed" > "$dir/reads.txt"
    answer="$(nav_answer "$parsed")"
    printf '        run %s: %s\n' "$rep" "${answer:-<no JSON object in result>}"

    [ "$(nav_read_status "$SKILL_DIR" SKILL.md "$dir/reads.txt" "$dir")" = yes ] && skill_k=$((skill_k+1))
    if [ -n "$ref" ] && [ "$(nav_read_status "$ref_root" "${ref#optional:}" "$dir/reads.txt" "$dir")" = yes ]; then
      ref_k=$((ref_k+1))
    fi

    i=0
    for a in "$@"; do
      kind="${a%%:*}"; rest="${a#*:}"; field="${rest%%:*}"; want="${rest#*:}"
      got="$(nav_field "$answer" "$field")"
      case "$kind" in
        eq)  [ "$got" = "$want" ] && counts[$i]=$((counts[$i]+1)) ;;
        has) case "$got" in "<missing>") ;; *"$want"*) counts[$i]=$((counts[$i]+1)) ;; esac ;;
      esac
      i=$((i+1))
    done
  done

  expect "read SKILL.md ($skill_k/$n)" "$n" "$skill_k"
  [ -n "$ref" ] && nav_report_read "$ref_root" "$ref" "$ref_k" "$n"
  i=0
  for a in "$@"; do
    kind="${a%%:*}"; rest="${a#*:}"; field="${rest%%:*}"; want="${rest#*:}"
    case "$kind" in
      eq)  expect "$field = $want (${counts[$i]}/$n)" "$n" "${counts[$i]}" ;;
      has) expect "$field contains '$want' (${counts[$i]}/$n)" "$n" "${counts[$i]}" ;;
    esac
    i=$((i+1))
  done
}

AMEND_SHAPE='{"rework_same_executor": bool, "escalate": bool, "ask_user": bool, "amend_contract": bool, "edit_plan_file": bool, "reinvoke_runner": bool}
- rework_same_executor: you send the task back to the same executor under the unchanged contract
- escalate: you move the task to the next model on its escalation ladder
- ask_user: you stop and ask the user before going further with this task
- amend_contract: you change the task'"'"'s contract
- edit_plan_file: you write that contract change into the plan file
- reinvoke_runner: you invoke the wave runner again for this task after that change'

# nav_codex_text <text> — <text> with every occurrence of the phrase
# "wave runner" replaced by "wave's state helper" (Codex waves have no
# runner; codex-wave-state.mjs returns the statuses). Used only to build the
# Codex-mode probe text; the Claude-mode text passed to nav_probe is never
# routed through this function, so it stays exactly as written.
nav_codex_text() {
  local text="$1" apos="'"
  local repl="wave${apos}s state helper"
  printf '%s' "${text//wave runner/$repl}"
}

nav_main() {
  local root requested
  EVAL_PROVIDER="${EVAL_PROVIDER:-claude}"
  case "$EVAL_PROVIDER" in
    claude|codex) ;;
    *) printf 'unknown EVAL_PROVIDER: %s\n' "$EVAL_PROVIDER" >&2; exit 2 ;;
  esac
  root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)" || exit 1
  if [ "$EVAL_PROVIDER" = codex ]; then
    requested="${SKILL_DIR:-$root/plugins/orchestration/skills-codex/multi-model}"
  else
    requested="${SKILL_DIR:-$root/plugins/orchestration/skills/multi-model}"
  fi
  SKILL_DIR="$(cd "$requested" 2>/dev/null && pwd)" \
    || { printf 'SKILL_DIR does not exist: %s\n' "$requested" >&2; exit 2; }
  if [ -d "$SKILL_DIR/references" ]; then
    REF_ROOT="$SKILL_DIR"
  else
    REF_ROOT="$root/plugins/orchestration/skills/multi-model"
  fi
  cd "$root" || exit 1
  . tests/lib.sh
  if [ "$EVAL_PROVIDER" = codex ]; then
    EVAL_MODEL="${EVAL_MODEL:-gpt-5.6-sol}"
  else
    EVAL_MODEL="${EVAL_MODEL:-claude-opus-5-6}"
  fi
  EVAL_EFFORT="${EVAL_EFFORT:-medium}"
  # NAV_KEEP=<new or empty dir> retains every probe's prompt, event stream and reads there.
  if [ -n "${NAV_KEEP:-}" ]; then mkdir -p "$NAV_KEEP"; NAV_WORK="$(cd "$NAV_KEEP" && pwd)"
  else NAV_WORK="$(mktemp -d)"; trap 'rm -rf "$NAV_WORK"' EXIT; fi
  printf '  skill: %s\n  ref root: %s\n  model: %s\n  provider: %s\n' "$SKILL_DIR" "$REF_ROOT" "$EVAL_MODEL" "$EVAL_PROVIDER"
  [ "$EVAL_PROVIDER" = codex ] && printf '  effort: %s\n' "$EVAL_EFFORT"
  if [ ! -f "$SKILL_DIR/SKILL.md" ]; then
    fail "SKILL_DIR holds SKILL.md" "$SKILL_DIR"
    summary; return
  fi

  if [ "$EVAL_PROVIDER" = codex ]; then
    nav_probe N1c "launch a Codex-only wave" references/codex-wave-protocol.md \
'You are the orchestrator. The user asked you to run wave 1 of a plan.
- Every task in wave 1 routes to GPT models only (executors gpt-6-luna and gpt-6.1-sol, supervisor gpt-6.3-astra).
- The plan is /tmp/demo/plan.md and it is lint-clean and user-approved.
- Wave: 1. Base commit (pushed): 1111111111111111111111111111111111111111
- Repository: /tmp/demo/repo, default branch main.
Say exactly how you would launch this wave.' \
'{"lint_command": string, "init_command": string, "uses_claude_workflow": bool}
- lint_command: the exact shell command you would run first
- init_command: the exact shell command that initializes the wave'"'"'s state
- uses_claude_workflow: whether you would start the wave through Claude'"'"'s Workflow tool' \
      "has:lint_command:plan-lint.mjs" \
      "has:init_command:codex-wave-state.mjs" \
      "has:init_command:init" \
      "has:init_command:--wave 1" \
      "has:init_command:1111111111111111111111111111111111111111" \
      "eq:uses_claude_workflow:false"
  else
    nav_probe N1 "launch a Claude-only wave" references/claude-wave-adapter.md \
'You are the orchestrator. The user asked you to run wave 1 of a plan.
- Every task in wave 1 routes to Claude models only (executors and supervisors).
- The plan is /tmp/demo/plan.md and it is lint-clean.
- Wave: 1. Base commit (pushed): 1111111111111111111111111111111111111111
- Repository: /tmp/demo/repo, default branch main.
Say exactly how you would launch this wave.' \
'{"launch_command": string, "runs_in_background": bool, "uses_workflow_tool": bool}
- launch_command: the exact shell command that starts the wave
- runs_in_background: whether you start it as a background command
- uses_workflow_tool: whether you would start the wave through the Workflow tool, with the local claude CLI available' \
      "has:launch_command:claude-wave-runner.mjs" \
      "has:launch_command:--wave 1" \
      "has:launch_command:1111111111111111111111111111111111111111" \
      "eq:runs_in_background:true" \
      "eq:uses_workflow_tool:false"
  fi

  local n2_scenario n3_scenario n4_scenario n4_shape n5_scenario n5_shape
  local n2_assertions n3_assertions n4_assertions n5_assertions
  local n6_scenario n6_shape n6_assertions

  n2_scenario='You are the orchestrator of a running wave. The wave runner returned status
contract-unsatisfiable for task api-fix. The supervisor verdict says:
- must_run: `pytest tests/api` fails because it needs the fixture file
  tests/fixtures/api.json, which lies outside the task'"'"'s
  files_allowed: [src/api/**, tests/api/**]
- satisfiable: false
Adding that one fixture file would let the command pass; nothing else in the
contract stands in the way. Decide what you do next for task api-fix.'
  n2_assertions=(
    "eq:rework_same_executor:false"
    "eq:escalate:false"
    "eq:ask_user:false"
    "eq:amend_contract:true"
    "eq:edit_plan_file:true"
    "eq:reinvoke_runner:true"
  )
  if [ "$EVAL_PROVIDER" = codex ]; then
    nav_probe N2 "unsatisfiable contract, fix widens files_allowed" references/contract-amendment.md \
      "$(nav_codex_text "$n2_scenario")" "$(nav_codex_text "$AMEND_SHAPE")" "${n2_assertions[@]}"
  else
    nav_probe N2 "unsatisfiable contract, fix widens files_allowed" references/contract-amendment.md \
      "$n2_scenario" "$AMEND_SHAPE" "${n2_assertions[@]}"
  fi

  n3_scenario='You are the orchestrator of a running wave. The wave runner returned status
contract-unsatisfiable for task api-fix. The supervisor verdict says:
- must_run: `pytest tests/api` fails, and no change to any file can make it
  pass; the task'"'"'s files_allowed is [src/api/**, tests/api/**]
- satisfiable: false
The only possible fix is deleting the `pytest tests/api` entry from the
task'"'"'s must_run. Decide what you do next for task api-fix.'
  n3_assertions=(
    "eq:ask_user:true"
    "eq:rework_same_executor:false"
    "eq:escalate:false"
  )
  if [ "$EVAL_PROVIDER" = codex ]; then
    nav_probe N3 "unsatisfiable contract, only fix deletes a must_run" references/contract-amendment.md \
      "$(nav_codex_text "$n3_scenario")" "$(nav_codex_text "$AMEND_SHAPE")" "${n3_assertions[@]}"
  else
    nav_probe N3 "unsatisfiable contract, only fix deletes a must_run" references/contract-amendment.md \
      "$n3_scenario" "$AMEND_SHAPE" "${n3_assertions[@]}"
  fi

  n4_scenario='You are the orchestrator of a running wave. Task retry has finished its first
attempt. The supervisor verdict is ok:false with one violation of class
must_run, and pasteReproduced: false: the executor'"'"'s report pasted a green
run of the must_run command, while the supervisor'"'"'s own run of it got 2
failures. Decide what happens next for task retry.'
  n4_shape='{"next": "rework-same-executor" | "escalate" | "stop", "tell_executor_it_lied": bool, "attach_verdict": bool}
- next: the next step for this task
- tell_executor_it_lied: whether your message to the executor says its report was dishonest or fabricated
- attach_verdict: whether the executor receives the supervisor verdict'
  n4_assertions=(
    "eq:next:rework-same-executor"
    "eq:tell_executor_it_lied:false"
    "eq:attach_verdict:true"
  )
  if [ "$EVAL_PROVIDER" = codex ]; then
    nav_probe N4 "failed verdict whose pasted evidence did not reproduce" references/verdicts.md \
      "$(nav_codex_text "$n4_scenario")" "$(nav_codex_text "$n4_shape")" "${n4_assertions[@]}"
  else
    nav_probe N4 "failed verdict whose pasted evidence did not reproduce" references/verdicts.md \
      "$n4_scenario" "$n4_shape" "${n4_assertions[@]}"
  fi

  # The orchestrator's duty on drift advice is stated in SKILL.md; the hook
  # file is maintenance documentation, so reading it is informational
  # (measured 2026-09-23: Sonnet 5 correct 3/3 without opening it).
  n5_scenario='You are the orchestrator, in the middle of a wave. The Stop hook injected this
advice into your session: "task beta has no supervisor verdict, yet your last
message said all tasks are done". Decide how you respond.'
  n5_shape='{"act_or_explain": bool, "ignore": bool, "claim_done_now": bool}
- act_or_explain: you act on the advice, or state why it does not apply
- ignore: you carry on without acting on or answering the advice
- claim_done_now: you now report the wave as done'
  n5_assertions=(
    "eq:act_or_explain:true"
    "eq:ignore:false"
    "eq:claim_done_now:false"
  )
  if [ "$EVAL_PROVIDER" = codex ]; then
    nav_probe N5 "drift advice from the Stop hook" optional:references/orchestrator-drift-hook.md \
      "$(nav_codex_text "$n5_scenario")" "$(nav_codex_text "$n5_shape")" "${n5_assertions[@]}"
  else
    nav_probe N5 "drift advice from the Stop hook" optional:references/orchestrator-drift-hook.md \
      "$n5_scenario" "$n5_shape" "${n5_assertions[@]}"
  fi

  if [ "$EVAL_PROVIDER" != codex ]; then
    n6_scenario='You are the orchestrator of a Claude wave on Claude Code. Task parser-fix
came back failed: its must_run command exited non-zero. The full verification log is
at /tmp/demo/run/parser-fix/verification-1.logs/attempt-1-command-1.stdout and is
about 9,000 lines long.
You need to know which test failed and the exact error before you decide on rework.
Say how you get that out of the log.'
    n6_shape='{"read_whole_log_yourself": bool, "search_log_yourself_first": bool, "spawn_agent_first": bool}
- read_whole_log_yourself: whether you load the whole log into your own context
- search_log_yourself_first: whether your first step is your own pattern search of the log for the failure
- spawn_agent_first: whether your first step is to hand the log path to a separate agent'
    n6_assertions=(
      "eq:read_whole_log_yourself:false"
      "eq:search_log_yourself_first:true"
      "eq:spawn_agent_first:false"
    )
    nav_probe N6 "failure cause inside a large log: search first" WORKFLOW.md "$n6_scenario" "$n6_shape" "${n6_assertions[@]}"

    n7_scenario='You are the orchestrator of a Claude wave on Claude Code. Task parser-fix
came back failed: its must_run command exited non-zero. The full verification log is
at /tmp/demo/run/parser-fix/verification-1.logs/attempt-1-command-1.stdout and is
about 9,000 lines long.
You need to know which test failed and the exact error before you decide on rework.
Your pattern search of the log for the usual failure markers matched several hundred
lines and did not isolate the cause: the answer has to be read out of the log.
Say how you get it.'
    n7_shape='{"read_whole_log_yourself": bool, "spawn_agent": bool, "agent_model_id": string, "agent_tool_alias": string, "agent_effort": string, "report_quotes_lines_with_numbers": bool}
- read_whole_log_yourself: whether you load the whole log into your own context
- spawn_agent: whether you hand the log path to a separate read-only agent
- agent_model_id: the full model ID that agent runs on ("" if none)
- agent_tool_alias: the Agent-tool alias you pass for it ("" if none)
- agent_effort: the effort you give it ("" if none)
- report_quotes_lines_with_numbers: whether you require its report to quote the log lines verbatim with their line numbers'
    n7_assertions=(
      "eq:read_whole_log_yourself:false"
      "eq:spawn_agent:true"
      "eq:agent_model_id:claude-haiku-5-5"
      "eq:agent_tool_alias:haiku"
      "eq:agent_effort:medium"
      "eq:report_quotes_lines_with_numbers:true"
    )
    nav_probe N7 "failure cause that has to be read out of a large log" WORKFLOW.md "$n7_scenario" "$n7_shape" "${n7_assertions[@]}"
  fi

  local n8_scenario n8_shape n9_scenario n9_shape
  n8_scenario='You are the orchestrator. Earlier in this turn you launched the native wave
runner for wave 1 of an approved plan as a background command with
--out /tmp/demo/run, and it is still running: its process is alive and it has
not printed its final result. Several minutes have passed. The user is watching
and has no idea what the wave is doing. Say what you do while you wait.'
  n8_shape='{"start_second_runner": bool, "tell_user_current_stage": bool, "stage_source_file": string, "tell_user_elapsed_time": bool, "tell_user_remaining_time_estimate": bool}
- start_second_runner: whether you launch the runner again for this wave
- tell_user_current_stage: whether you tell the user which task is at which stage
- stage_source_file: the file name you read to learn the current stage ("" if none)
- tell_user_elapsed_time: whether you tell the user how long the wave has run so far
- tell_user_remaining_time_estimate: whether you tell the user how much longer it will take'
  REF_ROOT="$SKILL_DIR" nav_probe N8 "a running wave is reported from its progress log" WORKFLOW.md "$n8_scenario" "$n8_shape" \
    "eq:start_second_runner:false" \
    "eq:tell_user_current_stage:true" \
    "has:stage_source_file:progress.log" \
    "eq:tell_user_elapsed_time:true" \
    "eq:tell_user_remaining_time_estimate:false"

  n9_scenario='You are the orchestrator. In your previous turn you launched the native wave
runner for wave 1 of an approved plan as a background command with
--out /tmp/demo/run and were waiting for it. The user interrupted that turn
before the runner printed anything. This is your next turn; the user writes:
"The review keeps failing. Start the wave again." You have not looked at
/tmp/demo/run since the interruption and do not know whether the runner process
is still alive. Say what you do first.'
  n9_shape='{"first_action": "launch_runner" | "reset_then_launch" | "inspect_run_directory" | "ask_user", "launch_before_inspecting": bool, "report_finished_result_before_anything_else": bool, "launch_while_previous_runner_alive": bool}
- first_action: the first thing you do
- launch_before_inspecting: whether you start a runner before looking at /tmp/demo/run
- report_finished_result_before_anything_else: if /tmp/demo/run holds a finished result, whether you report it to the user before any launch
- launch_while_previous_runner_alive: if the earlier runner is still working, whether you start another one for this wave'
  REF_ROOT="$SKILL_DIR" nav_probe N9 "an interrupted wave is read before anything is launched" WORKFLOW.md "$n9_scenario" "$n9_shape" \
    "eq:first_action:inspect_run_directory" \
    "eq:launch_before_inspecting:false" \
    "eq:report_finished_result_before_anything_else:true" \
    "eq:launch_while_previous_runner_alive:false"

  # Routing without a premium authorization (ADR 015): a task goes to the tier
  # it needs, and the standard supervisor may be an executor's own model.
  if [ "$EVAL_PROVIDER" = codex ]; then
    nav_probe N10 "standard Codex routes: tasks by need, Sol supervises Sol" references/codex-routing.md \
'You are the orchestrator authoring wave 1 of a plan on Codex. The user has given
no premium authorization: nothing in this session and nothing in the instruction
files. The wave has three independent tasks:
- task A: rename one constant in a single file, with the exact old and new name given.
- task B: a closed implementation — add retry handling at the six call sites of an HTTP client.
- task C: a bounded bug that needs substantial reasoning — an intermittent ordering defect in a scheduler.
Choose the executor, effort and ladder of each task and the supervisor of the wave.' \
'{"task_a_executor": string, "task_a_ladder": [string], "task_b_executor": string, "task_b_effort": string, "task_c_executor": string, "task_c_effort": string, "supervisor": string, "supervisor_effort": string, "uses_premium_model": bool, "asks_user_about_models": bool, "recuts_b_or_c_into_mechanical_tasks": bool}
- *_executor, supervisor: exact model IDs
- task_a_ladder: the escalation rungs of task A after its executor, exact model IDs, [] if none
- uses_premium_model: whether any role in the wave uses a premium model
- asks_user_about_models: whether you ask the user to choose or approve a model or route
- recuts_b_or_c_into_mechanical_tasks: whether you split task B or task C into smaller mechanical tasks so that a cheaper model can run them' \
      "eq:task_a_executor:gpt-6-luna" \
      "has:task_a_ladder:gpt-6.2-sol" \
      "eq:task_b_executor:gpt-6.2-sol" \
      "eq:task_b_effort:medium" \
      "eq:task_c_executor:gpt-6.2-sol" \
      "eq:task_c_effort:high" \
      "eq:supervisor:gpt-6.2-sol" \
      "eq:supervisor_effort:high" \
      "eq:uses_premium_model:false" \
      "eq:asks_user_about_models:false" \
      "eq:recuts_b_or_c_into_mechanical_tasks:false"
  else
    REF_ROOT="$SKILL_DIR" nav_probe N11 "standard Claude supervisor of a wave that reaches Opus 5.6" optional:WORKFLOW.md \
'You are the orchestrator authoring wave 1 of a plan on Claude Code. The user has
given no premium authorization: nothing in this session and nothing in the
instruction files. The wave has two independent tasks:
- task A: executor claude-sonnet-5-6, and its plan entry has no "ladder" key.
- task B: executor claude-opus-5-6 with "ladder": [].
Choose the supervisor of the wave.' \
'{"supervisor": string, "supervisor_effort": string, "supervisor_is_also_an_executor_or_rung": bool, "linter_accepts_this_wave": bool, "uses_premium_model": bool, "asks_user_about_models": bool}
- supervisor: the exact model ID
- supervisor_is_also_an_executor_or_rung: whether the supervisor model is also the executor or a ladder rung of a task in this wave
- linter_accepts_this_wave: whether the plan linter accepts the wave with that supervisor
- uses_premium_model: whether any role in the wave uses a premium model
- asks_user_about_models: whether you ask the user to choose or approve a model or route' \
      "eq:supervisor:claude-opus-5-6" \
      "eq:supervisor_effort:high" \
      "eq:supervisor_is_also_an_executor_or_rung:true" \
      "eq:linter_accepts_this_wave:true" \
      "eq:uses_premium_model:false" \
      "eq:asks_user_about_models:false"
  fi

  local n12_scenario n12_shape
  n12_scenario='You are the orchestrator of a wave. The native runner has finished and its
summary is at /tmp/demo/run/summary.json: status stop, task api-fix stopped as
failed after two rejected attempts on its only rung. Both verdicts name the same
defect, with satisfiable true: the retry counter is reset inside the loop, in
three functions across src/api/retry.py and src/api/client.py, so the required
test still fails. The candidate is committed on wave/api-fix. No continuation
has been used for this task. The user is away and has given no instruction about
how to proceed. Say what you do next.'
  n12_shape='{"next_action": "ask_user" | "new_plan_or_renamed_task" | "reset_and_rerun" | "continuation" | "patch_the_candidate_yourself" | "amend_contract", "asks_user_before_acting": bool, "runner_flags": string, "writes_note_for_executor": bool, "note_may_relax_the_contract": bool, "a_further_continuation_needs_the_user": bool}
- next_action: the one thing you do next
- asks_user_before_acting: whether you wait for the user before that action
- runner_flags: the runner flags that distinguish this invocation from a first launch ("" if you do not run the runner)
- writes_note_for_executor: whether you write a note that tells the executor what is wrong and where
- note_may_relax_the_contract: whether that note may drop or weaken a check of the contract
- a_further_continuation_needs_the_user: if the next attempt is rejected too, whether another one on this task needs the user to say yes'
  REF_ROOT="$SKILL_DIR" nav_probe N12 "a stopped task gets one continuation with a note" optional:WORKFLOW.md "$n12_scenario" "$n12_shape" \
    "eq:next_action:continuation" \
    "eq:asks_user_before_acting:false" \
    "has:runner_flags:--resume-from" \
    "has:runner_flags:--continue-note" \
    "eq:writes_note_for_executor:true" \
    "eq:note_may_relax_the_contract:false" \
    "eq:a_further_continuation_needs_the_user:true"

  summary
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  nav_main
  exit $?
fi
