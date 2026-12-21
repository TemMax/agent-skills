The account service in `ledger/` loses and duplicates money. Find and fix the causes; keep the public names and signatures. The reports from production:

1. After an account passes some number of events its balance is wrong, although the stored events are right.
2. A transfer to a closed account takes the money from the sender and gives it to nobody.
3. A deposit that was refused (for example because the account was not open yet) can never be repeated with the same `request_id`: the second call returns quietly and nothing is stored.
4. Two services sharing one store sometimes both succeed with a change based on the same old state.

Required behaviour after the fix:
- The state of an account always equals the replay of all its events from the first one, whether or not a snapshot was used.
- `transfer` stores both events or none. `EventStore.append_many(batches)` takes a list of `(stream, expected_version, events)` and checks every expected version before storing anything. Transferring to the same account raises `AccountError`.
- `EventStore.append` and `append_many` raise `Conflict` unless the expected version equals the current number of events of the stream.
- A command with a `request_id` that already succeeded, in any service on the same store, changes nothing and returns quietly; one that failed can be repeated. A `request_id` is per account: the same id on another account is another command. For `transfer` it belongs to the sending account.
- On `Conflict` a service command reloads the state and tries again, at most 3 attempts in all, then lets `Conflict` out. Business rules are checked again on every attempt.
- A caller that changes a list or dict it got from the store or passed to it does not change what is stored.
