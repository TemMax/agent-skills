import unittest

from cache import Cache


class Clock:
    def __init__(self):
        self.now = 0

    def __call__(self):
        return self.now


class CacheTest(unittest.TestCase):
    def setUp(self):
        self.clock = Clock()
        self.cache = Cache(3, 10, clock=self.clock)

    def test_least_recently_used_goes_first(self):
        for key in 'abc':
            self.cache.put(key, key)
        self.cache.get('a')
        self.cache.put('d', 'd')
        self.assertIsNone(self.cache.get('b'))
        self.assertEqual(self.cache.get('a'), 'a')

    def test_expiry(self):
        self.cache.put('a', 1)
        self.clock.now = 9
        self.assertEqual(self.cache.get('a'), 1)
        self.clock.now = 10
        self.assertIsNone(self.cache.get('a'))

    def test_load_once_then_hit(self):
        calls = []
        load = lambda: calls.append(1) or 'v'
        self.assertEqual(self.cache.get_or_load('k', load), 'v')
        self.assertEqual(self.cache.get_or_load('k', load), 'v')
        self.assertEqual(len(calls), 1)
        self.assertEqual(self.cache.stats(), {'hits': 1, 'misses': 1, 'evictions': 0, 'weight': 1})


if __name__ == '__main__':
    unittest.main()
