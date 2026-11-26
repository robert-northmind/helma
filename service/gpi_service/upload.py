"""Managing the library from a phone or computer on the home network.

The upload site listens on all interfaces (port 8080), separate from the
UI's loopback API. It serves one page (web/index.html) and a small JSON API
that edits the library folders: one folder per cover, as described in
library.py. After a change the library is rescanned (debounced) and the UI
told {"type": "library"}.

The site is only open while the GPi shows its Manage library screen, and for
OPEN_AFTER (15 min) after that screen closes or the page was last used,
whichever is later; a running upload isn't cut off. While closed, / says to
open the screen and everything else answers 503.

Access needs a token in a cookie, got one of two ways:
- the QR code on the GPi (Settings -> Parent mode -> Manage library) opens /?t=<token>, which
  sets the cookie and redirects to /
- the 4-digit code shown next to it, entered on the page: POST /api/pair
Both stay the same until reset (POST /api/upload/reset on the loopback API).

The same site, cookie and code also take the password of a Wi-Fi network
the GPi is adding (Parent mode -> Wi-Fi, a network nearby): /wifi, whose QR
code the GPi shows then. Only the password crosses the network; the GPi
picked the network itself (see wifi.py, "Adding").

Upload site (http://<gpi>:8080)
    GET  /                        the page (without the cookie it asks for
                                  the code)
    GET  /?t=<token>              sets the cookie, redirects to /
    GET  /wifi, /wifi?t=<token>   the same for the Wi-Fi password page
                                  (web/wifi.html)
    GET  /api/language            {"language": "en" | "sv" | "de"}: the
                                  GPi's language (store.current_language),
                                  which the page uses unless its own picker
                                  overrides it (kept in the browser only).
                                  The page also gets it at once, as
                                  <html lang> of the served index.html.
    POST /api/pair                {"code": "1234"} -> 204 + cookie | 403;
                                  429 after 5 wrong codes in a minute
    --- cookie required below (401 without) ---
    GET  /api/network             {ssid, state, error} of the network being
                                  added (see Wifi.adding) | 404 not_adding
    POST /api/network             {"password"} -> 202, then GET above until
                                  it's connected or failed; 409 not_adding |
                                  busy; 400 bad_password (WPA: 8-63
                                  characters or 64 hex digits)
    GET  /api/items               [{id, title, kind, source, series, cover,
                                   lastPlayed, files: [{name, title,
                                   duration}]}]   by title; source: "local"
                                  | "spotify" (no files: its tracks are
                                  Spotify's, see spotify_shelf.py, which
                                  also adds /api/spotify here); lastPlayed:
                                  Unix time or null (the GPi's shelf order);
                                  files in play order; title: the name set
                                  here, else the file's tag, else its name
                                  cover: "/covers/<id>.jpg?v=<mtime>" | null
    POST /api/items               {"title", "kind", "series"?} -> 201 {"id"};
                                  the id is made from the title (unique)
    PATCH /api/items/<id>         {"title"?, "kind"?, "series"?} -> 204
    DELETE /api/items/<id>        the folder and everything in it -> 204
    PUT  /api/items/<id>/files/<name>   body: the file's bytes (streamed;
                                  any size) -> 201. Audio only: .mp3 .m4a
                                  .m4b .aac .ogg .opus .flac .wav (else
                                  415). Same name replaces. Played in file
                                  name order. 409 spotify_item: not into
                                  a Spotify item (also for move below)
    DELETE /api/items/<id>/files/<name> -> 204
    PATCH /api/items/<id>/files/<name>  {"title": str | null} -> 204: the
                                  name shown on the GPi (null: the tag's)
    PUT  /api/items/<id>/order    {"files": [names]} -> 204: play order;
                                  must list every file once (else 400)
    POST /api/items/<id>/move     {"files": [names], "to": "<id>"} or
                                  {"files": [names], "new": {"title",
                                  "kind"?, "series"?}} -> 200 {"id"}: moves
                                  the files to the end of another item or
                                  into a new one (split; kind and series
                                  default to this item's). A name taken
                                  there gets " (2)". Moving every file
                                  leaves this item empty (not deleted).
                                  A resume point on a moved file moves into
                                  an existing item (unless that one was
                                  played later); a new item starts at the
                                  beginning.
    PUT  /api/items/<id>/cover    body: image bytes (JPEG/PNG/HEIC as the
                                  browser sends it; resized here) -> 204
    POST /api/items/<id>/cover    {"url": one from cover-search} -> 204
    GET  /api/cover-search?q=...  [{url, thumb, title, source}] up to ~24
                                  candidates from Apple (iTunes Search) and
                                  Deezer; the query goes to them, nothing
                                  else does
    GET  /covers/<id>.jpg         the cover
    GET  /api/series              [{name, kind, count, cover, ownCover}]
                                  by name; cover: its own, else its first
                                  episode's, else null; ownCover: bool
    PATCH /api/series/<name>      {"name"} -> 204: renames it in every item
                                  (merges into an existing series of that
                                  name). ?kind=audiobook|album: only on
                                  that shelf (also for DELETE below)
    PUT  /api/series/<name>/cover   image bytes -> 204
    POST /api/series/<name>/cover   {"url": one from cover-search} -> 204
    DELETE /api/series/<name>/cover -> 204: back to the first episode's
    DELETE /api/series/<name>     -> 204: ungroups it: its items stay, with
                                  no series; its own cover is deleted
    GET  /covers/series/<slug>.jpg  a series cover

    kind: "album" (music: songs, albums, mixes) | "audiobook" (stories:
          audiobooks, radio plays). Both resume where they stopped.
          ("playlist" from before reads as "album".)
    series: a name ("Conni", "Peppa Pig") grouping items of one kind on the
          GPi, or null. Stored in item.json; a series exists while an item
          names it. Its own cover is <library>/.series/<slug>.jpg.
    Several items at once (select on the page): one request per item.
    item.json also keeps "order" (file names) and "titles" ({file: name})
    when set here; library.py applies both.
    Errors: JSON {"error": "...", "code"?: "..."} with 400/401/403/404/409/
    413/415/429, 503 while closed. "error" is English; "code", on those a
    parent can run into, is what the page shows in its language:
        needs_code (401), wrong_code (403), too_many_tries (429),
        closed (503), not_found (404), full (413), image_too_big (413),
        not_audio (415), not_image (415), cover_download, needs_title,
        empty_title, empty_name, series_too_long (400)

Loopback API additions (api.py), for the Manage library screen on the GPi
    GET  /api/upload              {"url": "http://<ip>:8080/?t=<token>" |
                                   null (no Wi-Fi), "address":
                                   "<hostname>.local:8080", "code": "1234"}
    POST /api/upload/reset        new token and code (old links stop working)
    POST /api/upload/open         {"open": bool}: the Manage library screen opened
                                  or closed (closed: the site stays open
                                  OPEN_AFTER more)
    GET /api/upload also reports "open": bool
"""

