import threading
import time
import unittest

from cache import Cache


class Clock:
    now = 0

    def __call__(self):
        return self.now


def spawn(fn):
    box = {}

    def body():
        try:
            box['value'] = fn()
        except BaseException as error:
            box['error'] = error

    thread = threading.Thread(target=body, daemon=True)
    thread.start()
    box['thread'] = thread
    return box


class Hidden(unittest.TestCase):
    def setUp(self):
        self.clock = Clock()
        self.cache = Cache(4, 10, clock=self.clock)

    def test_weights_and_replacement(self):
        c = self.cache
        self.assertTrue(c.put('a', 1, weight=3))
        self.assertTrue(c.put('a', 2, weight=1))
        self.assertTrue(c.put('b', 3, weight=3))
        self.assertEqual((c.get('a'), c.get('b')), (2, 3))
        self.assertEqual(c.stats()['evictions'], 0)
        with self.assertRaises(ValueError):
            c.put('z', 1, weight=0)

    def test_too_heavy_removes_the_old_entry(self):
        c = self.cache
        c.put('a', 1)
        c.put('b', 1)
        self.assertFalse(c.put('a', 2, weight=5))
        self.assertEqual(c.get('a', 'gone'), 'gone')
        self.assertEqual(c.get('b'), 1)
        self.assertEqual(c.stats()['evictions'], 0)

    def test_expired_entries_make_room_first(self):
        c = self.cache
        c.put('old', 1, weight=2, ttl=100)
        c.put('short', 1, weight=2, ttl=1)
        self.clock.now = 1
        c.put('new', 1, weight=2)
        self.assertEqual(c.get('old'), 1)
        self.assertEqual(c.stats()['evictions'], 0)

    def test_hit_does_not_extend_life_and_none_is_a_value(self):
        c = self.cache
        c.put('n', None)
        self.clock.now = 9
        self.assertIsNone(c.get('n', 'default'))
        self.clock.now = 10
        self.assertEqual(c.get('n', 'default'), 'default')
        calls = []
        c.get_or_load('m', lambda: calls.append(1))
        c.get_or_load('m', lambda: calls.append(1))
        self.assertEqual(len(calls), 1)

    def test_weight_counts_live_entries_only(self):
        self.cache.put('a', 1, weight=2, ttl=1)
        self.cache.put('b', 1)
        self.clock.now = 5
        self.assertEqual(self.cache.stats()['weight'], 1)

    def test_single_flight_and_counting(self):
        gate, calls = threading.Event(), []

        def load():
            calls.append(1)
            gate.wait(5)
            return 'v'

        runs = [spawn(lambda: self.cache.get_or_load('k', load)) for _ in range(5)]
        time.sleep(0.2)
        gate.set()
        for r in runs:
            r['thread'].join(5)
        self.assertEqual([r.get('value') for r in runs], ['v'] * 5)
        self.assertEqual(len(calls), 1)
        self.assertEqual(self.cache.stats()['misses'], 5)
        self.assertEqual(self.cache.stats()['hits'], 0)

    def test_loader_error_reaches_every_waiter_and_is_not_kept(self):
        gate, boom = threading.Event(), RuntimeError('boom')

        def load():
            gate.wait(5)
            raise boom

        runs = [spawn(lambda: self.cache.get_or_load('k', load)) for _ in range(3)]
        time.sleep(0.2)
        gate.set()
        for r in runs:
            r['thread'].join(5)
            self.assertIs(r.get('error'), boom)
        self.assertEqual(self.cache.get_or_load('k', lambda: 7), 7)

    def test_loader_uses_the_cache_and_keys_load_in_parallel(self):
        r = spawn(lambda: self.cache.get_or_load('a', lambda: self.cache.get_or_load('b', lambda: 1) + 1))
        r['thread'].join(3)
        self.assertEqual(r.get('value'), 2)
        barrier = threading.Barrier(2, timeout=3)
        runs = [spawn(lambda k=k: self.cache.get_or_load(k, lambda: barrier.wait() >= 0)) for k in 'xy']
        for r in runs:
            r['thread'].join(5)
            self.assertIs(r.get('value'), True)

    def test_invalidate_during_a_load(self):
        c, gate, started = self.cache, threading.Event(), threading.Event()

        def slow():
            started.set()
            gate.wait(5)
            return 'stale'

        first = spawn(lambda: c.get_or_load('k', slow))
        started.wait(5)
        c.invalidate('k')
        second = spawn(lambda: c.get_or_load('k', lambda: 'fresh'))
        second['thread'].join(3)
        self.assertEqual(second.get('value'), 'fresh')
        gate.set()
        first['thread'].join(5)
        self.assertEqual(first.get('value'), 'stale')
        self.assertEqual(c.get('k'), 'fresh')


if __name__ == '__main__':
    unittest.main()
