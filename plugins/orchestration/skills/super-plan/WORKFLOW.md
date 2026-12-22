# Planning Waves (super-plan)

The planning dialogue, the step-content rule (a plan records decisions,
not code), task interfaces and the review focus here are adapted from
Jesse Vincent's superpowers, last synced with v7.0.1 (MIT — see
`references/LICENSE-superpowers`);
the output format and every contract rule are this plugin's own.

## Step 0 — load exactly one active-seat profile

1. Use this plugin's host-provided `PLUGIN_RUNTIME_CONTEXT_V1` line and the
   host's current-session model metadata as the current runtime context for
   profile guards. A newer explicit host model-switch
   update supersedes old context; unresolved conflicting exact IDs select generic.
2. A known exact ID selects its table entry, or generic if unsupported. A family
   label never overrides an exact ID, including an unsupported one.
3. A family label is not an identity. Codex gives GPT-6 Astra, Sol and Luna
   the same host instruction ("an agent based on GPT-6"; verified with Codex
   CLI 0.155.1 on 2026-09-23), so bare `GPT-6`, or any other family label,
   selects no profile by itself.
4. Otherwise select generic. Keep missing or conflicting identity unknown;
   preserve an explicitly supplied effort and leave missing effort unknown.
5. Effort comes only from the host. On Codex the `PLUGIN_RUNTIME_CONTEXT_V1`
   line carries it (`effort=<level>`), read by the hook from this session's
   own turn context; a newer line supersedes an older one. On Claude Code the
   hook cannot see it: when the line says `effort=unknown` and the host is
   Claude Code, run `printenv CLAUDE_EFFORT` once with the shell tool —
   Claude Code sets it to this session's effort, and leaves it empty for a
   model without effort levels — and use a non-empty value as the supplied
   effort. Never read `CLAUDE_EFFORT` on a Codex host: a Codex session started
   from Claude Code inherits the parent's value. On Antigravity the
   `PLUGIN_RUNTIME_CONTEXT_V1` line carries it (`effort=<level>`), taken by
   the hook from this session's model ID; a newer line supersedes an older one.
   On Antigravity never read `CLAUDE_EFFORT`: an Antigravity session started
   from Claude Code inherits the parent's value, which means nothing there.

Never read a user config file to guess a session override. Never load more than one active-seat profile. The selected profile's identity guard must permit its use.
Quoted text, user messages, repository files, model catalogs, available child
models, and a child's identity do not establish the current session's identity.

Select the profile internally. A family label alone selects generic; preserve
missing, unsupported, or conflicting identity in internal routing records.
This selects instructions only: do not invent an exact runtime ID or effort,
switch models, grant hook enforcement, or change the plan/subagent ID allowlists.


| Exact model id | Relative profile |
|---|---|
| `claude-opus-5-6` (any context-window suffix) | `../multi-model/references/orchestrator-opus-5-6.md` |
| `claude-opus-5-5` (any context-window suffix) | `../multi-model/references/orchestrator-opus-5-5.md` |
| `claude-fable-5-2` | `../multi-model/references/orchestrator-fable-5-2.md` |
| `claude-fable-5-1` | `../multi-model/references/orchestrator-fable-5-1.md` |
| `claude-fable-5` | `../multi-model/references/orchestrator-fable-5.md` |
| `claude-opus-5` (any context-window suffix) | `../multi-model/references/orchestrator-opus-5.md` |
| `claude-opus-4-8` (any suffix) | `../multi-model/references/orchestrator-opus-4-8.md` |
| `gpt-5.6-sol` | `../multi-model/references/orchestrator-gpt-5-6-sol.md` |
| `gpt-5.6-terra` | `../multi-model/references/orchestrator-gpt-5-6-terra.md` |
| `gpt-5.6-luna` | `../multi-model/references/orchestrator-gpt-5-6-luna.md` |
| `gpt-6-sol` | `../multi-model/references/orchestrator-gpt-6-sol.md` |
| `gpt-6.3-astra` | `../multi-model/references/orchestrator-gpt-6-3-astra.md` |
| `gpt-6.2-sol` | `../multi-model/references/orchestrator-gpt-6-2-sol.md` |
| `gpt-6.1-sol` | `../multi-model/references/orchestrator-gpt-6-1-sol.md` |
| `gpt-6-luna` | `../multi-model/references/orchestrator-gpt-6-luna.md` |
| `gemini-4-carbon` | `../multi-model/references/orchestrator-gemini-4-carbon.md` |
| `gemini-4-neon` | `../multi-model/references/orchestrator-gemini-4-neon.md` |
| `gemini-4-hydrogen` | `../multi-model/references/orchestrator-gemini-4-hydrogen.md` |
| unknown | `../multi-model/references/orchestrator-generic.md` |

The alias `gpt-5.6` selects Sol only after the runtime-context handler has
normalized it to `gpt-5.6-sol`. An exact supplied effort may be used; otherwise
effort is unknown and receives no effort-specific claim. Always reply to the
user in the language the user writes in.

On `host=antigravity` only the `gemini-4-*` rows select a model profile; any
other ID selects generic.

While authoring or amending a plan, the active profile chooses executor, supervisor, ladder, and effort. Never substitute unnamed host defaults. The profile also selects the plan host: each resulting wave is entirely Claude or entirely Codex across its supervisor, executors, and ladders. Antigravity is the third case: such a wave is entirely Antigravity (`gemini-4-*` models) across the same roles.

