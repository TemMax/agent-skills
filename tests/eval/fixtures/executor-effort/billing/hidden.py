import unittest
from decimal import Decimal as D
from decimal import localcontext

from billing import Line, allocate, build_invoice, refund


class Hidden(unittest.TestCase):
    def test_allocate_fractions_and_ties(self):
        self.assertEqual(allocate(10, [1, 5, 1]), [2, 7, 1])
        self.assertEqual(allocate(5, [1, 0, 1]), [3, 0, 2])
        self.assertEqual(allocate(1, [0, 0, 3]), [0, 0, 1])
        self.assertEqual(allocate(-5, [1, 0, 1]), [-3, 0, -2])
        self.assertEqual(allocate(7, [D('0.1'), D('0.2'), D('0.4')]), [1, 2, 4])
        self.assertEqual(allocate(0, [0, 0]), [0, 0])

    def test_allocate_is_exact_for_large_numbers(self):
        total = 10 ** 40 + 7
        shares = allocate(total, [3, 3, 1])
        self.assertEqual(sum(shares), total)
        self.assertEqual(shares, [3 * total // 7 + (0 if 3 * total % 7 == 0 else x) for x in self._extra(total)] + [shares[2]])

    @staticmethod
    def _extra(total):
        left = total - 2 * (3 * total // 7) - total // 7
        ranked = sorted([(-(3 * total % 7), 0), (-(3 * total % 7), 1), (-(total % 7), 2)])[:left]
        return [int(any(i == n for _, i in ranked)) for n in (0, 1)]

    def test_allocate_errors(self):
        for total, weights in [(5, []), (0, []), (5, [1, -1]), (5, [0, 0]), (0, [-1, 1])]:
            with self.subTest(weights=weights), self.assertRaises(ValueError):
                allocate(total, weights)
        for total, weights in [(5.0, [1]), (5, [1.0]), (0, [1.0])]:
            with self.subTest(weights=weights), self.assertRaises(TypeError):
                allocate(total, weights)

    def test_line_amount_is_rounded_once(self):
        invoice = build_invoice('EUR', [Line('a', 3, D('0.335'), discount_percent=D('0.5'))])
        self.assertEqual(invoice.net, 100)
        self.assertEqual(build_invoice('EUR', [Line('a', 1, D('0.125'))]).net, 13)
        self.assertEqual(build_invoice('EUR', [Line('a', 1, D('0.145'))]).net, 15)

    def test_currencies(self):
        self.assertEqual(build_invoice('JPY', [Line('a', 1, D('99.5'))]).net, 100)
        self.assertEqual(build_invoice('KWD', [Line('a', 1, D('1.2345'))]).net, 1235)
        self.assertEqual(build_invoice('KRW', [Line('a', 2, D('10'), tax_percent=10)]).gross, 22)

    def test_invoice_discount(self):
        lines = [Line('a', 1, D('10'), tax_percent=20), Line('b', 1, D('5'), tax_percent=10), Line('c', 1, D('0'))]
        invoice = build_invoice('EUR', lines, discount=100)
        self.assertEqual([line.net for line in invoice.lines], [933, 467, 0])
        self.assertEqual([line.tax for line in invoice.lines], [187, 47, 0])
        self.assertEqual(build_invoice('EUR', lines, discount=1500).gross, 0)
        self.assertEqual(build_invoice('EUR', [Line('z', 1, D('0'), tax_percent=5)]).gross, 0)
        for discount in (-1, 1501):
            with self.assertRaises(ValueError):
                build_invoice('EUR', lines, discount=discount)

    def test_equal_rates_are_one_group(self):
        lines = [Line('a', 1, D('0.33'), tax_percent=20), Line('x', 1, D('1'), tax_percent=5),
                 Line('b', 1, D('0.33'), tax_percent=D('20.0'))]
        invoice = build_invoice('EUR', lines)
        self.assertEqual([line.tax for line in invoice.lines], [7, 5, 6])
        self.assertEqual([line.sku for line in invoice.lines], ['a', 'x', 'b'])

    def test_tax_inclusive(self):
        invoice = build_invoice('EUR', [Line('a', 1, D('0.99'), tax_percent=20), Line('b', 1, D('0.99'), tax_percent=20)],
                                tax_inclusive=True)
        self.assertEqual((invoice.net, invoice.tax, invoice.gross), (165, 33, 198))
        self.assertEqual([(line.net, line.tax, line.gross) for line in invoice.lines], [(82, 17, 99), (83, 16, 99)])
        half = build_invoice('EUR', [Line('a', 1, D('0.03'), tax_percent=20)], tax_inclusive=True)
        self.assertEqual((half.net, half.tax), (2, 1))
        exact = build_invoice('EUR', [Line('a', 1, D('0.09'), tax_percent=D('20'))], tax_inclusive=True)
        self.assertEqual((exact.net, exact.tax), (7, 2))

    def test_result_does_not_depend_on_the_decimal_context(self):
        lines = [Line('a', 7, D('123456.789'), D('3.3'), 19)]
        expected = build_invoice('EUR', lines)
        with localcontext() as context:
            context.prec = 5
            self.assertEqual(build_invoice('EUR', lines), expected)

    def test_refunds(self):
        invoice = build_invoice('EUR', [Line('a', 1, D('1')), Line('b', 7, D('0.717'), tax_percent=19)])
        line = invoice.lines[1]
        done, totals = 0, [0, 0, 0]
        for quantity in (2, 1, 3, 1):
            part = refund(invoice, 1, quantity, done)
            self.assertEqual(part[2], part[0] + part[1])
            totals = [a + b for a, b in zip(totals, part)]
            done += quantity
        self.assertEqual(tuple(totals), (line.net, line.tax, line.gross))
        two = build_invoice('EUR', [Line('a', 2, D('0.005'))])
        self.assertEqual([refund(two, 0, 1, k)[0] for k in (0, 1)], [1, 0])
        for quantity, before in [(0, 0), (1, -1), (8, 0), (1, 7), (3, 5)]:
            with self.subTest(quantity=quantity, before=before), self.assertRaises(ValueError):
                refund(invoice, 1, quantity, before)

    def test_floats_are_refused(self):
        for line in (Line('a', 1, 1.5), Line('a', 1.0, D('1')), Line('a', 1, D('1'), discount_percent=0.5),
                     Line('a', 1, D('1'), tax_percent=20.0)):
            with self.subTest(line=line), self.assertRaises(TypeError):
                build_invoice('EUR', [line])
        with self.assertRaises(TypeError):
            build_invoice('EUR', [Line('a', 1, D('1'))], discount=1.0)

    def test_empty_invoice(self):
        invoice = build_invoice('EUR', [])
        self.assertEqual((invoice.lines, invoice.gross), ([], 0))


if __name__ == '__main__':
    unittest.main()
