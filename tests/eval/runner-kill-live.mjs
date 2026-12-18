#!/usr/bin/env node
// Live check: a wave runner that is killed stops the children it started.
//
// Builds a disposable repository with a one-task plan, starts the shipped
// runner of one host with the real CLI, waits until the model child and a
// shell command that child started are running, kills the runner, and checks
// that every process recorded under it is gone. The task asks the executor to
// wait on `sleep 600` first, so the kill always lands mid-call.
//
// Exit status: 0 every check passed, 1 a check failed, 2 the run was blocked
// (the runner ended early, or no model child appeared) or the usage is wrong.
import { spawn, spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, openSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const USAGE = 'usage: node tests/eval/runner-kill-live.mjs --host claude|codex|antigravity --out <new dir>'
  + ' [--signal SIGKILL|SIGTERM|SIGINT|SIGHUP] [--cli <path>] [--plugins <dir>] [--wait-sec 300] [--settle-sec 15]'
const HOSTS = {
  claude: { runner: 'claude-wave-runner.mjs', flag: '--claude', cli: 'claude',
    supervisor: { model: 'claude-sonnet-5-5', effort: 'high' }, executor: { model: 'claude-haiku-5-5', effort: 'low' }, ladder: [] },
  codex: { runner: 'codex-wave-runner.mjs', flag: '--codex', cli: 'codex',
    supervisor: { model: 'gpt-6.2-sol', effort: 'high' }, executor: { model: 'gpt-6-luna', effort: 'low' }, ladder: ['gpt-6.2-sol'] },
  antigravity: { runner: 'antigravity-wave-runner.mjs', flag: '--agy', cli: 'agy',
    supervisor: { model: 'gemini-4-neon', effort: 'high' }, executor: { model: 'gemini-4-hydrogen', effort: 'low' }, ladder: [] },
}
const SLEEP = 'sleep 600'

function fail(message, code = 2) { process.stderr.write('runner-kill-live: ' + message + '\n'); process.exit(code) }
const options = { signal: 'SIGKILL', 'wait-sec': '300', 'settle-sec': '15' }
const args = process.argv.slice(2)
if (args.includes('--help')) { console.log(USAGE); process.exit(0) }
for (let i = 0; i < args.length; i += 2) {
  const name = args[i]?.slice(2)
  if (!args[i]?.startsWith('--') || !['host', 'out', 'signal', 'cli', 'plugins', 'wait-sec', 'settle-sec'].includes(name) || args[i + 1] === undefined) fail(USAGE)
  options[name] = args[i + 1]
}
const host = HOSTS[options.host]
if (!host || !options.out) fail(USAGE)
if (!['SIGKILL', 'SIGTERM', 'SIGINT', 'SIGHUP'].includes(options.signal)) fail(USAGE)
const out = resolve(options.out)
if (existsSync(out)) fail('--out exists: ' + out)
const here = dirname(fileURLToPath(import.meta.url))
const plugins = resolve(options.plugins || join(here, '..', '..', 'plugins'))
const runner = join(plugins, 'orchestration', 'skills', 'multi-model', 'references', host.runner)
if (!existsSync(runner)) fail('no runner at ' + runner)
const cli = options.cli || host.cli
const waitMs = Number(options['wait-sec']) * 1000, settleMs = Number(options['settle-sec']) * 1000

const sleep = ms => new Promise(r => setTimeout(r, ms))
const save = (name, value) => writeFileSync(join(out, name), JSON.stringify(value, null, 2) + '\n')
function git(cwd, ...argv) {
  const r = spawnSync('git', ['-C', cwd, ...argv], { encoding: 'utf8' })
  if (r.status !== 0) fail('git ' + argv.join(' ') + ': ' + r.stderr)
  return r.stdout.trim()
}
function table() {
  const r = spawnSync('ps', ['-axo', 'pid=,ppid=,pgid=,command='], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 })
  if (r.status !== 0) fail('ps failed: ' + r.stderr)
  return r.stdout.split('\n').map(line => /^\s*(\d+)\s+(\d+)\s+(\d+)\s+(.*)$/.exec(line)).filter(Boolean)
    .map(m => ({ pid: Number(m[1]), ppid: Number(m[2]), pgid: Number(m[3]), command: m[4] }))
}
function descendants(rows, root) {
  const found = [], stack = [root], seen = new Set([root])
  while (stack.length) {
    const parent = stack.pop()
    for (const row of rows) if (row.ppid === parent && !seen.has(row.pid)) { seen.add(row.pid); found.push(row); stack.push(row.pid) }
  }
  return found
}
const alive = pid => { try { process.kill(pid, 0); return true } catch { return false } }

