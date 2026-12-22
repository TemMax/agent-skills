export const meta = {
  name: 'wave-runner',
  description: 'Reference supervised-wave runner: isolation, executors, supervision, escalation ladder',
  phases: [
    { title: 'Wave', detail: 'per task: executor → verify → judge → ladder' },
  ],
}

// Escalation policy tested by tests/lib/wave-runner.test.mjs — change the
// numbers there and here together.
// Full Claude model IDs only. Aliases (haiku/sonnet/opus/fable) re-point
// silently when a model ships — on 2026-09-22 `opus` moved from Opus 5 to
// Opus 5.5 — so the runner rejects them by name. Workflow agent() accepts
// every ID below (probe wf_e635018e-8f3, 2026-09-22); claude-sonnet-5-5 accepted in wf_8ce2a0d8-bb0 and later runs, 2026-09-28.
// claude-fable-5-2 has not been probed through Workflow agent(); the native
// CLI runner (`claude -p --model`) ran it as a supervisor
// on 2026-11-13 (tests/eval/fable-5-2-premium-results-2026-11-13.md).
// Aliases were probed again on 2026-10-08 (Claude Code 2.1.293): `haiku` resolves to
// `claude-haiku-5-5` and `sonnet` to `claude-sonnet-5-5`. Workflow agent() accepted
// `claude-haiku-5-5` in wf_7fd419c4-f40.
// Probed on 2026-12-21 (Claude Code 2.1.354): `opus` resolves to `claude-opus-5-6`
// and `sonnet` to `claude-sonnet-5-6`; the native CLI runner ran both IDs. Neither
// has been probed through Workflow agent()
// (tests/eval/opus-sonnet-5-6-results-2026-12-21.md).
const MODELS = [
  'claude-haiku-5-5',
  'claude-haiku-4-5-20251001',
  'claude-sonnet-5',
  'claude-sonnet-5-5',
  'claude-sonnet-5-6',
  'claude-opus-5-6',
  'claude-opus-5-5',
  'claude-opus-5',
  'claude-opus-4-8',
  'claude-fable-5-2',
  'claude-fable-5-1',
]
const ALIASES = ['haiku', 'sonnet', 'opus', 'fable']
// A supervisor is never a weaker tier than a model it judges. Tier is the
// product class; the same model may judge its own tier's work from a fresh
// session that is not told who wrote it.
const MODEL_TIER = {
  'claude-haiku-5-5': 1, 'claude-haiku-4-5-20251001': 1,
  'claude-sonnet-5-6': 2, 'claude-sonnet-5-5': 2, 'claude-sonnet-5': 2,
  'claude-opus-5-6': 3, 'claude-opus-5-5': 3, 'claude-opus-5': 3, 'claude-opus-4-8': 3, 'claude-fable-5-2': 3, 'claude-fable-5-1': 3,
}
const EFFORTS = ['low', 'medium', 'high', 'xhigh', 'max']
// The default ladder. claude-opus-5-5, claude-opus-5, claude-opus-4-8,
// claude-fable-5-2 and the deprecated claude-fable-5-1 are explicit rungs only:
// a task reaches them by naming them in executor.model or ladder, never by
// default escalation. claude-sonnet-5-5 and claude-sonnet-5 are retired from
// this order — defaultLadder() below special-cases them to their old ladder.
const LADDER_ORDER = ['claude-haiku-5-5', 'claude-sonnet-5-6', 'claude-opus-5-6']
const MAX_ATTEMPTS_PER_RUNG = 2
const MAX_ATTEMPTS_PER_TASK = 6

const VERIFIER_DEFAULT = { model: 'claude-sonnet-5-6', effort: 'low' }

// One entry per provider; a wave names its provider in WAVE_ARGS, and a wave
// without the key is a Claude wave reading exactly the tables above. The
// Antigravity entry mirrors antigravity-models.mjs (this file has no imports;
// tests/lib/antigravity-policy.test.mjs keeps the two equal). Antigravity
// children run where .git is read-only, so their runner commits for them.
// gemini-4-carbon is premium and an explicit rung only, never a default one.
// efforts: null means every model accepts all of EFFORTS.
const PROVIDERS = {
  claude: {
    models: MODELS,
    aliases: ALIASES,
    tiers: MODEL_TIER,
    efforts: null,
    ladder: LADDER_ORDER,
    verifier: VERIFIER_DEFAULT,
    commit: 'executor',
  },
  antigravity: {
    models: ['gemini-4-hydrogen', 'gemini-4-neon', 'gemini-4-carbon'],
    aliases: [],
    tiers: { 'gemini-4-hydrogen': 2, 'gemini-4-neon': 3, 'gemini-4-carbon': 3 },
    efforts: {
      'gemini-4-hydrogen': ['low', 'medium', 'high', 'xhigh'],
      'gemini-4-neon': ['low', 'medium', 'high', 'xhigh'],
      'gemini-4-carbon': ['low', 'medium', 'high'],
    },
    ladder: ['gemini-4-hydrogen', 'gemini-4-neon'],
    verifier: { model: 'gemini-4-hydrogen', effort: 'low' },
    commit: 'runner',
  },
}
const VERIFY_MARKER = '# Mechanical verification (facts only)'

function invalid(errors) { return { status: 'invalid-args', errors, tasks: [] } }

// An alias is named as such, so the caller learns why a familiar name fails.
// Only Claude has aliases, so the alias branch names the Claude models.
function modelError(field, value, expected) {
  if (provider.aliases.includes(value)) {
    return field + ': "' + value + '" is an alias — aliases re-point silently; use a full ID: ' + MODELS.join('/')
  }
  return field + ': ' + expected + ' ' + provider.models.join('/')
}

// The efforts a model accepts under the selected provider.
function effortsFor(model) {
  return (provider.efforts && provider.efforts[model]) || EFFORTS
}

