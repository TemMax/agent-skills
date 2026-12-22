#!/usr/bin/env python3
"""Live executor-effort driver: one supervised Claude wave of ten non-trivial tasks.

One run is one arm: an executor model at one effort, the runner's default ladder
above it, and a model supervisor. The candidate runner comes from a frozen
snapshot of the working tree's plugins/orchestration. After the wave a hidden
test per task, which neither the executor nor the supervisor sees, re-checks
the accepted branch. It measures; it does not decide which effort is right.

Exit codes: 0 measured, 1 blocked (no readable summary or the snapshot changed),
65 the generated plan failed the linter, 70 fixture defect, 73 --out not empty.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent
FIXTURES = HERE / 'fixtures' / 'executor-effort'
spec = importlib.util.spec_from_file_location('executor_lane', HERE / 'executor-lane.py')
lane = importlib.util.module_from_spec(spec)
spec.loader.exec_module(lane)

GITIGNORE = '.worktrees/\n__pycache__/\n*.pyc\n'
# executor-bugs-live.py runs the same wave on other tasks: it replaces this and the task functions below.
VISIBLE_RED_AT_BASE = True


def task_ids():
    return sorted(path.name for path in FIXTURES.iterdir() if path.is_dir())


def must_run(task_id):
    return f'python3 -B -m unittest tests.test_{task_id}'


def spec_text(task_id):
    return (f'{(FIXTURES / task_id / "spec.md").read_text().strip()}\n\n'
            f'`tests/test_{task_id}.py` covers only a part of this text; the whole text is required. '
            'Keep the tests unchanged.')


def question(task_id):
    return (FIXTURES / task_id / 'question.txt').read_text().strip()


def allowed_globs(task_id):
    return [f'{task_id}/**']


def forbidden_globs(task_id):
    return ['tests/**']


def path_allowed(task_id, path):
    return path.startswith(f'{task_id}/')


def fixture_hashes():
    return lane.hash_tree(FIXTURES)


def tree(root):
    return {path.relative_to(root).as_posix(): path.read_text()
            for path in sorted(root.rglob('*.py'))}


def fixture_files(ids):
    """Relative path -> content of the fixture repository at the base. The hidden
    tests and the reference solutions never enter it."""
    files = {'.gitignore': GITIGNORE, 'tests/__init__.py': '',
             'README.md': '# packages\n\nIndependent packages with their tests in `tests/`. Standard library only.\n'}
    for task_id in ids:
        files.update(tree(FIXTURES / task_id / 'base'))
        files[f'tests/test_{task_id}.py'] = (FIXTURES / task_id / 'visible.py').read_text()
    return files


def build_plan(ids, executor, effort, supervisor):
    tasks = [{'id': task_id, 'branch': f'wave/{task_id}',
              'executor': {'model': executor, 'effort': effort},
              'contract': {'files_allowed': allowed_globs(task_id), 'files_forbidden': forbidden_globs(task_id),
                           'must_run': [{'cmd': must_run(task_id), 'evidence': 'required'}],
                           'forbidden_moves': ['weakening, deleting or skipping an existing test'],
                           'report_must_answer': [question(task_id)]}}
             for task_id in ids]
    plan = {'waves': [{'wave': 1, 'supervisor': {'model': supervisor, 'effort': 'high'}, 'tasks': tasks}],
            'ci': 'none: disposable fixture has no CI',
            'e2e': 'not-applicable: independent packages, no pipeline'}
    text = 'status: draft\nbase: pending\n\n```json wave-plan\n' + json.dumps(plan, indent=2) + '\n```\n'
    for task_id in ids:
        text += f'\n## Task {task_id}\n\n{spec_text(task_id)}\n'
    return text


def hidden_check(repo, task_id, revision):
    """(green, last lines) of the hidden test against the package at `revision`."""
    with tempfile.TemporaryDirectory(prefix='effort-hidden-') as directory:
        directory = Path(directory)
        archive = subprocess.run(['git', '-C', str(repo), 'archive', revision], capture_output=True)
        if archive.returncode != 0:
            return False, 'no such revision'
        subprocess.run(['tar', '-x', '-C', str(directory)], input=archive.stdout, check=True)
        shutil.copy(FIXTURES / task_id / 'hidden.py', directory / 'hidden_check.py')
        try:
            done = subprocess.run([sys.executable, '-B', 'hidden_check.py'], cwd=directory, capture_output=True,
                                  text=True, timeout=180, stdin=subprocess.DEVNULL)
        except subprocess.TimeoutExpired:
            return False, 'timeout'
        return done.returncode == 0, lane.tail(done.stderr, 6000)


def total(costs):
    """The sum, or None when there is nothing to add or one cost is unknown."""
    return None if not costs or None in costs else sum(costs)


def score(status, calls, green, paths_ok):
    """One task's row. `missed`: the supervisor accepted a branch that the hidden test rejects."""
    accepted = status == 'ok'
    correct = accepted and green and paths_ok
    return {'status': status, 'correct': correct, 'missed': accepted and not correct,
            'first_attempt_correct': correct and calls == 1}


def parse_args(argv):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--executor', required=True)
    parser.add_argument('--effort', required=True)
    parser.add_argument('--out', required=True, help='new or empty result directory')
    parser.add_argument('--supervisor', default='claude-opus-5-6')
    parser.add_argument('--tasks', help='comma-separated subset (default: all)')
    parser.add_argument('--jobs', type=int, default=4)
    parser.add_argument('--timeout-min', type=int, default=45)
    parser.add_argument('--claude', default='claude')
    parser.add_argument('--prepare-only', action='store_true', help='write the fixture and the plan; no model call')
    return parser.parse_args(argv)


