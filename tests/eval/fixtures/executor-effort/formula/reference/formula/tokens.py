import re

from formula.errors import FormulaError

PATTERN = re.compile(r"(?P<number>\d+(?:\.\d+)?)|(?P<name>[A-Za-z_]\w*)|(?P<string>'(?:[^']|'')*')"
                     r'|(?P<op>\*\*|==|!=|<=|>=|[-+*/%()<>?:,])')
WORDS = {'and', 'or', 'not', 'true', 'false', 'null'}


def tokenize(text):
    """List of (kind, value, position), closed by an ('end', None, len(text)) token."""
    tokens, at = [], 0
    while at < len(text):
        if text[at].isspace():
            at += 1
            continue
        match = PATTERN.match(text, at)
        if not match:
            raise FormulaError('unclosed string' if text[at] == "'" else 'unexpected character', at)
        kind = match.lastgroup
        value = match.group(kind)
        if kind == 'number':
            value = float(value) if '.' in value else int(value)
        elif kind == 'string':
            value = value[1:-1].replace("''", "'")
        elif value in WORDS:
            kind = 'word'
        tokens.append((kind, value, at))
        at = match.end()
    tokens.append(('end', None, len(text)))
    return tokens