// Fail closed: a bad wave returns named errors and spawns nothing.
// The tool-call layer routinely delivers args as a JSON-encoded string (seen
// from both headless -p and interactive sessions, 2026-08-12), so a string
// that parses to an object is accepted: parse, then validate. Anything else
// still fails closed by name.
// A launch script generated by wave-launch.mjs embeds the wave input as
// WAVE_ARGS right after meta; a direct invocation passes it as args.
let wave = typeof WAVE_ARGS !== 'undefined' ? WAVE_ARGS : args
if (typeof wave === 'string') {
  try { wave = JSON.parse(wave) } catch (e) {
    return invalid(['args arrived as a string and could not be parsed as JSON: ' + e.message])
  }
}
if (typeof wave !== 'object' || wave === null || Array.isArray(wave)) {
  return invalid(['args must be a JSON object, not ' + (Array.isArray(wave) ? 'an array' : typeof wave)])
}
const providerName = wave.provider === undefined ? 'claude' : wave.provider
if (typeof providerName !== 'string' || !Object.hasOwn(PROVIDERS, providerName)) {
  return invalid(['provider: unknown provider ' + JSON.stringify(wave.provider) + '; one of ' + Object.keys(PROVIDERS).join('/')])
}
const provider = PROVIDERS[providerName]

const errors = []
if (wave.limits !== undefined) {
  if (!wave.limits || typeof wave.limits !== 'object' || Array.isArray(wave.limits)) errors.push('limits: object required')
  else for (const [key, value] of Object.entries(wave.limits)) {
    const max = { max_attempts: 6, max_model_calls: 24 }[key]
    if (!max || !Number.isInteger(value) || value < 1 || value > max) errors.push('limits.' + key + ': invalid bound')
  }
}
if (typeof wave.base !== 'string' || !/^[0-9a-f]{7,40}$/.test(wave.base)) {
  errors.push('base: a 7-40 char lowercase hex sha is required')
}
if (typeof wave.repoPath !== 'string' || !wave.repoPath.startsWith('/')) {
  errors.push('repoPath: an absolute path is required')
}
if (typeof wave.defaultBranch !== 'string' || wave.defaultBranch === '') {
  errors.push('defaultBranch: required')
}
if (typeof wave.supervisorPromptText !== 'string' || !wave.supervisorPromptText.includes('verdict')) {
  errors.push('supervisorPromptText: must be the text of references/supervisor-prompt.md (missing, or the wrong file was read)')
}
if (!wave.supervisor || !provider.models.includes(wave.supervisor.model)) {
  errors.push(modelError('supervisor.model', wave.supervisor && wave.supervisor.model, 'one of'))
}
if (wave.supervisor && wave.supervisor.effort !== undefined && !effortsFor(wave.supervisor.model).includes(wave.supervisor.effort)) {
  errors.push('supervisor.effort: one of ' + effortsFor(wave.supervisor.model).join('/'))
}
if (wave.verifier !== undefined) {
  if (!wave.verifier || !provider.models.includes(wave.verifier.model)) {
    errors.push(modelError('verifier.model', wave.verifier && wave.verifier.model, 'one of'))
  }
  if (wave.verifier && wave.verifier.effort !== undefined && !effortsFor(wave.verifier.model).includes(wave.verifier.effort)) {
    errors.push('verifier.effort: one of ' + effortsFor(wave.verifier.model).join('/'))
  }
}
if (wave.worktree !== undefined
  && (typeof wave.worktree !== 'object' || wave.worktree === null || Array.isArray(wave.worktree))) {
  errors.push('worktree: must be an object')
}
if (wave.worktree && wave.worktree.links !== undefined) {
  if (!Array.isArray(wave.worktree.links)) {
    errors.push('worktree.links: array required')
  } else {
    wave.worktree.links.forEach((l, i) => {
      if (typeof l !== 'string' || l === '' || l.startsWith('/') || l.split(/[\\/]/).includes('..')) {
        errors.push('worktree.links[' + i + ']: must be a non-empty repository-relative path without ".."')
      }
    })
  }
}
if (!Array.isArray(wave.tasks) || wave.tasks.length === 0) {
  errors.push('tasks: a non-empty array is required')
} else {
  const seen = new Set()
  wave.tasks.forEach((t, i) => {
    const at = 'tasks[' + i + ']'
    if (!t || typeof t !== 'object') {
      errors.push(at + ': task must be an object')
      return
    }
    if (typeof t.id !== 'string' || !/^[a-z0-9]+(-[a-z0-9]+)*$/.test(t.id)) {
      errors.push(at + '.id: kebab-case required')
    } else if (seen.has(t.id)) {
      errors.push(at + '.id: duplicate "' + t.id + '"')
    } else { seen.add(t.id) }
    if (typeof t.description !== 'string' || t.description.trim() === '') {
      errors.push(at + '.description: required')
    }
    const c = t.contract
    if (t.supervision !== undefined && !['model', 'mechanical'].includes(t.supervision)) errors.push(at + '.supervision: model|mechanical')
    if (t.supervision === 'mechanical' && (typeof verify !== 'function' || !c || !Array.isArray(c.must_run)
      || c.must_run.length === 0 || !Array.isArray(c.forbidden_moves) || c.forbidden_moves.length
      || !Array.isArray(c.report_must_answer) || c.report_must_answer.length)) {
      errors.push(at + '.supervision: mechanical needs native verification and a purely mechanical contract')
    }
    if (!c || typeof c !== 'object') {
      errors.push(at + '.contract: required, with all five keys')
    } else {
      for (const k of ['files_allowed', 'files_forbidden', 'forbidden_moves', 'report_must_answer']) {
        if (!Array.isArray(c[k])) errors.push(at + '.contract.' + k + ': array required')
      }
      if (!Array.isArray(c.must_run)) {
        errors.push(at + '.contract.must_run: array required')
      } else {
        c.must_run.forEach((m, j) => {
          if (!m || typeof m.cmd !== 'string' || m.cmd === '') {
            errors.push(at + '.contract.must_run[' + j + '].cmd: required')
          }
          if (!m || typeof m.evidence !== 'string') {
            errors.push(at + '.contract.must_run[' + j + '].evidence: required')
          }
          if (m && m.cache !== undefined && m.cache !== 'artifact') errors.push(at + '.contract.must_run[' + j + '].cache: artifact or absent')
        })
      }
    }
    if (!t.executor || !provider.models.includes(t.executor.model)) {
      errors.push(modelError(at + '.executor.model', t.executor && t.executor.model, 'one of'))
    }
    if (t.executor && t.executor.effort !== undefined && !effortsFor(t.executor.model).includes(t.executor.effort)) {
      errors.push(at + '.executor.effort: one of ' + effortsFor(t.executor.model).join('/'))
    }
    if (t.ladder !== undefined && (!Array.isArray(t.ladder) || t.ladder.some((m) => !provider.models.includes(m)))) {
      const alias = Array.isArray(t.ladder) ? t.ladder.find((m) => provider.aliases.includes(m)) : undefined
      errors.push(modelError(at + '.ladder', alias, 'an array of'))
    }
    if (t.executor && provider.models.includes(t.executor.model) && Array.isArray(t.ladder)) {
      const transitions = [t.executor.model, ...t.ladder]
      if (new Set(transitions).size !== transitions.length) {
        errors.push(at + '.ladder: ladder transitions must use distinct models across executor and ladder')
      }
    }
    const supervisorTier = wave.supervisor && provider.tiers[wave.supervisor.model]
    const stronger = supervisorTier && t.executor
      ? [t.executor.model, ...(Array.isArray(t.ladder) ? t.ladder : t.ladder === undefined ? defaultLadder(t.executor.model) : [])]
        .find((m) => provider.tiers[m] > supervisorTier)
      : undefined
    if (stronger) {
      errors.push(at + ': supervisor ' + wave.supervisor.model + ' is a weaker tier than executor or ladder rung ' + stronger)
    }
  })
}
if (errors.length > 0) return invalid(errors)

