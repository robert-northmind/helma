import asyncio
import json

import pytest

from gpi_service import library, spotify
from gpi_service.players import Players
from gpi_service.store import Store

from .fake_mpd import FakeMPD
from .fake_soloist import FakeSoloist

SONGS = {"Songs": [(f"Songs/{n:02}.mp3", f"Song {n}", 120.0) for n in range(1, 3)]}
FOX = "spotify:album:fox"
MIX = "spotify:playlist:mix"
CONTEXTS = {
    FOX: ("The Fox", [(f"spotify:track:fox{n}", f"Chapter {n}", 600.0) for n in range(1, 5)]),
    MIX: ("Mix", [(f"spotify:track:mix{n}", f"Mix {n}", 200.0) for n in range(1, 3)]),
    "spotify:album:other": ("Other", [("spotify:track:other1", "Other 1", 100.0)]),
}


def spotify_folder(lib, item_id, uri, **meta):
    folder = lib / item_id
    folder.mkdir(parents=True)
    tracks = [{"uri": u, "title": t, "duration": d} for u, t, d in CONTEXTS[uri][1]]
    (folder / "item.json").write_text(json.dumps({"source": "spotify", "uri": uri, "tracks": tracks} | meta))


@pytest.fixture
async def env(tmp_path):
    lib = tmp_path / "library"
    (lib / "Songs").mkdir(parents=True)
    spotify_folder(lib, "fox", FOX, title="The Fox", kind="audiobook", series="Animals")
    spotify_folder(lib, "mix", MIX)
    mpd = FakeMPD(SONGS)
    soloist = FakeSoloist(CONTEXTS)
    store = Store(tmp_path / "gpi.db")
    sent = []
    players = Players(mpd, store, sent.append, soloist)
    await library.scan(mpd, lib, tmp_path / "covers", store)
    await players.start()
    watcher = asyncio.create_task(players.watch())
    yield players, soloist, mpd, store, sent, lib
    watcher.cancel()
    await players.stop()
    store.close()


async def _settle():
    for _ in range(20):
        await asyncio.sleep(0)


def names(soloist):
    return [name for name, _ in soloist.sent]


async def test_scan_indexes_spotify_folders(env):
    players, soloist, mpd, store, sent, lib = env
    fox = store.item("fox")
    assert (fox.title, fox.kind, fox.source, fox.uri, fox.series, fox.track_count) == ("The Fox", "audiobook", "spotify", FOX, "Animals", 4)
    assert [t.file for t in store.tracks("fox")][:2] == ["spotify:track:fox1", "spotify:track:fox2"]
    mix = store.item("mix")
    assert (mix.title, mix.kind) == ("mix", "album"), "defaults: the folder's name, music"
    assert store.item("Songs").source == "local"
    assert store.item_by_uri(MIX).id == "mix"


async def test_broken_spotify_folder_is_skipped(env):
    players, soloist, mpd, store, sent, lib = env
    (lib / "bad").mkdir()
    (lib / "bad" / "item.json").write_text(json.dumps({"source": "spotify", "uri": "spotify:album:x", "tracks": []}))
    await library.scan(mpd, lib, lib.parent / "covers", store)
    assert store.item("bad") is None


