# Development

[← Back to the README](../README.md)

## Running a plugin from a checkout

```bash
claude --plugin-dir /path/to/agent-skills/plugins/orchestration
claude --plugin-dir /path/to/agent-skills/plugins/code-review
claude --plugin-dir /path/to/agent-skills/plugins/visuals
```

Run the offline release suite before changing a plugin:

```bash
./tests/run.sh
bash tests/eval/gpt-5-6-matrix.sh --self-test
```

GitHub runs the first of them on every pull request and on `main`
([workflow](../.github/workflows/tests.yml)). It needs Node.js 24, Python 3.12 or
later, ripgrep and Ruby, and calls no model. The tests that copy a build through
file system clones run on macOS only.

Changes to plugin behavior also require live validation of the affected
scenarios in real Claude Code and Codex sessions before being called verified
or release-ready. Start with a bounded, relevant fixture set; offline tests do
not replace it. See [AGENTS.md](../AGENTS.md) and the
[test bench](../tests/README.md#available-test-bench). Record actual loaded versions,
outcomes and usage, including failures and any blocked checks. A change that
affects Antigravity is checked through the real `agy` CLI with
`tests/eval/antigravity-live.py`.

The semantic matrix requires a fresh caller-owned result directory and calls
the provider it configures; for example,
`bash tests/eval/gpt-5-6-matrix.sh --critical --results /absolute/path/to/new-critical-run`.
The bare `--critical` command intentionally exits before calls when no results
directory is supplied. The large semantic matrix is a separate calibration,
not a default expansion of the targeted live validation above. Model calls, when expressly
authorized for a fresh calibration, can be expensive: inspect the dated
results' measured usage and cost caveats first.
The final merge and any real PR/push remain user-authorized boundaries.

## Local validation before publishing

For local development, register this checkout as the `temmax` marketplace using
`codex plugin marketplace add /absolute/path/to/agent-skills --json` or
`claude plugin marketplace add /absolute/path/to/agent-skills --json`, then install
both plugins with that host's commands above. This changes the source for this
marketplace; use its original GitHub source again when returning to released
versions. Check the installed versions and open a new session. Do not copy files
into a plugin cache manually. Installing and validating packages calls no model;
behavioral evaluations are separate and require explicit authorization.

## Checking a candidate on Antigravity

To check a candidate without installing it, copy this checkout's `plugins/`
folders into `<fixture>/.agents/plugins/` of a disposable git repository:
agy loads them for sessions started in `<fixture>`, `agy plugin list` does not
show them, and your installed plugins stay untouched.
`tests/eval/antigravity-live.py` does exactly this (see
[tests/README.md](../tests/README.md)).

## Repository layout

```
.claude-plugin/
  marketplace.json     # lets this repo act as its own marketplace
.agents/plugins/
  marketplace.json     # repository/team Codex marketplace
.github/workflows/
  announce.yml          # posts a new CHANGELOG.md release section to Telegram
CHANGELOG.md            # release notes, newest first
docs/
  usage.md, model-routing.md, hosts.md, migration.md, development.md, releasing.md
  decisions/            # one record per design decision
scripts/
  announce-changelog.sh     # finds and announces newly released CHANGELOG.md sections
  changelog-new-versions.sh # lists versions added to a changelog between two commits
  changelog-section.sh      # prints one version's section body from a changelog
  changelog-highlights.sh   # prints one version's "### Highlights" block from a changelog
  telegram-notify.sh        # sends one release's announcement to Telegram
plugins/
  orchestration/
    .claude-plugin/plugin.json
    .codex-plugin/plugin.json
    .antigravity-plugin/plugin.json  # agy manifest: name, version, description; no skills or hooks keys
    hooks.json                   # agy hooks: runtime-context on SessionStart/PreInvocation, drift-check on Stop
    hooks/                       # orchestration lifecycle context and Stop gate
      hooks.json                 # runtime identity plus orchestrator-drift Stop registration
      runtime-context            # plugin-scoped Claude/Codex/Antigravity model context
      drift-check                # provider-aware advisory Stop judge adapter (gemini-4-hydrogen on Antigravity)
      drift-check.test.sh        # offline drift behavior contract
    skills-codex/                # Codex entrypoints; shared references stay in skills/
      ship/SKILL.md
      auto-ship/SKILL.md
      super-plan/SKILL.md
      multi-model/SKILL.md
    skills/
      ship/
        SKILL.md               # the pipeline conductor (no references of its own)
      auto-ship/
        SKILL.md               # ship as an autonomous run, on the explicit word only
        WORKFLOW.md            # the rules of a run that asks nothing
      super-plan/
        SKILL.md
        references/
          plan-lint.mjs          # the plan rules as code
          LICENSE-superpowers    # MIT attribution (Jesse Vincent)
      multi-model/
        SKILL.md
        references/
          wave-cleanup.mjs           # removes merged tasks' worktrees and branches, then the run records
          worktree-env.mjs           # shared worktree links, writable caches, environment-block detection
          child-guard.mjs            # stops a runner's children when the runner itself dies
          wave-runner.workflow.mjs   # the escalation ladder as code
          wave-launch.mjs            # generates the Claude wave launch script
          claude-wave-adapter.md     # Claude host adapter: invoke the shipped runner
          contract-amendment.md      # the contract amendment flow
          verdicts.md                # verifier facts and supervisor verdicts
          orchestrator-drift-hook.md # how the drift hook works and what it costs
          codex-wave-protocol.md     # native Codex action loop
          codex-wave-state.mjs       # deterministic Codex state and verifier
          codex-wave-runner.mjs      # default Codex wave adapter: drives codex-wave-state.mjs per task
          antigravity-models.mjs     # Gemini 4 plan IDs, their efforts, tiers and ladder order
          antigravity-child.mjs      # launches one headless sandboxed agy child
          antigravity-wave-runner.mjs # Antigravity wave adapter: runs children, commits executor work
          antigravity-wave-adapter.md # how an Antigravity wave is launched and read
          antigravity-routing.md     # Antigravity host rules and Gemini 4 routes
          supervisor-prompt.md
          orchestrator-{opus-5-6,opus-5-5,fable-5-2,fable-5-1,fable-5,opus-5,opus-4-8}.md
          orchestrator-gpt-5-6-{sol,terra,luna}.md
          orchestrator-gpt-6-3-astra.md
          orchestrator-gpt-6-2-sol.md
          orchestrator-gpt-6-sol.md
          orchestrator-gpt-6-1-sol.md
          orchestrator-gpt-6-luna.md
          orchestrator-gemini-4-{carbon,neon,hydrogen}.md
          orchestrator-generic.md
          model-dossiers.md
          gpt-5-6-dossier.md
          gpt-6-3-dossier.md
          gpt-6-2-dossier.md
          gpt-6-sol-dossier.md
          gpt-6-1-sol-dossier.md
          gpt-6-luna-dossier.md
          gemini-4-dossier.md
  code-review/
    .claude-plugin/plugin.json
    .codex-plugin/plugin.json
    .antigravity-plugin/plugin.json  # agy manifest
    hooks.json                   # agy hooks: runtime-context on SessionStart/PreInvocation
    hooks/                       # code-review/hooks/ lifecycle context
      hooks.json                 # independently installable runtime-context registration
      runtime-context            # plugin-scoped Claude/Codex/Antigravity model context
    skills-codex/                # Codex entrypoint; shared references stay in skills/
      critical-review/SKILL.md
    skills/
      critical-review/
        SKILL.md
        references/
          reviewer-{opus-5-6,opus-5-5,fable-5-2,fable-5-1,fable-5,opus-5,opus-4-8}.md
          reviewer-gpt-5-6-{sol,terra,luna}.md
          reviewer-gpt-6-3-astra.md
          reviewer-gpt-6-2-sol.md
          reviewer-gpt-6-sol.md
          reviewer-gpt-6-1-sol.md
          reviewer-gpt-6-luna.md
          reviewer-gemini-4-{carbon,neon,hydrogen}.md
          reviewer-generic.md
          reviewer-dossier.md
          gpt-5-6-reviewer-dossier.md
          gpt-6-3-reviewer-dossier.md
          gpt-6-2-reviewer-dossier.md
          gpt-6-sol-reviewer-dossier.md
          gpt-6-1-sol-reviewer-dossier.md
          gpt-6-luna-reviewer-dossier.md
          gemini-4-reviewer-dossier.md
  visuals/
    .claude-plugin/plugin.json
    .codex-plugin/plugin.json      # no hooks: the plugin selects no model profile
    .antigravity-plugin/plugin.json # agy manifest; no hooks
    skills-codex/                  # Codex entrypoints; shared files stay in skills/
      visual-explanation/SKILL.md
      visual-demo/SKILL.md
    skills/
      visual-explanation/
        SKILL.md
        references/
          page-standard.md         # the page rules both skills follow
          page-check.mjs           # zero-dependency page validator (tests/lib/page-check.test.mjs)
        assets/explanation.html    # explanation template
      visual-demo/
        SKILL.md
        assets/
          demo.html                # demo template
          media/placeholder-*      # placeholders the template passes with; a copied page must replace them
tests/                           # structure / contracts / behaviour / live eval
  run.sh                         # ./tests/run.sh [--live]
  contracts/antigravity-*.test.sh, contracts/gemini-4-*.test.sh,
  contracts/{orchestration,reviewer}-gemini-profiles.test.sh
                                 # Antigravity and Gemini 4 contracts
  lib/antigravity-{child,models,policy,wave-runner}.test.mjs
                                 # offline tests of the Antigravity scripts
  fixtures/plans/antigravity-clean.md # a lint-clean Antigravity plan
  eval/
    model-cli.sh                 # headless eval model adapter: claude, codex or agy (EVAL_PROVIDER=antigravity)
    antigravity-live.py          # Antigravity live checks against a disposable fixture
    antigravity-live.test.py     # its offline test with a stub agy
    antigravity-gemini-4-results-2026-12-18.md # offline and live results
```
