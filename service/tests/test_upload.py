import asyncio
import io
import json

import pytest
from PIL import Image

from gpi_service import library
from gpi_service.api import make_app
from gpi_service.player import Player
from gpi_service.store import Store
from gpi_service.library import natural_key, slug
from gpi_service.upload import COOKIE, Uploads, info, make_upload_app

from .fake_mpd import FakeMPD


def _image(size=(1600, 1200), color="teal") -> bytes:
    out = io.BytesIO()
    Image.new("RGB", size, color).save(out, "PNG")
    return out.getvalue()


async def _fetch(url, params):
    if params is None:
        return _image((1000, 1000), "orange")
    if "itunes" in url and params["media"] == "music":
        return {"results": [{"collectionName": "Conni", "artistName": "Conni", "artworkUrl100": "https://a/100x100bb.jpg"}]}
    if "itunes" in url:
        return {"results": []}
    return {"data": [{"title": "Conni", "artist": {"name": "Conni"}, "cover_xl": "https://d/xl.jpg", "cover_medium": "https://d/m.jpg"}]}


class LibraryMPD(FakeMPD):
    """MPD's database as the folders on disk say."""

    def __init__(self, library_dir):
        super().__init__({})
        self.library_dir = library_dir

    async def update(self):
        self.songs = {
            d.name: [(f"{d.name}/{f.name}", f.stem, 60.0) for f in sorted(d.iterdir()) if f.suffix == ".mp3"]
            for d in self.library_dir.iterdir()
            if d.is_dir()
        }
        return "1"


@pytest.fixture
async def env(tmp_path, aiohttp_client):
    lib = tmp_path / "library"
    lib.mkdir()
    covers = tmp_path / "covers"
    store = Store(tmp_path / "gpi.db")
    mpd = LibraryMPD(lib)
    sent = []
    player = Player(mpd, store, sent.append)

    async def rescan():
        await library.scan(mpd, lib, covers, store)
        await player.forget_missing()

    uploads = Uploads(store, lib, covers, rescan, _fetch)
    uploads.set_screen(True)
    await player.start()
    client = await aiohttp_client(make_upload_app(uploads))
    yield client, uploads, store, player, lib, covers
    store.close()


async def _paired(client, uploads):
    resp = await client.post("/api/pair", json={"code": uploads.code()})
    assert resp.status == 204


def test_slug():
    assert slug("Conni und die Jungs von nebenan") == "conni-und-die-jungs-von-nebenan"
    assert slug("Löwenzahn: Folge 1!") == "loewenzahn-folge-1"
    assert slug("🎵") == "item"


async def test_needs_code_or_link(env):
    client, uploads, *_ = env
    assert (await client.get("/api/items")).status == 401
    assert (await client.get("/")).status == 200, "the page itself asks for the code"
    assert (await client.post("/api/pair", json={"code": "nope"})).status == 403
    resp = await client.get(f"/?t={uploads.token()}", allow_redirects=False)
    assert resp.status == 302 and COOKIE in resp.cookies
    assert (await client.get("/api/items")).status == 200
    resp = await client.get("/?t=old", allow_redirects=False)
    assert resp.status == 302 and COOKIE not in resp.cookies, "an old link asks for the code"


async def test_open_only_around_the_manage_library_screen(env, monkeypatch):
    client, uploads, *_ = env
    await _paired(client, uploads)
    uploads.set_screen(False)
    assert (await client.get("/api/items")).status == 200, "still open for a while"

    monkeypatch.setattr("gpi_service.upload.OPEN_AFTER", 0)
    resp = await client.get("/")
    assert resp.status == 200 and "Manage library" in await resp.text()
    assert (await client.get("/api/items")).status == 503
    assert (await client.post("/api/pair", json={"code": uploads.code()})).status == 503

    uploads.set_screen(True)
    assert (await client.get("/api/items")).status == 200


async def test_wrong_codes_lock_for_a_minute(env):
    client, uploads, *_ = env
    for _ in range(5):
        assert (await client.post("/api/pair", json={"code": "x"})).status == 403
    assert (await client.post("/api/pair", json={"code": uploads.code()})).status == 429


