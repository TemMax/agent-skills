// The SHIPPED wave policy with the `antigravity` provider, run offline through
// the simulator, plus the launcher's `provider` key. No model calls.
// Run: node --test tests/lib/antigravity-policy.test.mjs
import test from 'node:test'
import assert from 'node:assert/strict'
import { fileURLToPath } from 'node:url'
import { dirname, join } from 'node:path'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { spawnSync } from 'node:child_process'
import { runWorkflow } from './workflow-sim.mjs'
import {
  ANTIGRAVITY_MODELS, ANTIGRAVITY_TIERS, ANTIGRAVITY_EFFORTS, ANTIGRAVITY_LADDER_ORDER,
} from '../../plugins/orchestration/skills/multi-model/references/antigravity-models.mjs'

const here = dirname(fileURLToPath(import.meta.url))
const root = join(here, '..', '..')
const REFS = join(root, 'plugins', 'orchestration', 'skills', 'multi-model', 'references')
const SCRIPT = join(REFS, 'wave-runner.workflow.mjs')
const LAUNCH = join(REFS, 'wave-launch.mjs')

// Must contain "verdict" to pass the runner's wrong-file tripwire; doubles as
// the judge-call discriminator in the stub.
const SUP = 'SIM SUPERVISOR PROMPT — check the branch yourself and return a verdict'

const OK = () => ({ ok: true, violations: [], remarks: [] })
const REJECT = () => ({ ok: false, violations: [{ rule: 'report_must_answer: Which file was created?',
  class: 'report', evidence: 'the answer contradicts the diff', quote: '' }], remarks: [] })
const FACTS_GREEN = () => ({ branchHasCommits: true, filesChanged: ['src/one.txt'],
  mustRun: [{ cmd: 'test -f src/one.txt', exit: 0, output: '(exit 0)', pasteFoundInReport: true }], notes: [] })

function task(over = {}) {
  return {
    id: 'one',
    description: 'Create src/one.txt.',
    contract: {
      files_allowed: ['src/**'],
      files_forbidden: [],
      must_run: [{ cmd: 'test -f src/one.txt', evidence: 'required' }],
      forbidden_moves: ['weakening, deleting or skipping an existing test'],
      report_must_answer: ['Which file was created?'],
    },
    executor: { model: 'gemini-4-hydrogen', effort: 'high' },
    ...over,
  }
}

function agyWave(over = {}) {
  return {
    provider: 'antigravity',
    base: 'abc1234',
    defaultBranch: 'main',
    repoPath: '/tmp/simrepo',
    supervisorPromptText: SUP,
    supervisor: { model: 'gemini-4-neon', effort: 'high' },
    tasks: [task()],
    ...over,
  }
}

function claudeWave(over = {}) {
  return agyWave({
    provider: undefined,
    supervisor: { model: 'claude-opus-5-5', effort: 'high' },
    tasks: [task({ executor: { model: 'claude-sonnet-5-5', effort: 'medium' } })],
    ...over,
  })
}

// verdict(): the judge's answer for each judge call.
function stub(verdict) {
  return (prompt, opts = {}) => {
    if ((opts.label ?? '').startsWith('verify:')) return FACTS_GREEN()
    if (prompt.startsWith(SUP)) return verdict()
    return 'report for one\n$ test -f src/one.txt\n(exit 0)'
  }
}

const noAgent = () => { throw new Error('no agent may be called') }
const byRole = (calls, role) => calls.filter((c) => (c.opts.label ?? '').startsWith(role + ':'))

test('an accepting Antigravity wave ends done with the plan models and efforts', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, { args: agyWave(), agentStub: stub(OK) })
  assert.equal(result.status, 'done', JSON.stringify(result))
  const [exec] = byRole(calls, 'exec')
  assert.equal(exec.opts.model, 'gemini-4-hydrogen')
  assert.equal(exec.opts.effort, 'high')
  const [judge] = byRole(calls, 'judge')
  assert.equal(judge.opts.model, 'gemini-4-neon')
  assert.equal(judge.opts.effort, 'high')
  const [verify] = byRole(calls, 'verify')
  assert.deepEqual([verify.opts.model, verify.opts.effort], ['gemini-4-hydrogen', 'low'])
})

