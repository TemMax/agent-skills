from formula.errors import FormulaError
from formula.tokens import tokenize


class _Parser:
    def __init__(self, text, names):
        self.tokens = tokenize(text)
        self.index = 0
        self.names = names

    def peek(self):
        return self.tokens[self.index]

    def take(self):
        token = self.tokens[self.index]
        self.index += 1
        return token

    def expression(self):
        value = self.term()
        while self.peek()[1] in ('+', '-'):
            _, op, _ = self.take()
            right = self.term()
            value = value + right if op == '+' else value - right
        return value

    def term(self):
        value = self.factor()
        while self.peek()[1] in ('*', '/'):
            _, op, _ = self.take()
            right = self.factor()
            value = value * right if op == '*' else value / right
        return value

    def factor(self):
        kind, value, position = self.take()
        if kind == 'number':
            return value
        if kind == 'name':
            if value not in self.names:
                raise FormulaError(f'unknown name {value}', position)
            return self.names[value]
        if value == '(':
            inner = self.expression()
            if self.take()[1] != ')':
                raise FormulaError('expected )', self.tokens[self.index - 1][2])
            return inner
        raise FormulaError('unexpected token', position)


def evaluate(text, names):
    parser = _Parser(text, names)
    value = parser.expression()
    if parser.peek()[0] != 'end':
        raise FormulaError('unexpected token', parser.peek()[2])
    return value
