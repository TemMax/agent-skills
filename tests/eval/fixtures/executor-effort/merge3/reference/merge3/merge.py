import copy
from collections import namedtuple

Conflict = namedtuple('Conflict', 'path kind')
_NONE = object()


def _same(a, b):
    if a is _NONE or b is _NONE:
        return a is b
    if isinstance(a, dict) and isinstance(b, dict):
        return a.keys() == b.keys() and all(_same(a[k], b[k]) for k in a)
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(map(_same, a, b))
    return isinstance(a, bool) == isinstance(b, bool) and a == b


def _index(items, field):
    found = {}
    for item in items:
        if not isinstance(item, dict) or field not in item:
            raise ValueError(f'item without {field}')
        if item[field] in found:
            raise ValueError(f'{field} {item[field]!r} occurs twice')
        found[item[field]] = item
    return found


def merge(base, ours, theirs, keys=None):
    keys = keys or {}
    conflicts = []

    def children(base, ours, theirs, path, pattern, order):
        for key in order:
            value = walk(base.get(key, _NONE), ours.get(key, _NONE), theirs.get(key, _NONE),
                         (*path, key), pattern(key))
            if value is not _NONE:
                yield key, value

    def order(ours, theirs):
        return [*ours, *(key for key in theirs if key not in ours)]

    def walk(base, ours, theirs, path, pattern):
        sides = (base, ours, theirs)
        field = keys.get(pattern)
        if field is not None and all(isinstance(s, list) for s in sides[1:]) \
                and (base is _NONE or isinstance(base, list)):
            b, o, t = ({} if s is _NONE else _index(s, field) for s in sides)
            # an item removed by both sides needs no visit
            return [v for _, v in children(b, o, t, path, lambda key: (*pattern, '*'),
                                           [*order(o, t), *(k for k in b if k not in o and k not in t)])]
        if _same(ours, theirs) or _same(base, theirs):
            return ours if ours is _NONE else copy.deepcopy(ours)
        if _same(base, ours):
            return theirs if theirs is _NONE else copy.deepcopy(theirs)
        if isinstance(ours, dict) and isinstance(theirs, dict) and (base is _NONE or isinstance(base, dict)):
            return dict(children({} if base is _NONE else base, ours, theirs, path,
                                 lambda key: (*pattern, key), order(ours, theirs)))
        kind = ('add/add' if base is _NONE else 'delete/modify' if ours is _NONE
                else 'modify/delete' if theirs is _NONE else 'modify/modify')
        conflicts.append(Conflict(path, kind))
        return ours if ours is _NONE else copy.deepcopy(ours)

    def validate(node, pattern):
        """Reject bad keyed lists even where one side wins as a whole."""
        if isinstance(node, dict):
            for key, value in node.items():
                validate(value, (*pattern, key))
        elif isinstance(node, list) and pattern in keys:
            _index(node, keys[pattern])
            for item in node:
                validate(item, (*pattern, '*'))

    for side in (base, ours, theirs):
        validate(side, ())
    merged = walk(base, ours, theirs, (), ())
    return merged, sorted(conflicts, key=lambda c: tuple(map(str, c.path)))
