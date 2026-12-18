import { test } from 'node:test'
import assert from 'node:assert/strict'
import { spawn, spawnSync } from 'node:child_process'
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, existsSync, rmSync, realpathSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'

const runner = resolve('plugins/orchestration/skills/multi-model/references/antigravity-wave-runner.mjs')
const AGY = { supervisor: { model: 'gemini-4-neon', effort: 'high' }, executor: { model: 'gemini-4-hydrogen', effort: 'high' } }
const CLAUDE = { supervisor: { model: 'claude-opus-5', effort: 'high' }, executor: { model: 'claude-sonnet-5-5', effort: 'medium' } }

function fixture(t, roles = AGY) {
  const root = mkdtempSync(join(tmpdir(), 'agy-runner-test-'))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  const repo = join(root, 'repo'); mkdirSync(repo, { recursive: true })
  function git(...args) {
    const r = spawnSync('git', ['-C', repo, ...args], { encoding: 'utf8' })
    assert.equal(r.status, 0, r.stderr); return r.stdout.trim()
  }
  git('init', '-b', 'main'); git('config', 'user.name', 'Test'); git('config', 'user.email', 'test@example.invalid')
  git('config', 'commit.gpgsign', 'false')
  writeFileSync(join(repo, 'README.md'), 'base'); git('add', '.'); git('commit', '-m', 'base')
  const base = git('rev-parse', 'HEAD')
  const remote = join(root, 'origin.git')
  assert.equal(spawnSync('git', ['init', '--bare', remote]).status, 0)
  git('remote', 'add', 'origin', remote); git('push', 'origin', 'main')
  const wave = { wave: 1, supervisor: roles.supervisor,
    tasks: [{ id: 'one', branch: 'wave/one', executor: roles.executor, ladder: [],
      contract: { files_allowed: ['src/**'], files_forbidden: [], forbidden_moves: [], report_must_answer: [],
        must_run: [{ cmd: 'test -f src/one.txt', evidence: 'required', cache: 'artifact' }] } }] }
  const plan = join(root, 'plan.md')
  writeFileSync(plan, 'status: draft\nbase: pending\n```json wave-plan\n'
    + JSON.stringify({ waves: [wave], ci: 'none: fixture has no CI', e2e: 'not-applicable: fixture has no flows' })
    + '\n```\n\n## Task one\n\nCreate src/one.txt.\n')
  // A stub agy: the prompt follows -p; it records argv and cwd, and an executor
  // writes src/one.txt in its cwd without committing. A call with
  // --conversation reports the conversation's running usage total. As on the
  // real agy, output_tokens already contains thinking_tokens.
  const cli = join(root, 'agy-stub')
  writeFileSync(cli, `#!/usr/bin/env node
import { readFileSync, writeFileSync, mkdirSync, appendFileSync, existsSync } from 'node:fs';
const argv=process.argv.slice(2), prompt=argv[argv.indexOf('-p')+1], mode=process.env.AGY_TEST_MODE;
const at=name=>argv.includes(name)?argv[argv.indexOf(name)+1]:undefined;
const seen=existsSync(process.env.AGY_TEST_CALLS)?readFileSync(process.env.AGY_TEST_CALLS,'utf8').trim().split('\\n').filter(Boolean).map(l=>JSON.parse(l)):[];
appendFileSync(process.env.AGY_TEST_CALLS,JSON.stringify({argv,prompt,cwd:process.cwd()})+'\\n');
const judge=argv.includes('--json-schema'), conversation=at('--conversation')||'conv-'+(seen.length+1);
const turns=1+seen.filter(c=>c.argv.includes('--conversation')?c.argv[c.argv.indexOf('--conversation')+1]===conversation:false).length+(at('--conversation')?1:0);
const u=judge?{input_tokens:1,cache_read_tokens:10,output_tokens:6,thinking_tokens:1}:{input_tokens:2,cache_read_tokens:50,output_tokens:7,thinking_tokens:4};
const usage=Object.fromEntries(Object.entries(u).map(([k,v])=>[k,v*(judge?1:turns)]));
if(mode==='hang'){writeFileSync(process.env.AGY_TEST_CALLS+'.pid',String(process.pid));await new Promise(()=>setInterval(()=>{},1000))}
if(mode==='timeout'){console.log(JSON.stringify({status:'SUCCESS',finished_reason:'print_timeout',conversation_id:conversation,usage}));process.exit(3)}
if(!judge){
 if(mode!=='nochange'){mkdirSync('src',{recursive:true});writeFileSync('src/one.txt','done '+seen.length)}
 const denied=mode==='resume-denied'&&at('--conversation')?{denied_actions:['command(git commit)']}:{};
 console.log(JSON.stringify({status:'SUCCESS',response:'done',conversation_id:conversation,usage,...denied}));
}else{
 if(mode==='mutate')writeFileSync('src/one.txt','tampered');
 const firstJudge=seen.filter(c=>c.argv.includes('--json-schema')).length===0;
 const reject=firstJudge&&['reject-once','resume-denied'].includes(mode);
 console.log(JSON.stringify({status:'SUCCESS',structured_output:{ok:!reject,violations:reject?[{class:'report',rule:'answer',evidence:'missing'}]:[],remarks:[]},conversation_id:'judge-'+(seen.length+1),usage}));
}
`, { mode: 0o755 })
  const out = join(root, 'run'), calls = join(root, 'calls.jsonl')
  return { root, repo, plan, base, cli, out, calls, git }
}
function run(f, mode) {
  const r = spawnSync(process.execPath, [runner, '--plan', f.plan, '--wave', '1', '--repo', f.repo,
    '--base', f.base, '--default-branch', 'main', '--agy', f.cli, '--out', f.out, '--preflight', 'off'],
  { encoding: 'utf8', timeout: 60000, env: { ...process.env, AGY_TEST_CALLS: f.calls, AGY_TEST_MODE: mode || '' } })
  return { ...r, summary: existsSync(join(f.out, 'summary.json')) ? JSON.parse(readFileSync(join(f.out, 'summary.json'))) : null }
}

