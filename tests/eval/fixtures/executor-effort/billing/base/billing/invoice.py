from dataclasses import dataclass
from decimal import Decimal
from typing import List, Union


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
    raise NotImplementedError


def refund(invoice, index, quantity, already_refunded=0):
    raise NotImplementedError
