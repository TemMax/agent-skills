# Working on agent-skills

## Installed plugins

Keep the user's installed plugins on their Git marketplace sources. Do not
update installed versions from a local checkout, switch marketplace sources,
or edit installed caches. Install updates only from Git after merge. Candidate
checks use disposable host loading without modifying the installed plugins.

After every user-authorized merge, immediately update the affected installed
plugins in Claude Code, Codex and Antigravity from their Git sources, then
verify their versions and loading in fresh host sessions. Claude Code and
Codex update from the Git marketplace. Antigravity has no marketplace entry and
no update command: reinstall each affected plugin with
`agy plugin install https://github.com/TemMax/agent-skills/tree/main/plugins/<name>`
and confirm the version with `agy plugin list`. This is part of
completing the merge and does not require another confirmation. If an update or
check is blocked, report the specific blocker and leave it marked incomplete.

A Codex plugin update drops the trust of that plugin's hooks. Codex stores a
hash per hook that covers the plugin's content, so after an update the hooks
show as `modified` and Codex silently stops running them: no runtime context
lines, no drift judge. After updating a plugin in Codex:

1. Read the hook states from the Codex app server (`hooks/list`).
2. Renew the trust of the updated plugins' hooks only: write their current
   hashes as `trusted_content_hash` in `~/.codex/config.toml` through the app
   server (`config/batchWrite`), after a backup copy of the file. Leave every
   other hook as it is, including the user's own hooks in `~/.codex/hooks.json`;
   report those that are not `trusted`.
3. Confirm that `hooks/list` shows `trusted` for every hook of the updated
   plugins.
4. Run an ordinary `codex exec` session in an empty disposable directory,
   without `--dangerously-bypass-hook-trust`, and confirm that it received a
   `PLUGIN_RUNTIME_CONTEXT_V1` line with `host=codex` for code-review and for
   orchestration, the two plugins that have hooks. Reading the version from
   the plugin cache does not show that the hooks run.

## Live validation is required

Changes to plugin behavior (skill instructions, prompts, hooks, routing or
execution/recovery) require a live check of the affected scenarios through the
real host CLI and real models before they are called verified or release-ready.
For shared Claude/Codex changes, check both Claude Code and Codex. Offline
contracts, simulated answers and stub CLIs are complementary checks, not a
substitute for live behavior.

Use a fresh disposable fixture, freeze the expected outcomes before the run,
and verify which candidate files/version the host actually loaded. A narrow
semantic probe cannot stand in for a real execution/recovery flow; plugin
discovery changes also need a run with normal plugin loading enabled. Do not
silently test installed old files or archive HEAD while candidate edits remain
uncommitted.

Keep checks proportional: run affected cases first using the authorized model
routes, bounded calls/time and fresh result directories. Inspect failures before
retrying; retain failures, prompts, tool traces, artifact outcomes and measured
usage. Expand to repetitions or a larger matrix only when the evidence warrants
it. Existing model, access and premium authorization limits still apply.

Report offline validation and live validation separately. A transport or
environment failure is a blocked run, not a product pass. If a required live
check cannot run, state the exact missing check and blocker and leave the change
unverified; do not claim unchanged quality or token savings from stub results.

The fixtures and drivers are documented in [tests/README.md](tests/README.md).
The current cost-control package's required scenarios are in
[first-package-regressions.md](tests/eval/first-package-regressions.md).