const isJudge = c => c.argv.includes('--json-schema')
const flag = (c, name) => c.argv.includes(name) ? c.argv[c.argv.indexOf(name) + 1] : undefined
const readCalls = f => readFileSync(f.calls, 'utf8').trim().split('\n').map(JSON.parse)
const worktree = f => join(f.repo, '.worktrees', 'wave-one')
const commits = f => f.git('log', '--format=%s', f.base + '..wave/one').split('\n').filter(Boolean)

test('success: the runner commits the executor work once and the run ends done', t => {
  const f = fixture(t); const r = run(f)
  assert.equal(r.status, 0, r.stderr)
  assert.equal(r.summary.status, 'done')
  assert.equal(r.summary.tasks[0].status, 'ok')
  assert.deepEqual(commits(f), ['wave/one: executor attempt 1'])
  assert.equal(spawnSync('git', ['-C', worktree(f), 'status', '--porcelain'], { encoding: 'utf8' }).stdout, '')
  assert.ok(r.stdout.length < 2000)
  assert.match(JSON.parse(r.stdout).afterIntegration, /wave-cleanup\.mjs/)
})

test('the executor runs in the task worktree; the judge in another checkout with --json-schema', t => {
  const f = fixture(t); const r = run(f)
  assert.equal(r.status, 0, r.stderr)
  const calls = readCalls(f), exec = calls.filter(c => !isJudge(c)), judge = calls.filter(isJudge)
  assert.equal(exec.length, 1); assert.equal(judge.length, 1)
  assert.equal(realpathSync(exec[0].cwd), realpathSync(worktree(f)))
  // The review checkout is removed after the call; its recorded path is real.
  assert.notEqual(judge[0].cwd, realpathSync(worktree(f)))
  assert.notEqual(judge[0].cwd, realpathSync(f.repo))
  assert.equal(judge[0].cwd, join(realpathSync(f.out), 'one', 'judge-1.checkout'))
  assert.ok(exec[0].prompt.startsWith('# Task: one'))
  assert.ok(judge[0].prompt.includes('VERIFIER FACTS'))
  assert.equal(flag(exec[0], '--mode'), 'accept-edits')
  assert.ok(!exec[0].argv.includes('--json-schema') && !exec[0].argv.includes('--conversation'))
  assert.ok(calls.every(c => c.argv.includes('--sandbox') && !c.argv.includes('--dangerously-skip-permissions')))
  assert.equal(flag(exec[0], '--print-timeout'), (45 * 60) + 's')
})

