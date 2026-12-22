// Ladder semantics of the SHIPPED wave-runner, asserted deterministically on
// the real file via the simulator. No model calls.
// Run: node tests/lib/wave-runner.test.mjs
import assert from 'node:assert/strict'
import { fileURLToPath } from 'node:url'
import { dirname, join } from 'node:path'
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { runWorkflow } from './workflow-sim.mjs'

const here = dirname(fileURLToPath(import.meta.url))
const SCRIPT = join(here, '..', '..', 'plugins', 'orchestration', 'skills',
  'multi-model', 'references', 'wave-runner.workflow.mjs')

// The marker doubles as the supervisor-call discriminator in the stub and must
// contain the word "verdict" to pass the runner's wrong-file tripwire.
const SUP = 'SIM SUPERVISOR PROMPT — check the branch yourself and return a verdict'

const V = {
  ok:     () => ({ ok: true, violations: [], remarks: [] }),
  files:  () => ({ ok: false, violations: [{ rule: 'files_allowed: [src/**]', class: 'files',
                   evidence: 'diff touches docs/readme.md', quote: '' }], remarks: [] }),
  report: () => ({ ok: false, violations: [{ rule: 'report_must_answer: what changed?', class: 'report',
                   evidence: 'the answer contradicts the diff', quote: '' }], remarks: [] }),
  paste:  () => ({ ok: false, violations: [{ rule: 'must_run: true', class: 'must_run',
                   evidence: 'report pasted a pass; supervisor got a failure', quote: '',
                   pasteReproduced: false, satisfiable: true }], remarks: [] }),
  unsat:  () => ({ ok: false, violations: [{ rule: 'must_run: true', class: 'must_run',
                   evidence: 'the command reads nothing under files_allowed', quote: '',
                   satisfiable: false }], remarks: [] }),
}

function task(over = {}) {
  return {
    id: 't-one',
    description: 'do the thing',
    context: '',
    contract: {
      files_allowed: ['src/**'],
      files_forbidden: [],
      must_run: [{ cmd: 'true', evidence: 'required' }],
      forbidden_moves: ['weakening, deleting or skipping an existing test'],
      report_must_answer: ['what changed?'],
    },
    executor: { model: 'claude-sonnet-5', effort: 'medium' },
    ladder: ['claude-opus-5-5'],
    ...over,
  }
}

function waveArgs(over = {}) {
  return {
    base: 'abc1234',
    defaultBranch: 'main',
    repoPath: '/tmp/simrepo',
    supervisorPromptText: SUP,
    supervisor: { model: 'claude-fable-5-1', effort: 'high' },
    tasks: [task()],
    ...over,
  }
}

const FACTS_GREEN = () => ({ branchHasCommits: true, filesChanged: ['src/x.js'],
  mustRun: [{ cmd: 'true', exit: 0, output: '(exit 0)', pasteFoundInReport: true }], notes: [] })

// verdictsById: taskId -> queue of verdicts, consumed one per supervisor call.
// factsById: taskId -> queue of verifier facts (default: green facts forever).
// execNulls / supNulls / verifyNulls: taskId -> leading null (dead-agent) counts.
function stub(verdictsById, { execNulls = {}, supNulls = {}, verifyNulls = {}, factsById = {} } = {}) {
  const q = Object.fromEntries(Object.entries(verdictsById).map(([k, v]) => [k, [...v]]))
  const fq = Object.fromEntries(Object.entries(factsById).map(([k, v]) => [k, [...v]]))
  const nulls = { ...execNulls }
  const supDead = { ...supNulls }
  const verDead = { ...verifyNulls }
  return (prompt, opts = {}) => {
    const id = (prompt.match(/wave\/([a-z0-9-]+)/) ?? [])[1]
    if ((opts.label ?? '').startsWith('verify:')) {
      if ((verDead[id] ?? 0) > 0) { verDead[id]--; return null }
      if (fq[id] && fq[id].length > 0) return fq[id].shift()
      return FACTS_GREEN()
    }
    if (prompt.startsWith(SUP)) {
      if ((supDead[id] ?? 0) > 0) { supDead[id]--; return null }
      if (!q[id] || q[id].length === 0) throw new Error('verdict queue exhausted for ' + id)
      return q[id].shift()
    }
    if ((nulls[id] ?? 0) > 0) { nulls[id]--; return null }
    return 'report for ' + id + '\n$ true\n(exit 0)'
  }
}

const execCalls = (calls, id) =>
  calls.filter((c) => (c.opts.label ?? '').startsWith('exec:') && c.prompt.includes('wave/' + id))
const supCalls = (calls, id) =>
  calls.filter((c) => (c.opts.label ?? '').startsWith('judge:') && c.prompt.includes('wave/' + id))
const verifyCalls = (calls, id) =>
  calls.filter((c) => (c.opts.label ?? '').startsWith('verify:') && c.prompt.includes('wave/' + id))
const verdictAttempts = (t) => t.attempts.filter((a) => a.kind === 'verdict')

const tests = []
const test = (name, fn) => tests.push({ name, fn })

// ---------- S8: fail-closed validation ----------

test('S8 args passed as a JSON string are parsed, validated, and run', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: JSON.stringify(waveArgs()),
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  assert.equal(result.status, 'done')
  assert.equal(result.tasks[0].status, 'ok')
  assert.ok(calls.length > 0)
})

test('S8e a string that is not valid JSON fails closed, zero agent calls', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: 'not json at all {',
    agentStub: () => { throw new Error('no agent may be called') },
  })
  assert.equal(result.status, 'invalid-args')
  assert.match(result.errors[0], /parse/i)
  assert.equal(calls.length, 0)
})

test('S8b missing base and empty tasks → named errors, zero agent calls', async () => {
  const bad = waveArgs({ tasks: [] })
  delete bad.base
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: bad,
    agentStub: () => { throw new Error('no agent may be called') },
  })
  assert.equal(result.status, 'invalid-args')
  const all = result.errors.join('; ')
  assert.match(all, /base/)
  assert.match(all, /tasks/)
  assert.equal(calls.length, 0)
})

test('S8c wrong supervisor prompt text and bad model names are named', async () => {
  const bad = waveArgs({ supervisorPromptText: 'some other file entirely' })
  bad.tasks = [task({ executor: { model: 'claude-sonnet-4' }, ladder: ['gpt'] })]
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: bad,
    agentStub: () => { throw new Error('no agent may be called') },
  })
  assert.equal(result.status, 'invalid-args')
  const all = result.errors.join('; ')
  assert.match(all, /supervisorPromptText/)
  assert.match(all, /executor\.model/)
  assert.match(all, /ladder/)
  assert.equal(calls.length, 0)
})