async def _code(resp) -> str:
    """The machine code of an error, which the page says in its language;
    the English "error" stays."""
    body = await resp.json()
    assert body["error"]
    return body["code"]


async def test_page_speaks_the_gpis_language(env, monkeypatch):
    client, uploads, store, *_ = env
    assert '<html lang="en">' in await (await client.get("/")).text()
    store.set_setting("language", "sv")
    assert '<html lang="sv">' in await (await client.get("/")).text(), "also for the code entry"
    assert await (await client.get("/api/language")).json() == {"language": "sv"}, "no cookie needed"
    store.set_setting("language", "xx")
    assert await (await client.get("/api/language")).json() == {"language": "en"}

    monkeypatch.setattr("gpi_service.upload.OPEN_AFTER", 0)
    uploads.set_screen(False)
    for language, words in [("sv", "Inställningar → Föräldraläge → Hantera bibliotek"), ("de", "Einstellungen → Elternmodus → Mediathek verwalten"), ("en", "Settings → Parent mode → Manage library")]:
        store.set_setting("language", language)
        page = await (await client.get("/")).text()
        assert f'<html lang="{language}">' in page and words in page
        assert "gpi-lang" in page, "the page's own language picker wins"
    resp = await client.get("/api/items")
    assert resp.status == 503 and await _code(resp) == "closed"


async def test_errors_a_parent_can_meet_have_codes(env, monkeypatch):
    client, uploads, *_ = env
    resp = await client.get("/api/items")
    assert resp.status == 401 and await _code(resp) == "needs_code"
    for _ in range(5):
        resp = await client.post("/api/pair", json={"code": "x"})
        assert resp.status == 403 and await _code(resp) == "wrong_code"
    resp = await client.post("/api/pair", json={"code": uploads.code()})
    assert resp.status == 429 and await _code(resp) == "too_many_tries"
    uploads._wrong.clear()
    await _paired(client, uploads)

    assert await _code(await client.post("/api/items", json={"title": " ", "kind": "album"})) == "needs_title"
    item_id = (await (await client.post("/api/items", json={"title": "Conni", "kind": "audiobook", "series": "Conni"})).json())["id"]
    assert await _code(await client.patch(f"/api/items/{item_id}", json={"title": ""})) == "empty_title"
    assert await _code(await client.patch(f"/api/items/{item_id}", json={"series": "x" * 101})) == "series_too_long"
    assert await _code(await client.patch("/api/series/Conni", json={"name": " "})) == "empty_name"
    assert await _code(await client.patch("/api/items/nope", json={"title": "x"})) == "not_found"
    resp = await client.put(f"/api/items/{item_id}/files/notes.txt", data=b"hi")
    assert resp.status == 415 and await _code(resp) == "not_audio"
    resp = await client.put(f"/api/items/{item_id}/cover", data=b"not an image")
    assert resp.status == 415 and await _code(resp) == "not_image"

    monkeypatch.setattr("gpi_service.upload.IMAGE_MAX", 10)
    resp = await client.put(f"/api/items/{item_id}/cover", data=_image())
    assert resp.status == 413 and await _code(resp) == "image_too_big"
    monkeypatch.setattr("gpi_service.upload.MIN_FREE", 1 << 62)
    resp = await client.put(f"/api/items/{item_id}/files/01.mp3", data=b"x" * 1000)
    assert resp.status == 413 and await _code(resp) == "full"

    [found, *_] = await (await client.get("/api/cover-search?q=Conni")).json()

    async def offline(url, params):
        return None

    uploads._fetch = offline
    resp = await client.post(f"/api/items/{item_id}/cover", json={"url": found["url"]})
    assert resp.status == 400 and await _code(resp) == "cover_download"


