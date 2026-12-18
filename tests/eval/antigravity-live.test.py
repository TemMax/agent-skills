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
