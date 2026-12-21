import json
import unittest

from rebuild import Builder, CycleError, Rule


class BuilderTest(unittest.TestCase):
    def setUp(self):
        self.files = {'a.txt': b'a', 'b.txt': b'b'}
        self.state = {}
        self.rules = {
            'upper': Rule('1', lambda need: need('a.txt').upper()),
            'all': Rule('1', lambda need: need('upper') + need('b.txt')),
        }

    def build(self, *targets):
        self.state = json.loads(json.dumps(self.state))
        self.builder = Builder(self.rules, self.files.__getitem__, self.state)
        return self.builder.build(targets)

    def test_build_then_cached_then_changed(self):
        self.assertEqual(self.build('all'), {'all': 'built', 'upper': 'built'})
        self.assertEqual(self.builder.output('all'), b'Ab')
        self.assertEqual(self.build('all'), {'all': 'cached', 'upper': 'cached'})
        self.files['b.txt'] = b'c'
        self.assertEqual(self.build('all'), {'all': 'built', 'upper': 'cached'})

    def test_same_output_stops_the_rebuild(self):
        self.build('all')
        self.files['a.txt'] = b'A'
        self.assertEqual(self.build('all'), {'all': 'cached', 'upper': 'built'})

    def test_cycle(self):
        self.rules = {'x': Rule('1', lambda need: need('y')), 'y': Rule('1', lambda need: need('x'))}
        with self.assertRaisesRegex(CycleError, 'x -> y -> x'):
            self.build('x')


if __name__ == '__main__':
    unittest.main()
