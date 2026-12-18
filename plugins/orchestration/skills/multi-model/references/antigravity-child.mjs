#!/usr/bin/env node
// One launcher for a headless agy child (verified on agy 1.5.30).
// The prompt goes in as an argument; agy prints one JSON envelope on stdout.
// A child always runs in the sandbox with session-only settings and never
// with --dangerously-skip-permissions.
import { spawn, spawnSync } from 'node:child_process'
import { chmodSync, mkdirSync, readFileSync, realpathSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { ANTIGRAVITY_EFFORTS, ANTIGRAVITY_MODELS } from './antigravity-models.mjs'
import { guardChild } from './child-guard.mjs'

export const ROLES = ['research', 'judge', 'exec']
export const MAX_PROMPT_BYTES = 200000
const STRIPPED_ENV = ['CLAUDECODE', 'CLAUDE_EFFORT', 'CLAUDE_CODE_SESSION_ID']

export function childSettings({ role, gitDir, readRoots = [] }) {
  if (!ROLES.includes(role)) throw new Error('unknown role: ' + role)
  // Read rules open paths outside the workspace to the sandbox: the main
  // repository's git directory and any extra roots.
  const readRules = [...(gitDir ? [gitDir] : []), ...readRoots].map(root => 'read_file(' + root + ')')
  if (role === 'exec') {
    return {
      toolPermission: 'proceed-in-sandbox',
      permissions: { allow: readRules, deny: ['command(git push)', 'command(git commit)', 'command(git add)'] },
    }
  }
  return {
    agentMode: '',
    toolPermission: 'proceed-in-sandbox',
    permissions: { allow: readRules, deny: ['write_file(*)'] },
  }
}

export function childArgs({ role, prompt, model, effort, settingsPath, schemaPath, conversation, timeoutSec }) {
  if (!ROLES.includes(role)) throw new Error('unknown role: ' + role)
  const argv = ['-p', prompt, '--model', model, '--effort', effort]
  if (role === 'exec') argv.push('--mode', 'accept-edits')
  argv.push('--sandbox', '--settings', settingsPath)
  if (schemaPath) argv.push('--json-schema', schemaPath)
  if (conversation) argv.push('--conversation', conversation)
  argv.push('--output-format', 'json', '--print-timeout', timeoutSec + 's', '--disable-slash-commands')
  return argv
}

const number = value => (typeof value === 'number' && Number.isFinite(value) ? value : 0)

export function parseEnvelope(stdout, exitCode, { schema = false } = {}) {
  let envelope = null
  try {
    const parsed = JSON.parse(String(stdout ?? ''))
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) envelope = parsed
  } catch {}
  const u = (envelope && envelope.usage) || {}
  const result = {
    ok: false,
    answer: null,
    conversationId: (envelope && typeof envelope.conversation_id === 'string' && envelope.conversation_id) || null,
    usage: { input: number(u.input_tokens), cacheRead: number(u.cache_read_tokens), output: number(u.output_tokens), thinking: number(u.thinking_tokens) },
    reason: null,
  }
  const structured = envelope && envelope.structured_output
  const answer = !envelope ? null
    : schema ? (structured && typeof structured === 'object' && !Array.isArray(structured) ? structured : null)
    : (typeof envelope.response === 'string' && envelope.response.trim() !== '' ? envelope.response : null)
  if (exitCode !== 0) result.reason = 'exit-' + exitCode
  else if (!envelope) result.reason = 'no-json'
  else if (envelope.status !== 'SUCCESS') result.reason = 'status-' + envelope.status
  else if (envelope.finished_reason) result.reason = 'finished-' + envelope.finished_reason
  else if (Array.isArray(envelope.denied_actions) ? envelope.denied_actions.length > 0 : envelope.denied_actions != null) result.reason = 'denied-actions'
  else if (answer === null) result.reason = 'empty-answer'
  else { result.ok = true; result.answer = answer }
  return result
}

function writePrivate(path, content) {
  writeFileSync(path, content, { mode: 0o600 })
  chmodSync(path, 0o600)
}

