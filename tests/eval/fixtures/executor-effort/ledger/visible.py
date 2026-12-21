import unittest

from ledger import AccountError, AccountService, Conflict, EventStore


class LedgerTest(unittest.TestCase):
    def setUp(self):
        self.store = EventStore()
        self.service = AccountService(self.store)
        self.service.open('a')
        self.service.open('b')

    def test_balance_after_many_events(self):
        for _ in range(12):
            self.service.deposit('a', 1)
        self.assertEqual(self.service.balance('a'), 12)

    def test_transfer_to_a_closed_account(self):
        self.service.deposit('a', 10)
        self.service.close('b')
        with self.assertRaises(AccountError):
            self.service.transfer('a', 'b', 5)
        self.assertEqual(self.service.balance('a'), 10)

    def test_append_on_an_old_version(self):
        with self.assertRaises(Conflict):
            self.store.append('a', 0, [{'type': 'closed'}])


if __name__ == '__main__':
    unittest.main()
