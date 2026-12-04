"""What the learning games say: spoken clips, one after the other.

A clip is `<clips_dir>/<language>/<name>.wav` (the games speak several
languages, each with its own recordings under the same names), played by
`aplay` straight to the sound card. Only one call speaks at a time: a newer one cuts the one before it.
A clip without a file is skipped, so without the clips (they are generated,
see app/assets/learn/README.md) the games run silently.

While the sound goes to Bluetooth (audio.py), clips play with `pacat` to
PulseAudio's default sink instead (the device's sink then), like everything
else.

`aplay` goes past MPD and its volume, so each clip is turned down to the
volume cap here, by as much as MPD turns down music and stories. The case's
wheel turns down from there. A changed cap holds from the next clip on.
"""

import asyncio
import logging
import math
import os
import re
import wave
from array import array
from collections.abc import Awaitable, Callable
from pathlib import Path

log = logging.getLogger(__name__)

# The clips ship in the UI's bundle (scripts/deploy.sh), a folder for each
# language.
CLIPS_DIR = "/opt/gpi/current/ui/assets/learn"

_NAME = re.compile(r"[a-z0-9_]+")
_LANGUAGE = re.compile(r"[a-z]{2}")


def valid_clip(name: object) -> bool:
    """Whether `name` may be looked up as a file at all."""
    return isinstance(name, str) and _NAME.fullmatch(name) is not None


def valid_language(code: object) -> bool:
    """Whether `code` may be looked up as a clips folder at all."""
    return isinstance(code, str) and _LANGUAGE.fullmatch(code) is not None


def output_device() -> str:
    """The ALSA device clips play to: the case's speaker and headphone
    jack. By name: the card number changes (see system/mpd.conf)."""
    return "plughw:CARD=Headphones,DEV=0"


# Bluetooth devices take a moment to start playing after a pause: without
# this, a short clip ("seven") would lose its start.
BLUETOOTH_LEAD_IN_S = 0.5


def bluetooth_command(rate: int, channels: int) -> tuple[list[str], dict[str, str]]:
    """What plays raw 16 bit samples from stdin to PulseAudio's default
    sink (the Bluetooth device's, audio.py), and its environment."""
    from .audio import PULSE_SERVER

    command = ["pacat", "--playback", "--format=s16le"]
    command += [f"--rate={rate}", f"--channels={channels}", "--client-name=gpi-speech"]
    return command, {**os.environ, "PULSE_SERVER": PULSE_SERVER}


def gain(volume: int) -> float:
    """What MPD's software mixer multiplies samples by at `volume` (0 to
    100): its curve, not a straight line (50 is 0.12, or -18.5 dB)."""
    if volume >= 100:
        return 1.0
    return max(0.0, (math.exp(volume / 25) - 1) / (math.exp(4) - 1))


def turned_down(samples: bytes, factor: float) -> bytes:
    """16 bit samples, multiplied by `factor` (0 to 1)."""
    return array("h", [int(s * factor) for s in array("h", samples)]).tobytes()


