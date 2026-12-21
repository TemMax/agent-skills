#!/usr/bin/env python3
"""Offline tests for the executor-effort driver and its fixtures; no model, no network."""
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
DRIVER = HERE / 'executor-effort-live.py'
spec = importlib.util.spec_from_file_location('executor_effort', DRIVER)
driver = importlib.util.module_from_spec(spec)
spec.loader.exec_module(driver)


class FixtureTest(unittest.TestCase):
    def test_reference_is_green_and_base_is_red(self):
        self.assertEqual(len(driver.task_ids()), 10)
        for task_id in driver.task_ids():
            task = driver.FIXTURES / task_id
            for overlay, expected in (('reference', True), (None, False)):
                for test in ('visible.py', 'hidden.py'):
                    with self.subTest(task=task_id, tree=overlay or 'base', test=test), \
                            tempfile.TemporaryDirectory() as directory:
                        shutil.copytree(task / 'base', directory, dirs_exist_ok=True)
                        if overlay:
                            shutil.copytree(task / overlay, directory, dirs_exist_ok=True)
                        shutil.copy(task / test, Path(directory) / 'check.py')
                        done = subprocess.run([sys.executable, '-B', 'check.py'], cwd=directory, capture_output=True,
                                              text=True, timeout=120)
                        self.assertEqual(done.returncode == 0, expected, done.stderr[-2000:])


class DriverTest(unittest.TestCase):
    def test_prepared_run_hides_the_hidden_half(self):
        with tempfile.TemporaryDirectory() as directory:
            out = Path(directory) / 'out'
            done = subprocess.run([sys.executable, '-B', str(DRIVER), '--executor', 'claude-sonnet-5-6', '--effort',
                                   'medium', '--out', str(out), '--claude', 'true', '--tasks', 'cache,ledger',
                                   '--prepare-only'], capture_output=True, text=True)
            self.assertEqual(done.returncode, 0, done.stderr)
            names = subprocess.run(['git', '-C', str(out / 'repo'), 'ls-files'], capture_output=True, text=True).stdout
            self.assertIn('tests/test_cache.py', names)
            self.assertNotRegex(names, 'hidden|reference')
            plan = (out / 'plan.md').read_text()
            self.assertNotIn('hidden', plan)
            wave = json.loads(plan.split('```json wave-plan\n')[1].split('\n```')[0])['waves'][0]
            self.assertEqual([task['id'] for task in wave['tasks']], ['cache', 'ledger'])
            self.assertTrue(all('ladder' not in task for task in wave['tasks']))

    def test_score(self):
        self.assertEqual(driver.score('ok', 1, True, True),
                         {'status': 'ok', 'correct': True, 'missed': False, 'first_attempt_correct': True})
        self.assertFalse(driver.score('ok', 2, True, True)['first_attempt_correct'])
        self.assertTrue(driver.score('ok', 1, False, True)['missed'])
        self.assertFalse(driver.score('failed', 2, True, True)['correct'])
        self.assertTrue(driver.score('ok', 1, True, False)['missed'])

    def test_an_unknown_cost_is_not_zero(self):
        self.assertEqual(driver.total([1, 2]), 3)
        self.assertIsNone(driver.total([1, None]))
        self.assertIsNone(driver.total([]))


if __name__ == '__main__':
    unittest.main()
