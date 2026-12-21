import sqlite3
import unittest

from migrate import Migration as M
from migrate import MigrationError, apply

TRIGGER = """
create table log (x);
create table t (x);
create trigger tr after insert on t begin
  insert into log values ('a;b');
  insert into log values (new.x);
end;
insert into t values (1) -- the last one; no semicolon
"""


class Hidden(unittest.TestCase):
    def setUp(self):
        self.conn = self.open()

    def open(self, **kwargs):
        conn = sqlite3.connect(':memory:', **kwargs)
        self.addCleanup(conn.close)
        return conn

    def tables(self, conn=None):
        rows = (conn or self.conn).execute("select name from sqlite_master where type = 'table'").fetchall()
        return {row[0] for row in rows}

    def bad(self, migrations, pattern='', **kwargs):
        with self.assertRaisesRegex(MigrationError, pattern) as caught:
            apply(self.conn, migrations, **kwargs)
        self.assertFalse(self.conn.in_transaction)
        return caught.exception

    def test_ready_ones_run_by_id(self):
        migrations = [M('z', ''), M('m', '', ('z',)), M('a', '', ('m',)), M('n', ''), M('10', ''), M('9', '')]
        self.assertEqual(apply(self.conn, migrations), ['10', '9', 'n', 'z', 'm', 'a'])

    def test_target(self):
        migrations = [M('a', ''), M('b', '', ('a',)), M('c', '', ('b',)), M('d', '')]
        self.assertEqual(apply(self.conn, migrations, target='b'), ['a', 'b'])
        self.assertEqual(apply(self.conn, migrations, target='b'), [])
        self.assertEqual(apply(self.conn, migrations), ['c', 'd'])

    def test_list_errors_change_nothing(self):
        self.bad([M('a', ''), M('a', '')], 'a')
        self.bad([M('a', '', ('ghost',))], 'ghost')
        self.bad([M('a', ''), M('b', '', ('c',)), M('c', '', ('b',))], 'b|c')
        self.bad([M('a', '', ('a',))], 'a')
        self.bad([M('a', '')], 'ghost', target='ghost')
        self.assertEqual(self.tables(), set())

    def test_statements(self):
        apply(self.conn, [M('1', TRIGGER)])
        self.assertEqual(self.conn.execute('select x from log').fetchall(), [('a;b',), (1,)])
        self.assertEqual(apply(self.conn, [M('1', TRIGGER), M('2', '-- nothing; here\n/* ; */'), M('3', ' ;; ')]), ['2', '3'])

    def test_transaction_control(self):
        for sql in ('commit;', 'create table q (x); COMMIT; create table r (x)', '/* c */ -- d\n begin;', 'savepoint s',
                    'end', 'release s;', 'rollback', ';commit'):
            with self.subTest(sql=sql):
                self.bad([M('1', 'create table one (x)'), M('2', sql)], '2')
                self.assertEqual(self.tables(), set())
                self.bad([M('1', ''), M('2', sql)], '2', dry_run=True)

    def test_failure(self):
        migrations = [M('1', 'create table a (x)'), M('2', 'create table b (x); insert into a values (1); bad sql'),
                      M('3', 'create table c (x)')]
        error = self.bad(migrations, '2')
        self.assertIsInstance(error.__cause__, sqlite3.Error)
        self.assertEqual(self.tables(), {'a', 'schema_history'})
        self.assertEqual(self.conn.execute('select count(*) from a').fetchone()[0], 0)
        self.assertEqual([r[0] for r in self.conn.execute('select id from schema_history')], ['1'])
        fixed = [migrations[0], M('2', 'create table b (x)'), migrations[2]]
        self.assertEqual(apply(self.conn, fixed), ['2', '3'])

    def test_rollback_conflict_clause(self):
        self.bad([M('1', 'create table u (x unique)'),
                  M('2', 'create table v (x); insert into u values (1); insert or rollback into u values (1)')], '2')
        self.assertEqual(self.tables(), {'u', 'schema_history'})

    def test_history_checks(self):
        apply(self.conn, [M('1', 'create table a (x);\ncreate table b (x)'), M('2', '')])
        self.assertEqual(apply(self.conn, [M('1', 'create table a (x);\r\ncreate table b (x)'), M('2', '')]), [])
        self.bad([M('1', 'create table a (x);\ncreate table b (x)')], '2')
        self.bad([M('1', 'changed'), M('2', ''), M('3', 'create table c (x)')], '1', target='3')
        self.bad([M('1', 'changed'), M('2', '')], '1', dry_run=True)
        self.assertNotIn('c', self.tables())

    def test_dry_run(self):
        migrations = [M('1', 'create table a (x)'), M('2', '')]
        self.assertEqual(apply(self.conn, migrations, dry_run=True), ['1', '2'])
        self.assertEqual(self.tables(), set())
        apply(self.conn, migrations, target='1')
        self.assertEqual(apply(self.conn, migrations, dry_run=True), ['2'])

    def test_connection_settings_survive(self):
        for level in (None, '', 'DEFERRED', 'IMMEDIATE', 'EXCLUSIVE'):
            with self.subTest(level=level):
                conn = self.open(isolation_level=level)
                factory = lambda cursor, row: {'row': row}
                conn.row_factory = factory
                self.assertEqual(apply(conn, [M('1', 'create table a (x); insert into a values (1)')]), ['1'])
                self.assertEqual(apply(conn, [M('1', 'create table a (x); insert into a values (1)')]), [])
                with self.assertRaises(MigrationError):
                    apply(conn, [M('1', 'create table a (x); insert into a values (1)'), M('2', 'bad')])
                self.assertEqual(conn.isolation_level, level)
                self.assertIs(conn.row_factory, factory)
                self.assertFalse(conn.in_transaction)
                conn.row_factory = None
                self.assertEqual(self.tables(conn), {'a', 'schema_history'})

    def test_open_transaction_is_refused_and_kept(self):
        self.conn.execute('create table mine (x)')
        self.conn.execute('insert into mine values (1)')
        self.assertTrue(self.conn.in_transaction)
        with self.assertRaises(MigrationError):
            apply(self.conn, [M('1', '')])
        self.assertTrue(self.conn.in_transaction)
        self.assertEqual(self.conn.execute('select count(*) from mine').fetchone()[0], 1)

    def test_history_columns(self):
        apply(self.conn, [M('1', '')])
        row = self.conn.execute('select id, checksum, applied_at from schema_history').fetchone()
        self.assertEqual(row[0], '1')
        self.assertTrue(row[1] and row[2])


if __name__ == '__main__':
    unittest.main()
