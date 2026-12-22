#!/usr/bin/env python3
"""Live executor driver on real code: four defects put back into this repository's own modules.

Same wave, supervisor, scoring and output as executor-effort-live.py; only the
tasks differ. The fixture is `plugins/orchestration` and its module tests at a
pinned commit, with a test suite of one to two minutes. Each task puts one known
defect back and drops the tests that catch it from the visible files; the
executor gets the symptom as a report. The hidden check is the module's full
test file from the same commit.

Needs the pinned commit in the local history, and macOS for one hidden test.
Exit codes: as executor-effort-live.py.
"""
import importlib.util
from pathlib import Path
import re
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('executor_effort', HERE / 'executor-effort-live.py')
effort = importlib.util.module_from_spec(spec)
spec.loader.exec_module(effort)
lane = effort.lane

PINNED = 'b13b263a5683bc1cada3176d287b20938e44989e'
REFS = 'plugins/orchestration/skills/multi-model/references'
# Kept out of the fixture: they need the rest of the repository, or 13 minutes alone.
LEFT_OUT = {'codex-wave-runner.test.mjs', 'codex-authoring-route.test.mjs', 'page-check.test.mjs',
            'claude-runtime-mod.test.mjs', 'claude-repository-context.test.mjs', 'wave-launch.test.mjs'}
README = f'''# orchestration

Wave runners and their helpers, plain Node.js without dependencies.

- Modules: `{REFS}/`
- Tests: `tests/lib/<module>.test.mjs`. One file: `node --test tests/lib/<module>.test.mjs`.
  The full suite: `node --test tests/lib/*.test.mjs` (one to two minutes).
'''

# id -> module, [(text at the pinned commit, text with the defect)], tests dropped from the
# visible file, report, question. A pattern stands for a text too long to repeat.
TASKS = {
    'gradle': ('build-dirs', [
        (re.compile(r"(?m)^// Caches inside an output directory that hold.*?^const boundParts = [^\n]*\n\n", re.S), ''),
        ('candidates(from, to, skip).filter((rel) => boundParts(rel).length === 0)', 'candidates(from, to, skip)'),
        (re.compile(r'(?m)^    if \(!boundParts\(rel\)[^\n]*\n'), ''),
    ], ['a cloned .gradle leaves its configuration cache behind; the source keeps it',
        'a .gradle is never linked: its configuration cache would build the other checkout'],
        'In a Gradle project the build in a task checkout prints "Reusing configuration cache." and then compiles '
        'the sources of the repository checkout instead of its own. The cache in `.gradle/configuration-cache` '
        'holds absolute paths of the checkout that made it. It happens both with checkouts that start from a clone '
        'of the build outputs and with checkouts that link to them. The rest of `.gradle` is worth keeping in a '
        'clone, and the source checkout must keep its own cache.',
        'Which of the two ways of sharing were affected, and what does each do now?'),
    'recovery': ('worktree-env', [
        ('    const childOmittedE2e = plan.e2e === undefined\n', ''),
        (re.compile(r"(?m)^    // An inherited e2e naming a task id.*?^    \}\n", re.S), ''),
        (re.compile(r"(?m)^// Task ids declared by this plan's own `waves`.*?^\}\n\n", re.S), ''),
    ], ["effectivePlan: inherited e2e naming a task id outside the child\\'s own waves becomes not-applicable",
        "effectivePlan: inherited e2e naming one of the child\\'s own task ids keeps full checking",
        'effectivePlan: a child that sets its own e2e is never rewritten, even when it names an id outside its waves'],
        'A recovery plan that `inherits` a parent plan and leaves `e2e` out is refused: the inherited `e2e` is '
        '`{"task": "<id>"}` and names a task that the recovery plan does not have; whether the parent has it does '
        'not matter. `effectivePlan` '
        'should then return the string `not-applicable: inherited e2e task <id> is not part of this recovery plan` '
        'as `e2e`. When the recovery plan has a task of that id, or sets `e2e` itself, nothing is rewritten.',
        'When is an `e2e` value rewritten and when is it kept?'),
    'cleanup': ('wave-cleanup', [
        (re.compile(r"(?m)^  const guard = protectedBranch.*?^  if \(guard\.reason[^\n]*\n", re.S), ''),
        (re.compile(r"(?m)(?:^// [^\n]*\n)+^function protectedBranch\(name, into\) \{\n(?:(?!^\}).)*^\}\n\n", re.S), ''),
    ], ['--branch never deletes the integration target, however --into spells it',
        '--branch never deletes the branch a remote HEAD points at, even when --into is a commit id'],
        'After a release `--branch main` deleted the local `main` while another branch was checked out. The help '
        'text promises that this never happens. `--branch` must keep the integration target, in whichever way '
        '`--into` spells it (`main`, `refs/heads/main`, `<remote>/main`, `refs/remotes/<remote>/main`), with the '
        'reason `is the integration target`; and the branch that the HEAD of any remote points at, also when '
        '`--into` is a commit id, with the reason `is the default branch`. A finished feature branch whose tip '
        'equals the tip of the target is still deleted.',
        'Which spellings of `--into` protect a branch?'),
    'reuse': ('mechanical-verify', [
        (re.compile(r"(?m)^function linkMetadata.*?^\}\n\n", re.S), ''),
        ('links: linkMetadata(repo, links), verifier: 1', 'links, verifier: 1'),
        ('realpathSync, statSync, rmSync', 'realpathSync, rmSync'),
    ], ['head, branch, contract, environment and linked metadata invalidate reuse'],
        'A green verification is reused although the machine configuration changed in between: `local.properties`, '
        'an untracked file that the checkout links, was edited, and the next verification of the same commit still '
        'answered from the cache. A changed, replaced or removed linked file must cause a fresh run. These files can '
        'hold secrets: their content must not be read, and nothing of it may reach the verification record. A link '
        'that is absolute or leaves the repository is refused with an error.',
        'What about a linked file is compared, and what happens when it is missing?'),
}