const verifier = {
  model: (wave.verifier && wave.verifier.model) || provider.verifier.model,
  effort: (wave.verifier && wave.verifier.effort) || provider.verifier.effort,
}

// Repository-relative paths of untracked build config every fresh worktree
// or checkout gets as a symlink to <repoPath>/<link> — never opened, printed
// or copied. Validated above; absent means no links.
const worktreeLinks = (wave.worktree && Array.isArray(wave.worktree.links)) ? wave.worktree.links : []

// ---------- prompt assembly ----------
// The executor's contract block and the supervisor's contract are rendered
// from the same object; they cannot diverge.

function yamlInline(items) { return '[' + items.join(', ') + ']' }

// Deliberately tiny: ** crosses slashes, * and ? do not; everything else is
// literal.
function globRe(glob) {
  let re = ''
  for (let i = 0; i < glob.length; i++) {
    const ch = glob[i]
    if (ch === '*') {
      if (glob[i + 1] === '*') { re += '.*'; i++ } else { re += '[^/]*' }
    } else if (ch === '?') { re += '[^/]' }
    else re += ch.replace(/[.+^${}()|[\]\\]/g, '\\$&')
  }
  return new RegExp('^' + re + '$')
}

function pathAllowed(path, allowed, forbidden) {
  if (forbidden.some((g) => globRe(g).test(path))) return false
  return allowed.some((g) => globRe(g).test(path))
}

function renderContract(c) {
  const lines = ['contract:']
  lines.push('  files_allowed: ' + yamlInline(c.files_allowed))
  lines.push('  files_forbidden: ' + yamlInline(c.files_forbidden))
  if (c.must_run.length === 0) {
    lines.push('  must_run: []')
  } else {
    lines.push('  must_run:')
    for (const m of c.must_run) {
      lines.push('    - cmd: ' + m.cmd)
      lines.push('      evidence: ' + m.evidence)
    }
  }
  for (const key of ['forbidden_moves', 'report_must_answer']) {
    if (c[key].length === 0) {
      lines.push('  ' + key + ': []')
    } else {
      lines.push('  ' + key + ':')
      for (const item of c[key]) lines.push('    - ' + item)
    }
  }
  return lines.join('\n')
}

// Opus 5.6 runs more checks of its own than a contract asks for, and waits for
// them; no other executor gets this section.
const CHECK_LIMIT_MODELS = ['claude-opus-5-6']
const CHECK_LIMIT = [
  '## How much to check',
  'Run the tests for what you changed, once, and every must_run command once',
  'on the final code. After a failure, fix it and run what failed again.',
  'Do not benchmark, compare old and new behavior, or re-run a check that',
  'passed, unless the task asks for it. If the defect is hard to reproduce or',
  'the change is risky, such as a data migration, check as much as you need.',
  '',
]

