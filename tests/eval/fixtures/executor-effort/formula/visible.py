import unittest

from formula import FormulaError, evaluate


class FormulaTest(unittest.TestCase):
    def check(self, text, expected, **names):
        self.assertEqual(evaluate(text, names), expected, text)

    def position(self, text, **names):
        with self.assertRaises(FormulaError) as caught:
            evaluate(text, names)
        return caught.exception.position

    def test_precedence(self):
        self.check('1 + 2 * 3', 7)
        self.check('-2 ** 2', -4)
        self.check('2 ** 3 ** 2', 512)
        self.check('x > 1 and y == 2 ? 10 : 20', 10, x=2, y=2)

    def test_values(self):
        self.check("'it''s' + '!'", "it's!")
        self.check('null + 1', None)
        self.check('max(1, null, 3)', 3)

    def test_errors(self):
        self.assertEqual(self.position('1 + nope'), 4)
        self.assertEqual(self.position('1 / 0'), 2)
        self.assertEqual(self.position('1 +'), 3)


if __name__ == '__main__':
    unittest.main()
