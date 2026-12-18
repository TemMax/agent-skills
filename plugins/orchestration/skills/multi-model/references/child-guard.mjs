#!/usr/bin/env node
// Stops a runner's detached children when the runner itself dies.
//
// A runner starts each model CLI and each verification worker in a process
// group of its own, so a signal sent to the runner never reaches them. The
// runner therefore keeps one small watcher process and tells it, over a pipe,
// which children are running. The pipe closes when the runner ends, however it
// ends (also SIGKILL, which no handler can catch); the watcher then kills
// every child still registered, with the process groups of its descendants.
//
// Not covered: a command the runner runs synchronously (git, the Codex
// preflight) stays in the runner's own process group and is not registered.
import { spawn, spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

const self = fileURLToPath(import.meta.url)

// One row per process: [{ pid, ppid, pgid }]. Empty when ps cannot be run.
export function processTable() {
  const r = spawnSync('ps', ['-axo', 'pid=,ppid=,pgid='], { encoding: 'utf8', timeout: 10000, maxBuffer: 16 * 1024 * 1024 })
  if (r.status !== 0 || typeof r.stdout !== 'string') return []
  return r.stdout.split('\n').map(line => line.trim().split(/\s+/).map(Number))
    .filter(fields => fields.length === 3 && fields.every(Number.isInteger))
    .map(([pid, ppid, pgid]) => ({ pid, ppid, pgid }))
}

// The process groups to kill for the given children: each child's own group
// and the group of every descendant, since a descendant may lead a group of
// its own (a verification worker's check, a tool a model CLI started).
// A registered child always leads its group, so a pid that now belongs to
// another group was reused by an unrelated process and is skipped.
export function treeGroups(table, roots, protect = []) {
  const groups = new Set()
  if (table.length === 0) {
    for (const root of roots) groups.add(root)
  } else {
    const byPid = new Map(table.map(row => [row.pid, row]))
    const byParent = new Map()
    for (const row of table) {
      if (!byParent.has(row.ppid)) byParent.set(row.ppid, [])
      byParent.get(row.ppid).push(row)
    }
    for (const root of roots) {
      const row = byPid.get(root)
      if (row ? row.pgid !== root : !table.some(other => other.pgid === root)) continue
      groups.add(root)
      const seen = new Set([root])
      const stack = [...(byParent.get(root) || [])]
      while (stack.length > 0) {
        const next = stack.pop()
        if (seen.has(next.pid)) continue
        seen.add(next.pid)
        groups.add(next.pgid)
        stack.push(...(byParent.get(next.pid) || []))
      }
    }
  }
  for (const group of [...groups]) if (!Number.isInteger(group) || group <= 1 || protect.includes(group)) groups.delete(group)
  return groups
}

function ownGroup() {
  const r = spawnSync('ps', ['-o', 'pgid=', '-p', String(process.pid)], { encoding: 'utf8', timeout: 10000 })
  const pgid = Number(String(r.stdout || '').trim())
  return Number.isInteger(pgid) && pgid > 1 ? pgid : process.pid
}

export function killTrees(pids) {
  if (pids.length === 0) return []
  const groups = [...treeGroups(processTable(), pids, [ownGroup()])]
  for (const group of groups) { try { process.kill(-group, 'SIGKILL') } catch { /* already gone */ } }
  return groups
}

let watcher
function send(line) {
  if (!watcher) return
  try { watcher.stdin.write(line + '\n') } catch { /* watcher gone: the run goes on unguarded */ }
}

// Registers a detached child (the leader of its process group) and returns
// the function that takes it off the list once it has closed.
export function guardChild(pid) {
  if (!Number.isInteger(pid) || pid <= 1) return () => {}
  if (watcher === undefined) {
    try {
      watcher = spawn(process.execPath, [self, '--watch'], { detached: true, stdio: ['pipe', 'ignore', 'ignore'] })
      watcher.on('error', () => { watcher = null })
      watcher.stdin.on('error', () => {})
      // Neither the watcher nor its pipe keeps the runner alive.
      watcher.unref()
      watcher.stdin.unref?.()
    } catch { watcher = null }
  }
  send('+' + pid)
  let released = false
  return () => {
    if (released) return
    released = true
    send('-' + pid)
  }
}

if (process.argv[1] === self && process.argv[2] === '--watch') {
  const alive = new Set()
  let buffer = '', done = false
  const finish = () => {
    if (done) return
    done = true
    killTrees([...alive])
    process.exit(0)
  }
  process.stdin.setEncoding('utf8')
  process.stdin.on('data', chunk => {
    buffer += chunk
    const lines = buffer.split('\n')
    buffer = lines.pop()
    for (const line of lines) {
      const pid = Number(line.slice(1))
      if (!Number.isInteger(pid) || pid <= 1) continue
      if (line[0] === '+') alive.add(pid)
      else if (line[0] === '-') alive.delete(pid)
    }
  })
  process.stdin.on('end', finish)
  process.stdin.on('error', finish)
}
