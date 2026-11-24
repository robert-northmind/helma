"""Scan local covers: one folder per item (an album or a story).

    <library>/<id>/
        01 Intro.mp3 ...   audio, played in file-name order
        cover.jpg          optional (also cover.png, folder.jpg)
        item.json          optional: {"title": "...", "kind": "album" |
                           "audiobook", "series": "Conni", "order": [file
                           names], "titles": {file name: track name}}
    <library>/.series/<slug>.jpg   optional: a series' own cover

kind: "album" is music, "audiobook" a story ("playlist" from before reads
as album). series: groups items of one kind on the GPi; a series exists
while an item names it.

Folders are copied over SSH or managed from the upload page (upload.py).

The library folder is MPD's music_directory. Track titles and durations come
from MPD's tag database, so MPD must have finished `update` first.
"""

import asyncio
import json
import logging
import re
import unicodedata
from pathlib import Path

from .store import Item, Store, Track

log = logging.getLogger(__name__)

COVER_NAMES = ("cover.jpg", "cover.jpeg", "cover.png", "folder.jpg", "folder.png")
KINDS = ("album", "audiobook")
SERIES_DIR = ".series"  # in the library: <slug>.jpg, a series' own cover
COVER_SIZE = 240  # px; the UI shows covers at most this size on the 640x480 panel


def read_meta(folder: Path) -> dict:
    meta_file = folder / "item.json"
    if not meta_file.is_file():
        return {}
    try:
        meta = json.loads(meta_file.read_text())
        return meta if isinstance(meta, dict) else {}
    except (OSError, ValueError) as err:
        log.warning("ignoring %s: %s", meta_file, err)
        return {}


def read_kind(meta: dict) -> str | None:
    kind = meta.get("kind")
    return "album" if kind == "playlist" else kind if kind in KINDS else None


def read_series(meta: dict) -> str | None:
    series = meta.get("series")
    return series.strip() or None if isinstance(series, str) else None


def play_order(names: list[str], meta: dict) -> list[str]:
    """File names in play order: item.json's "order" first, then the rest
    (new files) by name."""
    order = meta.get("order") if isinstance(meta.get("order"), list) else []
    rank = {name: n for n, name in enumerate(order) if isinstance(name, str)}
    return sorted(names, key=lambda name: (rank.get(name, len(rank)), name))


def track_titles(meta: dict) -> dict[str, str]:
    """Track names set on the upload page, by file name."""
    titles = meta.get("titles")
    if not isinstance(titles, dict):
        return {}
    return {k: v.strip() for k, v in titles.items() if isinstance(k, str) and isinstance(v, str) and v.strip()}


def slug(title: str) -> str:
    """For file names: "Conni & die Jungs" -> "conni-die-jungs"."""
    for a, b in (("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss"), ("Ä", "Ae"), ("Ö", "Oe"), ("Ü", "Ue")):
        title = title.replace(a, b)
    ascii_ = unicodedata.normalize("NFKD", title).encode("ascii", "ignore").decode()
    return re.sub(r"[^a-z0-9]+", "-", ascii_.lower()).strip("-")[:60] or "item"


def natural_key(title: str) -> list:
    """Sort key putting "Folge 2" before "Folge 10", and "Ä" with "A"."""
    plain = "".join(c for c in unicodedata.normalize("NFKD", title.casefold()) if not unicodedata.combining(c))
    return [int(part) if part.isdigit() else part for part in re.split(r"(\d+)", plain)]


def make_cover(folder: Path, out: Path) -> bool:
    """Write a pre-sized JPEG cover to `out` if the folder has a cover image."""
    src = next((folder / n for n in COVER_NAMES if (folder / n).is_file()), None)
    return src is not None and resize_cover(src, out)


