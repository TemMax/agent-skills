from fractions import Fraction

EXPONENTS = {'JPY': 0, 'KRW': 0, 'KWD': 3, 'BHD': 3}


def exact(number):
    if isinstance(number, float):
        raise TypeError('floats are not accepted')
    return Fraction(number)


def round_half_away(value):
    whole = (2 * abs(value.numerator) + value.denominator) // (2 * value.denominator)
    return whole if value >= 0 else -whole


def allocate(total, weights):
    exact(total)
    parts = [exact(weight) for weight in weights]
    if not parts or any(part < 0 for part in parts):
        raise ValueError('weights')
    if total == 0:
        return [0] * len(parts)
    whole = sum(parts)
    if whole == 0:
        raise ValueError('weights sum to zero')
    if total < 0:
        return [-share for share in allocate(-total, weights)]
    ideal = [total * part / whole for part in parts]
    shares = [value.numerator // value.denominator for value in ideal]
    order = sorted(range(len(parts)), key=lambda i: (shares[i] - ideal[i], i))
    for i in order[:total - sum(shares)]:
        shares[i] += 1
    return shares