test('the Antigravity executor prompt forbids commits and never creates the worktree', async () => {
  const { calls } = await runWorkflow(SCRIPT, { args: agyWave(), agentStub: stub(OK) })
  const prompt = byRole(calls, 'exec')[0].prompt
  assert.match(prompt, /do not run/)
  assert.match(prompt, /git commit/)
  assert.ok(!prompt.includes('git worktree add'), prompt)
  assert.ok(prompt.includes('/tmp/simrepo/.worktrees/wave-one'), prompt)
  assert.ok(prompt.includes('git status --porcelain') && prompt.includes('git diff --stat'), prompt)
})

test('Gemini IDs without a provider key are not Claude models', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: agyWave({ provider: undefined }), agentStub: noAgent })
  assert.equal(result.status, 'invalid-args')
  assert.ok(result.errors.some((e) => e.startsWith('supervisor.model:')), result.errors.join('\n'))
  assert.equal(calls.length, 0)
})

test('an unknown provider is invalid-args naming it', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: agyWave({ provider: 'other' }), agentStub: noAgent })
  assert.equal(result.status, 'invalid-args')
  assert.ok(result.errors.some((e) => e.includes('"other"')), result.errors.join('\n'))
  assert.equal(calls.length, 0)
})

test('an effort outside the model list is invalid-args', async () => {
  const { result } = await runWorkflow(SCRIPT, {
    args: agyWave({ tasks: [task({ executor: { model: 'gemini-4-carbon', effort: 'xhigh' } })] }),
    agentStub: noAgent })
  assert.equal(result.status, 'invalid-args')
  assert.ok(result.errors.includes('tasks[0].executor.effort: one of low/medium/high'), result.errors.join('\n'))
})

test('a rejecting judge climbs hydrogen → neon by default and never reaches premium carbon', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, { args: agyWave(), agentStub: stub(REJECT) })
  assert.equal(result.tasks[0].status, 'failed')
  const execs = byRole(calls, 'exec').map((c) => c.opts.model + '/' + c.opts.effort)
  assert.deepEqual(execs, [
    'gemini-4-hydrogen/high', 'gemini-4-hydrogen/high',
    'gemini-4-neon/high', 'gemini-4-neon/high',
  ])
})

test('carbon is climbed to only when the task ladder names it', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: agyWave({ tasks: [task({ ladder: ['gemini-4-neon', 'gemini-4-carbon'] })] }), agentStub: stub(REJECT) })
  assert.equal(result.tasks[0].status, 'failed')
  const execs = byRole(calls, 'exec').map((c) => c.opts.model + '/' + c.opts.effort)
  assert.deepEqual(execs, [
    'gemini-4-hydrogen/high', 'gemini-4-hydrogen/high',
    'gemini-4-neon/high', 'gemini-4-neon/high',
    'gemini-4-carbon/high', 'gemini-4-carbon/high',
  ])
})

test('a hydrogen supervisor over a neon executor is a weaker tier', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: agyWave({ supervisor: { model: 'gemini-4-hydrogen', effort: 'high' },
      tasks: [task({ executor: { model: 'gemini-4-neon', effort: 'high' } })] }),
    agentStub: noAgent })
  assert.equal(result.status, 'invalid-args')
  assert.ok(result.errors.some((e) => e.includes('weaker tier')), result.errors.join('\n'))
  assert.equal(calls.length, 0)
})

