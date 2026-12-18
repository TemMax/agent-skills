import { test } from 'node:test'
import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { processTable, treeGroups } from '../../plugins/orchestration/skills/multi-model/references/child-guard.mjs'

const GUARD = resolve('plugins/orchestration/skills/multi-model/references/child-guard.mjs')
const sleep = ms => new Promise(r => setTimeout(r, ms))
const alive = pid => { try { process.kill(pid, 0); return true } catch { return false } }
async function waitFor(check, ms = 10000) {
  const end = Date.now() + ms
  while (Date.now() < end) { if (check()) return true; await sleep(50) }
  return check()
}

test('treeGroups collects a child\'s group and the groups its descendants lead', () => {
  const table = [
    { pid: 1, ppid: 0, pgid: 1 },
    { pid: 50, ppid: 1, pgid: 50 }, // unrelated
    { pid: 100, ppid: 10, pgid: 100 }, // registered child
    { pid: 101, ppid: 100, pgid: 100 },
    { pid: 200, ppid: 101, pgid: 200 }, // a descendant leading its own group
    { pid: 201, ppid: 200, pgid: 200 },
  ]
  assert.deepEqual([...treeGroups(table, [100])].sort(), [100, 200])
})

test('treeGroups skips a reused pid, a vanished group and protected groups', () => {
  const table = [
    { pid: 100, ppid: 1, pgid: 77 }, // pid 100 now belongs to someone else's group
    { pid: 300, ppid: 1, pgid: 300 },
    { pid: 301, ppid: 300, pgid: 9 },
    { pid: 401, ppid: 1, pgid: 400 }, // leader 400 exited, its group lives on
  ]
  assert.deepEqual([...treeGroups(table, [100])], [])
  assert.deepEqual([...treeGroups(table, [999])], [])
  assert.deepEqual([...treeGroups(table, [300], [9])], [300])
  assert.deepEqual([...treeGroups(table, [400])], [400])
})

test('treeGroups falls back to the children\'s own groups when the process table is unavailable', () => {
  assert.deepEqual([...treeGroups([], [100, 200, 1])].sort(), [100, 200])
})

test('processTable lists this process', () => {
  assert.ok(processTable().some(row => row.pid === process.pid && row.ppid === process.ppid))
})

// A stand-in runner: starts one detached child that starts a detached
// grandchild, registers the child, writes the pids and then follows `mode`.
function fakeRunner(t, mode) {
  const root = mkdtempSync(join(tmpdir(), 'child-guard-test-'))
  const pids = join(root, 'pids.json')
  const script = join(root, 'runner.mjs')
  writeFileSync(script, `
import { spawn } from 'node:child_process'
import { writeFileSync } from 'node:fs'
import { guardChild } from ${JSON.stringify(pathToFileURL(GUARD).href)}
const child = spawn(process.execPath, ['-e', ${JSON.stringify(
    "const g=require('child_process').spawn('sleep',['300'],{detached:true,stdio:'ignore'});console.log(g.pid);setInterval(()=>{},1000)")}],
  { detached: true, stdio: ['ignore', 'pipe', 'ignore'] })
const release = guardChild(child.pid)
child.stdout.once('data', chunk => {
  writeFileSync(${JSON.stringify(pids)}, JSON.stringify({ child: child.pid, grandchild: Number(String(chunk).trim()) }))
  const mode = ${JSON.stringify(mode)}
  if (mode === 'release') { release(); child.stdout.destroy(); child.unref() }
  if (mode === 'exit') process.exit(3)
})
if (${JSON.stringify(mode)} === 'hang') setInterval(() => {}, 1000)
`)
  const runner = spawn(process.execPath, [script], { stdio: 'ignore' })
  const exited = new Promise(r => runner.once('exit', (code, signal) => r({ code, signal })))
  t.after(() => {
    try { runner.kill('SIGKILL') } catch {}
    try {
      const saved = JSON.parse(readFileSync(pids, 'utf8'))
      for (const pid of [saved.child, saved.grandchild]) { try { process.kill(-pid, 'SIGKILL') } catch {} }
    } catch {}
    rmSync(root, { recursive: true, force: true })
  })
  return { runner, exited, read: async () => { assert.ok(await waitFor(() => existsSync(pids)), 'the runner started its child'); await sleep(50); return JSON.parse(readFileSync(pids, 'utf8')) } }
}

for (const signal of ['SIGKILL', 'SIGTERM', 'SIGINT', 'SIGHUP']) {
  test('a runner killed with ' + signal + ' takes its child and the child\'s own process groups with it', async t => {
    const f = fakeRunner(t, 'hang')
    const { child, grandchild } = await f.read()
    assert.ok(alive(child) && alive(grandchild))
    f.runner.kill(signal)
    assert.equal((await f.exited).signal, signal)
    assert.ok(await waitFor(() => !alive(child) && !alive(grandchild)), 'child ' + alive(child) + ', grandchild ' + alive(grandchild))
  })
}

test('a runner that exits on its own while a child is registered stops that child', async t => {
  const f = fakeRunner(t, 'exit')
  const { child, grandchild } = await f.read()
  assert.equal((await f.exited).code, 3)
  assert.ok(await waitFor(() => !alive(child) && !alive(grandchild)))
})

test('a released child is left alone, and the watcher does not keep the runner running', async t => {
  const f = fakeRunner(t, 'release')
  const { child, grandchild } = await f.read()
  let end = null
  f.exited.then(value => { end = value })
  assert.ok(await waitFor(() => end !== null), 'the runner ended on its own')
  assert.equal(end.code, 0)
  await sleep(1500)
  assert.ok(alive(child) && alive(grandchild))
})
