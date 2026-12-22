"""Putting Spotify albums, playlists and audiobooks on Helma's shelves.

A saved one is a library folder like any other (library.py): its item.json
names the Spotify URI and lists the tracks; title, kind, series and cover
are edited like a local item's. Nothing is downloaded but the cover.

Two ways in, both for parents:
- save what Spotify is playing on Helma (started from a phone, with the
  Helma picked as the speaker): from Helma's now-playing screen or from the
  Manage library page
- a Spotify link pasted on the Manage library page

Either way the tracks are read by loading it muted, and for an audiobook
stepping through its chapters (SpotifyPlayer.read_tracks): a few seconds in which Spotify playback
pauses. Saving what plays then continues where it was, as the new item.
"""

import json
import logging
import re
from collections.abc import Awaitable, Callable

from aiohttp import web

from .library import KINDS, read_meta
from .players import Players
from .soloist_setup import SetupError, SoloistSetup
from .soloist import cover_of, creator_of, duration_of, name_of
from .spotify import PLAYING
from .upload import Fetch, Uploads, http_fetch

log = logging.getLogger(__name__)

# What a shelf item can be. Tracks and artists can't.
TYPES = ("album", "playlist", "show", "audiobook")
STORY_TYPES = ("show", "audiobook")  # suggested as a story; the parent decides
_LINK = re.compile(r"^https?://open\.spotify\.com/(?:intl-[a-z-]+/)?(\w+)/([A-Za-z0-9]{1,40})(?:[/?#].*)?$")
_URI = re.compile(r"^spotify:(\w+):([A-Za-z0-9]{1,40})$")


class ShelfError(Exception):
    """`code` is for the UI and the page to say it in their language."""

    def __init__(self, code: str, message: str, item_id: str | None = None):
        super().__init__(message)
        self.code = code
        self.item_id = item_id


def parse_link(link: str) -> str | None:
    """A Spotify URI from a share link or a URI, for the types that can be
    saved; None for anything else."""
    link = link.strip()
    match = _LINK.match(link) or _URI.match(link)
    if not match or match.group(1) not in TYPES:
        return None
    return f"spotify:{match.group(1)}:{match.group(2)}"


class SpotifyShelf:
    def __init__(
        self,
        players: Players,
        uploads: Uploads,
        rescan: Callable[[], Awaitable[None]],
        on_change: Callable[[], None] = lambda: None,
        fetch: Fetch = http_fetch,
        setup: SoloistSetup | None = None,
    ):
        """`rescan` indexes the library now; `on_change` runs when info()
        changed."""
        assert players.spotify is not None
        self.players = players
        self.player = players.spotify
        self.soloist = self.player.soloist
        self.uploads = uploads
        self.store = uploads.store
        self._rescan = rescan
        self._on_change = on_change
        self._fetch = fetch
        self.setup = setup
        self._told: dict | None = None
        self._busy = False
        players.on_spotify_change = self.changed

    def info(self) -> dict:
        """{available, setup, playing}: setup: SoloistSetup.status() or
        null when it isn't set up from here; whether Spotify can play (Soloist runs and
        is logged in), and what it has loaded: {uri, type, saveable (an
        album, playlist or audiobook), title, kind (a suggestion),
        trackTitle, artist (the track's; "" if unknown), cover (Spotify's
        URL) | null, playing, itemId: the saved item it is, or null} |
        null."""
        s = self.soloist
        playing = None
        uri = s.context_uri
        if s.available and uri and s.status != "idle" and not self._busy:
            kind = uri.split(":")[1] if uri.count(":") >= 2 else ""
            saved = self.store.item_by_uri(uri)
            current = s.playback.get("item")
            playing = {
                "uri": uri,
                "type": kind,
                "saveable": kind in TYPES,
                "title": name_of(s.context),
                "kind": "audiobook" if kind in STORY_TYPES else "album",
                "trackTitle": name_of(current),
                "artist": creator_of(current),
                "cover": cover_of(s.context) or cover_of(current),
                "playing": s.status in PLAYING,
                "itemId": saved.id if saved else None,
            }
        setup = self.setup.status() if self.setup else None
        return {"available": s.available, "setup": setup, "playing": playing}

    def changed(self):
        info = self.info()
        if info != self._told:
            self._told = info
            self._on_change()

    async def save_playing(self, kind: str, series: str | None = None, title: str | None = None) -> str:
        """Save what Spotify has loaded; returns the new item's id. Playback
        continues where it was, as that item."""
        s = self.soloist
        uri = s.context_uri
        if not s.available or not uri or s.status == "idle":
            raise ShelfError("nothing_playing", "Spotify isn't playing anything on Helma")
        was = (s.item_uri, s.position(), s.status in PLAYING)
        cover = cover_of(s.context) or cover_of(s.playback.get("item"))
        item_id, tracks = await self._save(uri, kind, series, title or name_of(s.context), cover)
        index = next((n for n, t in enumerate(tracks) if t["uri"] == was[0]), 0)
        self.store.save_resume(item_id, index, was[1] if tracks[index]["uri"] == was[0] else 0.0)
        if was[2]:
            await self.players.play(item_id)
        else:
            self.players.cue_spotify(item_id)
        self.changed()
        return item_id

    async def add_link(self, link: str, kind: str, series: str | None = None, title: str | None = None) -> str:
        """Save the album, playlist or audiobook a Spotify link points at.
        A Spotify item that was playing continues after."""
        uri = parse_link(link)
        if uri is None:
            raise ShelfError("bad_link", "not a link to a Spotify album, playlist or audiobook")
        if not self.soloist.available:
            raise ShelfError("unavailable", "Spotify isn't available on Helma")
        resume = self.player.item_id if self.player.playing else None
        item_id, _ = await self._save(uri, kind, series, title, None)
        if resume is not None:
            await self.players.play(resume)
        self.changed()
        return item_id

    async def _save(self, uri: str, kind: str, series: str | None, title: str | None, cover: str | None):
        if kind not in KINDS:
            raise ShelfError("bad_kind", f"kind is one of {', '.join(KINDS)}")
        if uri.split(":")[1] not in TYPES:
            raise ShelfError("bad_type", "only albums, playlists and audiobooks can be saved")
        saved = self.store.item_by_uri(uri)
        if saved is not None:
            raise ShelfError("already_saved", "already on Helma", saved.id)
        if self._busy:
            raise ShelfError("busy", "another one is being saved")
        self._busy = True
        try:
            entities = await self.player.read_tracks(uri)
            if not entities:
                raise ShelfError("not_loaded", "Spotify didn't load it")
            tracks = [{"uri": e["uri"], "title": name_of(e), "duration": duration_of(e)} for e in entities]
            # After loading: a link comes without a name or a cover.
            title = (title or "").strip() or name_of(self.soloist.context) or "Spotify"
            cover = cover or cover_of(self.soloist.context) or cover_of(entities[0])
            item_id = self.uploads.create(title, kind, series)
            folder = self.uploads.folder(item_id)
            self.uploads.write_meta(folder, read_meta(folder) | {"source": "spotify", "uri": uri, "tracks": tracks})
            data = await self._fetch(cover, None) if cover else None
            if isinstance(data, bytes):
                try:
                    self.uploads.save_cover(folder, data)
                except web.HTTPException as err:
                    log.warning("Spotify cover not usable: %s", err.text)
            await self._rescan()
            log.info("saved a Spotify %s with %d tracks", uri.split(":")[1], len(tracks))
            return item_id, tracks
        finally:
            self._busy = False


