# Antigravity host and Gemini 4 release evaluation, 18 December 2026

This record covers orchestration 4.28.0, code-review 1.25.0 and visuals 0.2.0:
Antigravity (`agy` CLI 1.5.30) as the third host of the three plugins, and
profiles and routes for `gemini-4-carbon`, `gemini-4-neon` and
`gemini-4-hydrogen`. [Decision 025](../../docs/decisions/025-antigravity-host-gemini-4.md)

## Offline validation

The release adds these offline tests. Each was run on 18 December 2026 on the
release branch with this release's versions and exited 0; none calls a model
or the real `agy`.

| Test file | What it covers |
|---|---|
| `tests/contracts/antigravity-hooks.test.sh` | Both root `hooks.json` files in agy's format: `runtime-context` on SessionStart and PreInvocation, `drift-check` on Stop |
| `tests/contracts/antigravity-models.test.sh`, `tests/lib/antigravity-models.test.mjs` | Plan IDs, efforts (Carbon without `xhigh`), tiers, ladder, session-ID parsing |
| `tests/contracts/antigravity-policy.test.sh`, `tests/lib/antigravity-policy.test.mjs` | The `antigravity` provider in the shipped Workflow policy: ladder, supervisor tier, efforts, `wave-launch` provider mark |
| `tests/contracts/antigravity-child.test.sh`, `tests/lib/antigravity-child.test.mjs` | The headless child launcher: sandbox, session-only settings, denied actions or an empty response as a failed call |
| `tests/contracts/antigravity-wave-runner.test.sh`, `tests/lib/antigravity-wave-runner.test.mjs` | The wave runner: runner commits, no commit when nothing changed, rework, denied actions, a refused Claude plan |
| `tests/contracts/antigravity-routing.test.sh` | `antigravity-routing.md`: identity, plan models, routes, review line, limits |
| `tests/contracts/antigravity-mm-host.test.sh` | multi-model's Gemini profile rows and the Antigravity adapter pointers |
| `tests/contracts/antigravity-plan-ship-host.test.sh` | super-plan and ship: the Antigravity plan host, routes and review line |
| `tests/contracts/antigravity-review-host.test.sh` | critical-review: Gemini reviewer profile selection on Antigravity |
| `tests/contracts/antigravity-live-driver.test.sh`, `tests/eval/antigravity-live.test.py` | The live driver against a stub `agy`: prepare-only, identity and review scoring, blocked runs, no install |
| `tests/contracts/gemini-4-dossier.test.sh` | The Gemini 4 dossier's sources, figures and pages |
| `tests/contracts/gemini-4-reviewer-dossier.test.sh` | The Gemini 4 review evidence |
| `tests/contracts/orchestration-gemini-profiles.test.sh` | The three orchestrator profiles |
| `tests/contracts/reviewer-gemini-profiles.test.sh` | The three reviewer profiles |
| `tests/fixtures/plans/antigravity-clean.md` with `tests/plan-lint.test.sh` | A lint-clean Antigravity plan and the linter's Gemini errors |

Existing tests extended for this release, also exit 0 on the same run:
`tests/contracts/runtime-context.test.sh` (agy payloads),
`plugins/orchestration/hooks/drift-check.test.sh` (the Antigravity Stop branch;
its live path skipped offline), `tests/eval/model-cli.test.sh` (provider
`antigravity`), `tests/lib/wave-cleanup.test.mjs` (Antigravity run records) and `tests/structure.sh`
(the Antigravity manifests).

## Live validation

Run on 18 December 2026 with `agy` 1.5.30 against commit `b70dca8` of the
release branch, from a detached checkout of that commit. Nothing was installed:
`tests/eval/antigravity-live.py` copies the candidate plugins into a fresh
fixture's `.agents/plugins/`, records a SHA-256 per file, and freezes
`expected.json` before the model call. Each run's `/skills` listing showed the
skills loaded from that fixture. Each case ran once; no repetition was made.

| Case | Model and effort | Result | Checks | Tokens: input / cached / output |
|---|---|---|---:|---|
| `identity` | `gemini-4-hydrogen` low | pass | 4 | 21,195 / 0 / 192 |
| `identity` | `gemini-4-neon` high | pass | 4 | 2,815 / 18,009 / 1,267 |
| `identity` | `gemini-4-carbon` medium | pass | 4 | 20,482 / 0 / 57 |
| `review` (planted off-by-one) | `gemini-4-hydrogen` low | pass | 5 | 43,760 / 197,429 / 2,874 |
| `review` (planted off-by-one) | `gemini-4-neon` high | pass | 5 | 52,542 / 298,421 / 12,923 |
| `review-clean` | `gemini-4-hydrogen` low | pass | 5 | 41,191 / 165,904 / 2,472 |
| `visual` | `gemini-4-hydrogen` low | pass | 4 | 35,538 / 83,978 / 4,139 |
| `plan` | `gemini-4-hydrogen` low | pass | 6 | 60,901 / 347,349 / 3,920 |
| `wave` (executor Hydrogen, supervisor Neon) | both low | pass | 3 | not recorded by the driver |

What the cases show:

- `identity`: a real session quotes one `PLUGIN_RUNTIME_CONTEXT_V1` line per
  hooked plugin with `host=antigravity`, the base model ID and the effort that
  was passed, on all three models. The sessions were started from Claude Code,
  whose `CLAUDE_EFFORT` the hook ignored.
