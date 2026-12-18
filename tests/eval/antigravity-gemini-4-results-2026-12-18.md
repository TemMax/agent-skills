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
its live path skipped), `tests/eval/model-cli.test.sh` (provider
`antigravity`), `tests/lib/wave-cleanup.test.mjs` (Antigravity run records) and `tests/structure.sh`
(the Antigravity manifests).

## Live validation

Live validation: pending — filled in after the live run on the final commit.