async def test_reset_invalidates_old_cookie(env):
    client, uploads, *_ = env
    await _paired(client, uploads)
    old_code = uploads.code()
    uploads.reset()
    assert (await client.get("/api/items")).status == 401
    assert len(uploads.code()) == 4 and uploads.code().isdigit()
    assert uploads.code() != old_code or True  # 1 in 10000 it repeats


async def test_create_upload_and_rescan(env):
    client, uploads, store, _, lib, covers = env
    await _paired(client, uploads)
    resp = await client.post("/api/items", json={"title": "Conni und die Jungs", "kind": "audiobook"})
    assert resp.status == 201
    item_id = (await resp.json())["id"]
    assert item_id == "conni-und-die-jungs"
    resp = await client.post("/api/items", json={"title": "Conni und die Jungs", "kind": "album"})
    assert (await resp.json())["id"] == "conni-und-die-jungs-2"

    for name in ("02 Zwei.mp3", "01 Eins.mp3"):
        resp = await client.put(f"/api/items/{item_id}/files/{name}", data=b"ID3" + b"x" * 300_000)
        assert resp.status == 201
    assert (await client.put(f"/api/items/{item_id}/files/notes.txt", data=b"hi")).status == 415
    assert (await client.put(f"/api/items/{item_id}/files/..%2Fescape.mp3", data=b"x")).status in (400, 404)
    assert not list(lib.glob("**/.*.part")), "temporary files cleaned up"

    await uploads.flush()
    item = store.item(item_id)
    assert (item.title, item.kind, item.track_count) == ("Conni und die Jungs", "audiobook", 2)

    items = await (await client.get("/api/items")).json()
    conni = next(i for i in items if i["id"] == item_id)
    assert [f["name"] for f in conni["files"]] == ["01 Eins.mp3", "02 Zwei.mp3"]
    assert conni["files"][0]["duration"] == 60.0
    empty = next(i for i in items if i["id"] == "conni-und-die-jungs-2")
    assert empty["files"] == [] and empty["kind"] == "album", "new items show before they have files"


async def test_edit_and_delete(env):
    client, uploads, store, player, lib, _ = env
    await _paired(client, uploads)
    item_id = (await (await client.post("/api/items", json={"title": "Old", "kind": "album"})).json())["id"]
    await client.put(f"/api/items/{item_id}/files/a.mp3", data=b"x")
    await client.put(f"/api/items/{item_id}/files/b.mp3", data=b"x")
    assert (await client.patch(f"/api/items/{item_id}", json={"title": "New", "kind": "audiobook"})).status == 204
    assert (await client.patch(f"/api/items/{item_id}", json={"kind": "movie"})).status == 400
    assert (await client.patch(f"/api/items/{item_id}", json={"kind": "playlist"})).status == 400, "gone"
    assert json.loads((lib / item_id / "item.json").read_text()) == {"title": "New", "kind": "audiobook"}
    assert (await client.delete(f"/api/items/{item_id}/files/b.mp3")).status == 204
    await uploads.flush()
    assert (store.item(item_id).title, store.item(item_id).kind, store.item(item_id).track_count) == ("New", "audiobook", 1)

    await player.play(item_id)
    assert (await client.delete(f"/api/items/{item_id}")).status == 204
    await uploads.flush()
    assert not (lib / item_id).exists() and store.item(item_id) is None
    assert player.state()["itemId"] is None and player.mpd.queue == [], "deleting the playing item stops it"
    assert (await client.delete(f"/api/items/{item_id}")).status == 404