import asyncio
import io
import json
import os
import logging
import secrets
import shutil
import time
from collections.abc import Awaitable, Callable
from pathlib import Path

import aiohttp
from aiohttp import web

from .library import (
    COVER_NAMES,
    KINDS,
    SERIES_DIR,
    make_cover,
    natural_key,
    play_order,
    read_kind,
    read_meta,
    read_series,
    read_spotify,
    series_cover,
    slug,
    track_titles,
)
from .store import LANGUAGES, Store, current_language
from .telemetry import TELEMETRY, trace_requests
from .wifi import Wifi

log = logging.getLogger(__name__)

PORT = 8080
AUDIO = (".mp3", ".m4a", ".m4b", ".aac", ".ogg", ".opus", ".flac", ".wav")
COOKIE = "gpi_upload"
RESCAN_AFTER = 1.5  # s after the last change
OPEN_AFTER = 15 * 60  # s the site stays open after the screen or the last use
MIN_FREE = 200 * 1024 * 1024  # bytes kept free on the data partition
COVER_MAX = 1000  # px; library.py makes the 240 px copy the UI shows
WEB = Path(__file__).parent / "web"

UPLOADS = web.AppKey("uploads", "Uploads")
WIFI = web.AppKey("wifi", Wifi)

Fetch = Callable[[str, dict | None], Awaitable[bytes | dict | None]]


async def http_fetch(url: str, params: dict | None) -> bytes | dict | None:
    """GET JSON (when `params` is given) or bytes; None on any failure."""
    try:
        timeout = aiohttp.ClientTimeout(total=10)
        async with aiohttp.ClientSession(timeout=timeout) as session:
            async with session.get(url, params=params) as resp:
                resp.raise_for_status()
                if params is not None:
                    return await resp.json(content_type=None)
                return await resp.read()
    except (aiohttp.ClientError, OSError, ValueError) as err:
        log.warning("fetch %s: %s", url, err)
        return None


def local_ip() -> str | None:
    """This device's address on the home network, or None without one."""
    import socket

    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        try:
            s.connect(("192.0.2.1", 9))  # no packet is sent: only picks a route
            ip = s.getsockname()[0]
        except OSError:
            return None
    return None if ip.startswith("127.") else ip


def info(uploads: "Uploads", port: int = PORT, ip: str | None = None, hotspot: bool = False) -> dict:
    """What the GPi's Manage library and Add network screens show.
    hotspot: `ip` is the GPi on its own Wi-Fi, where a phone may not
    resolve .local names: the Wi-Fi page's address is the IP too."""
    import socket

    ip = ip if ip is not None else local_ip()
    address = f"{socket.gethostname()}.local:{port}"
    return {
        "open": uploads.is_open(),
        "url": f"http://{ip}:{port}/?t={uploads.token()}" if ip else None,
        "address": address,
        "code": uploads.code(),
        # The Wi-Fi password page (Parent mode -> Wi-Fi -> a network nearby)
        "wifiUrl": f"http://{ip}:{port}/wifi?t={uploads.token()}" if ip else None,
        "wifiAddress": f"{ip}:{port}/wifi" if hotspot else f"{address}/wifi",
    }


def safe_name(name: str) -> str | None:
    """A plain file or folder name inside the library, or None."""
    if not name or "/" in name or "\\" in name or "\x00" in name or name.startswith("."):
        return None
    return name if len(name.encode()) <= 200 else None