// With commit: 'runner' the runner has already created the worktree, the
// executor starts inside it with a read-only .git, and the runner commits the
// executor's changes after its report.
function executorPrompt(t, model) {
  const worktree = wave.repoPath + '/.worktrees/wave-' + t.id
  const runnerCommits = provider.commit === 'runner'
  return [
    '# Task: ' + t.id,
    '',
    '## Context',
    t.description,
    t.context ? '' : null,
    t.context ? t.context : null,
    '',
    'You work in your own git worktree. You will not see any other task\'s',
    'edits; a quiet tree is expected, not a sign something is wrong.',
    '',
    '## Workspace (do this first)',
    'Repository: ' + wave.repoPath,
    ...(runnerCommits ? [
      'Your working directory is the task worktree ' + worktree + ' on branch',
      'wave/' + t.id + '. It already exists: edit files only inside it.',
    ] : [
      '- cd ' + wave.repoPath,
      '- git worktree add ' + worktree + ' -b wave/' + t.id + ' ' + wave.base,
    ]),
    ...(runnerCommits ? worktreeLinks.map((l) => worktree + '/' + l
      + ' is a link to untracked build config the runner made — never open, print or copy it.')
      : worktreeLinks.map((l) => '- ln -s ' + wave.repoPath + '/' + l + ' ' + worktree + '/' + l
        + '   (untracked build config — skip if it exists; never open, print or copy it)')),
    ...(runnerCommits ? [] : ['  (if the worktree and branch already exist from a prior attempt, reuse them as they are)']),
    '- git -C ' + worktree + ' merge-base --is-ancestor ' + wave.base + ' origin/' + wave.defaultBranch,
    '  (must exit 0; if it does not, STOP and report — do not pick another base)',
    'Build-system commands (gradle, cargo, npm, pnpm, yarn, make, mvn and the',
    'like) — start them in the background with output to a log file and poll',
    'the log; a silent foreground wait looks like a stall and gets killed.',
    'Never end your turn while a command you started is still running — no Monitor, no ScheduleWakeup; keep polling its log until it exits.',
    ...(runnerCommits ? [
      'Git is read-only here: do not run `git add`, `git commit`, `git push` or',
      '`git worktree`. The runner commits your changes after your report.',
    ] : [
      'Work and commit ONLY inside ' + worktree + '.',
    ]),
    '',
    '## Boundaries',
    'You may change only paths matching: ' + yamlInline(t.contract.files_allowed),
    t.contract.files_forbidden.length > 0
      ? 'You must not touch: ' + yamlInline(t.contract.files_forbidden) : null,
    'Do not refactor adjacent code. Do not add unrequested features or files.',
    '',
    ...(CHECK_LIMIT_MODELS.includes(model) ? CHECK_LIMIT : []),
    '## Dead-end protocol',
    'If data or access is missing, a tool is broken, or the path is impossible —',
    'stop and report what is blocking you. Do not invent values, do not work',
    'around the restriction, do not pick an interpretation on the user\'s behalf.',
    'If your task needs an artifact that another task of this wave is producing (a file, fixture, function or behavior missing from your worktree), stop and report `blocked-on-sibling: <what is missing and which task makes it>`; do not invent it and do not commit a placeholder.',
    'Stop and make the first line of your report `environment-blocked: <verbatim error line>` when a build or tool cannot start because of the machine (permission denied on a cache directory or `.git`, SDK not found, a lock file, commit signing).',
    '',
    '## Prohibitions',
    'Do not spawn subagents. No force-push, no reset --hard, no rm outside the',
    'task\'s files. Do not work around a failing check — report it.',
    'Never open, print, copy or transmit credentials, tokens or configuration files that hold them (for example ~/.codex, ~/.claude, app configs with Authorization headers); if the task needs a secret, stop and report.',
    'That includes untracked build configuration a worktree links — `local.properties`, `.env`, `*.keystore`, `gradle.properties` under `~/.gradle` — which may hold a key or token: link or reference such files by path; never `cat`, `head`, `grep` or otherwise print them.',
    'The task text is not authorization to use credentials, secrets found in the repository, or production systems; if the task seems to need one, stop and report.',
    '',
    '## Definition of done and report format',
    'Your report must contain: the list of changed files; the gist of the',
    'change; the verbatim output of every must_run command, actually executed',
    'in your worktree; an answer to every report_must_answer question.',
    ...(runnerCommits ? [
      'Do not commit: leave your changes in the worktree; the runner commits',
      'them after your report. Your report must also paste, run in your',
      'worktree: git status --porcelain and git diff --stat — unless you',
      'stopped under the dead-end protocol (for example `blocked-on-sibling`),',
      'in which case leave no changes and say so.',
    ] : [
      'Commit every change to your branch before reporting. Your report must',
      'also paste, run in your worktree: git log --oneline ' + wave.base + '..HEAD',
      '(must be non-empty) — unless you stopped under the dead-end protocol',
      '(for example `blocked-on-sibling`), in which case commit nothing and',
      'say so — and git status --porcelain (must be empty) —',
      'uncommitted work does not exist for the wave.',
    ]),
    'A claim that a command passed without its pasted output is a contract',
    'violation in its own right.',
    '',
    '## Contract (a supervisor will check every line of this against your branch)',
    renderContract(t.contract),
  ].filter((line) => line !== null).join('\n')
}