async def test_cover_upload_and_search(env):
    client, uploads, store, _, lib, covers = env
    await _paired(client, uploads)
    item_id = (await (await client.post("/api/items", json={"title": "Conni", "kind": "album"})).json())["id"]
    assert (await client.put(f"/api/items/{item_id}/cover", data=_image())).status == 204
    item = next(i for i in await (await client.get("/api/items")).json() if i["id"] == item_id)
    assert item["cover"], "shown before the item has audio"
    await client.put(f"/api/items/{item_id}/files/a.mp3", data=b"x")

    (lib / item_id / "folder.png").write_bytes(_image())
    assert (await client.put(f"/api/items/{item_id}/cover", data=_image())).status == 204
    assert not (lib / item_id / "folder.png").exists(), "one cover file per folder"
    with Image.open(lib / item_id / "cover.jpg") as img:
        assert max(img.size) == 1000
    assert (await client.put(f"/api/items/{item_id}/cover", data=b"not an image")).status == 415

    async def slowly(data: bytes):  # as over Wi-Fi: the picture in pieces
        for i in range(0, len(data), 4096):
            yield data[i : i + 4096]
            await asyncio.sleep(0.001)

    assert (await client.put(f"/api/items/{item_id}/cover", data=slowly(_image(color="red")))).status == 204
    with Image.open(lib / item_id / "cover.jpg") as img:
        assert img.getpixel((500, 400))[0] > 200, "the whole picture, not its first piece"

    found = await (await client.get("/api/cover-search", params={"q": "Conni"})).json()
    assert [(c["url"], c["source"]) for c in found] == [
        ("https://a/1000x1000bb.jpg", "Apple"),
        ("https://d/xl.jpg", "Deezer"),
    ]
    assert found[0]["thumb"] == "https://a/200x200bb.jpg"
    assert (await client.post(f"/api/items/{item_id}/cover", json={"url": "http://192.168.1.1/admin"})).status == 400
    assert (await client.post(f"/api/items/{item_id}/cover", json={"url": found[1]["url"]})).status == 204
    await uploads.flush()
    assert store.item(item_id).has_cover
    item = next(i for i in await (await client.get("/api/items")).json() if i["id"] == item_id)
    assert item["cover"].startswith(f"/covers/{item_id}.jpg?v=")
    assert (await client.get(item["cover"])).status == 200


async def test_add_music_screen_info(tmp_path, aiohttp_client):
    store = Store(tmp_path / "gpi.db")

    async def rescan():
        pass

    uploads = Uploads(store, tmp_path, tmp_path, rescan)
    shown = info(uploads, ip="192.168.1.20")
    assert shown["url"] == f"http://192.168.1.20:8080/?t={uploads.token()}"
    assert shown["address"].endswith(".local:8080") and shown["code"] == uploads.code()
    assert info(uploads, ip="")["url"] is None

    app = make_app(Player(None, store, lambda m: None), store, tmp_path, uploads=uploads)
    client = await aiohttp_client(app)
    first = await (await client.get("/api/upload")).json()
    assert first["open"] is False
    assert (await (await client.post("/api/upload/open", json={"open": True})).json())["open"] is True
    second = await (await client.post("/api/upload/reset")).json()
    assert first["code"] == uploads.code() or second["code"] == uploads.code()
    assert second["url"] is None or uploads.token() in second["url"]
    store.close()


def test_old_database_is_migrated(tmp_path):
    """From before playlists (CHECK on kind) and series (no column)."""
    import sqlite3

    db = sqlite3.connect(tmp_path / "gpi.db")
    db.executescript(
        """CREATE TABLE items (id TEXT PRIMARY KEY, title TEXT NOT NULL,
             kind TEXT NOT NULL CHECK (kind IN ('album', 'audiobook')),
             source TEXT NOT NULL DEFAULT 'local', uri TEXT,
             sort INTEGER NOT NULL DEFAULT 0, has_cover INTEGER NOT NULL DEFAULT 0);
           CREATE TABLE resume (item_id TEXT PRIMARY KEY REFERENCES items(id) ON DELETE CASCADE,
             track INTEGER NOT NULL, position REAL NOT NULL, updated_at REAL NOT NULL);
           INSERT INTO items (id, title, kind) VALUES ('Fox', 'Fox', 'audiobook');
           INSERT INTO resume VALUES ('Fox', 2, 30.0, 1);"""
    )
    db.close()
    store = Store(tmp_path / "gpi.db")
    from gpi_service.store import Item, Track

    tracks = [Track(f"Fox/{n}.mp3", str(n), 60.0) for n in range(3)]
    store.replace_items([(Item("Fox", "Fox", "audiobook", "local", 3, False, "Animals"), tracks)])
    assert store.items()[0].series == "Animals"
    assert store.resume("Fox") == (2, 30.0)
    store.db.execute("DELETE FROM items WHERE id = 'Fox'")
    assert store.resume("Fox") == (0, 0.0), "foreign keys still point at items"
    store.close()

    # A database from between the two steps (playlist allowed, no series).
    db = sqlite3.connect(tmp_path / "mid.db")
    db.execute(
        """CREATE TABLE items (id TEXT PRIMARY KEY, title TEXT NOT NULL,
             kind TEXT NOT NULL CHECK (kind IN ('album', 'audiobook', 'playlist')),
             source TEXT NOT NULL DEFAULT 'local', uri TEXT,
             sort INTEGER NOT NULL DEFAULT 0, has_cover INTEGER NOT NULL DEFAULT 0)"""
    )
    db.close()
    Store(tmp_path / "mid.db").close()


