// Removes a disposable checkout (a review or verification worktree) without
// leaving its files behind.
//
// A checkout whose build outputs were cloned holds hundreds of thousands of
// files (node_modules alone), and deleting them takes minutes. Deleted in
// place under a deadline, the removal is cut off half way and the checkout
// stays on disk; deleted by a background process of the caller, it dies when
// the runner kills the caller's process group. So the checkout is moved aside
// into the repository's trash (a rename, instant on the same volume), git's
// record of this one worktree is deleted, and its files are deleted by a
// process in a session of its own that outlives the caller. Each removal also
// deletes what an earlier one left in the trash for over an hour, so a
// deletion that did not finish (a reboot) is retried. Where the checkout
// cannot be moved (another volume), it is removed in place with no deadline.
import { spawn, spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, renameSync, rmSync, statSync } from 'node:fs'
import { isAbsolute, join, resolve } from 'node:path'

// Under the repository's git directory: never in a commit, never in
// `git status`, and on the repository's volume.
export const TRASH_DIR = 'wave-trash'
const STALE_MS = 60 * 60 * 1000

function commonDir(repo) {
  const r = spawnSync('git', ['-C', repo, 'rev-parse', '--git-common-dir'], { encoding: 'utf8' })
  if (r.status !== 0) return null
  const dir = r.stdout.trim()
  return isAbsolute(dir) ? dir : join(repo, dir)
}

export function trashRoot(repo) {
  const common = commonDir(repo)
  return common === null ? null : join(common, TRASH_DIR)
}

const real = path => { try { return realpathSync(path) } catch { return resolve(path) } }

// The worktree's own record (`<common>/worktrees/<id>`): the one whose gitdir
// file names this checkout. `git worktree prune` would also drop the record
// of any other worktree whose folder is missing right now (an unmounted
// volume, a folder moved without `git worktree repair`).
function worktreeRecord(common, checkout) {
  const records = join(common, 'worktrees'), want = real(join(checkout, '.git'))
  let ids = []
  try { ids = readdirSync(records) } catch { return null }
  for (const id of ids) {
    try {
      const named = readFileSync(join(records, id, 'gitdir'), 'utf8').trim()
      if (real(resolve(join(records, id), named)) === want) return join(records, id)
    } catch { /* not a worktree record */ }
  }
  return null
}

// Read-only directories in build outputs (0555) would stop a plain rm.
function deleteDetached(paths) {
  if (paths.length === 0) return
  try {
    const child = spawn('sh', ['-c', 'chmod -R u+w -- "$@" 2>/dev/null; rm -rf -- "$@"', 'wave-trash', ...paths],
      { detached: true, stdio: 'ignore' })
    child.on('error', () => {})
    child.unref()
  } catch { /* the next removal retries stale entries */ }
}

function staleEntries(root, now) {
  let names = []
  try { names = readdirSync(root) } catch { return [] }
  return names.map(name => join(root, name)).filter(path => {
    try { return now - statSync(path).mtimeMs > STALE_MS } catch { return false }
  })
}

// Returns { ok, moved, error }. ok means git no longer lists the checkout and
// its path is free; the files may still be in the trash while they are deleted.
export function removeCheckout(repo, checkout, { root = trashRoot(repo), now = Date.now() } = {}) {
  const common = commonDir(repo)
  const record = common === null ? null : worktreeRecord(common, checkout)
  if (root && record && existsSync(checkout)) {
    let trash
    try {
      mkdirSync(root, { recursive: true, mode: 0o700 })
      const stale = staleEntries(root, now)
      trash = mkdtempSync(join(root, 'checkout-'))
      renameSync(checkout, join(trash, 'checkout'))
      rmSync(record, { recursive: true, force: true })
      deleteDetached([trash, ...stale])
      return { ok: true, moved: true }
    } catch {
      // Not moved (another volume, no trash): the empty trash entry goes, the
      // checkout is removed in place below.
      if (trash && existsSync(join(trash, 'checkout'))) {
        try { renameSync(join(trash, 'checkout'), checkout) } catch { /* removed in place from the trash below */ }
      }
      if (trash && !existsSync(join(trash, 'checkout'))) deleteDetached([trash])
    }
  }
  if (!existsSync(checkout) && record) {
    // The folder is already gone: only its record is left.
    try { rmSync(record, { recursive: true, force: true }); return { ok: true, moved: false } }
    catch (error) { return { ok: false, moved: false, error: 'worktree record: ' + error.message } }
  }
  const removed = spawnSync('git', ['-C', repo, 'worktree', 'remove', '--force', checkout], { encoding: 'utf8' })
  if (removed.status === 0) return { ok: true, moved: false }
  return { ok: false, moved: false, error: 'git worktree remove: ' + (removed.stderr || removed.error?.message || 'failed') }
}
