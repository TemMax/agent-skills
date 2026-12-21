import calendar
import re
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

UTC = timezone.utc


def _check(rule):
    if rule.kind == 'weekly':
        if not rule.weekdays or any(d not in range(7) for d in rule.weekdays):
            raise ValueError('weekdays')
    elif rule.kind == 'monthly':
        if rule.day != -1 and rule.day not in range(1, 32):
            raise ValueError('day')
    else:
        raise ValueError('kind')
    if not re.fullmatch(r'(?:[01][0-9]|2[0-3]):[0-5][0-9]', rule.at, re.ASCII):
        raise ValueError('at')
    try:
        zone = ZoneInfo(rule.tz)
    except Exception as error:
        raise ValueError('tz') from error
    return int(rule.at[:2]), int(rule.at[3:]), zone


def _instant(local, zone):
    early = local.replace(tzinfo=zone, fold=0)
    first = early.astimezone(UTC)
    if first.astimezone(zone).replace(tzinfo=None) == local:
        return first
    after_offset = local.replace(tzinfo=zone, fold=1).utcoffset()
    low = int((local - after_offset).replace(tzinfo=UTC).timestamp())
    high = int(first.timestamp())
    while high - low > 1:
        middle = (low + high) // 2
        if datetime.fromtimestamp(middle, zone).utcoffset() == after_offset:
            high = middle
        else:
            low = middle
    return datetime.fromtimestamp(high, UTC)


def next_runs(rule, after, count):
    hour, minute, zone = _check(rule)
    if after.utcoffset() is None:
        raise ValueError('after must be aware')
    if count < 0:
        raise ValueError('count')
    day = after.astimezone(zone).replace(tzinfo=None, hour=0, minute=0, second=0, microsecond=0, fold=0)
    day -= timedelta(days=2)
    runs = []
    while len(runs) < count:
        last = calendar.monthrange(day.year, day.month)[1]
        due = (day.weekday() in rule.weekdays if rule.kind == 'weekly'
               else day.day == (last if rule.day == -1 else rule.day))
        if due:
            run = _instant(day.replace(hour=hour, minute=minute), zone)
            if run > after:
                runs.append(run)
        day += timedelta(days=1)
    return runs
