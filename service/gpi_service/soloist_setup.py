"""Setting up Spotify's player Soloist from the Manage library page.

Soloist needs two things from a parent, once (docs/poc/spotify.md):
1. A Soloist API key, made on Spotify's developer dashboard by a Premium
   account. The page sends it here; it is handed to `soloist setup-api-key`
   on stdin, which stores it in Soloist's data directory. It never goes on
   a command line or into a log.
2. A login: in the Spotify app on a phone on the same network, picking the
   Helma as the speaker. Soloist keeps that session in its data directory.

Soloist itself is downloaded by system/soloist/fetch (Spotify doesn't allow
passing its builds on) and run by gpi-soloist.service, which only starts
once a key is stored. Both live under <data>/soloist.
"""

import asyncio
import logging
import os
import time
from collections.abc import Awaitable, Callable
from pathlib import Path

from .soloist import Soloist
from .status import nmcli
from .telemetry import TELEMETRY

log = logging.getLogger(__name__)

UNIT = "gpi-soloist.service"
FETCH = Path(__file__).resolve().parents[2] / "system" / "soloist" / "fetch"
MAX_KEY = 512  # characters; real keys are far shorter

# Soloist restores its Spotify session only once, when it starts. Started
# while the internet isn't there (Wi-Fi still connecting at boot, or gone
# for a while), it stays logged out ("login failed: make sure the API key is
# valid") until restarted. watch() restarts it then, less often each time.
STUCK_AFTER = 30.0  # s logged out with the internet there before a restart
BACKOFF = (120.0, 1800.0)  # s between restarts: first, at most (doubling)
WATCH_EVERY = 10.0  # s


async def online() -> bool:
    """NetworkManager sees the internet (not only a network, or the
    setup hotspot)."""
    return (await nmcli("networking", "connectivity") or "").strip() == "full"


class SetupError(Exception):
    """`code`: bad_key | download | failed, for the page to say."""

    def __init__(self, code: str, message: str):
        super().__init__(message)
        self.code = code


async def _run(argv: list[str], stdin: bytes | None = None, env: dict | None = None) -> int:
    process = await asyncio.create_subprocess_exec(
        *argv,
        stdin=asyncio.subprocess.PIPE if stdin is not None else asyncio.subprocess.DEVNULL,
        stdout=asyncio.subprocess.DEVNULL,
        stderr=asyncio.subprocess.DEVNULL,
        env=env,
    )
    await process.communicate(stdin)
    return process.returncode or 0


class SoloistSetup:
    def __init__(self, soloist: Soloist, data: Path, fetch: Path = FETCH, run=_run):
        """`data`: the service's data directory."""
        self.soloist = soloist
        self.home = data / "soloist"
        self.fetch = fetch
        self._run = run
        self._lock = asyncio.Lock()

    def status(self) -> dict:
        """{keySet, running, loggedIn}: a key is stored; Soloist runs;
        a Spotify account is logged in."""
        return {
            "keySet": (self.home / "data" / "credentials").is_dir(),
            "running": self.soloist.connected,
            "loggedIn": self.soloist.logged_in,
        }

    async def set_key(self, key: str):
        """Store the API key and (re)start Soloist. Downloads Soloist first
        if it isn't there yet."""
        key = key.strip()
        if not key or len(key) > MAX_KEY or any(c.isspace() or not c.isprintable() for c in key):
            raise SetupError("bad_key", "that doesn't look like an API key")
        async with self._lock:
            env = os.environ | {"GPI_SOLOIST_DIR": str(self.home / "bin")}
            if await self._run([str(self.fetch)], env=env) != 0:
                raise SetupError("download", "couldn't download Spotify's player")
            data = self.home / "data"
            data.mkdir(parents=True, exist_ok=True)
            argv = [str(self.home / "bin" / "soloist"), "setup-api-key", "--data-dir", str(data)]
            if await self._run(argv, stdin=key.encode() + b"\n") != 0:
                raise SetupError("failed", "Spotify's player didn't take the key")
            log.info("Soloist API key stored")
            if await self._run(["systemctl", "--no-block", "restart", UNIT]) != 0:
                raise SetupError("failed", "couldn't start Spotify's player")

    async def restart(self) -> bool:
        async with self._lock:
            if await self._run(["systemctl", "--no-block", "restart", UNIT]) != 0:
                log.warning("soloist: restart failed")
                return False
        return True

    async def watch(
        self,
        online: Callable[[], Awaitable[bool]] = online,
        every: float = WATCH_EVERY,
        clock: Callable[[], float] = time.monotonic,
    ):
        """Restart Soloist while it runs logged out though it had a Spotify
        session and the internet is there. Runs until cancelled."""
        session = self.home / "had-session"  # Soloist was logged in once
        stuck_since: float | None = None
        not_before, wait = 0.0, BACKOFF[0]
        while True:
            await asyncio.sleep(every)
            s = self.soloist
            if s.logged_in:
                stuck_since, not_before, wait = None, 0.0, BACKOFF[0]
                if not session.exists() and self.home.is_dir():
                    session.touch()
                continue
            if not s.connected or not session.exists() or not await online():
                stuck_since = None
                continue
            now = clock()
            if stuck_since is None:
                stuck_since = now
            if now - stuck_since < STUCK_AFTER or now < not_before:
                continue
            log.warning("soloist: logged out with the internet there for %.0f s: restarting it", now - stuck_since)
            TELEMETRY.count(
                "gpi.spotify.soloist.restarts",
                unit="{restart}",
                description="Soloist restarted because it stayed logged out with the internet there",
            )
            await self.restart()
            stuck_since, not_before, wait = None, now + wait, min(wait * 2, BACKOFF[1])