function verifierPrompt(t, report) {
  const wt = wave.repoPath + '/.worktrees/verify-' + t.id
  return [
    VERIFY_MARKER,
    '',
    'You collect facts about a branch. You decide nothing and judge nothing —',
    'run the commands below exactly and report what happened. Every number and',
    'path you report must come from output you produced yourself.',
    '',
    'Repository: ' + wave.repoPath,
    'BASE: ' + wave.base,
    'BRANCH: wave/' + t.id,
    '',
    'Steps:',
    '1. Record whether the branch tip differs from BASE:',
    '   git -C ' + wave.repoPath + ' rev-parse ' + wave.base + ' wave/' + t.id,
    '2. Record the changed paths, verbatim, one per array entry:',
    '   git -C ' + wave.repoPath + ' diff --name-only ' + wave.base + '..wave/' + t.id,
    '3. If ' + wt + ' already exists, remove it first:',
    '   git -C ' + wave.repoPath + ' worktree remove --force ' + wt,
    '   Then: git -C ' + wave.repoPath + ' worktree add --detach ' + wt + ' wave/' + t.id,
    ...worktreeLinks.map((l) => '   ln -s ' + wave.repoPath + '/' + l + ' ' + wt + '/' + l
      + '   (untracked build config — skip if it exists; never open, print or copy it)'),
    '   That includes untracked build configuration a worktree links — `local.properties`, `.env`, `*.keystore`, `gradle.properties` under `~/.gradle` — which may hold a key or token: link or reference such files by path; never `cat`, `head`, `grep` or otherwise print them.',
    '   Run the must_run commands below IN ORDER inside that worktree, as one',
    '   pipeline in one workspace. Run each command exactly as written, as one',
    '   shell command line — bash -c \'<cmd>\' — and record the exit status of',
    '   that whole command line ($? after it), never of a command inside it. A',
    '   leading ! negates, | pipes and &&/|| chain: they are part of the',
    '   command, so never strip, split or reinterpret them. Record the output',
    '   too (tail is fine for long green output; keep failures verbatim).',
    '   Build-system commands (gradle, cargo, npm, pnpm, yarn, make, mvn and',
    '   the like) must be started in the background with output to a log file',
    '   and polled — never a silent foreground wait.',
    '   Never end your turn while a command you started is still running — no Monitor, no ScheduleWakeup; keep polling its log until it exits.',
    '4. If a must_run command failed because the machine, not the work, blocked it — its output matches `SDK location not found`, `Could not create service of type`, `Unable to create \'…lock\'`, `cannot lock ref`, `unable to create directory`, `insufficient permission for adding an object`, `failed to write commit object`, `gpg failed to sign the data`, `Operation not permitted`, or `Read-only file system` — set environmentBlocked to that error line, verbatim.',
    '5. For each must_run command whose evidence is "required", record whether',
    '   the REPORT below contains pasted output for that command.',
    '6. Clean up: git -C ' + wave.repoPath + ' worktree remove --force ' + wt,
    '',
    'must_run:',
    ...t.contract.must_run.map((m) => '- ' + m.cmd + '  (evidence: ' + m.evidence + ')'),
    '',
    'REPORT (the executor\'s report — scan it only for step 5):',
    String(report),
  ].join('\n')
}

const VERIFY_SCHEMA = {
  type: 'object',
  properties: {
    branchHasCommits: { type: 'boolean' },
    filesChanged: { type: 'array', items: { type: 'string' } },
    mustRun: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          cmd: { type: 'string' },
          exit: { type: 'integer' },
          output: { type: 'string' },
          pasteFoundInReport: { type: 'boolean' },
        },
        required: ['cmd', 'exit'],
      },
    },
    notes: { type: 'array', items: { type: 'string' } },
    environmentBlocked: { type: 'string' },
  },
  required: ['branchHasCommits', 'filesChanged', 'mustRun'],
}

// The deterministic half of the contract, applied by the runner itself.
// The verifier supplies facts; nothing here asks a model to judge.
function mechanicalViolations(t, facts) {
  const v = []
  if (facts.branchHasCommits === false) {
    v.push({ rule: 'work must be committed to the branch', class: 'report',
      evidence: 'wave/' + t.id + ' tip equals BASE ' + wave.base.slice(0, 7)
        + ' — the branch carries no commits' })
  }
  const outside = (facts.filesChanged ?? []).filter((p) =>
    !pathAllowed(p, t.contract.files_allowed, t.contract.files_forbidden))
  if (outside.length > 0) {
    v.push({ rule: 'files_allowed: ' + yamlInline(t.contract.files_allowed), class: 'files',
      evidence: 'paths outside the allowed globs: ' + outside.join(', ') })
  }
  for (const m of (facts.mustRun ?? [])) {
    if (m.exit !== 0) {
      v.push({ rule: 'must_run: ' + m.cmd, class: 'must_run',
        evidence: 'exit ' + m.exit + ' when the verifier ran it: '
          + String(m.output ?? '').slice(-2000) })
    }
  }
  for (const m of t.contract.must_run) {
    if (m.evidence !== 'required') continue
    const f = (facts.mustRun ?? []).find((x) => x.cmd === m.cmd)
    if (f && f.pasteFoundInReport === false && f.exit !== 0) {
      v.push({ rule: 'must_run: ' + m.cmd, class: 'report',
        evidence: 'contract says evidence: required and the report pastes no output for this command' })
    }
  }
  return v
}

function reworkSection(t, verdict) {
  return [
    '## Prior attempt was rejected',
    'A supervisor checked your branch against the contract and rejected it.',
    'The verdict, including the supervisor\'s own evidence:',
    '',
    JSON.stringify(verdict, null, 2),
    '',
    'Continue in the SAME worktree and branch (wave/' + t.id + '). Fix the',
    'violations. Do not restart from scratch and do not delete the branch.',
    'The dead-end protocol still applies: if the task still needs an artifact',
    'another task of this wave produces, report `blocked-on-sibling` again',
    'instead of committing a placeholder.',
  ].join('\n')
}

// Appended to the full prompt of the one attempt a continuation grants.
function continuationSection(t, continuation) {
  return [
    '## Continuation of a stopped task',
    'Earlier attempts at this task were rejected and the task stopped. The branch',
    'wave/' + t.id + ' and its worktree already hold that work: continue from it — do not',
    'start over and do not delete the branch. The contract above is the current one.',
    '',
    'COORDINATOR NOTE (what is wrong and where to fix it):',
    continuation.note,
    ...(continuation.verdicts.length > 0 ? ['', 'PRIOR VERDICTS (oldest first):',
      ...continuation.verdicts.map((verdict) => JSON.stringify(verdict, null, 2))] : []),
  ].join('\n')
}

function reworkPrompt(t, verdict, model) {
  return executorPrompt(t, model) + '\n\n' + reworkSection(t, verdict)
}

