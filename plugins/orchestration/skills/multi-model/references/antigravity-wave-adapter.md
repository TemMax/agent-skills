# Antigravity wave adapter — invoke the shipped runner

Read from multi-model WORKFLOW.md (Host adapter) and from
`antigravity-routing.md` (Waves) when a wave's plan host is Antigravity. The
shared contract, verifier, supervisor, ladder and result review stay in
WORKFLOW.md.

## Contents

- When it applies
- Launch
- What children can and cannot do
- Run directory and summary.json
- Reading a stop
- After the wave

## When it applies

An Antigravity-only wave: its supervisor and every executor and ladder rung
are `gemini-4-hydrogen`, `gemini-4-neon` or `gemini-4-carbon`. `wave-launch.mjs`
marks such a wave with `"provider":"antigravity"` in `WAVE_ARGS`; the runner
refuses, with exit 1 and no child launched, any wave without that mark. A
Claude wave goes to `claude-wave-adapter.md`, a GPT wave to
`codex-wave-protocol.md`.

## Launch

`agy` must be installed and signed in on this machine. The runner checks only
that the executable exists before it launches anything; sign in before the
launch.

```
node <this skill's base directory>/references/antigravity-wave-runner.mjs \
  --plan <plan> --wave <n> --base <pushed sha> --repo <abs repo> --default-branch <branch>
```

Optional flags:

- `--agy <executable>` — the agy binary, default `agy`.
- `--jobs <n>` — children at once, default 3.
- `--timeout-min <n>` — each child's print timeout and each check's limit, default 45.
- `--out <dir>` — the run directory; it must not exist yet (exit 73 otherwise).
- `--preflight on|off` — run each task's `must_run` at the base first, default `on`.
- `--resume-from <summary.json>` — recover a stopped run's committed candidates (below).
- `--continue-note <file>` with `--resume-from` — one more executor attempt for
  a rejected task, with the coordinator's note; a second continuation of the
  same task also needs `--user-approved`, given only after the user said yes.

Run it as a background command and wait for it to exit. Exit codes: 0 every
task `ok`; 1 a task stopped, the wave is not Antigravity, `agy` is missing or
the launch failed; 2 a usage error or a refused continuation; 73 the run
directory already exists, its artifacts are kept.

The runner uses the same launcher and Workflow policy as the Claude runner.
It creates each task's worktree `<repo>/.worktrees/wave-<id>` on branch
`wave/<id>` before the first executor call, checks each executor's work with
`mechanical-verify.mjs` outside the sandbox, and gives every review a fresh
detached checkout of the candidate. A rework on the same model and effort
continues the executor's own agy conversation with only the verdict; any
other call starts a new conversation.

The Workflow tool is not a fallback on this host. If the runner cannot run,
stop and report why.

## What children can and cannot do

- Every child runs in agy's sandbox, with settings for that call only, and
  never with `--dangerously-skip-permissions`. There is no network.
- Git is read-only in the sandbox. Children do not commit, push or add
  worktrees. After an executor call that succeeded, the runner commits
  everything the executor changed in the task worktree as
  `wave/<id>: executor attempt <n>`. When nothing changed, it commits nothing,
  and the checks then find no commits on the branch.
- An executor edits files in its task worktree. A reviewer cannot write
  files; a review that changes its checkout anyway is discarded.
- The runner makes the plan's worktree links in the task worktree and lets
  both children read their targets. The plan's writable roots outside the
  worktree (a Gradle or Cargo home) are not opened to a child: a build that
  must write there fails inside the sandbox and passes only in the runner's
  own checks.
- A `must_run` command that needs the network cannot pass inside a child. The
  executor names in its report what it could not run and why; the runner's
  own checks run every `must_run` outside the sandbox.
- The user's global agy customizations, the globally installed skills and
  hooks, load in every child, and no flag turns them off. Child prompts are
  self-contained for that reason.

## Run directory and summary.json

The default run directory is
`<repo>/.worktrees/antigravity-runner/<wave>-<first 12 characters of base>`.
It holds `progress.log` (one line per stage with elapsed time, also on
stderr), one folder per task with each child's prompt, settings, envelope and
stderr (`exec-<n>.*`, `judge-<n>.*`) and each check (`verification-<n>.*`), and
`summary.json`.

stdout is one JSON line: `status`, the tasks with their `status` and
`branch`, `errors`, `modelCalls`, `summaryPath` and, when at least one task
ended `ok`, `afterIntegration`. `summary.json` adds every task's attempts and
verdicts, `wallSeconds`, `children` and `usage`. Each child record has
`task`, `role` (`exec` or `judge`), `model`, `effort`, `ok`, `seconds`,
`usage`, `conversationId` when agy reported one, and `reason` when the call
failed. `usage` totals `input`, `cacheCreation` (always 0), `cacheRead` and
`output`. agy's output count already contains the thinking tokens, so `output`
is that count as reported; a child record also shows its `thinking` share. A
continued conversation counts only what it added.

## Reading a stop

Read the task's verdicts in `summary.json` before anything else.

- A child that failed shows its `reason`: `exit-<code>` (for example a print
  timeout), `no-json`, `status-<status>`, `finished-<reason>`,
  `denied-actions` (the sandbox refused an action the child tried),
  `empty-answer`, `prompt-too-long`, `verdict-shape` (a review answer that is
  not a valid verdict), `checkout-changed` (a review that changed its
  checkout) or `commit-failed` (the runner could not commit the executor's
  work, for example because a hook refused it). The policy retries a failed
  call once; a second failure ends the task as `error`.
- `environment-blocked` — the machine stopped the task: name the command and
  the verbatim error line from the task's `environment` object, fix the
  machine, then launch the wave again with a new `--out`.
- `contract-unsatisfiable` — run the amendment flow
  (`contract-amendment.md`), then recover with
  `--resume-from <summary.json> --out <new dir>`.
- `candidate-rejected` or `failed` — hand the user the task, every verdict in
  order and the branch name. A continuation (`--continue-note`) is the only
  route to one more attempt.
- `budget-exhausted` — a strategy decision for the user; never relaunch to
  get around it.

Recovery checks the committed candidate again with the preserved counters and
calls no executor. It refuses a candidate whose head, worktree, roles or
budget changed.

## After the wave

Merge each `ok` branch per the wave plan, then run the `afterIntegration`
command the runner printed. `wave-cleanup.mjs` finds the run records under
`.worktrees/antigravity-runner/`, removes only what a finished run accepted
and that is integrated and clean, and prints what it kept and why. Report
every kept entry and the `Left behind:` and `After the merge:` lines as
WORKFLOW.md describes.