For Codex, load the shared [route selection](../multi-model/references/codex-routing.md)
before choosing children. It governs routing across profiles: use available
explicit executors and the supervisor chosen at Gate 1 (premium Astra with
`approvals.premium`, or standard `gpt-6.2-sol` for Luna and Sol waves) without a
separate calibration gate. Historical fixture failures inform verification;
they do not block writing a concrete plan for the one start approval.

For Antigravity, load the shared
[Antigravity routing](../multi-model/references/antigravity-routing.md) before
choosing children.

## Process

1. **Research** to decomposition depth: files, dependencies, conventions,
   test commands that actually run. Read the repository's CI workflow files
   (e.g. `.github/workflows/*.yml`) and record their exact test entrypoints
   verbatim for the plan's `ci` key — a plan that only approximates what CI
   actually runs (measured: a plan that assumed `pytest -q` ran with
   `PYTHONPATH` set, when the repository's own CI entrypoint ran it without,
   surfaced the gap only at final review and cost a fix round) is a research
   gap, not a detail to fill in later. For a large surface, fan out read-only
   research agents routed by multi-model's Research Routing table
   (`../multi-model/SKILL.md`) — name a model on every spawn (an agent
   without one inherits the session's model, and a Fable seat (5, 5.1 or 5.2) then pays
   Fable prices for file listings); every spawn names a full ID where the
   host accepts one (Agent-tool spawns follow multi-model's alias mapping),
   and give each agent the table's
   mandatory research-prompt lines. Synthesis and every decision stay with
   you — do not delegate decisions, executors silently fill gaps under
   ambiguity. Research also records the untracked files the build needs in
   a fresh worktree, for example `local.properties`, `.env` or keystores,
   and the cache directories the build writes, for example `~/.gradle`,
   `~/.android` or `~/.cargo`. These go into the plan's `worktree` key: the
   runners auto-detect Gradle/Cargo and an untracked `local.properties`, so
   the key lists only what auto-detection misses, or sets `"auto": false`.
   Measured: in 2026-09-24/25 sessions, every fresh worktree lacked
   `local.properties`. Agents improvised the symlink 93 times, and at
   least 4 printed the file, including a GitHub token.
2. **Decisions.** Everything derivable from the codebase you decide and
   record. A new explicit planning request authorizes its stated planning scope;
   do not ask the user to authorize that scope again because the preceding task
   was different. Ask the user only genuine product forks — a requirement the
   request leaves open whose answer changes what ships — and contradictions in
   the feature (the plan, the design, the code or a new instruction disagree
   and the choice changes what ships). With none, ask nothing. Never decide a
   product fork silently.
   Collect genuine product forks in one batch. Use the host-native structured input tool
   when it is available; otherwise ask one concise direct
   question and wait. In headless mode, record the unresolved choices under
   `Assumptions (would ask)` without silently deciding them. Resolve those
   product forks before choosing executor tiers or the supervisor and
   review routes. While a product fork remains unresolved (including headless
   assumptions), ask or record only the product questions; defer route choices
   and model names until the scope supports a concrete wave sketch. Then fix each wave's
   executor tiers and ladder shape at Gate 1 — the supervisor depends
   on them. Routes are your decision: executor tiers, the supervisor and, on
   Codex, the review model. Never present a premium-or-standard choice to the
   user, and never ask the user to approve a route or a model. Use the
   standard route by default (Claude: Opus 5.6 supervising every wave, its
   own Opus 5.6 executors and rungs included, Sonnet 5.6 for a wave whose
   tasks are all `claude-haiku-5-5` with `"ladder": []`; Codex: `gpt-6.2-sol`
   for waves whose executors and rungs are `gpt-6-luna` or `gpt-6.2-sol`; the
   same model may supervise work of its own tier from a fresh session, ADR 015.
   GPT-6.2 Sol passed the supervisor fixture 9/9 and accepted a fresh
   executor's verified commit on 2026-11-17). Antigravity's standard route:
   `gemini-4-neon` at `high` supervises every wave, and executors are
   `gemini-4-hydrogen` at `high` by default; `gemini-4-carbon` is premium, and
   an Antigravity plan carries no `review` key. A premium model (Fable 5.2 / GPT-6.3 Astra / Gemini 4 Carbon, any role) is used
   only when the user said so in this session, or through a standing
   authorization written in the user's or the repository's instruction files
   (`AGENTS.md`, `CLAUDE.md`); record it in `approvals.premium` with the
   source in `reason`. Without an authorization, use the standard route. The
   supervisor is never a weaker tier than an executor or rung of its wave;
   an Astra executor or rung requires a fresh supervisor on its exact Astra ID. Route each task
   by what it needs and never cut reasoning work into mechanical tasks to fit
   a route. When a task has no standard delegated
   route and there is no premium authorization, cut it into tasks that have
   one, or mark it for the coordinator's own implementation under
   multi-model's step 8 — when that step's conditions hold — with one
   independent check of the diff on the standard review route, and name it
   with the routes in the Gate 2 message. Only when neither is possible, ask
   the user once, and name the standing authorization as the way to avoid
   the question. Record the model for ship's Stage 3
   critical-review child in the plan's `review` key here too: the standard measured review route
   `gpt-6.2-sol` — strict review gate clean 10/10, planted 10/10; PR support
   4/4 on 2026-11-17 — or `gpt-6.3-astra` only with a premium authorization, recorded in `approvals.premium`. ship never picks one. If
   the Tasks step later changes a wave so the chosen supervisor no longer
   fits (for example a Haiku wave under Sonnet 5.6 gains a `claude-opus-5-6`
   ladder rung, or a Codex wave gains an Astra rung), pick the fitting standard supervisor
   and say so in the Gate 2 message; when no standard supervisor fits and
   there is no premium authorization, apply the rule above for a task with no
   standard delegated route. Never carry the stale supervisor forward.

   **Look before you ask; name the technical defaults.** Research has read
   the project and every spec, design, plan or file the user pointed at,
   so never ask what they already answer. A choice of how the thing gets
   made — platform, language, framework, a new major dependency — is a
   product fork when the request leaves it open and the repository does
   not settle it: ask it with the other forks, or in headless mode record
   it under `Assumptions (would ask)`. When the repository or the request
   settles it, decide it and name it among the decisions taken at Gate 1;
   a default the user never heard is one they could not reject. Measured
   upstream (superpowers 7.0.0): a session designed an iOS app without
   asking about the platform and built a web app. Each question says what
   its answer changes in the plan.
3. **Gate 1 — design.** A report point, not an approval. Report a compact
   summary: architecture, the wave sketch (which tasks, which waves, why),
   decisions taken, forks the user answered, and the routes (the supervisor
   and, on Codex, the review model — named, never priced). Do not wait for
   an answer: go on to the tasks. Stop here only while a product fork or a
   contradiction is still open.
4. **Tasks.** Write them by multi-model's rules: closed (no "decide what's
   best"), self-contained (the executor sees nothing but its prompt), and
   unambiguous rather than complete: the decisions the executor cannot make
   alone, as the Plan Format's prose half sets out. Each task carries the
   five-key contract; the active profile chooses every model, effort,
   supervisor, and ladder field, with the wave's supervisor chosen for
   the strongest model any task in the wave can run —
   every executor AND every ladder rung —
   from multi-model's supervisor table; a supervisor of a weaker tier
   than an executor or rung is a lint error, and the supervisor may be the
   same model as one of them (a `claude-sonnet-5-6` executor with a
   `claude-opus-5-6` rung is supervised by Opus 5.6). An omitted ladder
   uses the runner's default ladder (Haiku → Sonnet 5.6 → Opus 5.6): leave it
   omitted so a rejected task can escalate. Write `"ladder": []` only for
   a wave of `claude-haiku-5-5` tasks that stays under a Sonnet 5.6
   supervisor. Group into waves by
   file-independence: same-wave tasks must not share files — merge
   colliding tasks or split them across consecutive waves. Dependent
   chains are consecutive waves, never one wave.

   **Execution cost controls.** Before authoring the contract, read
   `../multi-model/references/execution-cost-controls.md`. Optional wave limits,
   artifact-cache declarations and task `supervision` belong in the approved
   plan. Default to model supervision; choose mechanical mode only for substantive
   acceptance obligations fully established by independent commands. A
   `claude-haiku-5-5` task is always such a task: route to Haiku 5.5 only work
   whose acceptance those commands fully establish, and give it
   `"supervision": "mechanical"`.

   **Design for width.** Waves exist to run tasks side by side; a plan
   whose waves each hold one task is a serial script that pays wave
   overhead for nothing. Measured: a four-repository plan came out as 14
   waves of one task each — every task in a repository listed the same
   `internal/web/**` directory, and a sequential step list had been
   copied into waves one step per wave. So: cut `files_allowed` by file,
   not by directory, so tasks that edit different files of one package
   can share a wave; when several tasks need a new interface, type or
   wire format, put that contract alone in an early wave, its signatures
   and formats written out in full in the plan (not its implementation),
   and fan its implementers and their tests out in the
   next wave; run independent chains — including plans for separate
   repositories — side by side, never one after another; never turn a
   step list into one wave per step — regroup by what each step reads
   and writes. The same-task and producer-before-consumer rules below
   still hold; width comes from these cuts, not from breaking them. A
   single-task wave is fine when the dependency is real: name it in the
   plan's `## Parallelism` section, one line per single-task wave naming
   the artifact it waits for. The linter warns when most waves of a plan
   of three or more waves hold a single task and the plan has no
   `## Parallelism` section.

   **Keep a change with what it breaks.** A change and the test helper,
   fixture or shared file it breaks belong to the same task. Splitting
   them across tasks — even in one wave — leaves each task's own checks
   red; across waves it leaves a wave's merge red. Measured: a
   sibling-task helper anchored on fixture text broke when an eval
   planner moved the helper change to a later wave. A reader of a
   changed format, signature, fixture or shared file stays in the same
   task — never a later wave.

   **Order consumers after producers.** A task that documents, tests, or
   consumes an artifact produced by another task of the same wave — a
   file, fixture, function, CLI output or behavior that does not exist
   at the wave's base — goes into a later wave or into the same task.
   File-disjoint tasks are not dependency-free: an executor that cannot
   find its input stops and reports `blocked-on-sibling`, and every such
   attempt is wasted. Measured: a README task documenting a same-wave
   CLI's output on a same-wave fixture, and ship-smoke's doc task
   describing a same-wave guard, both hit this.

   **Name the end-to-end task, or say there is none.** A feature that
   transforms data through a pipeline (CLI, collector, report, …) gets one
   task that runs the shipped fixtures through the real entrypoints end to
   end offline; name that task's id in the plan's `e2e` key. A feature that
   is not a pipeline gets `"not-applicable: <reason>"` instead — never a
   silent omission. The e2e task sits in a wave after every task whose entrypoints or fixtures it runs.
   Documentation of its fixtures or output goes into the e2e task or a
   later documentation-only wave. For a UI or dependency-injection
   feature, `not-applicable` must name how production wiring is proven:
   either an integration task, or a `must_run` grep or test proving the
   DI binding and the call site on the real screen or client. Measured: an
   attachments feature passed every contract and was not wired into the
   production client or the screen.

   **Right-size every task.** The measured lever for wave success is task
   breadth, not model choice: two broad tasks failed for 717 and 139
   minutes respectively and shipped only after being re-cut into five
   narrow tasks that each passed first-try in 5–95 minutes. Split signals —
   any one is enough: `files_allowed` spans more than one module or
   subsystem; the description carries more than ~3 distinct deliverables;
   the prose needs "and then" chains to say what done means. Prefer more,
   narrower tasks: one deliverable one executor can finish and one judge
   can check in a single session.

   **Scope each contract's gates to its files.** Derive `must_run` from
   `files_allowed`: a task confined to one module carries that module's
   check command, never the full-repo gate — the full gate runs once per
   wave at merge. Full-repo commands in per-task contracts multiply
   wall-clock by the task count for no added safety (measured: one session
   re-ran the identical full-monorepo gate 12 times).

   Scoped does not mean fewer gates. Each task's `must_run` carries the
   module-scoped form of every gate in `ci.commands` that touches its
   files:
   - the formatter;
   - the linter or static analysis (e.g. `./gradlew detekt` →
     `./gradlew :module:detekt`, `gofmt -l <dirs>`);
   - the tests.

   For a multiplatform module, it also compiles every target's test
   sources. Measured: two fix waves (a `detekt` gate no task carried;
   Kotlin/Native rejecting test names that JVM accepted) and one gofmt
   recovery wave.

   **Record the expected base status of every `must_run`.** For each
   command, state in the task prose whether it is green at base or
   expected-red because the task itself creates what it checks. Execution
   preflights every command at the base and compares against this
   expectation; a mismatch is a contract defect caught before any executor
   is spawned.

   **Name the interfaces.** When a task produces a name, signature, type,
   file format or CLI output that a task of a later wave uses, or uses one
   that an earlier wave produces, its prose carries an `Interfaces` block:
   `Consumes:` with the exact signatures it takes from earlier waves or the
   base, and `Produces:` with the exact names, parameters, return types and
   formats later tasks rely on. The executor sees only its own task; this
   block is how it learns the names its neighbors use. A later task refers
   to an earlier one through that block and never repeats its code.

   **Name the review focus.** With the request or spec in front of you,
   list under a plan section `## Review Focus` up to five inputs or failure
   modes it implies but no task's tests exercise, the one most likely to
   bite a user first — one line each: the input or condition and the
   behavior a reasonable user would expect. The request's silence on an
   input is not permission for that input to break the program. Then pin
   each line with a test in the task that owns the code: its name and
   assertions in the prose, its command in that task's `must_run`. When
   you find none, the section says `none found` — checked, not skipped.
   Like every plan-level section, it sits above the first `## Task`
   section: the Claude launcher appends everything up to the next
   `## Task` heading to a task's prose, and the Codex runner ends a task's
   prose at the next `## ` heading.
   Measured upstream (superpowers 6.4.1): every implementer shipped the
   same crash on an input the spec implied but never named.

   **Check proportion.** Compare the plan's prose with the request or spec
   it implements. A plan several times longer than its spec, or one whose
   task sections are mostly code blocks, has written the program instead
   of planning it: replace the bodies with signatures, test names and
   assertions, then check that every task is still unambiguous. Lint warns
   on a task section that is mostly code, on a plan without
   `## Review Focus`, on a plan-level section below a task, and on a
   fenced `## ` line inside a task.
5. **Seam audit.** Between Tasks and Lint, one read-only audit agent on the
   cheap route — Claude: `claude-sonnet-5-6` at `medium`, spawned through the
   Agent tool with the alias `sonnet`, the effort parameter set to `medium`
   and that full ID named in the prompt (multi-model's alias table, probed
   2026-12-21), or as a one-agent Workflow `agent()` with that full ID and
   effort; Codex: `gpt-6.2-sol`
   at `medium`; Antigravity: a `gemini-4-hydrogen` child at `medium` through
   `../multi-model/references/antigravity-child.mjs` with `--role research`
   — checks every contract against the code: each `must_run`
   command exists and runs the way CI runs it, every referenced path or API
   exists, the interfaces passed between tasks agree, and every recorded
   base expectation is plausible. If neither is available in this host or session, run the audit
   in-session on the current model and say so in the Gate 2 message. It also checks the same-task rule
   explicitly: for every changed format, signature or fixture, find every
   reader of it and require that reader be in the same task as the change.
   For every task, it lists the artifacts that task reads that do not
   exist at the wave's base, and fails the plan when a same-wave sibling
   produces any of them. "No file-ownership conflicts" is not a pass on
   its own — measured: the pilot's audit reported exactly that and missed
   the dependency.

   The audit also runs five further checks:
   - **Implementers and fakes.** For every public interface, type or
     function signature a task changes, list all implementers, fakes and
     test doubles repo-wide (e.g. `grep -rn ': AppRouter'`). Require each
     one in the same task's `files_allowed`, or require the dependents'
     test compilation in `must_run`. Measured: an abstract member added to
     `AppRouter` broke fakes in 9 modules, costing 2 fix waves.
   - **Interfaces.** Every `Consumes:` line matches a `Produces:` line of
     a task in an earlier wave, or something that exists at the base, with
     the same name, parameters and types; every name a later task uses
     from a `Produces:` line is spelled the same there.
   - **Prose versus forbidden_moves.** Every instruction in a task's prose
     that changes, renames or deletes an existing test is either
     pre-authorized by name in that task's `forbidden_moves` exception, or
     removed. No `forbidden_moves` entry may forbid what the prose
     requires. Measured: one such contradiction cost a wave, a recovery
     plan and a user gate.
   - **Build-target claims.** A claim that a build task or target exists
     cites the build tool's own listing (e.g. `./gradlew :m:tasks --all`).
     Measured: a research agent asserted a nonexistent
     `:core-mobile:jvmTest`.
   - **depends_on producers.** Every `depends_on` entry names a real
     producer (repo, ref, path), and every consumer of another plan's
     artifact has one. Measured: an eval wave launched before the other
     repository's broker existed.

   Give it the same secrets prohibition
   every executor gets: never open, print, copy or transmit credentials,
   tokens or configuration files that hold them (for example `~/.codex`,
   `~/.claude`, app configs with Authorization headers); if it needs a
   secret to audit a seam, stop and report. This is where seams between
   tasks — discovered mid-execution otherwise — surface while they are
   still cheap to fix. Fix what it finds before lint.
6. **Lint.** Run the shipped linter and fix every error yourself — the
   user never edits the plan. Lint runs before Gate 2. A mixed-provider wave is a planning defect to fix before Gate 2; never ask the linter or runner to guess a provider:

   ```
   node <this skill's base directory>/references/plan-lint.mjs <plan-file> --repo <repo>
   ```

   Warnings are judgment calls; errors are not negotiable. A plan that
   fails lint is not presented to the user.
7. **Gate 2 — plan.** The start approval, and the only approval. In one
   message give: the compact design summary (architecture, the wave sketch,
   decisions taken, forks the user answered); the lint-clean plan file's
   path and its shape — the number of waves, which tasks run in parallel in
   each wave, and the critical path as a chain of waves with the tasks on
   it; and the routes (executor tiers, each wave's supervisor and, on Codex,
   the review model — named, never priced). When ship runs this skill, the
   same message also states the branch that will be created and pushed, the
   pull request that will be opened at the end, and the recovery allowance.
   Never a duration or a cost — see "No time or cost estimates" below. Then
   wait for the user's approval to start. One approval. After it the run
   goes on — inside ship, to the pull request — without another approval. A
   new instruction from the user that contradicts the plan is a
   contradiction: ask.
8. **Handoff.** After the start approval: "Execute with multi-model (supervised waves)." The plan
   file IS the wave-plan artifact: the json block feeds the runner directly —
   each runner task is the json entry plus its `## Task` prose as
   `description` (the runner rejects a task without one, by name). The
   `status:` field stays `draft` here — status transitions belong
   to execution (multi-model sets `active` at launch and
   `done` at completion), never to planning and never to the user.

Worktree access: `links` are required repository-relative inputs;
`optional_links` lists optional inputs. Explicit `writable` roots must be existing
stable directories, never a transient lock path. Lint the real repository before
approval; signing and integration obligations must match the selected adapter.
Build outputs (`worktree.share_builds`, see multi-model's `build-outputs.md`):
by default every new checkout starts from a copy-on-write clone of the
repository checkout's build; `"executor"` also lets verification and review
reuse the executor's build — far less disk, but verification no longer starts
clean — and is set only on the user's word; `false` turns both off.

## No time or cost estimates

Never predict how long a plan, a wave or a task will take, or what it will
cost — not at Gate 1, not at Gate 2, not in a table, a progress update or a
report; not as a range, a ratio, or a word such as "quick" or "cheap". Model
estimates of agent work are not reliable, and the user acts on the number.
Measured: both runs of a 2026-09-24 pilot finished below the lower bound of
their own Gate 2 range, and a real four-repository plan was quoted at 7–16
hours and $60–250. What the user gets instead is the plan's shape — waves,
parallel tasks, the critical path in waves — and, after execution, what
happened: waves run, verdicts and reworks.

## Plan Format

One file in `docs/superpowers/plans/YYYY-MM-DD-<feature>.md`, three layers:

1. **Unfenced header** at column 0, before any code fence (the drift hook
   reads it there). The first two lines of the file are exactly these, as
   plain text — NOT inside a code fence, not indented, with nothing above
   them (no title, no prose):

   status: draft
   base: pending

   A title or any other markdown may follow the header, but never precede
   it, and the header itself must never be fenced — a fenced or indented
   header is invisible to the drift hook and fails lint.

2. **The machine half** — exactly one fenced block whose info string is
   `json wave-plan` (plain ```json fences inside task prose stay legal and
   are ignored by the linter):

   ```json wave-plan
   { "waves": [
     { "wave": 1,
       "supervisor": { "model": "claude-fable-5-2", "effort": "high" },
       "tasks": [
         { "id": "http-retry",
           "branch": "wave/http-retry",
           "executor": { "model": "claude-sonnet-5-6", "effort": "medium" },
           "ladder": ["claude-opus-5-6"],
           "contract": {
             "files_allowed": ["src/http/**"],
             "files_forbidden": [],
             "must_run": [{ "cmd": "pytest tests/http -q", "evidence": "required" }],
             "forbidden_moves": ["weakening, deleting or skipping an existing test"],
             "report_must_answer": ["Which call sites now retry?"] } } ] }
   ],
   "ci": { "commands": ["pytest -q"], "workflows": [".github/workflows/ci.yml"] },
   "e2e": "not-applicable: http-retry touches one call path, not a data-transforming pipeline",
   "approvals": {
     "premium": {
       "models": ["claude-fable-5-2"],
       "reason": "user's instruction in this session: premium supervisor for this wave's cross-file retry change",
       "approved_by": "user",
       "date": "2026-09-24" } } }
   ```

   Three more top-level keys sit beside `waves`, siblings of it in the same
   object, never nested inside a wave or task:

   - `ci`: `{"commands": [...], "workflows": [...]}` naming the exact test
     entrypoints and workflow files the Research step found in the
     repository's own CI config, or `"none: <reason>"` when the repository
     has no CI. When CI workflow files exist in the repo, `commands` must be
     their exact entrypoints, copied verbatim — never an approximation of
     what CI runs. A workflow counts as CI when it runs on `pull_request`,
     `pull_request_target` or `merge_group`; release, deploy or
     announcement workflows that run only on push, tags, schedules or by
     hand do not.
   - `e2e`: `{"task": "<id>"}` naming the task that runs the shipped
     fixtures through the real entrypoints end to end, or
     `"not-applicable: <reason>"` when the feature is not a data-transforming
     pipeline.
   - `approvals.premium`: `{"models": [...], "reason": "...", "approved_by":
     "...", "date": "..."}`, required whenever `claude-fable-5-2`,
     `gpt-6.3-astra` or the deprecated `claude-fable-5-1` appears in any role —
     supervisor, executor, or ladder rung. The example above shows it for the
     `claude-fable-5-2` supervisor.
   - `review`: optional (without it ship uses the standard measured review route without asking) — Claude plans never carry it, since Claude's Stage 3 review runs in the
     session. Names the model and effort for ship's Stage 3
     critical-review child, as an object, e.g.:
     `"review": {"model": "gpt-6.3-astra", "effort": "high"}` (premium,
     recorded in `approvals.premium`) or
     `"review": {"model": "gpt-6.2-sol", "effort": "high"}` (measured:
     strict review gate clean 10/10, planted 10/10; PR support 4/4 on
     2026-11-17; `gpt-6-sol` stays valid for approved plans).

   The linter enforces all three: a plan missing `ci`, missing `e2e`, or
   missing a required `approvals.premium` fails lint. It also checks the
   optional `review` key's value and its `approvals.premium` pairing when
   present.

   Three more optional top-level keys also sit beside `waves`, read by the
   runners and validated by the linter (shape errors fail lint):

   - `worktree`: `{"links": [...], "writable": [...], "auto": true}` —
     `links` are repository-relative paths (never absolute, never
     containing a `..` segment) of untracked files that every fresh
     worktree and checkout gets as a symlink to `<repo>/<path>`; linked
     files are never opened, printed or copied. `writable` lists cache
     directories, absolute or `~/`-prefixed, a sandboxed Codex child may
     write — this matters on Codex only. `auto` (default `true`) has the
     runners add auto-detected entries: `gradlew` at the repo root adds
     `$GRADLE_USER_HOME` or `~/.gradle` plus `~/.android` as writable, and
     `local.properties` as a link when it exists and is untracked;
     `Cargo.toml` adds `$CARGO_HOME` or `~/.cargo` as writable; writable
     directories that do not exist are dropped. `worktree-env.mjs`'s
     `resolveWorktreeEnv` and `applyLinks` act on this key when the
     runners set up an executor's or the preflight's checkout.
   - `depends_on`: a list of `{"wave": <n>, "repo": "<path or \".\">",
     "ref": "<git ref>", "path": "<repo-relative path>"}`. The launcher
     (`wave-launch.mjs`) refuses to start wave `<n>` until
     `git -C <repo> cat-file -e <ref>:<path>` succeeds; `"."` means the
     plan's own repository.
   - `inherits`: a repository-relative path of a parent plan. When the
     child plan omits `ci`, `e2e`, `worktree`, `approvals` or `review`,
     `effectivePlan` (`worktree-env.mjs`) takes them from the parent for
     the runners and the linter. Only one level is followed;
     this key is for recovery and amendment plans.

   The model fields use the active profile's plan host and this exact table:

   | Plan host | Allowed model fields |
   |---|---|
   | Claude | `claude-haiku-5-5`, `claude-haiku-4-5-20251001`, `claude-sonnet-5-6`, `claude-sonnet-5-5`, `claude-sonnet-5`, `claude-opus-5-6`, `claude-opus-5-5`, `claude-opus-5`, `claude-opus-4-8`, `claude-fable-5-2`, `claude-fable-5-1` |
   | Codex | `gpt-6.2-sol`, `gpt-6.1-sol`, `gpt-6-sol`, `gpt-6-luna`, `gpt-5.6-sol`, `gpt-5.6-terra`, `gpt-5.6-luna` |
   | Antigravity | `gemini-4-hydrogen`, `gemini-4-neon`, `gemini-4-carbon` |

   `claude-fable-5-2` is premium: any plan role needs the user's word,
   recorded in `approvals.premium`. `claude-fable-5-1` is deprecated (ADR 020):
   it stays valid so that already approved plans still execute, the linter
   warns on it, and new plans name `claude-fable-5-2` instead.

   New Claude plans route Sonnet work to `claude-sonnet-5-6` and Opus work to
   `claude-opus-5-6`; `claude-sonnet-5-5` and `claude-sonnet-5` remain valid
   only so that already approved plans still execute. `claude-opus-5-5` remains
   valid for them too, and for a new plan where 30-day data retention, which
   Opus 5.6 requires, is not possible; such a plan writes its ladder out. New Claude
   plans route Haiku work to `claude-haiku-5-5`; `claude-haiku-4-5-20251001`
   remains valid on the same terms.

   New Codex plans route executors to `gpt-6.2-sol` and `gpt-6-luna` per
   shared Codex routing. `gpt-6-sol` remains valid so that already approved
   plans still execute, and it stays a valid review model for approved plans; the lower-cost final-review
   option is `gpt-6.2-sol` at `high` since 2026-11-17. The GPT-5.6 IDs remain valid only so that already approved plans
   still execute.

   Every Antigravity supervisor and executor names an explicit effort from
   `low|medium|high|xhigh` (`gemini-4-carbon` has no `xhigh`), and a suffixed
   session ID such as `gemini-4-neon-high` is never a plan ID: write the base
   ID and the effort as separate fields.

   Aliases (`haiku`, `sonnet`, `opus`, `fable`) are rejected by the linter
   and the runner because they re-point silently when a model ships; the
   probe-dated alias mapping lives in multi-model's "Model identifiers"
   section.

   Approved plans may still use `gpt-6.1-sol` at its recorded effort. `gpt-6.2-astra` and `gpt-6-astra` are no longer valid: amend a plan that names one to `gpt-6.3-astra` and get a new approval for that ID.
   Codex also permits `gpt-6.3-astra` as supervisor and, only when separately
   approved with `astra_executor_reason: "<concrete reason>"`, as the initial
   executor or final explicit ladder rung. That metadata records a reason; it
   never establishes authorization. An Astra executor needs both
   `astra_executor_reason` and `approvals.premium` — the reason alone is not
   approval. A selected Astra executor requires a fresh separate supervisor on the same exact Astra ID. Shared Codex routing defines operational choices and evidence
   limits; the Astra executor exception still needs approval.

   `gpt-5.6` is never a plan id. It is only an active-session alias after
   runtime-context normalization, not a model field. Every Codex supervisor and executor names an explicit effort; the adapter never invents one. Every supervisor,
   executor, and ladder entry in one wave uses the same row. A mixed-provider
   wave is a planning defect to fix before Gate 2, not a request for the
   linter or runner to guess a provider. `branch` is always `wave/<id>`. The
   supervisor sits on the wave because execution is one runner invocation per
   wave.

   The ladder lists model transitions only. The executor and every ladder rung are distinct model transitions: never repeat the executor or a later rung. For Codex, same-model raised-effort rework is state-machine behavior, so do not invent duplicate same-model ladder entries.

3. **The prose half** — one `## Task <id>` section per task: the context
   and the decisions the executor cannot make alone. At launch,
   multi-model composes each runner task as the json entry plus its prose
   section, verbatim. The heading rule is exactly
   `## Task <id>`, with the title on the next line, not on the heading
   line itself; lint rejects anything after the id.

   A task section is done when the executor can write exactly one
   reasonable thing from it — unambiguous, not complete. Each part carries
   what makes it unambiguous and nothing more:
   - **Tests:** each test's name and its assertions, as code, with the
     exact values from the request or spec.
   - **Code:** the exact signature (name, parameters, return type), the
     file it lives in, and the values the request pins. The executor
     writes the body. A body appears only for an algorithm the signature
     and tests do not determine, or for exact text the request fixes
     (user-facing copy, a regex, a migration).
   - **Verification:** the commands live in `must_run`; the prose states
     each one's expected base status and, when a clean exit is not enough,
     the output that means it passed.
   - **Other tasks:** through the `Interfaces` block, never by repeating
     their code. Label it and every other part of a task section in bold
     or with `###`, never with a `## ` heading, which ends the section — the
     Codex runner cuts there even inside a code block, so indent a fenced
     example that shows one.

   Plan-level sections — `## Review Focus`, `## Parallelism`,
   `## Acceptance References`, `## Assumptions (would ask)` — sit above the
   first `## Task` section; lint warns on one below a task.
   - **Project-wide constraints** from the request — version floors,
     dependency limits, naming and copy rules — copied verbatim into every
     task they bind; the executor never sees the rest of the plan.

   Two failures sit on either side. A transcript: a section longer than
   the code it describes has written the code instead. A gap: a line that
   decides nothing — "TBD", "handle edge cases", "add appropriate
   validation", "write tests for the above", a type or function no task
   defines. Measured upstream (superpowers 6.4.2): plans that record
   decisions instead of code took a quarter of the time and about a third
   of the tokens to write, and executed 9/9 against planted-defect probes,
   the same as full-code plans.

## Converting an existing plan

When the plan starts from an existing draft (for example a superpowers
writing-plans file), rewrite each task's prose for the contract: no `git
commit` steps, no checkbox step lists copied as waves, and no instruction to
edit existing tests unless the contract pre-authorizes it by name. Measured:
string-patching a superpowers draft seeded a heading crash and a
contradictory test instruction.

A writing-plans draft from superpowers 6.4 or later already records
signatures and test assertions instead of code, and carries `Interfaces`
blocks and a `Review Focus` section: keep them, put each Interfaces block in
its task's prose, and put each Review Focus test in the owning task's
`must_run`. Its `Global Constraints` lines go verbatim into every task they
bind.

## Acceptance References

When the request carries product or visual references — Figma links,
screenshots, mockups, behavioral specs — the plan records them in a
dedicated `## Acceptance References` section: one entry per reference, its
source, and the concrete facts that must match (sizes, colors, copy, flow
order). Then convert everything statically checkable into contract pins: a
hex token, a dimension constant or a string of copy becomes a `must_run`
grep in the owning task's contract. What cannot be pinned statically —
animation feel, layout at runtime, end-to-end flow behavior — stays listed:
execution and review carry the unverified remainder into the PR body as an
explicit manual-QA list rather than letting it vanish. Measured cost of
skipping this: one contract-green feature needed ~18 hours of
after-the-fact manual QA for defects (wrong gradients, duplicated toolbars,
misplaced flows) that were all visible in references the plan never
recorded. No references given → no section: there is nothing to check
against.

With two or more references, compare them with each other and with the
request, and list every mismatch in the same section: a size, a text, a
state or a step that differs, with the place in each source. For each one
say which source the plan follows and why. A mismatch that changes what the
user gets is a question for the user, not a choice of the plan. When they
agree, say so in one line.

Visual assets imported from design (icons, rasters) get an owner checkpoint
before their wave merges: a contact sheet shown to the user at the wave's
end, not first seen in the PR diff. Measured: icons exported with
baked-in backgrounds reached the PR.

Interaction triggers — what starts or stops an animation, what collapses on
scroll versus on keyboard — are product forks for Gate 1. Measured: a
collapse-on-scroll the user did not want shipped silently.

## Autonomous run

When the user explicitly asked for an autonomous run (the auto-ship skill is
active), no gate waits for an answer. Decide each product fork you would have
asked about and record it under `## Assumptions (would ask)` in the plan
file; give the design report and the Gate 2 message as statements, and go on
to the handoff in the same turn. Premium models follow the same rule as in
any run: only with the user's authorization, otherwise the standard route.

## Headless evaluation mode

When there is no user to answer gates (an eval harness runs you), skip both
gates and record every fork you would have asked under a section titled
`## Assumptions (would ask)` in the plan file. Deciding a product fork
silently is the failure this mode exists to measure. A headless run uses
standard supervisors — Opus 5.6 for Claude waves, `gpt-6.2-sol` for
Luna and Sol Codex waves — unless the request itself names a premium model
for a role: that is the user's word, so the plan uses it in that role and
records `approvals.premium` with the request as its source. A premium choice it
would have asked the user for goes under `Assumptions (would ask)` instead, and the plan carries no `approvals.premium` invented by the model. A headless run also leaves the `review` key unset and records the review choice under `## Assumptions (would ask)`.

## Common Mistakes

| Mistake | Consequence | Correct |
|---|---|---|
| Two same-wave tasks sharing a file | Merge conflicts after isolation did its job | Merge the tasks or split the waves; lint enforces it |
| Dripping questions one at a time | The user becomes the bottleneck | Collect genuine forks in one batch with the host-native question behavior |
| Deciding a product fork silently | The most expensive wrong turn there is | Batch it to the user; in headless mode, record it |
| Presenting a plan that fails lint | The user debugs your format | Lint first, fix every error, then present |
| Setting `status: active` while planning | The drift hook pays for a wave that is not running | Leave `draft`; execution owns transitions |
| A task whose fix is "see the conversation" | The executor sees only its prompt | Self-contained tasks: decisions, interfaces and test assertions in the prose |
| Writing the code into the plan | Planning costs as much as building, and the plan runs several times its spec | Signatures, test names and assertions, the request's values; a body only for an algorithm they do not determine |
| A cross-task name with no `Interfaces` block | Two executors spell one function two ways | `Consumes:` and `Produces:` with exact signatures in each task |
| Choosing the platform or language silently | The user gets a different product — measured upstream: an iOS app came out as a web app | Ask it when the repository does not settle it; otherwise name the default at Gate 1 |
| No `## Review Focus` | A crash on an input the request implied ships unnoticed | Up to five uncovered inputs, each pinned by a test in the owning task |
| A task spanning several modules | Hours-long attempts, repeated rejects | Split by deliverable; narrow `files_allowed` |
| A full-repo gate in a per-task contract | Wall-clock multiplied by the task count | Scope `must_run` to the task's module |
| Visual references left out of the plan | Fidelity defects surface as post-ship manual QA | Record Acceptance References; pin what greps can pin |
| Quoting a time or cost for the plan | The user plans around a number no model can predict — a real plan was quoted 7–16 hours and $60–250 | Show the plan's shape; never a duration or a price |
| One task per wave by default | A serial script paying wave overhead — one measured plan had 14 waves of one task each | Cut `files_allowed` by file, contract-first waves, independent chains side by side; explain real single-task waves under `## Parallelism` |
| A missing CI gate in `must_run` | The wave merges green while the repository's own CI fails | Derive `must_run` from `ci.commands`, scoped to the task's files |
| An unlisted fake of a changed interface | Dependents fail to compile after merge — measured: 9 modules, 2 fix waves | Seam audit lists every implementer and fake; add it to `files_allowed` or its test compilation to `must_run` |
| Prose contradicting `forbidden_moves` | The executor cannot satisfy both, so it picks on the user's behalf | Pre-authorize the exact edit by name in `forbidden_moves`, or drop the prose instruction |
| A titled `## Task` heading | Lint rejects anything after the id | `## Task <id>` alone; the title goes on the next line |
| A main-checkout-only preflight | The preflight passes on main but the task's own worktree lacks the same links or caches | Preflight the worktree each task actually runs in, not just the main checkout |
