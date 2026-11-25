import subprocess
import sys
from pathlib import Path

from gpi_service.api import make_app
from gpi_service.parent_pin import ParentPin, Wait, hash_pin, matches, wait_after
from gpi_service.player import Player
from gpi_service.store import Store

SERVICE = Path(__file__).resolve().parent.parent


class Clock:
    def __init__(self):
        self.now = 1000.0

    def __call__(self):
        return self.now


def test_hash_and_waits():
    stored = hash_pin("1234")
    assert "1234" not in stored
    assert matches(stored, "1234")
    assert not matches(stored, "4321")
    assert not matches("garbage", "1234")
    assert [wait_after(n) for n in range(7)] == [0, 0, 0, 30, 60, 120, 240]
    assert wait_after(20) == 15 * 60


async def test_set_check_and_wait(tmp_path):
    store = Store(tmp_path / "gpi.db")
    clock = Clock()
    pin = ParentPin(store, clock)
    assert not pin.is_set()
    for bad in ("", "123", "12345", "abcd", "١٢٣٤"):
        try:
            await pin.set(bad)
            raise AssertionError(bad)
        except ValueError:
            pass
    assert await pin.set("2580")
    assert pin.is_set() and store.setting("parent_pin").startswith("pbkdf2") and "2580" not in store.setting("parent_pin").split("$")
    assert await pin.check("2580")

    # Three free tries, then 30 s, then 60 s.
    for _ in range(3):
        assert not await pin.check("0000")
    assert pin.wait_s() == 30
    try:
        await pin.check("2580")
        raise AssertionError("should wait")
    except Wait as w:
        assert w.seconds == 30
    clock.now += 30
    assert not await pin.check("1111")
    assert pin.wait_s() == 60

    # The count survives a restart; the wait starts again from it.
    restarted = ParentPin(store, clock)
    assert restarted.wait_s() == 60
    clock.now += 60
    assert await restarted.check("2580")
    assert restarted.wait_s() == 0 and store.setting("parent_pin_fails") == "0"

    # Changing it needs the current one; a wrong one counts.
    assert not await restarted.set("1357", current="0000")
    assert store.setting("parent_pin_fails") == "1"
    assert await restarted.set("1357", current="2580")
    assert await restarted.check("1357")
    store.close()


def test_reset_from_the_command_line(tmp_path):
    store = Store(tmp_path / "gpi.db")
    store.set_setting("parent_pin", hash_pin("1234"))
    store.set_setting("parent_pin_fails", "7")
    store.close()
    out = subprocess.run(
        [sys.executable, "-m", "gpi_service.parent_pin", "--data", str(tmp_path), "reset"],
        cwd=SERVICE, capture_output=True, text=True, check=True,
    )
    assert "reset" in out.stdout
    store = Store(tmp_path / "gpi.db")
    assert store.setting("parent_pin") == "" and store.setting("parent_pin_fails") == "0"
    store.close()


async def test_api(tmp_path, aiohttp_client):
    store = Store(tmp_path / "gpi.db")
    client = await aiohttp_client(make_app(Player(None, store, lambda m: None), store, tmp_path))
    assert await (await client.get("/api/parent-pin")).json() == {"set": False, "wait": 0}
    assert (await client.post("/api/parent-pin/check", json={"pin": "1234"})).status == 400
    for bad in ({"pin": "12"}, {"pin": 1234}, ["1234"]):
        assert (await client.post("/api/parent-pin", json=bad)).status == 400
    resp = await client.post("/api/parent-pin", json={"pin": "1234"})
    assert await resp.json() == {"ok": True, "wait": 0}
    assert await (await client.get("/api/parent-pin")).json() == {"set": True, "wait": 0}
    assert await (await client.post("/api/parent-pin/check", json={"pin": "1234"})).json() == {"ok": True, "wait": 0}
    for _ in range(2):
        assert await (await client.post("/api/parent-pin/check", json={"pin": "9999"})).json() == {"ok": False, "wait": 0}
    assert await (await client.post("/api/parent-pin/check", json={"pin": "9999"})).json() == {"ok": False, "wait": 30}
    assert await (await client.post("/api/parent-pin/check", json={"pin": "1234"})).json() == {"ok": False, "wait": 30}
    resp = await client.post("/api/parent-pin", json={"pin": "5555", "current": "1234"})
    assert await resp.json() == {"ok": False, "wait": 30}
    store.close()
