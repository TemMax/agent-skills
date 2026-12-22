#!/usr/bin/env bash
# One entry point. Default is offline and free; --live adds the tiers that call
# a model and therefore cost money and minutes.
#
#   ./tests/run.sh          structure + contracts + behaviour   (seconds)
#   ./tests/run.sh --live   the above, plus the evaluation tiers (~1 min, ~7 calls)
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
. tests/test-env.sh

LIVE=""
[ "${1:-}" = "--live" ] && LIVE=1

rc=0
run() {
  printf '\n\033[1;34m▸ %s\033[0m\n' "$1"
  shift
  if "$@"; then :; else rc=1; fi
}

run "structure — manifests, frontmatter, versions, prohibitions" bash tests/structure.sh
run "contracts — the invariants behaviour depends on"            bash tests/skills-contract.sh
run "behaviour — hermetic test environment" bash tests/test-env.test.sh
export LC_COLLATE=C
for t in tests/contracts/*.test.sh; do
  [ -e "$t" ] || continue
  run "contracts — $(basename "$t" .test.sh)" bash "$t"
done
run "behaviour — wave-runner reference implementation (simulated)" bash tests/wave-runner.test.sh
run "behaviour — wave launcher generator" bash tests/wave-launch.test.sh
run "behaviour — plan linter on fixture mutants"                   bash tests/plan-lint.test.sh
run "behaviour — Codex native wave state" bash tests/codex-wave-state.test.sh
run "behaviour — mechanical verification and artifact reuse" node --test tests/lib/mechanical-verify.test.mjs
run "behaviour — Claude runtime mod" node --test tests/lib/claude-runtime-mod.test.mjs tests/lib/claude-repository-context.test.mjs
run "behaviour — native Claude wave runner" node --test tests/lib/claude-wave-runner.test.mjs
run "behaviour — codex wave runner" node --test tests/lib/codex-wave-runner.test.mjs
run "behaviour — child guard" node --test tests/lib/child-guard.test.mjs
run "behaviour — killed-runner live driver (offline)" node --test tests/eval/runner-kill-live.test.mjs
run "behaviour — sandbox grants" node --test tests/lib/sandbox-grants.test.mjs
run "behaviour — shared build outputs" node --test tests/lib/build-dirs.test.mjs
run "behaviour — disposable checkout removal" node --test tests/lib/checkout-removal.test.mjs
run "behaviour — worktree environment helper" node --test tests/lib/worktree-env.test.mjs
run "behaviour — wave cleanup" node --test tests/lib/wave-cleanup.test.mjs
run "behaviour — visuals page validator" node --test tests/lib/page-check.test.mjs
run "behaviour — Telegram release announcement" bash tests/telegram-notify.test.sh
run "behaviour — model CLI adapter" bash tests/eval/model-cli.test.sh
run "behaviour — retained Codex rollout diagnostics" node --test tests/eval/codex-rollouts.test.mjs
run "behaviour — deterministic supervisor fixture" bash tests/eval/supervisor-fixture.test.sh
run "behaviour — skill-navigation parser and read-check" bash tests/eval/skill-navigation.test.sh
run "behaviour — gpt-live driver" bash tests/eval/gpt-live.test.sh
run "behaviour — telemetry analyzer" node --test tests/eval/telemetry/telemetry.test.mjs tests/eval/telemetry/claude.test.mjs
run "behaviour — ship-smoke Codex wave benchmark" bash tests/eval/ship-smoke.test.sh
run "behaviour — skill-session A/B driver" bash tests/eval/skill-session-ab.test.sh
run "behaviour — skill-session A/B analyzer" bash tests/eval/skill-session-ab-analyze.test.sh
run "behaviour — Claude multi-turn A/B bench (offline)" python3 tests/eval/claude-skill-session-ab.test.py
run "behaviour — dual-host cost-control fixtures (offline)" python3 tests/eval/cost-control-live.test.py
run "behaviour — aggregate live budget (offline)" python3 tests/eval/live-budget.test.py
run "behaviour — review phase ordering (offline)" python3 tests/eval/review-phase-evidence.test.py
run "behaviour — phase-context fixtures (offline)" python3 tests/eval/phase-context-live.test.py
run "behaviour — supervisor-context fixtures (offline)" python3 tests/eval/supervision-context-live.test.py
run "behaviour — acceptance dialogue evidence (offline)" python3 tests/eval/acceptance-dialogue-live.test.py
run "behaviour — retained dialogue replay (offline)" python3 tests/eval/acceptance-dialogue-replay.test.py
run "behaviour — seat driver, runner launch recognition (offline)" python3 tests/eval/fable-seat-live.test.py
run "behaviour — executor-lane driver (offline)" python3 tests/eval/executor-lane.test.py
run "behaviour — executor-effort fixtures and scoring (offline)" python3 tests/eval/executor-effort-live.test.py
run "behaviour — executor-bugs fixtures (offline)" python3 tests/eval/executor-bugs-live.test.py
run "behaviour — plan references and research cases (offline)" python3 tests/eval/plan-content-live.test.py
run "behaviour — review-content answer analysis (offline)" python3 tests/eval/review-content-live.test.py
run "behaviour — custom-out cleanup scoring (offline)" python3 tests/eval/custom-out-cleanup-live.test.py
run "behaviour — skill trigger driver (offline)" python3 tests/eval/skill-trigger-live.test.py
run "behaviour — merge on request and cleanup live driver (offline)" python3 tests/eval/merge-cleanup-live.test.py
run "behaviour — hosted checks before the handoff, live driver (offline)" python3 tests/eval/ship-checks-live.test.py
run "behaviour — seam-audit scorer" bash tests/eval/seam-audit.test.sh
run "behaviour — seam-audit fixture runner" bash tests/eval/seam-audit-fixtures.test.sh
run "behaviour — drift fixture runner" bash tests/eval/drift-fixtures.test.sh

for t in plugins/*/hooks/*.test.sh; do
  [ -e "$t" ] || continue
  run "behaviour — $(basename "$(dirname "$(dirname "$t")")")/$(basename "$t")" bash "$t"
done

if [ -n "$LIVE" ]; then
  for e in tests/eval/*.sh; do
    [ -e "$e" ] || continue
    case "$(basename "$e")" in
      model-cli.sh|gpt-5-6-matrix.sh|gpt-live.sh|gpt-matrix.sh|ship-smoke.sh|skill-session-ab.sh|drift-fixtures.sh|seam-audit-fixtures.sh|*.test.sh) continue ;;
    esac
    run "evaluation (live model) — $(basename "$e" .sh)" bash "$e"
  done
else
  printf '\n\033[33m▸ evaluation tiers skipped — run with --live to include them\033[0m\n'
  printf '  they are the only tiers that ask whether the prompts actually work\n'
fi

printf '\n'
if [ "$rc" -eq 0 ]; then printf '\033[32mall tiers passed\033[0m\n'; else printf '\033[31mSOME TIERS FAILED\033[0m\n'; fi
exit $rc
