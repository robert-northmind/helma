import asyncio
import sys
import wave
from array import array

import pytest

from gpi_service.api import make_app
from gpi_service.speech import Speech, gain, output_device
from gpi_service.store import Store, volume_cap

# Stands in for aplay: notes the clip it was given, then "plays" for as
# long as the file says (seconds).
PLAYER = """
import sys, time
from pathlib import Path
clip = Path(sys.argv[2])
with open(sys.argv[1], "a") as log:
    log.write(clip.stem + "\\n")
time.sleep(float(clip.read_text()))
with open(sys.argv[1], "a") as log:
    log.write(clip.stem + " done\\n")
"""


class FakePlayer:
    def __init__(self, played):
        self.played = played
        self.pauses = []

    async def pause(self):
        self.pauses.append(self.played())  # what had been said by then


@pytest.fixture
async def env(tmp_path, aiohttp_client):
    clips = tmp_path / "clips"
    log = tmp_path / "said.log"

    def played():
        return log.read_text().split("\n")[:-1] if log.exists() else []

    def clip(name, seconds=0.0, language="en"):  # "en": a new store's language
        (clips / language).mkdir(parents=True, exist_ok=True)
        (clips / language / f"{name}.wav").write_text(str(seconds))

    store = Store(tmp_path / "gpi.db")
    player = FakePlayer(played)
    speech = Speech(clips, [sys.executable, "-c", PLAYER, str(log)])
    client = await aiohttp_client(make_app(player, store, tmp_path / "covers", speech=speech))
    yield client, clip, played, player, store, speech
    store.close()


async def _until(condition, timeout=5.0):
    for _ in range(int(timeout / 0.01)):
        if condition():
            return
        await asyncio.sleep(0.01)
    assert condition()


async def test_progress_is_stored(env, tmp_path):
    client, _, _, _, store, _ = env
    assert await (await client.get("/api/learn/progress")).json() == {"progress": None}
    progress = '{"letters": {"a": 3}, "name": "Zoë"}'
    assert (await client.post("/api/learn/progress", json={"progress": progress})).status == 200
    assert await (await client.get("/api/learn/progress")).json() == {"progress": progress}
    again = Store(tmp_path / "gpi.db")  # as after a restart
    assert again.setting("learn_progress") == progress
    again.close()
    for bad in ({"progress": {"a": 1}}, {"progress": None}, {}, ["x"]):
        assert (await client.post("/api/learn/progress", json=bad)).status == 400
    assert store.setting("learn_progress") == progress


async def test_progress_too_large(env):
    client, _, _, _, store, _ = env
    assert (await client.post("/api/learn/progress", json={"progress": "x" * 200_000})).status == 200
    assert (await client.post("/api/learn/progress", json={"progress": "x" * 200_001})).status == 400
    assert (await client.post("/api/learn/progress", json={"progress": "ä" * 100_001})).status == 400  # bytes
    assert len(store.setting("learn_progress")) == 200_000


async def test_say_plays_clips_in_order_after_pausing(env):
    client, clip, played, player, _, _ = env
    clip("fx_start")
    clip("menu", 0.2)
    resp = await client.post("/api/learn/say", json={"clips": ["fx_start", "menu"]})
    assert (resp.status, await resp.json()) == (200, {})
    # Answered only once the last clip had ended.
    assert played() == ["fx_start", "fx_start done", "menu", "menu done"]
    assert player.pauses == [[]]  # once, before anything was said


async def test_say_skips_missing_clips(env):
    client, clip, played, player, _, _ = env
    clip("menu")
    assert (await client.post("/api/learn/say", json={"clips": ["nothing", "menu", "gone"]})).status == 200
    assert played() == ["menu", "menu done"]
    assert (await client.post("/api/learn/say", json={"clips": ["nothing"]})).status == 200
    assert len(player.pauses) == 1  # nothing to say: playback goes on


