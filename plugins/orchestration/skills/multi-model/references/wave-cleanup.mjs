#!/usr/bin/env node
// Removes what a wave left behind — task worktrees, `wave/<id>` branches and,
// on request, run records (a task's verification logs among them, and the
// directory of a --summary kept under .worktrees by a runner given --out) —
// and only what is provably safe to remove: a
// task must be accepted (a finished run's summary.json marks it `ok` at the
// branch's current tip, or --accepted names it), its branch proven integrated
// into the target and its worktree clean. Anything not proven is kept and
// listed with the reason. Host-neutral: no model, no network, nothing
// outside <repo>/.worktrees.
import { spawnSync } from 'node:child_process'
import { lstatSync, readFileSync, readdirSync, realpathSync, rmSync, rmdirSync } from 'node:fs'
import { basename, dirname, isAbsolute, join, relative, resolve, sep } from 'node:path'
import { fileURLToPath } from 'node:url'
import { readPlanJson } from './worktree-env.mjs'

const USAGE = [
  'node wave-cleanup.mjs --repo <abs> [--plan <file> ...]',
  '                      [--wave <n>] [--into <ref>] [--branch <name>]',
  '                      [--summary <file> ...] [--accepted <id> ...]',
  '                      [--records] [--dry-run]',
  'node wave-cleanup.mjs --help',
  '',
  '  --repo <abs>     main checkout, the top level of a git work tree',
  '  --plan <file>    wave plan; repeatable, the task ids are the union;',
  '                   without one (a run that executed no plan) only',
  '                   --branch is handled, and every record is kept;',
  '                   one of --plan and --branch is required',
  '  --wave <n>       only the tasks of wave <n> (with exactly one --plan)',
  '  --into <ref>     integration target (default HEAD of --repo)',
  '  --branch <name>  also delete this local branch when it is integrated;',
  '                   never the integration target itself and never the',
  '                   default branch of a remote',
  '  --summary <file> a run\'s summary.json kept outside the two default',
  '                   directories (a runner given --out); repeatable; one',
  '                   whose directory is gone (an earlier cleanup removed',
  '                   it) is skipped with a line on stderr',
  '  --accepted <id>  this task was accepted although no run record says so',
  '                   (a host that leaves none); repeatable',
  '  --records        also remove the run records of the given plans, the',
  '                   verification-logs/<id> directories of their tasks among',
  '                   them, and the directory of each --summary file that',
  '                   lies inside <repo>/.worktrees but not in a default',
  '                   record directory (those are scanned one level deep);',
  '                   a record directory that holds another run\'s directory',
  '                   which stays (a record that stays, or a run with no',
  '                   summary.json yet) is kept; when a record directory was',
  '                   removed, worktree registrations whose directories are',
  '                   gone are pruned',
  '  --dry-run        run every check, change nothing, and also print the',
  '                   same cleanup as a ready command (below)',
  '',
  'A task is removed only when it is accepted: a summary.json — one named',
  'with --summary, or <repo>/.worktrees/{claude-runner,codex-runner,antigravity-runner}/*/',
  'summary.json — lists it with status "ok" and, when that summary records',
  'the task\'s head, the head is the current tip of wave/<id>; or --accepted',
  'names it. An accepted task still has to be integrated and clean.',
  '',
  'Prints one JSON object: { into, dryRun, removed, kept }. A dry run adds',
  'command: these options without --dry-run, this script\'s path and every',
  'path option absolute, each word quoted for a POSIX shell, so it runs as',
  'it is from any directory.',
  'Exit 0: completed (kept entries are not an error); 1: a removal command',
  'failed; 2: usage error, nothing changed.',
].join('\n')

const SINGLE = ['repo', 'wave', 'into', 'branch']
const REPEATABLE = ['plan', 'summary', 'accepted']
const SWITCHES = ['records', 'dry-run']
const RUNNER_DIRS = ['claude-runner', 'codex-runner', 'antigravity-runner']
const STATE_DIR = 'codex-wave'
// One directory per task, named exactly by the task id.
const LOGS_DIR = 'verification-logs'
// A task id becomes a path segment and a ref segment; anything else is a
// malformed plan, never a path to act on.
const TASK_ID = /^[A-Za-z0-9][A-Za-z0-9._-]*$/
const NOT_ACCEPTED = 'no finished run record marks this task ok'

