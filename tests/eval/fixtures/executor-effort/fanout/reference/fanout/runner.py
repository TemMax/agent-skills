import asyncio

from fanout.result import Result


async def run_all(jobs, *, limit, timeout=None, attempts=1, backoff=None, fail_fast=False):
    if limit < 1 or attempts < 1:
        raise ValueError('limit and attempts must be at least 1')
    results = {}
    started = dict.fromkeys(jobs, 0)
    slots = asyncio.Semaphore(limit)
    stopping = asyncio.Event()

    async def invoke(name):
        return await jobs[name]()

    async def work(name):
        for number in range(1, attempts + 1):
            if number > 1 and backoff is not None:
                await asyncio.sleep(backoff(number - 1))
            async with slots:
                if stopping.is_set():
                    return
                started[name] = number
                try:
                    value = await invoke(name)
                except asyncio.CancelledError:
                    if stopping.is_set():
                        raise
                    results[name] = Result('cancelled', attempts=number)
                    return
                except Exception as caught:
                    error = caught
                else:
                    if not stopping.is_set():
                        results[name] = Result('ok', value, attempts=number)
                    return
            if stopping.is_set():
                return
        results[name] = Result('error', error=error, attempts=attempts)
        if fail_fast:
            stopping.set()

    tasks = [asyncio.create_task(work(name)) for name in jobs]
    everything = asyncio.gather(*tasks, return_exceptions=True)
    stopped = asyncio.create_task(stopping.wait())
    rest = 'timeout'
    try:
        done, _ = await asyncio.wait({everything, stopped}, timeout=timeout, return_when=asyncio.FIRST_COMPLETED)
        if stopped in done:
            rest = 'cancelled'
    finally:
        stopping.set()
        for task in [*tasks, stopped]:
            task.cancel()
        await asyncio.gather(*tasks, stopped, return_exceptions=True)
    return {name: results.get(name) or Result(rest, attempts=started[name]) for name in jobs}