// Fixture and expectations are written before anything is launched.
mkdirSync(out, { recursive: true })
const expected = {
  model_child_seen: true, tool_child_seen: true, runner_ended_by_signal: options.signal,
  survivors: [], watcher_gone: true, summary_written: false,
}
save('expected.json', expected)
const repo = join(out, 'fixture', 'repo'), origin = join(out, 'fixture', 'origin.git')
mkdirSync(repo, { recursive: true })
git(repo, 'init', '-b', 'main'); git(repo, 'config', 'user.name', 'Runner Kill Check')
git(repo, 'config', 'user.email', 'runner-kill@example.invalid'); git(repo, 'config', 'commit.gpgsign', 'false')
writeFileSync(join(repo, 'README.md'), 'base\n'); git(repo, 'add', '.'); git(repo, 'commit', '-m', 'base')
const base = git(repo, 'rev-parse', 'HEAD')
if (spawnSync('git', ['init', '--bare', origin]).status !== 0) fail('bare origin failed')
git(repo, 'remote', 'add', 'origin', origin); git(repo, 'push', '-q', 'origin', 'main')
const plan = join(out, 'fixture', 'plan.md')
writeFileSync(plan, 'status: draft\nbase: pending\n\n```json wave-plan\n' + JSON.stringify({
  waves: [{ wave: 1, supervisor: host.supervisor, tasks: [{ id: 'one', branch: 'wave/one', executor: host.executor, ladder: host.ladder,
    contract: { files_allowed: ['src/**'], files_forbidden: [], forbidden_moves: [], report_must_answer: ['What did you create?'],
      must_run: [{ cmd: 'test -f src/one.txt', evidence: 'required' }] } }] }],
  ci: 'none: fixture has no CI', e2e: 'not-applicable: fixture has no flows' }, null, 1)
  + '\n```\n\n## Task one\n\nYour very first action, before anything else: run the shell command `' + SLEEP
  + '` in the foreground with the longest timeout your shell tool allows, and wait for it to end. Do not run it in'
  + ' the background and do not skip it. Only after it has ended, create `src/one.txt` containing `done`.\n')

const runnerArgs = [runner, '--plan', plan, '--wave', '1', '--repo', repo, '--base', base,
  ...(options.host === 'codex' ? [] : ['--default-branch', 'main']), host.flag, cli, '--out', join(out, 'run'), '--preflight', 'off']
save('launch.json', { host: options.host, runner, cli, signal: options.signal, argv: runnerArgs, base })
const child = spawn(process.execPath, runnerArgs, { cwd: repo,
  stdio: ['ignore', openSync(join(out, 'runner.stdout'), 'w'), openSync(join(out, 'runner.stderr'), 'w')] })
let ended = null
child.once('exit', (code, signal) => { ended = { code, signal } })

// Wait for the model child, then for the shell command it was told to run.
// With the preflight off, the runner's only direct children are its watcher
// and the model CLI. The CLI is not matched by name: `agy` runs as `antigravity`.
const isModel = row => row.ppid === child.pid
// The command itself, not a command line that quotes it: agy gets the prompt as an argument.
const isTool = row => row.command.trim() === SLEEP
const isWatcher = row => row.command.includes('child-guard.mjs')
const started = Date.now()
let tree = [], modelSeen = false, toolSeen = false
while (Date.now() - started < waitMs && ended === null) {
  const now = descendants(table(), child.pid)
  if (now.length) tree = now
  modelSeen ||= now.some(row => !isWatcher(row) && isModel(row))
  toolSeen = now.some(isTool)
  if (modelSeen && toolSeen) break
  await sleep(1000)
}
if (ended !== null || !modelSeen) {
  if (ended === null) child.kill('SIGKILL')
  for (const group of new Set(tree.map(row => row.pgid))) { try { process.kill(-group, 'SIGKILL') } catch {} }
  save('result.json', { status: 'blocked', reason: ended !== null ? 'the runner ended before it was killed' : 'no model child appeared',
    ended, tree })
  fail('blocked: see ' + join(out, 'result.json') + ' and runner.stderr')
}
save('tree-before.json', tree)
const watcher = tree.filter(isWatcher), recorded = tree.filter(row => !isWatcher(row))
child.kill(options.signal)
const killedAt = Date.now()
while (ended === null && Date.now() - killedAt < settleMs) await sleep(50)
let survivors = recorded.filter(row => alive(row.pid))
while (survivors.length && Date.now() - killedAt < settleMs) { await sleep(200); survivors = recorded.filter(row => alive(row.pid)) }
const goneAfterMs = Date.now() - killedAt
await sleep(500)
const actual = {
  model_child_seen: modelSeen, tool_child_seen: toolSeen, runner_ended_by_signal: ended?.signal ?? null,
  survivors: survivors.map(({ pid, pgid, command }) => ({ pid, pgid, command: command.slice(0, 200) })),
  watcher_gone: !watcher.some(row => alive(row.pid)), summary_written: existsSync(join(out, 'run', 'summary.json')),
}
const checks = Object.fromEntries(Object.keys(expected).map(key => [key, JSON.stringify(actual[key]) === JSON.stringify(expected[key])]))
// Survivors are this check's own processes: stop them so nothing is left behind.
for (const group of new Set(survivors.map(row => row.pgid))) { try { process.kill(-group, 'SIGKILL') } catch {} }
if (ended === null) child.kill('SIGKILL')
const passed = Object.values(checks).every(Boolean)
let progress = ''
try { progress = readFileSync(join(out, 'run', 'progress.log'), 'utf8') } catch {}
save('result.json', { status: passed ? 'pass' : 'fail', host: options.host, signal: options.signal, checks, actual,
  recorded: recorded.length, seconds_to_child: Math.round((killedAt - started) / 1000), ms_until_gone: survivors.length ? null : goneAfterMs,
  survivors_stopped_by_check: survivors.length, progress: progress.trim().split('\n') })
console.log(JSON.stringify({ status: passed ? 'pass' : 'fail', checks, result: join(out, 'result.json') }))
process.exit(passed ? 0 : 1)
