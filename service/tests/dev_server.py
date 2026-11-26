"""Run the service API on the Mac with a fake MPD (no audio, no pad).

    .venv/bin/python -m tests.dev_server [--port 8765]

Lets the Flutter UI run against the real API: flutter run -d macos --dart-define=GPI_BACKEND=service

The upload page runs on http://127.0.0.1:8080 (code: GET /api/upload on the
API port). Uploaded files land in the temporary data dir; the fake MPD lists
.mp3/.m4a/.m4b files there on each rescan.

Spotify is a fake Soloist (fake_soloist.py): two saved Spotify items (a Conni
story and the album Summer Hits), and at start a phone has "cast" an album
that isn't saved (Forest Friends), so now playing (X) shows it and Y saves
it. To cast it again later: POST /dev/cast (optionally {"uri": ...}, one of
SPOTIFY below).
"""

import argparse
import asyncio
import io
import json
import sys
import tempfile
from pathlib import Path

from aiohttp import web
from PIL import Image

from gpi_service import library
from gpi_service.api import broadcast, make_app
from gpi_service.listen_timer import ListenTimer
from gpi_service.players import Players
from gpi_service.speech import Speech
from gpi_service.spotify_shelf import SpotifyShelf, add_routes as add_spotify_routes
from gpi_service.store import Store
from gpi_service.upload import Uploads, make_upload_app

from .fake_mpd import FakeMPD
from .fake_soloist import FakeSoloist

SONGS = {
    "fox": [(f"fox/{n:02}.m4b", f"Chapter {n}", 300.0 + n) for n in range(1, 7)],
    "songs": [(f"songs/{n:02}.mp3", f"Song {n}", 150.0 + n) for n in range(1, 9)],
    "moon": [(f"moon/{n:02}.mp3", f"Part {n}", 600.0) for n in range(1, 4)],
}

# What the fake Spotify knows: {uri: (name, [(track uri, title, seconds)])}.
CAST = "spotify:album:forest"
SPOTIFY = {
    CAST: ("Forest Friends", [(f"spotify:track:forest{n}", f"Forest Song {n}", 150.0 + n) for n in range(1, 7)]),
    "spotify:album:summer": ("Summer Hits", [(f"spotify:track:summer{n}", f"Summer Song {n}", 180.0 + n) for n in range(1, 11)]),
    "spotify:show:conni3": ("Conni Folge 3", [(f"spotify:episode:conni3-{n}", f"Teil {n}", 420.0) for n in range(1, 4)]),
    "spotify:show:owl": ("The Sleepy Owl", [(f"spotify:episode:owl{n}", f"Part {n}", 600.0) for n in range(1, 4)]),
}
COVER_COLORS = {CAST: "forestgreen", "spotify:album:summer": "orange", "spotify:show:conni3": "gold", "spotify:show:owl": "slateblue"}


class DevSoloist(FakeSoloist):
    """Time passes while it plays, so the UI's progress moves, and covers
    come from this server (`covers`: the address they are under)."""

    covers = ""

    def _report(self):
        notify, self.on_change = self.on_change, lambda: None
        try:
            super()._report()
        finally:
            self.on_change = notify
        if self.context_now:
            self.playback["position"]["speed"] = 1 if self.state == "playing" else 0
            cover = [{"url": f"{self.covers}/{self.context_now}", "size": "large"}]
            for key in ("item", "context"):
                self.playback[key]["decorations"]["visual_identity"]["cover"] = cover
        self.on_change()

    async def command(self, name: str, **fields) -> bool:
        if self.context_now:
            self.ms = int(self.position() * 1000)  # where it got to by itself
        return await super().command(name, **fields)

    async def tick(self):
        """Tracks end by themselves."""
        while True:
            await asyncio.sleep(1)
            if self.context_now and self.state == "playing" and self.position() >= self._tracks()[self.index][2]:
                self.track_ends()


