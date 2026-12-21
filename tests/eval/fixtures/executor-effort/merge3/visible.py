import unittest

from merge3 import Conflict, merge


class MergeTest(unittest.TestCase):
    def test_one_sided_changes(self):
        base = {'a': 1, 'b': {'c': 2, 'd': 3}, 'e': 4}
        self.assertEqual(merge(base, {'a': 9, 'b': {'c': 2, 'd': 3}, 'e': 4}, {'a': 1, 'b': {'c': 2, 'd': 7}}),
                         ({'a': 9, 'b': {'c': 2, 'd': 7}}, []))

    def test_conflict(self):
        self.assertEqual(merge({'a': {'x': 1}}, {'a': {'x': 2}}, {'a': {'x': 3}}),
                         ({'a': {'x': 2}}, [Conflict(('a', 'x'), 'modify/modify')]))

    def test_keyed_list(self):
        base = {'jobs': [{'name': 'a', 'n': 1}, {'name': 'b', 'n': 1}]}
        ours = {'jobs': [{'name': 'b', 'n': 1}, {'name': 'a', 'n': 2}]}
        theirs = {'jobs': [{'name': 'c'}, {'name': 'a', 'n': 1}, {'name': 'b', 'n': 5}]}
        self.assertEqual(merge(base, ours, theirs, {('jobs',): 'name'}),
                         ({'jobs': [{'name': 'b', 'n': 5}, {'name': 'a', 'n': 2}, {'name': 'c'}]}, []))


if __name__ == '__main__':
    unittest.main()