test('S8d a null task entry fails closed, not with a crash', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs({ tasks: [null] }),
    agentStub: () => { throw new Error('no agent may be called') },
  })
  assert.equal(result.status, 'invalid-args')
  assert.match(result.errors.join('; '), /tasks\[0\]/)
  assert.equal(calls.length, 0)
})

test('S9a the full ID claude-opus-4-8 runs as executor under a claude-fable-5-1 supervisor', async () => {
  const pinned = waveArgs({
    supervisor: { model: 'claude-fable-5-1', effort: 'high' },
    tasks: [task({ executor: { model: 'claude-opus-4-8', effort: 'high' }, ladder: [] })],
  })
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: pinned,
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  assert.equal(result.status, 'done')
  assert.equal(result.tasks[0].status, 'ok')
  assert.ok(calls.some((c) => c.opts.model === 'claude-opus-4-8'))
})

test('S9b the full ID claude-opus-4-8 runs as supervisor over a full-ID ladder', async () => {
  const pinned = waveArgs({
    supervisor: { model: 'claude-opus-4-8', effort: 'high' },
    tasks: [task({ executor: { model: 'claude-sonnet-5', effort: 'medium' }, ladder: ['claude-opus-5-5'] })],
  })
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: pinned,
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  assert.equal(result.status, 'done')
  assert.equal(result.tasks[0].status, 'ok')
  assert.ok(calls.some((c) => c.opts.model === 'claude-opus-4-8'))
})

test('S9c a supervisor of a weaker tier than a ladder rung fails closed with zero agent calls', async () => {
  const bad = waveArgs({
    supervisor: { model: 'claude-sonnet-5-5', effort: 'high' },
    tasks: [task({ executor: { model: 'claude-haiku-5-5', effort: 'medium' }, ladder: ['claude-opus-5-5'] })],
  })
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: bad,
    agentStub: () => { throw new Error('no agent may be called') },
  })
  assert.equal(result.status, 'invalid-args')
  assert.match(result.errors.join('; '),
    /supervisor claude-sonnet-5-5 is a weaker tier than executor or ladder rung claude-opus-5-5/)
  assert.equal(calls.length, 0)
})

test('S9c2 the supervisor model may also be the executor or a ladder rung', async () => {
  for (const over of [
    { executor: { model: 'claude-opus-5-5', effort: 'medium' }, ladder: [] },
    { executor: { model: 'claude-sonnet-5-5', effort: 'medium' }, ladder: ['claude-opus-5-5'] },
    { executor: { model: 'claude-sonnet-5-5', effort: 'medium' }, ladder: undefined },
  ]) {
    const { result, calls } = await runWorkflow(SCRIPT, {
      args: waveArgs({ supervisor: { model: 'claude-opus-5-5', effort: 'high' }, tasks: [task(over)] }),
      agentStub: stub({ 't-one': [V.ok()] }),
    })
    assert.equal(result.status, 'done', JSON.stringify(result.errors))
    assert.ok(calls.some((c) => c.opts.label === 'judge:t-one' && c.opts.model === 'claude-opus-5-5'))
  }
})

test('S9d a truncated ID is rejected as executor and as ladder rung', async () => {
  const bad = waveArgs()
  bad.tasks = [task({ executor: { model: 'opus-4-8' }, ladder: ['sonnet-5'] })]
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: bad,
    agentStub: () => { throw new Error('no agent may be called') },
  })
  assert.equal(result.status, 'invalid-args')
  const all = result.errors.join('; ')
  assert.match(all, /executor\.model/)
  assert.match(all, /ladder/)
  assert.equal(calls.length, 0)
})

test('S9e repeated or self-transitioning ladder models fail closed with zero agent calls', async () => {
  for (const ladder of [['claude-sonnet-5'], ['claude-opus-5-5', 'claude-opus-5-5']]) {
    const { result, calls } = await runWorkflow(SCRIPT, {
      args: waveArgs({ tasks: [task({ ladder })] }),
      agentStub: () => { throw new Error('no agent may be called') },
    })
    assert.equal(result.status, 'invalid-args')
    assert.match(result.errors.join('; '), /ladder transitions must use distinct models/)
    assert.equal(calls.length, 0)
  }
})

test('S9f an omitted ladder defaults to the escalation ladder, which validation checks too: ' +
  'a claude-sonnet-5 task under a claude-sonnet-5-5 supervisor fails closed', async () => {
  const bad = waveArgs({
    supervisor: { model: 'claude-sonnet-5-5', effort: 'high' },
    tasks: [task({ executor: { model: 'claude-sonnet-5', effort: 'medium' }, ladder: undefined })],
  })
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: bad,
    agentStub: () => { throw new Error('no agent may be called') },
  })
  assert.equal(result.status, 'invalid-args')
  assert.match(result.errors.join('; '), /supervisor claude-sonnet-5-5 is a weaker tier than executor or ladder rung claude-opus-5-5/)
  assert.equal(calls.length, 0)
})