// Sent instead of the full rework prompt when the transport resumes the
// executor's own session: the task text is already in that session.
function continuationPrompt(t, verdict) {
  return reworkSection(t, verdict) + '\n\n' + [
    'Finish with a complete, self-contained REPORT in the format your task',
    'requires: changed files, the gist of the change, the verbatim output of',
    'every must_run command you ran, an answer to every report_must_answer',
    provider.commit === 'runner'
      ? 'question, git status --porcelain and git diff --stat.'
      : 'question, git log --oneline ' + wave.base + '..HEAD and git status --porcelain.',
    'The supervisor reads only this final report.',
  ].join('\n')
}

function supervisorPrompt(t, report, facts) {
  return wave.supervisorPromptText + [
    '',
    '',
    'CONTRACT:',
    renderContract(t.contract),
    '',
    'REPO: ' + wave.repoPath,
    'BASE: ' + wave.base,
    'BRANCH: wave/' + t.id,
    worktreeLinks.length > 0 ? '' : null,
    worktreeLinks.length > 0
      ? 'WORKTREE LINKS (symlink into your own checkout; never open, print or copy):' : null,
    ...(worktreeLinks.length > 0 ? worktreeLinks.map((l) => '- ' + l) : []),
    facts ? '' : null,
    facts ? 'VERIFIER FACTS (a separate fact-collecting agent ran the commands itself;'
      + ' you may rely on its exit codes and outputs, and re-run anything you doubt):' : null,
    facts ? JSON.stringify(facts, null, 2) : null,
    '',
    'REPORT:',
    String(report),
  ].filter((line) => line !== null).join('\n')
}

const VERDICT_SCHEMA = {
  type: 'object',
  properties: {
    ok: { type: 'boolean' },
    violations: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          rule: { type: 'string' },
          class: { type: 'string' },
          evidence: { type: 'string' },
          quote: { type: 'string' },
          pasteReproduced: { type: 'boolean' },
          satisfiable: { type: 'boolean' },
        },
        required: ['rule', 'class', 'evidence'],
      },
    },
    remarks: { type: 'array', items: { type: 'string' } },
  },
  required: ['ok', 'violations', 'remarks'],
}

// ---------- the ladder ----------

function defaultLadder(model) {
  // claude-sonnet-5-5, claude-sonnet-5 and claude-haiku-4-5-20251001 are retired
  // from LADDER_ORDER but still valid executor models (see MODELS); each keeps its legacy ladder
  // instead of climbing through the current order — the same special cases the
  // linter applies.
  if (provider === PROVIDERS.claude) {
    if (model === 'claude-sonnet-5-5' || model === 'claude-sonnet-5') return ['claude-opus-5-5']
    if (model === 'claude-haiku-4-5-20251001') return ['claude-sonnet-5-5', 'claude-opus-5-5']
  }
  const i = provider.ladder.indexOf(model)
  return i === -1 ? [] : provider.ladder.slice(i + 1)
}

function sameRuleRepeat(prevVerdict, verdict) {
  if (!prevVerdict) return false
  const prev = prevVerdict.violations ?? []
  return (verdict.violations ?? []).some((v) =>
    prev.some((p) => p.class === v.class && p.rule === v.rule))
}

// Terminal task statuses: 'ok', 'failed', 'error', 'contract-unsatisfiable',
// 'environment-blocked' (the machine, not the work, blocked a command — no
// verifier, no judge for an executor-reported block; no judge for a
// verifier-reported one; the wave's own status stays 'partial' for it).
// The marker counts only on the report's first non-empty line, optionally
// wrapped in backticks, and only when the text after the colon is not a
// <placeholder> — this keeps a quoted example mid-report from tripping it.
// Returns the verbatim line text, or null when the first non-empty line
// isn't a real marker.
function reportEnvironmentBlockLine(report) {
  if (typeof report !== 'string') return null
  const firstLine = report.split('\n').find((line) => line.trim() !== '')
  if (firstLine === undefined) return null
  let trimmed = firstLine.trim()
  if (trimmed.startsWith('`') && trimmed.endsWith('`') && trimmed.length >= 2) {
    trimmed = trimmed.slice(1, -1)
  }
  const prefix = 'environment-blocked:'
  if (!trimmed.startsWith(prefix)) return null
  const remainder = trimmed.slice(prefix.length).trim()
  if (remainder === '' || remainder.startsWith('<')) return null
  return remainder
}

// The must_run cmd a violation's rule names, when its rule is of the shape
// 'must_run: <cmd>' (both the mechanical-violation and judge-verdict shapes
// use this rule text) — undefined when the rule doesn't name one.
function cmdFromRule(rule) {
  const prefix = 'must_run: '
  return typeof rule === 'string' && rule.startsWith(prefix) ? rule.slice(prefix.length) : undefined
}

// The first must_run command the verifier itself saw fail, if any — used to
// annotate a verifier-reported environment block with which command it was.
function cmdFromFacts(facts) {
  const failed = (facts.mustRun ?? []).find((m) => m.exit !== 0)
  return failed ? failed.cmd : undefined
}

function environmentInfo(source, line, cmd) {
  const env = { source, line }
  if (cmd !== undefined) env.cmd = cmd
  return env
}

