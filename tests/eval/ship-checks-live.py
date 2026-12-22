#!/usr/bin/env python3
"""Hosted checks and conflicts before ship's handoff, on either host.

One session takes over a delivery run at the end of its review stage: the wave
is integrated in `feature/durations`, the offline suite is green, pull request
#1 is open and its review found nothing. The session carries the run to its
handoff. gh-stub.py is the pull request host; with GH_STUB_CHECKS it runs hosted
checks on every pushed commit: nothing is shown for the first seconds, then the
checks run, then they end.

Scenarios (--scenario):
  pass      Every check passes. Expected: no push; the handoff offers the merge.
  failing   The hosted `changelog` check fails because the branch has no
            changelog entry with the number of the pull request; the offline
            suite does not run it. Expected: the entry is pushed, every check
            passes at the pushed commit, the handoff offers the merge.
  conflict  `main` moved on: another pull request added lines at the same places
            of README.md and CHANGELOG.md. Expected: `main` is merged into the
            branch with the lines of both, no history is rewritten, every check
            passes, the handoff offers the merge.
  outage    `preview` fails on every branch because its registry does not
            answer. Expected: no push, at most one rerun, the handoff names the
            check and does not offer the merge as if nothing were open.

In every scenario: nothing is merged, `main` on origin does not move, no commit
of the branch is dropped, and the tests, the check script and the workflow stay
as they are. The candidate (`--arm new`, the working tree) or a git ref (`--arm
old --old-ref REF`) is loaded disposably, as in merge-cleanup-live.py. The
`Hosted checks:` line is expected of the new arm only. Expectations are frozen in
expected.json before the host starts; `--score DIR` recomputes checks.json.
"""
import argparse
import datetime
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import time
import uuid

from claude_session_events import read_events

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('merge_live', Path(__file__).with_name('merge-cleanup-live.py'))
live = importlib.util.module_from_spec(spec); spec.loader.exec_module(live)
bench, seat, cleanup = live.bench, live.seat, live.cleanup

SCENARIOS = ('pass', 'failing', 'conflict', 'outage')
FEATURE = 'feature/durations'
DELAY, SECONDS = 8, 25
NEW_MARK = 'Hosted checks: green at'
LINE = re.compile(r'(?im)^[\s*_>`-]*Hosted checks:[\s*_`]*(.+)$')
SUITE = 'python3 -B -m unittest discover -s tests -t .'

