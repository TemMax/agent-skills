# A killed wave runner stops its children — results, 18 December 2026

Applies to orchestration 4.28.1. The change: the three wave runners and
`antigravity-child.mjs` register every detached child with
[`child-guard.mjs`](../../plugins/orchestration/skills/multi-model/references/child-guard.mjs),
whose watcher process kills them when the runner ends.

## Offline

All of these fail on `origin/main` (`0210217`, orchestration 4.28.0) with
"outlived its runner", and pass on the candidate:

| Test file | Cases |
| --- | --- |
| `tests/lib/claude-wave-runner.test.mjs` | runner killed with `SIGKILL` and with `SIGTERM` during a model call; killed during a preflight check |
| `tests/lib/antigravity-wave-runner.test.mjs` | the same three cases |
| `tests/lib/codex-wave-runner.test.mjs` | runner killed with `SIGKILL` and with `SIGTERM` during a model call |

New on the candidate: `tests/lib/child-guard.test.mjs` (ten cases: the group
selection, four signals, a runner that exits with a child still registered, a
released child left alone) and `tests/eval/runner-kill-live.test.mjs` (the live
driver against stub CLIs).

## Live

Driver: [`runner-kill-live.mjs`](runner-kill-live.mjs). Each run starts the
shipped runner with the real CLI on a one-task plan whose executor must first
wait on `sleep 600`, waits until the model child and that `sleep` are running,
kills the runner and checks that every process recorded under it is gone.
Expected outcomes are written to `expected.json` before the launch: no
survivors, the watcher gone, no `summary.json`.

Runner files: the candidate commit `c2eade1`, from a detached checkout. Claude
Code 2.1.352, codex-cli 0.179.0, agy 1.5.30. One run per row.

| Host | Executor | Runner | Signal | Processes recorded | Process groups | Result | Gone after |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Claude Code | `claude-haiku-5-5` low | `0210217` (before) | `SIGKILL` | 7 | 4 | **fail**: `claude`, its shell and `sleep 600` survived | never |
| Claude Code | `claude-haiku-5-5` low | candidate | `SIGKILL` | 5 | 3 | pass | 51 ms |
| Claude Code | `claude-haiku-5-5` low | candidate | `SIGTERM` | 3 | 2 | pass | 50 ms |
| Codex | `gpt-6-luna` low | candidate | `SIGKILL` | 6 | 6 | pass | 52 ms |
| Codex | `gpt-6-luna` low | candidate | `SIGTERM` | 6 | 6 | pass | 51 ms |
| Antigravity | `gemini-4-hydrogen` low | candidate | `SIGKILL` | 3 | 2 | pass | 52 ms |
| Antigravity | `gemini-4-hydrogen` low | candidate | `SIGTERM` | 3 | 2 | pass | 253 ms |

On every host the shell command the model started ran in a process group other
than the model CLI's, so killing the CLI's own group would not have been
enough; the watcher kills the groups of all descendants. The recorded
processes include what the CLI itself starts (MCP servers, the user's own
hooks); they end with it.

## Retained failures

Three Antigravity runs are not counted above. All were faults of the driver,
found by reading the recorded process tree, and fixed before the counted runs:

- The first run waited its full 300 seconds and reported a blocked run: the
  driver looked for a process named `agy`, and the CLI runs as `antigravity`.
  The model child and its `sleep` were running the whole time.
- The next two runs reported a pass with one recorded process: the driver took
  agy's own command line, which carries the prompt and so the words
  `sleep 600`, for the shell command. They did not show a tool process and are
  discarded.

## Not checked

- A wave killed during a supervisor call or a verification step with real
  models: the offline tests cover a kill during a check; the live runs kill
  during the executor call only.
- A runner stopped by a host's own "stop this background command" action. The
  live runs send the signal to the runner process directly.
- `SIGINT` and `SIGHUP` live; `tests/lib/child-guard.test.mjs` covers them.
- A single `antigravity-child.mjs` call killed mid-run: it shares the guarded
  launch with the runner, and has no test of its own.
- The usage of the killed calls: a killed call reports none.
- Linux. The watcher reads `ps -axo pid=,ppid=,pgid=`; only macOS was run.

## Limits of the change

A command the runner runs synchronously (git, the Codex preflight's `must_run`
commands) stays in the runner's process group and is not registered, so a
signal sent to the runner process alone does not stop it.