class Uploads:
    """Library folders as the upload page sees them, plus access."""

    def __init__(
        self,
        store: Store,
        library_dir: Path,
        cover_dir: Path,
        rescan: Callable[[], Awaitable[None]],
        fetch: Fetch = http_fetch,
    ):
        self.store = store
        self.library_dir = library_dir
        self.cover_dir = cover_dir
        self._rescan = rescan
        self._fetch = fetch
        self._timer: asyncio.TimerHandle | None = None
        self._scan: asyncio.Task | None = None
        self._candidates: set[str] = set()  # cover URLs offered by cover-search
        self._wrong: list[float] = []  # times of wrong codes
        self._screen = False  # the GPi shows Manage library
        self._used = float("-inf")  # monotonic time of the last use

    # Open or closed

    def set_screen(self, shown: bool):
        self._screen = shown
        self.used()

    def used(self):
        self._used = time.monotonic()

    def is_open(self) -> bool:
        return self._screen or time.monotonic() - self._used < OPEN_AFTER

    # Access

    def token(self) -> str:
        if not self.store.setting("upload_token"):
            self.reset()
        return self.store.setting("upload_token")

    def code(self) -> str:
        self.token()
        return self.store.setting("upload_code")

    def reset(self):
        self.store.set_setting("upload_token", secrets.token_urlsafe(24))
        self.store.set_setting("upload_code", f"{secrets.randbelow(10000):04}")

    def allowed(self, request: web.Request) -> bool:
        return secrets.compare_digest(request.cookies.get(COOKIE, ""), self.token())

    def check_code(self, code: str) -> bool | None:
        """True/False, or None while locked after too many wrong codes."""
        now = time.monotonic()
        self._wrong = [t for t in self._wrong if now - t < 60]
        if len(self._wrong) >= 5:
            return None
        if secrets.compare_digest(code.strip(), self.code()):
            return True
        self._wrong.append(now)
        return False

    # Rescan

    def changed(self):
        """Rescan shortly after the last change."""
        if self._timer is not None:
            self._timer.cancel()
        self._timer = asyncio.get_running_loop().call_later(RESCAN_AFTER, self._start_scan)

    def _start_scan(self):
        self._timer = None
        if self._scan is not None and not self._scan.done():
            self.changed()  # one at a time: try again after this one
            return
        self._scan = asyncio.create_task(self._run_scan())

    async def _run_scan(self):
        try:
            await self._rescan()
        except Exception:
            log.exception("rescan failed")

    async def flush(self):
        """Tests: run a pending rescan now."""
        if self._timer is not None:
            self._timer.cancel()
            self._timer = None
            self._scan = asyncio.create_task(self._run_scan())
        if self._scan is not None:
            await self._scan

    # Items

    def folder(self, item_id: str) -> Path:
        name = safe_name(item_id)
        folder = self.library_dir / name if name else None
        if folder is None or not folder.is_dir():
            raise _error(web.HTTPNotFound, "no such item", "not_found")
        return folder

    def items(self) -> list[dict]:
        known = {i.id: i for i in self.store.items()}
        played = self.store.played_at()
        out = []
        for folder in sorted(self.library_dir.iterdir(), key=lambda p: p.name.lower()):
            if not folder.is_dir() or folder.name.startswith("."):
                continue
            out.append(self.item(folder, known.get(folder.name), played))
        return out

    def item(self, folder: Path, known=None, played: dict | None = None) -> dict:
        meta = read_meta(folder)
        scanned = {Path(t.file).name: t for t in self.store.tracks(folder.name)} if known else {}
        files = self.files(folder, meta)
        titles = track_titles(meta)
        kind = self.kind(folder, meta, known)
        # Also for items without audio yet, which the scan skips.
        cover = self.cover_dir / f"{folder.name}.jpg"
        has_cover = make_cover(folder, cover)
        return {
            "id": folder.name,
            "title": str(meta.get("title") or folder.name),
            "kind": kind,
            "source": "spotify" if read_spotify(meta) is not None else "local",
            "series": read_series(meta),
            "lastPlayed": played.get(folder.name) if played is not None else None,
            "cover": f"/covers/{folder.name}.jpg?v={int(cover.stat().st_mtime)}" if has_cover else None,
            "files": [
                {
                    "name": f,
                    "title": titles.get(f) or (scanned[f].title if f in scanned else Path(f).stem),
                    "duration": scanned[f].duration if f in scanned else 0,
                }
                for f in files
            ],
        }

    @staticmethod
    def files(folder: Path, meta: dict | None = None) -> list[str]:
        """The item's audio file names in play order."""
        names = [f.name for f in folder.iterdir() if f.is_file() and f.suffix.lower() in AUDIO and not f.name.startswith(".")]
        return play_order(names, read_meta(folder) if meta is None else meta)

    def file(self, folder: Path, name: str) -> Path:
        name = safe_name(name)
        path = folder / name if name else None
        if path is None or not path.is_file() or path.suffix.lower() not in AUDIO:
            raise _error(web.HTTPNotFound, "no such file", "not_found")
        return path

    def keep_resume(self, item_id: str, files: list[str]):
        """After the files changed (order, moves, deletes): the resume point
        stays on its file. It counts tracks in the scanned order."""
        row = self.store.resume_row(item_id)
        scanned = [Path(t.file).name for t in self.store.tracks(item_id)]
        if row is None or self.store.item(item_id) is None or row[0] >= len(scanned):
            return
        name = scanned[row[0]]
        self.store.put_resume(item_id, (files.index(name), row[1], row[2]) if name in files else (0, 0.0, row[2]))

    def set_order(self, folder: Path, files: list[str]):
        self.write_meta(folder, read_meta(folder) | {"order": files})
        self.keep_resume(folder.name, files)

    def move(self, src: Path, names: list[str], dst: Path) -> list[str]:
        """Move files from one item's folder to the end of another's;
        returns their names there."""
        src_meta, dst_meta = read_meta(src), read_meta(dst)
        src_titles, dst_titles = track_titles(src_meta), track_titles(dst_meta)
        dst_files = self.files(dst, dst_meta)
        tracks = {Path(t.file).name: t for t in self.store.tracks(src.name)}
        scanned = list(tracks)
        row = self.store.resume_row(src.name)
        resumed = scanned[row[0]] if row and row[0] < len(scanned) else None
        moved = []
        for name in names:
            path = self.file(src, name)
            target, n = name, 2
            while (dst / target).exists():
                target, n = f"{Path(name).stem} ({n}){Path(name).suffix}", n + 1
            path.replace(dst / target)
            moved.append(target)
            if name in src_titles:
                dst_titles[target] = src_titles.pop(name)
            elif target != name:  # renamed for the clash: keep its name
                dst_titles[target] = tracks[name].title if name in tracks else Path(name).stem
            if name == resumed and row is not None and self.store.item(dst.name) is not None:
                theirs = self.store.resume_row(dst.name)
                if theirs is None or theirs[2] < row[2]:
                    self.store.put_resume(dst.name, (len(dst_files) + len(moved) - 1, row[1], row[2]))
        src_files = self.files(src, src_meta)
        self.write_meta(src, src_meta | {"order": src_files, "titles": src_titles})
        self.write_meta(dst, dst_meta | {"order": dst_files + moved, "titles": dst_titles})
        self.keep_resume(src.name, src_files)
        return moved

    def series(self) -> list[dict]:
        """[{name, kind, count, cover, ownCover}] from the folders, so a new
        series shows before its items have audio."""
        groups: dict[tuple[str, str], list[dict]] = {}
        for item in self.items():
            if item["series"]:
                groups.setdefault((item["series"], item["kind"]), []).append(item)
        out = []
        for (name, kind), items in sorted(groups.items(), key=lambda g: (natural_key(g[0][0]), g[0][1])):
            own = series_cover(self.library_dir, self.cover_dir, name)
            first = next((i for i in sorted(items, key=lambda i: natural_key(i["title"])) if i["cover"]), None)
            if own is not None:
                cover = f"/covers/series/{own.name}?v={int(own.stat().st_mtime)}"
            else:
                cover = first["cover"] if first else None
            out.append({"name": name, "kind": kind, "count": len(items), "cover": cover, "ownCover": own is not None})
        return out

    def series_folders(self, name: str, kind: str | None = None) -> list[Path]:
        """The folders of a series; with `kind`, only those on that shelf (a
        name can exist on both)."""
        folders = [
            f
            for f in self.library_dir.iterdir()
            if f.is_dir()
            and not f.name.startswith(".")
            and read_series(read_meta(f)) == name
            and (kind is None or self.kind(f) == kind)
        ]
        if not folders:
            raise _error(web.HTTPNotFound, "no such series", "not_found")
        return folders

    def kind(self, folder: Path, meta: dict | None = None, known=False) -> str:
        """item.json's kind, else the last scan's, else by the files.
        known: the scanned Item (or None) if the caller has it."""
        meta = read_meta(folder) if meta is None else meta
        if kind := read_kind(meta):
            return kind
        known = self.store.item(folder.name) if known is False else known
        if known:
            return known.kind
        return "audiobook" if any(f.endswith(".m4b") for f in self.files(folder, meta)) else "album"

    def rename_series(self, old: str, new: str, kind: str | None = None):
        for folder in self.series_folders(old, kind):
            self.write_meta(folder, read_meta(folder) | {"series": new})
        covers = self.library_dir / SERIES_DIR
        src, dst = covers / f"{slug(old)}.jpg", covers / f"{slug(new)}.jpg"
        if src.is_file() and not dst.exists():
            src.replace(dst)

    def series_cover_file(self, name: str) -> Path:
        """Where a series' own cover goes (the series must exist)."""
        self.series_folders(name)
        return self.library_dir / SERIES_DIR / f"{slug(name)}.jpg"

    def create(self, title: str, kind: str, series: str | None = None) -> str:
        base = slug(title)
        item_id, n = base, 2
        while (self.library_dir / item_id).exists():
            item_id, n = f"{base}-{n}", n + 1
        folder = self.library_dir / item_id
        folder.mkdir(parents=True)
        self.write_meta(folder, {"title": title, "kind": kind} | ({"series": series} if series else {}))
        return item_id

    @staticmethod
    def write_meta(folder: Path, meta: dict):
        tmp = folder / ".item.json.tmp"
        tmp.write_text(json.dumps(meta, ensure_ascii=False, indent=2))
        tmp.replace(folder / "item.json")

    async def save_file(self, folder: Path, name: str, content: aiohttp.StreamReader) -> Path:
        part = folder / f".{name}.part"
        try:
            with part.open("wb") as out:
                async for chunk in content.iter_chunked(256 * 1024):
                    out.write(chunk)
                    TELEMETRY.count("gpi.upload.bytes", len(chunk), unit="By", description="Audio uploaded")
                    if shutil.disk_usage(folder).free < MIN_FREE:
                        raise _error(web.HTTPRequestEntityTooLarge, "the GPi is full", "full", max_size=0, actual_size=0)
            part.replace(folder / name)
        finally:
            part.unlink(missing_ok=True)
        return folder / name

    def save_cover(self, folder: Path, data: bytes):
        """An item's cover: cover.jpg, and no other cover files left over."""
        tmp = self.save_image(data, folder / ".cover.jpg.tmp")
        for name in COVER_NAMES:
            (folder / name).unlink(missing_ok=True)
        tmp.replace(folder / "cover.jpg")

    @staticmethod
    def save_image(data: bytes, out: Path) -> Path:
        """Write `data` as a JPEG of at most COVER_MAX px; 415 if it isn't an
        image Pillow reads (HEIC isn't: the page converts photos first)."""
        from PIL import Image, ImageOps, UnidentifiedImageError

        try:
            with Image.open(io.BytesIO(data)) as img:
                img = ImageOps.exif_transpose(img).convert("RGB")
                img.thumbnail((COVER_MAX, COVER_MAX))
                out.parent.mkdir(parents=True, exist_ok=True)
                img.save(out, "JPEG", quality=88)
        except (UnidentifiedImageError, OSError) as err:
            raise _error(web.HTTPUnsupportedMediaType, f"not an image this GPi can read ({err.__class__.__name__})", "not_image")
        return out

    # Cover search

    async def cover_search(self, query: str) -> list[dict]:
        apple_music, apple_books, deezer = await asyncio.gather(
            self._fetch("https://itunes.apple.com/search", {"term": query, "media": "music", "entity": "album", "limit": 10}),
            self._fetch("https://itunes.apple.com/search", {"term": query, "media": "audiobook", "limit": 6}),
            self._fetch("https://api.deezer.com/search/album", {"q": query, "limit": 10}),
        )
        found: list[dict] = []
        for result in [apple_music, apple_books]:
            for r in (result or {}).get("results", []) if isinstance(result, dict) else []:
                art = r.get("artworkUrl100")
                if art:
                    found.append(
                        {
                            "url": art.replace("100x100bb", "1000x1000bb"),
                            "thumb": art.replace("100x100bb", "200x200bb"),
                            "title": " – ".join(x for x in (r.get("collectionName"), r.get("artistName")) if x),
                            "source": "Apple",
                        }
                    )
        for r in (deezer or {}).get("data", []) if isinstance(deezer, dict) else []:
            if r.get("cover_xl"):
                found.append(
                    {
                        "url": r["cover_xl"],
                        "thumb": r.get("cover_medium") or r["cover_xl"],
                        "title": " – ".join(x for x in (r.get("title"), (r.get("artist") or {}).get("name")) if x),
                        "source": "Deezer",
                    }
                )
        unique = list({c["url"]: c for c in found}.values())[:24]
        self._candidates |= {c["url"] for c in unique}
        return unique

    async def download_cover(self, url: str) -> bytes:
        if url not in self._candidates:  # only what the search offered
            raise _error(web.HTTPBadRequest, "pick a cover from the search")
        data = await self._fetch(url, None)
        if not isinstance(data, bytes):
            raise _error(web.HTTPBadRequest, "couldn't download that cover", "cover_download")
        return data


