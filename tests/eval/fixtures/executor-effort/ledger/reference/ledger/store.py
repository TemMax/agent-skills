import copy


class Conflict(Exception):
    pass


class EventStore:
    def __init__(self):
        self._streams = {}
        self._snapshots = {}

    def read(self, stream, start=0):
        """Events of the stream from position `start` (0-based)."""
        return copy.deepcopy(self._streams.get(stream, [])[start:])

    def version(self, stream):
        """Number of events in the stream."""
        return len(self._streams.get(stream, []))

    def append(self, stream, expected_version, events):
        self._store([(stream, expected_version, events)])

    def append_many(self, batches):
        self._store(batches)

    def _store(self, batches):
        for stream, expected, _ in batches:
            if expected != self.version(stream):
                raise Conflict(f'{stream}: expected {expected}, found {self.version(stream)}')
        for stream, _, events in batches:
            self._streams.setdefault(stream, []).extend(copy.deepcopy(list(events)))

    def save_snapshot(self, stream, version, state):
        self._snapshots[stream] = (version, copy.deepcopy(state))

    def load_snapshot(self, stream):
        """(version, state) or None; the state includes the first `version` events."""
        return copy.deepcopy(self._snapshots.get(stream))
