import asyncio
import json

import pytest
from PIL import Image

from gpi_service import library
from gpi_service.api import broadcast, make_app
from gpi_service.player import Player
from gpi_service.screen import Screen
from gpi_service.store import Store

from .fake_mpd import FakeMPD

SONGS = {
    "Fox": [(f"Fox/{n:02}.m4b", f"Chapter {n}", 600.0) for n in range(1, 4)],
    "Songs": [(f"Songs/{n:02}.mp3", f"Song {n}", 120.0) for n in range(1, 3)],
}


@pytest.fixture
async def env(tmp_path, aiohttp_client):
    lib = tmp_path / "library"
    (lib / "Fox").mkdir(parents=True)
    (lib / "Songs").mkdir()
    Image.new("RGB", (1000, 800), "red").save(lib / "Fox" / "cover.jpg")
    (lib / "Songs" / "item.json").write_text(json.dumps({"title": "Morning Songs"}))

    mpd = FakeMPD(SONGS)
    store = Store(tmp_path / "gpi.db")
    covers = tmp_path / "cache" / "covers"
    app = None
    player = Player(mpd, store, lambda m: app and broadcast(app, m))
    app = make_app(player, store, covers)
    await library.scan(mpd, lib, covers, store)
    await player.start()
    watcher = asyncio.create_task(player.watch())
    client = await aiohttp_client(app)
    yield mpd, store, player, client, app, tmp_path
    watcher.cancel()
    store.close()


async def _settle():
    for _ in range(5):
        await asyncio.sleep(0)


async def _until(condition, timeout=2.0):
    """For commands sent over the WebSocket: wait until they took effect."""
    for _ in range(int(timeout / 0.01)):
        if condition():
            return
        await asyncio.sleep(0.01)
    assert condition()


async def _next_state(ws, until=lambda s: True):
    while True:
        msg = await asyncio.wait_for(ws.receive_json(), 1)
        if msg["type"] == "state" and until(msg):
            return msg


async def test_library_and_covers(env):
    _, _, _, client, _, tmp_path = env
    items = await (await client.get("/api/library")).json()
    assert [(i["id"], i["title"], i["kind"], i["trackCount"]) for i in items] == [
        ("Fox", "Fox", "audiobook", 3),
        ("Songs", "Morning Songs", "album", 2),
    ]
    assert items[0]["cover"].startswith("/covers/Fox.jpg?v=") and items[1]["cover"] is None
    assert (items[0]["resumeTrack"], items[0]["resumeTrackTitle"], items[0]["resumePosition"]) == (
        0,
        "Chapter 1",
        0,
    )
    resp = await client.get(items[0]["cover"])
    assert resp.status == 200
    with Image.open(tmp_path / "cache" / "covers" / "Fox.jpg") as img:
        assert img.size == (240, 240)
    assert (await client.get("/covers/..%2Fgpi.db.jpg")).status == 404


async def test_theme_is_stored(env):
    _, store, _, client, _, _ = env
    assert await (await client.get("/api/theme")).json() == {"theme": "pocket"}
    assert (await client.post("/api/theme", json={"theme": "cassette"})).status == 200
    assert store.setting("theme") == "cassette"
    assert await (await client.get("/api/theme")).json() == {"theme": "cassette"}
    assert (await client.post("/api/theme", json={"theme": "neon"})).status == 400
    assert store.setting("theme") == "cassette"


async def test_language_is_stored(env):
    _, store, _, client, _, _ = env
    assert await (await client.get("/api/language")).json() == {"language": "en"}
    assert (await client.post("/api/language", json={"language": "sv"})).status == 200
    assert store.setting("language") == "sv"
    assert await (await client.get("/api/language")).json() == {"language": "sv"}
    assert (await client.post("/api/language", json={"language": "fr"})).status == 400
    assert store.setting("language") == "sv"


async def test_theme_kept_in_look_file(tmp_path, aiohttp_client):
    store = Store(tmp_path / "gpi.db")
    look = tmp_path / "look.env"
    app = make_app(Player(FakeMPD({}), store, lambda m: None), store, tmp_path, look_file=look)
    assert look.read_text() == "GPI_LOOK=pocket\n"  # written at start
    client = await aiohttp_client(app)
    assert (await client.post("/api/theme", json={"theme": "book"})).status == 200
    assert look.read_text() == "GPI_LOOK=book\n"
    assert (await client.post("/api/theme", json={"theme": "neon"})).status == 400
    assert look.read_text() == "GPI_LOOK=book\n"
    store.close()


