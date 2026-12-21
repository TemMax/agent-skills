import hashlib
import re
import sqlite3
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Tuple

LEADING = re.compile(r'(?:\s+|;|--[^\n]*(?:\n|\Z)|/\*.*?(?:\*/|\Z))*', re.S)
CONTROL = {'begin', 'commit', 'end', 'rollback', 'savepoint', 'release'}
HISTORY = 'create table if not exists schema_history (id text primary key, checksum text not null, applied_at text not null)'


class MigrationError(Exception):
    pass


@dataclass(frozen=True)
class Migration:
    id: str
    sql: str
    requires: Tuple[str, ...] = ()


def _statements(sql):
    found, start = [], 0
    for at, char in enumerate(sql):
        if char == ';' and sqlite3.complete_statement(sql[start:at + 1]):
            found.append(sql[start:at + 1])
            start = at + 1
    found.append(sql[start:])
    bodies = [text[LEADING.match(text).end():] for text in found]
    return [body for body in bodies if body]


def _checksum(sql):
    return hashlib.sha256(sql.replace('\r\n', '\n').encode()).hexdigest()


def _order(by_id, target):
    if target is None:
        wanted = set(by_id)
    else:
        if target not in by_id:
            raise MigrationError(f'unknown target {target}')
        wanted, stack = set(), [target]
        while stack:
            current = stack.pop()
            if current not in wanted:
                wanted.add(current)
                stack.extend(by_id[current].requires)
    order, done = [], set()
    rest = set(by_id)
    while rest:
        ready = [i for i in rest if done.issuperset(by_id[i].requires)]
        if not ready:
            raise MigrationError('requirement cycle among ' + ', '.join(sorted(rest)))
        # the target's part keeps the smallest-id rule on its own
        chosen = min(ready, key=lambda i: (i not in wanted, i))
        rest.remove(chosen)
        done.add(chosen)
        if chosen in wanted:
            order.append(chosen)
    return order


def apply(conn, migrations, target=None, dry_run=False):
    by_id = {}
    for migration in migrations:
        if migration.id in by_id:
            raise MigrationError(f'{migration.id} occurs twice')
        by_id[migration.id] = migration
    for migration in migrations:
        for needed in migration.requires:
            if needed not in by_id:
                raise MigrationError(f'{migration.id} requires unknown {needed}')
    order = _order(by_id, target)
    statements = {}
    for migration in migrations:
        statements[migration.id] = _statements(migration.sql)
        for statement in statements[migration.id]:
            if re.match(r'\w*', statement).group().lower() in CONTROL:
                raise MigrationError(f'{migration.id}: transaction control is not allowed')
    if conn.in_transaction:
        raise MigrationError('the connection is inside a transaction')
    level, factory = conn.isolation_level, conn.row_factory
    conn.isolation_level = None
    conn.row_factory = None
    try:
        exists = conn.execute("select 1 from sqlite_master where type = 'table' and name = 'schema_history'").fetchone()
        history = dict(conn.execute('select id, checksum from schema_history').fetchall()) if exists else {}
        for done, checksum in history.items():
            if done not in by_id:
                raise MigrationError(f'{done} is applied but not in the list')
            if checksum != _checksum(by_id[done].sql):
                raise MigrationError(f'{done} was changed after it was applied')
        pending = [i for i in order if i not in history]
        if dry_run:
            return pending
        conn.execute(HISTORY)
        for current in pending:
            try:
                conn.execute('begin immediate')
                for statement in statements[current]:
                    conn.execute(statement)
                conn.execute('insert into schema_history values (?, ?, ?)',
                             (current, _checksum(by_id[current].sql), datetime.now(timezone.utc).isoformat()))
                conn.execute('commit')
            except Exception as error:
                if conn.in_transaction:
                    conn.execute('rollback')
                raise MigrationError(f'{current} failed: {error}') from error
        return pending
    finally:
        conn.isolation_level = level
        conn.row_factory = factory
