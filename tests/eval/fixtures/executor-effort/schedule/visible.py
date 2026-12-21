import unittest
from datetime import datetime, timezone

from schedule import Rule, next_runs


def utc(*args):
    return datetime(*args, tzinfo=timezone.utc)


class NextRunsTest(unittest.TestCase):
    def test_weekly(self):
        rule = Rule('weekly', '09:00', 'Europe/Berlin', weekdays=(0, 4))
        self.assertEqual(next_runs(rule, utc(2026, 1, 1), 3),
                         [utc(2026, 1, 2, 8), utc(2026, 1, 5, 8), utc(2026, 1, 9, 8)])

    def test_last_day_of_month(self):
        rule = Rule('monthly', '12:00', 'UTC', day=-1)
        self.assertEqual(next_runs(rule, utc(2028, 2, 1), 2), [utc(2028, 2, 29, 12), utc(2028, 3, 31, 12)])

    def test_spring_forward(self):
        rule = Rule('weekly', '02:30', 'America/New_York', weekdays=(6,))
        self.assertEqual(next_runs(rule, utc(2026, 3, 7), 1), [utc(2026, 3, 8, 7)])

    def test_naive_after(self):
        with self.assertRaises(ValueError):
            next_runs(Rule('monthly', '12:00', 'UTC'), datetime(2026, 1, 1), 1)


if __name__ == '__main__':
    unittest.main()
