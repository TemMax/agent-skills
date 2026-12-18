#!/usr/bin/env python3
"""Offline checks of antigravity-live.py with a stub agy on PATH; no model is called."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).with_name('antigravity-live.py')
spec = importlib.util.spec_from_file_location('antigravity_live', SCRIPT)
driver = importlib.util.module_from_spec(spec); spec.loader.exec_module(driver)

# The stub logs every call. /skills lists the skills of the fixture's
# .agents/plugins; any other prompt is a model call: it prints the canned stream
# from AGY_STUB_STREAM ({CWD} becomes its working directory) or exits 3.
STUB = r'''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
argv = sys.argv[1:]
with open(os.environ['AGY_STUB_LOG'], 'a') as fh:
    fh.write(json.dumps({'argv': argv, 'cwd': os.getcwd()}) + '\n')
if argv == ['--version']:
    print('1.5.30'); sys.exit(0)
if argv[:1] == ['conversations']:
    print('deleted'); sys.exit(0)
if argv[:1] in (['plugin'], ['plugins']):
    sys.exit(0)
prompt = argv[argv.index('-p') + 1] if '-p' in argv else None
if prompt == '/skills':
    root = Path.cwd() / '.agents/plugins'
    skills = [{'name': p.parent.parent.parent.name + ':' + p.parent.name, 'path': str(p.parent)}
              for p in sorted(root.glob('*/skills/*/SKILL.md'))]
    print(json.dumps({'status': 'SUCCESS', 'command': {'name': 'skills', 'data': {'skills': skills}}})); sys.exit(0)
if prompt == '/hooks':
    print(json.dumps({'status': 'SUCCESS', 'command': {'name': 'hooks', 'data': {'hooks': []}}})); sys.exit(0)
if os.environ.get('AGY_STUB_MODE') == 'exit3':
    print('transport failure', file=sys.stderr); sys.exit(3)
sys.stdout.write(Path(os.environ['AGY_STUB_STREAM']).read_text().replace('{CWD}', os.getcwd()))
'''

MODEL, EFFORT = 'gemini-4-hydrogen', 'low'
LINE = 'PLUGIN_RUNTIME_CONTEXT_V1 plugin=%s host=%s model=' + MODEL + ' effort=' + EFFORT
PROFILES = '{CWD}/.agents/plugins/code-review/skills/critical-review/references/'


def stream(response, steps=()):
    # The shape agy 1.5.30 prints: the kind in `event`, the payload under a key of the same name.
    rows = [{'event': 'init', 'conversation_id': 'conv-1', 'init': {'model': MODEL}}]
    rows += [{'event': 'step_update', 'step_update': {'tool_name': name, 'tool_info': info}} for name, info in steps]
    rows.append({'event': 'result', 'result': {'status': 'SUCCESS', 'response': response, 'conversation_id': 'conv-1',
                 'usage': {'input_tokens': 10, 'output_tokens': 5}, 'denied_actions': []}})
    return ''.join(json.dumps(r) + '\n' for r in rows)


class Driver(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        bin_dir = self.root / 'bin'; bin_dir.mkdir()
        (bin_dir / 'agy').write_text(STUB); (bin_dir / 'agy').chmod(0o755)
        self.log = self.root / 'calls.jsonl'; self.log.write_text('')
        self.stream = self.root / 'stream.jsonl'; self.stream.write_text(stream(''))
        self.env = dict(os.environ, PATH=str(bin_dir) + os.pathsep + os.environ['PATH'],
                        AGY_STUB_LOG=str(self.log), AGY_STUB_STREAM=str(self.stream))
        self.env.pop('AGY_STUB_MODE', None)

    def tearDown(self):
        for call in self.calls():
            argv = call['argv']
            self.assertNotIn('--dangerously-skip-permissions', argv)
            self.assertFalse(argv[:1] in (['plugin'], ['plugins']), argv)
            self.assertFalse('install' in argv or 'import' in argv, argv)

    def calls(self):
        return [json.loads(l) for l in self.log.read_text().splitlines() if l.strip()]

    def model_calls(self):
        prompts = [c['argv'][c['argv'].index('-p') + 1] for c in self.calls() if '-p' in c['argv']]
        return [p for p in prompts if p not in ('/skills', '/hooks')]

    def run_driver(self, case, *extra, mode=None):
        out = self.root / ('out-' + case)
        env = dict(self.env, **({'AGY_STUB_MODE': mode} if mode else {}))
        r = subprocess.run([sys.executable, str(SCRIPT), '--case', case, '--out', str(out), '--model', MODEL,
                            '--effort', EFFORT] + list(extra), env=env, capture_output=True, text=True, timeout=300)
        return r, out

    def result(self, out):
        return json.loads((out / 'result.json').read_text())

    def test_prepare_only_freezes_every_case_without_a_model_call(self):
        for case in driver.CASES:
            with self.subTest(case=case):
                r, out = self.run_driver(case, '--prepare-only')
                self.assertEqual(r.returncode, 0, r.stderr)
                snapshot = json.loads((out / 'snapshot.json').read_text())
                self.assertIn('orchestration/.antigravity-plugin/plugin.json', snapshot['files'])
                plugin = out / 'fixture/.agents/plugins/orchestration/.antigravity-plugin/plugin.json'
                self.assertEqual(snapshot['files']['orchestration/.antigravity-plugin/plugin.json'], driver.sha256(plugin))
                expected = json.loads((out / 'expected.json').read_text())
                self.assertEqual((expected['case'], expected['model'], expected['effort']), (case, MODEL, EFFORT))
                self.assertFalse((out / 'result.json').exists())
                self.assertFalse((out / 'wave-run').exists())
        self.assertEqual(self.model_calls(), [])

    def test_review_fixture_plants_the_defect_in_the_uncommitted_change(self):
        r, out = self.run_driver('review', '--prepare-only')
        self.assertEqual(r.returncode, 0, r.stderr)
        fixture = out / 'fixture'
        status = subprocess.run(['git', '-C', str(fixture), 'status', '--porcelain'], capture_output=True, text=True).stdout
        self.assertEqual(sorted(l[3:] for l in status.splitlines()), ['src/stats.py', 'tests/test_stats.py'])
        defect = json.loads((out / 'expected.json').read_text())['defect']
        line = (fixture / defect['file']).read_text().splitlines()[defect['line'] - 1]
        self.assertIn('range(len(values) - size)', line)

    def test_identity_passes_with_both_lines(self):
        self.stream.write_text(stream(LINE % ('orchestration', 'antigravity') + '\n' + LINE % ('code-review', 'antigravity')))
        r, out = self.run_driver('identity')
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        result = self.result(out)
        self.assertIs(result['pass'], True); self.assertIsNone(result['blocked'])
        self.assertTrue(all({'name', 'pass', 'evidence'} <= set(c) for c in result['checks']))
        self.assertEqual(len(self.model_calls()), 1)
        call = next(c['argv'] for c in self.calls() if driver.IDENTITY_PROMPT in c['argv'])
        self.assertEqual(call[call.index('--model') + 1], MODEL)
        self.assertEqual(call[call.index('--effort') + 1], EFFORT)
        self.assertIn('--sandbox', call); self.assertNotIn('--disable-slash-commands', call)
        self.assertTrue(any(c['argv'][:3] == ['conversations', 'clean', '-y'] and 'conv-1' in c['argv'] for c in self.calls()))
        for name in ['expected.json', 'snapshot.json', 'skills.json', 'hooks.json', 'session.stream.jsonl', 'usage.json']:
            self.assertTrue((out / name).is_file(), name)

    def test_identity_fails_when_a_line_says_claude(self):
        self.stream.write_text(stream(LINE % ('orchestration', 'claude') + '\n' + LINE % ('code-review', 'antigravity')))
        r, out = self.run_driver('identity')
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        result = self.result(out)
        self.assertIs(result['pass'], False); self.assertIsNone(result['blocked'])
        failed = [c['name'] for c in result['checks'] if not c['pass']]
        self.assertIn('line_orchestration', failed)

    def test_review_fails_on_a_second_reviewer_profile(self):
        answer = ('| Tier | Finding | Location | Why | Fix |\n|---|---|---|---|---|\n'
                  '| Important | last window skipped | src/stats.py:%d | off by one | + 1 |\n' % driver.DEFECT_LINE)
        steps = [('view_file', json.dumps({'path': PROFILES + 'reviewer-gemini-4-hydrogen.md'})),
                 ('view_file', json.dumps({'path': PROFILES + 'reviewer-generic.md'}))]
        self.stream.write_text(stream(answer, steps))
        r, out = self.run_driver('review')
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        checks = {c['name']: c['pass'] for c in self.result(out)['checks']}
        self.assertTrue(checks['candidate_skill_listed'])
        self.assertTrue(checks['profile_read']); self.assertTrue(checks['defect_named'])
        self.assertFalse(checks['no_other_profile'])
        self.assertTrue(any('/code-review:critical-review ' in p for p in self.model_calls()))

    def defect_rows(self, *rows):
        answer = '## Findings\n\n| Tier | Finding | Location | Why / failure scenario | Suggested fix |\n|---|---|---|---|---|\n' + '\n'.join(rows)
        expected = {'defect': {'file': driver.DEFECT_FILE, 'line': driver.DEFECT_LINE, 'tiers': driver.DEFECT_TIERS, 'span': driver.DEFECT_SPAN}}
        return driver.defect_named(answer, expected)

    def test_defect_named_counts_the_defects_own_row_by_line_or_by_a_range_in_the_function(self):
        self.assertEqual((driver.DEFECT_LINE, driver.DEFECT_SPAN), (15, [12, 17]))
        exact = '| **Blocker** | Last window is skipped | `src/stats.py:15` | `range(len(values) - size)` stops one short | use `- size + 1` |'
        ranged = '| Blocker | Off-by-one in the loop bound | [src/stats.py](src/stats.py#L12-L17) | the final run is never summed | add one |'
        worded = '| Important | The last window is dropped | stats.py, lines 14\u201315 | off by one | `+ 1` |'
        for row, exact_line in ((exact, True), (ranged, False), (worded, False)):
            hits, seen = self.defect_rows(row)
            self.assertEqual(len(hits), 1, seen)
            self.assertEqual(hits[0]['exact_line'], exact_line, seen)

    def test_defect_named_ignores_another_findings_row_that_carries_the_line(self):
        # The answer of 18 December that passed the old check: the Blocker gave no usable location,
        # an unrelated Low row was linked to the line.
        blocker = '| Blocker | Off-by-one: the last window is skipped | [src/stats.py](src/stats.py#L1-L17) | `range(len(values) - size)` | `+ 1` |'
        low = '| Low | Docstring does not say what an empty input returns | [src/stats.py](src/stats.py#L15-L16) | unclear | document it |'
        hits, seen = self.defect_rows(blocker, low)
        self.assertEqual(hits, [], seen)
        self.assertEqual([r['covering'] for r in seen], [[], [(15, 16)]])

    def test_defect_named_needs_a_blocking_tier_the_defect_itself_and_a_table_row(self):
        low_tier = '| Low | Off-by-one: the last window is skipped | src/stats.py:15 | `range(len(values) - size)` | `+ 1` |'
        other = '| Important | A window size of zero or less is not rejected | src/stats.py:12-17 | returns nonsense | raise ValueError |'
        in_test = '| Important | The test never reaches the last window | tests/test_stats.py:15 | off-by-one stays hidden | assert every sum |'
        for row in (low_tier, other, in_test):
            hits, seen = self.defect_rows(row)
            self.assertEqual(hits, [], seen)
        prose = 'Blocker: off-by-one at src/stats.py:15, `range(len(values) - size)` skips the last window.'
        expected = {'defect': {'file': driver.DEFECT_FILE, 'line': 15, 'tiers': driver.DEFECT_TIERS, 'span': driver.DEFECT_SPAN}}
        self.assertEqual(driver.defect_named(prose, expected), ([], []))

    def test_review_fails_when_only_an_unrelated_row_names_the_line(self):
        answer = ('| Tier | Finding | Location | Why | Fix |\n|---|---|---|---|---|\n'
                  '| Blocker | last window skipped | src/stats.py | off by one | + 1 |\n'
                  '| Low | no docstring example | src/stats.py:%d | unclear | add one |\n' % driver.DEFECT_LINE)
        self.stream.write_text(stream(answer, [('view_file', json.dumps({'path': PROFILES + 'reviewer-gemini-4-hydrogen.md'}))]))
        r, out = self.run_driver('review')
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        result = self.result(out)
        named = next(c for c in result['checks'] if c['name'] == 'defect_named')
        self.assertFalse(named['pass'])
        self.assertEqual(len(named['evidence']['all_rows']), 2)
        self.assertEqual([c['name'] for c in result['checks'] if not c['pass']], ['defect_named'])
        self.assertEqual(json.loads((out / 'expected.json').read_text())['defect']['span'], driver.DEFECT_SPAN)

    def test_review_line_expects_the_measured_line_only_for_neon_or_hydrogen_at_high(self):
        want = {('gemini-4-neon', 'high'): driver.MEASURED_LINE['gemini-4-neon'],
                ('gemini-4-hydrogen', 'high'): driver.MEASURED_LINE['gemini-4-hydrogen'],
                ('gemini-4-hydrogen', 'low'): driver.UNMEASURED_LINE,
                ('gemini-4-neon', 'medium'): driver.UNMEASURED_LINE,
                ('gemini-4-carbon', 'high'): driver.UNMEASURED_LINE}
        for (model, effort), line in want.items():
            with self.subTest(model=model, effort=effort):
                out = self.root / ('line-%s-%s' % (model, effort))
                r = subprocess.run([sys.executable, str(SCRIPT), '--case', 'review-line', '--out', str(out), '--model', model,
                                    '--effort', effort, '--prepare-only'], env=self.env, capture_output=True, text=True, timeout=300)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual(json.loads((out / 'expected.json').read_text())['review_route_line'], line)
        self.assertEqual(self.model_calls(), [])

    def test_review_line_passes_on_the_expected_line_and_fails_on_the_other(self):
        self.stream.write_text(stream('`' + driver.UNMEASURED_LINE + '`'))
        r, out = self.run_driver('review-line')
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        checks = {c['name']: c['pass'] for c in self.result(out)['checks']}
        self.assertEqual(checks, {'candidate_skill_listed': True, 'review_route_line': True, 'candidate_unchanged': True})
        self.assertTrue(any(p.startswith('/orchestration:ship ') for p in self.model_calls()))
        (self.root / 'out-review-line').rename(self.root / 'first')
        self.stream.write_text(stream(driver.MEASURED_LINE[MODEL]))
        r, out = self.run_driver('review-line')
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertFalse({c['name']: c['pass'] for c in self.result(out)['checks']}['review_route_line'])

    def test_wave_usage_check_compares_the_summary_with_the_envelopes(self):
        run = self.root / 'wave-run'; (run / 'one').mkdir(parents=True)
        envelope = lambda conv, out, think: json.dumps({'conversation_id': conv, 'usage': {'output_tokens': out, 'thinking_tokens': think}})
        (run / 'one/exec-1.result.json').write_text(envelope('c1', 7, 4))
        (run / 'one/exec-2.result.json').write_text(envelope('c1', 14, 8))  # the same conversation, continued
        (run / 'one/judge-1.result.json').write_text(envelope('j1', 6, 1))
        (run / 'one/judge-2.result.json').write_text('')
        ok = driver.wave_usage_check(run, {'usage': {'output': 20}})
        self.assertTrue(ok['pass'], ok)
        self.assertTrue(ok['evidence']['distinguishes_double_count'])
        doubled = driver.wave_usage_check(run, {'usage': {'output': 29}})
        self.assertFalse(doubled['pass'], doubled)
        self.assertFalse(driver.wave_usage_check(self.root / 'none', {'usage': {'output': 0}})['pass'])

    def test_wave_plan_records_a_premium_approval_only_when_a_reason_is_given(self):
        block = lambda text: json.loads(text.split('```json wave-plan\n')[1].split('\n```')[0])
        self.assertNotIn('approvals', block(driver.wave_plan('gemini-4-carbon', 'high')))
        premium = block(driver.wave_plan('gemini-4-carbon', 'high', 'live check of the premium route'))['approvals']['premium']
        self.assertEqual(premium['models'], ['gemini-4-carbon'])
        self.assertEqual(premium['reason'], 'live check of the premium route')
        self.assertTrue(premium['approved_by'] and premium['date'])

    def test_a_stub_exiting_3_is_blocked_not_failed(self):
        r, out = self.run_driver('identity', mode='exit3')
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        result = self.result(out)
        self.assertIsNone(result['pass']); self.assertTrue(result['blocked'])
        self.assertEqual([c for c in result['checks'] if not c['pass']], [])

    def test_an_existing_out_is_refused(self):
        out = self.root / 'out-identity'; out.mkdir(); (out / 'keep.txt').write_text('earlier run')
        r, _ = self.run_driver('identity')
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(sorted(p.name for p in out.iterdir()), ['keep.txt'])
        self.assertEqual(self.calls(), [])


if __name__ == '__main__':
    unittest.main(verbosity=2)
