import asyncio
import time
import unittest

from fanout import Result, run_all


class Hidden(unittest.IsolatedAsyncioTestCase):
    async def asyncTearDown(self):
        others = [t for t in asyncio.all_tasks() if t is not asyncio.current_task() and not t.done()]
        self.assertEqual(others, [])

    async def test_limit_is_reached_and_never_passed(self):
        state = {'now': 0, 'peak': 0}

        async def job():
            state['now'] += 1
            state['peak'] = max(state['peak'], state['now'])
            await asyncio.sleep(0.02)
            state['now'] -= 1

        await run_all({i: job for i in range(9)}, limit=3)
        self.assertEqual(state['peak'], 3)

    async def test_backoff_frees_the_place_and_gets_its_number(self):
        order, waits = [], []

        async def flaky():
            order.append('flaky')
            if order.count('flaky') < 3:
                raise ValueError

        async def other():
            order.append('other')

        def backoff(n):
            waits.append(n)
            return 0.05

        results = await run_all({'f': flaky, 'o': other}, limit=1, attempts=3, backoff=backoff)
        self.assertEqual(waits, [1, 2])
        self.assertEqual(order, ['flaky', 'other', 'flaky', 'flaky'])
        self.assertEqual(results['f'].attempts, 3)

    async def test_self_cancelled_job(self):
        calls = []

        async def quits():
            calls.append(1)
            raise asyncio.CancelledError

        async def good():
            await asyncio.sleep(0.02)
            return 1

        results = await run_all({'q': quits, 'g': good}, limit=2, attempts=3)
        self.assertEqual(results, {'q': Result('cancelled', None, None, 1), 'g': Result('ok', 1, None, 1)})
        self.assertEqual(len(calls), 1)

    async def test_own_timeout_error_is_an_error(self):
        error = asyncio.TimeoutError()

        async def job():
            raise error

        results = await run_all({'j': job}, limit=1, timeout=5, attempts=2)
        self.assertEqual(results['j'], Result('error', None, error, 2))

    async def test_timeout_waits_for_cleanup_and_covers_every_state(self):
        cleaned = []

        async def slow():
            try:
                await asyncio.sleep(5)
            finally:
                await asyncio.sleep(0.05)
                cleaned.append(1)

        async def fast():
            return 1

        async def bad():
            raise ValueError

        started = time.monotonic()
        results = await run_all({'fast': fast, 'bad': bad, 'slow': slow, 'waiting': fast}, limit=1, timeout=0.1,
                                attempts=2, backoff=lambda n: 5)
        self.assertLess(time.monotonic() - started, 2)
        self.assertEqual(cleaned, [1])
        self.assertEqual(results['fast'], Result('ok', 1, None, 1))
        self.assertEqual(results['bad'], Result('timeout', None, None, 1))
        self.assertEqual(results['slow'], Result('timeout', None, None, 1))
        self.assertEqual(results['waiting'], Result('timeout', None, None, 0))

    async def test_value_after_cancellation_is_still_a_timeout(self):
        async def stubborn():
            try:
                await asyncio.sleep(5)
            except asyncio.CancelledError:
                return 'late'

        async def raises_late():
            try:
                await asyncio.sleep(5)
            except asyncio.CancelledError:
                raise ValueError

        results = await run_all({'s': stubborn, 'r': raises_late}, limit=2, timeout=0.05, attempts=3)
        self.assertEqual(results, {'s': Result('timeout', None, None, 1), 'r': Result('timeout', None, None, 1)})

    async def test_fail_fast(self):
        calls = []

        async def bad():
            calls.append(1)
            await asyncio.sleep(0.01)
            raise ValueError

        async def slow():
            await asyncio.sleep(5)

        async def fast():
            return 1

        results = await run_all({'fast': fast, 'bad': bad, 'slow': slow, 'late': fast}, limit=2, attempts=2,
                                fail_fast=True, backoff=lambda n: 0)
        self.assertEqual(len(calls), 2)
        self.assertEqual(results['fast'].status, 'ok')
        self.assertEqual((results['bad'].status, results['bad'].attempts), ('error', 2))
        self.assertEqual(results['slow'].status, 'cancelled')

    async def test_outer_cancellation(self):
        cleaned = []

        async def slow():
            try:
                await asyncio.sleep(5)
            finally:
                await asyncio.sleep(0.03)
                cleaned.append(1)

        task = asyncio.create_task(run_all({'a': slow, 'b': slow, 'c': slow}, limit=2, timeout=9))
        await asyncio.sleep(0.05)
        task.cancel()
        with self.assertRaises(asyncio.CancelledError):
            await task
        self.assertEqual(cleaned, [1, 1])

    async def test_synchronous_failure_and_plain_awaitables(self):
        error = RuntimeError('early')

        def broken():
            raise error

        def future():
            result = asyncio.get_running_loop().create_future()
            result.set_result(4)
            return result

        results = await run_all({'b': broken, 'f': future}, limit=1)
        self.assertEqual(results, {'b': Result('error', None, error, 1), 'f': Result('ok', 4, None, 1)})

    async def test_arguments_and_empty(self):
        self.assertEqual(await run_all({}, limit=1, timeout=1), {})
        for kwargs in ({'limit': 0}, {'limit': 1, 'attempts': 0}):
            with self.assertRaises(ValueError):
                await run_all({}, **kwargs)


if __name__ == '__main__':
    unittest.main()