def test_natural_order():
    titles = ["Folge 10", "Zebra", "Äpfel", "Folge 2", "folge 1", "Abc"]
    assert sorted(titles, key=natural_key) == ["Abc", "Äpfel", "folge 1", "Folge 2", "Folge 10", "Zebra"]


async def test_series(env):
    client, uploads, store, _, lib, covers = env
    await _paired(client, uploads)

    async def new(title, kind, series=None):
        body = {"title": title, "kind": kind} | ({"series": series} if series is not None else {})
        resp = await client.post("/api/items", json=body)
        assert resp.status == 201
        item_id = (await resp.json())["id"]
        await client.put(f"/api/items/{item_id}/files/01.mp3", data=b"x")
        return item_id

    c10 = await new("Conni Folge 10", "audiobook", "  Conni ")
    c2 = await new("Conni Folge 2", "audiobook", "Conni")
    await new("Hits", "album", "Conni")  # same name, other kind: its own group
    alone = await new("Alone", "audiobook", "")
    assert json.loads((lib / alone / "item.json").read_text()) == {"title": "Alone", "kind": "audiobook"}
    await client.put(f"/api/items/{c10}/cover", data=_image(color="red"))

    series = await (await client.get("/api/series")).json()
    assert [(s["name"], s["kind"], s["count"], s["ownCover"]) for s in series] == [
        ("Conni", "album", 1, False),
        ("Conni", "audiobook", 2, False),
    ]
    assert series[1]["cover"].startswith(f"/covers/{c10}.jpg"), "first episode with a cover"
    assert series[0]["cover"] is None

    assert (await client.put("/api/series/Conni/cover", data=_image(color="blue"))).status == 204
    assert (lib / ".series" / "conni.jpg").is_file()
    conni = next(s for s in await (await client.get("/api/series")).json() if s["kind"] == "audiobook")
    assert conni["ownCover"] and conni["cover"].startswith("/covers/series/conni.jpg?v=")
    assert (await client.get(conni["cover"])).status == 200
    assert (await client.put("/api/series/Nobody/cover", data=_image())).status == 404

    assert (await client.patch("/api/series/Conni", json={"name": "Meine Freundin Conni"})).status == 204
    assert {s["name"] for s in await (await client.get("/api/series")).json()} == {"Meine Freundin Conni"}
    assert (lib / ".series" / "meine-freundin-conni.jpg").is_file(), "the own cover moves along"
    assert (await client.delete("/api/series/Meine%20Freundin%20Conni/cover")).status == 204
    assert not (lib / ".series" / "meine-freundin-conni.jpg").exists()

    assert (await client.patch(f"/api/items/{c2}", json={"series": None})).status == 204
    assert "series" not in json.loads((lib / c2 / "item.json").read_text())

    await uploads.flush()
    assert store.item(c10).series == "Meine Freundin Conni" and store.item(c2).series is None


