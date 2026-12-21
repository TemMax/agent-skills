Extend the formula language in `formula/`. `evaluate(text, names)` today handles numbers, names, parentheses and `+ - * /`. `names` maps names to values: numbers, strings, booleans or `None`.

Operators, from the loosest to the tightest:
1. `c ? a : b`, right-associative; the middle part is a full expression;
2. `or`; 3. `and`; 4. `not`;
5. `== != < <= > >=`, which do not chain: `1 < 2 < 3` is a syntax error;
6. `+ -`; 7. `* / %`; 8. unary `-`;
9. `**`, right-associative and tighter than a unary minus on its left: `-2 ** 2` is `-4`, `2 ** -1` is `0.5`, `2 ** 3 ** 2` is `512`.

Values:
- strings in single quotes, a quote inside is written twice: `'it''s'`; the words `true`, `false`, `null`;
- `and`, `or`, `not` and the condition of `?:` use Python truth; `and` and `or` return the deciding operand, as in Python; `not` returns a boolean. A part whose value is not needed is not evaluated, so an unknown name or a division by zero there is no error, but its syntax is still checked;
- arithmetic with a `null` operand gives `null` (also `null / 0`), and so do `< <= > >=`; `==` and `!=` compare `null` like any other value. This rule comes before the next one: `null + 'a'` is `null`;
- `+` joins two strings; any other arithmetic with a string or a boolean is an error, and so is an ordering comparison unless both sides are numbers or both are strings; booleans are not numbers here. `==` between different kinds is false, so `1 == true` is false;
- functions: `min(...)` and `max(...)` of one or more numbers, ignoring `null` arguments (all `null` gives `null`), `len(s)` of a string (`len(null)` is `null`), `coalesce(...)` of one or more arguments, which returns the first one that is not `null` and does not evaluate the ones after it. Function names are not reserved: `min` without a parenthesis is a name.

Every error is a `FormulaError` with an integer `position`, the 0-based offset in `text`: of the unexpected token for a syntax error (`len(text)` at the end of the text), of the opening quote for an unclosed string, of the name for an unknown name or function, of the function name for a wrong number or kind of arguments, and of the operator for a wrong operand, a division or `%` by zero, or a power without a real result (`0 ** -1`, `(-8) ** 0.5`). Nothing else may be raised, also for an empty text or very large powers such as `10.0 ** 1000`.
