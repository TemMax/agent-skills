#!/usr/bin/env python3
"""Offline tests for the real-code tasks; no model, no network.

Skipped where the pinned commit is not in the local history (a shallow clone, an archive).
"""
from concurrent.futures import ThreadPoolExecutor
import importlib.util
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('executor_bugs', HERE / 'executor-bugs-live.py')
driver = importlib.util.module_from_spec(spec)
spec.loader.exec_module(driver)
PINNED = subprocess.run(['git', '-C', str(driver.lane.REPO_ROOT), 'cat-file', '-e', driver.PINNED + '^{commit}'],
                        capture_output=True).returncode == 0


def colours(task_id):
    """(visible at the base, hidden at the base, hidden with the pinned module): True is green."""
    files = driver.fixture_files([task_id])
    results = []
    for module, test in ((None, None), (None, driver.pinned), (driver.pinned, driver.pinned)):
        with tempfile.TemporaryDirectory() as directory:
            tree = dict(files)
            if module:
                tree[driver.module_file(task_id)] = module(driver.module_file(task_id))
            if test:
                tree[driver.check_file(task_id)] = test(driver.check_file(task_id))
            for name, text in tree.items():
                path = Path(directory) / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(text)
            command = ['node', '--test', *(['--test-name-pattern=' + '|'.join(
                driver.re.escape(name.replace("\\'", "'")).replace('\\ ', ' ').replace('\\-', '-')
                for name in driver.TASKS[task_id][2])] if test else []), driver.check_file(task_id)]
            results.append(subprocess.run(command, cwd=directory, capture_output=True, timeout=300,
                                          stdin=subprocess.DEVNULL).returncode == 0)
    return tuple(results)


@unittest.skipUnless(PINNED, 'the pinned commit is not in this clone')
@unittest.skipUnless(sys.platform == 'darwin', 'one hidden test needs APFS')
class BugsTest(unittest.TestCase):
    def test_visible_tests_pass_with_the_defect_and_the_dropped_ones_catch_it(self):
        ids = driver.effort.task_ids()
        self.assertEqual(len(ids), 4)
        with ThreadPoolExecutor(4) as pool:
            for task_id, found in zip(ids, pool.map(colours, ids)):
                with self.subTest(task=task_id):
                    self.assertEqual(found, (True, False, True))

    def test_the_fixture_tells_nothing_about_the_dropped_tests(self):
        for task_id in driver.effort.task_ids():
            files = driver.fixture_files([task_id])
            for name in driver.TASKS[task_id][2]:
                self.assertFalse([path for path, text in files.items() if name in text], name)
            self.assertNotIn('hidden', driver.effort.spec_text(task_id))


if __name__ == '__main__':
    unittest.main()
