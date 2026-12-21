from collections import namedtuple

Conflict = namedtuple('Conflict', 'path kind')


def merge(base, ours, theirs, keys=None):
    raise NotImplementedError
