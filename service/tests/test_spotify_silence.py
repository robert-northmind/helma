"""Spotify plays without a sound (spotify_stall.py): Soloist is restarted
and the item plays on from where there last was sound."""

import asyncio

import pytest

from gpi_service import spotify
from gpi_service.spotify_stall import StallWatch, has_sound

from .test_spotify import _settle, env  # noqa: F401 (fixture)


def stream(corked="no", waiting=1776598, binary="soloist"):
    return f'Sink Input #1\n\tCorked: {corked}\n\tBuffer Latency: {waiting} usec\n\tSink Latency: 192111 usec\n\tapplication.process.binary = "{binary}"\n'


GOOD, EMPTY = stream(), stream(waiting=0)


def test_has_sound():
    assert has_sound(GOOD)
    assert not has_sound(EMPTY)
    assert not has_sound(stream(corked="yes", waiting=26059863))
    assert not has_sound(stream(binary="mpd")), "Soloist has no stream"
    assert has_sound(stream(binary="mpd", waiting=0) + GOOD)


@pytest.fixture
async def silence(env, monkeypatch):  # noqa: F811
    monkeypatch.setattr(spotify, "GONE_TIMEOUT", 0.3)
    monkeypatch.setattr(spotify, "BACK_TIMEOUT", 0.3)
    return Rig(*env[:4])


class Rig:
    def __init__(self, players, soloist, mpd, store):
        self.players, self.soloist, self.store = players, soloist, store
        self.now, self.streams, self.code = 0.0, GOOD, 0
        self.restarts, self.internet, self.comes_back, self.cures = 0, True, True, True
        self.meanwhile = None  # done while Soloist is away
        self.watch = StallWatch(players.spotify, self.pactl, clock=lambda: self.now, restart=self.restart, online=self.online)

    async def pactl(self, *args):
        return (self.code, self.streams if args == ("list", "sink-inputs") else "")

    async def online(self):
        return self.internet

    async def restart(self):
        self.restarts += 1
        s = self.soloist
        s.drop()
        # The real one comes back with the item loaded, paused where it
        # thinks it was.
        s.state = "paused" if s.context_now else "idle"
        s.ms += 5000
        asyncio.get_running_loop().create_task(self.back())
        return True

    async def back(self):
        await asyncio.sleep(0.1)
        if self.meanwhile:
            await self.meanwhile()
        if self.comes_back:
            if self.cures:
                self.streams = GOOD
            self.soloist.connected = self.soloist.logged_in = True
            self.soloist._report()

    async def looks(self, count, at=None):
        """`count` looks 5 s apart, the position moving on from `at`."""
        for n in range(count):
            if at is not None:
                self.soloist.at(at + 5 * n)
            await self.watch.listen()
            self.now += 5

    def shown(self):
        state = self.players.state()
        return state["itemId"], state["trackIndex"], state["position"], state["playing"]


async def test_plays_on_from_where_there_was_sound(silence, caplog):
    await silence.players.play("fox", 1)
    await silence.looks(3, at=100)
    silence.streams = EMPTY
    await silence.looks(3, at=115)
    assert silence.restarts == 0, "not before 15 s"
    await silence.looks(1, at=130)
    assert silence.restarts == 1
    assert silence.shown() == ("fox", 1, 110.0, True)
    assert silence.soloist.vol == 70, "no longer muted"
    assert "no sound for 15 s while playing" in caplog.text


async def test_silent_from_the_start(silence):
    """As on 2026-12-23: another item had sound before."""
    await silence.players.play("mix")
    await silence.looks(2, at=50)
    await silence.players.play("fox", 2)
    silence.streams = EMPTY
    await silence.looks(4, at=3)
    assert silence.restarts == 1 and silence.shown() == ("fox", 2, 3.0, True)


async def test_corked_or_missing_stream(silence):
    await silence.players.play("fox")
    silence.streams = stream(corked="yes")
    await silence.looks(4)
    assert silence.restarts == 1
    silence.now += 1000
    silence.streams = ""
    await silence.looks(4)
    assert silence.restarts == 2


async def test_no_restart_when_it_would_be_wrong(silence):
    await silence.players.play("fox")
    silence.streams = EMPTY
    await silence.looks(2)
    silence.streams = GOOD
    await silence.looks(1)
    silence.streams = EMPTY
    await silence.looks(3)
    assert silence.restarts == 0, "a short gap"
    silence.streams, silence.code = "", 1
    await silence.looks(6)
    assert silence.restarts == 0, "PulseAudio didn't answer"
    silence.streams, silence.code, silence.internet = EMPTY, 0, False
    await silence.looks(6)
    assert silence.restarts == 0, "offline"
    silence.internet = True
    await silence.looks(1)
    assert silence.restarts == 1


async def test_loading_gets_more_time(silence):
    await silence.players.play("fox")
    silence.streams, silence.soloist.state = "", "buffering"
    silence.soloist._report()
    await silence.looks(8)
    assert silence.restarts == 0
    await silence.looks(1)
    assert silence.restarts == 1


async def test_restarts_that_dont_help_get_rarer(silence):
    silence.cures = False
    await silence.players.play("fox")
    silence.streams = EMPTY
    await silence.looks(24)  # 2 minutes
    assert silence.restarts == 1
    await silence.looks(12)  # 3 minutes
    assert silence.restarts == 2
    await silence.looks(36)  # 6 minutes: 4 between them now
    assert silence.restarts == 2
    silence.streams = GOOD
    await silence.looks(14)
    silence.streams = EMPTY
    await silence.looks(4)
    assert silence.restarts == 3, "it had helped: right away again"


@pytest.mark.parametrize("how", ["toggle", "pause"])
async def test_a_pause_meanwhile_counts(silence, how):
    p = silence.players
    await p.play("fox", 1)
    await silence.looks(1, at=40)
    silence.streams = EMPTY

    async def pause():
        assert p.state()["playing"] and p.state()["starting"]
        await getattr(p, how)()

    silence.meanwhile = pause
    await silence.looks(4)
    assert silence.shown() == ("fox", 1, 40.0, False) and silence.soloist.state != "playing"
    await p.toggle()
    assert silence.shown() == ("fox", 1, 40.0, True)


async def test_playing_a_local_item_meanwhile_counts(silence):
    p = silence.players
    await p.play("fox", 1)
    await silence.looks(1, at=40)
    silence.streams = EMPTY
    silence.meanwhile = lambda: p.play("Songs")
    await silence.looks(4)
    await _settle()
    assert p.state()["itemId"] == "Songs" and silence.soloist.state != "playing"
    assert silence.store.resume("fox") == (1, 40.0)


async def test_soloist_doesnt_come_back(silence):
    await silence.players.play("fox", 1)
    await silence.looks(1, at=40)
    silence.streams, silence.comes_back = EMPTY, False
    await silence.looks(4)
    assert silence.shown() == ("fox", 1, 40.0, False)
    assert silence.store.resume("fox") == (1, 40.0) and not silence.players.spotify.busy


async def test_a_cast_that_isnt_ours_only_stops(silence):
    silence.soloist.cast("spotify:album:other")
    await _settle()
    silence.streams = EMPTY
    await silence.looks(4)
    assert silence.restarts == 1 and silence.players.state()["playing"] is False
    assert not silence.players.spotify.busy