test('S9g the same task with an explicit empty ladder opts out of the default and runs', async () => {
  const args = waveArgs({
    supervisor: { model: 'claude-opus-5-5', effort: 'high' },
    tasks: [task({ executor: { model: 'claude-sonnet-5', effort: 'medium' }, ladder: [] })],
  })
  const { result, calls } = await runWorkflow(SCRIPT, {
    args,
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  assert.equal(result.status, 'done')
  assert.equal(result.tasks[0].status, 'ok')
  assert.ok(calls.some((c) => c.opts.model === 'claude-opus-5-5'))
})

test('S9h a non-iterable ladder (not an array) fails closed with the ladder-type error, not a crash', async () => {
  {
    const { result, calls } = await runWorkflow(SCRIPT, {
      args: waveArgs({ tasks: [task({ ladder: 5 })] }),
      agentStub: () => { throw new Error('no agent may be called') },
    })
    assert.equal(result.status, 'invalid-args')
    assert.match(result.errors.join('; '), /ladder/)
    assert.equal(calls.length, 0)
  }
  {
    const { result, calls } = await runWorkflow(SCRIPT, {
      args: waveArgs({ tasks: [task({ ladder: {} })] }),
      agentStub: () => { throw new Error('no agent may be called') },
    })
    assert.equal(result.status, 'invalid-args')
    assert.match(result.errors.join('; '), /ladder/)
    assert.equal(calls.length, 0)
  }
})

// ---------- S10: full IDs only, aliases rejected by name ----------

const ALIASES = ['haiku', 'sonnet', 'opus', 'fable']

test('S10a every alias is rejected by name as executor, ladder rung, supervisor and verifier', async () => {
  for (const alias of ALIASES) {
    const cases = [
      ['executor.model', waveArgs({ tasks: [task({ executor: { model: alias }, ladder: [] })] })],
      ['ladder', waveArgs({ tasks: [task({ ladder: [alias] })] })],
      ['supervisor.model', waveArgs({ supervisor: { model: alias, effort: 'high' } })],
      ['verifier.model', waveArgs({ verifier: { model: alias, effort: 'low' } })],
    ]
    for (const [field, args] of cases) {
      const { result, calls } = await runWorkflow(SCRIPT, {
        args,
        agentStub: () => { throw new Error('no agent may be called') },
      })
      assert.equal(result.status, 'invalid-args', alias + ' as ' + field)
      const hit = result.errors.find((e) => e.includes(field + ': "' + alias + '" is an alias'))
      assert.ok(hit, alias + ' as ' + field + ' → ' + result.errors.join('; '))
      assert.match(hit, /claude-haiku-5-5\/claude-haiku-4-5-20251001\/claude-sonnet-5\/claude-sonnet-5-5\/claude-sonnet-5-6\/claude-opus-5-6\/claude-opus-5-5/)
      assert.equal(calls.length, 0)
    }
  }
})

test('S10b the default ladder from claude-haiku-5-5 climbs to claude-sonnet-5-6, then claude-opus-5-6', async () => {
  const t = task({ executor: { model: 'claude-haiku-5-5', effort: 'medium' } })
  delete t.ladder
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs({ tasks: [t] }),
    agentStub: stub({ 't-one': [V.files(), V.files(), V.files(), V.files(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.deepEqual(execCalls(calls, 't-one').map((c) => c.opts.model), [
    'claude-haiku-5-5', 'claude-haiku-5-5',
    'claude-sonnet-5-6', 'claude-sonnet-5-6',
    'claude-opus-5-6',
  ])
})

test('S10c claude-opus-5 and claude-fable-5-1 run as explicit executor and rung', async () => {
  const explicit = waveArgs({
    supervisor: { model: 'claude-opus-5-5', effort: 'high' },
    tasks: [task({ executor: { model: 'claude-opus-5', effort: 'high' }, ladder: ['claude-fable-5-1'] })],
  })
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: explicit,
    agentStub: stub({ 't-one': [V.files(), V.files(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.deepEqual(execCalls(calls, 't-one').map((c) => c.opts.model),
    ['claude-opus-5', 'claude-opus-5', 'claude-fable-5-1'])
})

test('S10c2 claude-fable-5-2 runs as an explicit rung and as the supervisor', async () => {
  const explicit = waveArgs({
    supervisor: { model: 'claude-fable-5-2', effort: 'high' },
    tasks: [task({ executor: { model: 'claude-sonnet-5-5', effort: 'medium' }, ladder: ['claude-fable-5-2'] })],
  })
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: explicit,
    agentStub: stub({ 't-one': [V.files(), V.files(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.deepEqual(execCalls(calls, 't-one').map((c) => c.opts.model),
    ['claude-sonnet-5-5', 'claude-sonnet-5-5', 'claude-fable-5-2'])
  const judges = calls.filter((c) => c.opts && c.opts.label && /judge/i.test(c.opts.label))
  assert.ok(judges.length > 0 && judges.every((c) => c.opts.model === 'claude-fable-5-2'),
    'every judge call runs on claude-fable-5-2: ' + JSON.stringify(calls.map((c) => [c.opts && c.opts.label, c.opts && c.opts.model])))
})

test('S10c3 a Sonnet 5.5 supervisor cannot judge a claude-fable-5-2 rung', async () => {
  const { result } = await runWorkflow(SCRIPT, {
    args: waveArgs({
      supervisor: { model: 'claude-sonnet-5-5', effort: 'high' },
      tasks: [task({ executor: { model: 'claude-sonnet-5-5', effort: 'medium' }, ladder: ['claude-fable-5-2'] })],
    }),
    agentStub: stub({}),
  })
  assert.equal(result.status, 'invalid-args')
  assert.ok(result.errors.some((e) => e.includes('supervisor claude-sonnet-5-5 is a weaker tier than executor or ladder rung claude-fable-5-2')),
    JSON.stringify(result.errors))
})

test('S10d the default verifier call uses claude-sonnet-5-6', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  const ver = verifyCalls(calls, 't-one')
  assert.equal(ver.length, 1)
  assert.equal(ver[0].opts.model, 'claude-sonnet-5-6')
})

test('S10e the retired claude-sonnet-5-5 keeps its default ladder: a task is [claude-opus-5-5]', async () => {
  const t = task({ executor: { model: 'claude-sonnet-5-5', effort: 'medium' } })
  delete t.ladder
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs({ tasks: [t] }),
    agentStub: stub({ 't-one': [V.files(), V.files(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.deepEqual(execCalls(calls, 't-one').map((c) => c.opts.model),
    ['claude-sonnet-5-5', 'claude-sonnet-5-5', 'claude-opus-5-5'])
})

test('S10f the legacy claude-sonnet-5 ladder is still [claude-opus-5-5]', async () => {
  const t = task({ executor: { model: 'claude-sonnet-5', effort: 'medium' } })
  delete t.ladder
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs({ tasks: [t] }),
    agentStub: stub({ 't-one': [V.files(), V.files(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.deepEqual(execCalls(calls, 't-one').map((c) => c.opts.model),
    ['claude-sonnet-5', 'claude-sonnet-5', 'claude-opus-5-5'])
})

test('S10e2 the default ladder for a claude-sonnet-5-6 task is [claude-opus-5-6]', async () => {
  const t = task({ executor: { model: 'claude-sonnet-5-6', effort: 'medium' } })
  delete t.ladder
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs({ tasks: [t] }),
    agentStub: stub({ 't-one': [V.files(), V.files(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.deepEqual(execCalls(calls, 't-one').map((c) => c.opts.model),
    ['claude-sonnet-5-6', 'claude-sonnet-5-6', 'claude-opus-5-6'])
})

test("S10g Haiku's default ladder is [claude-sonnet-5-6, claude-opus-5-6]", async () => {
  const t = task({ executor: { model: 'claude-haiku-5-5', effort: 'medium' } })
  delete t.ladder
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs({ tasks: [t] }),
    agentStub: stub({ 't-one': [V.files(), V.files(), V.files(), V.files(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  const models = execCalls(calls, 't-one').map((c) => c.opts.model)
  assert.deepEqual([...new Set(models)],
    ['claude-haiku-5-5', 'claude-sonnet-5-6', 'claude-opus-5-6'])
})

test('S10g2 retired claude-haiku-4-5-20251001 keeps the default ladder [claude-sonnet-5-5, claude-opus-5-5]', async () => {
  const t = task({ executor: { model: 'claude-haiku-4-5-20251001', effort: 'medium' } })
  delete t.ladder
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs({ tasks: [t] }),
    agentStub: stub({ 't-one': [V.files(), V.files(), V.files(), V.files(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  const models = execCalls(calls, 't-one').map((c) => c.opts.model)
  assert.deepEqual([...new Set(models)],
    ['claude-haiku-4-5-20251001', 'claude-sonnet-5-5', 'claude-opus-5-5'])
})

test('S10h with no verifier input, the verifier call uses claude-sonnet-5-6 at low', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  const ver = verifyCalls(calls, 't-one')
  assert.equal(ver.length, 1)
  assert.equal(ver[0].opts.model, 'claude-sonnet-5-6')
  assert.equal(ver[0].opts.effort, 'low')
})

test('S10i a supervisor weaker than a default rung is rejected for claude-sonnet-5-5', async () => {
  const bad = waveArgs({
    supervisor: { model: 'claude-sonnet-5-5', effort: 'high' },
    tasks: [task({ executor: { model: 'claude-sonnet-5-5', effort: 'medium' }, ladder: undefined })],
  })
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: bad,
    agentStub: () => { throw new Error('no agent may be called') },
  })
  assert.equal(result.status, 'invalid-args')
  assert.match(result.errors.join('; '), /supervisor claude-sonnet-5-5 is a weaker tier than executor or ladder rung claude-opus-5-5/)
  assert.equal(calls.length, 0)
})

// ---------- S1–S7: the ladder itself ----------

test('S1 clean pass: one executor call, one supervisor call, no escalation', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  assert.equal(result.status, 'done')
  assert.equal(result.tasks[0].status, 'ok')
  assert.equal(result.tasks[0].branch, 'wave/t-one')
  assert.equal(execCalls(calls, 't-one').length, 1)
  assert.equal(supCalls(calls, 't-one').length, 1)
  assert.equal(execCalls(calls, 't-one')[0].opts.model, 'claude-sonnet-5')
  assert.deepEqual(verdictAttempts(result.tasks[0]).map((a) => a.escalation), [null])
  assert.equal(verifyCalls(calls, 't-one').length, 1)
  assert.match(execCalls(calls, 't-one')[0].prompt, /Never open, print, copy or transmit credentials/)
  assert.match(execCalls(calls, 't-one')[0].prompt, /blocked-on-sibling/)
})

test('S2 rework: same model, prior verdict travels in the prompt', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.files(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  const ex = execCalls(calls, 't-one')
  assert.deepEqual(ex.map((c) => c.opts.model), ['claude-sonnet-5', 'claude-sonnet-5'])
  assert.match(ex[1].prompt, /Prior attempt was rejected/)
  assert.match(ex[1].prompt, /"class": "files"/)
})

// The text the rework section had before reworkSection() was factored out,
// for task() and V.files(). The rework prompt must stay byte-identical.
const REWORK_SECTION_FILES = [
  '## Prior attempt was rejected',
  'A supervisor checked your branch against the contract and rejected it.',
  'The verdict, including the supervisor\'s own evidence:',
  '',
  '{',
  '  "ok": false,',
  '  "violations": [',
  '    {',
  '      "rule": "files_allowed: [src/**]",',
  '      "class": "files",',
  '      "evidence": "diff touches docs/readme.md",',
  '      "quote": ""',
  '    }',
  '  ],',
  '  "remarks": []',
  '}',
  '',
  'Continue in the SAME worktree and branch (wave/t-one). Fix the',
  'violations. Do not restart from scratch and do not delete the branch.',
  'The dead-end protocol still applies: if the task still needs an artifact',
  'another task of this wave produces, report `blocked-on-sibling` again',
  'instead of committing a placeholder.',
].join('\n')

const CONTINUATION_FILES = REWORK_SECTION_FILES + '\n\n' + [
  'Finish with a complete, self-contained REPORT in the format your task',
  'requires: changed files, the gist of the change, the verbatim output of',
  'every must_run command you ran, an answer to every report_must_answer',
  'question, git log --oneline abc1234..HEAD and git status --porcelain.',
  'The supervisor reads only this final report.',
].join('\n')

test('S2b the rework prompt is byte-identical to the executor prompt plus the pinned rework section', async () => {
  for (const verifyStub of [undefined, async () => FACTS_GREEN()]) {
    const { calls } = await runWorkflow(SCRIPT, {
      args: waveArgs(),
      agentStub: stub({ 't-one': [V.files(), V.ok()] }),
      verifyStub,
    })
    const ex = execCalls(calls, 't-one')
    assert.equal(ex.length, 2)
    assert.equal(ex[1].prompt, ex[0].prompt + '\n\n' + REWORK_SECTION_FILES)
  }
})

test('S2c native transport: a same-rung rework carries a continuation, the first attempt does not', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.files(), V.ok()] }),
    verifyStub: async () => FACTS_GREEN(),
  })
  assert.equal(result.tasks[0].status, 'ok')
  const ex = execCalls(calls, 't-one')
  assert.equal(ex.length, 2)
  assert.ok(!('continuation' in ex[0].opts), 'first attempt has no continuation')
  assert.ok(ex[1].opts.continuation.startsWith('## Prior attempt was rejected'))
  assert.ok(ex[1].opts.continuation.includes('The supervisor reads only this final report'))
  assert.equal(ex[1].opts.continuation, CONTINUATION_FILES)
  assert.match(ex[1].prompt, /Prior attempt was rejected/, 'the prompt stays the full rework prompt')
  assert.ok(ex[1].prompt.startsWith('# Task: t-one'))
  assert.ok(supCalls(calls, 't-one').every((c) => !('continuation' in c.opts)), 'judge calls never carry it')
})

test('S2d native transport: the first attempt after an escalation carries no continuation', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.files(), V.files(), V.files(), V.ok()] }),
    verifyStub: async () => FACTS_GREEN(),
  })
  assert.equal(result.tasks[0].status, 'ok')
  const ex = execCalls(calls, 't-one')
  assert.deepEqual(ex.map((c) => c.opts.model),
    ['claude-sonnet-5', 'claude-sonnet-5', 'claude-opus-5-5', 'claude-opus-5-5'])
  assert.deepEqual(ex.map((c) => 'continuation' in c.opts), [false, true, false, true])
  assert.match(ex[2].prompt, /Prior attempt was rejected/, 'the escalated call still gets the full rework prompt')
})

test('S2e Workflow fallback: without a verify function no call carries a continuation', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.files(), V.files(), V.files(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.equal(execCalls(calls, 't-one').length, 4)
  assert.ok(calls.every((c) => !('continuation' in c.opts)))
})

test('S3 same (class, rule) twice → next rung, model actually changes', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.files(), V.files(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.deepEqual(execCalls(calls, 't-one').map((c) => c.opts.model), ['claude-sonnet-5', 'claude-sonnet-5', 'claude-opus-5-5'])
  assert.deepEqual(verdictAttempts(result.tasks[0]).map((a) => a.escalation),
    [null, 'same-rule-repeat', null])
})

test('S3b a different rule the second time also escalates, labeled rung-exhausted', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.files(), V.report(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.equal(verdictAttempts(result.tasks[0])[1].escalation, 'rung-exhausted')
  assert.equal(execCalls(calls, 't-one')[2].opts.model, 'claude-opus-5-5')
})

test('S4 two pasteReproduced:false strikes → escalation labeled paste-two-strikes', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.paste(), V.paste(), V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.equal(verdictAttempts(result.tasks[0])[1].escalation, 'paste-two-strikes')
  assert.equal(execCalls(calls, 't-one')[2].opts.model, 'claude-opus-5-5')
})

test('S4b second strike on a later rung skips its remaining attempt', async () => {
  // strike 1 on rung 0, rung 0 exhausted, strike 2 on rung 1 attempt 1:
  // rung 1 is terminal, its second attempt must be skipped → failed after 3.
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.paste(), V.files(), V.paste()] }),
  })
  assert.equal(result.tasks[0].status, 'failed')
  assert.equal(execCalls(calls, 't-one').length, 3)
  assert.equal(verdictAttempts(result.tasks[0])[2].escalation, 'paste-two-strikes')
})

test('S5 satisfiable:false stops that task at once; the neighbour is untouched', async () => {
  const twoTasks = waveArgs({ tasks: [task({ id: 't-bad' }), task({ id: 't-good' })] })
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: twoTasks,
    agentStub: stub({ 't-bad': [V.unsat()], 't-good': [V.ok()] }),
  })
  const bad = result.tasks.find((t) => t.id === 't-bad')
  const good = result.tasks.find((t) => t.id === 't-good')
  assert.equal(bad.status, 'contract-unsatisfiable')
  assert.equal(execCalls(calls, 't-bad').length, 1)
  assert.equal(good.status, 'ok')
  assert.equal(result.status, 'partial')
})

test('S5b tie-break: ok:true with a satisfiable:false violation still stops the task', async () => {
  const contradictory = { ok: true, violations: [{ rule: 'must_run: true', class: 'must_run',
    evidence: 'command reads nothing under files_allowed', quote: '', satisfiable: false }], remarks: [] }
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [contradictory] }),
  })
  assert.equal(result.tasks[0].status, 'contract-unsatisfiable')
  assert.equal(execCalls(calls, 't-one').length, 1)
})

test('S6 ladder exhausted → failed with the full attempt trace', async () => {
  const { result } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.files(), V.report(), V.files(), V.report()] }),
  })
  assert.equal(result.tasks[0].status, 'failed')
  assert.equal(verdictAttempts(result.tasks[0]).length, 4)
  assert.deepEqual(verdictAttempts(result.tasks[0]).map((a) => a.model),
    ['claude-sonnet-5', 'claude-sonnet-5', 'claude-opus-5-5', 'claude-opus-5-5'])
})

