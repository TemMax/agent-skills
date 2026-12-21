import copy
import unittest

from layers import ConfigError, load


class Hidden(unittest.TestCase):
    def one(self, raw, env=None):
        return load('x', {'x': raw}, env or {})

    def bad(self, raw, pattern, env=None):
        with self.assertRaisesRegex(ConfigError, pattern):
            self.one(raw, env)

    def test_parent_order_and_diamond(self):
        sources = {'root': {'v': 0, 'l': ['r']}, 'p': {'extends': 'root', 'v': 1, 'l+': ['p']},
                   'q': {'extends': ['root'], 'w': 2, 'l+': ['q']}, 'x': {'extends': ['p', 'q']}}
        self.assertEqual(load('x', sources, {}), {'v': 0, 'w': 2, 'l': ['r', 'q']})

    def test_self_cycle_and_unknown_parent(self):
        self.bad({'extends': 'x'}, 'x -> x')
        self.bad({'extends': ['ghost']}, 'ghost')

    def test_append_forms(self):
        self.assertEqual(self.one({'l+': [1]}), {'l': [1]})
        self.assertEqual(self.one({'l+': [2], 'l': [1]}), {'l': [1, 2]})
        self.assertEqual(self.one({'d': {'l+': [None]}}), {'d': {'l': [None]}})
        self.bad({'d': {'l': 1, 'l+': [2]}}, r'd\.l(?!\+)')
        self.bad({'d': {'l+': 2}}, r'd\.l(?!\+)')

    def test_append_after_the_child_replaces_the_list(self):
        sources = {'p': {'l': [1]}, 'x': {'extends': 'p', 'l': [5], 'l+': [6]}}
        self.assertEqual(load('x', sources, {}), {'l': [5, 6]})

    def test_none_and_plus_in_unmerged_dicts(self):
        self.assertEqual(self.one({'a': {'b': {'c': None, 'l+': [1]}}}), {'a': {'b': {'l': [1]}}})
        sources = {'p': {'a': 1}, 'x': {'extends': 'p', 'a': {'c': None, 'k': 2}}}
        self.assertEqual(load('x', sources, {}), {'a': {'k': 2}})

    def test_env_forms(self):
        raw = {'a': '${E}|${E:-d}|${U:-d}|${U:-}|$${E}|$E'}
        self.assertEqual(self.one(raw, {'E': ''}), {'a': '||d||${E}|$E'})
        self.assertEqual(self.one({'a': '${E}'}, {'E': '${U} ${ref:zz}'}), {'a': '${U} ${ref:zz}'})
        self.assertEqual(self.one({'a': '${U:-$${x}'}), {'a': '$${x'})

    def test_lists_are_interpolated_with_paths(self):
        self.assertEqual(self.one({'h': ['a', {'b': '${E}'}]}, {'E': 'v'}), {'h': ['a', {'b': 'v'}]})
        self.bad({'h': ['a', '${NOPE}']}, r'h\.1')

    def test_references(self):
        raw = {'a': {'l': [1, {'z': '${E}'}]}, 'whole': '${ref:a.l}', 'item': '${ref:a.l.1.z}',
               'text': 'n=${ref:a.l.0}', 'chain': '${ref:item}!'}
        self.assertEqual(self.one(raw, {'E': 'v'}), {'a': {'l': [1, {'z': 'v'}]}, 'whole': [1, {'z': 'v'}],
                                                     'item': 'v', 'text': 'n=1', 'chain': 'v!'})

    def test_reference_errors(self):
        self.bad({'a': '${ref:b}', 'b': 'x${ref:a}'}, 'a|b')
        self.bad({'a': '${ref:a}'}, 'a')
        self.bad({'a': {'b': '${ref:a}'}}, r'a\.b')
        self.bad({'k': {'v': '${ref:no.such}'}}, r'k\.v')
        self.bad({'l': [1], 'v': '${ref:l.1}'}, 'v')
        self.bad({'l': [1], 'v': '${ref:l.-1}'}, 'v')
        self.bad({'l': [1], 'v': 'x${ref:l}'}, 'v')

    def test_reference_into_a_sibling_of_itself(self):
        self.assertEqual(self.one({'a': {'b': '${ref:a.c}', 'c': 1}}), {'a': {'b': 1, 'c': 1}})

    def test_nothing_is_shared_or_changed(self):
        sources = {'p': {'d': {'l': [1]}, 'e': {}}, 'x': {'extends': 'p', 'd': {'l+': [2]}, 'r': '${ref:d}'}}
        before = copy.deepcopy(sources)
        first = load('x', sources, {})
        first['d']['l'].append(9)
        first['e']['k'] = 1
        self.assertEqual(first['r'], {'l': [1, 2]})
        self.assertEqual(sources, before)
        self.assertEqual(load('x', sources, {}), {'d': {'l': [1, 2]}, 'e': {}, 'r': {'l': [1, 2]}})


if __name__ == '__main__':
    unittest.main()
