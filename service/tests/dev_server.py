"""Run the service API on the Mac with a fake MPD (no audio, no pad).

    .venv/bin/python -m tests.dev_server [--port 8765]

Lets the Flutter UI run against the real API: flutter run -d macos --dart-define=GPI_BACKEND=service

The upload page runs on http://127.0.0.1:8080 (code: GET /api/upload on the
API port). Uploaded files land in the temporary data dir; the fake MPD lists
.mp3/.m4a/.m4b files there on each rescan.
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
from gpi_service.upload import Uploads, make_upload_app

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
    # A series of three stories.
    for n in (1, 2, 10):
        episode = data / "library" / f"conni-{n}"
        episode.mkdir(parents=True)
        (episode / "item.json").write_text(json.dumps({"title": f"Conni Folge {n}", "kind": "audiobook", "series": "Conni"}))
        Image.new("RGB", (600, 600), "gold").save(episode / "cover.jpg")
        SONGS[f"conni-{n}"] = [(f"conni-{n}/{t:02}.mp3", f"Teil {t}", 400.0) for t in range(1, 4)]
    store = Store(data / "gpi.db")
    mpd = FakeMPD(SONGS)
    library_dir = data / "library"

    async def update():
        """Like MPD: the demo songs plus audio files uploaded since."""
        mpd.songs = dict(SONGS)
        for folder in library_dir.iterdir():
            files = sorted(f.name for f in folder.iterdir() if f.suffix in (".mp3", ".m4a", ".m4b"))
            if files:
                mpd.songs[folder.name] = [(f"{folder.name}/{f}", Path(f).stem, 180.0) for f in files]
        return "1"

    mpd.update = update
    app = None
    player = Player(mpd, store, lambda m: app and broadcast(app, m))
    covers = data / "cache" / "covers"

    async def rescan():
        await library.scan(mpd, library_dir, covers, store)
        broadcast(app, {"type": "library"})
        await player.forget_missing()

    uploads = Uploads(store, library_dir, covers, rescan)
    uploads.set_screen(True)  # on the Mac: always open
    app = make_app(player, store, covers, uploads=uploads, library_dir=library_dir)
    await library.scan(mpd, data / "library", data / "cache" / "covers", store)
    await player.start()
    asyncio.create_task(player.watch())
    runner = web.AppRunner(app)
    await runner.setup()
    await web.TCPSite(runner, "127.0.0.1", port).start()
    upload_runner = web.AppRunner(make_upload_app(uploads))
    await upload_runner.setup()
    await web.TCPSite(upload_runner, "127.0.0.1", 8080).start()
    print(f"dev server on http://127.0.0.1:{port}, data in {data}", flush=True)
    print(f"upload page on http://127.0.0.1:8080/?t={uploads.token()} (code {uploads.code()})", flush=True)
    await asyncio.Event().wait()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8765)
    asyncio.run(main(parser.parse_args().port))