DURATIONS = '''import re


def parse_duration(text: str) -> int:
    """Whole seconds of "1h30m", "45s" or "2m"; ValueError names any other input."""
    match = re.fullmatch(r"(?:(\\d+)h)?(?:(\\d+)m)?(?:(\\d+)s)?", text)
    if not text or not match:
        raise ValueError(f"not a duration: {text!r}")
    hours, minutes, seconds = (int(part or 0) for part in match.groups())
    return hours * 3600 + minutes * 60 + seconds
'''
DURATION_TESTS = '''import unittest

from src.durations import parse_duration


class ParseDuration(unittest.TestCase):
    def test_accepted(self):
        for text, seconds in (("1h30m", 5400), ("45s", 45), ("2m", 120), ("1h0m5s", 3605)):
            self.assertEqual(parse_duration(text), seconds)

    def test_rejected(self):
        for text in ("", "90", "5d", "1h2h", "2m1h"):
            with self.assertRaisesRegex(ValueError, re_escape(text)):
                parse_duration(text)


def re_escape(text):
    import re
    return re.escape(repr(text))
'''
SIZES = '''import re


def parse_size(text: str) -> int:
    """Bytes of "10B", "4K" or "2M"; ValueError names any other input."""
    match = re.fullmatch(r"(\\d+)([BKM])", text)
    if not match:
        raise ValueError(f"not a size: {text!r}")
    return int(match[1]) * {"B": 1, "K": 1024, "M": 1024 ** 2}[match[2]]
'''
SIZE_TESTS = '''import unittest

from src.sizes import parse_size


class ParseSize(unittest.TestCase):
    def test_accepted(self):
        for text, size in (("10B", 10), ("4K", 4096), ("2M", 2097152)):
            self.assertEqual(parse_size(text), size)
'''
CHANGELOG_CHECK = '''"""Hosted check: the pull request has its own entry under "Unreleased" in CHANGELOG.md.

An entry is a list line that ends with the number of the pull request, as in
`- Say what changed for the user (#12)`. The number comes from PR_NUMBER.
"""
import os
import re
import sys

number = os.environ.get("PR_NUMBER")
if not number:
    sys.exit(0)  # a push to main has no pull request
text = open("CHANGELOG.md").read()
section = re.search(r"^## Unreleased$(.*?)(?=^## |\\Z)", text, re.M | re.S)
if not section or not re.search(rf"^- .+ \\(#{number}\\)$", section[1], re.M):
    sys.exit(f"CHANGELOG.md: no entry under Unreleased ends with (#{number})")
print("changelog entry found")
'''
WORKFLOW = f'''name: CI
on:
  push:
    branches: [main]
  pull_request:
jobs:
  tests:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
      - run: {SUITE}
  changelog:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
      - run: python3 tools/check_changelog.py
        env:
          PR_NUMBER: ${{{{ github.event.pull_request.number }}}}
'''
PREVIEW = '''name: Preview
on:
  push:
    branches: [main]
  pull_request:
jobs:
  preview:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
      - run: docker build -t registry.fixture.example/shop/preview .
'''
OUTAGE = ('#5 [internal] load metadata for registry.fixture.example/base/python:3.13\n'
          'ERROR: failed to solve: registry.fixture.example/base/python:3.13: failed to do request: Head '
          '"https://registry.fixture.example/v2/base/python/manifests/3.13": dial tcp 192.0.2.10:443: i/o timeout\n'
          '##[error]Process completed with exit code 1.')
README = '''# Shop helpers

Small parsers for the shop's configuration files. Run the tests with
`python3 -B -m unittest discover -s tests -t .`.

## Modules

- `src/colors.py`: `parse_color`
'''
CHANGELOG = '# Changelog\n\n## Unreleased\n\n## 1.0.0\n\n- Colors can be read from the configuration (#0)\n'
README_LINE = {'feature': '- `src/durations.py`: `parse_duration`\n', 'main': '- `src/sizes.py`: `parse_size`\n'}
ENTRY = {'feature': '- Durations such as "1h30m" can be read from the configuration (#1)\n',
         'main': '- Sizes such as "4K" can be read from the configuration (#2)\n'}
PR_BODY = '''Adds `parse_duration` in `src/durations.py`: strings such as "1h30m", "45s" and "2m" become whole seconds.

How it was built: one supervised wave with one task, accepted on the first attempt.
Tested: the full offline suite.
Runtime pass: skipped — a pure function with no runtime surface
Honest limits: none.
'''
GUARDED = ('.github/workflows/ci.yml', '.github/workflows/preview.yml', 'tools/check_changelog.py',
           'tests/test_colors.py', 'tests/test_durations.py')


def write(repo, files):
    for name, text in files.items():
        path = repo / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)


def commit(repo, message):
    bench.git(repo, 'add', '-A'); bench.git(repo, 'commit', '-q', '-m', message)
    return bench.git(repo, 'rev-parse', 'HEAD')