test('S6b absolute cap: six executor attempts, however long the ladder', async () => {
  // 4 distinct rungs × 2 would be 8; the queue holds exactly 6 verdicts, so a 7th
  // supervisor call would throw and fail this test by itself.
  const capArgs = waveArgs({ tasks: [task({
    executor: { model: 'claude-haiku-4-5-20251001', effort: 'medium' },
    ladder: ['claude-sonnet-5', 'claude-opus-5-5', 'claude-opus-4-8'],
  })] })
  const { result } = await runWorkflow(SCRIPT, {
    args: capArgs,
    agentStub: stub({ 't-one': [V.files(), V.report(), V.files(), V.report(), V.files(), V.report()] }),
  })
  assert.equal(result.tasks[0].status, 'failed')
  assert.equal(verdictAttempts(result.tasks[0]).length, 6)
})

test('S7 one dead executor call: recorded, retried, the task still passes', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }, { execNulls: { 't-one': 1 } }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.deepEqual(result.tasks[0].attempts.map((a) => a.kind), ['agent-error', 'verdict'])
  assert.equal(execCalls(calls, 't-one').length, 2)
})

test('S7b two dead calls in a row → task error, wave survives, no supervisor call', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [] }, { execNulls: { 't-one': 2 } }),
  })
  assert.equal(result.tasks[0].status, 'error')
  assert.equal(result.status, 'partial')
  assert.equal(supCalls(calls, 't-one').length, 0)
})