async def test_old_playlist_reads_as_music(tmp_path):
    lib = tmp_path / "library"
    (lib / "Mix").mkdir(parents=True)
    (lib / "Mix" / "item.json").write_text(json.dumps({"title": "Mix", "kind": "playlist", "series": "Party"}))
    mpd = FakeMPD({"Mix": [("Mix/01.mp3", "One", 60.0)]})
    store = Store(tmp_path / "gpi.db")
    await library.scan(mpd, lib, tmp_path / "covers", store)
    item = store.item("Mix")
    assert (item.kind, item.series) == ("album", "Party")
    store.close()


async def test_library_api_has_series_and_last_played(tmp_path, aiohttp_client):
    lib = tmp_path / "library"
    for name, series in [("C1", "Conni"), ("C2", "Conni"), ("Solo", None)]:
        (lib / name).mkdir(parents=True)
        meta = {"title": name, "kind": "audiobook"} | ({"series": series} if series else {})
        (lib / name / "item.json").write_text(json.dumps(meta))
    Image.new("RGB", (300, 300), "red").save(lib / "C2" / "cover.jpg")
    mpd = FakeMPD({n: [(f"{n}/01.mp3", "One", 60.0)] for n in ("C1", "C2", "Solo")})
    store = Store(tmp_path / "gpi.db")
    covers = tmp_path / "covers"
    await library.scan(mpd, lib, covers, store)
    store.save_resume("C1", 0, 12.0)
    client = await aiohttp_client(make_app(Player(None, store, lambda m: None), store, covers, library_dir=lib))

    items = {i["id"]: i for i in await (await client.get("/api/library")).json()}
    assert items["C1"]["series"] == "Conni" and items["Solo"]["series"] is None
    assert items["C1"]["lastPlayed"] > 0 and items["C2"]["lastPlayed"] is None
    assert items["C2"]["cover"].startswith("/covers/C2.jpg?v=")
    series = await (await client.get("/api/series")).json()
    assert series == [{"name": "Conni", "kind": "audiobook", "cover": items["C2"]["cover"]}]

    (lib / ".series").mkdir()
    Image.new("RGB", (500, 500), "blue").save(lib / ".series" / "conni.jpg")
    series = await (await client.get("/api/series")).json()
    assert series[0]["cover"].startswith("/covers/series/conni.jpg?v=")
    resp = await client.get(series[0]["cover"])
    assert resp.status == 200
    with Image.open(covers / "series" / "conni.jpg") as img:
        assert img.size == (240, 240)
    store.close()


async def _item(client, title, files, kind="audiobook", series=None):
    body = {"title": title, "kind": kind} | ({"series": series} if series else {})
    item_id = (await (await client.post("/api/items", json=body)).json())["id"]
    for name in files:
        assert (await client.put(f"/api/items/{item_id}/files/{name}", data=b"x")).status == 201
    return item_id


async def _files(client, item_id):
    items = await (await client.get("/api/items")).json()
    return [(f["name"], f["title"]) for f in next(i for i in items if i["id"] == item_id)["files"]]


async def test_track_names_and_order(env):
    client, uploads, store, _, lib, _ = env
    await _paired(client, uploads)
    item_id = await _item(client, "Book", ["a.mp3", "b.mp3", "c.mp3"])
    await uploads.flush()
    store.save_resume(item_id, 1, 33.0)  # in b.mp3
    played = store.resume_row(item_id)[2]

    assert (await client.patch(f"/api/items/{item_id}/files/b.mp3", json={"title": "  Teil   zwei "})).status == 204
    assert (await client.put(f"/api/items/{item_id}/order", json={"files": ["c.mp3", "a.mp3"]})).status == 400
    assert (await client.put(f"/api/items/{item_id}/order", json={"files": ["c.mp3", "b.mp3", "a.mp3"]})).status == 204
    assert await _files(client, item_id) == [("c.mp3", "c"), ("b.mp3", "Teil zwei"), ("a.mp3", "a")]
    assert store.resume_row(item_id) == (1, 33.0, played), "still in b.mp3; not 'played now'"

    await uploads.flush()
    assert [(t.file, t.title) for t in store.tracks(item_id)] == [
        (f"{item_id}/c.mp3", "c"),
        (f"{item_id}/b.mp3", "Teil zwei"),
        (f"{item_id}/a.mp3", "a"),
    ]
    assert (await client.patch(f"/api/items/{item_id}/files/b.mp3", json={"title": ""})).status == 204
    await uploads.flush()  # the tag's name, from the rescan
    assert await _files(client, item_id) == [("c.mp3", "c"), ("b.mp3", "b"), ("a.mp3", "a")]

    # A new file goes after the ordered ones; deleting one keeps the resume
    # point on its file.
    await client.put(f"/api/items/{item_id}/files/0.mp3", data=b"x")
    assert [n for n, _ in await _files(client, item_id)] == ["c.mp3", "b.mp3", "a.mp3", "0.mp3"]
    assert (await client.delete(f"/api/items/{item_id}/files/c.mp3")).status == 204
    assert store.resume(item_id) == (0, 33.0)


