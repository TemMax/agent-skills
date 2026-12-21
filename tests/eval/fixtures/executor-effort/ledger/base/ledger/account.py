class AccountError(Exception):
    pass


def initial():
    return {'open': False, 'balance': 0}


def apply(state, event):
    kind = event['type']
    if kind == 'opened':
        state['open'] = True
    elif kind == 'closed':
        state['open'] = False
    elif kind == 'deposited':
        state['balance'] += event['amount']
    elif kind == 'withdrawn':
        state['balance'] -= event['amount']
    return state


def check_open(state):
    if not state['open']:
        raise AccountError('account is not open')


def check_amount(amount):
    if amount <= 0:
        raise AccountError('amount must be positive')


def check_funds(state, amount):
    if state['balance'] < amount:
        raise AccountError('insufficient funds')