class UsageError extends Error {}

function oneLine(text) {
  return String(text).split(/\r?\n/).map((s) => s.trim()).filter(Boolean).join(' ')
}

// Repository-selecting variables would silently point every check below at a
// different repository than --repo.
const GIT_ENV = { ...process.env }
for (const key of ['GIT_DIR', 'GIT_WORK_TREE', 'GIT_INDEX_FILE', 'GIT_COMMON_DIR', 'GIT_PREFIX', 'GIT_OBJECT_DIRECTORY']) {
  delete GIT_ENV[key]
}

function git(cwd, ...args) {
  const r = spawnSync('git', ['-C', cwd, ...args], { encoding: 'utf8', env: GIT_ENV })
  return {
    ok: r.status === 0,
    out: (r.stdout || '').trim(),
    error: oneLine(r.stderr || (r.error && r.error.message) || '') || 'git ' + args[0] + ' failed',
  }
}

function lstat(path) {
  try {
    return lstatSync(path)
  } catch {
    return null
  }
}

function real(path) {
  try {
    return realpathSync(path)
  } catch {
    return resolve(path)
  }
}

// The same, spelled the way the file system stores it: a case-insensitive
// file system takes any letter case in a path, and this returns the stored one.
function stored(path) {
  try {
    return realpathSync.native(path)
  } catch {
    return resolve(path)
  }
}

function parseArgs(argv) {
  const options = { plan: [], summary: [], accepted: [] }
  if (argv.includes('--help')) return { help: true }
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i]
    const name = arg.startsWith('--') ? arg.slice(2) : ''
    if (SWITCHES.includes(name)) {
      options[name] = true
      continue
    }
    if (!REPEATABLE.includes(name) && !SINGLE.includes(name)) throw new UsageError('unknown argument: ' + arg)
    const value = argv[i + 1]
    if (value === undefined || value.startsWith('--')) throw new UsageError(arg + ' needs a value')
    i += 1
    if (REPEATABLE.includes(name)) {
      options[name].push(value)
      continue
    }
    if (name in options) throw new UsageError(arg + ' given more than once')
    options[name] = value
  }
  if (options.repo === undefined) throw new UsageError('missing --repo')
  if (options.plan.length === 0 && options.branch === undefined) {
    throw new UsageError('missing --plan (or, for a run that executed no plan, --branch)')
  }
  if (!isAbsolute(options.repo)) throw new UsageError('--repo: absolute path required')
  if (options.wave !== undefined && options.plan.length !== 1) {
    throw new UsageError('--wave is allowed only with exactly one --plan')
  }
  return options
}

function readWaves(planPath) {
  let plan
  try {
    plan = readPlanJson(planPath)
  } catch (error) {
    throw new UsageError('cannot read plan ' + planPath + ': ' + error.message)
  }
  const bad = (what) => new UsageError('malformed plan ' + planPath + ': ' + what)
  if (plan === null || typeof plan !== 'object' || !Array.isArray(plan.waves)) throw bad('`waves` must be an array')
  for (const wave of plan.waves) {
    if (wave === null || typeof wave !== 'object' || !Array.isArray(wave.tasks)) {
      throw bad('every wave needs a `tasks` array')
    }
    for (const task of wave.tasks) {
      if (task === null || typeof task !== 'object' || typeof task.id !== 'string' || !TASK_ID.test(task.id)) {
        throw bad('every task needs a string `id` of letters, digits, ".", "_" and "-"')
      }
    }
  }
  if (!plan.waves.some((wave) => wave.tasks.length > 0)) throw bad('no task in any wave')
  return plan.waves
}

function unique(ids) {
  return [...new Set(ids)]
}

function parseJson(text) {
  try {
    return JSON.parse(text)
  } catch {
    return null
  }
}

