"""Local HTTP/WebSocket API for the UI, bound to loopback only.

HTTP
    GET /api/library        [{id, title, kind, source, trackCount, cover,
                              resumeTrack, resumeTrackTitle, resumePosition}]
    GET /covers/<id>.jpg    pre-sized cover (240x240 JPEG)
WebSocket /api/ws (JSON messages)
    service -> UI  {"type": "state", itemId, trackIndex, trackCount,
                    trackTitle, position, duration, playing}   on change
                   {"type": "button", "action": "left"|"right"|"up"|"down"|
                    "a"|"b"|"x"|"y"|"select"|"start"|"home", "pressed": bool}
                   {"type": "library"}   the library changed: GET it again
                   {"type": "screen", "on": bool}   on connect and on change;
                    off: draw black (the first press after it only wakes and
                    isn't sent as a button)
                   {"type": "status", "wifi": "connected"|"searching"|
                    "disconnected"|"off", "bars": 0-4, "clock": bool}
                    on connect and on change; clock: the time is right
                    (synced this boot)
    UI -> service  {"type": "play", "itemId": "..."} | {"type": "toggle"} |
                   {"type": "next"} | {"type": "prev"} |
                   {"type": "seek", "by": seconds}      (negative: back)
"""

import asyncio
import json
import logging
import re
from pathlib import Path
from urllib.parse import quote

from aiohttp import WSCloseCode, WSMsgType, web

from .player import Player
from .status import Status
from .screen import Screen
from .store import Store

log = logging.getLogger(__name__)

PLAYER = web.AppKey("player", Player)
STORE = web.AppKey("store", Store)
COVERS = web.AppKey("covers", Path)
SOCKETS = web.AppKey("sockets", set)
SCREEN = web.AppKey("screen", Screen)
STATUS = web.AppKey("status", Status)

_SAFE_ID = re.compile(r"^[^/\\\x00]+$")


def make_app(
    player: Player,
    store: Store,
    cover_dir: Path,
    screen: Screen | None = None,
    status: Status | None = None,
) -> web.Application:
    app = web.Application()
    if screen is not None:
        app[SCREEN] = screen
    if status is not None:
        app[STATUS] = status
    app[PLAYER] = player
    app[STORE] = store
    app[COVERS] = cover_dir
    app[SOCKETS] = set()
    app.router.add_get("/api/library", _library)
    app.router.add_get("/covers/{id}.jpg", _cover)
    app.router.add_get("/api/ws", _ws)
    app.on_shutdown.append(_close_sockets)
    return app


async def _close_sockets(app: web.Application):
    """Open WebSockets would otherwise hold up shutdown (the UI never closes
    its own); the UI reconnects to the next service."""
    for ws in list(app[SOCKETS]):
        await ws.close(code=WSCloseCode.GOING_AWAY, message=b"shutdown")


_sends: set[asyncio.Task] = set()


def broadcast(app: web.Application, message: dict):
    """Send to every connected UI without waiting for slow sockets."""
    data = json.dumps(message)
    for ws in list(app[SOCKETS]):
        if not ws.closed:
            task = asyncio.create_task(_send(ws, data))
            _sends.add(task)
            task.add_done_callback(_sends.discard)


async def _send(ws: web.WebSocketResponse, data: str):
    try:
        await ws.send_str(data)
    except ConnectionError:
        pass


async def _library(request: web.Request) -> web.Response:
    store = request.app[STORE]
    out = []
    for i in store.items():
        track, position = store.resume(i.id)
        tracks = store.tracks(i.id)
        out.append(
            {
                "id": i.id,
                "title": i.title,
                "kind": i.kind,
                "source": i.source,
                "trackCount": i.track_count,
                "cover": f"/covers/{quote(i.id)}.jpg" if i.has_cover else None,
                "resumeTrack": track,
                "resumeTrackTitle": tracks[track].title if track < len(tracks) else "",
                "resumePosition": position,
            }
        )
    return web.json_response(out)


async def _cover(request: web.Request) -> web.StreamResponse:
    item_id = request.match_info["id"]
    path = request.app[COVERS] / f"{item_id}.jpg"
    if not _SAFE_ID.match(item_id) or not path.is_file():
        raise web.HTTPNotFound()
    return web.FileResponse(path, headers={"Cache-Control": "max-age=3600"})


async def _ws(request: web.Request) -> web.WebSocketResponse:
    ws = web.WebSocketResponse(heartbeat=30)
    await ws.prepare(request)
    app = request.app
    app[SOCKETS].add(ws)
    player = app[PLAYER]
    try:
        await ws.send_json(player.state())
        if SCREEN in app:
            await ws.send_json(app[SCREEN].message())
        if STATUS in app:
            await ws.send_json(app[STATUS].message())
        async for msg in ws:
            if msg.type != WSMsgType.TEXT:
                continue
            try:
                cmd = json.loads(msg.data)
                await _command(player, cmd)
            except (ValueError, KeyError, TypeError) as err:
                log.warning("bad message %r: %s", msg.data[:200], err)
    finally:
        app[SOCKETS].discard(ws)
    return ws


async def _command(player: Player, cmd: dict):
    match cmd["type"]:
        case "play":
            await player.play(str(cmd["itemId"]))
        case "toggle":
            await player.toggle()
        case "next":
            await player.next()
        case "prev":
            await player.previous()
        case "seek":
            await player.seek_by(float(cmd["by"]))
        case other:
            log.warning("unknown command %r", other)
