"""Scan local covers: one folder per album or audiobook.

    <library>/<id>/
        01 Intro.mp3 ...   audio, played in file-name order
        cover.jpg          optional (also cover.png, folder.jpg)
        item.json          optional: {"title": "...", "kind": "album" | "audiobook"}

The library folder is MPD's music_directory. Track titles and durations come
from MPD's tag database, so MPD must have finished `update` first.
"""

import asyncio
import json
import logging
from pathlib import Path

from .store import Item, Store, Track

log = logging.getLogger(__name__)

COVER_NAMES = ("cover.jpg", "cover.jpeg", "cover.png", "folder.jpg", "folder.png")
COVER_SIZE = 240  # px; the UI shows covers at most this size on the 640x480 panel


def _read_meta(folder: Path) -> dict:
    meta_file = folder / "item.json"
    if not meta_file.is_file():
        return {}
    try:
        meta = json.loads(meta_file.read_text())
        return meta if isinstance(meta, dict) else {}
    except (OSError, ValueError) as err:
        log.warning("ignoring %s: %s", meta_file, err)
        return {}


def _make_cover(folder: Path, out: Path) -> bool:
    """Write a pre-sized JPEG cover to `out` if the folder has a cover image."""
    src = next((folder / n for n in COVER_NAMES if (folder / n).is_file()), None)
    if src is None:
        return False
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
        tracks.sort(key=lambda t: t.file)
        folder = library_dir / item_id
        meta = _read_meta(folder)
        kind = meta.get("kind")
        if kind not in ("album", "audiobook"):
            kind = "audiobook" if any(t.file.endswith(".m4b") for t in tracks) else "album"
        has_cover = _make_cover(folder, cover_dir / f"{item_id}.jpg")
        item = Item(item_id, str(meta.get("title") or item_id), kind, "local", len(tracks), has_cover)
        found.append((item, tracks))
    found.sort(key=lambda it: it[0].id.lower())
    store.replace_local_items(found)
    log.info("library: %d items", len(found))