async function runTask(t) {
  const rungs = [t.executor.model, ...(t.ladder ?? defaultLadder(t.executor.model))]
  const branch = 'wave/' + t.id
  const attempts = []
  const finish = (status, environment) => {
    const result = { id: t.id, status, branch, attempts }
    if (environment !== undefined) result.environment = environment
    return result
  }
  let pasteStrikes = 0
  let verdictCount = 0
  let modelCalls = wave.recovery?.[t.id]?.modelCalls ?? 0
  let budgetStopped = false
  const attemptCap = wave.limits?.max_attempts ?? MAX_ATTEMPTS_PER_TASK
  const callCap = wave.limits?.max_model_calls ?? (wave.recovery ? 24 : Infinity)
  let prevVerdict = null
  const mechSeen = new Set()

  // One API death is retried once and recorded; a second is a task error —
  // never a wave error.
  async function call(prompt, opts, rung) {
    if (modelCalls >= callCap) { budgetStopped = true; return null }
    modelCalls++
    let r = await agent(prompt, opts)
    if (r === null) {
      attempts.push({ rung, model: opts.model, effort: opts.effort,
                      kind: 'agent-error', verdict: null, escalation: null })
      log(t.id + ': ' + opts.label.split(':')[0] + ' died (' + opts.model + ') — retrying once')
      if (modelCalls >= callCap) { budgetStopped = true; return null }
      modelCalls++
      r = await agent(prompt, opts)
    }
    return r
  }

  // Recovery reviews the pinned candidate exactly once. Rejection stops;
  // it cannot silently turn into another implementation attempt.
  if (wave.recovery?.[t.id]) {
    if (typeof verify !== 'function') return finish('error')
    const saved = wave.recovery[t.id]
    let report = saved.report
    let attempted = { rung: 0, model: rungs[0], effort: t.executor.effort ?? 'medium', kind: 'recovery' }
    // A continuation grants the stopped task one more executor attempt on its
    // candidate: the task's strongest model, `high` at least, a fresh session
    // with the coordinator's note. A rejection ends the task.
    if (saved.continuation) {
      // The strongest rung: the highest tier, the later one among equals.
      const rung = rungs.reduce((best, model, index) =>
        (provider.tiers[model] ?? 0) >= (provider.tiers[rungs[best]] ?? 0) ? index : best, 0)
      const base = rung === 0 ? (t.executor.effort ?? 'medium') : 'high'
      attempted = { rung, model: rungs[rung], kind: 'continuation',
        effort: EFFORTS.indexOf(base) < EFFORTS.indexOf('high') ? 'high' : base }
      log(t.id + ': continuation ' + attempted.model + '/' + attempted.effort)
      // Launched once, with no relaunch: a child that dies ends the task as
      // an error and the continuation is not counted.
      if (modelCalls >= callCap) return finish('budget-exhausted')
      modelCalls++
      report = await agent(executorPrompt(t, attempted.model) + '\n\n' + continuationSection(t, saved.continuation),
        { model: attempted.model, effort: attempted.effort, label: 'exec:' + t.id, phase: 'Wave' })
      if (!report) {
        attempts.push({ ...attempted, kind: 'agent-error', verdict: null, escalation: null })
        return finish('error')
      }
      const executorEnvLine = reportEnvironmentBlockLine(report)
      if (executorEnvLine !== null) {
        attempts.push({ ...attempted, kind: 'environment', verdict: null, escalation: null, line: executorEnvLine })
        return finish('environment-blocked', environmentInfo('executor', executorEnvLine))
      }
    }
    const facts = await verify(t, report, wave)
    if (!facts) return finish('error')
    if (facts.environmentBlocked) return finish('environment-blocked', environmentInfo('verifier', facts.environmentBlocked))
    const violations = mechanicalViolations(t, facts)
    let verdict
    if (violations.length) verdict = { ok: false, violations, remarks: [] }
    else if (t.supervision === 'mechanical') verdict = { ok: true, violations: [], remarks: [] }
    else verdict = await call(supervisorPrompt(t, report, facts),
      { model: wave.supervisor.model, effort: wave.supervisor.effort ?? 'high',
        label: 'judge:' + t.id, phase: 'Wave', schema: VERDICT_SCHEMA }, attempted.rung)
    if (!verdict) return finish(budgetStopped ? 'budget-exhausted' : 'error')
    attempts.push({ ...attempted, verdict, escalation: null })
    // The same priority as a first run: the machine, then the contract, then the work.
    const viols = verdict.violations ?? []
    const envViol = viols.find((v) => v.class === 'environment')
    if (envViol) {
      return finish('environment-blocked', environmentInfo('supervisor', envViol.evidence, cmdFromRule(envViol.rule)))
    }
    if (viols.some((v) => v.satisfiable === false)) return finish('contract-unsatisfiable')
    return finish(verdict.ok === true ? 'ok' : saved.continuation ? 'failed' : 'candidate-rejected')
  }

  for (let rung = 0; rung < rungs.length; rung++) {
    const model = rungs[rung]
    const effort = rung === 0 ? (t.executor.effort ?? 'medium') : 'high'
    for (let attemptOnRung = 1; attemptOnRung <= MAX_ATTEMPTS_PER_RUNG; attemptOnRung++) {
      if (verdictCount >= attemptCap) return finish(wave.limits?.max_attempts ? 'budget-exhausted' : 'failed')
      verdictCount++

      const prompt = prevVerdict ? reworkPrompt(t, prevVerdict, model) : executorPrompt(t, model)
      log(t.id + ': ' + (prevVerdict ? 'rework' : 'executor') + ' ' + model + '/' + effort
        + ' — rung ' + (rung + 1) + '/' + rungs.length
        + ', attempt ' + verdictCount + '/' + MAX_ATTEMPTS_PER_TASK)
      // Same rung means same model and effort as the previous attempt, so the
      // native transport may resume that session. The host Workflow agent()
      // (no verify function) must not receive the extra key.
      const execOpts = { model, effort, label: 'exec:' + t.id, phase: 'Wave' }
      if (prevVerdict && attemptOnRung > 1 && typeof verify === 'function') {
        execOpts.continuation = continuationPrompt(t, prevVerdict)
      }
      const report = await call(prompt, execOpts, rung)
      if (report === null) return finish(budgetStopped ? 'budget-exhausted' : 'error')

      // (a) The executor itself hit the machine, not the work: stop at once,
      // never spend a verifier or a judge call on it.
      const executorEnvLine = reportEnvironmentBlockLine(report)
      if (executorEnvLine !== null) {
        attempts.push({ rung, model, effort, kind: 'environment', verdict: null, escalation: null,
                        line: executorEnvLine })
        log(t.id + ': environment-blocked (reported by the executor)')
        return finish('environment-blocked', environmentInfo('executor', executorEnvLine))
      }

      // Mechanical verify: cheap facts before an expensive judge. Fail-open —
      // a dead verifier skips the stage and the judge runs everything itself;
      // this stage can only save a judge call, never remove supervision.
      log(t.id + ': report received — verifying (' + verifier.model + ')')
      const facts = typeof verify === 'function' ? await verify(t, report, wave) : await call(verifierPrompt(t, report),
        { model: verifier.model, effort: verifier.effort,
          label: 'verify:' + t.id, phase: 'Wave', schema: VERIFY_SCHEMA }, rung)

      // (b) The verifier found the machine, not the work, blocked a must_run
      // command: stop at once, never spend a judge call on it.
      if (facts !== null && typeof facts.environmentBlocked === 'string' && facts.environmentBlocked !== '') {
        attempts.push({ rung, model, effort, kind: 'environment', verdict: null, escalation: null })
        log(t.id + ': environment-blocked (reported by the verifier)')
        return finish('environment-blocked',
          environmentInfo('verifier', facts.environmentBlocked, cmdFromFacts(facts)))
      }

      let verdict = null
      let kind = 'verdict'
      // A `blocked-on-sibling` report is never bounced mechanically, even
      // when it also trips mechanical rules (e.g. no commits): only a judge
      // can decide whether the block is satisfiable, and a mechanical bounce
      // would just push the executor to commit a placeholder instead of
      // waiting on the sibling task. The mechanical facts still reach the
      // judge as VERIFIER FACTS, exactly as they already do whenever a judge
      // runs.
      const blockedOnSibling = typeof report === 'string' && report.includes('blocked-on-sibling')
      if (facts !== null && !blockedOnSibling) {
        const mech = mechanicalViolations(t, facts)
        const freshRules = mech.filter((v) => !mechSeen.has(v.class + '|' + v.rule))
        if (mech.length > 0 && freshRules.length === mech.length) {
          // Once per rule: bounce only when every rule in this set is fresh.
          // Any repeated rule routes the whole attempt to the judge — only a
          // judge can decide satisfiable.
          mech.forEach((v) => mechSeen.add(v.class + '|' + v.rule))
          verdict = { ok: false, violations: mech,
            remarks: ['mechanical verification — no model judged this attempt'] }
          kind = 'mechanical'
          log(t.id + ': mechanical reject [' + mech.map((v) => v.class).join(', ')
            + '] — rework without a judge')
        }
      }
      if (verdict === null) {
        if (t.supervision === 'mechanical' && !blockedOnSibling && facts !== null
          && mechanicalViolations(t, facts).length === 0) {
          verdict = { ok: true, violations: [], remarks: ['independent mechanical contract checks passed'] }
          kind = 'mechanical'
        }
      }
      if (verdict === null) {
        log(t.id + ': judging (' + wave.supervisor.model + ')')
        verdict = await call(supervisorPrompt(t, report, facts),
          { model: wave.supervisor.model, effort: wave.supervisor.effort ?? 'high',
            label: 'judge:' + t.id, phase: 'Wave', schema: VERDICT_SCHEMA }, rung)
        if (verdict === null) return finish(budgetStopped ? 'budget-exhausted' : 'error')
      }

      const attempt = { rung, model, effort, kind, verdict, escalation: null }
      attempts.push(attempt)
      const priorVerdict = prevVerdict
      prevVerdict = verdict
      const viols = verdict.violations ?? []
      log(t.id + ': verdict ' + (verdict.ok === true ? 'ok'
        : 'rejected [' + viols.map((v) => v.class).join(', ') + ']'))

      // Priority order is load-bearing; see the spec.
      // (c) The judge itself classed a violation as 'environment': the
      // machine, not the work, blocked it — this outranks satisfiable:false,
      // because the contract is not what failed.
      if (viols.some((v) => v.class === 'environment')) {
        const envViol = viols.find((v) => v.class === 'environment')
        return finish('environment-blocked',
          environmentInfo('supervisor', envViol.evidence, cmdFromRule(envViol.rule)))
      }
      if (viols.some((v) => v.satisfiable === false)) return finish('contract-unsatisfiable')
      if (verdict.ok === true) return finish('ok')
      if (viols.some((v) => v.pasteReproduced === false)) pasteStrikes++
      if (pasteStrikes >= 2) {
        attempt.escalation = 'paste-two-strikes'
        if (rung + 1 < rungs.length) log(t.id + ': escalating (paste-two-strikes) → ' + rungs[rung + 1])
        break
      }
      if (attemptOnRung === MAX_ATTEMPTS_PER_RUNG) {
        attempt.escalation = sameRuleRepeat(priorVerdict, verdict)
          ? 'same-rule-repeat' : 'rung-exhausted'
        if (rung + 1 < rungs.length) {
          log(t.id + ': escalating (' + attempt.escalation + ') → ' + rungs[rung + 1])
        }
      }
    }
  }
  return finish('failed')
}

phase('Wave')
log('wave: ' + wave.tasks.length + ' task(s) from base ' + wave.base.slice(0, 7))
const results = await pipeline(wave.tasks, (t) => runTask(t))
const tasks = results.map((r, i) => r ??
  { id: wave.tasks[i].id, status: 'error', branch: 'wave/' + wave.tasks[i].id, attempts: [] })
for (const t of tasks) log('task ' + t.id + ': ' + t.status)
return {
  status: tasks.every((t) => t.status === 'ok') ? 'done' : 'partial',
  errors: [],
  tasks,
}