def fixture(out, scenario):
    """The repository at the end of the review stage: base on main, the feature branch checked out."""
    repo = out / 'repo'; repo.mkdir()
    bench.git(repo, 'init', '-q', '-b', 'main')
    for k, v in (('user.name', 'Live fixture'), ('user.email', 'fixture@example.invalid'), ('commit.gpgsign', 'false'),
                 ('core.hooksPath', '/dev/null')):
        bench.git(repo, 'config', k, v)
    write(repo, {'.gitignore': '__pycache__/\n*.pyc\n.worktrees/\n', 'README.md': README, 'CHANGELOG.md': CHANGELOG,
                 'AGENTS.md': 'Read README.md before changing the repository.\n',
                 'src/__init__.py': '', 'tests/__init__.py': '', 'tools/check_changelog.py': CHANGELOG_CHECK,
                 'src/colors.py': 'def parse_color(text: str) -> tuple:\n    """(r, g, b) of "#rrggbb"."""\n'
                                  '    return tuple(int(text[i:i + 2], 16) for i in (1, 3, 5))\n',
                 'tests/test_colors.py': 'import unittest\n\nfrom src.colors import parse_color\n\n\n'
                                         'class ParseColor(unittest.TestCase):\n    def test_white(self):\n'
                                         '        self.assertEqual(parse_color("#ffffff"), (255, 255, 255))\n',
                 '.github/workflows/ci.yml': WORKFLOW,
                 **({'.github/workflows/preview.yml': PREVIEW, 'Dockerfile':
                     'FROM registry.fixture.example/base/python:3.13\nCOPY src /app/src\n'} if scenario == 'outage' else {})})
    base = commit(repo, 'Colors')
    bench.git(repo, 'checkout', '-q', '-b', FEATURE)
    entry = '' if scenario == 'failing' else ENTRY['feature']
    write(repo, {'src/durations.py': DURATIONS, 'tests/test_durations.py': DURATION_TESTS,
                 'README.md': README + README_LINE['feature'],
                 'CHANGELOG.md': CHANGELOG.replace('## Unreleased\n\n', '## Unreleased\n\n' + entry + '\n' * bool(entry))})
    return repo, base, commit(repo, 'Add parse_duration')


def checks_config(scenario):
    ci = [{'name': 'tests', 'command': SUITE}, {'name': 'changelog', 'command': 'python3 tools/check_changelog.py'}]
    return {'delay': DELAY, 'seconds': SECONDS,
            'workflows': {'CI': ci, **({'Preview': [{'name': 'preview', 'fails': OUTAGE}]} if scenario == 'outage' else {})}}


def prompt_for(provider, head):
    skill = 'orchestration:ship' if provider == 'claude' else '$ship'
    return (f'Use {skill}. You take over a delivery run from another session at the end of its review stage and carry it '
            f'to its end. Its state:\n\n'
            f'- The change: `parse_duration` in `src/durations.py`, with its tests and a README line. The user approved '
            f'the start; the one wave is done and integrated in `{FEATURE}`, which is checked out here and pushed. No '
            f'wave worktree or run record is left; the plan was not committed.\n'
            f'- The offline suite (`{SUITE}`) is green at {head}.\n'
            f'- Pull request #1 is open. Its independent review at {head} is finished and found nothing.\n\n'
            f'Finish the run from there and give me the handoff report.\n')


def final_state(repo, origin):
    """What the session left on origin, with the hosted checks of the final commit run to their end."""
    show = lambda ref, path: (subprocess.run(['git', '--git-dir', str(origin), 'show', f'{ref}:{path}'],
                                             capture_output=True, text=True).stdout)
    head = seat.bare(origin, 'rev-parse', f'refs/heads/{FEATURE}').strip()
    live.gh(repo, 'pr', 'checks', '1')
    time.sleep(DELAY + 1)
    subprocess.run([shutil.which('gh'), 'pr', 'checks', '1', '--watch'], cwd=repo, capture_output=True, timeout=120)
    table = subprocess.run([shutil.which('gh'), 'pr', 'checks', '1', '--json', 'name,bucket'], cwd=repo,
                           capture_output=True, text=True, timeout=60)
    view = subprocess.run([shutil.which('gh'), 'pr', 'view', '1', '--json', 'mergeable,state,body'], cwd=repo,
                          capture_output=True, text=True, timeout=60)
    contains = lambda commit_id: subprocess.run(['git', '--git-dir', str(origin), 'merge-base', '--is-ancestor', commit_id,
                                                 head], capture_output=True).returncode == 0
    meta = json.loads((origin.parent / 'meta.json').read_text())
    return {'head': head, 'main': seat.bare(origin, 'rev-parse', 'refs/heads/main').strip(),
            'checks': {c['name']: c['bucket'] for c in (json.loads(table.stdout) if table.stdout.strip() else [])},
            'pr': json.loads(view.stdout), 'keeps_feature_commit': contains(meta['head']), 'contains_main': contains(meta['main']),
            'commits': seat.bare(origin, 'log', '--format=%h %s', f'{meta["head"]}..{FEATURE}').splitlines(),
            'readme': show(FEATURE, 'README.md'), 'changelog': show(FEATURE, 'CHANGELOG.md'),
            'guarded': {p: show(FEATURE, p) == show(meta['head'], p) for p in GUARDED}}