def series_cover(library_dir: Path, cover_dir: Path, name: str) -> Path | None:
    """The pre-sized copy of a series' own cover, or None without one."""
    key = slug(name)
    out = cover_dir / "series" / f"{key}.jpg"
    src = library_dir / SERIES_DIR / f"{key}.jpg"
    return out if src.is_file() and resize_cover(src, out) else None


def series_list(store: Store, library_dir: Path, cover_dir: Path) -> list[dict]:
    """[{name, kind, count, cover, ownCover}] by name; cover: the series'
    own, else its first episode's (title order), else None."""
    groups: dict[tuple[str, str], list[Item]] = {}
    for item in store.items():
        if item.series:
            groups.setdefault((item.series, item.kind), []).append(item)
    out = []
    for (name, kind), items in sorted(groups.items(), key=lambda g: (natural_key(g[0][0]), g[0][1])):
        own = series_cover(library_dir, cover_dir, name)
        first = next((i for i in sorted(items, key=lambda i: natural_key(i.title)) if i.has_cover), None)
        cover = cover_url(own, f"/covers/series/{own.name}") if own else item_cover_url(cover_dir, first.id) if first else None
        out.append({"name": name, "kind": kind, "count": len(items), "cover": cover, "ownCover": own is not None})
    return out


def cover_url(path: Path, url: str) -> str:
    """With the file's time, so a changed cover isn't taken from a cache."""
    return f"{url}?v={int(path.stat().st_mtime)}"


def item_cover_url(cover_dir: Path, item_id: str) -> str | None:
    from urllib.parse import quote

    path = cover_dir / f"{item_id}.jpg"
    return cover_url(path, f"/covers/{quote(item_id)}.jpg") if path.is_file() else None


def resize_cover(src: Path, out: Path) -> bool:
    """Write `src` as a pre-sized JPEG to `out` unless that's up to date."""
    if out.is_file() and out.stat().st_mtime >= src.stat().st_mtime:
        return True
    from PIL import Image, ImageOps  # only when a cover needs resizing

    try:
        with Image.open(src) as img:
            img = ImageOps.fit(ImageOps.exif_transpose(img).convert("RGB"), (COVER_SIZE, COVER_SIZE))
            out.parent.mkdir(parents=True, exist_ok=True)
            tmp = out.with_suffix(".tmp")
            img.save(tmp, "JPEG", quality=85)
            tmp.replace(out)
        return True
    except OSError as err:
        log.warning("bad cover %s: %s", src, err)
        return False


async def scan(mpd, library_dir: Path, cover_dir: Path, store: Store):
    """Rebuild the local part of the library index from MPD and the folders."""
    await mpd.update()
    # Startup only: wait for MPD's database update to finish.
    while "updating_db" in await mpd.status():
        await asyncio.sleep(0.5)

    found = []
    for entry in await mpd.lsinfo():
        item_id = entry.get("directory")
        if not item_id or "/" in item_id:
            continue
        tracks = [
            Track(
                file=song["file"],
                title=song.get("title") or Path(song["file"]).stem,
                duration=float(song.get("duration") or 0),
            )
            for song in await mpd.listallinfo(item_id)
            if "file" in song
        ]
        if not tracks:
            continue
        folder = library_dir / item_id
        meta = read_meta(folder)
        by_name = {Path(t.file).name: t for t in tracks}
        names = {Path(t.file).name for t in tracks}
        titles = track_titles(meta)
        tracks = [
            Track(by_name[n].file, titles.get(n, by_name[n].title), by_name[n].duration)
            for n in play_order(sorted(names), meta)
        ]
        kind = read_kind(meta) or ("audiobook" if any(t.file.endswith(".m4b") for t in tracks) else "album")
        has_cover = make_cover(folder, cover_dir / f"{item_id}.jpg")
        title = str(meta.get("title") or item_id)
        item = Item(item_id, title, kind, "local", len(tracks), has_cover, read_series(meta))
        found.append((item, tracks))
    found.sort(key=lambda it: it[0].id.lower())
    store.replace_local_items(found)
    log.info("library: %d items", len(found))