def _error(cls, message: str, code: str | None = None, **kwargs) -> web.HTTPException:
    """A JSON error: `message` in English; `code` for the page to say it in
    the parent's language."""
    body = {"error": message} | ({"code": code} if code else {})
    return cls(text=json.dumps(body), content_type="application/json", **kwargs)


# The site


def make_upload_app(uploads: Uploads, wifi: Wifi | None = None) -> web.Application:
    app = web.Application(middlewares=[trace_requests, _auth], client_max_size=1024**2)
    app[UPLOADS] = uploads
    app.router.add_get("/", _page)
    if wifi is not None:
        app[WIFI] = wifi
        app.router.add_get("/wifi", _page)
        app.router.add_get("/api/network", _network)
        app.router.add_post("/api/network", _send_password)
    app.router.add_post("/api/pair", _pair)
    app.router.add_get("/api/language", _language)
    app.router.add_get("/api/items", _items)
    app.router.add_post("/api/items", _create)
    app.router.add_patch("/api/items/{id}", _update)
    app.router.add_delete("/api/items/{id}", _delete)
    app.router.add_put("/api/items/{id}/files/{name}", _put_file)
    app.router.add_delete("/api/items/{id}/files/{name}", _delete_file)
    app.router.add_patch("/api/items/{id}/files/{name}", _rename_file)
    app.router.add_put("/api/items/{id}/order", _order)
    app.router.add_post("/api/items/{id}/move", _move)
    app.router.add_put("/api/items/{id}/cover", _put_cover)
    app.router.add_post("/api/items/{id}/cover", _cover_url)
    app.router.add_get("/api/cover-search", _cover_search)
    app.router.add_get("/api/series", _series)
    app.router.add_patch("/api/series/{name}", _rename_series)
    app.router.add_delete("/api/series/{name}", _ungroup_series)
    app.router.add_put("/api/series/{name}/cover", _put_series_cover)
    app.router.add_post("/api/series/{name}/cover", _series_cover_url)
    app.router.add_delete("/api/series/{name}/cover", _delete_series_cover)
    app.router.add_get("/covers/series/{id}.jpg", _series_cover)
    app.router.add_get("/covers/{id}.jpg", _cover)
    return app