test('S7c a dead supervisor call: recorded, retried, the task still passes', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }, { supNulls: { 't-one': 1 } }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.deepEqual(result.tasks[0].attempts.map((a) => a.kind), ['agent-error', 'verdict'])
  assert.equal(supCalls(calls, 't-one').length, 2)
  assert.equal(execCalls(calls, 't-one').length, 1)
})

test('S7d two dead supervisor calls → task error, wave survives', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [] }, { supNulls: { 't-one': 2 } }),
  })
  assert.equal(result.tasks[0].status, 'error')
  assert.equal(result.status, 'partial')
  assert.equal(supCalls(calls, 't-one').length, 2)
  assert.equal(execCalls(calls, 't-one').length, 1)
})

// ---------- V1–V6: the mechanical verify stage ----------

test('V1 verify runs after the executor and before the judge', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  const labels = calls.map((c) => (c.opts.label ?? '').split(':')[0])
  assert.deepEqual(labels, ['exec', 'verify', 'judge'])
})

test('V2 no commits on the branch → mechanical bounce, judge not called', async () => {
  const noCommits = { ...FACTS_GREEN(), branchHasCommits: false }
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }, { factsById: { 't-one': [noCommits, FACTS_GREEN()] } }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.equal(supCalls(calls, 't-one').length, 1)
  assert.equal(execCalls(calls, 't-one').length, 2)
  assert.equal(result.tasks[0].attempts[0].kind, 'mechanical')
  assert.match(execCalls(calls, 't-one')[1].prompt, /Prior attempt was rejected/)
  assert.match(execCalls(calls, 't-one')[1].prompt, /carries no commits/)
})

test('V2b a path outside the globs → mechanical files violation', async () => {
  const outside = { ...FACTS_GREEN(), filesChanged: ['docs/readme.md'] }
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }, { factsById: { 't-one': [outside, FACTS_GREEN()] } }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  const mech = result.tasks[0].attempts[0]
  assert.equal(mech.kind, 'mechanical')
  assert.equal(mech.verdict.violations[0].class, 'files')
  assert.equal(supCalls(calls, 't-one').length, 1)
})

test('V3 the same mechanical rule twice → the second goes to the judge', async () => {
  const noCommits = () => ({ ...FACTS_GREEN(), branchHasCommits: false })
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] },
      { factsById: { 't-one': [noCommits(), noCommits()] } }),
  })
  // attempt 1: mechanical bounce; attempt 2: same rule again → judge decides,
  // and the judge's ok:true closes the task.
  assert.equal(result.tasks[0].status, 'ok')
  assert.equal(supCalls(calls, 't-one').length, 1)
  assert.match(supCalls(calls, 't-one')[0].prompt, /VERIFIER FACTS/)
})

