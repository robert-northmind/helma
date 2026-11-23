"""Run the service API on the Mac with a fake MPD (no audio, no pad).

    .venv/bin/python -m tests.dev_server [--port 8765]

Lets the Flutter UI run against the real API: flutter run -d macos --dart-define=GPI_BACKEND=service
"""

import argparse
import asyncio
import json
import tempfile
from pathlib import Path

from aiohttp import web
from PIL import Image

from gpi_service import library
from gpi_service.api import broadcast, make_app
from gpi_service.player import Player
from gpi_service.store import Store

from .fake_mpd import FakeMPD

SONGS = {
    "fox": [(f"fox/{n:02}.m4b", f"Chapter {n}", 300.0 + n) for n in range(1, 7)],
    "songs": [(f"songs/{n:02}.mp3", f"Song {n}", 150.0 + n) for n in range(1, 9)],
    "moon": [(f"moon/{n:02}.mp3", f"Part {n}", 600.0) for n in range(1, 4)],
}


async def main(port: int):
    data = Path(tempfile.mkdtemp(prefix="gpi-dev-"))
    for item_id, color in [("fox", "seagreen"), ("songs", "tomato")]:
        (data / "library" / item_id).mkdir(parents=True)
        Image.new("RGB", (800, 800), color).save(data / "library" / item_id / "cover.jpg")
    (data / "library" / "fox" / "item.json").write_text(json.dumps({"title": "The Brave Little Fox"}))
    store = Store(data / "gpi.db")
    mpd = FakeMPD(SONGS)
    app = None
    player = Player(mpd, store, lambda m: app and broadcast(app, m))
    app = make_app(player, store, data / "cache" / "covers")
    await library.scan(mpd, data / "library", data / "cache" / "covers", store)
    await player.start()
    asyncio.create_task(player.watch())
    runner = web.AppRunner(app)
    await runner.setup()
    await web.TCPSite(runner, "127.0.0.1", port).start()
    print(f"dev server on http://127.0.0.1:{port}, data in {data}", flush=True)
    await asyncio.Event().wait()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8765)
    asyncio.run(main(parser.parse_args().port))