# HTTP, the same on the UI's loopback API and on the upload site (there
# behind its cookie):
#     GET  /api/spotify        info() plus {"enabled": bool}: false when the
#                              service runs without Spotify
#     POST /api/spotify/save   {"kind": "album" | "audiobook", "series"?,
#                              "title"?} -> 201 {"id"}: saves what plays
#     POST /api/spotify/add    {"link", "kind", "series"?, "title"?} -> 201
#                              {"id"} (upload site only)
#     POST /api/spotify/key    {"key"} -> 204: stores the Soloist API key
#                              and starts Spotify's player (soloist_setup.py;
#                              upload site only); 400 bad_key, 502 download
#                              | failed
#     Errors: 409 {"error", "code", "id"?} with code nothing_playing |
#     already_saved (id: the item) | busy | unavailable; 400 bad_link |
#     bad_kind | bad_type; 502 not_loaded; 404 while Spotify is off.

SHELF = web.AppKey("spotify_shelf", SpotifyShelf)
_STATUS = {"bad_link": 400, "bad_kind": 400, "bad_type": 400, "bad_key": 400, "not_loaded": 502, "download": 502, "failed": 502}


def add_routes(app: web.Application, shelf: SpotifyShelf | None, links: bool = False):
    if shelf is not None:
        app[SHELF] = shelf
    app.router.add_get("/api/spotify", _info)
    app.router.add_post("/api/spotify/save", _save_playing)
    if links:
        app.router.add_post("/api/spotify/add", _add_link)
        app.router.add_post("/api/spotify/key", _set_key)


async def _info(request: web.Request) -> web.Response:
    shelf = request.app.get(SHELF)
    if shelf is None:
        return web.json_response({"enabled": False, "available": False, "setup": None, "playing": None})
    return web.json_response({"enabled": True} | shelf.info())


async def _body(request: web.Request) -> tuple[SpotifyShelf, dict]:
    shelf = request.app.get(SHELF)
    if shelf is None:
        raise web.HTTPNotFound()
    try:
        body = await request.json()
    except ValueError:
        body = None
    if not isinstance(body, dict):
        raise web.HTTPBadRequest(text="expected a JSON object")
    series = body.get("series")
    body["series"] = series.strip() or None if isinstance(series, str) else None
    body["title"] = body["title"].strip() or None if isinstance(body.get("title"), str) else None
    return shelf, body


def _failed(err: "ShelfError | SetupError") -> web.Response:
    item_id = getattr(err, "item_id", None)
    body = {"error": str(err), "code": err.code} | ({"id": item_id} if item_id else {})
    return web.Response(text=json.dumps(body), content_type="application/json", status=_STATUS.get(err.code, 409))


async def _save_playing(request: web.Request) -> web.Response:
    shelf, body = await _body(request)
    try:
        item_id = await shelf.save_playing(str(body.get("kind") or "album"), body["series"], body["title"])
    except ShelfError as err:
        return _failed(err)
    return web.json_response({"id": item_id}, status=201)


async def _add_link(request: web.Request) -> web.Response:
    shelf, body = await _body(request)
    try:
        item_id = await shelf.add_link(str(body.get("link") or ""), str(body.get("kind") or "album"), body["series"], body["title"])
    except ShelfError as err:
        return _failed(err)
    return web.json_response({"id": item_id}, status=201)


async def _set_key(request: web.Request) -> web.Response:
    shelf, body = await _body(request)
    if shelf.setup is None:
        raise web.HTTPNotFound()
    try:
        await shelf.setup.set_key(str(body.get("key") or ""))
    except SetupError as err:
        return _failed(err)
    shelf.changed()
    return web.Response(status=204)
