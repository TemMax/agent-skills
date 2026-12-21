import unittest

from formula import FormulaError, evaluate


class Hidden(unittest.TestCase):
    def check(self, text, expected, **names):
        value = evaluate(text, names)
        self.assertEqual((type(value), value), (type(expected), expected), text)

    def position(self, text, expected, **names):
        with self.subTest(text=text):
            with self.assertRaises(FormulaError) as caught:
                evaluate(text, names)
            self.assertEqual(caught.exception.position, expected)

    def test_binding(self):
        self.check('2 ** -1', 0.5)
        self.check('2 ** -1 ** 2', 0.5)
        self.check('--2', 2)
        self.check('2 * -3', -6)
        self.check('10 - 4 - 3', 3)
        self.check('7 % 4 * 2', 6)
        self.check('not 1 == 2', True)
        self.check('not true or true', True)
        self.check('true or false and false', True)
        self.check('1 + 1 == 2 and 3 > 2', True)

    def test_ternary(self):
        self.check('false ? 1 : false ? 2 : 3', 3)
        self.check('true ? false ? 1 : 2 : 3', 2)
        self.check('0 or null ? 1 : 2', 2)

    def test_deciding_operand(self):
        self.check("0 or 'x'", 'x')
        self.check('null and 1', None)
        self.check("'' or 0", 0)
        self.check('not null', True)

    def test_lazy_parts(self):
        self.check('true or nope', True)
        self.check('false and 1 / 0', False)
        self.check('true ? 1 : nope(1)', 1)
        self.check('false ? nope : 2', 2)
        self.check('coalesce(null, 3, 1 / 0)', 3)
        self.position('true or', 7)
        self.position('true or (1', 10)
        self.position('false and 1 < 2 < 3', 16)

    def test_null(self):
        self.check('null / 0', None)
        self.check('-x', None, x=None)
        self.check('null < 1', None)
        self.check('null == null', True)
        self.check('null != 0', True)
        self.check("null + 'a'", None)
        self.check('min(null, null)', None)
        self.check('len(null)', None)
        self.check('coalesce(null, null)', None)
        self.check('null ** 2', None)

    def test_kinds(self):
        self.check('1 == true', False)
        self.check('0 != false', True)
        self.check("1 == '1'", False)
        self.check('1 == 1.0', True)
        self.check("'a' < 'b'", True)
        for text, at in [('1 + true', 2), ("'a' + 1", 4), ("'a' * 2", 4), ('-true', 0), ("1 < 'a'", 2),
                         ('true < false', 5), ("-'a'", 0), ('true ** 2', 5)]:
            self.position(text, at)

    def test_functions(self):
        self.check("len('it''s')", 4)
        self.check('min(3, 1, 2)', 1)
        self.check('min + 1', 3, min=2)
        self.check('max(min(1, 2), 0)', 1)
        for text, at in [('min()', 0), ("1 + max(1, 'a')", 4), ('len(1)', 0), ("len('a', 'b')", 0), ('coalesce()', 0),
                         ('min(true)', 0), ('nope(1)', 0), ('min(1,)', 6), ('min(1 2)', 6), ('min', 0)]:
            self.position(text, at)

    def test_syntax_positions(self):
        for text, at in [('', 0), ('  ', 2), ('1 < 2 < 3', 6), ('(1', 2), ('1 2', 2), ("1 + 'ab", 4), ('1 $ 2', 2),
                         ('1 ? 2', 5), ('1 = 2', 2), ('* 2', 0), ('and', 0), ('1 not 2', 2), ('(1 + 2))', 7),
                         ('1 == 1 != 0', 7), ('true(1)', 4)]:
            self.position(text, at)

    def test_numbers(self):
        for text, at in [('5 % 0', 2), ('0 ** -1', 2), ('(-8) ** 0.5', 5), ('10.0 ** 1000', 5), ('1 / (2 - 2)', 2)]:
            self.position(text, at)
        self.check('7 / 2', 3.5)

    def test_names(self):
        self.check('order + 1', 2, order=1)
        self.check('nothing', 5, nothing=5)
        self.check('trueish ? 1 : 2', 1, trueish=True)
        self.position('  zz', 2)


if __name__ == '__main__':
    unittest.main()
