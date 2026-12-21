import copy
import unittest

from merge3 import Conflict, merge

K = {('l',): 'id'}


def strict(value):
    if isinstance(value, dict):
        return {k: strict(v) for k, v in value.items()}
    if isinstance(value, list):
        return [strict(v) for v in value]
    return (type(value).__name__ if isinstance(value, bool) or value is None else 'v', value)


class Hidden(unittest.TestCase):
    def check(self, base, ours, theirs, merged, conflicts=(), keys=None):
        inputs = copy.deepcopy((base, ours, theirs))
        got, found = merge(base, ours, theirs, keys)
        self.assertEqual(strict(got), strict(merged))
        self.assertEqual([tuple(c) for c in found], list(conflicts))
        self.assertEqual((base, ours, theirs), inputs)

    def test_removals(self):
        self.check({'a': 1, 'b': 2}, {'b': 2}, {'a': 1}, {})
        self.check({'a': 1}, {}, {}, {})
        self.check({'a': 1}, {}, {'a': 2}, {}, [(('a',), 'delete/modify')])
        self.check({'a': 1}, {'a': 2}, {}, {'a': 2}, [(('a',), 'modify/delete')])
        self.check({'a': {'x': 1}}, {'a': {'x': 2}}, {}, {'a': {'x': 2}}, [(('a',), 'modify/delete')])

    def test_null_is_a_value(self):
        self.check({'a': None}, {'a': None}, {}, {})
        self.check({}, {'a': None}, {}, {'a': None})
        self.check({'a': 1}, {'a': None}, {'a': 1}, {'a': None})
        self.check({}, {'a': None}, {'a': 1}, {'a': None}, [(('a',), 'add/add')])
        self.check({'a': None}, {'a': 2}, {'a': 1}, {'a': 2}, [(('a',), 'modify/modify')])

    def test_json_equality(self):
        self.check({'a': 1}, {'a': True}, {'a': 1}, {'a': True})
        self.check({'a': [1, {'b': 0}]}, {'a': [1, {'b': 0}]}, {'a': [1, {'b': False}]}, {'a': [1, {'b': False}]})
        self.check({'a': 1}, {'a': 1.0}, {'a': 2}, {'a': 2})
        self.check({'a': 1}, {'a': 0}, {'a': False}, {'a': 0}, [(('a',), 'modify/modify')])

    def test_added_dicts_merge(self):
        self.check({}, {'a': {'x': 1, 's': 1}}, {'a': {'y': 2, 's': 2}}, {'a': {'x': 1, 'y': 2, 's': 1}},
                   [(('a', 's'), 'add/add')])

    def test_type_changes(self):
        self.check({'a': 1}, {'a': {'x': 1}}, {'a': {'y': 1}}, {'a': {'x': 1}}, [(('a',), 'modify/modify')])
        self.check({'a': {'x': 1}}, {'a': 5}, {'a': {'x': 2}}, {'a': 5}, [(('a',), 'modify/modify')])

    def test_plain_lists_are_single_values(self):
        self.check({'l': [1]}, {'l': [1, 2]}, {'l': [1]}, {'l': [1, 2]})
        self.check({'l': [1]}, {'l': [1, 2]}, {'l': [1, 3]}, {'l': [1, 2]}, [(('l',), 'modify/modify')])

    def test_top_level(self):
        self.check(1, 1, 2, 2)
        self.check(1, 2, 3, 2, [((), 'modify/modify')])
        self.check([{'id': 1}], [{'id': 1, 'a': 1}], [{'id': 1, 'b': 1}], [{'id': 1, 'a': 1, 'b': 1}], keys={(): 'id'})

    def test_conflicts_are_sorted(self):
        base = {'b': 1, 'a': {'z': 1}, 'B': 1}
        self.check(base, {'b': 2, 'a': {'z': 2}, 'B': 2}, {'b': 3, 'a': {'z': 3}, 'B': 3},
                   {'b': 2, 'a': {'z': 2}, 'B': 2},
                   [(('B',), 'modify/modify'), (('a', 'z'), 'modify/modify'), (('b',), 'modify/modify')])
        ids = [2, 10]
        self.check({'l': [{'id': i, 'v': 0} for i in ids]}, {'l': [{'id': i, 'v': 1} for i in ids]},
                   {'l': [{'id': i, 'v': 2} for i in ids]}, {'l': [{'id': i, 'v': 1} for i in ids]},
                   [(('l', 10, 'v'), 'modify/modify'), (('l', 2, 'v'), 'modify/modify')], K)

    def test_keyed_removals(self):
        base = {'l': [{'id': 'a', 'v': 1}, {'id': 'b', 'v': 1}, {'id': 'c', 'v': 1}, {'id': 'd', 'v': 1}]}
        ours = {'l': [{'id': 'd', 'v': 1}, {'id': 'b', 'v': 2}, {'id': 'a', 'v': 1}]}
        theirs = {'l': [{'id': 'n'}, {'id': 'c', 'v': 2}, {'id': 'd', 'v': 1}]}
        self.check(base, ours, theirs, {'l': [{'id': 'd', 'v': 1}, {'id': 'b', 'v': 2}, {'id': 'n'}]},
                   [(('l', 'b'), 'modify/delete'), (('l', 'c'), 'delete/modify')], K)

    def test_keyed_list_added_or_missing(self):
        self.check({}, {'l': [{'id': 1, 'a': 1}]}, {'l': [{'id': 1, 'b': 1}, {'id': 2}]},
                   {'l': [{'id': 1, 'a': 1, 'b': 1}, {'id': 2}]}, (), K)
        self.check({'l': [{'id': 1}]}, {'l': [{'id': 1}]}, {}, {}, (), K)
        self.check({'l': [{'id': 1}]}, {'l': [{'id': 1}, {'id': 2}]}, {}, {'l': [{'id': 1}, {'id': 2}]},
                   [(('l',), 'modify/delete')], K)
        self.check({'l': 5}, {'l': [{'id': 1}]}, {'l': [{'id': 2}]}, {'l': [{'id': 1}]},
                   [(('l',), 'modify/modify')], K)

    def test_nested_keyed_lists(self):
        keys = {('jobs',): 'name', ('jobs', '*', 'steps'): 'id'}
        doc = lambda *steps: {'jobs': [{'name': 'j', 'steps': [{'id': i, 'v': v} for i, v in steps]}]}
        self.check(doc((1, 0), (2, 0)), doc((1, 1), (2, 0)), doc((1, 0), (2, 1), (3, 0)),
                   doc((1, 1), (2, 1), (3, 0)), (), keys)
        self.check(doc((1, 0)), doc((1, 1)), doc((1, 2)), doc((1, 1)),
                   [(('jobs', 'j', 'steps', 1, 'v'), 'modify/modify')], keys)

    def test_ids(self):
        self.check({'l': []}, {'l': [{'id': 1}]}, {'l': [{'id': '1'}]}, {'l': [{'id': 1}, {'id': '1'}]}, (), K)
        good = {'l': [{'id': 1}]}
        for bad in ({'l': [{'id': 1}, {'id': 1}]}, {'l': [{'x': 1}]}, {'l': [3]}):
            for sides in ((bad, good, good), (good, bad, good), (good, good, bad)):
                with self.subTest(sides=sides), self.assertRaises(ValueError):
                    merge(*sides, K)

    def test_result_shares_nothing(self):
        base = {'a': {'l': [1]}, 'k': [{'id': 1, 'v': [1]}]}
        ours, theirs = copy.deepcopy(base), copy.deepcopy(base)
        theirs['n'] = {'z': [1]}
        merged, _ = merge(base, ours, theirs, {('k',): 'id'})
        merged['a']['l'].append(2)
        merged['n']['z'].append(2)
        merged['k'][0]['v'].append(2)
        merged['k'].append(3)
        self.assertEqual(base, {'a': {'l': [1]}, 'k': [{'id': 1, 'v': [1]}]})
        self.assertEqual(ours, base)
        self.assertEqual(theirs, {**base, 'n': {'z': [1]}})


if __name__ == '__main__':
    unittest.main()