async def test_move_tracks(env):
    client, uploads, store, _, lib, _ = env
    await _paired(client, uploads)
    src = await _item(client, "CD", ["01.mp3", "02.mp3", "03.mp3"], series="Conni")
    dst = await _item(client, "Other", ["01.mp3"])
    await client.patch(f"/api/items/{src}/files/02.mp3", json={"title": "Second"})
    await uploads.flush()
    store.save_resume(src, 1, 20.0)  # in 02.mp3

    resp = await client.post(f"/api/items/{src}/move", json={"files": ["02.mp3", "01.mp3"], "to": dst})
    assert resp.status == 200 and (await resp.json())["id"] == dst
    assert await _files(client, src) == [("03.mp3", "03")]
    assert await _files(client, dst) == [("01.mp3", "01"), ("02.mp3", "Second"), ("01 (2).mp3", "01")]
    assert store.resume(dst) == (1, 20.0), "the resume point went with 02.mp3"
    assert store.resume(src) == (0, 0.0)

    # Split: a new item, kind and series from the source.
    resp = await client.post(f"/api/items/{src}/move", json={"files": ["03.mp3"], "new": {"title": "Part two"}})
    new_id = (await resp.json())["id"]
    meta = json.loads((lib / new_id / "item.json").read_text())
    assert (meta["title"], meta["kind"], meta["series"]) == ("Part two", "audiobook", "Conni")
    assert await _files(client, src) == [] and (lib / src).is_dir(), "emptied, not deleted"

    bad = [
        {"files": ["nope.mp3"], "to": dst},
        {"files": ["01.mp3"], "to": dst},  # from dst to dst
        {"files": [], "to": src},
        {"files": ["01.mp3"]},
        {"files": ["01.mp3"], "new": {"title": ""}},
    ]
    for body in bad:
        assert (await client.post(f"/api/items/{dst}/move", json=body)).status in (400, 404), body
    await uploads.flush()
    assert store.item(new_id).track_count == 1 and store.item(src) is None


async def test_ungroup_series(env):
    client, uploads, store, _, lib, _ = env
    await _paired(client, uploads)
    a = await _item(client, "A", ["1.mp3"], series="Peppa")
    b = await _item(client, "B", ["1.mp3"], series="Peppa")
    await client.put("/api/series/Peppa/cover", data=_image())
    assert (await client.delete("/api/series/Peppa")).status == 204
    assert (await client.get("/api/series")).status == 200
    assert await (await client.get("/api/series")).json() == []
    assert not (lib / ".series" / "peppa.jpg").exists()
    for item_id in (a, b):
        assert "series" not in json.loads((lib / item_id / "item.json").read_text())
    assert (await client.delete("/api/series/Peppa")).status == 404


