import asyncio
import unittest

from fanout import Result, run_all


class RunAllTest(unittest.IsolatedAsyncioTestCase):
    async def test_values_and_errors_in_order(self):
        boom = RuntimeError('boom')

        async def bad():
            raise boom

        async def good():
            await asyncio.sleep(0.01)
            return 1

        results = await run_all({'good': good, 'bad': bad}, limit=2)
        self.assertEqual(list(results.items()),
                         [('good', Result('ok', 1, None, 1)), ('bad', Result('error', None, boom, 1))])

    async def test_retry(self):
        calls = []

        async def flaky():
            calls.append(1)
            if len(calls) < 3:
                raise ValueError
            return 'v'

        results = await run_all({'f': flaky}, limit=1, attempts=3)
        self.assertEqual(results['f'], Result('ok', 'v', None, 3))

    async def test_timeout(self):
        results = await run_all({'slow': lambda: asyncio.sleep(5)}, limit=1, timeout=0.05)
        self.assertEqual(results['slow'], Result('timeout', None, None, 1))


if __name__ == '__main__':
    unittest.main()