def spotify_folder(library_dir: Path, item_id: str, uri: str, **meta):
    """A saved Spotify item, as spotify_shelf.py writes it."""
    folder = library_dir / item_id
    folder.mkdir(parents=True)
    tracks = [{"uri": u, "title": t, "duration": d} for u, t, d in SPOTIFY[uri][1]]
    (folder / "item.json").write_text(json.dumps({"source": "spotify", "uri": uri, "tracks": tracks} | meta))
    Image.new("RGB", (640, 640), COVER_COLORS[uri]).save(folder / "cover.jpg")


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
    library_dir = data / "library"
    spotify_folder(library_dir, "conni-3", "spotify:show:conni3", title="Conni Folge 3", kind="audiobook", series="Conni")
    spotify_folder(library_dir, "summer", "spotify:album:summer", title="Summer Hits", kind="album")
    store = Store(data / "gpi.db")
    mpd = FakeMPD(SONGS)
    soloist = DevSoloist(SPOTIFY)
    soloist.covers = f"http://127.0.0.1:{port}/dev/spotify-cover"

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
    player = Players(mpd, store, lambda m: app and broadcast(app, m), soloist)
    covers = data / "cache" / "covers"

    async def rescan():
        await library.scan(mpd, library_dir, covers, store)
        broadcast(app, {"type": "library"})
        await player.forget_missing()

    uploads = Uploads(store, library_dir, covers, rescan)
    uploads.set_screen(True)  # on the Mac: always open
    shelf = SpotifyShelf(player, uploads, rescan, lambda: broadcast(app, {"type": "spotify"}))
    # The learning games' clips from the checkout, out of the Mac's speakers.
    clips = Path(__file__).parents[2] / "app" / "assets" / "learn"
    speech = Speech(clips, ["afplay"] if sys.platform == "darwin" else None)
    timer = ListenTimer(store, player, speech, lambda m: app and broadcast(app, m))
    app = make_app(player, store, covers, uploads=uploads, library_dir=library_dir, spotify=shelf, speech=speech, timer=timer)
    timer.resume()

    async def spotify_cover(request: web.Request) -> web.Response:
        """What Spotify's CDN would serve for a cover."""
        out = io.BytesIO()
        Image.new("RGB", (640, 640), COVER_COLORS.get(request.match_info["uri"], "gray")).save(out, "JPEG")
        return web.Response(body=out.getvalue(), content_type="image/jpeg")

    async def cast(request: web.Request) -> web.Response:
        """A phone starts something on the GPi."""
        body = await request.json() if request.can_read_body else {}
        uri = body.get("uri", CAST)
        if uri not in SPOTIFY:
            raise web.HTTPBadRequest(text=f"uri is one of {', '.join(SPOTIFY)}")
        soloist.cast(uri)
        return web.json_response({"cast": uri})

    app.router.add_get("/dev/spotify-cover/{uri}", spotify_cover)
    app.router.add_post("/dev/cast", cast)
    await library.scan(mpd, data / "library", data / "cache" / "covers", store)
    await player.start()
    asyncio.create_task(player.watch())
    asyncio.create_task(soloist.tick())
    soloist.cast(CAST)  # a phone already plays an album that isn't saved
    runner = web.AppRunner(app)
    await runner.setup()
    await web.TCPSite(runner, "127.0.0.1", port).start()
    upload_app = make_upload_app(uploads)
    add_spotify_routes(upload_app, shelf, links=True)
    upload_runner = web.AppRunner(upload_app)
    await upload_runner.setup()
    await web.TCPSite(upload_runner, "127.0.0.1", 8080).start()
    print(f"dev server on http://127.0.0.1:{port}, data in {data}", flush=True)
    print(f"upload page on http://127.0.0.1:8080/?t={uploads.token()} (code {uploads.code()})", flush=True)
    await asyncio.Event().wait()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8765)
    asyncio.run(main(parser.parse_args().port))