test('worktree links: the runner links them and both children may read their targets', t => {
  const f = fixture(t)
  // An untracked build config the launcher detects (beside a gradlew) and links into every worktree.
  writeFileSync(join(f.repo, 'gradlew'), '')
  writeFileSync(join(f.repo, 'local.properties'), 'sdk.dir=/nowhere\n')
  const r = run(f)
  assert.equal(r.status, 0, r.stderr)
  const target = join(realpathSync(f.repo), 'local.properties')
  for (const name of ['exec-1', 'judge-1']) {
    const settings = JSON.parse(readFileSync(join(f.out, 'one', name + '.settings.json'), 'utf8'))
    assert.ok(settings.permissions.allow.map(rule => rule.replace(f.repo, realpathSync(f.repo))).includes('read_file(' + target + ')'), name)
  }
  assert.equal(readFileSync(join(worktree(f), 'local.properties'), 'utf8'), 'sdk.dir=/nowhere\n')
  assert.deepEqual(f.git('show', '--name-only', '--format=', 'wave/one').split('\n').filter(Boolean), ['src/one.txt'])
})

test('an executor that changes nothing gets no commit and the task is not ok', t => {
  const f = fixture(t); const r = run(f, 'nochange')
  assert.equal(r.status, 1, r.stderr)
  assert.notEqual(r.summary.tasks[0].status, 'ok')
  assert.deepEqual(commits(f), [])
  assert.equal(f.git('rev-parse', 'wave/one'), f.base)
})

test('a judge that rejects once: the rework continues the executor conversation', t => {
  const f = fixture(t); const r = run(f, 'reject-once')
  assert.equal(r.status, 0, r.stderr)
  assert.equal(r.summary.status, 'done')
  const calls = readCalls(f), exec = calls.filter(c => !isJudge(c))
  assert.equal(exec.length, 2); assert.equal(calls.filter(isJudge).length, 2)
  const first = r.summary.children.find(c => c.role === 'exec').conversationId
  assert.equal(first, 'conv-1')
  assert.equal(flag(exec[1], '--conversation'), first)
  assert.equal(flag(exec[1], '--model'), flag(exec[0], '--model'))
  assert.equal(flag(exec[1], '--effort'), flag(exec[0], '--effort'))
  assert.ok(exec[1].prompt.startsWith('## Prior attempt was rejected') && !exec[1].prompt.includes('# Task:'))
  assert.deepEqual(commits(f), ['wave/one: executor attempt 2', 'wave/one: executor attempt 1'])
})

test('an executor envelope with denied_actions is a failure; the retry starts a new conversation', t => {
  const f = fixture(t); const r = run(f, 'resume-denied')
  assert.equal(r.status, 0, r.stderr)
  const exec = readCalls(f).filter(c => !isJudge(c))
  assert.equal(exec.length, 3)
  assert.equal(flag(exec[1], '--conversation'), 'conv-1')
  assert.ok(!exec[2].argv.includes('--conversation'))
  assert.ok(exec[2].prompt.startsWith('# Task: one') && exec[2].prompt.includes('## Prior attempt was rejected'))
  const children = r.summary.children.filter(c => c.role === 'exec')
  assert.deepEqual(children.map(c => [c.ok, c.reason]), [[true, undefined], [false, 'denied-actions'], [true, undefined]])
  assert.equal(r.summary.tasks[0].attempts.filter(a => a.kind === 'agent-error').length, 1)
})

test('a judge that edits its checkout has its verdict discarded', t => {
  const f = fixture(t); const r = run(f, 'mutate')
  assert.equal(r.status, 1, r.stderr)
  assert.equal(r.summary.tasks[0].status, 'error')
  const judges = r.summary.children.filter(c => c.role === 'judge')
  assert.equal(judges.length, 2)
  assert.ok(judges.every(c => c.ok === false && c.reason === 'checkout-changed'))
})

test('a child that exits 3 with a print timeout does not end ok', t => {
  const f = fixture(t); const r = run(f, 'timeout')
  assert.equal(r.status, 1, r.stderr)
  assert.notEqual(r.summary.tasks[0].status, 'ok')
  assert.ok(r.summary.children.length > 0 && r.summary.children.every(c => c.ok === false && c.reason === 'exit-3'))
  assert.deepEqual(commits(f), [])
})

test('a failed runner commit makes the executor call fail', t => {
  const f = fixture(t)
  const hook = join(f.repo, '.git', 'hooks', 'pre-commit')
  writeFileSync(hook, '#!/bin/sh\nexit 1\n', { mode: 0o755 })
  const r = run(f)
  assert.equal(r.status, 1, r.stderr)
  assert.equal(r.summary.tasks[0].status, 'error')
  assert.deepEqual(r.summary.children.map(c => [c.role, c.ok, c.reason]), [['exec', false, 'commit-failed'], ['exec', false, 'commit-failed']])
  assert.deepEqual(commits(f), [])
})