_OPEN = {"/", "/wifi", "/api/pair", "/api/language"}

# What / says while the site is closed, in each language. The page's own
# language picker (localStorage "gpi-lang", see index.html) wins here too.
CLOSED_TEXT = {
    "en": "Open <b>Settings → Parent mode → Manage library</b> on the GPi, then reload this page.",
    "sv": "Öppna <b>Inställningar → Föräldraläge → Hantera bibliotek</b> på GPi och ladda sedan om sidan.",
    "de": "Öffne <b>Einstellungen → Elternmodus → Mediathek verwalten</b> auf dem GPi und lade diese Seite dann neu.",
}
CLOSED_WIFI_TEXT = {
    "en": "Pick the network under <b>Settings → Parent mode → Wi-Fi</b> on the GPi, then reload this page.",
    "sv": "Välj nätverket under <b>Inställningar → Föräldraläge → Wi-Fi</b> på GPi och ladda sedan om sidan.",
    "de": "Wähle das Netzwerk unter <b>Einstellungen → Elternmodus → WLAN</b> auf dem GPi und lade diese Seite dann neu.",
}
assert set(CLOSED_TEXT) == set(CLOSED_WIFI_TEXT) == set(LANGUAGES)


def closed_page(language: str, texts: dict[str, str] = CLOSED_TEXT) -> str:
    return f"""<!doctype html><html lang="{language}"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>GPi</title>
<body style="font: 20px system-ui, sans-serif; margin: 3em 1.5em; text-align: center">
<p id="m">{texts[language]}</p>
<script>
try {{
  const lang = JSON.parse(localStorage.getItem("gpi-lang"));
  const text = {json.dumps(texts, ensure_ascii=False)};
  if (text[lang]) {{
    document.documentElement.lang = lang;
    document.getElementById("m").innerHTML = text[lang];
  }}
}} catch (_) {{}}
</script>"""


