import unittest
from decimal import Decimal as D

from billing import Line, allocate, build_invoice, refund


class BillingTest(unittest.TestCase):
    def test_allocate(self):
        self.assertEqual(allocate(100, [1, 1, 1]), [34, 33, 33])
        self.assertEqual(allocate(-100, [1, 1, 1]), [-34, -33, -33])

    def test_tax_is_computed_per_rate(self):
        invoice = build_invoice('EUR', [Line('a', 1, D('0.33'), tax_percent=20), Line('b', 1, D('0.33'), tax_percent=20)])
        self.assertEqual((invoice.net, invoice.tax, invoice.gross), (66, 13, 79))
        self.assertEqual([line.tax for line in invoice.lines], [7, 6])

    def test_refunds_add_up(self):
        invoice = build_invoice('EUR', [Line('a', 3, D('0.3333'), tax_percent=10)])
        parts = [refund(invoice, 0, 1, done) for done in range(3)]
        self.assertEqual(tuple(map(sum, zip(*parts))), (100, 10, 110))


if __name__ == '__main__':
    unittest.main()
