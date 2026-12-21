import json
import unittest

from rebuild import Builder, CycleError, Rule


class Hidden(unittest.TestCase):
    def setUp(self):
        self.files, self.state, self.rules = {}, {}, {}
        self.ran, self.reads = [], []

    def rule(self, name, fn, version='1'):
        def run(need):
            self.ran.append(name)
            return fn(need)
        self.rules[name] = Rule(version, run)

    def read(self, name):
        self.reads.append(name)
        return self.files[name]

    def build(self, *targets):
        self.ran.clear()
        self.reads.clear()
        self.state = json.loads(json.dumps(self.state))
        self.builder = Builder(self.rules, self.read, self.state)
        return self.builder.build(targets)

    def test_binary_output_survives_the_state(self):
        self.files['s'] = bytes(range(256))
        self.rule('t', lambda need: need('s')[::-1])
        self.build('t')
        self.state = json.loads(json.dumps(self.state))
        self.assertEqual(Builder(self.rules, self.read, self.state).output('t'), bytes(range(256))[::-1])
        with self.assertRaises(KeyError):
            self.builder.output('nope')

    def test_version(self):
        self.files['s'] = b'1'
        self.rule('t', lambda need: need('s'))
        self.build('t')
        self.rule('t', lambda need: need('s'), version='2')
        self.assertEqual(self.build('t'), {'t': 'built'})
        self.assertEqual(self.build('t'), {'t': 'cached'})

    def test_once_per_build(self):
        self.files['s'] = b'1'
        self.rule('base', lambda need: need('s') + need('s'))
        self.rule('l', lambda need: need('base') + need('s'))
        self.rule('r', lambda need: need('base') + need('s'))
        self.rule('top', lambda need: need('l') + need('r'))
        self.build('top', 'l', 'top')
        self.assertEqual(sorted(self.ran), ['base', 'l', 'r', 'top'])
        self.assertEqual(self.reads, ['s'])
        self.build('top', 'l')
        self.assertEqual((self.ran, self.reads), ([], ['s']))

    def test_dynamic_inputs(self):
        self.files.update({'mode': b'x', 'x': b'1', 'y': b'2'})
        self.rule('gx', lambda need: need('x'))
        self.rule('gy', lambda need: need('y'))
        self.rule('t', lambda need: need('g' + need('mode').decode()))
        self.assertEqual(self.build('t'), {'t': 'built', 'gx': 'built'})
        self.files['y'] = b'3'
        self.assertEqual(self.build('t'), {'t': 'cached', 'gx': 'cached'})
        self.files.update({'mode': b'y', 'x': b'9'})
        self.assertEqual(self.build('t'), {'t': 'built', 'gy': 'built'})
        self.assertNotIn('x', self.reads)
        self.files['x'] = b'10'
        self.assertEqual(self.build('t'), {'t': 'cached', 'gy': 'cached'})

    def test_stale_input_that_would_now_fail_is_not_touched(self):
        self.files.update({'mode': b'x', 'x': b'1', 'y': b'2'})
        self.rule('gx', lambda need: need('x'))
        self.rule('t', lambda need: need('gx') if need('mode') == b'x' else need('y'))
        self.build('t')
        self.files['mode'] = b'y'
        del self.files['x']
        self.assertEqual(self.build('t'), {'t': 'built'})

    def test_failures(self):
        self.files.update({'s': b'1', 'ok': b'k'})
        boom = RuntimeError('boom')

        def bad(need):
            if need('s') == b'2':
                raise boom
            return need('s')

        self.rule('bad', bad)
        self.rule('user', lambda need: need('bad'))
        self.rule('top', lambda need: need('user'))
        self.rule('good', lambda need: need('ok'))
        self.build('top', 'good')
        self.files['s'] = b'2'
        self.assertEqual(self.build('top', 'good'),
                         {'top': 'skipped', 'user': 'skipped', 'bad': 'failed', 'good': 'cached'})
        self.assertEqual(self.builder.errors, {'bad': boom})
        for name in ('bad', 'user', 'top'):
            with self.assertRaises(KeyError):
                self.builder.output(name)
        self.files['s'] = b'1'
        self.assertEqual(self.build('top'), {'top': 'built', 'user': 'built', 'bad': 'built'})
        self.assertEqual(self.builder.errors, {})

    def test_catching_does_not_hide_a_failed_input(self):
        def bad(need):
            raise ValueError

        def careful(need):
            try:
                return need('bad')
            except Exception:
                return b'fallback'

        self.rule('bad', bad)
        self.rule('t', careful)
        self.assertEqual(self.build('t'), {'t': 'skipped', 'bad': 'failed'})
        self.assertEqual(self.build('t'), {'t': 'skipped', 'bad': 'failed'})

    def test_missing_source(self):
        self.files['opt'] = b'1'

        def tolerant(need):
            try:
                return need('opt')
            except KeyError:
                return b'none'

        self.rule('strict', lambda need: need('opt'))
        self.assertEqual(self.build('strict'), {'strict': 'built'})
        del self.files['opt']
        self.assertEqual(self.build('strict'), {'strict': 'failed'})
        self.assertIsInstance(self.builder.errors['strict'], KeyError)
        self.files['opt'] = b'1'
        self.assertEqual(self.build('strict'), {'strict': 'built'})
        self.rule('user', lambda need: need('strict'))
        del self.files['opt']
        self.assertEqual(self.build('user'), {'user': 'skipped', 'strict': 'failed'})

    def test_run_that_stops_asking_for_a_vanished_source(self):
        self.files.update({'list': b'a b', 'a': b'1', 'b': b'2'})
        self.rule('t', lambda need: b''.join(need(n) for n in need('list').decode().split()))
        self.build('t')
        del self.files['b']
        self.files['list'] = b'a'
        self.assertEqual(self.build('t'), {'t': 'built'})
        self.assertEqual(self.builder.output('t'), b'1')

    def test_rule_becomes_a_source(self):
        self.files['s'] = b'1'
        self.rule('gen', lambda need: need('s'))
        self.rule('t', lambda need: need('gen'))
        self.build('t')
        del self.rules['gen']
        self.files['gen'] = b'1'
        self.assertIn(self.build('t')['t'], ('cached', 'built'))
        self.files['gen'] = b'7'
        self.assertEqual(self.build('t'), {'t': 'built'})
        self.assertEqual(self.builder.output('t'), b'7')

    def test_cycles(self):
        self.rule('self', lambda need: need('self'))
        with self.assertRaisesRegex(CycleError, 'self -> self'):
            self.build('self')

        def swallow(need):
            try:
                return need('q')
            except Exception:
                return b''

        self.rule('p', swallow)
        self.rule('q', lambda need: need('p'))
        with self.assertRaisesRegex(CycleError, 'p -> q -> p'):
            self.build('p')

    def test_cycle_that_appears_later(self):
        self.files['link'] = b''
        self.rule('a', lambda need: need('b'))
        self.rule('b', lambda need: need('a') if need('link') else b'end')
        self.build('a')
        self.files['link'] = b'1'
        with self.assertRaisesRegex(CycleError, 'a -> b -> a|b -> a -> b'):
            self.build('a')
        self.files['link'] = b''
        self.assertEqual(set(self.build('a')), {'a', 'b'})
        self.assertEqual(self.builder.output('a'), b'end')

    def test_same_output_after_a_failure(self):
        self.files['s'] = b'1'

        def sometimes(need):
            if need('s') == b'2':
                raise ValueError
            return b'const'

        self.rule('gen', sometimes)
        self.rule('t', lambda need: need('gen'))
        self.build('t')
        self.files['s'] = b'2'
        self.build('gen')
        self.files['s'] = b'3'
        self.assertEqual(self.build('t'), {'t': 'cached', 'gen': 'built'})


if __name__ == '__main__':
    unittest.main()