async def test_starts_idle_with_volume_cap(env):
    mpd, _, player, client, _, _ = env
    assert mpd.state == "stop" and mpd.volume == 70
    ws = await client.ws_connect("/api/ws")
    state = await _next_state(ws)
    assert state["itemId"] is None and not state["playing"]
    await mpd.setvol(100)  # e.g. another client
    await _settle()
    assert mpd.volume == 70


async def test_max_volume_is_stored_and_applied(env):
    mpd, store, player, client, _, _ = env
    assert await (await client.get("/api/max-volume")).json() == {
        "active": "speaker", "speaker": 70, "headphones": 50, "bluetooth": 50, "inUse": "speaker"
    }
    assert (await client.post("/api/max-volume", json={"speaker": 60})).status == 200
    assert store.setting("volume_cap") == "60" and mpd.volume == 60
    assert (await client.post("/api/max-volume", json={"speaker": 90})).status == 200
    assert mpd.volume == 90, "also up: the wheel is the only volume control"
    # Headphones on the jack: their own cap, once a parent says they're in.
    assert (await client.post("/api/max-volume", json={"headphones": 40})).status == 200
    assert mpd.volume == 90, "the speaker is in use"
    answer = await client.post("/api/max-volume", json={"active": "headphones"})
    assert await answer.json() == {
        "active": "headphones", "speaker": 90, "headphones": 40, "bluetooth": 50, "inUse": "headphones"
    }
    assert mpd.volume == 40
    await mpd.setvol(100)
    await _settle()
    assert mpd.volume == 40
    assert (await client.post("/api/max-volume", json={"active": "speaker", "headphones": 30})).status == 200
    assert mpd.volume == 90
    for bad in ({}, {"speaker": 9}, {"headphones": 101}, {"speaker": 55.5}, {"speaker": "60"}, {"speaker": True}):
        assert (await client.post("/api/max-volume", json=bad)).status == 400
    for bad in ({"active": "bluetooth"}, {"percent": 50}, {"speaker": 50, "headphones": None}, {"bluetooth": 5}, [50]):
        assert (await client.post("/api/max-volume", json=bad)).status == 400
    limits = {"active": "speaker", "speaker": 90, "headphones": 30, "bluetooth": 50, "inUse": "speaker"}
    assert await (await client.get("/api/max-volume")).json() == limits
    # While the sound goes to Bluetooth (audio.py), its own cap applies.
    assert (await client.post("/api/max-volume", json={"bluetooth": 35})).status == 200
    assert mpd.volume == 90
    store.audio_route = "bluetooth"
    await player.apply_volume_cap()
    assert mpd.volume == 35
    assert (await (await client.get("/api/max-volume")).json())["inUse"] == "bluetooth"
    store.audio_route = "speaker"
    store.set_setting("volume_cap", "loud")
    store.set_setting("volume_output", "moon")
    assert await (await client.get("/api/max-volume")).json() == {
        "active": "speaker", "speaker": 70, "headphones": 30, "bluetooth": 35, "inUse": "speaker"
    }


async def test_play_skip_resume(env):
    mpd, store, player, client, _, _ = env
    ws = await client.ws_connect("/api/ws")
    await _next_state(ws)

    await ws.send_json({"type": "play", "itemId": "Fox"})
    state = await _next_state(ws, lambda s: s["playing"])
    assert (state["itemId"], state["trackIndex"], state["trackTitle"]) == ("Fox", 0, "Chapter 1")

    await ws.send_json({"type": "next"})
    state = await _next_state(ws)
    assert state["trackIndex"] == 1, "one state per change, no duplicates"
    mpd.advance(42)
    await ws.send_json({"type": "toggle"})
    state = await _next_state(ws)
    assert not state["playing"] and state["position"] == pytest.approx(42)
    assert store.resume("Fox") == (1, pytest.approx(42))
    fox = (await (await client.get("/api/library")).json())[0]
    assert (fox["resumeTrack"], fox["resumeTrackTitle"]) == (1, "Chapter 2")
    assert fox["resumePosition"] == pytest.approx(42)

    # Another item, then back: Fox resumes at chapter 2, 0:42.
    await ws.send_json({"type": "play", "itemId": "Songs"})
    await _until(lambda: mpd.queue == ["Songs/01.mp3", "Songs/02.mp3"])
    await ws.send_json({"type": "play", "itemId": "Fox"})
    await _until(lambda: (mpd.song, mpd.elapsed, mpd.state) == (1, 42, "play"))


