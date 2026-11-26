"""What the learning games say: spoken clips, one after the other.

A clip is `<clips_dir>/<language>/<name>.wav` (the games speak several
languages, each with its own recordings under the same names), played by
`aplay` straight to the sound card. Only one call speaks at a time: a newer one cuts the one before it.
A clip without a file is skipped, so without the clips (they are generated,
see app/assets/learn/README.md) the games run silently.

The case's wheel sets the speaker's volume; nothing is set here.
"""

import asyncio
import logging
import re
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


class Speech:
    def __init__(self, clips_dir: Path, command: list[str] | None = None):
        """command: what plays one file, which is added as its last
        argument; None: aplay to output_device(), asked for each clip."""
        self.clips_dir = clips_dir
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
        command = self._command if self._command is not None else ["aplay", "-q", "-D", output_device()]
        try:
            process = await asyncio.create_subprocess_exec(
                *command,
                str(file),
                stdin=asyncio.subprocess.DEVNULL,
                stdout=asyncio.subprocess.DEVNULL,
                stderr=asyncio.subprocess.DEVNULL,
            )
        except OSError as err:
            log.warning("can't run %s: %s", command[0], err)
            return False
        self._process = process
        try:
            if turn != self._turn:  # cut while it started
                _terminate(process)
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
