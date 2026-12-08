import asyncio

from gpi_service.status import Status, bars

WIRELESS = "Inter-| sta-|   Quality\n face | tus | link level noise\n wlan0: 0000   61.  {dbm}.  -256        0 \n"


def _make(tmp_path, nm: dict, dbm=-49, synced=False):
    """`nm` maps an nmcli subcommand ("device"/"connection") to its output."""
    tmp_path.mkdir(parents=True, exist_ok=True)
    (tmp_path / "wireless").write_text(WIRELESS.format(dbm=dbm))
    run_dir = tmp_path / "run" / "systemd" / "timesync"
    run_dir.mkdir(parents=True)
    if synced:
        (run_dir / "synchronized").touch()
    sent = []

    async def run(*args):
        return nm.get(args[2])

    status = Status(sent.append, run=run, wireless=tmp_path / "wireless", synced=run_dir / "synchronized")
    return status, sent


def test_bars():
    assert [bars(d) for d in (None, -40, -55, -60, -70, -80)] == [0, 4, 4, 3, 2, 1]


async def test_connected_sends_only_changes(tmp_path):
    status, sent = _make(tmp_path, {"device": "GENERAL.STATE:100 (connected)\n"}, dbm=-62, synced=True)
    await status.check()
    await status.check()
    assert sent == [{"type": "status", "wifi": "connected", "bars": 3, "clock": True, "audio": "speaker"}]


async def test_searching_disconnected_and_off(tmp_path):
    saved = "802-11-wireless:yes\nloopback:no\n"
    for nm, wifi in [
        ({"device": "GENERAL.STATE:50 (connecting (configuring))\n"}, "searching"),
        ({"device": "GENERAL.STATE:30 (disconnected)\n", "connection": saved}, "searching"),
        ({"device": "GENERAL.STATE:30 (disconnected)\n", "connection": "loopback:no\n"}, "disconnected"),
        ({"device": "GENERAL.STATE:20 (unavailable)\n"}, "off"),
        ({}, "off"),  # no nmcli
    ]:
        status, _ = _make(tmp_path / wifi / str(len(nm)), nm)
        await status.check()
        assert (status.wifi, status.bars, status.clock) == (wifi, 0, False)


async def test_checks_only_while_active_and_on_wake(tmp_path):
    status, sent = _make(tmp_path, {"device": "GENERAL.STATE:100 (connected)\n"})
    status.every = 60
    on = False
    task = asyncio.create_task(status.run(lambda: on))
    await asyncio.sleep(0.01)
    assert sent == []
    on = True
    status.wake()
    await asyncio.sleep(0.01)
    assert sent[-1]["wifi"] == "connected"
    task.cancel()


async def test_utc_offset_is_sent_once_a_zone_is_picked(tmp_path):
    status, sent = _make(tmp_path, {"device": "GENERAL.STATE:100 (connected)\n"}, dbm=-62, synced=True)
    offset = [None]
    status._utc_offset = lambda: offset[0]
    await status.check()
    assert "utcOffset" not in sent[-1]
    offset[0] = 60
    await status.check()
    assert sent[-1]["utcOffset"] == 60