async def test_tracks_and_playing_a_picked_one(env):
    mpd, _, _, client, _, _ = env
    tracks = await (await client.get("/api/items/Songs/tracks")).json()
    assert tracks == [{"title": "Song 1", "duration": 120.0}, {"title": "Song 2", "duration": 120.0}]
    assert (await client.get("/api/items/Nope/tracks")).status == 404

    ws = await client.ws_connect("/api/ws")
    await _next_state(ws)
    await ws.send_json({"type": "play", "itemId": "Fox", "track": 2})
    state = await _next_state(ws, lambda s: s["playing"])
    assert (state["itemId"], state["trackIndex"]) == ("Fox", 2)
    mpd.advance(30)
    # Loaded already, even paused: plays the picked one from its start.
    await ws.send_json({"type": "toggle"})
    await _until(lambda: mpd.state == "pause")
    await ws.send_json({"type": "play", "itemId": "Fox", "track": 0})
    await _until(lambda: (mpd.song, mpd.elapsed, mpd.state) == (0, 0, "play"))
    await ws.send_json({"type": "play", "itemId": "Fox", "track": 9})  # ignored
    await ws.send_json({"type": "play", "itemId": "Songs", "track": 1})
    await _until(lambda: mpd.queue[0] == "Songs/01.mp3" and (mpd.song, mpd.elapsed) == (1, 0))


async def test_finishing_an_item_rewinds_it(env):
    mpd, store, player, *_ = env
    await player.play("Songs")
    await _settle()
    await mpd.finish_song()
    await _settle()
    await mpd.finish_song()  # past the last song: MPD stops
    await _settle()
    assert store.resume("Songs") == (0, 0.0)


async def test_output_error_keeps_resume(env):
    mpd, store, player, *_ = env
    store.save_resume("Fox", 2, 100.0)
    await player.play("Fox")
    await _settle()
    mpd.fail_output()
    await _settle()
    assert store.resume("Fox") == (2, 100.0)
    assert mpd.error is None, "error cleared for the next try"


async def test_stop_without_mpd_saves_extrapolated_position(env):
    mpd, store, player, *_ = env
    await player.play("Songs")
    await _settle()
    mpd.advance(30)
    await player._refresh()
    player._status_at -= 5  # 5 s later MPD is gone
    mpd.connected = False
    await player.stop()
    track, position = store.resume("Songs")
    assert track == 0 and position == pytest.approx(35, abs=0.5)


async def test_shutdown_closes_ui_sockets(env):
    *_, client, app, _ = env
    ws = await client.ws_connect("/api/ws")
    await _next_state(ws)
    await asyncio.wait_for(app.shutdown(), 1)
    msg = await asyncio.wait_for(ws.receive(), 1)
    assert msg.type.name in ("CLOSE", "CLOSED")


async def test_previous_restarts_late_track(env):
    mpd, _, player, *_ = env
    await player.play("Fox")
    await mpd.next()
    await _settle()
    mpd.advance(10)
    await player._refresh()
    await player.previous()
    assert (mpd.song, mpd.elapsed) == (1, 0)
    await player._refresh()
    await player.previous()
    assert mpd.song == 0


async def test_button_broadcast(env):
    *_, client, app, _ = env
    ws = await client.ws_connect("/api/ws")
    await _next_state(ws)
    broadcast(app, {"type": "button", "action": "home"})
    assert await asyncio.wait_for(ws.receive_json(), 1) == {"type": "button", "action": "home"}


async def test_rescan_keeps_resume_and_drops_removed_items(tmp_path):
    store = Store(tmp_path / "gpi.db")
    mpd = FakeMPD(SONGS)
    await library.scan(mpd, tmp_path, tmp_path / "covers", store)
    store.save_resume("Fox", 2, 30.0)
    mpd.songs = {"Fox": SONGS["Fox"]}
    await library.scan(mpd, tmp_path, tmp_path / "covers", store)
    assert [i.id for i in store.items()] == ["Fox"]
    assert store.resume("Fox") == (2, 30.0)
    store.close()


async def test_hold_seek_stays_in_track(env):
    mpd, _, player, *_ = env
    await player.play("Fox")
    await _settle()
    await player.seek_by(30)
    assert mpd.elapsed == 30
    await player._refresh()
    await player.seek_by(-100)
    assert mpd.elapsed == 0
    await player._refresh()
    await player.seek_by(10_000)
    assert mpd.elapsed == 599  # 1 s before the end of the 600 s chapter
    assert mpd.song == 0


