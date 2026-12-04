import asyncio

from gpi_service import audio as audio_module
from gpi_service.audio import AudioRoute
from gpi_service.players import Players
from gpi_service.store import Store

from .fake_mpd import FakeMPD

SONGS = {"Fox": [(f"Fox/{n:02}.m4b", f"Chapter {n}", 600.0) for n in range(1, 4)]}


ADDRESS = "00:11:22:33:44:55"
SINK = "bluez_sink.00_11_22_33_44_55.a2dp_sink"


class FakePulse:
    """pactl against a PulseAudio with the speaker sink and Spotify's stream
    on it. A connected device's sink comes `sink_after` looks later."""

    def __init__(self):
        self.calls: list[tuple] = []
        self.sinks = ["speaker"]
        self.default = "speaker"
        self.inputs = {7: "speaker"}  # Soloist's stream
        self.muted = {"speaker": False}
        self.coming: list[str] = []
        self.sink_after = 0

    def connect(self, sink=SINK, after=0):
        self.coming.append(sink)
        self.sink_after = after

    def drop(self, sink=SINK):
        """The device went: PulseAudio moves its streams to the speaker."""
        self.sinks.remove(sink)
        if self.default == sink:
            self.default = "speaker"
        self.inputs = {i: "speaker" if s == sink else s for i, s in self.inputs.items()}

    async def __call__(self, *args):
        self.calls.append(args)
        match args:
            case ("list", "short", "sinks"):
                if self.coming:
                    if self.sink_after:
                        self.sink_after -= 1
                    else:
                        self.sinks += self.coming
                        self.coming = []
                return 0, "".join(f"{i}\t{s}\tmodule-x.c\ts16le 2ch 44100Hz\tIDLE\n" for i, s in enumerate(self.sinks))
            case ("list", "short", "sink-inputs"):
                return 0, "".join(f"{i}\t1\t2\tprotocol-native.c\ts16le 2ch 44100Hz\n" for i in self.inputs)
            case ("get-default-sink",):
                return 0, self.default + "\n"
            case ("set-default-sink", sink) if sink in self.sinks:
                self.default = sink
                return 0, ""
            case ("move-sink-input", index, sink) if sink in self.sinks:
                self.inputs[int(index)] = sink
                return 0, ""
            case ("set-sink-mute", sink, on):
                self.muted[sink] = on == "1"
                return 0, ""
        return 1, ""


async def _setup(tmp_path):
    from gpi_service import library

    (tmp_path / "library" / "Fox").mkdir(parents=True)
    mpd = FakeMPD(SONGS)
    store = Store(tmp_path / "gpi.db")
    await library.scan(mpd, tmp_path / "library", tmp_path / "covers", store)
    players = Players(mpd, store, lambda state: None)
    await players.start()
    watcher = asyncio.create_task(players.watch())
    pulse = FakePulse()

    async def no_sleep(_):
        pass

    routes = []
    route = AudioRoute(store, players, routes.append, pactl=pulse, sleep=no_sleep)
    players.before_play = route.ensure
    return mpd, store, players, watcher, pulse, route, routes


async def _settle():
    for _ in range(10):
        await asyncio.sleep(0)


async def test_bluetooth_and_back(tmp_path):
    mpd, store, players, watcher, pulse, route, routes = await _setup(tmp_path)
    store.set_setting("volume_cap_bluetooth", "40")
    await route.settle()
    assert mpd.outputs_on == {"GPi speaker/headphones": True, "Bluetooth": False}
    await players.play("Fox")
    await _settle()
    assert mpd.state == "play" and mpd.volume == 70

    pulse.connect()
    await route.set("bluetooth", ADDRESS)
    await _settle()
    assert mpd.state == "pause", "headphones that connect don't surprise anyone"
    assert mpd.outputs_on == {"GPi speaker/headphones": False, "Bluetooth": True}
    assert mpd.volume == 40, "Bluetooth's cap"
    assert pulse.default == SINK and pulse.inputs == {7: SINK}, "MPD, the clips and Spotify follow"
    assert pulse.muted["speaker"]
    assert store.audio_route == "bluetooth" and routes == ["bluetooth"]
    assert await route.set("bluetooth", ADDRESS) == "bluetooth" and routes == ["bluetooth"], "no second move"

    await players.toggle()
    await _settle()
    assert mpd.state == "play"
    pulse.drop()  # before bluetooth.py hears of it
    assert pulse.inputs == {7: "speaker"} and pulse.muted["speaker"], "Spotify silent meanwhile"
    await route.set("speaker")
    await _settle()
    assert mpd.state == "pause", "headphones that drop out don't blast the speaker"
    assert mpd.outputs_on == {"GPi speaker/headphones": True, "Bluetooth": False}
    assert mpd.volume == 70
    assert pulse.default == "speaker" and not pulse.muted["speaker"]
    assert routes == ["bluetooth", "speaker"]
    watcher.cancel()
    store.close()


