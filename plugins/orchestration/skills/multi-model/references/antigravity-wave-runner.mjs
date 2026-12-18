#!/usr/bin/env node
// Antigravity (agy) transport for the shipped Workflow policy. Verification is code.
// Children run in the agy sandbox where .git is read-only, so this runner
// commits the executor's work after each accepted executor call.
import { spawn, spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, openSync, closeSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { dirname, isAbsolute, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { recoveryScope, readRecovery, makeRecoveryReceipt, claimRecovery, recoveredReport, candidate,
  planContinuation, continuationCounts, continuationRecord } from './candidate-recovery.mjs'
import { effectivePlan, requireExecutable } from './worktree-env.mjs'
import { applyLinks, detectEnvironmentBlock, effectivePlan as planWithInherits, resolveWorktreeEnv } from './worktree-env.mjs'
import { seedBuildDirs, shareBuildDirs } from './build-dirs.mjs'
import { removeCheckout } from './checkout-removal.mjs'
import { createProgress, formatElapsed, verdictNote } from './wave-progress.mjs'
import { runChild } from './antigravity-child.mjs'
import { guardChild } from './child-guard.mjs'

const here = dirname(fileURLToPath(import.meta.url))
const NAME = 'antigravity-wave-runner'
const USAGE = 'node antigravity-wave-runner.mjs --plan <file> --wave <n> --repo <abs> --base <sha> --default-branch <branch> [--agy agy] [--jobs 3] [--timeout-min 45] [--out <dir>] [--preflight on|off] [--resume-from <summary.json>] [--continue-note <file> [--user-approved]]'
const options = {}, flags = ['plan', 'wave', 'repo', 'base', 'default-branch', 'agy', 'jobs', 'timeout-min', 'out', 'preflight', 'resume-from', 'continue-note']
try {
  const args = process.argv.slice(2).filter(arg => arg !== '--user-approved')
  if (process.argv.slice(2).filter(arg => arg === '--user-approved').length > 1) throw new Error(USAGE)
  if (process.argv.includes('--user-approved')) options['user-approved'] = true
  if (args.length === 1 && args[0] === '--help') { console.log(USAGE); process.exit(0) }
  for (let i = 0; i < args.length; i += 2) {
    const name = args[i]?.slice(2)
    if (!args[i]?.startsWith('--') || !flags.includes(name) || args[i + 1] === undefined || name in options) throw new Error(USAGE)
    options[name] = args[i + 1]
  }
  for (const key of ['plan', 'wave', 'repo', 'base', 'default-branch']) if (!options[key]) throw new Error('missing --' + key)
  if (!isAbsolute(options.repo)) throw new Error('--repo: absolute path required')
  for (const [name, fallback] of [['jobs', '3'], ['timeout-min', '45']]) {
    options[name] ??= fallback
    if (!/^\d+$/.test(options[name]) || Number(options[name]) < 1 || Number(options[name]) > 1440) throw new Error('invalid --' + name)
  }
  if (options['continue-note'] && !options['resume-from']) throw new Error('--continue-note continues a stopped run: it requires --resume-from <summary.json>')
  if (options['user-approved'] && !options['continue-note']) throw new Error('--user-approved applies only to --continue-note')
  options.preflight ??= 'on'
  if (!['on', 'off'].includes(options.preflight)) throw new Error('--preflight: on|off')
  options.out = resolve(options.out || join(options.repo, '.worktrees', 'antigravity-runner', options.wave + '-' + options.base.slice(0, 12)))
  if (existsSync(options.out)) { process.stderr.write('run directory exists; artifacts preserved: ' + options.out + '\n'); process.exit(73) }
} catch (error) { process.stderr.write(error.message + '\n'); process.exit(2) }

const agy = options.agy || 'agy'
try { requireExecutable(agy) } catch (error) { process.stderr.write(error.message + '\n'); process.exit(1) }

// The existing launcher remains the sole plan→Workflow input adapter. It lints,
// checks pushed base/depends_on, and writes only after validation succeeds.
const scriptPath = join(options.out, 'launch.workflow.mjs')
const launch = spawnSync(process.execPath, [join(here, 'wave-launch.mjs'), options.plan,
  '--wave', options.wave, '--repo', options.repo, '--base', options.base,
  '--default-branch', options['default-branch'], '--out', scriptPath], { encoding: 'utf8', timeout: 60000 })
if (launch.status !== 0) { process.stderr.write(launch.stderr || launch.stdout || 'launch failed\n'); process.exit(1) }
let source = readFileSync(scriptPath, 'utf8').replace(/^export const meta/m, 'const meta')
const inputMatch = source.match(/^const WAVE_ARGS = (.+)$/m)
const wave = JSON.parse(inputMatch[1])
// Only an Antigravity wave runs here: a Claude plan goes to claude-wave-runner.mjs.
if (wave.provider !== 'antigravity') {
  rmSync(options.out, { recursive: true, force: true })
  process.stderr.write(NAME + ': not an Antigravity wave (WAVE_ARGS has no provider "antigravity"); nothing launched\n')
  process.exit(1)
}
const plan = effectivePlan(options.plan, options.repo)
const scope = recoveryScope({ host: 'antigravity', repo: options.repo, base: options.base,
  waveNumber: Number(options.wave), wave: plan.waves.find(w => w.wave === Number(options.wave)), plan, markdown: readFileSync(options.plan, 'utf8') })
const recovery = options['resume-from'] ? readRecovery(options['resume-from'], scope) : null
// One more executor attempt for the tasks the resumed run rejected, with the
// coordinator's note. Refused before a model is launched or the receipt claimed.
let continuation = null
if (options['continue-note']) {
  try {
    const limits = plan.waves.find(w => w.wave === Number(options.wave))?.limits
    continuation = planContinuation(recovery, { notePath: options['continue-note'], userApproved: options['user-approved'] === true,
      maxAttempts: limits?.max_attempts ?? 6, maxModelCalls: limits?.max_model_calls ?? 24 })
  } catch (error) {
    rmSync(options.out, { recursive: true, force: true })
    process.stderr.write(NAME + ': ' + error.message + '\n')
    process.exit(2)
  }
  writeFileSync(join(options.out, 'continuation-note.md'), continuation.note + '\n', { mode: 0o600 })
  for (const [id, reason] of Object.entries(continuation.skipped)) process.stderr.write(NAME + ': continuation skips ' + id + ': ' + reason + '\n')
}
const continuationRan = new Set(), continuationReported = new Set()
// Build outputs shared between a task's checkouts (worktree.share_builds).
const shareBuilds = resolveWorktreeEnv(options.repo, planWithInherits(options.plan, options.repo)).shareBuilds
const executorWorktree = (id) => join(wave.repoPath, '.worktrees', 'wave-' + id)
// The sandbox reads the repository's git directory through this rule.
const commonDir = spawnSync('git', ['-C', options.repo, 'rev-parse', '--path-format=absolute', '--git-common-dir'], { encoding: 'utf8', timeout: 30000 })
const gitDir = commonDir.status === 0 && commonDir.stdout.trim() ? commonDir.stdout.trim() : undefined
// The executor's worktree is created before its first call and starts from a
// copy-on-write clone of the repository checkout's build outputs; the executor
// cannot create it, since git is read-only in its sandbox.
function prepareExecutorWorktree(id) {
  const worktree = executorWorktree(id)
  if (existsSync(worktree)) return
  const branchExists = spawnSync('git', ['-C', options.repo, 'show-ref', '--verify', '--quiet', 'refs/heads/wave/' + id]).status === 0
  if (branchExists) return
  const added = spawnSync('git', ['-C', options.repo, 'worktree', 'add', worktree, '-b', 'wave/' + id, wave.base], { encoding: 'utf8' })
  if (added.status !== 0) return
  // The runner makes the links: the sandboxed executor could create them but
  // not read their targets without the read rules below.
  try { applyLinks(options.repo, worktree, wave.worktree?.links || []) } catch (error) { log(id + ': ' + error.message) }
  if (shareBuilds !== 'off') seedBuildDirs(options.repo, worktree, { skip: wave.worktree?.links || [] })
}
// Paths outside a child's workspace that it must read: the targets of the
// worktree links, and for a review checkout that links the executor's build
// outputs, the executor's worktree.
const linkTargets = (wave.worktree?.links || []).map(link => join(options.repo, link))
if (recovery) {
  wave.recovery = Object.fromEntries(Object.entries(recovery.tasks).map(([id, saved]) => [id, { ...saved, report: recoveredReport(saved.report),
    ...(continuation?.tasks[id] ? { continuation: { note: continuation.tasks[id].note, verdicts: continuation.tasks[id].verdicts } } : {}) }]))
  source = source.replace(/^const WAVE_ARGS = .+$/m, () => 'const WAVE_ARGS = ' + JSON.stringify(wave))
}
const reports = Object.fromEntries(Object.entries(recovery?.tasks || {}).map(([id, t]) => [id, t.report]))
const children = recovery ? [...recovery.summary.children] : []
const factsCache = new Map(), latestFacts = new Map(), verificationCounts = new Map(), roleCounts = new Map()
// task id → { conversationId, model, effort } of the last accepted executor call.
const executorSessions = new Map()
// conversation id → the cumulative usage its envelope last reported.
const conversationUsage = new Map()
const usage = recovery ? { ...recovery.summary.usage } : { input: 0, cacheCreation: 0, cacheRead: 0, output: 0 }
const save = (path, value) => writeFileSync(path, JSON.stringify(value, null, 2) + '\n', { mode: 0o600 })
const log = text => process.stderr.write(NAME + ': ' + text + '\n')
const progress = createProgress(options.out, NAME)
const runStart = Date.now()
const ROLE_NAMES = { exec: 'executor call', judge: 'review' }
const USAGE_KEYS = ['input', 'cacheRead', 'output', 'thinking']
let active = 0
const waiters = []
async function slot() { if (active >= Number(options.jobs)) await new Promise(r => waiters.push(r)); else active++ }
function release() { const next = waiters.shift(); if (next) next(); else active-- }

// Verification only; model children go through runChild.
async function processRun(executable, argv, stdin, stdoutPath, stderrPath, cwd = options.repo) {
  const stdout = openSync(stdoutPath, 'w', 0o600), stderr = openSync(stderrPath, 'w', 0o600)
  try {
    return await new Promise(resolveRun => {
      const child = spawn(executable, argv, { cwd, env: process.env, detached: true, stdio: ['pipe', stdout, stderr] })
      // The worker leads its own process group: a runner that dies must not leave it running.
      const unguard = guardChild(child.pid)
      const kill = () => { try { process.kill(-child.pid, 'SIGKILL') } catch {} }
      child.once('error', () => { unguard(); resolveRun(false) })
      child.once('close', code => { kill(); unguard(); resolveRun(code === 0) })
      child.stdin.on('error', () => {})
      child.stdin.end(stdin)
    })
  } finally { closeSync(stdout); closeSync(stderr) }
}

// The runner's commit of the executor's work: nothing to commit commits nothing.
function commitExecutorWork(worktree, id, n) {
  const run = args => spawnSync('git', ['-C', worktree, ...args], { encoding: 'utf8', timeout: 60000 })
  const status = run(['status', '--porcelain'])
  if (status.status !== 0) return false
  if (status.stdout.trim() === '') return true
  return run(['add', '-A']).status === 0 && run(['commit', '-m', 'wave/' + id + ': executor attempt ' + n]).status === 0
}

async function agent(prompt, opts) {
  await slot()
  let checkout, execTask, accepted = false, stage, stageTask, stageStart, outcome
  try {
    const [role, id] = opts.label.split(':')
    if (role === 'exec') execTask = id
    const childRole = role === 'exec' ? 'exec' : 'judge'
    const countKey = childRole + ':' + id, n = (roleCounts.get(countKey) || 0) + 1
    roleCounts.set(countKey, n)
    const directory = join(options.out, id); mkdirSync(directory, { recursive: true })
    const prefix = join(directory, childRole + '-' + n)
    // A same-rung rework continues the executor's own conversation: only the
    // continuation is sent. Any other call starts a new conversation.
    const session = childRole === 'exec' ? executorSessions.get(id) : undefined
    const resumed = typeof opts.continuation === 'string' && opts.continuation !== ''
      && session !== undefined && session.model === opts.model && session.effort === opts.effort
    const input = resumed ? opts.continuation : prompt
    const entry = { task: id, role: childRole, model: opts.model, effort: opts.effort,
      prompt: prefix + '.prompt.md', result: prefix + '.result.json', stderr: prefix + '.stderr', ok: false,
      ...(resumed ? { resumed: true } : {}) }
    children.push(entry)
    let branchHead
    const git = args => {
      const r = spawnSync('git', ['-C', options.repo, ...args], { encoding: 'utf8', timeout: 30000 })
      if (r.status !== 0) throw new Error(r.stderr || 'git failed')
      return r.stdout.trim()
    }
    // A continued task starts from the pinned candidate; after its one
    // executor attempt the branch has moved on by design.
    if (recovery && !continuationRan.has(id)) candidate(options.repo, options.base, id, recovery.tasks[id].head)
    if (childRole === 'exec' && !recovery) prepareExecutorWorktree(id)
    if (childRole === 'exec' && continuation?.tasks[id] && !continuationRan.has(id)) {
      continuationRan.add(id)
      progress(id, 'continuation: one more attempt with the coordinator\'s note (' + continuation.tasks[id].approvedBy + ')')
    }
    if (childRole === 'judge') {
      branchHead = git(['rev-parse', '--verify', 'refs/heads/wave/' + id])
      if (latestFacts.get(id)?.verification?.head !== branchHead) return null
      // Named for removal only once git made it: a folder already at the path
      // is not this call's to delete.
      git(['worktree', 'add', '--detach', prefix + '.checkout', branchHead])
      checkout = prefix + '.checkout'
      applyLinks(options.repo, checkout, wave.worktree?.links || [])
      if (shareBuilds === 'executor') shareBuildDirs(executorWorktree(id), checkout, { repo: options.repo, skip: wave.worktree?.links || [] })
      else if (shareBuilds === 'repository') seedBuildDirs(options.repo, checkout, { skip: wave.worktree?.links || [] })
    }
    stage = (ROLE_NAMES[childRole] || childRole) + ' ' + n
    stageTask = id
    stageStart = Date.now()
    progress(id, stage + ' started (' + opts.model + ' ' + opts.effort + (resumed ? ', same conversation' : '') + ')')
    const child = await runChild({ agy, role: childRole, prompt: input, model: opts.model, effort: opts.effort,
      cwd: checkout || executorWorktree(id), outPrefix: prefix, schema: opts.schema,
      conversation: resumed ? session.conversationId : undefined,
      timeoutSec: Number(options['timeout-min']) * 60, gitDir,
      readRoots: [...linkTargets, ...(checkout && shareBuilds === 'executor' ? [executorWorktree(id)] : [])] })
    entry.seconds = (Date.now() - stageStart) / 1000
    // A resumed conversation reports its running total: count the difference.
    const before = resumed ? conversationUsage.get(session.conversationId) : undefined
    const counted = Object.fromEntries(USAGE_KEYS.map(key => [key, Math.max(0, child.usage[key] - (before?.[key] ?? 0))]))
    if (child.conversationId) {
      entry.conversationId = child.conversationId
      if (childRole === 'exec') conversationUsage.set(child.conversationId, child.usage)
    }
    usage.input += counted.input
    usage.cacheRead += counted.cacheRead
    // agy's output_tokens already contain the thinking tokens.
    usage.output += counted.output
    entry.usage = counted
    // Rejected answers still consumed tokens; account for reported usage before
    // deciding whether the child or artifact integrity permits acceptance.
    if (!child.ok) { entry.reason = child.reason; return null }
    if (checkout) {
      const status = spawnSync('git', ['-C', checkout, 'status', '--porcelain', '--untracked-files=all'], { encoding: 'utf8' })
      const head = spawnSync('git', ['-C', checkout, 'rev-parse', 'HEAD'], { encoding: 'utf8' })
      if (status.status !== 0 || status.stdout.trim() !== ''
        || head.status !== 0 || head.stdout.trim() !== branchHead
        || git(['rev-parse', 'refs/heads/wave/' + id]) !== branchHead) { entry.reason = 'checkout-changed'; return null }
    }
    const answer = child.answer
    if (opts.schema) {
      if (!answer || typeof answer.ok !== 'boolean' || !Array.isArray(answer.violations)
        || Object.keys(answer).sort().join(',') !== 'ok,remarks,violations'
        || !Array.isArray(answer.remarks) || answer.ok !== (answer.violations.length === 0)
        || answer.remarks.some(r => typeof r !== 'string')
        || answer.violations.some(v => !v || !['files', 'must_run', 'forbidden-move', 'report', 'environment'].includes(v.class)
          || typeof v.rule !== 'string' || typeof v.evidence !== 'string'
          || (['must_run', 'forbidden-move'].includes(v.class) && typeof v.satisfiable !== 'boolean'))) { entry.reason = 'verdict-shape'; return null }
    } else if (typeof answer !== 'string' || answer.trim() === '') { entry.reason = 'empty-answer'; return null }
    if (childRole === 'exec' && !commitExecutorWork(executorWorktree(id), id, n)) { entry.reason = 'commit-failed'; return null }
    entry.ok = true
    outcome = opts.schema ? verdictNote(answer) : 'finished'
    if (childRole === 'exec') {
      if (continuation?.tasks[id]) continuationReported.add(id)
      reports[id] = answer
      executorSessions.set(id, { conversationId: child.conversationId, model: opts.model, effort: opts.effort })
      accepted = true
    }
    return answer
  } finally {
    // A failed executor call forfeits its conversation: the policy's single
    // retry then starts fresh with the full rework prompt.
    if (execTask !== undefined && !accepted) executorSessions.delete(execTask)
    if (stage) progress(stageTask, stage + ' ' + (outcome ? 'finished' : 'failed') + ' in '
      + formatElapsed((Date.now() - stageStart) / 1000) + (outcome && outcome !== 'finished' ? ': ' + outcome : ''))
    if (checkout) {
      const removed = removeCheckout(options.repo, checkout)
      if (!removed.ok) log('review checkout not removed: ' + checkout + ': ' + removed.error)
    }
    release()
  }
}

async function verify(task, report) {
  const n = (verificationCounts.get(task.id) || 0) + 1; verificationCounts.set(task.id, n)
  const directory = join(options.out, task.id); mkdirSync(directory, { recursive: true })
  const prefix = join(directory, 'verification-' + n)
  const request = { repo: wave.repoPath, branch: 'wave/' + task.id, base: wave.base, contract: task.contract,
    ...(shareBuilds === 'executor' ? { shareFrom: executorWorktree(task.id) } : shareBuilds === 'repository' ? { seedFrom: wave.repoPath } : {}),
    links: wave.worktree?.links || [], report, cache: factsCache.get(task.id) || [], logDir: prefix + '.logs',
    timeoutMs: Number(options['timeout-min']) * 60000 }
  save(prefix + '.request.json', request)
  const verifyStart = Date.now()
  progress(task.id, 'checks started')
  // Separate process keeps long builds from blocking child timeouts and CLI IO.
  if (!await processRun(process.execPath, [join(here, 'mechanical-verify.mjs'), '--request', prefix + '.request.json',
    '--output', prefix + '.json'], '', prefix + '.stdout', prefix + '.stderr', options.repo)) throw new Error('verification failed: ' + prefix + '.stderr')
  progress(task.id, 'checks finished in ' + formatElapsed((Date.now() - verifyStart) / 1000))
  const { pipeline, ...facts } = JSON.parse(readFileSync(prefix + '.json', 'utf8'))
  factsCache.set(task.id, [pipeline])
  latestFacts.set(task.id, facts)
  return facts
}

const pipeline = (items, ...stages) => Promise.all(items.map(async item => {
  let result = item
  try { for (const stage of stages) result = await stage(result, item); return result }
  catch (error) { log(error.message); return null }
}))
const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor
let result
try {
  if (options.preflight === 'on' && !recovery) {
    const blocks = []
    progress('wave', 'preflight started')
    for (const task of wave.tasks) {
      const prefix = join(options.out, 'preflight-' + task.id)
      save(prefix + '.request.json', { pipelineOnly: true, repo: wave.repoPath, head: wave.base, base: wave.base,
        ...(shareBuilds !== 'off' ? { seedFrom: wave.repoPath } : {}),
        branch: 'base', contract: task.contract, links: wave.worktree?.links || [], logDir: prefix + '.logs', retryFailures: false,
        timeoutMs: Number(options['timeout-min']) * 60000 })
      if (!await processRun(process.execPath, [join(here, 'mechanical-verify.mjs'), '--request', prefix + '.request.json',
        '--output', prefix + '.json'], '', prefix + '.stdout', prefix + '.stderr', options.repo)) throw new Error('preflight failed: ' + prefix + '.stderr')
      const facts = JSON.parse(readFileSync(prefix + '.json', 'utf8'))
      const taskBlocks = facts.mustRun.filter(m => m.attempts.at(-1).exit !== 0)
        .map(m => detectEnvironmentBlock(m.attempts.at(-1).stdout + m.attempts.at(-1).stderr)).filter(Boolean)
      blocks.push(...taskBlocks.map(block => task.id + ': ' + block.line))
    }
    progress('wave', 'preflight ' + (blocks.length ? 'blocked' : 'finished'))
    if (blocks.length) throw new Error('environment-blocked: ' + blocks.join('; '))
  }
  if (recovery) claimRecovery(recovery, join(options.out, 'summary.json'))
  result = await new AsyncFunction('agent', 'pipeline', 'phase', 'log', 'args', 'verify', source)(agent, pipeline, () => {}, log, wave, verify)
} catch (error) { result = { status: 'error', errors: [error.message], tasks: [] } }
// A model cannot overrule red mechanical facts with an ok:true verdict.
for (const task of result.tasks) {
  const facts = latestFacts.get(task.id)
  const currentHead = spawnSync('git', ['-C', options.repo, 'rev-parse', '--verify', 'refs/heads/wave/' + task.id],
    { encoding: 'utf8', timeout: 30000 })
  if (task.status === 'ok' && (!facts || !facts.branchHasCommits || facts.forbiddenPaths.length
    || facts.mustRun.some(m => m.exit !== 0) || currentHead.status !== 0
    || currentHead.stdout.trim() !== facts.verification.head)) {
    task.status = 'failed'; result.status = 'partial'
    result.errors.push('mechanical checks still fail for ' + task.id)
  }
}
const shellQuote = value => /^[A-Za-z0-9_@%+=:,.\/-]+$/.test(value) ? value : "'" + value.replaceAll("'", "'\\''") + "'"
const afterIntegration = result.tasks.some(task => task.status === 'ok')
  ? ['node', join(here, 'wave-cleanup.mjs'), '--repo', options.repo, '--plan', resolve(options.plan),
    '--wave', options.wave, '--summary', join(options.out, 'summary.json')].map(part => shellQuote(String(part))).join(' ')
  : undefined
for (const task of result.tasks) progress(task.id, task.status === 'ok' ? 'accepted' : 'stopped (' + task.status + ')')
progress('wave', 'finished: ' + result.status)
const summary = { ...result, wallSeconds: (Date.now() - runStart) / 1000, children, usage,
  recovery: makeRecoveryReceipt(scope, children, reports, continuationCounts(recovery, continuationReported)),
  ...(recovery ? { previousSummary: recovery.path } : {}),
  ...(continuation ? { continuation: continuationRecord(continuation, join(options.out, 'continuation-note.md')) } : {}), ...(afterIntegration ? { afterIntegration } : {}) }
save(join(options.out, 'summary.json'), summary)
console.log(JSON.stringify({ status: summary.status, tasks: summary.tasks.map(({ id, status, branch }) => ({ id, status, branch })),
  errors: summary.errors, modelCalls: children.length, summaryPath: join(options.out, 'summary.json'),
  ...(afterIntegration ? { afterIntegration } : {}) }))
process.exitCode = summary.status === 'done' ? 0 : 1
