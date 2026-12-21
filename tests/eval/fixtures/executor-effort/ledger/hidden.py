import unittest

from ledger import AccountError, AccountService, Conflict, EventStore


class Racing(EventStore):
    """Runs `race` once per queued action right before a write."""

    def __init__(self):
        super().__init__()
        self.races = []
        self._busy = False

    def _write(self, call, args):
        if self._busy:
            return call(*args)
        self._busy = True
        try:
            if self.races:
                self.races.pop(0)()
            return call(*args)
        finally:
            self._busy = False

    def append(self, *args):
        return self._write(super().append, args)

    def append_many(self, *args):
        return self._write(super().append_many, args)


def total(store, stream):
    signs = {'deposited': 1, 'withdrawn': -1}
    return sum(signs.get(e['type'], 0) * e.get('amount', 0) for e in store.read(stream))


class Hidden(unittest.TestCase):
    def setUp(self):
        self.store = Racing()
        self.one, self.two = AccountService(self.store), AccountService(self.store)
        for name in 'abc':
            self.one.open(name)

    def test_repeated_reads_and_snapshots(self):
        for i in range(23):
            self.one.deposit('a', i + 1)
            self.assertEqual(self.one.balance('a'), total(self.store, 'a'))
            self.assertEqual(self.two.balance('a'), total(self.store, 'a'))
            self.assertEqual(self.one.balance('a'), total(self.store, 'a'))

    def test_repeat_after_failure_and_across_services(self):
        with self.assertRaises(AccountError):
            self.one.deposit('new', 5, request_id='r')
        self.one.open('new')
        self.one.deposit('new', 5, request_id='r')
        self.two.deposit('new', 5, request_id='r')
        AccountService(self.store).deposit('new', 5, request_id='r')
        self.assertEqual(self.one.balance('new'), 5)

    def test_request_id_survives_many_events(self):
        self.one.deposit('a', 1, request_id='first')
        for _ in range(17):
            self.one.deposit('a', 1)
        self.two.deposit('a', 1, request_id='first')
        self.assertEqual(self.two.balance('a'), 18)

    def test_request_id_is_per_account(self):
        self.one.deposit('a', 1, request_id='r')
        self.one.deposit('b', 1, request_id='r')
        self.assertEqual(self.one.balance('b'), 1)

    def test_no_request_id_is_never_a_repeat(self):
        self.one.deposit('a', 1)
        self.one.deposit('a', 1)
        self.assertEqual(self.one.balance('a'), 2)

    def test_transfer(self):
        self.one.deposit('a', 10)
        self.one.transfer('a', 'b', 4, request_id='t')
        self.two.transfer('a', 'b', 4, request_id='t')
        self.assertEqual((self.one.balance('a'), self.one.balance('b')), (6, 4))
        self.one.deposit('b', 1, request_id='t')
        self.assertEqual(self.one.balance('b'), 5)
        with self.assertRaises(AccountError):
            self.one.transfer('a', 'a', 1)
        with self.assertRaises(AccountError):
            self.one.transfer('a', 'b', 100)
        with self.assertRaises(AccountError):
            self.one.transfer('a', 'b', 0)
        self.assertEqual(self.one.balance('a'), 6)

    def test_repeated_transfer_after_the_target_closed(self):
        self.one.deposit('a', 10)
        self.one.transfer('a', 'b', 4, request_id='t')
        self.one.withdraw('b', 4)
        self.one.close('b')
        self.one.transfer('a', 'b', 4, request_id='t')
        self.assertEqual(self.one.balance('a'), 6)

    def test_append_many_is_all_or_nothing(self):
        with self.assertRaises(Conflict):
            self.store.append_many([('a', 1, [{'type': 'closed'}]), ('b', 0, [{'type': 'closed'}])])
        self.assertEqual((self.store.version('a'), self.store.version('b')), (1, 1))
        for expected in (0, 2):
            with self.assertRaises(Conflict):
                self.store.append('a', expected, [{'type': 'closed'}])

    def test_conflict_is_retried(self):
        self.one.deposit('a', 10)
        self.store.races = [lambda: self.two.deposit('a', 1)] * 2
        self.one.deposit('a', 100)
        self.assertEqual(self.one.balance('a'), 112)

    def test_conflict_gives_up_after_three_attempts(self):
        self.one.deposit('a', 10)
        self.store.races = [lambda: self.two.deposit('a', 1)] * 3
        with self.assertRaises(Conflict):
            self.one.deposit('a', 100)
        self.assertEqual(self.one.balance('a'), 13)

    def test_rules_are_checked_again_on_a_retry(self):
        self.one.deposit('a', 10)
        self.store.races = [lambda: self.two.withdraw('a', 8)]
        with self.assertRaises(AccountError):
            self.one.withdraw('a', 5)
        self.assertEqual(self.one.balance('a'), 2)
        self.store.races = [lambda: self.two.close('b')]
        with self.assertRaises(AccountError):
            self.one.transfer('a', 'b', 1)
        self.assertEqual(self.one.balance('a'), 2)

    def test_same_request_won_by_another_service(self):
        self.store.races = [lambda: self.two.deposit('a', 5, request_id='r')]
        self.one.deposit('a', 5, request_id='r')
        self.assertEqual(self.one.balance('a'), 5)

    def test_open_and_close_retry_too(self):
        self.store.races = [lambda: self.two.deposit('a', 5)]
        with self.assertRaises(AccountError):
            self.one.close('a')
        self.store.races = [lambda: self.two.open('d')]
        with self.assertRaises(AccountError):
            self.one.open('d')
        self.assertEqual(self.store.version('d'), 1)

    def test_stored_data_is_isolated(self):
        event = {'type': 'deposited', 'amount': 5}
        batch = [event]
        self.store.append('a', 1, batch)
        event['amount'] = 500
        batch.append({'type': 'closed'})
        self.store.read('a')[1]['amount'] = 900
        self.store.read('a').clear()
        self.assertEqual(self.one.balance('a'), 5)
        self.store.save_snapshot('s', 0, {'open': False, 'balance': 0})
        self.store.load_snapshot('s')[1]['balance'] = 7
        self.assertEqual(self.store.load_snapshot('s')[1]['balance'], 0)


if __name__ == '__main__':
    unittest.main()
