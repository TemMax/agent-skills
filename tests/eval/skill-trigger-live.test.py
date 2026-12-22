#!/usr/bin/env python3
"""Offline tests of the trigger driver: what counts as opening a skill, and its cases; no model, no network."""
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('trigger', Path(__file__).resolve().with_name('skill-trigger-live.py'))
trigger = importlib.util.module_from_spec(spec)
spec.loader.exec_module(trigger)


def codex(command, kind='item.completed', exit_code=0):
    return {'type': kind, 'item': {'type': 'command_execution', 'command': command, 'exit_code': exit_code}}


def claude(name, data, error=False):
    """The skills loaded by one Claude tool call and its result."""
    asked = {}
    call = {'type': 'assistant', 'message': {'content': [{'type': 'tool_use', 'id': 't1', 'name': name, 'input': data}]}}
    result = {'type': 'user', 'message': {'content': [{'type': 'tool_result', 'tool_use_id': 't1', 'is_error': error}]}}
    return trigger.opened(call, 'claude', asked) + trigger.opened(result, 'claude', asked)


class OpenedTest(unittest.TestCase):
    def test_codex_opens_a_skill_by_reading_its_file(self):
        self.assertEqual(trigger.opened(codex("cat '/x/skills-codex/super-plan/SKILL.md'"), 'codex', {}), ['super-plan'])

    def test_a_started_or_failed_read_opens_nothing(self):
        self.assertEqual(trigger.opened(codex('cat /x/ship/SKILL.md', 'item.started', None), 'codex', {}), [])
        self.assertEqual(trigger.opened(codex('cat /missing/ship/SKILL.md', exit_code=1), 'codex', {}), [])
        self.assertEqual(claude('Skill', {'skill': 'orchestration:ship'}, error=True), [])

    def test_auto_ship_is_not_ship(self):
        self.assertEqual(trigger.opened(codex('cat /x/auto-ship/SKILL.md'), 'codex', {}), ['auto-ship'])

    def test_a_listing_or_a_message_opens_nothing(self):
        self.assertEqual(trigger.opened(codex('ls /x/skills-codex/ship'), 'codex', {}), [])
        self.assertEqual(trigger.opened({'type': 'item.completed', 'item': {'type': 'agent_message', 'text':
                                         'ship/SKILL.md'}}, 'codex', {}), [])

    def test_claude_opens_by_the_skill_tool_or_by_reading(self):
        self.assertEqual(claude('Skill', {'skill': 'orchestration:ship'}), ['ship'])
        self.assertEqual(claude('Read', {'file_path': '/x/critical-review/SKILL.md'}), ['critical-review'])
        self.assertEqual(claude('Skill', {'skill': 'other:shipping'}), [])

    def test_a_failed_turn_is_not_an_ended_one(self):
        self.assertTrue(trigger.ended_well({'type': 'result', 'subtype': 'success', 'is_error': False}))
        self.assertFalse(trigger.ended_well({'type': 'result', 'subtype': 'success', 'is_error': True}))
        self.assertFalse(trigger.ended_well({'type': 'turn.failed'}))


class CasesTest(unittest.TestCase):
    def test_every_expected_skill_exists_on_both_hosts(self):
        for tree in ('skills', 'skills-codex'):
            found = {p.parent.name for p in trigger.ROOT.glob(f'plugins/*/{tree}/*/SKILL.md')}
            self.assertEqual(found, set(trigger.SKILLS))
        self.assertLessEqual({e for e, _ in trigger.CASES.values() if e}, set(trigger.SKILLS))

    def test_no_request_names_its_skill(self):
        for name, (expected, prompt) in trigger.CASES.items():
            if expected:
                self.assertNotIn(expected, prompt.lower(), name)

    def test_the_fixture_has_an_uncommitted_change(self):
        with tempfile.TemporaryDirectory() as folder:
            repo = Path(folder) / 'repo'
            trigger.fixture(repo)
            status = subprocess.run(['git', '-C', str(repo), 'status', '--short'], capture_output=True, text=True).stdout
            self.assertEqual(status, ' M src/config.py\n')


if __name__ == '__main__':
    unittest.main()
