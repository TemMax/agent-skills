// Offline test of the runner-kill live driver: a stub CLI stands in for the
// model. No model is called.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'

const DRIVER = resolve('tests/eval/runner-kill-live.mjs')

// A stub that behaves like a model child told to wait: it starts `sleep 600`
// in a process group of its own, as a CLI's shell tool does, and never ends.
function stub(root, name) {
  const path = join(root, name)
  writeFileSync(path, `#!/usr/bin/env node
import { spawn } from 'node:child_process'
spawn('sleep', ['600'], { detached: true, stdio: 'ignore' })
setInterval(() => {}, 1000)
`, { mode: 0o755 })
  return path
}

for (const [host, name] of [['claude', 'claude'], ['codex', 'codex'], ['antigravity', 'agy']]) {
  test(host + ': the driver passes when the killed runner leaves nothing running', t => {
    const root = mkdtempSync(join(tmpdir(), 'runner-kill-live-test-'))
    t.after(() => rmSync(root, { recursive: true, force: true }))
    const out = join(root, 'out')
    const r = spawnSync(process.execPath, [DRIVER, '--host', host, '--out', out, '--cli', stub(root, name), '--wait-sec', '60'],
      { encoding: 'utf8', timeout: 120000, env: { ...process.env, CODEX_WAVE_RUNNER_SANDBOX_PROBE: 'skip' } })
    assert.equal(r.status, 0, r.stdout + r.stderr)
    const result = JSON.parse(readFileSync(join(out, 'result.json'), 'utf8'))
    assert.equal(result.status, 'pass')
    assert.deepEqual(result.actual.survivors, [])
    assert.ok(result.recorded >= 2, 'the model child and its sleep were recorded')
    assert.deepEqual(JSON.parse(readFileSync(join(out, 'expected.json'), 'utf8')).survivors, [])
  })
}

test('the driver reports a blocked run when the CLI ends at once', t => {
  const root = mkdtempSync(join(tmpdir(), 'runner-kill-live-test-'))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  const cli = join(root, 'claude')
  writeFileSync(cli, '#!/bin/sh\nexit 1\n', { mode: 0o755 })
  const out = join(root, 'out')
  const r = spawnSync(process.execPath, [DRIVER, '--host', 'claude', '--out', out, '--cli', cli, '--wait-sec', '60'],
    { encoding: 'utf8', timeout: 120000 })
  assert.equal(r.status, 2, r.stdout + r.stderr)
  assert.equal(JSON.parse(readFileSync(join(out, 'result.json'), 'utf8')).status, 'blocked')
})

test('an existing --out is refused', t => {
  const root = mkdtempSync(join(tmpdir(), 'runner-kill-live-test-'))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  const r = spawnSync(process.execPath, [DRIVER, '--host', 'claude', '--out', root], { encoding: 'utf8' })
  assert.equal(r.status, 2)
})
