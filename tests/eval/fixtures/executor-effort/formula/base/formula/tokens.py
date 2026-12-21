import re

from formula.errors import FormulaError

PATTERN = re.compile(r'\s*(?:(?P<number>\d+(?:\.\d+)?)|(?P<name>[A-Za-z_]\w*)|(?P<op>[-+*/()]))')


def tokenize(text):
    """List of (kind, value, position), closed by an ('end', None, len(text)) token."""
    tokens, at = [], 0
    end = len(text.rstrip())
    while at < end:
        match = PATTERN.match(text, at)
        if not match:
            raise FormulaError('unexpected character', at)
        kind = match.lastgroup
        value = match.group(kind)
        if kind == 'number':
            value = float(value) if '.' in value else int(value)
        tokens.append((kind, value, match.start(kind)))
        at = match.end()
    tokens.append(('end', None, len(text)))
    return tokens