class Speech:
    def __init__(
        self,
        clips_dir: Path,
        command: list[str] | None = None,
        volume: Callable[[], int] = lambda: 100,
        route: Callable[[], str] = lambda: "speaker",
    ):
        """command: what plays one file, which is added as its last
        argument, at full volume (on the Mac); None: aplay to
        output_device(), asked for each clip. volume: how loud aplay plays,
        0 to 100 as MPD's; asked for each clip too. route: where the sound
        goes ("speaker" or "bluetooth", audio.py), asked for each clip."""
        self.clips_dir = clips_dir
        self._volume = volume
        self._route = route
        self._command = command
        self._turn = 0  # the newest call's; an older one stops when it differs
        self._speaking = asyncio.Lock()
        self._process: asyncio.subprocess.Process | None = None

    async def say(self, clips: list[str], language: str, before: Callable[[], Awaitable[None]] | None = None):
        """Returns when the clips have played in `language` ("de") or a newer
        call (or stop) cut them. Stops what an earlier call still plays
        first. before: awaited once, ahead of the first clip that has a
        file."""
        if not all(valid_clip(name) for name in clips):
            raise ValueError("clip names are a-z, 0-9 and _")
        if not valid_language(language):
            raise ValueError("a language is two letters")
        self._turn += 1
        turn = self._turn
        await self._cut()
        async with self._speaking:  # the call before has let go of its player
            for name in clips:
                if turn != self._turn:
                    return
                file = self.clips_dir / language / f"{name}.wav"
                if not await asyncio.to_thread(file.is_file):
                    continue
                if before is not None:
                    await before()
                    before = None
                    if turn != self._turn:
                        return
                if not await self._play(file, turn):
                    return

    async def stop(self):
        """Cut whatever is said; its say() returns."""
        self._turn += 1
        await self._cut()

    async def _play(self, file: Path, turn: int) -> bool:
        """False: there's no player, so the rest is skipped too."""
        if self._command is not None:
            return await self._run([*self._command, str(file)], file, turn)
        try:
            with wave.open(str(file)) as clip:
                if clip.getsampwidth() != 2:
                    raise wave.Error("not 16 bit")
                # The samples come on stdin, turned down.
                rate, channels = clip.getframerate(), clip.getnchannels()
                env = None
                if self._route() == "bluetooth":
                    command, env = bluetooth_command(rate, channels)
                else:
                    command = ["aplay", "-q", "-D", output_device(), "-t", "raw", "-f", "S16_LE"]
                    command += ["-r", str(rate), "-c", str(channels), "-"]
                return await self._run(command, file, turn, clip, env)
        except (OSError, EOFError, wave.Error) as err:
            log.warning("can't play %s: %s", file.name, err)
            return True

    async def _run(
        self,
        command: list[str],
        file: Path,
        turn: int,
        clip: wave.Wave_read | None = None,
        env: dict[str, str] | None = None,
    ) -> bool:
        """_play() with `command`, which gets the samples of `clip` on its
        stdin."""
        try:
            process = await asyncio.create_subprocess_exec(
                *command,
                stdin=asyncio.subprocess.DEVNULL if clip is None else asyncio.subprocess.PIPE,
                stdout=asyncio.subprocess.DEVNULL,
                stderr=asyncio.subprocess.DEVNULL,
                env=env,
            )
        except OSError as err:
            log.warning("can't run %s: %s", command[0], err)
            return False
        self._process = process
        try:
            if turn != self._turn:  # cut while it started
                _terminate(process)
            if clip is not None:
                await self._feed(process.stdin, clip, lead_in=env is not None)
            status = await process.wait()
            if status > 0:  # not when cut (a signal: negative)
                log.warning("%s %s: exit status %d", command[0], file.name, status)
        finally:
            # Also when the request was cancelled: never leave it talking.
            if process.returncode is None:
                _terminate(process)
                await process.wait()
            if self._process is process:
                self._process = None
        return True

    async def _feed(self, stdin: asyncio.StreamWriter, clip: wave.Wave_read, lead_in: bool = False):
        """In pieces of 0.1 s, while it plays: turning down a whole long clip
        first takes the Pi almost half a second. lead_in: silence first
        (Bluetooth), while the device starts listening again."""
        factor = gain(self._volume())
        try:
            if lead_in:
                frame = clip.getsampwidth() * clip.getnchannels()
                stdin.write(bytes(int(clip.getframerate() * BLUETOOTH_LEAD_IN_S) * frame))
            while samples := clip.readframes(clip.getframerate() // 10):
                if factor < 1:
                    samples = await asyncio.to_thread(turned_down, samples, factor)
                stdin.write(samples)
                await stdin.drain()
        except ConnectionError:
            pass  # the player was cut
        finally:
            stdin.close()

    async def _cut(self):
        process = self._process
        if process is not None:
            _terminate(process)
            await process.wait()


def _terminate(process: asyncio.subprocess.Process):
    if process.returncode is None:
        try:
            process.terminate()
        except ProcessLookupError:
            pass  # ended just now
