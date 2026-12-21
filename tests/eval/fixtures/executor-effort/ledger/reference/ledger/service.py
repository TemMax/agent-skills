from ledger import account
from ledger.store import Conflict

SNAPSHOT_EVERY = 5
ATTEMPTS = 3


def _retry(command):
    def run(*args, **kwargs):
        for attempt in range(ATTEMPTS):
            try:
                return command(*args, **kwargs)
            except Conflict:
                if attempt == ATTEMPTS - 1:
                    raise
    return run


def _event(kind, amount, request_id=None):
    event = {'type': kind, 'amount': amount}
    if request_id is not None:
        event['request_id'] = request_id
    return event


class AccountService:
    def __init__(self, store):
        self.store = store

    def _load(self, account_id):
        snapshot = self.store.load_snapshot(account_id)
        version, state = snapshot if snapshot else (0, account.initial())
        for event in self.store.read(account_id, version):
            account.apply(state, event)
            version += 1
            if version % SNAPSHOT_EVERY == 0:
                self.store.save_snapshot(account_id, version, state)
        return version, state

    def balance(self, account_id):
        return self._load(account_id)[1]['balance']

    @_retry
    def open(self, account_id):
        version, state = self._load(account_id)
        if state['open']:
            raise account.AccountError('account is already open')
        self.store.append(account_id, version, [{'type': 'opened'}])

    @_retry
    def close(self, account_id):
        version, state = self._load(account_id)
        account.check_open(state)
        if state['balance'] != 0:
            raise account.AccountError('balance is not zero')
        self.store.append(account_id, version, [{'type': 'closed'}])

    @_retry
    def deposit(self, account_id, amount, request_id=None):
        version, state = self._load(account_id)
        if request_id is not None and request_id in state['requests']:
            return
        account.check_amount(amount)
        account.check_open(state)
        self.store.append(account_id, version, [_event('deposited', amount, request_id)])

    @_retry
    def withdraw(self, account_id, amount, request_id=None):
        version, state = self._load(account_id)
        if request_id is not None and request_id in state['requests']:
            return
        account.check_amount(amount)
        account.check_open(state)
        account.check_funds(state, amount)
        self.store.append(account_id, version, [_event('withdrawn', amount, request_id)])

    @_retry
    def transfer(self, source, target, amount, request_id=None):
        if source == target:
            raise account.AccountError('source and target are the same')
        version, state = self._load(source)
        if request_id is not None and request_id in state['requests']:
            return
        account.check_amount(amount)
        account.check_open(state)
        account.check_funds(state, amount)
        target_version, target_state = self._load(target)
        account.check_open(target_state)
        self.store.append_many([(source, version, [_event('withdrawn', amount, request_id)]),
                                (target, target_version, [_event('deposited', amount)])])
