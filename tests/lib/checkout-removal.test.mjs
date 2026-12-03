import { test } from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, mkdirSync, mkdtempSync, readdirSync, realpathSync, rmSync, utimesSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { spawn, spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import { removeCheckout, trashRoot } from '../../plugins/orchestration/skills/multi-model/references/checkout-removal.mjs'

const MODULE = fileURLToPath(new URL('../../plugins/orchestration/skills/multi-model/references/checkout-removal.mjs', import.meta.url))

function fixture(t) {
  const root = realpathSync(mkdtempSync(join(tmpdir(), 'checkout-removal-')))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  const repo = join(root, 'repo'); mkdirSync(repo)
  const git = (...args) => {
    const r = spawnSync('git', ['-C', repo, ...args], { encoding: 'utf8' })
    assert.equal(r.status, 0, r.stderr); return r.stdout.trim()
  }
  git('init', '-q'); git('config', 'user.name', 'Test'); git('config', 'user.email', 'test@example.invalid')
  git('config', 'commit.gpgsign', 'false')
  writeFileSync(join(repo, '.gitignore'), 'node_modules/\n')
  writeFileSync(join(repo, 'a.txt'), 'base'); git('add', '.'); git('commit', '-qm', 'base')
  const add = (name) => {
    const checkout = join(root, name)
    git('worktree', 'add', '-q', '--detach', checkout, 'HEAD')
    // Ignored build outputs: what makes an in-place removal slow.
    for (let i = 0; i < 20; i++) {
      mkdirSync(join(checkout, 'node_modules', 'p' + i), { recursive: true })
      writeFileSync(join(checkout, 'node_modules', 'p' + i, 'index.js'), 'x')
    }
    return checkout
  }
  return { root, repo, git, add }
}

async function until(condition, ms = 10000) {
  const end = Date.now() + ms
  while (Date.now() < end) { if (condition()) return true; await new Promise(r => setTimeout(r, 50)) }
  return condition()
}

const listed = (git, path) => git('worktree', 'list', '--porcelain').split('\n').includes('worktree ' + path)

test('the checkout is gone at once, git forgets it and its files are deleted', async t => {
  const { repo, git, add } = fixture(t)
  const checkout = add('review.checkout')
  const result = removeCheckout(repo, checkout)
  assert.deepEqual(result, { ok: true, moved: true })
  assert.equal(existsSync(checkout), false)
  assert.equal(listed(git, checkout), false)
  const trash = trashRoot(repo)
  assert.ok(trash.startsWith(join(repo, '.git')), trash)
  assert.ok(await until(() => readdirSync(trash).length === 0), 'trash still holds ' + readdirSync(trash))
  assert.equal(git('status', '--porcelain'), '')
})

test('the deletion outlives the process group of the caller', async t => {
  const { repo, add } = fixture(t)
  const checkout = add('verify.checkout')
  // The caller removes the checkout and its whole group is killed at once,
  // as a runner kills a finished child's group.
  const script = `import { removeCheckout } from ${JSON.stringify(MODULE)}
    const r = removeCheckout(${JSON.stringify(repo)}, ${JSON.stringify(checkout)})
    process.stdout.write(JSON.stringify(r))
    process.kill(-process.pid, 'SIGKILL')`
  const child = spawn(process.execPath, ['--input-type=module', '-e', script], { detached: true, stdio: ['ignore', 'pipe', 'inherit'] })
  let out = ''
  child.stdout.on('data', d => { out += d })
  await new Promise(r => child.once('close', r))
  assert.deepEqual(JSON.parse(out), { ok: true, moved: true })
  const trash = trashRoot(repo)
  assert.ok(await until(() => readdirSync(trash).length === 0), 'trash still holds ' + readdirSync(trash))
})

test('a removal deletes entries an earlier one left for over an hour, not newer ones', async t => {
  const { repo, add } = fixture(t)
  const trash = trashRoot(repo)
  const old = join(trash, 'checkout-old'), fresh = join(trash, 'checkout-fresh')
  mkdirSync(join(old, 'checkout'), { recursive: true }); mkdirSync(join(fresh, 'checkout'), { recursive: true })
  const hourAgo = (Date.now() - 2 * 60 * 60 * 1000) / 1000
  utimesSync(old, hourAgo, hourAgo)
  assert.equal(removeCheckout(repo, add('review.checkout')).ok, true)
  assert.ok(await until(() => !existsSync(old)), 'stale entry kept')
  assert.ok(await until(() => readdirSync(trash).length === 1))
  assert.equal(existsSync(fresh), true)
})

test('without a trash the checkout is removed in place', t => {
  const { root, repo, git, add } = fixture(t)
  const checkout = add('review.checkout')
  const blocker = join(root, 'not-a-directory'); writeFileSync(blocker, '')
  const result = removeCheckout(repo, checkout, { root: join(blocker, 'trash') })
  assert.deepEqual(result, { ok: true, moved: false })
  assert.equal(existsSync(checkout), false)
  assert.equal(listed(git, checkout), false)
})

test('a checkout already gone is only pruned', t => {
  const { repo, git, add } = fixture(t)
  const checkout = add('review.checkout')
  rmSync(checkout, { recursive: true, force: true })
  assert.deepEqual(removeCheckout(repo, checkout), { ok: true, moved: false })
  assert.equal(listed(git, checkout), false)
})

test('another worktree whose folder is missing keeps its record', t => {
  const { repo, git, add } = fixture(t)
  // A worktree on an unmounted volume: registered, folder absent.
  const away = add('on-unmounted-volume')
  rmSync(away, { recursive: true, force: true })
  assert.equal(removeCheckout(repo, add('review.checkout')).ok, true)
  assert.equal(listed(git, away), true)
})

test('read-only directories in the build outputs are deleted too', async t => {
  const { repo, add } = fixture(t)
  const checkout = add('review.checkout')
  const locked = join(checkout, 'node_modules', 'p0')
  spawnSync('chmod', ['0555', locked])
  t.after(() => spawnSync('chmod', ['-R', 'u+w', trashRoot(repo)]))
  assert.deepEqual(removeCheckout(repo, checkout), { ok: true, moved: true })
  const trash = trashRoot(repo)
  assert.ok(await until(() => readdirSync(trash).length === 0), 'trash still holds ' + readdirSync(trash))
})

test('a folder git did not register is not removed', t => {
  const { root, repo } = fixture(t)
  const stranger = join(root, 'review.checkout'); mkdirSync(stranger); writeFileSync(join(stranger, 'keep'), 'x')
  assert.equal(removeCheckout(repo, stranger).ok, false)
  assert.equal(existsSync(join(stranger, 'keep')), true)
})
