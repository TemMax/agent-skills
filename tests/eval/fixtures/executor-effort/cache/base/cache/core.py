from collections import OrderedDict


class Cache:
    def __init__(self, max_entries):
        self._max = max_entries
        self._data = OrderedDict()

    def put(self, key, value):
        self._data[key] = value
        self._data.move_to_end(key)
        while len(self._data) > self._max:
            self._data.popitem(last=False)

    def get(self, key, default=None):
        if key not in self._data:
            return default
        self._data.move_to_end(key)
        return self._data[key]
