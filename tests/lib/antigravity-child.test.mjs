import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { chmodSync, existsSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { after, test } from 'node:test'
import { fileURLToPath } from 'node:url'
import { childArgs, childSettings, parseEnvelope, runChild } from '../../plugins/orchestration/skills/multi-model/references/antigravity-child.mjs'

const here = dirname(fileURLToPath(import.meta.url))
const CLI = join(here, '../../plugins/orchestration/skills/multi-model/references/antigravity-child.mjs')
const root = mkdtempSync(join(tmpdir(), 'antigravity-child-'))
after(() => rmSync(root, { recursive: true, force: true }))

// A stub agy: records its argv and environment, prints the envelope from
// STUB_ENVELOPE and exits with STUB_EXIT. It never calls a model.
const stubScript = join(root, 'stub-agy.mjs')
writeFileSync(stubScript, `import { writeFileSync } from 'node:fs'
writeFileSync(process.env.STUB_RECORD, JSON.stringify({ argv: process.argv.slice(2), env: process.env }))
process.stdout.write(process.env.STUB_ENVELOPE || '')
process.exit(Number(process.env.STUB_EXIT || 0))
`)
const stub = join(root, 'agy')
writeFileSync(stub, `#!/bin/sh\nexec "${process.execPath}" "${stubScript}" "$@"\n`)
chmodSync(stub, 0o755)

const envelope = fields => JSON.stringify({ conversation_id: 'conv-1', status: 'SUCCESS', usage: { input_tokens: 10, output_tokens: 3, thinking_tokens: 2, cache_read_tokens: 7, total_tokens: 13 }, ...fields })
let runs = 0
async function run({ stubEnvelope, stubExit = 0, parentEnv = {}, ...options }) {
  const dir = join(root, 'run-' + ++runs)
  const record = join(dir, 'record.json')
  const result = await runChild({
    agy: stub, model: 'gemini-4-hydrogen', effort: 'low', cwd: root, outPrefix: join(dir, options.role || 'exec'),
    prompt: 'do the task', role: 'exec', timeoutSec: 60, gitDir: '/repo/.git',
    env: { ...process.env, ...parentEnv, STUB_RECORD: record, STUB_ENVELOPE: stubEnvelope ?? envelope({ response: 'done' }), STUB_EXIT: String(stubExit) },
    ...options,
  })
  return { result, record: existsSync(record) ? JSON.parse(readFileSync(record, 'utf8')) : null, dir }
}

test('exec argv: accept-edits, sandbox, no slash commands, model and effort, never skip-permissions', async () => {
  const { result, record } = await run({ role: 'exec', model: 'gemini-4-neon', effort: 'high' })
  assert.equal(result.ok, true)
  const argv = record.argv
  assert.deepEqual(argv.slice(0, 6), ['-p', 'do the task', '--model', 'gemini-4-neon', '--effort', 'high'])
  assert.deepEqual(argv.slice(argv.indexOf('--mode'), argv.indexOf('--mode') + 2), ['--mode', 'accept-edits'])
  for (const flag of ['--sandbox', '--disable-slash-commands', '--settings']) assert.ok(argv.includes(flag), flag)
  assert.deepEqual(argv.slice(argv.indexOf('--output-format'), argv.indexOf('--output-format') + 2), ['--output-format', 'json'])
  assert.deepEqual(argv.slice(argv.indexOf('--print-timeout'), argv.indexOf('--print-timeout') + 2), ['--print-timeout', '60s'])
  assert.ok(!argv.includes('--dangerously-skip-permissions'))
  assert.ok(!argv.includes('--json-schema'))
})

test('judge argv: no --mode and a --json-schema file', async () => {
  const schema = { type: 'object', properties: { ok: { type: 'boolean' } } }
  const { result, record, dir } = await run({ role: 'judge', schema, stubEnvelope: envelope({ response: 'x', structured_output: { ok: true } }) })
  assert.equal(result.ok, true)
  assert.deepEqual(result.answer, { ok: true })
  assert.ok(!record.argv.includes('--mode'))
  assert.ok(!record.argv.includes('--dangerously-skip-permissions'))
  const schemaPath = record.argv[record.argv.indexOf('--json-schema') + 1]
  assert.equal(schemaPath, join(dir, 'judge.schema.json'))
  assert.deepEqual(JSON.parse(readFileSync(schemaPath, 'utf8')), schema)
})

test('settings: judge denies write_file(*) with agentMode "", exec denies git commit', async () => {
  const judge = childSettings({ role: 'judge', gitDir: '/repo/.git', readRoots: ['/data'] })
  assert.equal(judge.agentMode, '')
  assert.deepEqual(judge.permissions, { allow: ['read_file(/repo/.git)', 'read_file(/data)'], deny: ['write_file(*)'] })
  const exec = childSettings({ role: 'exec', gitDir: '/repo/.git' })
  assert.ok(exec.permissions.deny.includes('command(git commit)'))
  assert.ok(!('agentMode' in exec))
  assert.deepEqual(childSettings({ role: 'research' }).permissions.allow, [])
  const { record, dir } = await run({ role: 'judge', readRoots: ['/data'] })
  const settingsPath = record.argv[record.argv.indexOf('--settings') + 1]
  assert.equal(settingsPath, join(dir, 'judge.settings.json'))
  assert.deepEqual(JSON.parse(readFileSync(settingsPath, 'utf8')), childSettings({ role: 'judge', gitDir: '/repo/.git', readRoots: ['/data', join(dir, 'judge.gitconfig')] }))
  assert.deepEqual(childSettings({ role: 'exec', gitDir: '/repo/.git', readRoots: ['/src'] }).permissions.allow, ['read_file(/repo/.git)', 'read_file(/src)'])
  assert.equal(statSync(settingsPath).mode & 0o777, 0o600)
})

test('child environment drops Claude variables and points git at an existing private config', async () => {
  const { record, dir } = await run({ parentEnv: { CLAUDECODE: '1', CLAUDE_EFFORT: 'high', CLAUDE_CODE_SESSION_ID: 's' } })
  assert.ok(!('CLAUDECODE' in record.env))
  assert.ok(!('CLAUDE_EFFORT' in record.env))
  assert.ok(!('CLAUDE_CODE_SESSION_ID' in record.env))
  assert.equal(record.env.GIT_CONFIG_GLOBAL, join(dir, 'exec.gitconfig'))
  assert.ok(existsSync(record.env.GIT_CONFIG_GLOBAL))
  assert.equal(record.env.TMPDIR, join(dir, 'exec.tmp'))
  assert.ok(statSync(record.env.TMPDIR).isDirectory())
  assert.equal(readFileSync(join(dir, 'exec.prompt.md'), 'utf8'), 'do the task')
  assert.equal(readFileSync(join(dir, 'exec.result.json'), 'utf8'), envelope({ response: 'done' }))
})

test('parseEnvelope: success with a response', () => {
  const r = parseEnvelope(envelope({ response: 'hello' }), 0)
  assert.deepEqual(r, { ok: true, answer: 'hello', conversationId: 'conv-1', usage: { input: 10, cacheRead: 7, output: 3, thinking: 2 }, reason: null })
})

test('parseEnvelope: success with structured_output', () => {
  const r = parseEnvelope(envelope({ response: 'extra text', structured_output: { ok: true } }), 0, { schema: true })
  assert.equal(r.ok, true)
  assert.deepEqual(r.answer, { ok: true })
})

test('parseEnvelope: failures', () => {
  assert.equal(parseEnvelope(envelope({ response: '', denied_actions: [{ action: 'command' }] }), 0).reason, 'denied-actions')
  assert.equal(parseEnvelope(envelope({ response: '' }), 0).reason, 'empty-answer')
  assert.equal(parseEnvelope(envelope({ response: '  \n' }), 0).reason, 'empty-answer')
  const timeout = parseEnvelope(envelope({ status: 'ERROR', response: '', finished_reason: 'print_timeout' }), 3)
  assert.equal(timeout.ok, false)
  assert.equal(timeout.reason, 'exit-3')
  assert.equal(parseEnvelope('', 0).reason, 'no-json')
  assert.equal(parseEnvelope(envelope({ status: 'ERROR', response: 'x' }), 0).reason, 'status-ERROR')
  assert.equal(parseEnvelope(envelope({ response: 'x', finished_reason: 'interrupted' }), 0).reason, 'finished-interrupted')
  assert.equal(parseEnvelope(envelope({ response: '{"ok":true}' }), 0, { schema: true }).reason, 'empty-answer')
  assert.deepEqual(parseEnvelope('', 1).usage, { input: 0, cacheRead: 0, output: 0, thinking: 0 })
})

test('runChild reports a non-zero exit from the child', async () => {
  const { result } = await run({ stubExit: 3, stubEnvelope: envelope({ status: 'ERROR', response: '', finished_reason: 'print_timeout' }) })
  assert.equal(result.ok, false)
  assert.equal(result.reason, 'exit-3')
  assert.equal(typeof result.seconds, 'number')
})

test('a resumed call passes --conversation', async () => {
  const { record } = await run({ conversation: 'conv-1' })
  assert.deepEqual(record.argv.slice(record.argv.indexOf('--conversation'), record.argv.indexOf('--conversation') + 2), ['--conversation', 'conv-1'])
  assert.ok(!childArgs({ role: 'exec', prompt: 'p', model: 'm', effort: 'e', settingsPath: 's', timeoutSec: 1 }).includes('--conversation'))
})

test('a 200,001-byte prompt is refused and the stub never starts', async () => {
  const { result, record } = await run({ prompt: 'x'.repeat(200001) })
  assert.equal(result.ok, false)
  assert.equal(result.reason, 'prompt-too-long')
  assert.equal(record, null)
})

test('CLI refuses an effort the model lacks and a Claude model with exit 2', () => {
  const prompt = join(root, 'cli-prompt.md'); writeFileSync(prompt, 'hi')
  const base = ['--role', 'research', '--cwd', root, '--prompt-file', prompt, '--out', join(root, 'cli-out'), '--agy', stub]
  const env = { ...process.env, STUB_RECORD: join(root, 'cli-record.json') }
  const carbon = spawnSync(process.execPath, [CLI, ...base, '--model', 'gemini-4-carbon', '--effort', 'xhigh'], { encoding: 'utf8', env })
  assert.equal(carbon.status, 2, carbon.stderr)
  const claude = spawnSync(process.execPath, [CLI, ...base, '--model', 'claude-opus-5-5', '--effort', 'high'], { encoding: 'utf8', env })
  assert.equal(claude.status, 2, claude.stderr)
  assert.ok(!existsSync(join(root, 'cli-record.json')))
})

test('CLI prints the answer and exits 0, or the reason and exits 1', () => {
  const prompt = join(root, 'cli-prompt-2.md'); writeFileSync(prompt, 'hi')
  const schema = join(root, 'cli-schema.json'); writeFileSync(schema, '{"type":"object"}')
  const base = [CLI, '--role', 'judge', '--model', 'gemini-4-neon', '--effort', 'medium', '--cwd', here, '--prompt-file', prompt, '--out', join(root, 'cli-out-2'), '--agy', stub, '--read-root', root]
  const record = join(root, 'cli-record-2.json')
  const good = spawnSync(process.execPath, [...base, '--schema', schema], { encoding: 'utf8', env: { ...process.env, STUB_RECORD: record, STUB_ENVELOPE: envelope({ structured_output: { ok: true } }) } })
  assert.equal(good.status, 0, good.stderr)
  assert.deepEqual(JSON.parse(good.stdout), { ok: true })
  const argv = JSON.parse(readFileSync(record, 'utf8')).argv
  assert.deepEqual(argv.slice(argv.indexOf('--print-timeout'), argv.indexOf('--print-timeout') + 2), ['--print-timeout', '1200s'])
  const settings = JSON.parse(readFileSync(argv[argv.indexOf('--settings') + 1], 'utf8'))
  const gitDir = spawnSync('git', ['-C', here, 'rev-parse', '--path-format=absolute', '--git-common-dir'], { encoding: 'utf8' }).stdout.trim()
  assert.deepEqual(settings.permissions.allow, ['read_file(' + gitDir + ')', 'read_file(' + root + ')', 'read_file(' + join(root, 'cli-out-2', 'judge.gitconfig') + ')'])
  const bad = spawnSync(process.execPath, base, { encoding: 'utf8', env: { ...process.env, STUB_RECORD: record, STUB_ENVELOPE: envelope({ response: '', denied_actions: [{ action: 'command' }] }) } })
  assert.equal(bad.status, 1)
  assert.match(bad.stderr, /denied-actions/)
  assert.equal(bad.stdout, '')
})
