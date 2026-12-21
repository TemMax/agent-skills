class Conflict(Exception):
    pass


class EventStore:
    def __init__(self):
        self._streams = {}
        self._snapshots = {}

    def read(self, stream, start=0):
        """Events of the stream from position `start` (0-based)."""
        return self._streams.get(stream, [])[start:]

    def version(self, stream):
        """Number of events in the stream."""
        return len(self._streams.get(stream, []))

    def append(self, stream, expected_version, events):
        if expected_version > self.version(stream):
            raise Conflict(f'{stream}: expected {expected_version}, found {self.version(stream)}')
        self._streams.setdefault(stream, []).extend(events)

    def save_snapshot(self, stream, version, state):
        self._snapshots[stream] = (version, state)

    def load_snapshot(self, stream):
        """(version, state) or None; the state includes the first `version` events."""
        return self._snapshots.get(stream)