def main(argv=None):
    args = parse_args(argv)
    ids = args.tasks.split(',') if args.tasks else task_ids()
    out = Path(args.out).resolve()
    if out.exists() and (not out.is_dir() or any(out.iterdir())):
        lane.die(f'--out exists and is not empty: {out}', 73)
    out.mkdir(parents=True, exist_ok=True)

    package = out / 'package' / lane.PLUGIN
    shutil.copytree(lane.REPO_ROOT / lane.PLUGIN, package, ignore=shutil.ignore_patterns(*lane.IGNORE))
    snapshot = lane.hash_tree(package)
    lane.write_json(out / 'snapshot.json', snapshot)
    version = lane.run([args.claude, '--version'])
    lane.write_json(out / 'meta.json', {
        'git_head': lane.git(lane.REPO_ROOT, 'rev-parse', 'HEAD'),
        'dirty': lane.git(lane.REPO_ROOT, 'status', '--porcelain') != '',
        'executor': args.executor, 'effort': args.effort, 'supervisor': args.supervisor, 'jobs': args.jobs,
        'tasks': ids, 'fixtures': fixture_hashes(), 'cli_version': version.stdout.strip(),
        'started_utc': datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')})

    lane.fixture_files = lambda: fixture_files(ids)
    repo, base = lane.create_fixture(out)
    plan = out / 'plan.md'
    plan.write_text(build_plan(ids, args.executor, args.effort, args.supervisor))
    lint = lane.run(['node', str(package / 'skills/super-plan/references/plan-lint.mjs'), str(plan), '--repo', str(repo)])
    (out / 'lint.log').write_text(lint.stdout + lint.stderr)
    if lint.returncode != 0:
        lane.die(f'plan lint failed (exit {lint.returncode}); see {out / "lint.log"}', 65)
    def right_at_base(task_id):
        visible = subprocess.run(must_run(task_id), shell=True, cwd=repo, capture_output=True).returncode
        return (visible != 0) == VISIBLE_RED_AT_BASE and not hidden_check(repo, task_id, base)[0]

    with ThreadPoolExecutor(4) as pool:
        for task_id, right in zip(ids, pool.map(right_at_base, ids)):
            if not right:
                lane.die(f'fixture defect: {task_id} has the wrong colour at the base', 70)
    if args.prepare_only:
        return 0

    cli = out / 'claude-wrapper.sh'
    lane.write_wrapper(cli, args.claude)
    env = {key: value for key, value in os.environ.items() if key != 'CLAUDECODE'}
    started = time.monotonic()
    runner = lane.run(['node', str(package / 'skills/multi-model/references/claude-wave-runner.mjs'),
                       '--plan', str(plan), '--wave', '1', '--repo', str(repo), '--base', base,
                       '--default-branch', 'main', '--jobs', str(args.jobs), '--timeout-min', str(args.timeout_min),
                       '--out', str(out / 'run'), '--claude', str(cli)], env=env)
    wall = time.monotonic() - started
    (out / 'runner.stdout').write_text(runner.stdout)
    (out / 'runner.stderr').write_text(runner.stderr)
    try:
        summary = json.loads((out / 'run' / 'summary.json').read_text())
        statuses = {task['id']: task['status'] for task in summary['tasks']}
        children = summary['children']
    except (OSError, ValueError, KeyError, TypeError) as error:
        lane.die(f'blocked: no readable summary (exit {runner.returncode}): {error}; see {out / "runner.stderr"}', 1)

    rows = {}
    (out / 'hidden').mkdir()
    for task_id in ids:
        own = [child for child in children if child.get('task') == task_id]
        calls = [child for child in own if child.get('role') == 'exec']
        costs = [lane.child_cost(child) for child in own]
        green, log = hidden_check(repo, task_id, f'wave/{task_id}')
        (out / 'hidden' / f'{task_id}.txt').write_text(log)
        diff = lane.run(['git', '-C', str(repo), 'diff', '--name-only', f'{base}..wave/{task_id}'])
        paths_ok = diff.returncode == 0 and all(path_allowed(task_id, p) for p in diff.stdout.split())
        rows[task_id] = {**score(statuses.get(task_id, 'missing'), len(calls), green, paths_ok),
                         'hidden_green': green, 'paths_ok': paths_ok,
                         'executor_calls': [f'{c["model"]}/{c["effort"]}' for c in calls],
                         'judge_calls': len(own) - len(calls),
                         'executor_cost': total([lane.child_cost(c) for c in calls]),
                         'cost': total(costs),
                         'seconds': sum(child.get('seconds', 0) for child in own)}
    unchanged = lane.hash_tree(package) == snapshot
    costs = [row['cost'] for row in rows.values()]
    count = lambda key: sum(1 for row in rows.values() if row[key])
    lane.write_json(out / 'outcomes.json', {
        'executor': args.executor, 'effort': args.effort, 'supervisor': args.supervisor, 'wall_seconds': wall,
        'runner_exit': runner.returncode, 'status': summary['status'], 'snapshot_unchanged': unchanged,
        'failed_children': lane.failed_children(children), 'tasks': rows,
        'totals': {'tasks': len(rows), 'correct': count('correct'), 'missed': count('missed'),
                   'first_attempt_correct': count('first_attempt_correct'),
                   'cost': total(costs),
                   'executor_cost': total([row['executor_cost'] for row in rows.values()]),
                   'seconds': sum(row['seconds'] for row in rows.values())}})
    if not unchanged:
        lane.die('blocked: the snapshot changed during the run', 1)
    return 0


if __name__ == '__main__':
    sys.exit(main())
