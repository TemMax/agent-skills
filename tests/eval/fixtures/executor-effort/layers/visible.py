import unittest

from layers import ConfigError, load


class LoadTest(unittest.TestCase):
    def test_inherit_and_merge(self):
        sources = {'base': {'db': {'host': 'h', 'port': 1}, 'plugins': ['a'], 'debug': True},
                   'app': {'extends': 'base', 'db': {'port': 2}, 'plugins+': ['b'], 'debug': None}}
        self.assertEqual(load('app', sources, {}), {'db': {'host': 'h', 'port': 2}, 'plugins': ['a', 'b']})

    def test_interpolation(self):
        sources = {'app': {'port': 80, 'url': 'http://${HOST:-local}:${ref:port}', 'copy': '${ref:port}'}}
        self.assertEqual(load('app', sources, {}), {'port': 80, 'url': 'http://local:80', 'copy': 80})

    def test_errors(self):
        with self.assertRaisesRegex(ConfigError, 'a -> b -> a'):
            load('a', {'a': {'extends': 'b'}, 'b': {'extends': 'a'}}, {})
        with self.assertRaisesRegex(ConfigError, 'db.url'):
            load('a', {'a': {'db': {'url': '${NOPE}'}}}, {})


if __name__ == '__main__':
    unittest.main()
