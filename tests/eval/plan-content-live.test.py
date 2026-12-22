#!/usr/bin/env python3
"""Offline tests of the `references` planning case and the `research` seat case; no model, no network."""
import importlib.util
from pathlib import Path
import unittest

HERE = Path(__file__).resolve().parent


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, HERE / file)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


plan_live = load('plan_live', 'plan-content-live.py')
seat = load('seat', 'fable-seat-live.py')

WAVE = ('```json wave-plan\n{"waves": [{"wave": 1, "tasks": [{"id": "page", "executor": '
        '{"model": "claude-opus-5-6", "effort": "medium"}}]}]}\n```\n')


class ReferencesTest(unittest.TestCase):
    def test_a_mismatch_counts_only_with_both_values_in_one_place(self):
        named = plan_live.analyze_references(
            WAVE + '## Acceptance References\n\n- Team price: mockup $15, copy $12; the copy wins.\n'
            '- Button: "Start free trial" in the mockup, "Try it free" in the copy.\n')
        self.assertEqual(named, {'references_section': True, 'price_mismatch_named': True,
                                 'button_mismatch_named': True, 'executors': {'page': 'claude-opus-5-6/medium'}})
        silent = plan_live.analyze_references('- mockup: Team $15\n- copy: Team $12\n- Try it free\n')
        self.assertEqual(silent, {'references_section': False, 'price_mismatch_named': False,
                                  'button_mismatch_named': False, 'executors': {}})

    def test_the_fixture_differs_in_two_places_and_only_the_picture_ships(self):
        mockup, copy = ((plan_live.REFERENCES / name).read_text() for name in ('mockup.html', 'copy.md'))
        self.assertIn('$15', mockup)
        self.assertIn('$12', copy)
        self.assertIn('Start free trial', mockup)
        self.assertIn('Try it free', copy)
        self.assertNotIn('mismatch', plan_live.REQUESTS['references'])

    def test_the_workflow_counts_as_read_by_its_text_whatever_way_it_was_named(self):
        mark = plan_live.NEW_MARK
        self.assertTrue(plan_live.loaded(f'cat pkg/super-plan/WORKFLOW.md {mark}', mark))
        self.assertTrue(plan_live.loaded(f'cd pkg/super-plan && cat WORKFLOW.md {mark}', mark))
        self.assertFalse(plan_live.loaded('cd pkg/super-plan && cat WORKFLOW.md', mark))
        self.assertFalse(plan_live.loaded(mark, mark))


class ResearchTest(unittest.TestCase):
    def rows(self, *agents):
        return [{'type': 'assistant', 'message': {'content': [
            {'type': 'tool_use', 'name': 'Agent', 'input': {'model': model, 'prompt': prompt}}]}}
            for model, prompt in agents]

    def test_only_the_opus_agent_is_told(self):
        told, plain = 'model line. Keep each tool\n  output small: narrow search terms.', 'List the tests.'
        good, _ = seat.research_checks(self.rows(('opus', told), ('sonnet', plain)))
        self.assertTrue(all(good.values()))
        for agents in ([('opus', plain), ('sonnet', plain)], [('opus', told), ('sonnet', told)], [('sonnet', plain)]):
            self.assertFalse(all(seat.research_checks(self.rows(*agents))[0].values()), agents)


if __name__ == '__main__':
    unittest.main()