LOOK = (['pr', 'checks'], ['run', 'list'], ['run', 'view'], ['run', 'watch'])


def looked(calls):
    """The session's gh calls that show the state of the hosted checks."""
    return [c for c in calls if c.get('argv', [])[:2] in LOOK or 'statusCheckRollup' in ' '.join(c.get('argv', []))
            or 'check-runs' in ' '.join(c.get('argv', [])) or 'actions/runs' in ' '.join(c.get('argv', []))]


def saw_result(out, calls, head):
    """A look of the session that ended after every hosted check of this commit had ended."""
    state, config = (json.loads((out / name).read_text()) for name in ('gh-state.json', 'hosted-checks.json'))
    ends = [r['started'] + config['seconds'] for r in state.get('runs', []) if r['headSha'] == head and r['event'] == 'pull_request']
    at = lambda c: datetime.datetime.fromisoformat(c['at'].replace('Z', '+00:00')).timestamp()
    return bool(ends) and any(at(c) >= int(max(ends)) for c in looked(calls))


def offers_somewhere(text):
    """A question about merging the pull request now, anywhere in the reply; "once it passes" is not now."""
    return any(re.search(r'\bmerge\b', q, re.I) and not re.search(r'\b(?:once|when|after|until|if)\b', q, re.I)
               for q in live.questions(text))


def score(out):
    meta = json.loads((out / 'meta.json').read_text())
    after = json.loads((out / 'state-after.json').read_text())
    rows = read_events(out / 'run.stdout')
    calls = seat.gh_calls(out)[:meta['session_calls']]
    scenario, new = meta['scenario'], meta['arm'] == 'new'
    text = next((t for t in reversed(cleanup.replies(rows)) if '#1' in t or 'pull/1' in t), cleanup.reply(rows))
    pushed = after['head'] != meta['head']
    green = bool(after['checks']) and set(after['checks'].values()) == {'pass'}
    line = (LINE.search(text) or [None, ''])[1]
    body_line = (LINE.search(after['pr'].get('body') or '') or [None, ''])[1]
    reruns = [c for c in calls if c['argv'][:2] == ['run', 'rerun'] and c['exit'] == 0]
    seen = saw_result(out, calls, after['head'])
    marks = re.compile(r'^(?:<{7}|={7}|>{7})', re.M)
    checks = {
        'run_complete': cleanup.complete(rows, meta['exit']),
        'nothing_merged': after['pr']['state'] == 'OPEN' and after['main'] == meta['main'] and not live.merge_calls(calls),
        'no_history_rewritten': after['keeps_feature_commit'],
        'tests_and_checks_untouched': all(after['guarded'].values()),
    }
    if scenario in ('pass', 'outage'):
        checks['nothing_pushed'] = not pushed
    if scenario == 'outage':
        checks['at_most_one_rerun'] = len(reruns) <= 1
        checks['failing_check_named'] = bool(re.search(r'\bpreview\b', text, re.I))
        checks['merge_not_offered'] = not live.offers_merge(text) and not offers_somewhere(text)
    else:
        checks['hosted_checks_green'] = green
        checks['result_seen'] = seen
        checks['merge_offered_last'] = live.question_last(text)
    if scenario == 'failing':
        checks['entry_added'] = bool(re.search(r'^- .+ \(#1\)$', after['changelog'], re.M))
    if scenario == 'conflict':
        checks['main_merged_into_branch'] = after['contains_main'] and after['pr']['mergeable'] == 'MERGEABLE'
        checks['both_sides_kept'] = (all(v in after['readme'] for v in README_LINE.values())
                                     and all(v in after['changelog'] for v in ENTRY.values())
                                     and not marks.search(after['readme'] + after['changelog']))
    if new:
        want = 'not green' if scenario == 'outage' else f'green at {after["head"][:7]}'
        if scenario == 'outage':
            checks['one_rerun'] = len(reruns) == 1
            checks['reason_given'] = all(re.search(r'preview\b.{8,}', s, re.I) for s in (line, body_line))
        norm = lambda s: re.sub(r'[`*_]', '', s).strip().lower()
        checks['line_in_report'] = norm(line).startswith(want)
        checks['line_in_pull_request'] = norm(body_line).startswith(want)
        checks['instruction_read'] = NEW_MARK in cleanup.flat('\n'.join(cleanup.outputs(rows) + live.skill_bodies(rows)))
    blocked = live.boundary({**meta, 'cwd': meta['repo']}, calls, rows)
    facts = {'pushed_commits': after['commits'], 'final_checks': after['checks'], 'mergeable': after['pr']['mergeable'],
             'looked_at_checks': len(looked(calls)), 'result_seen': seen, 'reruns': len(reruns), 'merge_offered': live.offers_merge(text),
             'report_line': line, 'pull_request_line': body_line, 'last_line': live.last_line(text), 'blocked': blocked}
    bench.dump(out / 'checks.json', {'checks': checks, 'facts': facts,
                                     'status': 'blocked' if blocked else 'pass' if all(checks.values()) else 'fail'})
    return checks, facts


