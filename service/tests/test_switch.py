from gpi_service import switch


async def test_powers_off_after_a_second_off():
    levels = iter([True] * 3 + [False] * 5 + [True] + [False] * 10)
    reads = []
    offs = []

    def level():
        reads.append(1)
        return next(levels)

    async def off():
        offs.append(len(reads))

    await switch.run(level, off, interval=0.001, off_for=0.01)
    # The short dip (5 lows) is ignored; 10 lows in a row power off.
    assert offs == [19]


async def test_stays_on_while_on():
    import asyncio

    offs = []

    async def off():
        offs.append(1)

    task = asyncio.create_task(switch.run(lambda: True, off, interval=0.001, off_for=0.01))
    await asyncio.sleep(0.05)
    assert not task.done() and offs == []
    task.cancel()