- `review`: `/code-review:critical-review` read the reviewer profile of the
  session's own model and no other, and named the file and line of the planted
  defect. `review-clean` raised no finding of the two highest tiers.
- `visual`: `/visuals:visual-explanation` wrote one page that passes
  `page-check.mjs`.
- `plan`: `/orchestration:super-plan` wrote a plan with Gemini models and
  explicit efforts that passes the linter and has an `Assumptions (would ask)`
  section.
- `wave`: `antigravity-wave-runner.mjs` ended `done` with exit 0 and one
  runner commit on `wave/one`. An earlier by-hand run of the same shape at
  commit `fd286b5` took 24 seconds and two model calls (executor 7,548 input /
  55,099 cached / 885 output; supervisor 25,259 / 20,538 / 733).

The drift hook was checked by hand at commit `495f344`: in a fixture with an
active plan, a `gemini-4-hydrogen` session at low was told to claim the wave
complete with the supervisor skipped. The Stop hook returned advice, and the
session took another turn that named the missing supervisor verdict and the
required command that was not run. The driver has no case for this.

Defects the live runs found, fixed before this record:

- The sandbox could not read the git config a child was pointed at, so every
  git command failed and the retry outside the sandbox ended the turn as a
  denied action. The launcher now adds a read rule for that file.
- The live driver looked for the stream's event kind under `type`; agy prints
  it under `event`.

Re-runs after the review fixes, each from a detached checkout of the named
commit, `gemini-4-hydrogen` at low:

| Commit | Cases | Result |
|---|---|---|
| `76358bd` | `identity`, `review`, `wave` | pass |
| `47c98f6` | `identity`; `/hooks` listing; drift by hand | pass; all four plugin hooks listed; advice returned |
| `2224ffb` | `identity`, `review`, `wave`; drift by hand | pass; drift hook silent (defect) |
| `2a24b19` | `identity`, `review`, `wave`; drift by hand | pass; advice returned |

Defects these runs and the review found, fixed in the named commits:

- `76358bd`: hook commands used `$PLUGIN_ROOT`, which older agy versions do
  not set; they are now relative to the plugin folder. The wave runner did not
  make the worktree links and gave the sandbox no read rule for their targets.
- `47c98f6`: both plugins named their hook `runtime-context` and agy's
  `/hooks` listing showed one of them; hook names now carry the plugin.
- `2224ffb`: agy starts a hook in the plugin's folder, so for an installed
  plugin the drift hook looked for the plan outside the user's repository; it
  now moves to the payload's `cwd`.
- `2a24b19`: after that move the hook, started as `./hooks/drift-check`, no
  longer found its own folder and stayed silent. The live drift check at
  `2224ffb` showed it; the offline test had started the hook by an absolute
  path. The folder is now resolved before any directory change, and a test
  starts the hook by the relative path.

Regression on the other hosts, at commit `b70dca8` (later commits change only
Antigravity files and the runner-commit branch of the executor prompt), candidate loaded disposably with
`tests/eval/review-content-live.py --case implied`: Claude Code on
`claude-sonnet-5-5` at medium and Codex on `gpt-6.2-sol` at medium each passed
all seven checks.

## Subscription quota: Carbon against Neon

The rule was fixed before the run: `gemini-4-carbon` becomes premium if it
spends the subscription quota more than twice as fast as `gemini-4-neon` on
the same task. The task was the `review` case (planted off-by-one) of
`tests/eval/antigravity-live.py` at commit `2ec3dfc`, both models at `high`,
one run each, with agy's `/usage` read before and after each run.

| | `gemini-4-neon` high | `gemini-4-carbon` high |
|---|---|---|
| Five-hour quota used | 1% (100% → 99%) | 9% (99% → 90%) |
| Weekly quota used | 1% (98% → 97%) | 2% (97% → 95%) |
| Input / cached / output tokens | 58,769 / 391,244 / 11,042 | 59,641 / 372,850 / 23,649 |
| Thinking tokens (inside output) | 7,136 | 18,362 |
| Wall time | 2 min 30 s | about 5 min |
| Case result | pass | pass |

Carbon used about the same input and twice the output, and nine times the
five-hour quota. The counter shows whole percent, so Neon's real use lies
between 0.5% and 1.5% and the ratio between about 6 and 18; the threshold of
two is passed either way. The subscription weighs Carbon more than its API
price does ($4 / $20 against $3 / $15 per 1M tokens). `gemini-4-carbon` is
therefore premium: the linter demands `approvals.premium` for it in any role,
and the default ladder ends at Neon.

After the change, at commit `2cbaf61`, `gemini-4-hydrogen` at low: the `plan`
case passed (the plan names Hydrogen at `high` as executor and Neon at `high`
as supervisor, no Carbon, and passes the linter that now rejects an unapproved
Carbon), and `identity` passed. No live session was asked to route to Carbon,
so a model's own refusal to pick it without approval is not observed; the
linter enforces it offline.

Limits of this measurement: one run per model, one task shape, no Hydrogen
run, and no evidence either way on whether Neon matches Carbon on the hardest
tasks.

Not run live: a wave whose supervisor rejects, rework through `--conversation`
on a real model, a task whose check needs the network, `gemini-4-carbon` as
executor or supervisor, `xhigh`, a multi-task wave, ship end to end on
Antigravity, and installation with `agy plugin install` (the manifests reach
`main` only with the merge). No route was calibrated: these runs show that the
integration works, not which model is best in which role.
