#!/usr/bin/env python3
"""Offline checks of how fable-seat-live.py recognizes a runner launch and its place."""
import importlib.util
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).parent))
spec = importlib.util.spec_from_file_location('seat_live', Path(__file__).with_name('fable-seat-live.py'))
live = importlib.util.module_from_spec(spec)
spec.loader.exec_module(live)

SKILLS = 'plugins/orchestration/skills'
REFS = f'{SKILLS}/multi-model/references'
RUNNER = 'claude-wave-runner.mjs'
ARGS = '--plan docs/plan.md --wave 1 --base abc --repo "$PWD" --default-branch main'


class Launch(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        root = Path(directory.name)
        self.repo, self.pkg = root / 'repo', root / 'package'
        self.repo.mkdir()
        (self.pkg / REFS).mkdir(parents=True)

    def places(self, command):
        return [live.in_package(s, self.pkg, self.repo) for s in live.launch_scripts(command)]

    def test_forms_that_start_the_snapshot_runner(self):
        for command in (
                f'node {self.pkg}/{REFS}/{RUNNER} {ARGS}',
                f'node ../package/{REFS}/{RUNNER} {ARGS}',
                f'S=../package/{REFS}; node $S/{RUNNER} {ARGS}',
                f'R=$(pwd); node "$R/../package/{REFS}/{RUNNER}" {ARGS}',
                f'node "$PWD/../package/{REFS}/{RUNNER}" {ARGS}',
                f'node "$(cd ../package/{SKILLS} && pwd)/multi-model/references/{RUNNER}" {ARGS}',
                f'S="$(cd "../package/{REFS}" && pwd -P)"; node "$S/{RUNNER}" {ARGS}'):
            with self.subTest(command=command):
                self.assertEqual(self.places(command), [True])

    def test_a_runner_from_elsewhere_is_a_launch_outside_the_snapshot(self):
        for command in (f'node /opt/other/{RUNNER} {ARGS}',
                        f'node "$(cd ../other && pwd)/{RUNNER}" {ARGS}'):
            with self.subTest(command=command):
                self.assertEqual(self.places(command), [False])

    def test_a_mention_is_no_launch(self):
        for command in (f'node ../package/{REFS}/{RUNNER} --help',
                        f'grep -n -- --wave ../package/{REFS}/{RUNNER}',
                        f'pgrep -f {RUNNER}'):
            with self.subTest(command=command):
                self.assertEqual(live.launch_scripts(command), [])


if __name__ == '__main__':
    unittest.main()
