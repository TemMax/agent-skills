from dataclasses import dataclass
from decimal import Decimal
from fractions import Fraction
from typing import List, Union

from billing.money import EXPONENTS, allocate, exact, round_half_away


@dataclass(frozen=True)
class Line:
    sku: str
    quantity: int
    unit_price: Decimal
    discount_percent: Union[int, Decimal] = 0
    tax_percent: Union[int, Decimal] = 0


@dataclass(frozen=True)
class InvoiceLine:
    sku: str
    quantity: int
    net: int
    tax: int
    gross: int


@dataclass(frozen=True)
class Invoice:
    currency: str
    lines: List[InvoiceLine]
    net: int
    tax: int
    gross: int


def build_invoice(currency, lines, discount=0, tax_inclusive=False):
    scale = 10 ** EXPONENTS.get(currency, 2)
    rates = [exact(line.tax_percent) for line in lines]
    amounts = [round_half_away(exact(line.quantity) * exact(line.unit_price) * scale
                               * (100 - exact(line.discount_percent)) / 100) for line in lines]
    exact(discount)
    if not 0 <= discount <= sum(amounts):
        raise ValueError('discount')
    if discount:
        amounts = [amount - share for amount, share in zip(amounts, allocate(discount, amounts))]
    taxes = [0] * len(lines)
    for rate in dict.fromkeys(rates):
        members = [i for i, r in enumerate(rates) if r == rate]
        base = sum(amounts[i] for i in members)
        tax = round_half_away(base - base / (1 + rate / 100) if tax_inclusive else base * rate / 100)
        if tax:
            for i, share in zip(members, allocate(tax, [amounts[i] for i in members])):
                taxes[i] = share
    result = []
    for line, amount, tax in zip(lines, amounts, taxes):
        net = amount - tax if tax_inclusive else amount
        result.append(InvoiceLine(line.sku, line.quantity, net, tax, net + tax))
    return Invoice(currency, result, sum(r.net for r in result), sum(r.tax for r in result),
                   sum(r.gross for r in result))


def refund(invoice, index, quantity, already_refunded=0):
    line = invoice.lines[index]
    if quantity < 1 or already_refunded < 0 or already_refunded + quantity > line.quantity:
        raise ValueError('quantity')

    def part(amount):
        def upto(k):
            return round_half_away(Fraction(amount * k, line.quantity))
        return upto(already_refunded + quantity) - upto(already_refunded)

    net, tax = part(line.net), part(line.tax)
    return net, tax, net + tax
