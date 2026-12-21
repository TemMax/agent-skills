Implement `merge(base, ours, theirs, keys=None)` in `merge3/merge.py`: a three-way merge of JSON documents (dict with string keys, list, str, int, float, bool, None). It returns `(merged, conflicts)`.

Two values are the same when they are equal as JSON: `1` and `1.0` are the same, `True` and `1` are not, at any depth; the order of dict keys does not matter.

For every value, compared with the base:
- changed on one side only: the changed side wins, a removal included; changed to the same value on both sides, or removed on both: that value or the removal;
- a dict on all three sides, or a dict added on both sides where the base had no value, merges key by key; a missing base dict counts as empty;
- anything else that differs on both sides is a conflict, and `merged` keeps our side, which for our removal means the key is absent. A conflict is reported at the deepest place the rules above reach.

A `Conflict(path, kind)` (already defined) has the path as a tuple of dict keys and, inside a keyed list, item ids. `kind` is `"modify/modify"`, `"add/add"` (the base had no value), `"delete/modify"` (we removed it) or `"modify/delete"` (they removed it). `conflicts` is sorted by the path, its elements compared as strings.

Lists are single values, unless `keys` names them. `keys` maps a path, written as a tuple of dict keys in which `"*"` stands for any item of a keyed list, to the name of the id field: `{("jobs",): "name", ("jobs", "*", "steps"): "id"}`. Such a list, when all sides that have a value there have a list (a missing base list counts as empty; if ours or theirs is missing, the ordinary rules apply), merges by item: items with the same id are merged by the rules above, as dicts. The result has our items in our order without the ones that the merge removes, then the remaining items that only they have, in their order. An item of ours that they removed and we modified stays. An item we removed and they modified is a conflict and is absent. `ValueError` when an item of such a list is not a dict, has no id field, or an id occurs twice in one list; ids are strings or integers, and `1` and `"1"` are different ids.

The inputs are not changed, and `merged` shares no dict or list with them.
