# Usage

[← Back to the README](../README.md)

## Invoking a skill

There are two ways to invoke the skills.

**Automatic (primary).** The skills trigger on their own: on Claude Code each
skill's description is always in the agent's context, and a matching request
loads the skill — just ask in plain text. Codex goes by the names of skills
unless you [turn their descriptions on](hosts.md#skill-discovery-in-codex).

```
Decompose this into agents and run in parallel: <task>
Orchestrate this task across subagents: <task>
Разбей на агентов и запусти параллельно: <задача>
Review my uncommitted changes critically
Сделай критическое ревью ПР #42
```

**Explicit slash command.** Guarantees the skill loads. Everything after the
skill name is passed as the task description:

```
/orchestration:ship Add multi-currency support to the pricing module
/orchestration:super-plan Plan multi-currency support for the pricing module
/orchestration:multi-model Add multi-currency support to the pricing module
/code-review:critical-review <PR number optional>
```

On Claude Code keep the prefix. `/ship` and `/code-review` without it are Claude
Code's own commands: they do not run these skills, and its `/ship` can commit the
changes in your checkout.

`ship` runs the whole chain as one command: `super-plan` produces the plan
file whose machine half feeds the wave-runner directly (each task: json entry
+ its prose section as the description), `multi-model` executes it in
supervised waves on a pushed feature branch, `critical-review` closes the
loop on the PR, `ship` then brings the repository's hosted checks to green and
merges the default branch in when the PR conflicts — and the merge stays with the user: the agent merges only
when you ask, then cleans up. Each link also runs standalone.

Type `/orch` or `/code` and let autocomplete fill in the namespaced name.

## What to expect

### Planning (`super-plan`)

`super-plan` researches the codebase and
asks you only about genuine product forks — collected in one batch — and
contradictions in the feature; with none, it asks nothing. It chooses the
supervisors and the review models itself and reports the design without
waiting for an answer. Then it stops once: one message with a summary of the
design and of the finished plan — its shape (the waves, the tasks that run in
parallel in each, the critical path in waves) and the routes, plus, inside
`ship`, the branch and the pull request — and waits for your approval to
start. The plan must pass the shipped linter (same-wave file overlap, contract
completeness) before you ever see it. No message, table or report carries a
time or cost estimate.

### Orchestration (`multi-model`)

The orchestrator loads its profile,
shows you a table (task | model | effort | rationale), then launches the waves
through the shipped runner: every executor works in its own worktree, and a
separate judge session — never told which model wrote the work — checks out the branch, re-runs the contract's commands
itself and issues a verdict — executor self-reports are never trusted. Rework,
model escalation and the unsatisfiable-contract stop are code, not judgment
calls. A Codex wave no longer stops when only the sandbox blocks a check: the
runner runs that check outside the sandbox and the wave goes on; it stops for
the environment only when the machine itself is broken.
After each wave the orchestrator removes the merged tasks' worktrees and
`wave/<id>` branches; the final report lists what is left under `Left behind:`
together with the command to clean up after the merge, written out in the
report as the cleanup script printed it, ready to run. Ask it to merge the
pull request, or tell it you merged it yourself: once it has confirmed the
merge, it moves the checkout to the default branch, removes the run records
and deletes the feature branch, locally and on the remote — only what the run
created, clean and already merged — and asks nothing; whatever stays is listed
with the reason.

During fixes the agent decides by itself whether to fix directly or through
agents, and your direct instruction ("fix it yourself", "use agents") wins; it
does not ask you to approve a route or a model. It asks only about a
contradiction in the feature, a change of scope, weakening or removing a test,
an irreversible action on something the run did not create, replies in
colleagues' threads, a push to a branch or pull request that is not yours, and
the merge. A premium model is used only on your word, which you can give once
as a line in your instruction files (`AGENTS.md`, `CLAUDE.md`).

### `ship`

No question of its own: that the feature branch
will be pushed and a PR opened is stated in planning's single start approval.
After that approval the flow stops only where the link
skills' own gates and the questions listed above for orchestration apply. ship ends at a reviewed PR with its threads answered; the merge always
stays with you.

### `auto-ship`

It runs only when you name it or ask for
ship with a word such as "autonomously", "on your own" or «автономно». Then
nothing is asked, the start approval included: you get pull requests left to
merge, a short reply, a report page under `.context/visuals/` and, when
something stayed open, entries in `.context/journal.md` to go through. The
reviews stop after three cycles per pull request, and bugs outside the feature
come as a list of issue candidates, not as fixes or created issues.
It merges a final pull request only when the request itself says so in
explicit words ("…and merge it yourself", «и слей сам»), and then only one
that is ready; otherwise it never merges.

### Review (`critical-review`)

The reviewer loads its profile, detects the
scope (a named PR, a PR opened this session, uncommitted changes, or the
session's own commits), reads the PR description and every comment thread first
when reviewing a PR, verifies findings by running what is cheap, and delivers a
short summary plus one findings table tiered Blocker / Important / Medium / Low
/ Nit. The review is read-only — fixes happen only when you ask afterwards.

A `REVIEW.md` in the root of your repository sets rules of your own: what is a
Blocker or Important there, what every change needs, which paths to leave out,
how many nits you want. The reviewer reads it from the default branch, so a pull
request cannot change the rules of its own review.

### Visuals

Ask to see something ("show me how X differs
from Y", "visualize the plan"), ask a question whose answer is clearly a
picture, or finish work that can be seen, and the agent writes
`.context/visuals/<date>-<slug>/index.html` in the workspace and checks it with
`page-check.mjs`. Its reply still stands on its own: the conclusion in two or
three lines and every question you must answer, with lettered options you can
answer in the chat (the page does not repeat them); then the page, rendered in the conversation when the host
can (T3 Code's `html_render`, for example), and always a link to the file.
Ordinary answers stay text. The page stays after cleanup unless you approve
deleting it.

## Skill reference

| Plugin | Skill | What it does |
|---|---|---|
| `orchestration` | `super-plan` | Wave-native planning: research to decomposition depth, questions only about product forks and contradictions, one start approval, tasks carrying machine-checkable contracts grouped into waves by file-independence, validated by the shipped `plan-lint.mjs` before the start approval. Tasks record decisions, not code: signatures, test assertions, the request's values and `Consumes`/`Produces` interfaces, plus a `## Review Focus` of inputs the request implies but no test covers. Planning discipline adapted from Jesse Vincent's superpowers, last synced with v7.0.1 (MIT, attribution shipped). |
| `orchestration` | `ship` | The pipeline conductor: one command from request to reviewed PR — super-plan → supervised waves on a feature branch → critical-review of the PR and its threads. Adds no machinery or gate of its own: the branch and the PR are stated in planning's one start approval, fixes routed by behavior change, and the merge always stays with the user. |
| `orchestration` | `auto-ship` | ship as an autonomous run, only on your explicit word ("ship it autonomously", «автономно», «сам»): nothing is asked, the start approval and the merge question included. Decisions it would have asked about are made by repository convention and common practice or set aside, and what stays open is written to `.context/journal.md`. At most three review cycles per pull request, the feature run for real on the final commit, bugs outside the feature listed as issue candidates, cleanup before the report, and a report page beside a short reply. The merge stays with you: it merges a final pull request only when your request says so in explicit words, otherwise never. |
| `orchestration` | `multi-model` | Model routing, effort selection, task-prompt template, review checklist, and supervised waves executed by native Claude/Codex drivers using the shipped policy — isolated executors judged against a machine-checkable contract by a separate supervisor session, never a weaker tier than the executor, with the escalation ladder as tested code — plus an orchestrator-drift advisory hook that watches the orchestrator session itself. |
| `code-review` | `critical-review` | Scope detection, PR description+threads protocol, tiered findings table (Blocker → Nit), and a post-review fix phase that answers and resolves the PR threads its findings came from. |
| `visuals` | `visual-explanation` | When the user asks to see something, or a picture is clearly faster to understand than text (a flow with branches, options against criteria, a state matrix, a before and after): one self-contained HTML page added to a complete text answer — the verdict, one main picture built in HTML/CSS/SVG, options with one recommended, collapsed details and sources; questions stay in the reply. Ordinary answers stay text. |
| `visuals` | `visual-demo` | When work has a result that can be seen: one HTML page of real renders, screenshots and recordings — the verdict, what was not verified, how it was checked (animations on for motion), a states gallery beside the design, the recording at 1× and 0.25×, before and after, findings linked to frames. |

All skills always reply to the user in the language the user writes in.

To verify the plugins are installed, run `/plugin` and look for
`orchestration`, `code-review` and `visuals` with their skills listed. On
Antigravity, `agy plugin list` lists the installed plugins.