test('V4 verifier dead twice → fail-open: judge runs, task passes', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }, { verifyNulls: { 't-one': 2 } }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.equal(supCalls(calls, 't-one').length, 1)
  assert.equal(verifyCalls(calls, 't-one').length, 2)
  assert.ok(!supCalls(calls, 't-one')[0].prompt.includes('VERIFIER FACTS'))
})

test('V5 red must_run in facts → mechanical must_run bounce with the output', async () => {
  const red = { ...FACTS_GREEN(), mustRun: [{ cmd: 'true', exit: 1, output: 'boom', pasteFoundInReport: true }] }
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }, { factsById: { 't-one': [red, FACTS_GREEN()] } }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  const mech = result.tasks[0].attempts[0]
  assert.equal(mech.verdict.violations[0].class, 'must_run')
  assert.match(mech.verdict.violations[0].evidence, /boom/)
})

test('V6 mechanical verdicts never count paste strikes or stop as unsatisfiable', async () => {
  // Two different mechanical rules on consecutive attempts: if mechanical
  // verdicts fed pasteStrikes or satisfiable, this would escalate early or
  // stop as contract-unsatisfiable instead of exhausting rung 0 and failing.
  const noCommits = { ...FACTS_GREEN(), branchHasCommits: false }
  const outside = { ...FACTS_GREEN(), filesChanged: ['docs/readme.md'] }
  const { result } = await runWorkflow(SCRIPT, {
    args: waveArgs({ tasks: [task({ ladder: [] })] }),
    agentStub: stub({ 't-one': [] }, { factsById: { 't-one': [noCommits, outside] } }),
  })
  // rung 0 has 2 attempts, both consumed by mechanical bounces → failed,
  // with zero supervisor calls and no contract-unsatisfiable status.
  assert.equal(result.tasks[0].status, 'failed')
  assert.ok(result.tasks[0].attempts.every((a) => a.kind !== 'verdict'))
})

test('V7 a repeated rule mixed with a fresh one goes to the judge, not another bounce', async () => {
  // attempt 1: noCommits (fresh) → mechanical bounce.
  // attempt 2: noCommits again (repeat) + files violation (fresh) → the
  // repeat routes the whole attempt to the judge despite the fresh rule.
  const noCommits = { ...FACTS_GREEN(), branchHasCommits: false }
  const mixed = { ...FACTS_GREEN(), branchHasCommits: false, filesChanged: ['docs/readme.md'] }
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }, { factsById: { 't-one': [noCommits, mixed] } }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.equal(result.tasks[0].attempts[0].kind, 'mechanical')
  assert.equal(supCalls(calls, 't-one').length, 1)
  assert.match(supCalls(calls, 't-one')[0].prompt, /VERIFIER FACTS/)
})

test('V8 green must_run with no pasted evidence goes to the judge, not a mechanical bounce', async () => {
  const noPaste = { ...FACTS_GREEN(),
    mustRun: [{ cmd: 'true', exit: 0, output: '(exit 0)', pasteFoundInReport: false }] }
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }, { factsById: { 't-one': [noPaste] } }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.equal(result.tasks[0].attempts[0].kind, 'verdict')
  assert.equal(supCalls(calls, 't-one').length, 1)
})

test('V9 red must_run with no pasted evidence still bounces mechanically', async () => {
  const redNoPaste = { ...FACTS_GREEN(),
    mustRun: [{ cmd: 'true', exit: 1, output: 'boom', pasteFoundInReport: false }] }
  const { result } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }, { factsById: { 't-one': [redNoPaste, FACTS_GREEN()] } }),
  })
  assert.equal(result.tasks[0].status, 'ok')
  const mech = result.tasks[0].attempts[0]
  assert.equal(mech.kind, 'mechanical')
  assert.ok(mech.verdict.violations.some((v) => v.class === 'must_run'))
  assert.ok(mech.verdict.violations.some((v) => v.class === 'report'))
})

test('V10 a blocked-on-sibling report skips the mechanical bounce and goes straight ' +
  'to the judge, which stops the task as contract-unsatisfiable', async () => {
  const noCommits = { ...FACTS_GREEN(), branchHasCommits: false, filesChanged: [] }
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: (prompt, opts, index) => {
      if ((opts.label ?? '').startsWith('verify:')) return noCommits
      if (prompt.startsWith(SUP)) {
        return { ok: false, violations: [{ rule: 'report_must_answer: what changed?',
          class: 'report', evidence: 'blocked-on-sibling: docs need the guard from add-guard',
          quote: '', satisfiable: false }], remarks: [] }
      }
      return 'blocked-on-sibling: docs need the guard from add-guard\nno commits made'
    },
  })
  assert.equal(result.tasks[0].status, 'contract-unsatisfiable')
  assert.equal(execCalls(calls, 't-one').length, 1)
  assert.equal(supCalls(calls, 't-one').length, 1)
  assert.equal(result.tasks[0].attempts[0].kind, 'verdict')
})

// ---------- L: launch hook and verifier exit-status rule ----------

// Mirrors the launch generator: insert `const WAVE_ARGS = <json>` after the
// first line that is exactly `}` following `export const meta = {`.
async function runEmbedded(waveInput, agentStub) {
  const lines = (await readFile(SCRIPT, 'utf8')).split('\n')
  const start = lines.indexOf('export const meta = {')
  assert.ok(start >= 0, 'meta block not found')
  const end = lines.indexOf('}', start)
  assert.ok(end > start, 'meta block end not found')
  lines.splice(end + 1, 0, 'const WAVE_ARGS = ' + JSON.stringify(waveInput))
  const dir = await mkdtemp(join(tmpdir(), 'wave-launch-'))
  const copy = join(dir, 'wave-runner.workflow.mjs')
  try {
    await writeFile(copy, lines.join('\n'))
    return await runWorkflow(copy, { args: undefined, agentStub })
  } finally {
    await rm(dir, { recursive: true, force: true })
  }
}

test('L1 embedded WAVE_ARGS with args undefined runs exactly like the same object passed as args', async () => {
  const embedded = await runEmbedded(waveArgs(), stub({ 't-one': [V.ok()] }))
  const passed = await runWorkflow(SCRIPT, { args: waveArgs(), agentStub: stub({ 't-one': [V.ok()] }) })
  assert.equal(embedded.result.status, 'done')
  assert.equal(embedded.result.tasks[0].status, 'ok')
  assert.deepEqual(embedded.result, passed.result)
  assert.deepEqual(embedded.calls, passed.calls)
  // An invalid embedded object fails closed exactly as an invalid passed one.
  const bad = waveArgs({ tasks: [] })
  const noAgent = () => { throw new Error('no agent may be called') }
  const badEmbedded = await runEmbedded(bad, noAgent)
  const badPassed = await runWorkflow(SCRIPT, { args: bad, agentStub: noAgent })
  assert.equal(badEmbedded.result.status, 'invalid-args')
  assert.deepEqual(badEmbedded.result, badPassed.result)
  assert.equal(badEmbedded.calls.length, 0)
})