async def test_restart_cues_last_played_without_playing(env):
    mpd, store, player, *_ = env
    await player.play("Songs")
    await _settle()
    mpd.advance(50)
    await player.toggle()  # pause saves 0:50
    await _settle()

    restarted = Player(mpd, store, lambda m: None)
    await restarted.start()
    state = restarted.state()
    assert (state["itemId"], state["position"], state["playing"]) == ("Songs", 50, False)
    assert state["duration"] == 120 and mpd.state == "stop" and mpd.queue == []
    await restarted.toggle()  # A / Start resumes the cued item
    assert (mpd.queue[0], mpd.elapsed, mpd.state) == ("Songs/01.mp3", 50, "play")


async def test_commands_wait_for_mpd(tmp_path):
    """At boot the API answers before MPD is connected; commands wait."""
    store = Store(tmp_path / "gpi.db")
    mpd = FakeMPD(SONGS)
    await library.scan(mpd, tmp_path, tmp_path / "covers", store)
    player = Player(None, store, lambda m: None)
    assert player.state()["itemId"] is None
    pending = asyncio.create_task(player.play("Fox"))
    await _settle()
    assert not pending.done()
    player.mpd = mpd
    await player.start()
    await asyncio.wait_for(pending, 1)
    assert (mpd.queue[0], mpd.state) == ("Fox/01.m4b", "play")
    store.close()


async def test_screen_sleeps_and_first_press_only_wakes():
    sent = []
    screen = Screen(0.05, sent.append)
    assert screen.button("a", True) and screen.button("a", False)
    await asyncio.sleep(0.1)
    assert sent == [{"type": "screen", "on": False}]
    # The waking press and its release are swallowed; the next press passes.
    assert not screen.button("left", True)
    assert sent[-1] == {"type": "screen", "on": True}
    assert not screen.button("left", False)
    assert screen.button("left", True) and screen.button("left", False)
    # Presses restart the timer.
    for _ in range(3):
        await asyncio.sleep(0.03)
        screen.button("b", True)
    assert screen.on
    screen.close()


async def test_screen_never_sleeps_at_zero():
    sent = []
    screen = Screen(0, sent.append)
    await asyncio.sleep(0.05)
    assert screen.on and not sent and screen.button("a", True)


async def test_screen_state_sent_on_connect(tmp_path, aiohttp_client):
    store = Store(tmp_path / "gpi.db")
    assert store.setting("screen_sleep_s") == "120"
    screen = Screen(0, lambda m: None)
    screen.on = False
    app = make_app(Player(None, store, lambda m: None), store, tmp_path, screen)
    ws = await (await aiohttp_client(app)).ws_connect("/api/ws")
    assert (await ws.receive_json())["type"] == "state"
    assert await ws.receive_json() == {"type": "screen", "on": False}
    store.close()


async def test_screen_sleep_is_stored_and_applied(tmp_path, aiohttp_client):
    store = Store(tmp_path / "gpi.db")
    sent = []
    screen = Screen(0, sent.append)
    app = make_app(Player(None, store, lambda m: None), store, tmp_path, screen)
    client = await aiohttp_client(app)
    assert await (await client.get("/api/screen-sleep")).json() == {"seconds": 120}
    assert (await client.post("/api/screen-sleep", json={"seconds": 0})).status == 200
    assert store.setting("screen_sleep_s") == "0"
    assert await (await client.get("/api/screen-sleep")).json() == {"seconds": 0}
    for bad in (-1, 1.5, "60", True, None, 24 * 3600 + 1):
        assert (await client.post("/api/screen-sleep", json={"seconds": bad})).status == 400
    assert store.setting("screen_sleep_s") == "0"
    # Takes effect at once, counting from the change.
    assert (await client.post("/api/screen-sleep", json={"seconds": 1})).status == 200
    assert screen.sleep_after == 1
    screen.set_sleep_after(0.05)  # the API only takes whole seconds
    await asyncio.sleep(0.1)
    assert sent == [{"type": "screen", "on": False}]
    screen.close()
    store.close()


async def test_screen_sleep_unreadable_setting_gives_default(tmp_path):
    from gpi_service.api import screen_sleep_s

    store = Store(tmp_path / "gpi.db")
    store.set_setting("screen_sleep_s", "soon")
    assert screen_sleep_s(store) == 120
    store.set_setting("screen_sleep_s", "-5")
    assert screen_sleep_s(store) == 0
    store.close()