async def test_say_speaks_the_language_asked_for(env):
    client, clip, played, _, store, _ = env
    clip("menu", language="sv")
    clip("menu", 0.1, language="de")
    clip("letters", language="de")

    async def say(clips, **more):
        return (await client.post("/api/learn/say", json={"clips": clips, **more})).status

    # The Learn screen's language, whatever the player's own is.
    assert await say(["menu"], language="sv") == 200
    assert played() == ["menu", "menu done"]
    assert await say(["letters"], language="sv") == 200  # recorded in German only
    assert len(played()) == 2
    # Without one: the stored language.
    assert await say(["menu"]) == 200  # no English clip
    assert len(played()) == 2
    store.set_setting("language", "de")
    assert await say(["letters"]) == 200
    assert played()[2:] == ["letters", "letters done"]
    for bad in ("../de", "DE", "deu", "", 3, None):
        assert await say(["menu"], language=bad) == 400, bad
    assert len(played()) == 4


async def test_say_rejects_bad_names(env, tmp_path):
    client, clip, played, player, _, _ = env
    clip("menu")
    (tmp_path / "secret.wav").write_text("0")
    for bad in (["../secret"], ["menu", "Menu"], ["a/b"], ["a.b"], [""], ["menu\n"], [3], "menu", None):
        assert (await client.post("/api/learn/say", json={"clips": bad})).status == 400, bad
    assert (await client.post("/api/learn/say", json={})).status == 400
    assert played() == [] and player.pauses == []


async def test_newer_say_cuts_the_one_before(env):
    client, clip, played, player, _, _ = env
    clip("long", 30)
    clip("never")
    clip("menu")
    started = asyncio.get_running_loop().time()
    first = asyncio.create_task(client.post("/api/learn/say", json={"clips": ["long", "never"]}))
    await _until(lambda: played() == ["long"])
    second = await client.post("/api/learn/say", json={"clips": ["menu"]})
    assert (second.status, await second.json()) == (200, {})
    resp = await asyncio.wait_for(first, 5)
    assert (resp.status, await resp.json()) == (200, {})
    assert played() == ["long", "menu", "menu done"]  # cut, and the rest of its list dropped
    assert asyncio.get_running_loop().time() - started < 20


async def test_empty_say_only_stops(env):
    client, clip, played, player, _, _ = env
    clip("long", 30)
    first = asyncio.create_task(client.post("/api/learn/say", json={"clips": ["long"]}))
    await _until(lambda: played() == ["long"])
    assert (await client.post("/api/learn/say", json={"clips": []})).status == 200
    assert (await asyncio.wait_for(first, 5)).status == 200
    assert played() == ["long"] and len(player.pauses) == 1


async def test_shutdown_stops_the_player(env):
    client, clip, played, _, _, speech = env
    clip("long", 30)
    first = asyncio.create_task(client.post("/api/learn/say", json={"clips": ["long"]}))
    await _until(lambda: played() == ["long"])
    process = speech._process
    await client.app.shutdown()
    assert process.returncode is not None and speech._process is None
    assert (await asyncio.wait_for(first, 5)).status == 200


async def test_no_player_command_is_silent(env, tmp_path):
    _, clip, _, _, _, _ = env
    clip("menu")
    await Speech(tmp_path / "clips", [str(tmp_path / "no-such-player")]).say(["menu"], "en")


async def test_speech_refuses_bad_names_itself(env, tmp_path):
    speech = Speech(tmp_path / "clips", ["true"])
    with pytest.raises(ValueError):
        await speech.say(["../x"], "en")
    with pytest.raises(ValueError):
        await speech.say(["menu"], "../en")


def test_output_device_is_by_card_name():
    assert output_device() == "plughw:CARD=Headphones,DEV=0"


def test_gain_is_mpds_curve():
    assert (gain(0), gain(100)) == (0, 1)
    assert gain(50) == pytest.approx(0.1192, abs=1e-4)
    assert gain(70) == pytest.approx(0.2882, abs=1e-4)


@pytest.fixture
def aplay(tmp_path, monkeypatch):
    """Puts a stand-in for aplay on the PATH that runs `code`."""
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    monkeypatch.setenv("PATH", str(bin_dir), prepend=":")

    def put(code):
        file = bin_dir / "aplay"
        file.write_text(f"#!{sys.executable}\nimport sys, time\nfrom pathlib import Path\n{code}\n")
        file.chmod(0o755)

    return put


def _wav(file, samples, width=2):
    file.parent.mkdir(exist_ok=True)
    with wave.open(str(file), "wb") as out:
        out.setparams((1, width, 24000, 0, "NONE", ""))
        out.writeframes(samples)


