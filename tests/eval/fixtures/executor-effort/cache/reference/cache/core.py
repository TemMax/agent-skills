import threading
import time
from collections import OrderedDict

_MISSING = object()


class _Load:
    def __init__(self):
        self.done = threading.Event()
        self.value = None
        self.error = None


class Cache:
    def __init__(self, max_weight, ttl, clock=time.monotonic):
        self._max, self._ttl, self._clock = max_weight, ttl, clock
        self._data = OrderedDict()  # key -> (value, weight, expires)
        self._loads = {}
        self._lock = threading.RLock()
        self._hits = self._misses = self._evictions = 0

    def _drop_expired(self):
        now = self._clock()
        for key in [k for k, e in self._data.items() if now >= e[2]]:
            del self._data[key]

    def _weight(self):
        return sum(e[1] for e in self._data.values())

    def _lookup(self, key):
        entry = self._data.get(key)
        if entry is not None and self._clock() >= entry[2]:
            del self._data[key]
            entry = None
        if entry is None:
            self._misses += 1
            return _MISSING
        self._hits += 1
        self._data.move_to_end(key)
        return entry[0]

    def put(self, key, value, weight=1, ttl=None):
        if weight < 1:
            raise ValueError('weight must be at least 1')
        with self._lock:
            self._data.pop(key, None)
            if weight > self._max:
                return False
            self._drop_expired()
            total = self._weight()
            while total + weight > self._max:
                total -= self._data.popitem(last=False)[1][1]
                self._evictions += 1
            self._data[key] = (value, weight, self._clock() + (self._ttl if ttl is None else ttl))
            return True

    def get(self, key, default=None):
        with self._lock:
            value = self._lookup(key)
            return default if value is _MISSING else value

    def invalidate(self, key):
        with self._lock:
            self._data.pop(key, None)
            self._loads.pop(key, None)

    def get_or_load(self, key, loader, weight=1):
        with self._lock:
            value = self._lookup(key)
            if value is not _MISSING:
                return value
            load = self._loads.get(key)
            owner = load is None
            if owner:
                load = self._loads[key] = _Load()
        if not owner:
            load.done.wait()
            if load.error is not None:
                raise load.error
            return load.value
        try:
            load.value = loader()
        except BaseException as error:
            load.error = error
        with self._lock:
            try:
                if self._loads.get(key) is load:
                    del self._loads[key]
                    if load.error is None:
                        self.put(key, load.value, weight)
            finally:
                load.done.set()
        if load.error is not None:
            raise load.error
        return load.value

    def stats(self):
        with self._lock:
            self._drop_expired()
            return {'hits': self._hits, 'misses': self._misses, 'evictions': self._evictions,
                    'weight': self._weight()}
