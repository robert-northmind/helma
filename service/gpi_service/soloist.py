"""Client for Spotify Soloist's local WebSocket API.

Soloist is Spotify's own headless player (docs/poc/spotify.md), run on the
device as gpi-soloist.service with `--ws 127.0.0.1:<port>`. The API has no
authentication, so Soloist must listen on loopback only.

All messages are JSON text. We send {"type": "command", "command": name,
...fields}; Soloist answers with "command_result" (accepted, not done) or
"error", neither tied to a request, and reports what happened as events:

    auth_state      {logged_in, is_active, device_name}   on connect, on change
    playback_state  {status: idle | playing | paused | buffering,
                     item: entity, context: entity,
                     position: {position_ms, timestamp_ms, speed},
                     volume: 0-100, is_active, options: {shuffle, repeat}}
                    on connect (when logged in) and after every change
    queue_changed   {previous: [entry], upcoming: [entry]}, entry: {uid,
                     source: context | queue | autoplay, item: entity};
                    at most 10 each unless asked with get_queue and a limit.
                    Of an audiobook, chapters are placeholders (see
                    is_placeholder) until Soloist has looked them up, and
                    then have no name unless next to the current one
    device_changed  {is_active, device_name}: Spotify plays here, or elsewhere
    entity          {uri, entity_type, decorations: {identity: {name},
                     visual_identity: {cover: [{url, size}]},
                     parent: {entity}, creators: [{entity}],
                     playback: {duration_ms}}}

The smaller events (track_changed, playback_changed, position_sync, ...) are
each followed by a playback_state or only move the position, so this client
keeps the last playback_state and the last position.

Commands used: play {uri?}, pause, skip_next, skip_prev, seek {position_ms},
set_volume {volume}, set_shuffle {enabled}, set_repeat_context {enabled},
set_repeat_track {enabled}, get_queue {limit}, get_state (answered with a
playback_state whose position is the real one now). `play` takes a track, album,
playlist, show (audiobook) or episode URI and nothing else: no track number, no position.
"""

import asyncio
import json
import logging
import time
from collections import deque
from collections.abc import Callable

import aiohttp

from .telemetry import TELEMETRY

log = logging.getLogger(__name__)

RETRY = 5.0  # s between connection attempts while Soloist isn't there
QUEUE_TIMEOUT = 5.0  # s to wait for the answer to get_queue
QUEUE_SETTLE = 0.3  # s


PLACEHOLDER = "spotify:meta:"  # e.g. spotify:meta:node_rules_placeholder


def is_placeholder(entity: dict) -> bool:
    """A queue entry that stands for tracks Soloist hasn't looked up yet."""
    return str(entity.get("uri") or "").startswith(PLACEHOLDER)


def name_of(entity: dict | None) -> str:
    return str((((entity or {}).get("decorations") or {}).get("identity") or {}).get("name") or "")


def creator_of(entity: dict | None) -> str:
    """The first creator's name (a track's artist, a chapter's author)."""
    creators = ((entity or {}).get("decorations") or {}).get("creators") or []
    return name_of(creators[0].get("entity")) if creators and isinstance(creators[0], dict) else ""


def cover_of(entity: dict | None) -> str | None:
    """The largest cover's URL."""
    covers = (((entity or {}).get("decorations") or {}).get("visual_identity") or {}).get("cover") or []
    by_size = {c.get("size"): c.get("url") for c in covers if isinstance(c, dict)}
    for size in ("xlarge", "large", "default", "small"):
        if by_size.get(size):
            return by_size[size]
    return None


def duration_of(entity: dict | None) -> float:
    """Seconds."""
    playback = ((entity or {}).get("decorations") or {}).get("playback") or {}
    return float(playback.get("duration_ms") or 0) / 1000


