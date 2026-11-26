import asyncio
import json

import pytest

from gpi_service import library
from gpi_service.api import broadcast, make_app
from gpi_service.listen_timer import END_CLIPS, WARN_CLIPS, ListenTimer
from gpi_service.players import Players
from gpi_service.speech import Speech
from gpi_service.store import Store

from .fake_mpd import FakeMPD


class FakePlayers:
    def __init__(self):
        self.playing = True
        self.calls = []
        self.allowed = None

    async def pause(self):
        self.calls.append("pause")
        self.playing = False

    async def resume(self):
        self.calls.append("resume")
        self.playing = True

    async def fade_out(self, seconds):
        if self.playing:
            self.calls.append("fade")
            await self.pause()


class FakeSpeech:
    def __init__(self):
        self.said = []

    async def say(self, clips, language, before=None):
        if before is not None:
            await before()
        self.said.append((clips, language))

    async def stop(self):
        pass


@pytest.fixture
def store(tmp_path):
    s = Store(tmp_path / "gpi.db")
    yield s
    s.close()


def _timer(store, players=None, speech=None, sent=None, boot="boot-1", **kw):
    return ListenTimer(
        store,
        players or FakePlayers(),
        speech or FakeSpeech(),
        (sent if sent is not None else []).append,
        boot=boot,
        **kw,
    )


async def _until(condition, timeout=2.0):
    for _ in range(int(timeout / 0.01)):
        if condition():
            return
        await asyncio.sleep(0.01)
    assert condition()


async def test_alarm_warns_fades_and_plays_the_jingle(store):
    players, speech, sent = FakePlayers(), FakeSpeech(), []
    store.set_setting("language", "de")
    timer = _timer(store, players, speech, sent, warn_s=0.1)
    timer.start(0.25, "alarm")
    assert timer.message() == {"type": "timer", "state": "running", "mode": "alarm", "left": 0}
    await _until(lambda: speech.said)
    assert speech.said == [(WARN_CLIPS, "de")]
    assert players.calls == ["pause", "resume"]  # paused for the chime, then on
    await _until(lambda: len(speech.said) == 2)
    assert speech.said[1] == (END_CLIPS, "de")
    assert players.calls[2] == "fade"
    assert timer.state == "done"
    assert players.allowed()  # an alarm doesn't lock
    assert [m["state"] for m in sent] == ["running", "done"]
    timer.dismiss()
    assert timer.state == "off" and sent[-1]["state"] == "off"


async def test_short_timer_has_no_warning(store):
    speech = FakeSpeech()
    timer = _timer(store, speech=speech, warn_s=1.0)
    timer.start(0.05, "alarm")
    await _until(lambda: timer.state == "done")
    await _until(lambda: speech.said)
    assert speech.said == [(END_CLIPS, "en")]


async def test_lock_stays_across_restarts_until_cancelled(store):
    players = FakePlayers()
    timer = _timer(store, players)
    timer.start(0.02, "lock")
    await _until(lambda: timer.state == "locked")
    assert not players.allowed()
    await timer.close()

    again = _timer(store, FakePlayers())
    again.resume()
    assert again.state == "locked" and again.mode == "lock"
    again.cancel()
    assert again.state == "off"

    third = _timer(store, FakePlayers())
    third.resume()
    assert third.state == "off"


async def test_restart_in_the_same_boot_carries_on(store):
    timer = _timer(store)
    timer.start(60, "alarm")
    await timer.close()
    again = _timer(store)
    again.resume()
    assert again.state == "running" and 58 <= again.left_s() <= 60
    await again.close()


async def test_a_new_boot_locks_a_lock_timer_and_drops_an_alarm(store):
    timer = _timer(store)
    timer.start(600, "lock")
    await timer.close()
    rebooted = _timer(store, boot="boot-2")
    rebooted.resume()
    assert rebooted.state == "locked"
    rebooted.cancel()

    timer = _timer(store)
    timer.start(600, "alarm")
    await timer.close()
    rebooted = _timer(store, boot="boot-2")
    rebooted.resume()
    assert rebooted.state == "off"


