Implement `load(name, sources, env)` in `layers/config.py`: the final configuration dict of source `name`. `sources` maps a source name to its raw dict, `env` maps variable names to strings. Every failure raises `ConfigError` (already defined).

Inheritance: a source may have a top-level key `extends`, one name or a list of names. Parents are merged in list order, later ones win, and the source itself wins over all of them. Parents extend recursively. Each parent is first resolved completely, and the values it inherited count as its own. The same ancestor reached by two paths is fine; a cycle is an error whose message contains the chain, for example `a -> b -> a`. An unknown name is an error whose message contains it. `extends` never appears in the result.

Merging, at every depth:
- two dicts merge key by key; anything else is replaced;
- a key ending in `+` (`"plugins+"`) must hold a list and appends it to the value the key without the `+` has at that point: the inherited one, or the one given by the same dict's plain key. No value yet means an empty list; a value that is not a list, or a `+` key that does not hold a list, is an error;
- a `None` value removes the key; no `None` and no `+` key is left in the result, also inside a dict that had nothing to merge with. A `None` inside a list stays.

Interpolation happens after merging, in every string value, also inside lists; keys are not interpolated:
- `${NAME}` is the environment variable; an unset one is an error. `${NAME:-text}` gives `text` when the variable is unset; a variable set to the empty string is set. `text` runs to the next `}` and is literal;
- `${ref:a.b.0}` is another value of the merged configuration, itself fully interpolated: dict keys and list indexes separated by dots. A string that consists of exactly one `${ref:...}` becomes a copy of the referenced value with its type; inside a longer string the value is inserted with `str()`, and a dict or list there is an error. An unknown path and a reference cycle are errors;
- `$${` is a literal `${`. Interpolated text is not interpolated again.

Errors about a value contain its dotted path in the merged configuration (`db.url`, `hosts.1`; for a bad append the path without the `+`). `load` never changes `sources`, and the result shares no dict or list with `sources` or between two of its own places.