function readJson(path) {
  const stat = lstat(path)
  if (stat === null || !stat.isFile()) return null
  try {
    return parseJson(readFileSync(path, 'utf8'))
  } catch {
    return null
  }
}

function children(dir) {
  try {
    return readdirSync(dir).sort()
  } catch {
    return []
  }
}

// A --summary taken once where the file system finds its directory (symbolic
// links and `..` resolved by the kernel, as a read resolves them, not as a
// string join would), the file name kept as given: every later step reads,
// classifies and prints this one path. One whose directory is gone stays as
// given, made absolute without resolving `..` as text, so it cannot name
// another directory that exists.
function canonical(file) {
  if (lstat(dirname(file)) !== null) return join(stored(dirname(file)), basename(file))
  return isAbsolute(file) ? file : process.cwd() + sep + file
}

// A --plan where the file system finds it; one it cannot find stays as given,
// so reading it fails rather than reading another file.
function canonicalPlan(plan) {
  try {
    return realpathSync.native(plan)
  } catch {
    return plan
  }
}

// A --summary whose directory no longer exists names a record an earlier
// cleanup removed: nothing is left to read or to remove, so the same
// after-the-merge command can run again.
function gone(file) {
  return lstat(dirname(file)) === null
}

// The summaries acceptance is read from: every --summary file, then every
// run directory under the two default runner directories. A symbolic link
// on the way to a default summary is never followed.
function readSummaries(files, worktrees) {
  const summaries = files.filter((file) => {
    if (!gone(file)) return true
    // Named, so a mistyped path does not pass unseen.
    process.stderr.write('wave-cleanup: skipped --summary ' + file + ': its directory does not exist\n')
    return false
  }).map((file) => {
    try {
      return parseJson(readFileSync(file, 'utf8'))
    } catch (error) {
      throw new UsageError('cannot read --summary ' + file + ': ' + error.message)
    }
  })
  const root = lstat(worktrees)
  for (const name of root !== null && root.isDirectory() ? RUNNER_DIRS : []) {
    const dir = join(worktrees, name)
    const stat = lstat(dir)
    if (stat === null || !stat.isDirectory()) continue
    for (const child of children(dir)) {
      const childStat = lstat(join(dir, child))
      if (childStat === null || !childStat.isDirectory()) continue
      summaries.push(readJson(join(dir, child, 'summary.json')))
    }
  }
  return summaries.filter((summary) => summary !== null && typeof summary === 'object' && Array.isArray(summary.tasks))
}

function fail(message) {
  process.stderr.write('wave-cleanup: ' + oneLine(message) + '\n')
  process.exit(2)
}