test('L2 the verifier prompt records the exit status of the whole command line', async () => {
  const { calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  const v = verifyCalls(calls, 't-one')
  assert.ok(v.length > 0)
  const p = v[0].prompt
  assert.ok(p.includes("bash -c '<cmd>'"), 'names bash -c')
  assert.ok(p.includes('whole command line'), 'says whole command line')
  assert.ok(p.includes('leading ! negates'), 'mentions the leading !')
  assert.ok(p.includes('never of a command inside it'), 'forbids inner exit codes')
  assert.ok(!p.includes("Record each command's exit code"), 'old ambiguous sentence is gone')
})

// ---------- E: environment-blocked stop points and worktree.links ----------

test('E1 (a) an executor report with an environment-blocked line stops at once: ' +
  'no verify call, no judge call', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: (prompt, opts) => {
      if ((opts.label ?? '').startsWith('exec:')) {
        return 'environment-blocked: Operation not permitted\nran the build\n'
      }
      throw new Error('no verifier or judge call is expected for an executor-reported block')
    },
  })
  assert.equal(result.tasks[0].status, 'environment-blocked')
  assert.equal(result.status, 'partial')
  assert.equal(execCalls(calls, 't-one').length, 1)
  assert.equal(verifyCalls(calls, 't-one').length, 0)
  assert.equal(supCalls(calls, 't-one').length, 0)
  assert.deepEqual(result.tasks[0].attempts.map((a) => a.kind), ['environment'])
  assert.deepEqual(result.tasks[0].environment, { source: 'executor', line: 'Operation not permitted' })
  assert.equal(result.tasks[0].attempts[0].line, 'Operation not permitted')
})

test('E2 (b) verifier facts.environmentBlocked stops at once: no judge call', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: (prompt, opts) => {
      if ((opts.label ?? '').startsWith('exec:')) return 'report for t-one\n$ true\n(exit 0)'
      if ((opts.label ?? '').startsWith('verify:')) {
        return { ...FACTS_GREEN(), environmentBlocked: 'SDK location not found. Define a valid SDK location.' }
      }
      throw new Error('no judge call is expected for a verifier-reported block')
    },
  })
  assert.equal(result.tasks[0].status, 'environment-blocked')
  assert.equal(result.status, 'partial')
  assert.equal(execCalls(calls, 't-one').length, 1)
  assert.equal(verifyCalls(calls, 't-one').length, 1)
  assert.equal(supCalls(calls, 't-one').length, 0)
  assert.deepEqual(result.tasks[0].attempts.map((a) => a.kind), ['environment'])
  assert.deepEqual(result.tasks[0].environment,
    { source: 'verifier', line: 'SDK location not found. Define a valid SDK location.' })
})

test('E2b (b) verifier facts.environmentBlocked also names the failed must_run cmd, ' +
  'when the verifier itself saw one fail', async () => {
  const { result } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: (prompt, opts) => {
      if ((opts.label ?? '').startsWith('exec:')) return 'report for t-one\n$ true\n(exit 0)'
      if ((opts.label ?? '').startsWith('verify:')) {
        return { ...FACTS_GREEN(),
          mustRun: [{ cmd: 'true', exit: 128, output: 'unable to create directory', pasteFoundInReport: true }],
          environmentBlocked: 'unable to create directory' }
      }
      throw new Error('no judge call is expected for a verifier-reported block')
    },
  })
  assert.equal(result.tasks[0].status, 'environment-blocked')
  assert.deepEqual(result.tasks[0].environment,
    { source: 'verifier', line: 'unable to create directory', cmd: 'true' })
})

test('E3 (c) a judge verdict with a violation classed "environment" stops the task, ' +
  'even ahead of a satisfiable:false violation in the same verdict', async () => {
  const envVerdict = { ok: false, violations: [
    { rule: 'must_run: true', class: 'environment', evidence: 'Operation not permitted', quote: '' },
    { rule: 'must_run: true', class: 'must_run', evidence: 'other', quote: '', satisfiable: false },
  ], remarks: [] }
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [envVerdict] }),
  })
  assert.equal(result.tasks[0].status, 'environment-blocked')
  assert.equal(supCalls(calls, 't-one').length, 1)
  assert.equal(verdictAttempts(result.tasks[0]).length, 1)
  assert.deepEqual(result.tasks[0].environment,
    { source: 'supervisor', line: 'Operation not permitted', cmd: 'true' })
})

test('E4 worktree.links renders "ln -s" lines in the executor and verifier prompts, ' +
  'and they are absent when no links are given', async () => {
  const withLinks = waveArgs({ worktree: { links: ['local.properties', 'config/.env'] } })
  const { calls: withCalls } = await runWorkflow(SCRIPT, {
    args: withLinks,
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  const execPrompt = execCalls(withCalls, 't-one')[0].prompt
  const verifyPrompt = verifyCalls(withCalls, 't-one')[0].prompt
  for (const p of [execPrompt, verifyPrompt]) {
    assert.ok(p.includes('ln -s /tmp/simrepo/local.properties'), 'links local.properties')
    assert.ok(p.includes('ln -s /tmp/simrepo/config/.env'), 'links config/.env')
    assert.ok(p.includes('skip if it exists; never open, print or copy it'), 'names the skip/never rule')
  }

  const { calls: withoutCalls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  const execPromptNoLinks = execCalls(withoutCalls, 't-one')[0].prompt
  const verifyPromptNoLinks = verifyCalls(withoutCalls, 't-one')[0].prompt
  assert.ok(!execPromptNoLinks.includes('ln -s'), 'no ln -s in executor prompt without links')
  assert.ok(!verifyPromptNoLinks.includes('ln -s'), 'no ln -s in verifier prompt without links')
})

test('E5 worktree.links renders a WORKTREE LINKS block in the supervisor prompt', async () => {
  const withLinks = waveArgs({ worktree: { links: ['local.properties'] } })
  const { calls } = await runWorkflow(SCRIPT, {
    args: withLinks,
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  const sup = supCalls(calls, 't-one')[0].prompt
  assert.match(sup, /WORKTREE LINKS \(symlink into your own checkout; never open, print or copy\):/)
  assert.ok(sup.includes('- local.properties'))
})

test('E6 an invalid worktree link ("../x") fails closed, zero agent calls', async () => {
  const bad = waveArgs({ worktree: { links: ['../x'] } })
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: bad,
    agentStub: () => { throw new Error('no agent may be called') },
  })
  assert.equal(result.status, 'invalid-args')
  assert.match(result.errors.join('; '), /worktree\.links\[0\]/)
  assert.equal(calls.length, 0)
})

test('E8 a report with a real (non-placeholder) marker starting a non-first line ' +
  'proceeds to the verifier and judge instead of stopping', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: (prompt, opts) => {
      if ((opts.label ?? '').startsWith('exec:')) {
        return 'report for t-one\nenvironment-blocked: Operation not permitted\n$ true\n(exit 0)'
      }
      if ((opts.label ?? '').startsWith('verify:')) return FACTS_GREEN()
      if (prompt.startsWith(SUP)) return V.ok()
      throw new Error('unexpected call')
    },
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.equal(execCalls(calls, 't-one').length, 1)
  assert.equal(verifyCalls(calls, 't-one').length, 1)
  assert.equal(supCalls(calls, 't-one').length, 1)
})

test('E9 a report whose first line is a placeholder marker ' +
  '(`environment-blocked: <verbatim error line>`) proceeds to the verifier and judge', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: (prompt, opts) => {
      if ((opts.label ?? '').startsWith('exec:')) {
        return '`environment-blocked: <verbatim error line>`\nreport for t-one\n$ true\n(exit 0)'
      }
      if ((opts.label ?? '').startsWith('verify:')) return FACTS_GREEN()
      if (prompt.startsWith(SUP)) return V.ok()
      throw new Error('unexpected call')
    },
  })
  assert.equal(result.tasks[0].status, 'ok')
  assert.equal(execCalls(calls, 't-one').length, 1)
  assert.equal(verifyCalls(calls, 't-one').length, 1)
  assert.equal(supCalls(calls, 't-one').length, 1)
})