async def test_the_sink_comes_a_moment_later(tmp_path):
    mpd, store, players, watcher, pulse, route, _ = await _setup(tmp_path)
    pulse.connect(after=3)
    assert await route.set("bluetooth", ADDRESS) == "bluetooth"
    assert pulse.default == SINK
    watcher.cancel()
    store.close()


async def test_no_sink_keeps_the_speaker(tmp_path):
    mpd, store, players, watcher, pulse, route, routes = await _setup(tmp_path)
    await players.play("Fox")
    await _settle()
    assert await route.set("bluetooth", ADDRESS) == "speaker"
    assert store.audio_route == "speaker" and routes == []
    assert mpd.state == "play", "nothing moved, so nothing paused"
    assert mpd.outputs_on["GPi speaker/headphones"] and not mpd.outputs_on["Bluetooth"]
    assert not pulse.muted["speaker"]
    watcher.cancel()
    store.close()


async def test_another_device_without_a_sink_goes_to_the_speaker(tmp_path):
    mpd, store, players, watcher, pulse, route, routes = await _setup(tmp_path)
    pulse.connect()
    await route.set("bluetooth", ADDRESS)
    pulse.drop()
    assert await route.set("bluetooth", "66:77:88:99:AA:BB") == "speaker"
    assert store.audio_route == "speaker" and routes == ["bluetooth", "speaker"]
    assert not pulse.muted["speaker"]
    watcher.cancel()
    store.close()


async def test_start_puts_pulseaudio_on_the_speaker(tmp_path):
    """Left on Bluetooth by a service that stopped."""
    mpd, store, players, watcher, pulse, route, _ = await _setup(tmp_path)
    pulse.sinks.append(SINK)
    pulse.default = SINK
    pulse.inputs = {7: SINK}
    pulse.muted["speaker"] = True
    await route.settle()
    assert pulse.default == "speaker" and pulse.inputs == {7: "speaker"} and not pulse.muted["speaker"]
    watcher.cancel()
    store.close()


async def test_pulseaudio_restarted_while_on_bluetooth(tmp_path):
    mpd, store, players, watcher, pulse, route, _ = await _setup(tmp_path)
    pulse.connect()
    await route.set("bluetooth", ADDRESS)
    # PulseAudio came back with its defaults, the device's sink too.
    pulse.default = "speaker"
    pulse.muted["speaker"] = False
    await players.play("Fox")
    await _settle()
    assert pulse.default == SINK and pulse.muted["speaker"]
    assert mpd.state == "play"
    calls = len(pulse.calls)
    await route.ensure()
    assert pulse.calls[calls:] == [("get-default-sink",)], "one cheap look when all is well"
    watcher.cancel()
    store.close()


async def test_mpd_starts_on_the_route(tmp_path):
    """MPD's state file brought back the Bluetooth output from before."""
    mpd = FakeMPD(SONGS)
    mpd.outputs_on = {"GPi speaker/headphones": False, "Bluetooth": True}
    store = Store(tmp_path / "gpi.db")
    players = Players(mpd, store, lambda state: None)
    await players.start()
    assert mpd.outputs_on == {"GPi speaker/headphones": True, "Bluetooth": False}
    # A route set before MPD answered applies once it does.
    store.audio_route = "bluetooth"
    mpd2 = FakeMPD(SONGS)
    players2 = Players(mpd2, store, lambda state: None)
    await players2.start()
    assert mpd2.outputs_on == {"GPi speaker/headphones": False, "Bluetooth": True}
    assert mpd2.volume == 50
    store.close()


async def test_old_mpd_conf_without_the_output(tmp_path, caplog):
    mpd = FakeMPD(SONGS)
    mpd.outputs_on = {"GPi speaker/headphones": True}
    store = Store(tmp_path / "gpi.db")
    store.audio_route = "bluetooth"
    players = Players(mpd, store, lambda state: None)
    await players.start()
    assert mpd.outputs_on == {"GPi speaker/headphones": True}
    assert "no output 'Bluetooth'" in caplog.text
    store.close()


async def test_early_start_unmutes_unless_bluetooth_may_still_play(tmp_path):
    mpd, store, players, watcher, pulse, route, _ = await _setup(tmp_path)
    pulse.muted["speaker"] = True
    await route.settle_early()
    assert not pulse.muted["speaker"], "nothing on Bluetooth to keep"
    pulse.sinks.append(SINK)
    pulse.default = SINK
    pulse.muted["speaker"] = True
    await route.settle_early()
    assert pulse.default == SINK and pulse.muted["speaker"], "Spotify may still play there: Bluetooth decides"
    watcher.cancel()
    store.close()