async def test_starting_again_ends_a_lock(store):
    timer = _timer(store)
    timer.start(0.01, "lock")
    await _until(lambda: timer.state == "locked")
    timer.start(600, "lock")
    assert timer.state == "running"
    assert store.setting("timer_locked") == ""
    await timer.close()


async def test_cancel_stops_the_countdown(store):
    sent = []
    timer = _timer(store, sent=sent)
    timer.start(0.05, "lock")
    timer.cancel()
    await asyncio.sleep(0.1)
    assert timer.state == "off"
    assert [m["state"] for m in sent] == ["running", "off"]


# Through the API, with the real players.

SONGS = {"Fox": [(f"Fox/{n:02}.mp3", f"Chapter {n}", 600.0) for n in range(1, 3)]}


@pytest.fixture
async def env(tmp_path, aiohttp_client):
    lib = tmp_path / "library"
    (lib / "Fox").mkdir(parents=True)
    mpd = FakeMPD(SONGS)
    store = Store(tmp_path / "gpi.db")
    covers = tmp_path / "cache" / "covers"
    app = None

    def send(message):
        if app is not None:
            broadcast(app, message)

    players = Players(mpd, store, send)
    speech = Speech(tmp_path / "clips", command=["true"])
    timer = ListenTimer(store, players, speech, send, boot="b", fade_s=0.05)
    app = make_app(players, store, covers, speech=speech, timer=timer)
    await library.scan(mpd, lib, covers, store)
    await players.start()
    watcher = asyncio.create_task(players.watch())
    client = await aiohttp_client(app)
    yield mpd, store, players, timer, client
    watcher.cancel()
    await timer.close()
    store.close()


async def test_api_starts_and_cancels(env):
    mpd, store, players, timer, client = env
    info = await (await client.get("/api/timer")).json()
    assert info == {"state": "off", "mode": "alarm", "left": None, "minutes": 20, "lastMode": "alarm", "type": "timer"}
    resp = await client.post("/api/timer", json={"minutes": 15, "mode": "lock"})
    info = await resp.json()
    assert info["state"] == "running" and info["mode"] == "lock" and info["left"] == 900
    assert (info["minutes"], info["lastMode"]) == (15, "lock")
    for bad in ({"minutes": 0, "mode": "lock"}, {"minutes": 10, "mode": "nap"}, {"minutes": True, "mode": "lock"}):
        assert (await client.post("/api/timer", json=bad)).status == 400
    info = await (await client.delete("/api/timer")).json()
    assert info["state"] == "off" and info["lastMode"] == "lock"


async def test_timer_sent_on_connect(env):
    *_, client = env
    async with client.ws_connect("/api/ws") as ws:
        for _ in range(3):
            msg = await asyncio.wait_for(ws.receive_json(), 1)
            if msg["type"] == "timer":
                assert msg["state"] == "off"
                return
    raise AssertionError("no timer message")


async def test_locked_fades_out_and_blocks_playing(env):
    mpd, store, players, timer, client = env
    await players.play("Fox")
    assert mpd.state == "play"
    timer.start(0.01, "lock")
    await _until(lambda: mpd.state == "pause")
    assert timer.state == "locked"
    assert mpd.volume == 70  # back at the cap after the fade
    await players.toggle()
    await players.play("Fox", 1)
    await players.next()
    assert mpd.state == "pause"
    timer.cancel()
    await players.toggle()
    assert mpd.state == "play"


async def test_locked_says_nothing(env):
    mpd, store, players, timer, client = env
    timer.start(0.01, "lock")
    await _until(lambda: timer.state == "locked")
    resp = await client.post("/api/learn/say", data=json.dumps({"clips": ["menu"]}))
    assert resp.status == 200