async def test_clips_follow_the_volume_cap(tmp_path, aplay):
    heard, args = tmp_path / "heard", tmp_path / "args"
    aplay(
        f"Path({str(heard)!r}).write_bytes(sys.stdin.buffer.read())\n"
        f"Path({str(args)!r}).write_text(' '.join(sys.argv[1:]))"
    )
    # 4 s: more than the pipe holds.
    _wav(tmp_path / "en" / "menu.wav", array("h", [0, 10000, -32768, 32767] * 24000).tobytes())
    store = Store(tmp_path / "gpi.db")
    speech = Speech(tmp_path, volume=lambda: volume_cap(store))

    async def samples():
        await speech.say(["menu"], "en")
        return array("h", heard.read_bytes()).tolist()

    store.set_setting("volume_cap", "50")
    store.set_setting("volume_cap_headphones", "100")
    assert await samples() == [0, 1192, -3906, 3905] * 24000
    assert args.read_text() == f"-q -D {output_device()} -t raw -f S16_LE -r 24000 -c 1 -"
    store.set_setting("volume_output", "headphones")  # asked again for each clip
    assert await samples() == [0, 10000, -32768, 32767] * 24000
    store.close()


async def test_clips_go_to_bluetooth_with_its_cap(tmp_path, aplay):
    heard, args, env = tmp_path / "heard", tmp_path / "args", tmp_path / "env"
    code = (
        f"import os\nPath({str(heard)!r}).write_bytes(sys.stdin.buffer.read())\n"
        f"Path({str(args)!r}).write_text(' '.join(sys.argv[1:]))\n"
        f"Path({str(env)!r}).write_text(os.environ.get('PULSE_SERVER', ''))"
    )
    aplay(code)
    (tmp_path / "bin" / "pacat").write_text((tmp_path / "bin" / "aplay").read_text())
    (tmp_path / "bin" / "pacat").chmod(0o755)
    _wav(tmp_path / "en" / "menu.wav", array("h", [0, 10000] * 100).tobytes())
    store = Store(tmp_path / "gpi.db")
    speech = Speech(tmp_path, volume=lambda: volume_cap(store), route=lambda: store.audio_route)
    store.set_setting("volume_cap_bluetooth", "50")
    store.audio_route = "bluetooth"
    await speech.say(["menu"], "en")
    assert array("h", heard.read_bytes()).tolist() == [0] * 12000 + [0, 1192] * 100, "half a second of lead-in"
    assert args.read_text() == "--playback --format=s16le --rate=24000 --channels=1 --client-name=gpi-speech"
    assert env.read_text() == "unix:/run/gpi-pulse/native"
    store.audio_route = "speaker"
    await speech.say(["menu"], "en")
    assert args.read_text().startswith(f"-q -D {output_device()}")
    store.close()


async def test_bad_clips_are_skipped(tmp_path, aplay):
    heard = tmp_path / "heard"
    aplay(f"Path({str(heard)!r}).open('ab').write(sys.stdin.buffer.read())")
    _wav(tmp_path / "en" / "bytes.wav", b"abcd", width=1)
    (tmp_path / "en" / "broken.wav").write_bytes(b"not a wav")
    (tmp_path / "en" / "empty.wav").write_bytes(b"")
    _wav(tmp_path / "en" / "menu.wav", b"abcd")
    await Speech(tmp_path).say(["bytes", "broken", "empty", "menu"], "en")
    assert heard.read_bytes() == b"abcd"


async def test_cut_while_the_samples_are_sent(tmp_path, aplay):
    started = tmp_path / "started"
    aplay(f"Path({str(started)!r}).touch()\ntime.sleep(30)")  # never reads
    _wav(tmp_path / "en" / "long.wav", bytes(2 * 24000 * 20))
    speech = Speech(tmp_path, volume=lambda: 50)
    saying = asyncio.create_task(speech.say(["long"], "en"))
    await _until(started.exists)
    await asyncio.sleep(0.2)  # the pipe is full by now
    assert not saying.done()
    await asyncio.wait_for(speech.stop(), 5)
    await asyncio.wait_for(saying, 5)
    # And when the request goes away.
    started.unlink()
    saying = asyncio.create_task(speech.say(["long"], "en"))
    await _until(started.exists)
    process = speech._process
    saying.cancel()
    with pytest.raises(asyncio.CancelledError):
        await asyncio.wait_for(saying, 5)
    assert process.returncode is not None and speech._process is None