export async function runChild({ agy = 'agy', role, prompt, model, effort, cwd, outPrefix, schema, conversation, timeoutSec = 2700, gitDir, readRoots, env = process.env }) {
  const start = Date.now()
  const seconds = () => Math.round((Date.now() - start) / 100) / 10
  if (Buffer.byteLength(String(prompt), 'utf8') > MAX_PROMPT_BYTES) {
    return { ...parseEnvelope('', 0), reason: 'prompt-too-long', seconds: seconds() }
  }
  mkdirSync(dirname(outPrefix), { recursive: true, mode: 0o700 })
  const settingsPath = outPrefix + '.settings.json'
  const schemaPath = schema ? outPrefix + '.schema.json' : undefined
  const gitconfigPath = outPrefix + '.gitconfig'
  const tmpDir = outPrefix + '.tmp'
  writePrivate(outPrefix + '.prompt.md', prompt)
  writePrivate(settingsPath, JSON.stringify(// The sandbox must be able to read the git config it is pointed at:
    // without this rule every git command fails (seen live on agy 1.5.30).
    childSettings({ role, gitDir, readRoots: [...(readRoots || []), gitconfigPath] }), null, 2) + '\n')
  if (schemaPath) writePrivate(schemaPath, JSON.stringify(schema, null, 2) + '\n')
  writePrivate(gitconfigPath, '')
  mkdirSync(tmpDir, { recursive: true, mode: 0o700 })
  writePrivate(outPrefix + '.result.json', '')
  writePrivate(outPrefix + '.stderr', '')

  const childEnv = { ...env }
  for (const name of STRIPPED_ENV) delete childEnv[name]
  childEnv.GIT_CONFIG_GLOBAL = gitconfigPath
  childEnv.TMPDIR = tmpDir
  const argv = childArgs({ role, prompt, model, effort, settingsPath, schemaPath, conversation, timeoutSec })

  const exitCode = await new Promise(resolveRun => {
    const stdoutChunks = [], stderrChunks = []
    let child
    try {
      child = spawn(agy, argv, { cwd, env: childEnv, detached: true, stdio: ['ignore', 'pipe', 'pipe'] })
    } catch (error) {
      resolveRun(error.code || 'spawn'); return
    }
    let timer
    // agy leads its own process group: a caller that dies must not leave it running.
    const unguard = guardChild(child.pid)
    const killGroup = () => { try { process.kill(-child.pid, 'SIGKILL') } catch {} }
    child.stdout.on('data', chunk => stdoutChunks.push(chunk))
    child.stderr.on('data', chunk => stderrChunks.push(chunk))
    child.once('error', error => { clearTimeout(timer); unguard(); resolveRun(error.code || 'spawn') })
    child.once('close', (code, signal) => {
      clearTimeout(timer)
      killGroup()
      unguard()
      writePrivate(outPrefix + '.result.json', Buffer.concat(stdoutChunks))
      writePrivate(outPrefix + '.stderr', Buffer.concat(stderrChunks))
      resolveRun(code ?? signal)
    })
    timer = setTimeout(killGroup, (timeoutSec + 30) * 1000)
  })
  const stdout = readFileSync(outPrefix + '.result.json', 'utf8')
  return { ...parseEnvelope(stdout, exitCode, { schema: Boolean(schema) }), seconds: seconds() }
}

const USAGE = 'usage: node antigravity-child.mjs --role research|judge|exec --model <id> --effort <level> --cwd <dir> --prompt-file <file> --out <dir> [--schema <file>] [--read-root <dir>]... [--timeout-min 20] [--agy agy]'

function usageError(message) {
  process.stderr.write('antigravity-child: ' + message + '\n' + USAGE + '\n')
  process.exit(2)
}

function parseCli(args) {
  const single = ['role', 'model', 'effort', 'cwd', 'prompt-file', 'out', 'schema', 'timeout-min', 'agy']
  const options = { 'read-root': [] }
  for (let i = 0; i < args.length; i++) {
    const flag = args[i]
    if (!flag.startsWith('--')) usageError('unexpected argument: ' + flag)
    const name = flag.slice(2), value = args[i + 1]
    if (name !== 'read-root' && !single.includes(name)) usageError('unknown option: ' + flag)
    if (value === undefined || value.startsWith('--')) usageError('missing value for ' + flag)
    if (name === 'read-root') options['read-root'].push(resolve(value))
    else options[name] = value
    i++
  }
  for (const name of ['role', 'model', 'effort', 'cwd', 'prompt-file', 'out']) {
    if (!options[name]) usageError('missing --' + name)
  }
  if (!ROLES.includes(options.role)) usageError('unknown role: ' + options.role)
  if (!ANTIGRAVITY_MODELS.includes(options.model)) usageError('not an Antigravity model: ' + options.model)
  if (!ANTIGRAVITY_EFFORTS[options.model].includes(options.effort)) {
    usageError('effort ' + options.effort + ' is not available for ' + options.model)
  }
  const minutes = options['timeout-min'] === undefined ? 20 : Number(options['timeout-min'])
  if (!Number.isFinite(minutes) || minutes <= 0) usageError('invalid --timeout-min: ' + options['timeout-min'])
  options.timeoutSec = Math.round(minutes * 60)
  return options
}

async function main() {
  const options = parseCli(process.argv.slice(2))
  const cwd = resolve(options.cwd)
  let prompt, schema
  try { prompt = readFileSync(options['prompt-file'], 'utf8') } catch (error) { usageError('cannot read --prompt-file: ' + error.message) }
  if (options.schema) {
    try { schema = JSON.parse(readFileSync(options.schema, 'utf8')) } catch (error) { usageError('cannot read --schema: ' + error.message) }
  }
  const git = spawnSync('git', ['-C', cwd, 'rev-parse', '--path-format=absolute', '--git-common-dir'], { encoding: 'utf8', timeout: 15000 })
  const gitDir = git.status === 0 && git.stdout.trim() ? git.stdout.trim() : undefined
  const out = resolve(options.out)
  mkdirSync(out, { recursive: true, mode: 0o700 })
  const result = await runChild({
    agy: options.agy || 'agy', role: options.role, prompt, model: options.model, effort: options.effort, cwd,
    outPrefix: join(out, options.role), schema, timeoutSec: options.timeoutSec, gitDir, readRoots: options['read-root'],
  })
  if (!result.ok) {
    process.stderr.write('antigravity-child: ' + result.reason + '\n')
    process.exit(1)
  }
  process.stdout.write(schema ? JSON.stringify(result.answer) + '\n' : result.answer)
  process.exit(0)
}

if (process.argv[1] && import.meta.url === pathToFileURL(realpathSync(process.argv[1])).href) await main()
