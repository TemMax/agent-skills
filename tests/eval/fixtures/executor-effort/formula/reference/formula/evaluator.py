import operator

from formula.errors import FormulaError
from formula.tokens import tokenize

COMPARE = {'<': operator.lt, '<=': operator.le, '>': operator.gt, '>=': operator.ge}
ARITHMETIC = {'+': operator.add, '-': operator.sub, '*': operator.mul, '/': operator.truediv, '%': operator.mod,
              '**': operator.pow}
CONSTANTS = {'true': True, 'false': False, 'null': None}


def _number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _binary(op, left, right, at):
    a, b = left(), right()
    if op in ('==', '!='):
        same = isinstance(a, bool) == isinstance(b, bool) and a == b
        return same if op == '==' else not same
    if a is None or b is None:
        return None
    strings = isinstance(a, str) and isinstance(b, str)
    numbers = _number(a) and _number(b)
    if op in COMPARE:
        if not (strings or numbers):
            raise FormulaError('cannot compare', at)
        return COMPARE[op](a, b)
    if not (numbers or (strings and op == '+')):
        raise FormulaError('wrong operand', at)
    try:
        value = ARITHMETIC[op](a, b)
    except (ArithmeticError, ValueError, MemoryError) as error:
        raise FormulaError(str(error), at) from error
    if isinstance(value, complex):
        raise FormulaError('no real result', at)
    return value


def _call(name, args, at):
    if not args:
        raise FormulaError(f'{name} needs arguments', at)
    if name == 'coalesce':
        for arg in args:
            value = arg()
            if value is not None:
                return value
        return None
    values = [arg() for arg in args]
    if name == 'len':
        if len(values) != 1 or not (values[0] is None or isinstance(values[0], str)):
            raise FormulaError('len needs one string', at)
        return None if values[0] is None else len(values[0])
    values = [v for v in values if v is not None]
    if not all(_number(v) for v in values):
        raise FormulaError(f'{name} needs numbers', at)
    return (min if name == 'min' else max)(values) if values else None


class _Parser:
    """Builds closures, so that a part that is not needed is parsed but never evaluated."""

    def __init__(self, text, names):
        self.tokens = tokenize(text)
        self.index = 0
        self.names = names

    def at(self, *values):
        kind, value, _ = self.tokens[self.index]
        return kind in ('op', 'word') and value in values

    def take(self):
        token = self.tokens[self.index]
        self.index += 1
        return token

    def expect(self, value):
        if not self.at(value):
            raise FormulaError(f'expected {value}', self.tokens[self.index][2])
        return self.take()

    def expression(self):
        condition = self.disjunction()
        if not self.at('?'):
            return condition
        self.take()
        yes = self.expression()
        self.expect(':')
        no = self.expression()
        return lambda: yes() if condition() else no()

    def disjunction(self):
        left = self.conjunction()
        while self.at('or'):
            self.take()
            left = (lambda a, b: lambda: a() or b())(left, self.conjunction())
        return left

    def conjunction(self):
        left = self.negation()
        while self.at('and'):
            self.take()
            left = (lambda a, b: lambda: a() and b())(left, self.negation())
        return left

    def negation(self):
        if self.at('not'):
            self.take()
            inner = self.negation()
            return lambda: not inner()
        return self.comparison()

    def comparison(self):
        left = self.level(0)
        if self.at('==', '!=', '<', '<=', '>', '>='):
            _, op, at = self.take()
            right = self.level(0)
            if self.at('==', '!=', '<', '<=', '>', '>='):
                raise FormulaError('comparisons do not chain', self.tokens[self.index][2])
            return lambda: _binary(op, left, right, at)
        return left

    def level(self, depth):
        operators = (('+', '-'), ('*', '/', '%'))
        if depth == 2:
            return self.unary()
        left = self.level(depth + 1)
        while self.at(*operators[depth]):
            _, op, at = self.take()
            left = (lambda a, b, op, at: lambda: _binary(op, a, b, at))(left, self.level(depth + 1), op, at)
        return left

    def unary(self):
        if self.at('-'):
            at = self.take()[2]
            inner = self.unary()
            return lambda: _binary('-', lambda: 0, inner, at)
        base = self.atom()
        if self.at('**'):
            at = self.take()[2]
            exponent = self.unary()
            return lambda: _binary('**', base, exponent, at)
        return base

    def atom(self):
        kind, value, at = self.take()
        if kind in ('number', 'string'):
            return lambda: value
        if kind == 'word' and value in CONSTANTS:
            return lambda: CONSTANTS[value]
        if kind == 'name':
            return self.call(value, at) if self.at('(') else lambda: self.name(value, at)
        if kind == 'op' and value == '(':
            inner = self.expression()
            self.expect(')')
            return inner
        raise FormulaError('unexpected token', at)

    def name(self, value, at):
        if value not in self.names:
            raise FormulaError(f'unknown name {value}', at)
        return self.names[value]

    def call(self, name, at):
        self.take()
        args = []
        if not self.at(')'):
            args.append(self.expression())
            while self.at(','):
                self.take()
                args.append(self.expression())
        self.expect(')')

        def run():
            if name not in ('min', 'max', 'len', 'coalesce'):
                raise FormulaError(f'unknown function {name}', at)
            return _call(name, args, at)
        return run


def evaluate(text, names):
    parser = _Parser(text, names)
    value = parser.expression()
    kind, _, at = parser.tokens[parser.index]
    if kind != 'end':
        raise FormulaError('unexpected token', at)
    return value()