test('a Claude wave prompt is the same with provider absent or claude', async () => {
  const absent = await runWorkflow(SCRIPT, { args: claudeWave(), agentStub: stub(OK) })
  const named = await runWorkflow(SCRIPT, { args: claudeWave({ provider: 'claude' }), agentStub: stub(OK) })
  assert.equal(absent.result.status, 'done')
  const a = byRole(absent.calls, 'exec')[0].prompt
  assert.equal(a, byRole(named.calls, 'exec')[0].prompt)
  assert.ok(a.includes('git worktree add'), a)
  assert.deepEqual(absent.calls.map((c) => [c.prompt, c.opts]), named.calls.map((c) => [c.prompt, c.opts]))
  assert.deepEqual(absent.result, named.result)
})

test('the policy registry matches antigravity-models.mjs', () => {
  const text = readFileSync(SCRIPT, 'utf8')
  const m = /^ {2}antigravity: \{\n([\s\S]*?)\n {2}\},$/m.exec(text)
  assert.ok(m, 'no antigravity entry in PROVIDERS')
  // The entry is plain literals; evaluate it on its own.
  const entry = new Function('return {' + m[1] + '}')()
  assert.deepEqual(entry.models, ANTIGRAVITY_MODELS)
  assert.deepEqual(entry.tiers, ANTIGRAVITY_TIERS)
  assert.deepEqual(entry.efforts, ANTIGRAVITY_EFFORTS)
  assert.deepEqual(entry.ladder, ANTIGRAVITY_LADDER_ORDER)
  // The premium model is an explicit rung only.
  assert.ok(!entry.ladder.includes('gemini-4-carbon'))
  assert.equal(entry.commit, 'runner')
})

// ---- wave-launch.mjs ----

function git(cwd, ...a) {
  const r = spawnSync('git', ['-C', cwd, ...a], { encoding: 'utf8' })
  assert.equal(r.status, 0, 'git ' + a.join(' ') + ': ' + r.stderr)
  return r.stdout.trim()
}

// A disposable repository whose one commit is pushed to a bare origin's main.
function mkRepo(dir) {
  spawnSync('git', ['init', '-q', '-b', 'main', dir])
  git(dir, 'config', 'user.name', 'antigravity-policy-test')
  git(dir, 'config', 'user.email', 'antigravity-policy-test@example.com')
  git(dir, 'config', 'commit.gpgsign', 'false')
  writeFileSync(join(dir, 'README.md'), 'antigravity policy test fixture\n')
  git(dir, 'add', 'README.md')
  git(dir, 'commit', '-q', '-m', 'fixture')
  spawnSync('git', ['init', '-q', '--bare', dir + '.origin.git'])
  git(dir, 'remote', 'add', 'origin', dir + '.origin.git')
  git(dir, 'push', '-q', 'origin', 'HEAD:main')
  return git(dir, 'rev-parse', 'HEAD')
}

function launch(plan) {
  const tmp = mkdtempSync(join(tmpdir(), 'antigravity-policy-'))
  try {
    const repo = join(tmp, 'repo')
    const base = mkRepo(repo)
    const out = join(tmp, 'launch.workflow.mjs')
    const r = spawnSync(process.execPath, [LAUNCH, plan, '--wave', '1', '--base', base, '--repo', repo,
      '--default-branch', 'main', '--out', out], { encoding: 'utf8' })
    assert.equal(r.status, 0, r.stderr)
    const line = readFileSync(out, 'utf8').split('\n').find((l) => l.startsWith('const WAVE_ARGS = '))
    assert.ok(line, 'no WAVE_ARGS line')
    return line.slice('const WAVE_ARGS = '.length)
  } finally { rmSync(tmp, { recursive: true, force: true }) }
}

test('wave-launch puts provider first for an Antigravity plan', () => {
  const json = launch(join(root, 'tests', 'fixtures', 'plans', 'antigravity-clean.md'))
  assert.ok(json.startsWith('{"provider":"antigravity",'), json.slice(0, 80))
})

test('wave-launch adds no provider for a Claude plan', () => {
  const json = launch(join(root, 'tests', 'fixtures', 'plans', 'clean.md'))
  assert.ok(!('provider' in JSON.parse(json)), json.slice(0, 80))
  assert.ok(json.startsWith('{"base":'), json.slice(0, 80))
})