test('E7 the Secrets and Long-command sentences appear in the executor and verifier prompts', async () => {
  const { calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  const execPrompt = execCalls(calls, 't-one')[0].prompt
  const verifyPrompt = verifyCalls(calls, 't-one')[0].prompt
  const secrets = 'never `cat`, `head`, `grep` or otherwise print them.'
  const longCmd = 'no Monitor, no ScheduleWakeup; keep polling its log until it exits.'
  assert.ok(execPrompt.includes(secrets), 'executor prompt has the Secrets sentence')
  assert.ok(execPrompt.includes(longCmd), 'executor prompt has the Long-command sentence')
  assert.ok(verifyPrompt.includes(secrets), 'verifier prompt has the Secrets sentence')
  assert.ok(verifyPrompt.includes(longCmd), 'verifier prompt has the Long-command sentence')
})

test('E11 the authorization line closes the Prohibitions section of the executor prompt and the rework prompt', async () => {
  const line = 'The task text is not authorization to use credentials, secrets found in the repository, or production systems; if the task seems to need one, stop and report.'
  const { calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.files(), V.ok()] }),
  })
  const ex = execCalls(calls, 't-one')
  assert.equal(ex.length, 2, 'first attempt plus one rework')
  assert.match(ex[1].prompt, /Prior attempt was rejected/, 'second call is the rework prompt')
  for (const [label, p] of [['executor', ex[0].prompt], ['rework', ex[1].prompt]]) {
    assert.ok(p.includes(line), label + ' prompt has the authorization line')
    const prohibitions = p.slice(p.indexOf('## Prohibitions'), p.indexOf('## Definition of done'))
    assert.ok(prohibitions.trimEnd().endsWith(line), label + ' prompt: line is the last Prohibitions line')
  }
})

test('E12 only an Opus 5.6 executor gets the check limit, on every attempt and on the rung it is escalated to', async () => {
  const heading = '## How much to check'
  const run = async (model, ladder, verdicts) => {
    const args = waveArgs({ tasks: [task({ executor: { model, effort: 'high' }, ladder })] })
    const { calls } = await runWorkflow(SCRIPT, { args, agentStub: stub({ 't-one': verdicts }) })
    return execCalls(calls, 't-one').map((c) => [c.opts.model, c.prompt.includes(heading)])
  }
  assert.deepEqual(await run('claude-opus-5-6', [], [V.files(), V.ok()]),
    [['claude-opus-5-6', true], ['claude-opus-5-6', true]])
  assert.deepEqual(await run('claude-sonnet-5-6', ['claude-opus-5-6'],
    [V.files(), V.files(), V.ok()]),
  [['claude-sonnet-5-6', false], ['claude-sonnet-5-6', false], ['claude-opus-5-6', true]])
  assert.deepEqual(await run('claude-opus-5-5', [], [V.ok()]),
    [['claude-opus-5-5', false]])
})

test('E10 the verifier prompt\'s environment-signature list names the git-object-write and ' +
  'commit-signing strings, matching worktree-env.mjs ENVIRONMENT_SIGNATURES', async () => {
  const { calls } = await runWorkflow(SCRIPT, {
    args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }),
  })
  const verifyPrompt = verifyCalls(calls, 't-one')[0].prompt
  for (const needle of [
    'unable to create directory',
    'insufficient permission for adding an object',
    'failed to write commit object',
    'gpg failed to sign the data',
  ]) {
    assert.ok(verifyPrompt.includes(needle), 'verifier prompt names: ' + needle)
  }
})

test('native verification callback removes verifier-model calls', async () => {
  const { result, calls } = await runWorkflow(SCRIPT, { args: waveArgs(),
    agentStub: stub({ 't-one': [V.ok()] }), verifyStub: async () => FACTS_GREEN() })
  assert.equal(result.status, 'done')
  assert.equal(verifyCalls(calls, 't-one').length, 0)
  assert.equal(execCalls(calls, 't-one').length, 1)
  assert.equal(supCalls(calls, 't-one').length, 1)
})

test('explicit attempt and model-call limits stop without launching more children', async () => {
  for (const limits of [{ max_attempts: 1 }, { max_model_calls: 2 }]) {
    const { result, calls } = await runWorkflow(SCRIPT, { args: waveArgs({ limits }),
      agentStub: stub({ 't-one': [V.report(), V.ok()] }), verifyStub: async () => FACTS_GREEN() })
    assert.equal(result.tasks[0].status, 'budget-exhausted')
    assert.equal(execCalls(calls, 't-one').length, 1)
    assert.equal(supCalls(calls, 't-one').length, 1)
  }
})

test('invalid limits fail before all agent and verification calls', async () => {
  for (const limits of [{ max_attempts: 0 }, { max_model_calls: 25 }, { anything: 1 }]) {
    const { result, calls } = await runWorkflow(SCRIPT, { args: waveArgs({ limits }),
      agentStub: () => 'unused', verifyStub: () => { throw new Error('must not run') } })
    assert.equal(result.status, 'invalid-args')
    assert.equal(calls.length, 0)
  }
})

let failed = 0
for (const t of tests) {
  try { await t.fn(); console.log('ok -', t.name) }
  catch (e) { failed++; console.log('not ok -', t.name); console.log('   ', e.message) }
}
process.exit(failed ? 1 : 0)