function shellQuote(value) {
  return /^[A-Za-z0-9_@%+=:,.\/-]+$/.test(value) ? value : "'" + value.replace(/'/g, "'\\''") + "'"
}

// The same cleanup without --dry-run, as a summary's `After the merge:` line
// carries it: this script's own path and the --plan and --summary paths this
// run read and classified (see canonical), so nothing depends on the directory
// it is run from, and --into as given (absent when it was not given).
function readyCommand(options, repo) {
  const words = ['node', fileURLToPath(import.meta.url), '--repo', repo]
  for (const plan of options.plan) words.push('--plan', plan)
  if (options.wave !== undefined) words.push('--wave', options.wave)
  if (options.into !== undefined) words.push('--into', options.into)
  if (options.records) words.push('--records')
  for (const file of options.summary) words.push('--summary', file)
  if (options.branch !== undefined) words.push('--branch', options.branch)
  for (const id of options.accepted) words.push('--accepted', id)
  return words.map(shellQuote).join(' ')
}

// ---- everything up to `main` validates; nothing is changed before it ----

let options
let command
let repo
let planIds
let taskIds
let into
let intoTree
let summaries
try {
  options = parseArgs(process.argv.slice(2))
  if (options.help) {
    console.log(USAGE)
    process.exit(0)
  }
  repo = resolve(options.repo)
  const top = git(repo, 'rev-parse', '--show-toplevel')
  if (!top.ok || real(top.out) !== real(repo)) throw new UsageError('--repo is not the top level of a git work tree: ' + repo)

  options.plan = options.plan.map(canonicalPlan)
  options.summary = options.summary.map(canonical)
  const plans = options.plan.map(readWaves)
  planIds = unique(plans.flat().flatMap((wave) => wave.tasks.map((task) => task.id)))
  taskIds = planIds
  if (options.wave !== undefined) {
    const waves = plans[0].filter((wave) => String(wave.wave) === options.wave)
    if (waves.length === 0) throw new UsageError('--wave ' + options.wave + ' names no wave of ' + options.plan[0])
    taskIds = unique(waves.flatMap((wave) => wave.tasks.map((task) => task.id)))
  }
  const stranger = options.accepted.find((id) => !planIds.includes(id))
  if (stranger !== undefined) throw new UsageError('--accepted names no task of the given plans: ' + stranger)
  summaries = readSummaries(options.summary, join(repo, '.worktrees'))

  command = readyCommand(options, repo)
  options.into ??= 'HEAD'
  const commit = git(repo, 'rev-parse', '--verify', '--quiet', '--end-of-options', options.into + '^{commit}')
  if (!commit.ok || !/^[0-9a-f]{40,64}$/.test(commit.out)) {
    throw new UsageError('--into does not resolve to a commit: ' + options.into)
  }
  into = commit.out
  const tree = git(repo, 'rev-parse', '--verify', '--quiet', into + '^{tree}')
  if (!tree.ok) throw new UsageError('--into does not resolve to a commit: ' + options.into)
  intoTree = tree.out
} catch (error) {
  if (error instanceof UsageError) fail(error.message)
  throw error
}

const dryRun = options['dry-run'] === true
const worktreesDir = join(repo, '.worktrees')
const removed = []
const kept = []
let removalFailed = false

function branchTip(name) {
  const r = git(repo, 'show-ref', '--verify', '--hash', 'refs/heads/' + name)
  return r.ok && /^[0-9a-f]{40,64}$/.test(r.out) ? r.out : null
}

// Integrated: the tip is already an ancestor of the target, or merging it
// into the target would produce exactly the target's tree (a squash). Every
// other outcome — a conflict, an error, a git without merge-tree
// --write-tree — is "not proven" and reads as false.
function integrated(tip) {
  if (git(repo, 'merge-base', '--is-ancestor', tip, into).ok) return true
  const merged = git(repo, 'merge-tree', '--write-tree', into, tip)
  return merged.ok && merged.out.split('\n')[0].trim() === intoTree
}

function isRepoWorktree(path, stat) {
  if (!stat.isDirectory()) return false
  const top = git(path, 'rev-parse', '--show-toplevel')
  if (!top.ok || real(top.out) !== real(path)) return false
  const own = git(path, 'rev-parse', '--path-format=absolute', '--git-common-dir')
  const main = git(repo, 'rev-parse', '--path-format=absolute', '--git-common-dir')
  return own.ok && main.ok && real(own.out) === real(main.out)
}

// Accepted: --accepted names the task, or a summary marks it `ok` — and, when
// that summary recorded the task's head, the branch still sits on it. Without
// a branch there is no tip to hold a summary against, so only --accepted counts.
function accepted(id, tip) {
  if (options.accepted.includes(id)) return true
  if (tip === null) return false
  return summaries.some((summary) => {
    const ok = summary.tasks.some((task) => task !== null && typeof task === 'object'
      && task.id === id && task.status === 'ok')
    if (!ok) return false
    const recorded = summary.recovery !== null && typeof summary.recovery === 'object'
      && summary.recovery.tasks !== null && typeof summary.recovery.tasks === 'object'
      && Object.hasOwn(summary.recovery.tasks, id) ? summary.recovery.tasks[id] : null
    const head = recorded !== null && typeof recorded === 'object' ? recorded.head : undefined
    return typeof head !== 'string' || head === tip
  })
}

// Step A. `left` records, per task, whether a branch or a worktree remains
// after this step (in a dry run: would remain) — step C decides on that.
const left = new Map()

function cleanTask(id) {
  const branch = 'wave/' + id
  const path = join(worktreesDir, 'wave-' + id)
  const tip = branchTip(branch)
  const stat = lstat(path)
  left.set(id, tip !== null || stat !== null)
  if (tip === null && stat === null) return

  const keep = (reason, branchReason = reason) => {
    if (stat !== null) kept.push({ kind: 'worktree', task: id, path, reason })
    if (tip !== null) kept.push({ kind: 'branch', task: id, branch, reason: branchReason })
  }

  // First of all: a branch without commits of its own is an ancestor of the
  // target, so integration alone cannot tell a finished task from one that
  // has not committed yet.
  if (!accepted(id, tip)) return keep(NOT_ACCEPTED)
  if (tip !== null && !integrated(tip)) return keep('not integrated into ' + options.into)
  if (stat !== null) {
    if (!isRepoWorktree(path, stat)) return keep('not a git worktree')
    if (tip === null) return keep('no ' + branch + ' branch')
    const head = git(path, 'rev-parse', '--verify', '--quiet', 'HEAD^{commit}')
    if (!head.ok || head.out !== tip) return keep('worktree HEAD differs from ' + branch)
    const status = git(path, 'status', '--porcelain', '--untracked-files=all')
    if (!status.ok) return keep(status.error)
    if (status.out !== '') return keep('uncommitted changes')

    // --force is safe only because every check above passed.
    if (!dryRun) {
      const gone = git(repo, 'worktree', 'remove', '--force', path)
      if (!gone.ok) {
        removalFailed = true
        return keep(gone.error)
      }
    }
    removed.push({ kind: 'worktree', task: id, path })
  }
  if (!dryRun) {
    const gone = git(repo, 'branch', '-D', branch)
    if (!gone.ok) {
      removalFailed = true
      kept.push({ kind: 'branch', task: id, branch, reason: gone.error })
      return
    }
  }
  removed.push({ kind: 'branch', task: id, branch, tip })
  left.set(id, false)
}

function checkedOutIn(name) {
  const list = git(repo, 'worktree', 'list', '--porcelain')
  if (!list.ok) return { error: list.error }
  let path = null
  for (const line of list.out.split('\n')) {
    if (line.startsWith('worktree ')) path = line.slice('worktree '.length)
    else if (line === 'branch refs/heads/' + name) return { path }
  }
  return {}
}

// Why a branch must stay whatever the integration check says: it is the
// integration target itself (trivially integrated into its own
// remote-tracking branch) or the default branch of a remote. `into` is the
// --into value as given, not the commit it resolved to.
function protectedBranch(name, into) {
  const list = git(repo, 'remote')
  if (!list.ok) return { error: list.error }
  const remotes = list.out.split('\n').filter(Boolean)
  const targets = [name, 'refs/heads/' + name]
  for (const remote of remotes) targets.push(remote + '/' + name, 'refs/remotes/' + remote + '/' + name)
  if (targets.includes(into)) return { reason: 'is the integration target' }
  for (const remote of remotes) {
    const head = git(repo, 'symbolic-ref', '--quiet', 'refs/remotes/' + remote + '/HEAD')
    if (head.ok && head.out === 'refs/remotes/' + remote + '/' + name) return { reason: 'is the default branch' }
  }
  return {}
}

// Step B.
function cleanBranch(name) {
  if (taskIds.some((id) => 'wave/' + id === name)) return // step A decided it
  const tip = branchTip(name)
  if (tip === null) return
  const keep = (reason) => kept.push({ kind: 'branch', branch: name, reason })
  const where = checkedOutIn(name)
  if (where.error !== undefined) return keep(where.error)
  if (where.path !== undefined) return keep('checked out in ' + where.path)
  const guard = protectedBranch(name, options.into)
  if (guard.error !== undefined) return keep(guard.error)
  if (guard.reason !== undefined) return keep(guard.reason)
  if (!integrated(tip)) return keep('not integrated into ' + options.into)
  if (!dryRun) {
    const gone = git(repo, 'branch', '-D', name)
    if (!gone.ok) {
      removalFailed = true
      return keep(gone.error)
    }
  }
  removed.push({ kind: 'branch', branch: name, tip })
}

function stillLeft(id) {
  if (!left.has(id)) {
    left.set(id, branchTip('wave/' + id) !== null || lstat(join(worktreesDir, 'wave-' + id)) !== null)
  }
  return left.get(id)
}

function ofPlans(ids) {
  return ids !== null && ids.length > 0 && ids.every((id) => typeof id === 'string' && planIds.includes(id))
}

// The first files a runner writes into its --out, long before summary.json:
// the Claude runner's launch script, the Codex runner's verdict schema, and
// the progress log of both.
const RUN_STARTED = ['launch.workflow.mjs', 'verdict.schema.json', 'progress.log']

// A record directory goes whole, so one that holds another run's directory
// goes only when that run's record would go too: its summary.json is a record
// of the given plans none of whose tasks is still left. A run with no
// summary.json yet (still running, or killed) always stays. A checkout the run
// added inside its record (a judge's or a supervisor's, whose .git is a file)
// belongs to that run and is not searched; a repository of its own (a .git
// directory) stays.
function heldRecord(dir) {
  const stack = [dir]
  while (stack.length > 0) {
    const current = stack.pop()
    for (const child of children(current)) {
      const path = join(current, child)
      const stat = lstat(path)
      if (stat === null || stat.isSymbolicLink() || !stat.isDirectory()) continue
      const dotGit = lstat(join(path, '.git'))
      if (dotGit !== null && dotGit.isFile()) continue
      if (dotGit !== null) return path
      if (lstat(join(path, 'summary.json')) !== null) {
        const ids = summaryIds(path)
        if (!ofPlans(ids) || ids.some(stillLeft)) return path
      } else if (RUN_STARTED.some((name) => lstat(join(path, name)) !== null)) {
        return path
      }
      stack.push(path)
    }
  }
  return null
}

// One run record or state file: `ids` is null when it is not this plan's.
function cleanRecord(kind, path, ids, remove) {
  const keep = (reason) => kept.push({ kind, path, reason })
  if (!ofPlans(ids)) return keep('not a run record of the given plans')
  const busy = ids.find(stillLeft)
  if (busy !== undefined) return keep('task ' + busy + ' still has a branch or worktree')
  const stat = kind === 'record' ? lstat(path) : null
  const held = stat !== null && stat.isDirectory() ? heldRecord(path) : null
  if (held !== null) return keep('holds ' + held + ', which stays')
  if (!dryRun) {
    try {
      remove(path)
    } catch (error) {
      removalFailed = true
      return keep(oneLine(error.message))
    }
  }
  removed.push({ kind, path })
}

function summaryIds(dir) {
  const summary = readJson(join(dir, 'summary.json'))
  if (summary === null || typeof summary !== 'object' || !Array.isArray(summary.tasks)) return null
  return summary.tasks.map((task) => (task !== null && typeof task === 'object' ? task.id : undefined))
}

function stateIds(file) {
  const state = readJson(file)
  if (state === null || typeof state !== 'object' || typeof state.repoPath !== 'string') return null
  if (state.tasks === null || typeof state.tasks !== 'object' || Array.isArray(state.tasks)) return null
  if (!isAbsolute(state.repoPath) || real(state.repoPath) !== real(repo)) return null
  return Object.keys(state.tasks)
}

const UNRECOGNIZED = 'not recognized as a run record of the given plans'

// The records of runs given an --out of their own: the directory of each
// --summary file inside .worktrees, taken where it really is (symbolic links
// resolved; one outside .worktrees is listed at that real place). The default
// runner, state and log directories are left to the scan in step C;
// .worktrees itself and a task's worktree are never a record; a directory in
// another git work tree is kept. Each entry is { path } to decide, or
// { path, reason } to keep (with `task` when it lies in that task's worktree).
// One entry per directory, whatever the order of the --summary options: a
// reason to keep wins. Deepest first, so a record inside another one is
// decided before it.
function summaryRecords() {
  const records = new Map()
  const add = (record) => {
    const before = records.get(record.path)
    if (before === undefined || (before.reason === undefined && record.reason !== undefined)) {
      records.set(record.path, record)
    }
  }
  // Stored spelling, so a path in other letter case still names the same
  // directory, default ones included.
  const root = stored(worktreesDir)
  for (const file of options.summary) {
    const named = file
    if (gone(named)) continue
    const dir = stored(dirname(named))
    const rel = relative(root, dir)
    if (rel === '..' || rel.startsWith('..' + sep) || isAbsolute(rel)) {
      add({ path: dir, reason: 'outside ' + worktreesDir })
      continue
    }
    const parts = rel === '' ? [] : rel.split(sep)
    if ([...RUNNER_DIRS, STATE_DIR, LOGS_DIR].includes(parts[0])) continue
    const path = join(worktreesDir, ...parts)
    if (parts.length === 0) {
      add({ path, reason: 'not a run record directory' })
      continue
    }
    const task = planIds.find((id) => parts[0] === 'wave-' + id)
    if (task !== undefined) {
      add({ path, task, reason: 'inside the worktree of task ' + task })
      continue
    }
    const top = git(path, 'rev-parse', '--show-toplevel')
    if (!top.ok || real(top.out) !== real(repo)) {
      add({ path, reason: 'inside another git work tree' })
      continue
    }
    add(basename(named) === 'summary.json' ? { path } : { path, reason: 'the --summary file is not named summary.json' })
  }
  return [...records.values()].sort((a, b) => b.path.split(sep).length - a.path.split(sep).length
    || (a.path < b.path ? -1 : a.path > b.path ? 1 : 0))
}

// Step C.
function cleanRecords() {
  const root = lstat(worktreesDir)
  if (root === null) return
  if (root.isSymbolicLink()) return kept.push({ kind: 'other', path: worktreesDir, reason: 'symbolic link' })
  if (!root.isDirectory()) return

  const removedBefore = removed.length
  const known = new Set([...RUNNER_DIRS, STATE_DIR, LOGS_DIR, ...taskIds.map((id) => 'wave-' + id)])
  for (const name of [...RUNNER_DIRS, STATE_DIR]) {
    const dir = join(worktreesDir, name)
    const stat = lstat(dir)
    if (stat === null) continue
    if (stat.isSymbolicLink()) {
      kept.push({ kind: 'other', path: dir, reason: 'symbolic link' })
      continue
    }
    if (!stat.isDirectory()) {
      kept.push({ kind: 'other', path: dir, reason: UNRECOGNIZED })
      continue
    }
    const isState = name === STATE_DIR
    const kind = isState ? 'state' : 'record'
    for (const child of children(dir)) {
      const path = join(dir, child)
      const childStat = lstat(path)
      if (childStat === null) continue
      if (isState && !child.endsWith('.json')) kept.push({ kind: 'other', path, reason: UNRECOGNIZED })
      else if (childStat.isSymbolicLink()) kept.push({ kind, path, reason: 'symbolic link' })
      else if (isState) cleanRecord(kind, path, stateIds(path), (file) => rmSync(file))
      else {
        cleanRecord(kind, path, childStat.isDirectory() ? summaryIds(path) : null,
          (target) => rmSync(target, { recursive: true }))
      }
    }
  }
  const logs = join(worktreesDir, LOGS_DIR)
  const logsStat = lstat(logs)
  if (logsStat !== null && logsStat.isSymbolicLink()) kept.push({ kind: 'other', path: logs, reason: 'symbolic link' })
  else if (logsStat !== null && !logsStat.isDirectory()) kept.push({ kind: 'other', path: logs, reason: UNRECOGNIZED })
  else if (logsStat !== null) {
    for (const child of children(logs)) {
      const path = join(logs, child)
      const childStat = lstat(path)
      if (childStat === null) continue
      if (childStat.isSymbolicLink()) kept.push({ kind: 'record', path, reason: 'symbolic link' })
      else {
        cleanRecord('record', path, childStat.isDirectory() ? [child] : null,
          (target) => rmSync(target, { recursive: true }))
      }
    }
  }
  // Decided before anything was removed. A record inside a task's worktree
  // goes with that worktree when step A removed it — in a dry run, would.
  const fromSummaries = summaryRecordsAtStart.filter((record) => record.task === undefined
    || !removed.some((item) => item.kind === 'worktree' && item.task === record.task))
  const named = new Set(fromSummaries.map((record) => record.path))
  // The directories between .worktrees and a named record that lies in this
  // work tree: what else they hold is reported, and they go once the records
  // were their only content. Nothing is walked on the way to a record kept for
  // a reason (one in another work tree or in a task's worktree, say).
  const between = new Set()
  for (const { path, reason } of fromSummaries) {
    if (reason !== undefined) continue
    for (let dir = dirname(path); dir.startsWith(worktreesDir + sep); dir = dirname(dir)) between.add(dir)
  }
  for (const record of fromSummaries) {
    if (record.reason !== undefined) {
      kept.push({ kind: 'record', path: record.path, reason: record.reason })
      continue
    }
    // Removed meanwhile by something else: nothing is left to decide.
    if (lstat(record.path) === null) continue
    // Deepest first: an entry kept inside this record is already listed.
    const inner = kept.find((item) => typeof item.path === 'string' && item.path.startsWith(record.path + sep))
    if (inner !== undefined) kept.push({ kind: 'record', path: record.path, reason: 'holds ' + inner.path + ', which stays' })
    else cleanRecord('record', record.path, summaryIds(record.path), (target) => rmSync(target, { recursive: true }))
  }
  const unrecognized = (dir) => {
    for (const child of children(dir)) {
      const path = join(dir, child)
      if (named.has(path)) continue
      if (between.has(path)) unrecognized(path)
      else kept.push({ kind: 'other', path, reason: UNRECOGNIZED })
    }
  }
  for (const child of children(worktreesDir)) {
    const path = join(worktreesDir, child)
    if (known.has(child) || named.has(path)) continue
    if (between.has(path)) unrecognized(path)
    else kept.push({ kind: 'other', path, reason: UNRECOGNIZED })
  }
  if (dryRun) return
  for (const dir of [...between].sort((a, b) => b.length - a.length)) {
    const stat = lstat(dir)
    if (stat === null || !stat.isDirectory() || children(dir).length > 0) continue
    try {
      rmdirSync(dir)
    } catch {
      // Not empty after all (a concurrent writer): leaving it is the safe outcome.
    }
  }
  for (const dir of [...RUNNER_DIRS, STATE_DIR, LOGS_DIR].map((name) => join(worktreesDir, name)).concat(worktreesDir)) {
    const stat = lstat(dir)
    if (stat === null || !stat.isDirectory() || children(dir).length > 0) continue
    try {
      rmdirSync(dir)
    } catch {
      // Not empty after all (a concurrent writer): leaving it is the safe outcome.
    }
  }
  // A removed record directory may have held a judge's or supervisor's
  // checkout that a killed runner left registered; prune drops only the
  // registrations whose directories no longer exist.
  if (removed.slice(removedBefore).some((item) => item.kind === 'record')) {
    const pruned = git(repo, 'worktree', 'prune')
    if (!pruned.ok) process.stderr.write('wave-cleanup: git worktree prune failed: ' + pruned.error + '\n')
  }
}

// A removal changes what a path resolves to, so the --summary directories are
// classified before step A removes anything.
const summaryRecordsAtStart = options.records ? summaryRecords() : []
for (const id of taskIds) cleanTask(id)
if (options.branch !== undefined) cleanBranch(options.branch)
if (options.records) cleanRecords()

console.log(JSON.stringify({ into, dryRun, removed, kept, ...(dryRun ? { command } : {}) }, null, 2))
process.exit(removalFailed ? 1 : 0)