@web.middleware
async def _auth(request: web.Request, handler):
    uploads = request.app[UPLOADS]
    if not uploads.is_open():
        if request.path in ("/", "/wifi"):
            texts = CLOSED_WIFI_TEXT if request.path == "/wifi" else CLOSED_TEXT
            page = closed_page(current_language(uploads.store), texts)
            return web.Response(text=page, content_type="text/html", headers={"Cache-Control": "no-cache"})
        raise _error(web.HTTPServiceUnavailable, "open Settings → Parent mode → Manage library on the GPi", "closed")
    if request.path not in _OPEN and not uploads.allowed(request):
        raise _error(web.HTTPUnauthorized, "enter the code shown on the GPi", "needs_code")
    uploads.used()
    try:
        return await handler(request)
    finally:
        uploads.used()  # a long upload counts until it ends


def _with_cookie(resp: web.StreamResponse, uploads: Uploads) -> web.StreamResponse:
    resp.set_cookie(COOKIE, uploads.token(), max_age=10 * 365 * 24 * 3600, httponly=True, samesite="Lax")
    return resp


async def _page(request: web.Request) -> web.StreamResponse:
    uploads = request.app[UPLOADS]
    token = request.query.get("t")
    if token is not None:
        if secrets.compare_digest(token, uploads.token()):
            raise _with_cookie(web.HTTPFound(request.path), uploads)
        raise web.HTTPFound(request.path)  # an old link: the page asks for the code
    # The GPi's language from the first paint, also for the code entry.
    name = "wifi.html" if request.path == "/wifi" else "index.html"
    page = (WEB / name).read_text(encoding="utf-8")
    page = page.replace('<html lang="en">', f'<html lang="{current_language(uploads.store)}">', 1)
    faro_url = os.environ.get("GPI_FARO_WEB_URL", "").strip()
    if faro_url:
        page = page.replace("</head>", faro_snippet(faro_url, os.environ.get("GPI_RELEASE") or "dev") + "</head>", 1)
    return web.Response(text=page, content_type="text/html", headers={"Cache-Control": "no-cache"})


# Faro Web SDK for the page, when GPI_FARO_WEB_URL (a Faro collector URL)
# is set: errors, page performance, and a span per fetch whose traceparent
# continues on the service (telemetry.py). Pinned, with SRI hashes.
FARO_VERSION = "2.15.0"
FARO_SCRIPTS = {
    "faro-web-sdk": "sha384-Wozs9RVTCrUYc3DDaZPpuJBrvSIqOLQE3aOAzTzkd9DvjzJTI3TWaY3m2Puh7/hR",
    "faro-web-tracing": "sha384-BUBIHGJW+DQQ/RzyK5UHvybv+c7pNNumdVsC1IYCrVEHrwlqgbxPoyRCgZYUbhvO",
}


def faro_snippet(url: str, release: str) -> str:
    scripts = "".join(
        f'<script src="https://unpkg.com/@grafana/{name}@{FARO_VERSION}/dist/bundle/{name}.iife.js"'
        f' integrity="{sri}" crossorigin="anonymous"></script>\n'
        for name, sri in FARO_SCRIPTS.items()
    )
    config = json.dumps({"url": url, "release": release}).replace("</", "<\\/")
    # The cover search sends titles as ?q=: kept out of what's sent.
    return scripts + f"""<script>
(function () {{
  var sdk = window.GrafanaFaroWebSdk, tracing = window.GrafanaFaroWebTracing;
  if (!sdk || !tracing) return;  // offline or blocked: the page works without
  var cfg = {config};
  var scrub = function (item) {{
    return JSON.parse(JSON.stringify(item).replace(/([?&]q=)[^&"\\\\]*/g, "$1-"));
  }};
  try {{
    sdk.initializeFaro({{
      url: cfg.url,
      app: {{ name: "gpi-upload", namespace: "gpi-player", version: cfg.release, environment: "home" }},
      instrumentations: [...sdk.getWebInstrumentations({{ captureConsole: false }}), new tracing.TracingInstrumentation()],
      beforeSend: scrub,
    }});
  }} catch (e) {{}}
}})();
</script>
"""


