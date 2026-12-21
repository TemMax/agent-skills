import sqlite3
import unittest

from migrate import Migration, MigrationError, apply


class ApplyTest(unittest.TestCase):
    def setUp(self):
        self.conn = sqlite3.connect(':memory:')
        self.addCleanup(self.conn.close)

    def tables(self):
        return {row[0] for row in self.conn.execute("select name from sqlite_master where type = 'table'")}

    def test_order_and_history(self):
        migrations = [Migration('b', 'create table b (x);', ('c',)), Migration('c', 'create table c (x)')]
        self.assertEqual(apply(self.conn, migrations), ['c', 'b'])
        self.assertEqual(apply(self.conn, migrations), [])
        self.assertEqual(self.tables(), {'b', 'c', 'schema_history'})

    def test_a_failure_is_undone(self):
        migrations = [Migration('1', 'create table a (x);'), Migration('2', 'create table b (x); insert into nope values (1);')]
        with self.assertRaisesRegex(MigrationError, '2'):
            apply(self.conn, migrations)
        self.assertEqual(self.tables(), {'a', 'schema_history'})

    def test_changed_sql(self):
        apply(self.conn, [Migration('1', 'create table a (x);')])
        with self.assertRaisesRegex(MigrationError, '1'):
            apply(self.conn, [Migration('1', 'create table a (y);')])


if __name__ == '__main__':
    unittest.main()