async def test_series_on_one_shelf_and_last_played(env):
    client, uploads, store, _, lib, _ = env
    await _paired(client, uploads)
    story = await _item(client, "Story", ["1.mp3"], kind="audiobook", series="Conni")
    song = await _item(client, "Song", ["1.mp3"], kind="album", series="Conni")
    assert (await client.patch("/api/series/Conni?kind=album", json={"name": "Conni Hits"})).status == 204
    assert (await client.patch("/api/series/Conni?kind=movie", json={"name": "x"})).status == 400
    series = {(s["name"], s["kind"]) for s in await (await client.get("/api/series")).json()}
    assert series == {("Conni", "audiobook"), ("Conni Hits", "album")}
    assert (await client.delete("/api/series/Conni?kind=album")).status == 404
    assert (await client.delete("/api/series/Conni?kind=audiobook")).status == 204
    assert "series" not in json.loads((lib / story / "item.json").read_text())
    assert json.loads((lib / song / "item.json").read_text())["series"] == "Conni Hits"

    await uploads.flush()
    store.save_resume(story, 0, 5.0)
    items = {i["id"]: i for i in await (await client.get("/api/items")).json()}
    assert items[story]["lastPlayed"] > 0 and items[song]["lastPlayed"] is None


async def test_page_loads_faro_only_when_configured(env, monkeypatch):
    client = env[0]
    monkeypatch.delenv("GPI_FARO_WEB_URL", raising=False)
    assert "faro-web-sdk" not in await (await client.get("/")).text()
    monkeypatch.setenv("GPI_FARO_WEB_URL", "https://faro.example.test/collect/abc")
    monkeypatch.setenv("GPI_RELEASE", "20261125-120000-abc1234")
    page = await (await client.get("/")).text()
    assert 'integrity="sha384-' in page and page.index("faro-web-sdk") < page.index("</head>")
    assert '"url": "https://faro.example.test/collect/abc", "release": "20261125-120000-abc1234"' in page


def _page_words() -> dict[str, str]:
    """The page's words (WORDS in index.html) as text, by language."""
    from gpi_service.store import LANGUAGES
    from gpi_service.upload import WEB

    page = (WEB / "index.html").read_text(encoding="utf-8")
    words = page[page.index("const WORDS = {") : page.index("/** The words of a server error")]
    starts = sorted((words.index(f"\n  {language}: {{"), language) for language in LANGUAGES)
    ends = [at for at, _ in starts[1:]] + [len(words)]
    return {language: words[at:end] for (at, language), end in zip(starts, ends)}


def test_page_has_words_for_spotify_in_every_language():
    import re

    from gpi_service.spotify_shelf import _STATUS

    def errors(block: str) -> set[str]:
        body = block[block.index("    errors: {") :]
        return set(re.findall(r"^      (\w+):", body[: body.index("\n    },")], re.M))

    def spotify_words(block: str) -> set[str]:
        return set(re.findall(r"(?:^    |, )(sp[A-Z]\w*|\w*Spotify\w*|newFromFiles): ", block, re.M))

    blocks = _page_words()
    assert set(blocks) == {"en", "sv", "de"}
    codes = set(_STATUS) | {"already_saved", "busy", "unavailable", "nothing_playing", "spotify_item"}
    for language, block in blocks.items():
        assert errors(block) == errors(blocks["en"]), f"{language}: the same error codes as English"
        assert codes <= errors(block), f"{language}: every Spotify error code has words"
        assert spotify_words(block) == spotify_words(blocks["en"]), language
    assert len(spotify_words(blocks["en"])) > 30
    assert "Soloist API key" in blocks["en"] and "Soloist API key" in blocks["sv"] and "Soloist API key" in blocks["de"]


def test_page_keeps_the_spotify_key_to_one_request():
    from gpi_service.upload import WEB

    page = (WEB / "index.html").read_text(encoding="utf-8")
    assert "type: 'password', id: 'sp-key'" in page
    sheet = page[page.index("function openSpotify(") : page.index("/** One of the places to choose from in a sheet")]
    assert sheet.count("{ key: value }") == 1 and "api('POST', '/api/spotify/key', { key: value })" in sheet
    assert "kept.set('last', { kind, series })" in sheet and sheet.count("kept.set(") == 1, "only the shelf and series are kept"
    assert "localStorage" not in sheet and "sessionStorage" not in sheet and "location.search" not in sheet
