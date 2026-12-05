import asyncio

from aiohttp import web

from gpi_service import soloist as soloist_module
from gpi_service.soloist import Soloist, cover_of, duration_of, name_of

from .fake_soloist import entity

TRACK = entity("spotify:track:a", "Song A", 180.0)
ALBUM = entity("spotify:album:x", "Album X")


def playback(status="playing", ms=5000, speed=0):
    return {
        "type": "playback_state",
        "status": status,
        "item": TRACK,
        "context": ALBUM,
        "position": {"position_ms": ms, "timestamp_ms": 0, "speed": speed},
        "volume": 40,
        "options": {"shuffle": True, "repeat": "off"},
    }


async def _server(aiohttp_server, script):
    """A WebSocket server that greets like Soloist and runs `script(ws, msg)`
    for each command."""
    received = []

    async def handler(request):
        ws = web.WebSocketResponse()
        await ws.prepare(request)
        await ws.send_json({"type": "auth_state", "logged_in": True, "is_active": False, "device_name": "Helma"})
        await ws.send_json(playback())
        async for msg in ws:
            received.append(msg.json())
            await script(ws, received[-1])
        return ws

    app = web.Application()
    app.router.add_get("/", handler)
    server = await aiohttp_server(app)
    return server, received


async def _until(condition):
    for _ in range(200):
        if condition():
            return
        await asyncio.sleep(0.01)
    assert condition()


async def test_follows_state_and_sends_commands(aiohttp_server, monkeypatch):
    monkeypatch.setattr(soloist_module, "QUEUE_SETTLE", 0.05)

    async def script(ws, msg):
        if msg["command"] == "deactivate":  # here: the server goes away
            await ws.close()
        elif msg["command"] == "pause":
            await ws.send_json({"type": "command_result", "command": "pause"})
            await ws.send_json({"type": "position_sync", "position": {"position_ms": 9000, "timestamp_ms": 0, "speed": 0}})
            await ws.send_json(playback("paused", 9000))
        elif msg["command"] == "get_queue":
            # First a cut-off queue_changed of its own, then the answer.
            short = {"type": "queue_changed", "previous": [], "upcoming": [{"uid": "1", "source": "context", "item": entity("spotify:track:b", "Song B")}]}
            await ws.send_json(short)
            await ws.send_json(
                {
                    "type": "queue_changed",
                    "previous": [{"uid": "0", "source": "context", "item": entity("spotify:track:0", "Song 0")}],
                    "upcoming": [
                        {"uid": "1", "source": "context", "item": entity("spotify:track:b", "Song B")},
                        {"uid": "2", "source": "autoplay", "item": entity("spotify:track:z", "Not ours")},
                    ],
                }
            )

    server, received = await _server(aiohttp_server, script)
    changes = []
    client = Soloist(f"ws://127.0.0.1:{server.port}/", lambda: changes.append(client.status))
    assert not client.available and not await client.command("pause")
    task = asyncio.create_task(client.run())
    await _until(lambda: client.playback)
    assert client.available and (client.status, client.item_uri, client.context_uri) == ("playing", "spotify:track:a", "spotify:album:x")
    assert (client.volume, client.shuffle, client.repeat, client.position()) == (40, True, "off", 5.0)
    assert await client.command("pause")
    await _until(lambda: client.status == "paused")
    assert received[0] == {"type": "command", "command": "pause"} and client.position() == 9.0
    queue = await client.queue()
    assert [e["uri"] for e in queue] == ["spotify:track:0", "spotify:track:a", "spotify:track:b"], "played, current, upcoming"
    assert received[-1] == {"type": "command", "command": "get_queue", "limit": 0}
    await client.command("deactivate")
    await _until(lambda: not client.connected)
    assert not client.available and client.playback == {} and changes[-1] == "idle"
    task.cancel()


async def test_position_moves_while_playing():
    client = Soloist("ws://unused")
    client.playback = playback(ms=1000, speed=1)
    assert client.position() > 1000, "timestamp 0: long ago"


def test_entity_helpers():
    assert (name_of(TRACK), duration_of(TRACK), cover_of(TRACK)) == ("Song A", 180.0, "https://covers/spotify:track:a")
    assert (name_of(None), duration_of({}), cover_of({})) == ("", 0.0, None)