class Soloist:
    def __init__(self, url: str, on_change: Callable[[], None] = lambda: None):
        """`on_change` runs after each auth or playback change (not for the
        position alone moving on)."""
        self.url = url
        self.on_change = on_change
        self.connected = False
        self.logged_in = False
        self.playback: dict = {}  # the last playback_state; {} while unknown
        self.last_command: tuple[str, float] | None = None  # (name, monotonic), for the logs
        self.commands: deque[tuple[str, float]] = deque(maxlen=6)  # the last ones, likewise
        self._ws: aiohttp.ClientWebSocketResponse | None = None
        self._queues: list[dict] | None = None  # answers while queue() waits
        self._queue_seen = asyncio.Event()

    @property
    def available(self) -> bool:
        """Soloist runs and has a Spotify session: commands can work."""
        return self.connected and self.logged_in

    # State

    @property
    def status(self) -> str:
        return str(self.playback.get("status") or "idle")

    @property
    def item_uri(self) -> str | None:
        """None also for the empty item Soloist shows for a moment when
        another context is started while paused."""
        return (self.playback.get("item") or {}).get("uri") or None

    @property
    def context(self) -> dict:
        return self.playback.get("context") or {}

    @property
    def context_uri(self) -> str | None:
        return self.context.get("uri")

    @property
    def volume(self) -> int:
        return int(self.playback.get("volume", 0))

    @property
    def shuffle(self) -> bool:
        return bool((self.playback.get("options") or {}).get("shuffle"))

    @property
    def repeat(self) -> str:
        return str((self.playback.get("options") or {}).get("repeat") or "off")

    def position(self) -> float:
        """Seconds into the current item, now. Soloist's timestamps are this
        machine's clock."""
        p = self.playback.get("position") or {}
        ms = float(p.get("position_ms") or 0)
        speed = float(p.get("speed") or 0)
        if speed:
            ms += (time.time() * 1000 - float(p.get("timestamp_ms") or 0)) * speed
        return max(0.0, ms / 1000)

    # Commands

    async def command(self, name: str, **fields) -> bool:
        """Send a command; False when Soloist isn't there. What it did shows
        up as events."""
        ws = self._ws
        if ws is None or ws.closed:
            return False
        try:
            await ws.send_json({"type": "command", "command": name, **fields})
            if not name.startswith("get_"):
                self.last_command = (name, time.monotonic())
                self.commands.append(self.last_command)
            return True
        except (ConnectionError, aiohttp.ClientError) as err:
            log.warning("soloist: %s not sent: %s", name, err)
            return False

    async def queue(self) -> list[dict] | None:
        """The whole queue as entities in play order: played, current,
        upcoming, only those from the context. None when it can't be had."""
        self._queues = []
        self._queue_seen.clear()
        if not await self.command("get_queue", limit=0):
            self._queues = None
            return None
        try:
            await asyncio.wait_for(self._queue_seen.wait(), QUEUE_TIMEOUT)
            # A queue_changed of its own (cut to 10) may come first: take
            # the longest of what arrives shortly after.
            await asyncio.sleep(QUEUE_SETTLE)
            message = max(self._queues, key=lambda m: len(m.get("previous") or []) + len(m.get("upcoming") or []))
        except TimeoutError:
            return None
        finally:
            self._queues = None
        current = self.playback.get("item")
        entries = [
            *reversed(message.get("previous") or []),
            *([{"source": "context", "item": current}] if current else []),
            *(message.get("upcoming") or []),
        ]
        return [e["item"] for e in entries if e.get("source") == "context" and e.get("item")]

    # Connection

    async def run(self):
        """Stay connected until cancelled. Soloist may be missing (not
        installed, no API key yet, still starting): keep trying quietly."""
        told = False
        async with aiohttp.ClientSession() as session:
            while True:
                try:
                    async with session.ws_connect(self.url, heartbeat=30) as ws:
                        log.info("soloist: connected")
                        told = False
                        self._ws, self.connected = ws, True
                        async for msg in ws:
                            if msg.type == aiohttp.WSMsgType.TEXT:
                                self._received(msg.data)
                except (OSError, aiohttp.ClientError, TimeoutError) as err:
                    if not told:
                        log.info("soloist: not reachable (%s)", err)
                        told = True
                finally:
                    was = self.connected
                    self._ws, self.connected, self.logged_in, self.playback = None, False, False, {}
                    if was:
                        log.info("soloist: connection lost")
                        TELEMETRY.count("gpi.spotify.soloist.disconnects", description="Connections to Soloist lost")
                        self.on_change()
                await asyncio.sleep(RETRY)

    def _received(self, data: str):
        try:
            message = json.loads(data)
            kind = message["type"]
        except (ValueError, KeyError, TypeError):
            log.warning("soloist: bad message %r", data[:200])
            return
        match kind:
            case "auth_state":
                self.logged_in = bool(message.get("logged_in"))
                if not self.logged_in:
                    self.playback = {}
                log.info("soloist: logged %s", "in" if self.logged_in else "out")
                self.on_change()
            case "device_changed":
                log.info("soloist: Spotify plays %s", "here" if message.get("is_active") else "elsewhere")
            case "playback_state":
                self.playback = message
                self.on_change()
            case "position_sync":
                if self.playback:
                    self.playback["position"] = message.get("position") or {}
            case "queue_changed":
                if self._queues is not None:
                    self._queues.append(message)
                    self._queue_seen.set()
            case "error":
                text = str(message.get("message") or "")
                log.warning("soloist: error: %s", text)
                TELEMETRY.count(
                    "gpi.spotify.soloist.errors",
                    attributes={"error": text[:60]},
                    unit="{error}",
                    description="Errors Soloist answered to commands",
                )