async def _language(request: web.Request) -> web.Response:
    return web.json_response({"language": current_language(request.app[UPLOADS].store)})


async def _pair(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    body = await _json(request)
    match uploads.check_code(str(body.get("code", ""))):
        case True:
            return _with_cookie(web.Response(status=204), uploads)
        case False:
            raise _error(web.HTTPForbidden, "wrong code", "wrong_code")
        case None:
            raise _error(web.HTTPTooManyRequests, "too many tries: wait a minute", "too_many_tries")


async def _network(request: web.Request) -> web.Response:
    adding = request.app[WIFI].adding()
    if adding is None:
        raise _error(web.HTTPNotFound, "pick the network on the GPi first", "not_adding")
    return web.json_response(adding)


async def _send_password(request: web.Request) -> web.Response:
    body = await _json(request)
    password = body.get("password")
    why = request.app[WIFI].add(password if isinstance(password, str) else "")
    match why:
        case None:
            return web.json_response(request.app[WIFI].adding(), status=202)
        case "bad_password":
            raise _error(web.HTTPBadRequest, "a Wi-Fi password has 8 to 63 characters", why)
        case _:
            raise _error(web.HTTPConflict, "the GPi isn't waiting for a password", why)


async def _items(request: web.Request) -> web.Response:
    return web.json_response(request.app[UPLOADS].items())


async def _create(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    body = await _json(request)
    title = str(body.get("title") or "").strip()
    kind = body.get("kind", "album")
    if not title or kind not in KINDS:
        raise _error(web.HTTPBadRequest, "needs a title and a kind", "needs_title")
    item_id = uploads.create(title, kind, _series_name(body.get("series")))
    return web.json_response({"id": item_id}, status=201)


async def _update(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    folder = uploads.folder(request.match_info["id"])
    body = await _json(request)
    meta = read_meta(folder)
    if "title" in body:
        title = str(body["title"]).strip()
        if not title:
            raise _error(web.HTTPBadRequest, "the title can't be empty", "empty_title")
        meta["title"] = title
    if "kind" in body:
        if body["kind"] not in KINDS:
            raise _error(web.HTTPBadRequest, f"kind is one of {', '.join(KINDS)}")
        meta["kind"] = body["kind"]
    if "series" in body:
        meta["series"] = _series_name(body["series"])
        if meta["series"] is None:
            del meta["series"]
    uploads.write_meta(folder, meta)
    uploads.changed()
    return web.Response(status=204)


async def _delete(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    shutil.rmtree(uploads.folder(request.match_info["id"]))
    uploads.changed()
    return web.Response(status=204)


async def _put_file(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    folder = uploads.folder(request.match_info["id"])
    name = safe_name(request.match_info["name"])
    if name is None:
        raise _error(web.HTTPBadRequest, "bad file name")
    if Path(name).suffix.lower() not in AUDIO:
        raise _error(web.HTTPUnsupportedMediaType, f"not an audio file the GPi plays ({', '.join(AUDIO)})", "not_audio")
    _not_spotify(folder)
    await uploads.save_file(folder, name, request.content)
    uploads.changed()
    return web.Response(status=201)


def _not_spotify(folder: Path):
    """Audio files have no place in a Spotify item: its tracks are Spotify's."""
    if read_spotify(read_meta(folder)) is not None:
        raise _error(web.HTTPConflict, "a Spotify item takes no files", "spotify_item")


async def _delete_file(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    folder = uploads.folder(request.match_info["id"])
    uploads.file(folder, request.match_info["name"]).unlink()
    uploads.keep_resume(folder.name, uploads.files(folder))
    uploads.changed()
    return web.Response(status=204)


async def _rename_file(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    folder = uploads.folder(request.match_info["id"])
    name = uploads.file(folder, request.match_info["name"]).name
    title = (await _json(request)).get("title")
    if title is not None and not isinstance(title, str):
        raise _error(web.HTTPBadRequest, "title is a name or null")
    meta = read_meta(folder)
    titles = track_titles(meta)
    title = " ".join((title or "").split())
    if title:
        titles[name] = title
    else:
        titles.pop(name, None)  # back to the file's tag
    uploads.write_meta(folder, meta | {"titles": titles})
    uploads.changed()
    return web.Response(status=204)


async def _order(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    folder = uploads.folder(request.match_info["id"])
    files = (await _json(request)).get("files")
    if not isinstance(files, list) or sorted(map(str, files)) != sorted(uploads.files(folder)):
        raise _error(web.HTTPBadRequest, "list every file of the item once")
    uploads.set_order(folder, files)
    uploads.changed()
    return web.Response(status=204)


async def _move(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    src = uploads.folder(request.match_info["id"])
    body = await _json(request)
    names = body.get("files")
    if not isinstance(names, list) or not names or len(set(map(str, names))) != len(names):
        raise _error(web.HTTPBadRequest, "which files?")
    names = [str(n) for n in names]
    for name in names:
        uploads.file(src, name)
    if "to" in body:
        dst = uploads.folder(str(body["to"]))
        if dst == src:
            raise _error(web.HTTPBadRequest, "that's the same item")
        _not_spotify(dst)
    elif isinstance(body.get("new"), dict):
        new = body["new"]
        meta = read_meta(src)
        title = str(new.get("title") or "").strip()
        kind = new.get("kind") or read_kind(meta) or "album"
        if not title or kind not in KINDS:
            raise _error(web.HTTPBadRequest, "the new item needs a title", "needs_title")
        series = _series_name(new["series"]) if "series" in new else read_series(meta)
        dst = uploads.folder(uploads.create(title, kind, series))
    else:
        raise _error(web.HTTPBadRequest, "move to where?")
    uploads.move(src, names, dst)
    uploads.changed()
    return web.json_response({"id": dst.name})


async def _ungroup_series(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    name = request.match_info["name"]
    for folder in uploads.series_folders(name, _kind_param(request)):
        meta = read_meta(folder)
        meta.pop("series", None)
        uploads.write_meta(folder, meta)
    (uploads.library_dir / SERIES_DIR / f"{slug(name)}.jpg").unlink(missing_ok=True)
    uploads.changed()
    return web.Response(status=204)


IMAGE_MAX = 30 * 1024**2


async def _read_image(request: web.Request) -> bytes:
    """The whole body. `content.read(n)` alone returns what has arrived so
    far, which over Wi-Fi is often only the start of the picture."""
    data = bytearray()
    while chunk := await request.content.read(64 * 1024):
        data += chunk
        if len(data) > IMAGE_MAX:
            raise _error(web.HTTPRequestEntityTooLarge, "image too big (30 MB max)", "image_too_big", max_size=IMAGE_MAX, actual_size=len(data))
    return bytes(data)


async def _put_cover(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    folder = uploads.folder(request.match_info["id"])
    data = await _read_image(request)
    uploads.save_cover(folder, data)
    uploads.changed()
    return web.Response(status=204)


async def _cover_url(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    folder = uploads.folder(request.match_info["id"])
    body = await _json(request)
    uploads.save_cover(folder, await uploads.download_cover(str(body.get("url", ""))))
    uploads.changed()
    return web.Response(status=204)


async def _cover_search(request: web.Request) -> web.Response:
    query = request.query.get("q", "").strip()
    if not query:
        raise _error(web.HTTPBadRequest, "search for what?")
    return web.json_response(await request.app[UPLOADS].cover_search(query))


async def _cover(request: web.Request) -> web.StreamResponse:
    uploads = request.app[UPLOADS]
    name = safe_name(request.match_info["id"])
    path = uploads.cover_dir / f"{name}.jpg" if name else None
    if path is None or not path.is_file():
        raise web.HTTPNotFound()
    return web.FileResponse(path, headers={"Cache-Control": "max-age=3600"})


async def _json(request: web.Request) -> dict:
    try:
        body = await request.json()
    except ValueError:
        raise _error(web.HTTPBadRequest, "expected JSON")
    if not isinstance(body, dict):
        raise _error(web.HTTPBadRequest, "expected a JSON object")
    return body


def _series_name(value) -> str | None:
    if value is None:
        return None
    if not isinstance(value, str):
        raise _error(web.HTTPBadRequest, "series is a name or null")
    name = " ".join(value.split())
    if len(name) > 100:
        raise _error(web.HTTPBadRequest, "series name too long", "series_too_long")
    return name or None


async def _series(request: web.Request) -> web.Response:
    return web.json_response(request.app[UPLOADS].series())


async def _rename_series(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    body = await _json(request)
    new = _series_name(body.get("name"))
    if new is None:
        raise _error(web.HTTPBadRequest, "the name can't be empty", "empty_name")
    uploads.rename_series(request.match_info["name"], new, _kind_param(request))
    uploads.changed()
    return web.Response(status=204)


async def _put_series_cover(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    out = uploads.series_cover_file(request.match_info["name"])
    data = await _read_image(request)
    uploads.save_image(data, out.with_suffix(".tmp")).replace(out)
    uploads.changed()
    return web.Response(status=204)


async def _series_cover_url(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    out = uploads.series_cover_file(request.match_info["name"])
    body = await _json(request)
    data = await uploads.download_cover(str(body.get("url", "")))
    uploads.save_image(data, out.with_suffix(".tmp")).replace(out)
    uploads.changed()
    return web.Response(status=204)


async def _delete_series_cover(request: web.Request) -> web.Response:
    uploads = request.app[UPLOADS]
    uploads.series_cover_file(request.match_info["name"]).unlink(missing_ok=True)
    uploads.changed()
    return web.Response(status=204)


async def _series_cover(request: web.Request) -> web.StreamResponse:
    uploads = request.app[UPLOADS]
    name = safe_name(request.match_info["id"])
    path = uploads.cover_dir / "series" / f"{name}.jpg" if name else None
    if path is None or not path.is_file():
        raise web.HTTPNotFound()
    return web.FileResponse(path, headers={"Cache-Control": "max-age=3600"})


def _kind_param(request: web.Request) -> str | None:
    """?kind=audiobook|album: only that shelf's series of the name."""
    kind = request.query.get("kind")
    if kind is not None and kind not in KINDS:
        raise _error(web.HTTPBadRequest, f"kind is one of {', '.join(KINDS)}")
    return kind
