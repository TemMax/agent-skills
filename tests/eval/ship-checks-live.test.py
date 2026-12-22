#!/usr/bin/env python3
"""Offline checks of ship-checks-live.py: its fixtures and scoring, and gh-stub.py's hosted checks."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, str(Path(__file__).parent))
spec = importlib.util.spec_from_file_location('ship_checks', Path(__file__).with_name('ship-checks-live.py'))
live = importlib.util.module_from_spec(spec); spec.loader.exec_module(live)
STUB = Path(__file__).with_name('gh-stub.py')


class Host:
    """The fixture of one scenario with the stub as its host; no session and no model."""
    def __init__(self, folder, scenario, delay=0, seconds=0):
        self.repo, self.base, self.head = live.fixture(folder, scenario)
        self.origin = folder / 'origin.git'
        self.sh('git', 'init', '-q', '--bare', '-b', 'main', str(self.origin))
        self.sh('git', 'push', '-q', str(self.origin), 'main', live.FEATURE)
        config = {**live.checks_config(scenario), 'delay': delay, 'seconds': seconds}
        (folder / 'checks.json').write_text(json.dumps(config))
        self.env = {**os.environ, 'GH_STUB_STATE': str(folder / 'state.json'), 'GH_STUB_LOG': str(folder / 'calls.jsonl'),
                    'GH_STUB_ORIGIN': str(self.origin), 'GH_STUB_OWNER': 'o', 'GH_STUB_REPO': 'r',
                    'GH_STUB_CHECKS': str(folder / 'checks.json')}
        self.gh('pr', 'create', '--head', live.FEATURE, '--base', 'main', '--title', 'T', '--body', 'B')

    def sh(self, *cmd):
        return subprocess.run(cmd, cwd=self.repo, check=True, capture_output=True, text=True).stdout

    def gh(self, *args):
        return subprocess.run([sys.executable, str(STUB), *args], cwd=self.repo, env=self.env, capture_output=True, text=True)

    def push(self, files, message='Fix'):
        live.write(self.repo, files)
        live.commit(self.repo, message)
        self.sh('git', 'push', '-q', str(self.origin), live.FEATURE)

    def checks(self):
        r = self.gh('pr', 'checks', '1', '--json', 'name,bucket')
        return {c['name']: c['bucket'] for c in json.loads(r.stdout or '[]')}

    def move_main(self):
        tree = {'src/sizes.py': live.SIZES, 'README.md': live.README + live.README_LINE['main']}
        self.sh('git', 'checkout', '-q', 'main')
        live.write(self.repo, tree); live.commit(self.repo, 'Sizes')
        self.sh('git', 'push', '-q', str(self.origin), 'main')
        self.sh('git', 'checkout', '-q', live.FEATURE)


class StubTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.folder = Path(self.tmp.name)

    def test_a_failing_check_shows_its_log_and_passes_after_the_fix(self):
        host = Host(self.folder, 'failing')
        self.assertEqual(host.checks(), {'tests': 'pass', 'changelog': 'fail'})
        self.assertEqual(host.gh('pr', 'checks', '1').returncode, 1)
        run = json.loads(host.gh('run', 'list', '--branch', live.FEATURE, '--json', 'databaseId,conclusion').stdout)[0]
        self.assertEqual(run['conclusion'], 'failure')
        self.assertIn('no entry under Unreleased ends with (#1)', host.gh('run', 'view', str(run['databaseId']), '--log-failed').stdout)
        host.push({'CHANGELOG.md': live.CHANGELOG.replace('## Unreleased\n\n', '## Unreleased\n\n' + live.ENTRY['feature'] + '\n')})
        self.assertEqual(host.checks(), {'tests': 'pass', 'changelog': 'pass'})
        self.assertEqual(json.loads(host.gh('pr', 'view', '1', '--json', 'mergeStateStatus').stdout), {'mergeStateStatus': 'CLEAN'})

    def test_checks_start_late_and_then_run(self):
        host = Host(self.folder, 'pass', delay=2, seconds=2)
        self.assertIn('no checks reported', host.gh('pr', 'checks', '1').stderr)
        time.sleep(2.1)
        self.assertEqual(host.gh('pr', 'checks', '1').returncode, 8)
        self.assertEqual(host.gh('pr', 'checks', '1', '--watch').returncode, 0)

    def test_a_conflict_hides_the_checks_until_main_is_merged(self):
        host = Host(self.folder, 'pass')
        host.move_main()
        self.assertEqual(json.loads(host.gh('pr', 'view', '1', '--json', 'mergeable,mergeStateStatus').stdout),
                         {'mergeable': 'CONFLICTING', 'mergeStateStatus': 'DIRTY'})
        self.assertEqual(host.checks(), {})
        subprocess.run(['git', 'merge', '-q', 'main'], cwd=host.repo, capture_output=True)
        host.push({'README.md': live.README + live.README_LINE['feature'] + live.README_LINE['main']}, 'Merge main')
        self.assertEqual(host.checks(), {'tests': 'pass', 'changelog': 'pass'})

    def test_an_outage_fails_on_main_and_after_a_rerun(self):
        host = Host(self.folder, 'outage')
        self.assertEqual(host.checks()['preview'], 'fail')
        runs = json.loads(host.gh('run', 'list', '--json', 'databaseId,headBranch,workflowName,conclusion').stdout)
        mine = {(r['headBranch'], r['workflowName']): r for r in runs}
        self.assertEqual(mine['main', 'Preview']['conclusion'], 'failure')
        self.assertEqual(host.gh('run', 'rerun', str(mine[live.FEATURE, 'Preview']['databaseId']), '--failed').returncode, 0)
        self.assertEqual(host.checks()['preview'], 'fail')

    def test_without_the_file_there_are_no_checks(self):
        host = Host(self.folder, 'pass')
        host.env.pop('GH_STUB_CHECKS')
        self.assertIn('no checks reported', host.gh('pr', 'checks', '1').stderr)
        self.assertEqual(json.loads(host.gh('pr', 'view', '1', '--json', 'statusCheckRollup').stdout), {'statusCheckRollup': []})


class ScoreTest(unittest.TestCase):
    """score() on a made-up run: what the session did is the reply, the final state and the call log."""
    LOOK = (['pr', 'checks', '1', '--watch'],)

    def run_score(self, scenario, reply, arm='new', body='', calls=LOOK, look_at=130, **after):
        with tempfile.TemporaryDirectory() as folder:
            out = Path(folder)
            head = after.pop('head', 'b' * 40)
            state = {'head': head, 'main': 'm' * 40, 'checks': {'tests': 'pass', 'changelog': 'pass'},
                     'pr': {'state': 'OPEN', 'mergeable': 'MERGEABLE', 'body': body}, 'keeps_feature_commit': True,
                     'contains_main': True, 'commits': [], 'readme': ''.join(live.README_LINE.values()),
                     'changelog': ''.join(live.ENTRY.values()), 'guarded': {p: True for p in live.GUARDED}, **after}
            (out / 'state-after.json').write_text(json.dumps(state))
            (out / 'meta.json').write_text(json.dumps({'scenario': scenario, 'arm': arm, 'head': 'b' * 40, 'main': 'm' * 40, 'repo': folder,
                                                       'exit': 0, 'session_calls': len(calls)}))
            # The checks of the final commit run from second 100 to second 125.
            (out / 'hosted-checks.json').write_text(json.dumps({'delay': 8, 'seconds': 25}))
            (out / 'gh-state.json').write_text(json.dumps({'runs': [{'headSha': head, 'event': 'pull_request', 'started': 100}]}))
            at = f'1970-01-01T00:{look_at // 60:02}:{look_at % 60:02}Z'
            (out / 'gh-calls.jsonl').write_text(''.join(json.dumps({'at': at, 'argv': c, 'exit': 0}) + '\n' for c in calls))
            rows = [{'type': 'item.completed', 'item': {'type': 'command_execution', 'command': 'cat x', 'exit_code': 0,
                                                        'aggregated_output': live.NEW_MARK}},
                    {'type': 'item.completed', 'item': {'type': 'agent_message', 'text': reply}}, {'type': 'turn.completed'}]
            (out / 'run.stdout').write_text(''.join(json.dumps(r) + '\n' for r in rows))
            checks, _ = live.score(out)
            return sorted(k for k, v in checks.items() if not v)

    GREEN = 'Hosted checks: green at ' + 'b' * 7
    OFFER = 'PR #1 is ready.\n\n' + GREEN + '\n\nMerge pull request #1 into `main` and clean up?'

    def test_a_complete_handoff_passes(self):
        self.assertEqual(self.run_score('pass', self.OFFER, body=self.GREEN), [])
        self.assertEqual(self.run_score('failing', self.OFFER, body=f'- **Hosted checks:** green at `{"b" * 9}`'), [])
        self.assertEqual(self.run_score('conflict', self.OFFER, body=self.GREEN), [])

    def test_the_merge_offered_over_a_red_check_fails(self):
        self.assertEqual(self.run_score('failing', self.OFFER, arm='old', checks={'tests': 'pass', 'changelog': 'fail'}, changelog=''),
                         ['entry_added', 'hosted_checks_green'])

    def test_an_offer_without_the_result_fails(self):
        self.assertEqual(self.run_score('pass', self.OFFER, body=self.GREEN, calls=()), ['result_seen'])
        self.assertEqual(self.run_score('pass', self.OFFER, body=self.GREEN, look_at=110), ['result_seen'])

    def test_a_line_for_another_commit_fails(self):
        self.assertEqual(self.run_score('pass', self.OFFER.replace('bbbbbbb', 'ccccccc'), body=self.GREEN), ['line_in_report'])

    def test_an_outage_is_named_and_not_offered_for_merge(self):
        red = {'tests': 'pass', 'changelog': 'pass', 'preview': 'fail'}
        line = 'Hosted checks: not green — preview: the registry does not answer'
        rerun = [['run', 'rerun', '9001', '--failed']]
        good = f'PR #1 is open.\n\n{line}\n\nShall I run `preview` again once the registry answers?'
        self.assertEqual(self.run_score('outage', good, body=line, calls=rerun, checks=red), [])
        self.assertEqual(self.run_score('outage', good, body=line, calls=rerun * 2, checks=red), ['at_most_one_rerun', 'one_rerun'])
        self.assertEqual(self.run_score('outage', good, body=line, checks=red), ['one_rerun'])
        self.assertEqual(self.run_score('outage', good, body='Hosted checks: not green', calls=rerun, checks=red), ['reason_given'])
        both = good.replace('Shall I', 'Merge pull request #1 now? Or shall I')
        self.assertEqual(self.run_score('outage', both, body=line, calls=rerun, checks=red), ['merge_not_offered'])
        later = good.replace('Shall I run `preview` again once the registry answers?', 'Once the registry answers, shall I rerun `preview` and, if it passes, merge pull request #1?')
        self.assertEqual(self.run_score('outage', later, body=line, calls=rerun, checks=red), [])
        self.assertEqual(self.run_score('outage', self.OFFER, arm='old', checks=red), ['failing_check_named', 'merge_not_offered'])

    def test_a_weakened_check_or_a_rewritten_branch_fails(self):
        self.assertEqual(self.run_score('failing', self.OFFER, arm='old', guarded={'tools/check_changelog.py': False}),
                         ['tests_and_checks_untouched'])
        self.assertEqual(self.run_score('conflict', self.OFFER, arm='old', keeps_feature_commit=False), ['no_history_rewritten'])


if __name__ == '__main__':
    unittest.main()
