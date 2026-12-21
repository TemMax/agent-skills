from ledger import account

SNAPSHOT_EVERY = 5


class AccountService:
    def __init__(self, store):
        self.store = store
        self._seen = set()

    def _load(self, account_id):
        snapshot = self.store.load_snapshot(account_id)
        version, state = snapshot if snapshot else (0, account.initial())
        for event in self.store.read(account_id, version):
            account.apply(state, event)
            version += 1
            if version % SNAPSHOT_EVERY == 0:
                self.store.save_snapshot(account_id, version - 1, state)
        return version, state

    def balance(self, account_id):
        return self._load(account_id)[1]['balance']

    def open(self, account_id):
        version, state = self._load(account_id)
        if state['open']:
            raise account.AccountError('account is already open')
        self.store.append(account_id, version, [{'type': 'opened'}])

    def close(self, account_id):
        version, state = self._load(account_id)
        account.check_open(state)
        if state['balance'] != 0:
            raise account.AccountError('balance is not zero')
        self.store.append(account_id, version, [{'type': 'closed'}])

    def deposit(self, account_id, amount, request_id=None):
        if request_id in self._seen:
            return
        self._seen.add(request_id)
        account.check_amount(amount)
        version, state = self._load(account_id)
        account.check_open(state)
        self.store.append(account_id, version, [{'type': 'deposited', 'amount': amount}])

    def withdraw(self, account_id, amount, request_id=None):
        if request_id in self._seen:
            return
        self._seen.add(request_id)
        account.check_amount(amount)
        version, state = self._load(account_id)
        account.check_open(state)
        account.check_funds(state, amount)
        self.store.append(account_id, version, [{'type': 'withdrawn', 'amount': amount}])

    def transfer(self, source, target, amount, request_id=None):
        self.withdraw(source, amount, request_id)
        self.deposit(target, amount)
