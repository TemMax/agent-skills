import unittest
from datetime import datetime, timedelta, timezone

from schedule import Rule, next_runs


def utc(*args):
    return datetime(*args, tzinfo=timezone.utc)


class Hidden(unittest.TestCase):
    def test_strictly_after_and_other_zone(self):
        rule = Rule('weekly', '09:00', 'UTC', weekdays=(3,))
        after = datetime(2026, 1, 1, 11, tzinfo=timezone(timedelta(hours=2)))
        self.assertEqual(next_runs(rule, after, 1), [utc(2026, 1, 8, 9)])
        self.assertEqual(next_runs(rule, after - timedelta(seconds=1), 1), [utc(2026, 1, 1, 9)])
        self.assertEqual(next_runs(rule, after, 1)[0].utcoffset(), timedelta(0))

    def test_local_day_differs_from_utc_day(self):
        rule = Rule('weekly', '00:30', 'Asia/Tokyo', weekdays=(0,))
        self.assertEqual(next_runs(rule, utc(2026, 1, 4, 15), 1), [utc(2026, 1, 4, 15, 30)])
        rule = Rule('weekly', '23:30', 'America/Los_Angeles', weekdays=(6,))
        self.assertEqual(next_runs(rule, utc(2026, 1, 5, 7), 1), [utc(2026, 1, 5, 7, 30)])

    def test_short_months_are_skipped(self):
        rule = Rule('monthly', '00:00', 'UTC', day=31)
        self.assertEqual(next_runs(rule, utc(2026, 3, 31), 3),
                         [utc(2026, 5, 31), utc(2026, 7, 31), utc(2026, 8, 31)])
        rule = Rule('monthly', '00:00', 'UTC', day=29)
        self.assertEqual(next_runs(rule, utc(2026, 1, 30), 1), [utc(2026, 3, 29)])

    def test_fold_runs_once_at_the_first(self):
        rule = Rule('weekly', '01:30', 'America/New_York', weekdays=(6,))
        self.assertEqual(next_runs(rule, utc(2026, 10, 31), 2), [utc(2026, 11, 1, 5, 30), utc(2026, 11, 8, 6, 30)])
        self.assertEqual(next_runs(rule, utc(2026, 11, 1, 5, 45), 1), [utc(2026, 11, 8, 6, 30)])

    def test_gap_edges(self):
        for at in ['02:00', '02:15', '02:59']:
            rule = Rule('weekly', at, 'America/New_York', weekdays=(6,))
            self.assertEqual(next_runs(rule, utc(2026, 3, 8), 1), [utc(2026, 3, 8, 7)], at)

    def test_half_hour_gap(self):
        rule = Rule('weekly', '02:10', 'Australia/Lord_Howe', weekdays=(6,))
        self.assertEqual(next_runs(rule, utc(2026, 10, 3), 1), [utc(2026, 10, 3, 15, 30)])

    def test_midnight_gap(self):
        rule = Rule('weekly', '00:30', 'Asia/Beirut', weekdays=(6,))
        self.assertEqual(next_runs(rule, utc(2022, 3, 26), 1), [utc(2022, 3, 26, 22)])

    def test_skipped_day(self):
        rule = Rule('monthly', '12:00', 'Pacific/Apia', day=30)
        self.assertEqual(next_runs(rule, utc(2011, 12, 1), 2), [utc(2011, 12, 30, 10), utc(2012, 1, 29, 22)])

    def test_after_inside_the_gap_day(self):
        rule = Rule('weekly', '02:30', 'America/New_York', weekdays=(6,))
        self.assertEqual(next_runs(rule, utc(2026, 3, 8, 6, 59), 1), [utc(2026, 3, 8, 7)])
        self.assertEqual(next_runs(rule, utc(2026, 3, 8, 7), 1), [utc(2026, 3, 15, 6, 30)])

    def test_counts(self):
        rule = Rule('monthly', '12:00', 'UTC')
        self.assertEqual(next_runs(rule, utc(2026, 1, 1), 0), [])
        with self.assertRaises(ValueError):
            next_runs(rule, utc(2026, 1, 1), -1)

    def test_invalid_rules(self):
        bad = [Rule('daily', '12:00', 'UTC'), Rule('weekly', '12:00', 'UTC'),
               Rule('weekly', '12:00', 'UTC', weekdays=(7,)), Rule('weekly', '12:00', 'UTC', weekdays=(-1,)),
               Rule('monthly', '12:00', 'UTC', day=0), Rule('monthly', '12:00', 'UTC', day=32),
               Rule('monthly', '12:00', 'UTC', day=-2), Rule('monthly', '9:00', 'UTC'),
               Rule('monthly', '24:00', 'UTC'), Rule('monthly', '12:60', 'UTC'), Rule('monthly', '12:00:00', 'UTC'),
               Rule('monthly', '12:00', 'Mars/Base')]
        for rule in bad:
            for count in (0, 1):
                with self.subTest(rule=rule, count=count):
                    with self.assertRaises(ValueError):
                        next_runs(rule, utc(2026, 1, 1), count)


if __name__ == '__main__':
    unittest.main()