async def test_play_from_the_start(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("fox")
    assert soloist.sent == [("play", {"uri": FOX})], "no muting, skipping or seeking needed"
    state = players.state()
    assert (state["itemId"], state["trackIndex"], state["trackCount"], state["trackTitle"]) == ("fox", 0, 4, "Chapter 1")
    assert state["playing"] and state["duration"] == 600.0
    assert sent[-1] == state


async def test_resume_skips_ahead_muted_then_seeks(env):
    players, soloist, mpd, store, sent, lib = env
    store.save_resume("fox", 2, 95.0)
    await players.play("fox")
    assert soloist.sent == [
        ("set_volume", {"volume": 0}),
        ("play", {"uri": FOX}),
        ("skip_next", {}),
        ("skip_next", {}),
        ("seek", {"position_ms": 95000}),
        ("set_volume", {"volume": 70}),
    ]
    state = players.state()
    assert (state["trackIndex"], state["position"], state["playing"]) == (2, 95.0, True)
    during = [s for s in sent if s["itemId"] == "fox"]
    assert all(s["trackIndex"] == 2 for s in during), "the UI never sees the tracks skipped over"


async def test_pause_and_track_change_save_the_resume_point(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("fox")
    soloist.at(42)
    await players.toggle()
    assert store.resume("fox") == (0, 42.0) and not players.state()["playing"]
    await players.toggle()
    assert names(soloist)[-2:] == ["pause", "play"] and soloist.sent[-1] == ("play", {}), "plain resume"
    soloist.track_ends()
    assert store.resume("fox") == (1, 0.0)


async def test_end_of_item_rewinds_it(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("mix", 1)
    soloist.at(150)
    soloist.track_ends()
    assert store.resume("mix") == (0, 0.0)
    state = players.state()
    assert (state["itemId"], state["trackIndex"], state["playing"]) == ("mix", 0, False)


async def test_next_previous_and_seek_stay_inside_the_item(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("mix")
    await players.next()
    assert players.state()["trackIndex"] == 1
    await players.next()
    assert players.state()["trackIndex"] == 1 and players.state()["playing"], "no next after the last track"
    soloist.at(30)
    await players.previous()
    assert (players.state()["trackIndex"], players.state()["position"]) == (1, 0.0), "restarts the track"
    await players.previous()
    assert players.state()["trackIndex"] == 0
    await players.seek_by(-10)
    assert players.state()["position"] == 0.0
    await players.seek_by(500)
    assert players.state()["position"] == 199.0, "not past the end"


async def test_picking_a_track_in_the_loaded_item(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("fox", 3)
    assert players.state()["trackIndex"] == 3
    soloist.sent.clear()
    await players.play("fox", 1)
    assert names(soloist) == ["seek", "skip_prev", "seek", "skip_prev", "seek"], "back two tracks, no reload"
    assert (players.state()["trackIndex"], players.state()["position"]) == (1, 0.0)


async def test_switching_between_local_and_spotify(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("Songs")
    mpd.elapsed = 33.0
    sent.clear()
    await players.play("fox")
    assert mpd.state == "stop" and mpd.queue == [], "MPD let go"
    assert store.resume("Songs") == (0, 33.0)
    assert players.state()["itemId"] == "fox"
    assert all(s["itemId"] is not None for s in sent), "no blank state in between"
    soloist.at(20)
    await players.play("Songs")
    await _settle()
    assert soloist.state == "paused" and store.resume("fox") == (0, 20.0)
    assert players.state()["itemId"] == "Songs" and mpd.state == "play"
    assert sent[-1]["itemId"] == "Songs"


async def test_last_played_spotify_item_is_cued_at_start(env):
    players, soloist, mpd, store, sent, lib = env
    store.save_resume("fox", 1, 50.0)
    again = Players(mpd, store, sent.append, soloist)
    await again.start()
    state = again.state()
    assert (state["itemId"], state["trackIndex"], state["position"], state["playing"]) == ("fox", 1, 50.0, False)
    assert soloist.sent == [], "never autoplay"
    await again.toggle()
    assert ("play", {"uri": FOX}) in soloist.sent and again.state()["playing"]
    assert again.state()["trackIndex"] == 1


async def test_plain_resume_when_soloist_still_has_the_item(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("fox", 2)
    soloist.at(70)
    await players.toggle()
    soloist.sent.clear()
    await players.play("fox")
    assert soloist.sent == [("play", {})]


async def test_cast_from_a_phone_takes_over(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("Songs")
    soloist.cast(MIX)
    await _settle()
    assert mpd.state == "stop", "the local player went silent"
    assert players.state()["itemId"] == "mix", "a saved item's playlist shows as that item"
    soloist.cast("spotify:album:other")
    await _settle()
    state = players.state()
    assert (state["itemId"], state["trackTitle"], state["playing"]) == (None, "Other 1", True)
    assert store.resume("mix") == (0, 0.0)
    await players.toggle()
    assert soloist.state == "paused", "the buttons still work on it"


async def test_buttons_work_on_a_cast(env):
    players, soloist, mpd, store, sent, lib = env
    soloist.cast(MIX)
    soloist.contexts["spotify:album:two"] = ("Two", [("spotify:track:t1", "T1", 100.0), ("spotify:track:t2", "T2", 100.0)])
    soloist.cast("spotify:album:two")
    await _settle()
    await players.next()
    assert players.state()["trackTitle"] == "T2" and players.state()["itemId"] is None
    await players.seek_by(30)
    assert players.state()["position"] == 30.0
    await players.previous()
    assert soloist.sent[-1] == ("skip_prev", {})


async def test_pause_covers_both_players(env):
    players, soloist, mpd, store, sent, lib = env
    await players.pause()
    assert soloist.sent == [] and mpd.state == "stop", "nothing playing: nothing happens"
    await players.play("Songs")
    await players.pause()
    assert mpd.state == "pause"
    await players.pause()
    assert mpd.state == "pause", "not a toggle"
    await players.play("fox")
    await players.pause()
    assert soloist.state == "paused" and players.state()["itemId"] == "fox"
    n = len(soloist.sent)
    await players.pause()
    assert len(soloist.sent) == n


async def test_volume_stays_at_the_cap(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("fox")
    soloist.phone_volume(100)
    await _settle()
    assert soloist.vol == 70
    soloist.phone_volume(30)
    await _settle()
    assert soloist.vol == 70, "the wheel is the volume control, not the phone's slider"


async def test_a_new_cap_applies_to_both_players(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("fox")
    store.set_setting("volume_cap", "50")
    await players.apply_volume_cap()
    assert (soloist.vol, mpd.volume) == (50, 50)
    soloist.phone_volume(70)
    await _settle()
    assert soloist.vol == 50
    store.set_setting("volume_output", "headphones")
    store.set_setting("volume_cap_headphones", "30")
    await players.apply_volume_cap()
    assert (soloist.vol, mpd.volume) == (30, 30)


async def test_starting_shows_until_it_plays(env):
    players, soloist, mpd, store, sent, lib = env
    store.save_resume("fox", 2, 95.0)
    await players.play("fox")
    fox = [s for s in sent if s["itemId"] == "fox"]
    assert fox[0]["starting"] and fox[0]["playing"], "the UI knows at once, before any sound"
    assert not fox[-1]["starting"] and fox[-1]["playing"]
    assert not players.state()["starting"]


async def test_shuffle_from_the_phone_is_turned_off(env):
    players, soloist, mpd, store, sent, lib = env
    soloist.shuffled = True
    soloist._report()
    await players.play("fox")
    assert soloist.sent[0] == ("set_shuffle", {"enabled": False}) and not soloist.shuffled


async def test_spotify_unavailable(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("Songs")
    soloist.drop()
    await players.play("fox")
    assert players.state()["itemId"] == "Songs" and mpd.state == "play", "the local item keeps playing"


async def test_spotify_unavailable_is_reported(env):
    players, soloist, mpd, store, sent, lib = env
    failed = []
    players.on_play_failed = lambda item_id, reason: failed.append((item_id, reason))
    soloist.drop()
    await players.play("fox")
    assert failed == [("fox", "unavailable")]


async def test_offline_spotify_item_is_not_tried(env):
    players, soloist, mpd, store, sent, lib = env
    failed = []
    players.on_play_failed = lambda item_id, reason: failed.append((item_id, reason))
    players.online = lambda: False
    await players.play("Songs")
    await players.play("fox")
    assert failed == [("fox", "offline")]
    assert soloist.sent == [], "Soloist wouldn't notice for a while"
    assert players.state()["itemId"] == "Songs" and mpd.state == "play", "the local item keeps playing"

    # A Spotify item already playing plays on from what Soloist has; one
    # that is only cued isn't started.
    players.online = lambda: True
    await players.play("fox")
    await players.toggle()  # pause
    players.online = lambda: False
    await players.toggle()
    assert soloist.status == "playing", "loaded: a plain resume works offline"
    assert failed == [("fox", "offline")]


async def test_spotify_not_loading_is_reported(env, monkeypatch):
    players, soloist, mpd, store, sent, lib = env
    monkeypatch.setattr(spotify, "LOAD_TIMEOUT", 0.2)
    failed = []
    players.on_play_failed = lambda item_id, reason: failed.append((item_id, reason))
    monkeypatch.delitem(soloist.contexts, MIX)  # Spotify accepts the command and nothing happens
    await players.play("mix")
    assert failed == [("mix", "not_loaded")]
    assert not players.state()["playing"]


async def test_connection_lost_while_playing(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("fox", 1)
    soloist.at(80)
    await players.toggle()
    soloist.drop()
    state = players.state()
    assert (state["itemId"], state["trackIndex"], state["position"], state["playing"]) == ("fox", 1, 80.0, False)


async def test_deleted_item_is_let_go(env):
    players, soloist, mpd, store, sent, lib = env
    await players.play("fox")
    (lib / "fox" / "item.json").unlink()
    (lib / "fox").rmdir()
    await library.scan(mpd, lib, lib.parent / "covers", store)
    await players.forget_missing()
    assert soloist.state == "paused" and players.state()["itemId"] is None


async def test_without_soloist_only_local_items_play(tmp_path):
    lib = tmp_path / "library"
    (lib / "Songs").mkdir(parents=True)
    spotify_folder(lib, "fox", FOX)
    mpd, store = FakeMPD(SONGS), Store(tmp_path / "gpi.db")
    players = Players(mpd, store, lambda m: None)
    await library.scan(mpd, lib, tmp_path / "covers", store)
    await players.start()
    await players.play("fox")
    assert players.state()["itemId"] is None
    await players.play("Songs")
    assert players.state()["itemId"] == "Songs"
    store.close()


# Saving to the shelves (spotify_shelf.py)

from aiohttp import web  # noqa: E402
from PIL import Image  # noqa: E402

from gpi_service.api import make_app  # noqa: E402
from gpi_service.spotify_shelf import ShelfError, SpotifyShelf, add_routes, parse_link  # noqa: E402
from gpi_service.spotify_stall import StallWatch  # noqa: E402
from gpi_service.upload import Uploads, make_upload_app  # noqa: E402

OTHER = "spotify:album:other"
STORY = "spotify:show:story"


@pytest.fixture
async def shelf_env(env, tmp_path):
    players, soloist, mpd, store, sent, lib = env
    soloist.contexts[STORY] = ("A Story", [(f"spotify:episode:s{n}", f"Part {n}", 900.0) for n in range(1, 4)])
    covers = tmp_path / "covers"

    async def rescan():
        await library.scan(mpd, lib, covers, store)
        await players.forget_missing()

    fetched = []

    async def fetch(url, params):
        fetched.append(url)
        out = tmp_path / "fetched.png"
        Image.new("RGB", (640, 640), "green").save(out)
        return out.read_bytes()

    uploads = Uploads(store, lib, covers, rescan)
    told = []
    shelf = SpotifyShelf(players, uploads, rescan, lambda: told.append(1), fetch)
    return shelf, players, soloist, mpd, store, lib, fetched, told


def test_parse_link():
    assert parse_link("https://open.spotify.com/album/1SGRu0ogIgRdj9tjO1F8rp?si=abc") == "spotify:album:1SGRu0ogIgRdj9tjO1F8rp"
    assert parse_link(" https://open.spotify.com/intl-de/playlist/6ZI27nPoR9pWDuNdjSveBq ") == "spotify:playlist:6ZI27nPoR9pWDuNdjSveBq"
    assert parse_link("spotify:show:1SGRu0ogIgRdj9tjO1F8rp") == "spotify:show:1SGRu0ogIgRdj9tjO1F8rp"
    for bad in ("https://open.spotify.com/track/1SGRu0ogIgRdj9tjO1F8rp", "https://example.com/album/1SGRu0ogIgRdj9tjO1F8rp", "spotify:artist:1SGRu0ogIgRdj9tjO1F8rp", "", "album"):
        assert parse_link(bad) is None, bad


async def test_info_follows_what_spotify_plays(shelf_env):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    assert shelf.info() == {"available": True, "setup": None, "playing": None}
    soloist.cast(OTHER)
    await _settle()
    playing = shelf.info()["playing"]
    assert (playing["uri"], playing["title"], playing["trackTitle"], playing["kind"], playing["itemId"]) == (OTHER, "Other", "Other 1", "album", None)
    assert playing["artist"] == "Some Artist"
    assert playing["saveable"] and playing["playing"] and playing["cover"] == f"https://covers/{OTHER}"
    assert told, "the UI was told"
    soloist.cast(MIX)
    await _settle()
    assert shelf.info()["playing"]["itemId"] == "mix"
    soloist.drop()
    assert shelf.info() == {"available": False, "setup": None, "playing": None}


async def test_save_what_plays_and_carry_on(shelf_env):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    soloist.cast(STORY)
    soloist.track_ends()
    soloist.at(120)
    await _settle()
    item_id = await shelf.save_playing("audiobook", "Stories")
    assert item_id == "a-story"
    meta = json.loads((lib / "a-story" / "item.json").read_text())
    assert (meta["title"], meta["kind"], meta["series"], meta["source"], meta["uri"]) == ("A Story", "audiobook", "Stories", "spotify", STORY)
    assert [t["title"] for t in meta["tracks"]] == ["Part 1", "Part 2", "Part 3"] and meta["tracks"][0]["duration"] == 900.0
    assert (lib / "a-story" / "cover.jpg").is_file() and fetched == [f"https://covers/{STORY}"]
    item = store.item("a-story")
    assert (item.source, item.track_count, item.has_cover) == ("spotify", 3, True)
    state = players.state()
    assert (state["itemId"], state["trackIndex"], state["position"], state["playing"]) == ("a-story", 1, 120.0, True), "continues where it was"
    assert soloist.vol == 70, "volume is back"
    assert shelf.info()["playing"]["itemId"] == "a-story"
    with pytest.raises(ShelfError) as err:
        await shelf.save_playing("audiobook")
    assert (err.value.code, err.value.item_id) == ("already_saved", "a-story")


BOOK = "spotify:show:book"


def book(soloist, chapters=7):
    """An audiobook Spotify's account is in the middle of (chapter 6)."""
    soloist.contexts[BOOK] = ("The Turtle", [(f"spotify:episode:b{n}", f"Track {n}", 240.0 + n) for n in range(1, chapters + 1)])
    soloist.own_place[BOOK] = (5, 84000)


async def test_save_an_audiobook_with_all_its_chapters(shelf_env, monkeypatch):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    monkeypatch.setattr(spotify, "LIST_EVERY", 0.01)
    book(soloist)
    soloist.placeholders = 2
    soloist.cast(BOOK)
    await _settle()
    item_id = await shelf.save_playing("audiobook")
    tracks = json.loads((lib / item_id / "item.json").read_text())["tracks"]
    assert [(t["uri"], t["title"], t["duration"]) for t in tracks] == [(f"spotify:episode:b{n}", f"Track {n}", 240.0 + n) for n in range(1, 8)]
    state = players.state()
    assert (state["trackIndex"], state["trackCount"], state["playing"]) == (0, 7, True), "back to where the cast was"
    assert soloist.vol == 70


async def test_audiobook_that_stays_unlisted_is_not_saved(shelf_env, monkeypatch):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    monkeypatch.setattr(spotify, "LIST_EVERY", 0.01)
    monkeypatch.setattr(spotify, "LIST_TIMEOUT", 0.05)
    book(soloist)
    soloist.placeholders = 1000
    with pytest.raises(ShelfError) as err:
        await shelf.add_link(BOOK, "audiobook")
    assert err.value.code == "not_loaded" and not (lib / "the-turtle").exists()
    assert soloist.state == "paused" and soloist.vol == 70


async def test_a_list_cut_at_soloists_limit_is_saved(shelf_env, monkeypatch):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    monkeypatch.setattr(spotify, "LIST_TIMEOUT", 0.0)
    long = [{"uri": f"spotify:track:l{n}", "decorations": {"identity": {"name": f"Song {n}"}}} for n in range(80)]

    async def queue():
        return [*long, {"uri": "spotify:meta:node_rules_placeholder", "decorations": {}}]

    monkeypatch.setattr(soloist, "queue", queue)
    item_id = await shelf.add_link(OTHER, "album")
    assert store.item(item_id).track_count == 80


@pytest.mark.parametrize("resume", [(0, 0.0), (1, 30.0), (5, 10.0), (6, 100.0)])
async def test_audiobook_plays_from_helmas_place_not_spotifys(shelf_env, resume):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    book(soloist)
    await shelf.add_link(BOOK, "audiobook")
    await players.play("fox", 3)
    store.save_resume("the-turtle", *resume)
    soloist.sent.clear()
    await players.play("the-turtle")
    state = players.state()
    assert (state["trackIndex"], state["position"], state["playing"]) == (*resume, True)
    assert soloist.sent[0] == ("set_volume", {"volume": 0}), "Spotify's own place isn't heard"
    assert soloist.vol == 70


async def test_save_a_paused_audiobook_continues_where_it_was(shelf_env):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    book(soloist)
    soloist.cast(BOOK)
    await _settle()
    soloist.track_ends()
    soloist.at(33)
    await soloist.command("pause")
    await _settle()
    await shelf.save_playing("audiobook")
    assert not players.state()["playing"] and soloist.state == "paused"
    await players.toggle()
    state = players.state()
    assert (state["itemId"], state["trackIndex"], state["position"], state["playing"]) == ("the-turtle", 1, 33.0, True)


@pytest.mark.parametrize("resume", [(0, 0.0), (3, 50.0)])
async def test_switching_from_paused_to_an_audiobook_waits_for_its_chapter(shelf_env, resume):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    book(soloist)
    await shelf.add_link(BOOK, "audiobook")
    await players.play("fox", 3)
    await players.toggle()
    soloist.late_item = True
    store.save_resume("the-turtle", *resume)
    await players.play("the-turtle")
    state = players.state()
    assert (state["trackIndex"], state["position"], soloist.item_uri) == (*resume, f"spotify:episode:b{resume[0] + 1}")


async def test_switching_from_paused_waits_for_the_new_track(env):
    """Soloist shows the new context with an empty item for a moment."""
    players, soloist, mpd, store, sent, lib = env
    await players.play("fox", 3)
    await players.toggle()
    soloist.late_item = True
    store.save_resume("mix", 1, 20.0)
    await players.play("mix")
    state = players.state()
    assert (state["itemId"], state["trackIndex"], state["position"], soloist.item_uri) == ("mix", 1, 20.0, "spotify:track:mix2")


async def test_unknown_first_track_counts_as_the_first(env, monkeypatch):
    """A changed playlist, played after an item that was further along."""
    players, soloist, mpd, store, sent, lib = env
    monkeypatch.setattr(spotify, "SKIP_TIMEOUT", 0.05)
    await players.play("fox", 3)
    soloist.contexts = soloist.contexts | {MIX: ("Mix", [("spotify:track:new", "New", 100.0), *CONTEXTS[MIX][1][1:]])}
    await players.play("mix", 1)
    assert soloist.item_uri == "spotify:track:mix2" and players.state()["trackIndex"] == 1


async def test_placeholders_in_a_saved_item_are_left_out(env):
    players, soloist, mpd, store, sent, lib = env
    hole = {"uri": "spotify:meta:node_rules_placeholder", "title": "", "duration": 0.0}
    (lib / "old").mkdir()
    (lib / "old" / "item.json").write_text(json.dumps({"source": "spotify", "uri": BOOK, "tracks": [hole, {"uri": "spotify:episode:b1", "title": "Track 1", "duration": 33}, hole]}))
    await library.scan(mpd, lib, lib.parent / "covers", store)
    assert [t.file for t in store.tracks("old")] == ["spotify:episode:b1"]


async def test_a_freeze_is_logged_once_with_what_may_explain_it(env, caplog):
    players, soloist, mpd, store, sent, lib = env
    now = [0.0]

    async def pactl(*args):
        if args == ("list", "short", "sinks"):
            return 0, "0\tspeaker\tmodule-alsa-sink.c\ts16le\tRUNNING\n1\tbluez_sink.AA_BB.a2dp_sink\tm\ts\tIDLE\n"
        return 0, 'Sink Input #14\n\tCorked: no\n\tBuffer Latency: 1776598 usec\n\tSink Latency: 192111 usec\n\tapplication.process.binary = "soloist"\n'

    watch = StallWatch(players.spotify, pactl, lambda: -60, lambda: now[0])
    await players.play("fox")
    soloist.last_command = ("skip_next", 0.0)
    caplog.set_level("INFO")

    async def look(ms):
        soloist.ms = ms
        soloist._report()
        await watch.look()
        now[0] += 5

    for ms in (0, 5000, 10000):
        await look(ms)
    assert "frozen" not in caplog.text
    for _ in range(4):
        await look(10100)
    lines = [r.getMessage() for r in caplog.records if "frozen at" in r.getMessage()]
    assert len(lines) == 1
    for part in ("10.1 s of spotify:track:fox1", "last command skip_next", "-60 dBm", "speaker RUNNING, bluetooth IDLE", "corked no", "buffered 1776598 usec"):
        assert part in lines[0]
    assert "AA_BB" not in caplog.text
    await look(15000)
    assert "moves again" in caplog.text


async def test_save_while_paused_stays_paused(shelf_env):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    soloist.cast(OTHER)
    soloist.at(30)
    await soloist.command("pause")
    await shelf.save_playing("album", title="My Name")
    assert store.item("my-name").title == "My Name" and soloist.state == "paused"
    assert store.resume("my-name") == (0, 30.0)


async def test_nothing_to_save(shelf_env):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    with pytest.raises(ShelfError) as err:
        await shelf.save_playing("album")
    assert err.value.code == "nothing_playing"


async def test_add_link_keeps_the_local_item_playing(shelf_env):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    await players.play("Songs")
    item_id = await shelf.add_link("https://open.spotify.com/album/other", "album")
    assert store.item("other").uri == OTHER and store.item("other").title == "Other"
    assert mpd.state == "play" and players.state()["itemId"] == "Songs", "the kid's music wasn't touched"
    assert soloist.state == "paused" and soloist.vol == 70
    assert ("set_volume", {"volume": 0}) in soloist.sent, "loaded muted"


async def test_add_link_resumes_the_spotify_item_that_played(shelf_env):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    await players.play("fox", 2)
    soloist.at(200)
    await shelf.add_link(OTHER, "album", title="Other one")
    state = players.state()
    assert (state["itemId"], state["trackIndex"], state["position"], state["playing"]) == ("fox", 2, 200.0, True)


async def test_add_link_errors(shelf_env, monkeypatch):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    monkeypatch.setattr("gpi_service.spotify.LOAD_TIMEOUT", 0.2)
    for link, kind, code in [
        ("https://open.spotify.com/track/1SGRu0ogIgRdj9tjO1F8rp", "album", "bad_link"),
        (FOX, "album", "already_saved"),
        (OTHER, "podcast", "bad_kind"),
        ("spotify:album:1SGRu0ogIgRdj9tjO1F8rp", "album", "not_loaded"),
    ]:
        with pytest.raises(ShelfError) as err:
            await shelf.add_link(link, kind)
        assert err.value.code == code, link
    assert not (lib / "spotify").exists(), "nothing half-made"
    soloist.drop()
    with pytest.raises(ShelfError) as err:
        await shelf.add_link(OTHER, "album")
    assert err.value.code == "unavailable"


async def test_spotify_api(shelf_env, aiohttp_client, tmp_path):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    client = await aiohttp_client(make_app(players, store, tmp_path / "covers", spotify=shelf))
    info = await (await client.get("/api/spotify")).json()
    assert info == {"enabled": True, "available": True, "setup": None, "playing": None}
    resp = await client.post("/api/spotify/save", json={"kind": "album"})
    assert resp.status == 409 and (await resp.json())["code"] == "nothing_playing"
    soloist.cast(OTHER)
    await _settle()
    resp = await client.post("/api/spotify/save", json={"kind": "album", "series": " Xmas "})
    assert resp.status == 201 and await resp.json() == {"id": "other"}
    assert store.item("other").series == "Xmas"
    library_json = await (await client.get("/api/library")).json()
    assert next(i for i in library_json if i["id"] == "other")["source"] == "spotify"
    resp = await client.post("/api/spotify/save", json={"kind": "album"})
    assert resp.status == 409 and await resp.json() == {"error": "already on Helma", "code": "already_saved", "id": "other"}
    assert (await client.post("/api/spotify/add", json={"link": MIX})).status == 404, "links only on the upload site"

    upload_app = make_upload_app(shelf.uploads)
    add_routes(upload_app, shelf, links=True)
    shelf.uploads.set_screen(True)
    site = await aiohttp_client(upload_app)
    assert (await site.get("/api/spotify")).status == 401, "behind the cookie"
    site.session.cookie_jar.update_cookies({"gpi_upload": shelf.uploads.token()})
    resp = await site.post("/api/spotify/add", json={"link": "https://open.spotify.com/show/story", "kind": "audiobook"})
    assert resp.status == 201, await resp.text()
    items = await (await site.get("/api/items")).json()
    assert {i["id"]: i["source"] for i in items} == {"Songs": "local", "fox": "spotify", "mix": "spotify", "other": "spotify", "a-story": "spotify"}
    resp = await site.put("/api/items/fox/files/extra.mp3", data=b"x")
    assert resp.status == 409 and (await resp.json())["code"] == "spotify_item", "no files into a Spotify item"
    (lib / "Songs" / "01.mp3").write_bytes(b"x")
    resp = await site.post("/api/items/Songs/move", json={"files": ["01.mp3"], "to": "fox"})
    assert resp.status == 409 and (lib / "Songs" / "01.mp3").exists()
    resp = await site.patch("/api/items/fox", json={"title": "Fox!", "series": None})
    assert resp.status == 204
    kept = json.loads((lib / "fox" / "item.json").read_text())
    assert (kept["title"], kept["uri"], len(kept["tracks"])) == ("Fox!", FOX, 4), "editing keeps what makes it a Spotify item"
    resp = await site.post("/api/spotify/add", json={"link": "nope", "kind": "album"})
    assert resp.status == 400 and (await resp.json())["code"] == "bad_link"


async def test_spotify_api_when_off(aiohttp_client, tmp_path):
    store = Store(tmp_path / "gpi.db")
    client = await aiohttp_client(make_app(Players(None, store, lambda m: None), store, tmp_path))
    assert await (await client.get("/api/spotify")).json() == {"enabled": False, "available": False, "setup": None, "playing": None}
    assert (await client.post("/api/spotify/save", json={"kind": "album"})).status == 404
    store.close()


# Setting Soloist up (soloist_setup.py)

from gpi_service.soloist_setup import SetupError, SoloistSetup  # noqa: E402


async def test_api_key_is_stored_through_stdin_and_soloist_started(shelf_env, aiohttp_client, tmp_path):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    ran = []

    async def run(argv, stdin=None, env=None):
        ran.append((argv, stdin, (env or {}).get("GPI_SOLOIST_DIR")))
        if "setup-api-key" in argv:
            (tmp_path / "soloist" / "data" / "credentials").mkdir(parents=True)
        return 0

    shelf.setup = SoloistSetup(soloist, tmp_path, tmp_path / "fetch", run)
    assert shelf.info()["setup"] == {"keySet": False, "running": True, "loggedIn": True}
    upload_app = make_upload_app(shelf.uploads)
    add_routes(upload_app, shelf, links=True)
    shelf.uploads.set_screen(True)
    site = await aiohttp_client(upload_app)
    site.session.cookie_jar.update_cookies({"gpi_upload": shelf.uploads.token()})
    for bad in ("", "two words", "x" * 600):
        resp = await site.post("/api/spotify/key", json={"key": bad})
        assert resp.status == 400 and (await resp.json())["code"] == "bad_key"
    assert ran == []
    resp = await site.post("/api/spotify/key", json={"key": "  secret-key-123 "})
    assert resp.status == 204
    home = tmp_path / "soloist"
    assert ran == [
        ([str(tmp_path / "fetch")], None, str(home / "bin")),
        ([str(home / "bin" / "soloist"), "setup-api-key", "--data-dir", str(home / "data")], b"secret-key-123\n", None),
        (["systemctl", "--no-block", "restart", "gpi-soloist.service"], None, None),
    ], "the key only on stdin"
    assert (await (await site.get("/api/spotify")).json())["setup"]["keySet"]


async def test_api_key_failures(shelf_env, tmp_path):
    shelf, players, soloist, mpd, store, lib, fetched, told = shelf_env
    fail = {"at": "fetch"}

    async def run(argv, stdin=None, env=None):
        return 1 if fail["at"] in " ".join(argv) else 0

    setup = SoloistSetup(soloist, tmp_path, tmp_path / "fetch", run)
    for at, code in (("fetch", "download"), ("setup-api-key", "failed"), ("systemctl", "failed")):
        fail["at"] = at
        with pytest.raises(SetupError) as err:
            await setup.set_key("key")
        assert err.value.code == code


async def test_soloist_restarted_while_stuck_logged_out(tmp_path):
    """Soloist started before the internet was there stays logged out:
    restarted after a while, less often each time, never without a session
    seen before or without the internet."""
    soloist = type("S", (), {"connected": True, "logged_in": False})()
    restarts, now, net = [], [0.0], {"up": True}

    async def run(argv, stdin=None, env=None):
        restarts.append(now[0])
        return 0

    async def online():
        return net["up"]

    (tmp_path / "soloist").mkdir()
    setup = SoloistSetup(soloist, tmp_path, tmp_path / "fetch", run)
    task = asyncio.create_task(setup.watch(online, every=0, clock=lambda: now[0]))

    async def at(t):
        now[0] = t
        for _ in range(5):
            await asyncio.sleep(0)

    await at(100)
    assert restarts == [], "no session seen yet: a phone may still have to pick Helma"
    soloist.logged_in = True
    await at(101)
    assert (tmp_path / "soloist" / "had-session").exists()
    soloist.logged_in = False
    net["up"] = False
    await at(200)
    await at(300)
    assert restarts == [], "offline: a restart wouldn't help"
    net["up"] = True
    await at(310)
    await at(339)
    assert restarts == []
    await at(341)
    assert restarts == [341]
    for t in range(342, 2000, 5):
        await at(t)
    gaps = [b - a for a, b in zip(restarts, restarts[1:])]
    assert len(restarts) >= 3 and all(g >= 120 for g in gaps) and gaps == sorted(gaps), gaps
    soloist.logged_in = True
    await at(2001)
    soloist.logged_in = False
    before = len(restarts)
    await at(2002)
    await at(2040)
    assert len(restarts) == before + 1, "a login resets the wait"
    task.cancel()