test('a Claude plan is refused with exit 1 before anything is launched', t => {
  const f = fixture(t, CLAUDE); const r = run(f)
  assert.equal(r.status, 1, r.stderr)
  assert.match(r.stderr, /not an Antigravity wave/)
  assert.equal(existsSync(f.calls), false)
  assert.equal(existsSync(f.out), false)
})

test('child records use exec/judge roles and usage totals count a resumed call as a difference', t => {
  const f = fixture(t); const r = run(f, 'reject-once')
  assert.equal(r.status, 0, r.stderr)
  assert.deepEqual(r.summary.children.map(c => c.role), ['exec', 'judge', 'exec', 'judge'])
  for (const c of r.summary.children) {
    for (const key of ['task', 'role', 'model', 'effort', 'ok', 'seconds', 'usage']) assert.ok(key in c, key)
  }
  assert.deepEqual(r.summary.children.map(c => c.model), ['gemini-4-hydrogen', 'gemini-4-neon', 'gemini-4-hydrogen', 'gemini-4-neon'])
  // Each executor turn spends 2/50/7 (4 of the 7 thinking) and each review
  // 1/10/6 (1 thinking); the resumed call reports the conversation total
  // (twice the first) and counts once. Thinking is part of output and is not
  // added to it again: 7 + 6 + 7 + 6.
  assert.deepEqual(r.summary.children[2].usage, { input: 2, cacheRead: 50, output: 7, thinking: 4 })
  assert.deepEqual(r.summary.usage, { input: 6, cacheCreation: 0, cacheRead: 120, output: 26 })
})

// A runner that dies must stop the children it started in their own process groups.
const pidAlive = pid => { try { process.kill(pid, 0); return true } catch { return false } }
async function waitFor(check, ms = 20000) {
  const end = Date.now() + ms
  while (Date.now() < end) { if (check()) return true; await new Promise(r => setTimeout(r, 50)) }
  return check()
}
const readPid = path => { try { const pid = Number(readFileSync(path, 'utf8').trim()); return pid > 1 ? pid : 0 } catch { return 0 } }
function start(f, mode, extra = []) {
  const child = spawn(process.execPath, [runner, '--plan', f.plan, '--wave', '1', '--repo', f.repo,
    '--base', f.base, '--default-branch', 'main', '--agy', f.cli, '--out', f.out, ...extra],
  { stdio: 'ignore', env: { ...process.env, AGY_TEST_CALLS: f.calls, AGY_TEST_MODE: mode || '' } })
  return { child, exited: new Promise(r => child.once('exit', (code, signal) => r({ code, signal }))) }
}

for (const signal of ['SIGKILL', 'SIGTERM']) {
  test('a runner killed with ' + signal + ' stops the agy child it started', async t => {
    const f = fixture(t); const r = start(f, 'hang', ['--preflight', 'off'])
    let pid = 0
    t.after(() => { try { r.child.kill('SIGKILL') } catch {} if (pid) { try { process.kill(-pid, 'SIGKILL') } catch {} } })
    assert.ok(await waitFor(() => (pid = readPid(f.calls + '.pid')) > 0), 'the executor stub started')
    assert.ok(pidAlive(pid))
    r.child.kill(signal)
    assert.equal((await r.exited).signal, signal)
    assert.ok(await waitFor(() => !pidAlive(pid)), 'the agy child outlived its runner')
    assert.equal(existsSync(join(f.out, 'summary.json')), false)
  })
}

test('a killed runner stops a running check, which has a process group of its own', async t => {
  const f = fixture(t)
  const pidFile = join(f.root, 'check.pid')
  writeFileSync(f.plan, readFileSync(f.plan, 'utf8').replace('test -f src/one.txt', () => 'echo $$ > ' + pidFile + '; exec sleep 300'))
  const r = start(f, '', ['--preflight', 'on'])
  let pid = 0
  t.after(() => { try { r.child.kill('SIGKILL') } catch {} if (pid) { try { process.kill(pid, 'SIGKILL') } catch {} } })
  assert.ok(await waitFor(() => (pid = readPid(pidFile)) > 0), 'the preflight check started')
  assert.ok(pidAlive(pid))
  r.child.kill('SIGKILL')
  await r.exited
  assert.ok(await waitFor(() => !pidAlive(pid)), 'the check outlived its runner')
})