async def test_device_info(tmp_path, aiohttp_client):
    store = Store(tmp_path / "gpi.db")
    app = make_app(Player(None, store, lambda m: None), store, tmp_path, library_dir=tmp_path)
    info = await (await (await aiohttp_client(app)).get("/api/device")).json()
    assert set(info) == {
        "storageFree", "storageTotal", "memoryFree", "memoryTotal", "temperature",
        "power", "wifiConnected", "wifi", "address", "uptime", "version",
    }
    assert 0 < info["storageFree"] <= info["storageTotal"]
    store.close()


async def test_device_wifi_unknown_or_not_connected(tmp_path):
    from gpi_service import device

    async def fails(*args):
        return None

    async def offline(*args):
        return "  :Neighbour\n" if args[0] == "nmcli" else None

    async def online(*args):
        return "*:Home\n" if args[0] == "nmcli" else None

    assert (await device.info(tmp_path, fails))["wifiConnected"] is None
    assert (await device.info(tmp_path, offline))["wifiConnected"] is False
    info = await device.info(tmp_path, online)
    assert (info["wifiConnected"], info["wifi"]) == (True, "Home")


def test_device_parsers(tmp_path):
    from gpi_service import device

    meminfo = tmp_path / "meminfo"
    meminfo.write_text("MemTotal:         424980 kB\nMemFree: 1 kB\nMemAvailable:     151960 kB\n")
    assert device.memory(meminfo) == (151960 * 1024, 424980 * 1024)
    assert device.memory(tmp_path / "missing") == (None, None)
    temp = tmp_path / "temp"
    temp.write_text("43470\n")
    assert device.temperature(temp) == 43.5
    assert device.temperature(tmp_path / "missing") is None
    uptime = tmp_path / "uptime"
    uptime.write_text("11362.93 33535.20\n")
    assert device.uptime(uptime) == 11362
    assert device.power("throttled=0x0\n") == "ok"
    assert device.power("throttled=0x50005") == "low"
    assert device.power("throttled=0x50000") == "wasLow"
    assert device.power(None) is None
    assert device.ssid("  :Neighbour\n*:Home\\:Net\n") == "Home:Net"
    assert device.ssid(":Other\n") is None
    assert device.address("IP4.ADDRESS[1]:192.168.1.20/24\n") == "192.168.1.20"
    assert device.address("") is None


async def test_device_command_that_hangs_is_killed():
    from gpi_service import device

    assert await device._run("sleep", "5", timeout=0.1) is None
    assert await device._run("no-such-command-gpi") is None
    assert (await device._run("echo", "hi")).strip() == "hi"


async def test_setup_is_done_on_a_device_in_use(env):
    """Shelves or a PIN from before the first-start setup existed count."""
    _, store, _, client, _, _ = env
    assert await (await client.get("/api/setup")).json() == {"done": True}
    store.replace_items([])
    assert await (await client.get("/api/setup")).json() == {"done": False}
    assert (await client.post("/api/parent-pin", json={"pin": "2580"})).status == 200
    assert await (await client.get("/api/setup")).json() == {"done": True}


async def test_setup_begun_shows_until_finished(env):
    _, store, _, client, _, _ = env
    assert (await client.post("/api/setup", json={"done": False})).status == 200
    assert await (await client.get("/api/setup")).json() == {"done": False}
    assert (await client.post("/api/setup", json={"done": True})).status == 200
    assert await (await client.get("/api/setup")).json() == {"done": True}
    assert (await client.post("/api/setup", json={"done": "yes"})).status == 400


async def test_timezone_is_stored(env):
    _, store, _, client, _, _ = env
    got = await (await client.get("/api/timezone")).json()
    assert got["zone"] is None
    assert got["guess"] in [z["id"] for z in got["zones"]]
    assert [z["offset"] for z in got["zones"]] == sorted(z["offset"] for z in got["zones"])
    assert (await client.post("/api/timezone", json={"zone": "Europe/Stockholm"})).status == 200
    assert store.setting("timezone") == "Europe/Stockholm"
    assert (await (await client.get("/api/timezone")).json())["zone"] == "Europe/Stockholm"
    for bad in ("Mars/Olympus", "", "../etc/passwd", 7):
        assert (await client.post("/api/timezone", json={"zone": bad})).status == 400
    assert store.setting("timezone") == "Europe/Stockholm"