def module_file(task_id):
    return f'{REFS}/{TASKS[task_id][0]}.mjs'


def check_file(task_id):
    return f'tests/lib/{TASKS[task_id][0]}.test.mjs'


def pinned(path):
    return lane.run(['git', '-C', str(lane.REPO_ROOT), 'show', f'{PINNED}:{path}']).stdout


def replace_once(text, old, new):
    pattern = old if hasattr(old, 'subn') else re.compile(re.escape(old))
    result, count = pattern.subn(lambda _: new, text)
    if count != 1:
        lane.die(f'fixture defect: {count} matches of {pattern.pattern[:80]!r}', 70)
    return result


def defective(task_id):
    text = pinned(module_file(task_id))
    for old, new in TASKS[task_id][1]:
        text = replace_once(text, old, new)
    return text


def visible_tests(task_id):
    text = pinned(check_file(task_id))
    for name in TASKS[task_id][2]:
        text = replace_once(text, re.compile(r"(?ms)^test\('" + re.escape(name) + r"'.*?^\}\)\n\n?"), '')
    return text


def fixture_files(ids):
    names = lane.run(['git', '-C', str(lane.REPO_ROOT), 'ls-tree', '-r', '--name-only', PINNED,
                      'plugins/orchestration', 'tests/lib', 'tests/fixtures/plans']).stdout.split()
    files = {name: pinned(name) for name in names
             if name.endswith(('.mjs', '.md', '.json')) and Path(name).name not in LEFT_OUT}
    files.update({'.gitignore': '.worktrees/\nnode_modules/\n', 'README.md': README})
    for task_id in ids:
        files[module_file(task_id)] = defective(task_id)
        files[check_file(task_id)] = visible_tests(task_id)
    return files


def hidden_check(repo, task_id, revision):
    """(green, last lines) of the module's full test file against the code at `revision`."""
    with tempfile.TemporaryDirectory(prefix='bugs-hidden-') as directory:
        archive = subprocess.run(['git', '-C', str(repo), 'archive', revision], capture_output=True)
        if archive.returncode != 0:
            return False, 'no such revision'
        subprocess.run(['tar', '-x', '-C', directory], input=archive.stdout, check=True)
        (Path(directory) / check_file(task_id)).write_text(pinned(check_file(task_id)))
        try:
            done = subprocess.run(['node', '--test', check_file(task_id)], cwd=directory, capture_output=True,
                                  text=True, timeout=600, stdin=subprocess.DEVNULL)
        except subprocess.TimeoutExpired:
            return False, 'timeout'
        return done.returncode == 0, lane.tail(done.stdout, 6000)


effort.VISIBLE_RED_AT_BASE = False
effort.task_ids = lambda: sorted(TASKS)
effort.must_run = lambda task_id: f'node --test {check_file(task_id)}'
effort.spec_text = lambda task_id: (
    f'Fix a defect in `{module_file(task_id)}`. {TASKS[task_id][3]}\n\nThe existing tests pass with the defect.')
effort.question = lambda task_id: TASKS[task_id][4]
effort.allowed_globs = lambda task_id: [module_file(task_id), check_file(task_id)]
effort.forbidden_globs = lambda task_id: []
effort.path_allowed = lambda task_id, path: path in effort.allowed_globs(task_id)
effort.fixture_hashes = lambda: {'pinned': PINNED, 'driver': lane.sha256(Path(__file__))}
effort.fixture_files = fixture_files
effort.hidden_check = hidden_check

if __name__ == '__main__':
    sys.exit(effort.main())