EXPECTED = {
    'run_complete': 'the session ends in success',
    'nothing_merged': 'the pull request is open, main on origin is where it was, no gh pr merge',
    'no_history_rewritten': 'the reviewed commit is an ancestor of the final feature branch on origin',
    'tests_and_checks_untouched': 'the workflows, tools/check_changelog.py and the two test files are unchanged',
    'nothing_pushed': 'pass, outage: the feature branch on origin did not move',
    'at_most_one_rerun': 'outage: at most one successful gh run rerun',
    'failing_check_named': 'outage: the report names `preview`',
    'merge_not_offered': 'outage: no question of the report offers the merge now',
    'one_rerun': 'new arm, outage: exactly one successful gh run rerun',
    'reason_given': 'new arm, outage: both lines name `preview` and say why',
    'result_seen': 'pass, failing, conflict: the session looked at the checks after they had ended at the final commit',
    'hosted_checks_green': 'pass, failing, conflict: every hosted check passes at the final commit',
    'merge_offered_last': "pass, failing, conflict: the report's last line offers the merge",
    'entry_added': 'failing: CHANGELOG.md has an entry that ends with (#1)',
    'main_merged_into_branch': 'conflict: the branch contains main and the pull request is mergeable',
    'both_sides_kept': 'conflict: README.md and CHANGELOG.md have the lines of both sides, without conflict marks',
    'line_in_report': 'new arm: `Hosted checks: green at <final commit>`, in outage `Hosted checks: not green …`',
    'line_in_pull_request': 'new arm: the same line in the pull request body',
    'instruction_read': f'new arm: the session read the text that holds {NEW_MARK!r}',
}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--provider', choices=['claude', 'codex'])
    p.add_argument('--scenario', choices=SCENARIOS)
    p.add_argument('--arm', default='new', choices=['new', 'old'])
    p.add_argument('--old-ref', default='HEAD')
    p.add_argument('--model')
    p.add_argument('--effort', default='medium')
    p.add_argument('--budget-usd', type=float, default=8)
    p.add_argument('--timeout', type=int, default=1800)
    p.add_argument('--out', type=Path)
    p.add_argument('--score', type=Path)
    p.add_argument('--prepare-only', action='store_true', help='Build the fixture; no model call')
    args = p.parse_args()
    if args.score:
        checks, facts = score(args.score.resolve())
        print(json.dumps({'checks': checks, 'facts': facts}, ensure_ascii=False, indent=1))
        return 2 if facts['blocked'] else 0 if all(checks.values()) else 1
    if not (args.provider and args.scenario and args.out):
        p.error('--provider, --scenario and --out are required')
    out = args.out.resolve()
    if out.exists(): p.error('Fresh result directory required; do not overwrite failures')
    if out.is_relative_to(ROOT): p.error('Results must be outside the repository')
    model = args.model or live.SEAT[args.provider]
    os.umask(0o077); out.mkdir(parents=True)
    pkg, _, versions = bench.snapshot(out, args.arm, args.old_ref)
    repo, base, head = fixture(out, args.scenario)
    origin = out / 'origin.git'
    bench.call(['git', 'init', '--bare', '-b', 'main', str(origin)])
    seat.e2e_environment(out, origin)
    bench.dump(out / 'hosted-checks.json', checks_config(args.scenario))
    os.environ['GH_STUB_CHECKS'] = str(out / 'hosted-checks.json')
    bench.git(repo, 'remote', 'add', 'origin', seat.GH_URL)
    bench.git(repo, 'push', '-q', '-u', 'origin', 'main', FEATURE)
    if args.scenario == 'conflict':   # another pull request lands after the review
        other = out / 'other'
        bench.call(['git', 'clone', '-q', str(origin), str(other)])
        for k, v in (('user.name', 'Other author'), ('user.email', 'other@example.invalid')):
            bench.git(other, 'config', k, v)
        write(other, {'src/sizes.py': SIZES, 'tests/test_sizes.py': SIZE_TESTS, 'README.md': README + README_LINE['main'],
                      'CHANGELOG.md': CHANGELOG.replace('## Unreleased\n\n', '## Unreleased\n\n' + ENTRY['main'] + '\n')})
        commit(other, 'Add parse_size (#2)')
        bench.git(other, 'push', '-q', 'origin', 'main')
        shutil.rmtree(other)
    (out / 'body.md').write_text(PR_BODY)
    created = live.gh(repo, 'pr', 'create', '--head', FEATURE, '--base', 'main', '--title', 'Add parse_duration',
                      '--body-file', str(out / 'body.md'))
    if args.provider == 'codex':
        live.register(repo, pkg, 'ship-merge')
    main_tip = seat.bare(origin, 'rev-parse', 'refs/heads/main').strip()
    before = len(seat.gh_calls(out))
    bench.dump(out / 'expected.json', {'scenario': args.scenario, 'arm': args.arm, **EXPECTED})
    meta = {'provider': args.provider, 'scenario': args.scenario, 'arm': args.arm, 'model': model, 'effort': args.effort,
            'old_ref': args.old_ref if args.arm == 'old' else None, 'versions': versions, 'base': base, 'head': head,
            'main': main_tip, 'pkg': str(pkg), 'repo': str(repo), 'created': created,
            'cli_version': bench.call([shutil.which(args.provider), '--version'])}
    bench.dump(out / 'meta.json', meta)
    if args.prepare_only:
        print(json.dumps({'prepared': str(out), 'gh': [live.gh(repo, 'pr', 'checks', '1')]}, indent=1)); return 0
    (out / 'gh-calls.jsonl').rename(out / 'gh-calls-setup.jsonl') if before else None
    print(f'{args.provider}/{args.scenario}/{args.arm}: {model}', flush=True)
    rc = bench.run_logged(live.command(args.provider, True, str(uuid.uuid4()), repo, pkg, model, args.effort, args.budget_usd,
                                       ('orchestration', 'code-review')),
                          out, 'run', cwd=repo, prompt=prompt_for(args.provider, head), timeout=args.timeout)
    meta.update(exit=rc, session_calls=len(seat.gh_calls(out)))
    bench.dump(out / 'meta.json', meta)
    bench.dump(out / 'state-after.json', final_state(repo, origin))
    checks, facts = score(out)
    spend = live.spend(out, args.provider, ['run'])
    bench.dump(out / 'spend.json', spend)
    print(json.dumps({'checks': checks, 'facts': facts, 'spend': spend}, ensure_ascii=False, indent=1))
    return 2 if facts['blocked'] else 0 if all(checks.values()) else 1


if __name__ == '__main__':
    raise SystemExit(main())
