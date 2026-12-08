"""Local HTTP/WebSocket API for the UI, bound to loopback only.

HTTP
    GET /api/library        [{id, title, kind, source, series, trackCount,
                              cover, resumeTrack, resumeTrackTitle,
                              resumePosition, lastPlayed}]
                            kind: "album" (music) | "audiobook" (stories);
                            series: name | null; lastPlayed: Unix time of
                            the last play/pause/position save | null
    GET /api/items/<id>/tracks   [{title, duration}] in play order; 404
                            for an unknown item
    GET /api/series         [{name, kind, cover}]   cover: the series' own,
                            else its first episode's (title order), else null
    GET /covers/<id>.jpg    pre-sized cover (240x240 JPEG)
    GET /covers/series/<slug>.jpg   a series' own cover (240x240)
    GET /api/upload         {open, url, address, code, wifiUrl, wifiAddress}
                            for the Manage library and add-network
                            screens; POST /api/upload/reset: new link and
                            code; POST /api/upload/open {"open": bool}: the
                            screen opened/closed (see upload.py)
    GET /api/theme          {theme}: the UI's look, one of THEMES;
                            POST /api/theme {"theme": name} sets it (and
                            the look file, see write_look_file)
    GET /api/language       {language}: the UI's language, one of
                            store.LANGUAGES ("en", "sv", "de"); POST
                            /api/language {"language": code} sets it. The
                            upload page follows it too.
    GET /api/screen-sleep   {seconds}: screen sleep after that long without
                            a press, 0 = never; POST /api/screen-sleep
                            {"seconds": n} sets it (0..MAX_SCREEN_SLEEP_S)
                            and restarts the countdown
    GET /api/max-volume     {active, speaker, headphones, bluetooth, inUse}:
                            the loudest both players go through the
                            speaker, headphones on the jack and Bluetooth,
                            in percent; active: which of speaker and
                            headphones the case uses (it doesn't tell);
                            inUse: the one that applies now (bluetooth
                            while the sound goes there). POST
                            /api/max-volume with any of active, speaker,
                            headphones, bluetooth sets those
                            (MIN_MAX_VOLUME..100; active: "speaker" or
                            "headphones"), also for what plays now
    GET /api/parent-pin     {set, wait}: whether a parent PIN is set, and
                            seconds until the next try is allowed (0: now)
    POST /api/parent-pin/check {"pin": "1234"} -> {ok, wait}; 400: not
                            four digits, or no PIN set yet (see
                            parent_pin.py)
    POST /api/parent-pin    {"pin": new, "current": old} -> {ok, wait}: sets
                            the PIN; "current" only once one is set (a
                            wrong one: ok false, counted as a wrong try)
    GET /api/wifi           {enabled, state, network, connectingTo, saved,
                            nearby} for Parent mode -> Wi-Fi (see wifi.py):
                            state: connected | connecting | disconnected |
                            hotspot | off | unavailable; network: the connected one's
                            name; saved: [{id, name, current, connecting,
                            inRange, bars, secure, neverConnected, error}]
                            (error: wrong_password | not_found | timeout |
                            failed | null, from the last try); nearby:
                            [{ssid, bars, secure, enterprise}], not saved;
                            adding: {ssid, state: waiting | connecting |
                            connected | failed, error, hotspot: {ssid,
                            password, joined} | null} | null
    POST /api/wifi/enabled  {"on": bool}: Wi-Fi on/off, kept across restarts
    POST /api/wifi/scan     204: looks again; {"type": "wifi"} follows
    POST /api/wifi/connect  {"id": uuid} (saved) | {"ssid": name} (an open
                            one nearby) -> 202; 409 while Wi-Fi is off.
                            {"type": "wifi"} as it starts and ends
    DELETE /api/wifi/networks/<id>   forget a saved network -> 204; 404
    POST /api/wifi/add      {"ssid": name} (one nearby that needs a
                            password) -> 204: the upload site's /wifi page
                            takes its password (see upload.py); 404 not
                            nearby; 409 {"error": "off"}. DELETE: stop
                            waiting for it (the screen closed)
    POST /api/wifi/hotspot  {"on": bool} -> 204: Helma's own Wi-Fi while
                            adding, for a phone without a shared network
                            (see wifi.py, "Hotspot"; /api/upload's links
                            then point at it); 409 {"error": not_adding |
                            off | failed}
    GET /api/bluetooth      {enabled, available, scanning, audio, devices,
                            nearby} for Parent mode -> Bluetooth (see
                            bluetooth.py): available: an adapter and BlueZ
                            answer; audio: speaker | bluetooth, where the
                            sound goes; devices (paired, connected first,
                            then the last used) and nearby (found by the
                            latest search, plays sound, strongest first):
                            [{id, name, kind: headphones | speaker,
                            connected, busy: pairing | connecting |
                            disconnecting | null, error: not_found |
                            pairing_mode | paired_elsewhere | not_audio |
                            failed | null}]; ids are new each start
    POST /api/bluetooth/enabled {"on": bool} -> 204: on/off, kept
    POST /api/bluetooth/scan {"on": bool} -> 204: search for SCAN_S (on,
                            the default) or stop; 409 {"error": off |
                            unavailable}
    POST /api/bluetooth/connect {"id"} -> 202: pairs if needed, connects
                            (disconnecting another), and the sound follows
                            once it streams; 404; 409 {"error": "off"}
    POST /api/bluetooth/disconnect {"id"} -> 202; 404
    DELETE /api/bluetooth/devices/<id>   forget a paired one -> 204; 404
    GET /api/spotify        {enabled, available, playing}: what Spotify has
                            loaded on Helma; POST /api/spotify/save
                            {"kind", "series"?, "title"?} puts it on a shelf
                            (see spotify_shelf.py)
    GET /api/device         storage, memory, temperature, power, Wi-Fi,
                            address, uptime, version (see device.py)
    GET /api/health         {version, ui}: the running release and whether
                            a UI is connected; the updater asks after it
                            switched releases (system/update/gpi-update)
    GET /api/update         {state, version, available, progress, step,
                            error, notice} for Parent mode -> Software update
                            (see update.py)
    POST /api/update/check  202: looks for a newer release; 409 while an
                            install runs. {"type": "update"} follows
    POST /api/update/install 202: downloads the release found and installs
                            it (the service and the UI restart); 409
                            {"error": "not_available"} without one
    POST /api/update/cancel 204: stops a download; nothing once the
                            install has started
    POST /api/update/seen   204: the notice was shown
    GET /api/learn/progress {progress}: the learning games' progress, a
                            JSON string only the UI reads, null before the
                            first save; POST /api/learn/progress
                            {"progress": string} keeps it (400 over
                            MAX_LEARN_PROGRESS bytes)
    POST /api/learn/say     {"clips": [name], "language"?: code} -> {} once
                            the clips have played one after the other, or
                            a newer call cut them; pauses playback first.
                            []: only stops. language: the one the games
                            speak ("sv"), which the child may have changed
                            on the Learn screen; without it the stored
                            language. 400 for a name that isn't a-z, 0-9,
                            _ or a language that isn't two letters; a clip
                            without a file is skipped (see speech.py);
                            while Helma is locked nothing is said
    GET /api/timer          {state, mode, left, minutes, lastMode}: the
                            listening timer (see listen_timer.py). state:
                            off | running | done (the alarm went off, the
                            UI shows "Time's up") | locked; mode: alarm |
                            lock, the running one's or the last; left:
                            seconds while running, else null; minutes,
                            lastMode: what was picked last
    POST /api/timer         {"minutes": 1..MAX_MINUTES, "mode"} starts one
                            (replacing one that runs, ending a lock) ->
                            GET's answer
    DELETE /api/timer       no timer and no lock -> GET's answer
    POST /api/timer/dismiss "Time's up" was seen: done -> off
WebSocket /api/ws (JSON messages)
    service -> UI  {"type": "state", itemId, trackIndex, trackCount,
                    trackTitle, position, duration, playing}   on change;
                    a Spotify item adds "starting": asked to play and
                    not heard yet (playing is then already true)
                   {"type": "button", "action": "left"|"right"|"up"|"down"|
                    "a"|"b"|"x"|"y"|"select"|"start"|"home", "pressed": bool}
                   {"type": "library"}   the library changed: GET it again
                   {"type": "screen", "on": bool}   on connect and on change;
                    off: draw black (the first press after it only wakes and
                    isn't sent as a button)
                   {"type": "spotify"}   GET /api/spotify again
                   {"type": "playFailed", "itemId", "reason": "offline"|
                    "unavailable"|"not_loaded"}   a Spotify item didn't
                    start: no Wi-Fi (not tried), no Spotify session, or
                    Spotify didn't load it
                   {"type": "bluetooth"}   GET /api/bluetooth again
                   {"type": "update"}   GET /api/update again
                   {"type": "wifi"}   Wi-Fi changed (a connect started or
                    ended, on/off, a scan finished): GET /api/wifi again
                   {"type": "status", "wifi": "connected"|"searching"|
                    "disconnected"|"off", "bars": 0-4, "clock": bool,
                    "audio": "speaker"|"bluetooth"}
                    on connect and on change; clock: the time is right
                    (synced this boot); audio: where the sound goes
                   {"type": "timer", state, mode, left}   on connect and
                    on change, as GET /api/timer (the UI counts down)
    UI -> service  {"type": "play", "itemId": "..."} (at its resume point;
                    with "track": index, from that track's start) |
                   {"type": "toggle"} |
                   {"type": "next"} | {"type": "prev"} |
                   {"type": "seek", "by": seconds}      (negative: back)
"""

import asyncio
import json
import logging
import os
import re
from pathlib import Path

from aiohttp import WSCloseCode, WSMsgType, web

from . import device
from .bluetooth import Bluetooth
from .parent_pin import ParentPin, Wait
from .players import Players
from .status import Status
from .screen import Screen
from .speech import Speech, valid_clip, valid_language
from .spotify_shelf import SpotifyShelf, add_routes as add_spotify_routes
from .library import item_cover_url, series_list
from .listen_timer import MAX_MINUTES, MODES, ListenTimer
from .store import CASE_OUTPUTS, DEFAULTS, LANGUAGES, VOLUME_OUTPUTS, Store, current_language, volume_cap, volume_output
from . import timezone
from .telemetry import TELEMETRY, trace_requests
from .update import Updates
from .upload import Uploads, info
from .wifi import HOTSPOT_IP, Wifi

log = logging.getLogger(__name__)

PLAYER = web.AppKey("player", Players)
PARENT_PIN = web.AppKey("parent_pin", ParentPin)
STORE = web.AppKey("store", Store)
LOOK_FILE = web.AppKey("look_file", Path | None)
COVERS = web.AppKey("covers", Path)
SOCKETS = web.AppKey("sockets", set)
SCREEN = web.AppKey("screen", Screen)
STATUS = web.AppKey("status", Status)
UPLOADS = web.AppKey("uploads", Uploads)
WIFI = web.AppKey("wifi", Wifi)
BLUETOOTH = web.AppKey("bluetooth", Bluetooth)
LIBRARY = web.AppKey("library", Path)
SPEECH = web.AppKey("speech", Speech)
TIMER = web.AppKey("timer", ListenTimer)
UPDATES = web.AppKey("updates", Updates)

_SAFE_ID = re.compile(r"^[^/\\\x00]+$")


def make_app(
    player: Players,
    store: Store,
    cover_dir: Path,
    screen: Screen | None = None,
    status: Status | None = None,
    uploads: Uploads | None = None,
    library_dir: Path | None = None,
    look_file: Path | None = None,
    wifi: Wifi | None = None,
    spotify: SpotifyShelf | None = None,
    speech: Speech | None = None,
    timer: ListenTimer | None = None,
    bluetooth: Bluetooth | None = None,
    updates: Updates | None = None,
) -> web.Application:
    """library_dir: for series' own covers (none without it). look_file:
    kept in step with the theme setting (see write_look_file)."""
    app = web.Application(middlewares=[trace_requests])
    app[LOOK_FILE] = look_file
    if look_file is not None:
        write_look_file(look_file, _current_theme(store))
    app[LIBRARY] = library_dir or Path("/nonexistent")
    if uploads is not None:
        app[UPLOADS] = uploads
        app.router.add_get("/api/upload", _upload_info)
        app.router.add_post("/api/upload/reset", _upload_reset)
        app.router.add_post("/api/upload/open", _upload_open)
    if wifi is not None:
        app[WIFI] = wifi
        app.router.add_get("/api/wifi", _wifi)
        app.router.add_post("/api/wifi/enabled", _wifi_enabled)
        app.router.add_post("/api/wifi/scan", _wifi_scan)
        app.router.add_post("/api/wifi/connect", _wifi_connect)
        app.router.add_delete("/api/wifi/networks/{id}", _wifi_forget)
        app.router.add_post("/api/wifi/add", _wifi_start_adding)
        app.router.add_delete("/api/wifi/add", _wifi_stop_adding)
        app.router.add_post("/api/wifi/hotspot", _wifi_hotspot)
    if bluetooth is not None:
        app[BLUETOOTH] = bluetooth
        app.router.add_get("/api/bluetooth", _bluetooth)
        app.router.add_post("/api/bluetooth/enabled", _bluetooth_enabled)
        app.router.add_post("/api/bluetooth/scan", _bluetooth_scan)
        app.router.add_post("/api/bluetooth/connect", _bluetooth_connect)
        app.router.add_post("/api/bluetooth/disconnect", _bluetooth_disconnect)
        app.router.add_delete("/api/bluetooth/devices/{id}", _bluetooth_forget)
    if updates is not None:
        app[UPDATES] = updates
        app.router.add_get("/api/update", _update)
        app.router.add_post("/api/update/check", _update_check)
        app.router.add_post("/api/update/install", _update_install)
        app.router.add_post("/api/update/cancel", _update_cancel)
        app.router.add_post("/api/update/seen", _update_seen)
    if screen is not None:
        app[SCREEN] = screen
    if status is not None:
        app[STATUS] = status
    app[PLAYER] = player
    app[STORE] = store
    app[PARENT_PIN] = ParentPin(store)
    app[COVERS] = cover_dir
    app[SOCKETS] = set()
    app.router.add_get("/api/library", _library)
    app.router.add_get("/api/theme", _theme)
    app.router.add_post("/api/theme", _set_theme)
    app.router.add_get("/api/language", _language)
    app.router.add_post("/api/language", _set_language)
    app.router.add_get("/api/screen-sleep", _screen_sleep)
    app.router.add_post("/api/screen-sleep", _set_screen_sleep)
    app.router.add_get("/api/max-volume", _max_volume)
    app.router.add_post("/api/max-volume", _set_max_volume)
    app.router.add_get("/api/parent-pin", _parent_pin)
    app.router.add_post("/api/parent-pin", _set_parent_pin)
    app.router.add_post("/api/parent-pin/check", _check_parent_pin)
    app.router.add_get("/api/setup", _setup)
    app.router.add_post("/api/setup", _set_setup)
    app.router.add_get("/api/timezone", _timezone)
    app.router.add_post("/api/timezone", _set_timezone)
    app.router.add_get("/api/device", _device)
    app.router.add_get("/api/health", _health)
    app.router.add_get("/api/learn/progress", _learn_progress)
    app.router.add_post("/api/learn/progress", _set_learn_progress)
    if speech is not None:
        app[SPEECH] = speech
        app.router.add_post("/api/learn/say", _learn_say)
        app.on_shutdown.append(lambda app: speech.stop())
    if timer is not None:
        app[TIMER] = timer
        app.router.add_get("/api/timer", _timer)
        app.router.add_post("/api/timer", _start_timer)
        app.router.add_delete("/api/timer", _cancel_timer)
        app.router.add_post("/api/timer/dismiss", _dismiss_timer)
    add_spotify_routes(app, spotify)
    app.router.add_get("/api/items/{id}/tracks", _tracks)
    app.router.add_get("/api/series", _series)
    app.router.add_get("/covers/series/{id}.jpg", _series_cover)
    app.router.add_get("/covers/{id}.jpg", _cover)
    app.router.add_get("/api/ws", _ws)
    app.on_shutdown.append(_close_sockets)
    return app


MAX_LEARN_PROGRESS = 200_000  # bytes


async def _learn_progress(request: web.Request) -> web.Response:
    return web.json_response({"progress": request.app[STORE].setting("learn_progress") or None})


async def _set_learn_progress(request: web.Request) -> web.Response:
    body = await request.json()
    progress = body.get("progress") if isinstance(body, dict) else None
    if not isinstance(progress, str) or not progress:
        raise web.HTTPBadRequest(text="progress must be a string")
    if len(progress.encode()) > MAX_LEARN_PROGRESS:
        raise web.HTTPBadRequest(text=f"progress is at most {MAX_LEARN_PROGRESS} bytes")
    request.app[STORE].set_setting("learn_progress", progress)
    return web.json_response({"progress": progress})


async def _learn_say(request: web.Request) -> web.Response:
    body = await request.json()
    clips = body.get("clips") if isinstance(body, dict) else None
    if not isinstance(clips, list) or not all(valid_clip(name) for name in clips):
        raise web.HTTPBadRequest(text="clips must be a list of names (a-z, 0-9, _)")
    language = body.get("language", request.app[STORE].setting("language"))
    if not valid_language(language):
        raise web.HTTPBadRequest(text="language must be two letters")
    timer = request.app.get(TIMER)
    if timer is not None and timer.state == "locked":
        return web.json_response({})
    await request.app[SPEECH].say(clips, language, before=request.app[PLAYER].pause)
    return web.json_response({})


async def _timer(request: web.Request) -> web.Response:
    return web.json_response(request.app[TIMER].info())


async def _start_timer(request: web.Request) -> web.Response:
    body = await request.json()
    minutes = body.get("minutes") if isinstance(body, dict) else None
    mode = body.get("mode") if isinstance(body, dict) else None
    if isinstance(minutes, bool) or not isinstance(minutes, int) or not 1 <= minutes <= MAX_MINUTES:
        raise web.HTTPBadRequest(text=f"minutes must be a whole number from 1 to {MAX_MINUTES}")
    if mode not in MODES:
        raise web.HTTPBadRequest(text=f"mode must be one of {', '.join(MODES)}")
    timer = request.app[TIMER]
    timer.remember(minutes, mode)
    timer.start(minutes * 60, mode)
    return web.json_response(timer.info())


async def _cancel_timer(request: web.Request) -> web.Response:
    timer = request.app[TIMER]
    timer.cancel()
    return web.json_response(timer.info())


async def _dismiss_timer(request: web.Request) -> web.Response:
    timer = request.app[TIMER]
    timer.dismiss()
    return web.json_response(timer.info())


async def _close_sockets(app: web.Application):
    """Open WebSockets would otherwise hold up shutdown (the UI never closes
    its own); the UI reconnects to the next service."""
    for ws in list(app[SOCKETS]):
        await ws.close(code=WSCloseCode.GOING_AWAY, message=b"shutdown")


_sends: set[asyncio.Task] = set()


def broadcast(app: web.Application, message: dict):
    """Send to every connected UI without waiting for slow sockets."""
    data = json.dumps(message)
    for ws in list(app[SOCKETS]):
        if not ws.closed:
            task = asyncio.create_task(_send(ws, data))
            _sends.add(task)
            task.add_done_callback(_sends.discard)


async def _send(ws: web.WebSocketResponse, data: str):
    try:
        await ws.send_str(data)
    except ConnectionError:
        pass


async def _library(request: web.Request) -> web.Response:
    store = request.app[STORE]
    played = store.played_at()
    out = []
    for i in store.items():
        track, position = store.resume(i.id)
        tracks = store.tracks(i.id)
        out.append(
            {
                "id": i.id,
                "title": i.title,
                "kind": i.kind,
                "source": i.source,
                "series": i.series,
                "trackCount": i.track_count,
                "cover": item_cover_url(request.app[COVERS], i.id) if i.has_cover else None,
                "resumeTrack": track,
                "resumeTrackTitle": tracks[track].title if track < len(tracks) else "",
                "resumePosition": position,
                "lastPlayed": played.get(i.id),
            }
        )
    return web.json_response(out)


async def _tracks(request: web.Request) -> web.Response:
    tracks = request.app[STORE].tracks(request.match_info["id"])
    if not tracks:
        raise web.HTTPNotFound()
    return web.json_response([{"title": t.title, "duration": t.duration} for t in tracks])


async def _series(request: web.Request) -> web.Response:
    app = request.app
    return web.json_response(
        [{"name": s["name"], "kind": s["kind"], "cover": s["cover"]} for s in series_list(app[STORE], app[LIBRARY], app[COVERS])]
    )


async def _series_cover(request: web.Request) -> web.StreamResponse:
    name = request.match_info["id"]
    path = request.app[COVERS] / "series" / f"{name}.jpg"
    if not _SAFE_ID.match(name) or not path.is_file():
        raise web.HTTPNotFound()
    return web.FileResponse(path, headers={"Cache-Control": "no-cache"})


THEMES = ("pocket", "book", "cassette")


def _current_theme(store: Store) -> str:
    theme = store.setting("theme")
    return theme if theme in THEMES else THEMES[0]


def write_look_file(path: Path, theme: str):
    """`GPI_LOOK=<theme>`: read before the service runs, by the boot splash
    (initramfs, straight from the data partition) and by the UI's unit
    (EnvironmentFile), so both show the last look's splash. Replaced
    atomically and only when it changes."""
    text = f"GPI_LOOK={theme}\n"
    try:
        if path.read_text() == text:
            return
    except OSError:
        pass
    try:
        tmp = path.with_name(path.name + ".new")
        with open(tmp, "w") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except OSError as err:
        log.warning("look file %s: %s", path, err)


async def _theme(request: web.Request) -> web.Response:
    return web.json_response({"theme": _current_theme(request.app[STORE])})


async def _set_theme(request: web.Request) -> web.Response:
    body = await request.json()
    theme = body.get("theme") if isinstance(body, dict) else None
    if theme not in THEMES:
        raise web.HTTPBadRequest(text=f"theme must be one of {', '.join(THEMES)}")
    request.app[STORE].set_setting("theme", theme)
    if request.app[LOOK_FILE] is not None:
        write_look_file(request.app[LOOK_FILE], theme)
    return web.json_response({"theme": theme})


async def _language(request: web.Request) -> web.Response:
    return web.json_response({"language": current_language(request.app[STORE])})


async def _set_language(request: web.Request) -> web.Response:
    body = await request.json()
    language = body.get("language") if isinstance(body, dict) else None
    if language not in LANGUAGES:
        raise web.HTTPBadRequest(text=f"language must be one of {', '.join(LANGUAGES)}")
    request.app[STORE].set_setting("language", language)
    return web.json_response({"language": language})


MAX_SCREEN_SLEEP_S = 24 * 3600


def screen_sleep_s(store: Store) -> int:
    try:
        return max(0, int(float(store.setting("screen_sleep_s"))))
    except (ValueError, OverflowError):
        return int(DEFAULTS["screen_sleep_s"])


async def _screen_sleep(request: web.Request) -> web.Response:
    return web.json_response({"seconds": screen_sleep_s(request.app[STORE])})


async def _set_screen_sleep(request: web.Request) -> web.Response:
    body = await request.json()
    seconds = body.get("seconds") if isinstance(body, dict) else None
    if isinstance(seconds, bool) or not isinstance(seconds, int) or not 0 <= seconds <= MAX_SCREEN_SLEEP_S:
        raise web.HTTPBadRequest(text=f"seconds must be a whole number from 0 to {MAX_SCREEN_SLEEP_S}")
    request.app[STORE].set_setting("screen_sleep_s", str(seconds))
    if SCREEN in request.app:
        request.app[SCREEN].set_sleep_after(seconds)
    return web.json_response({"seconds": seconds})


MIN_MAX_VOLUME = 10  # lower can't be heard


def _volume_limits(store: Store) -> dict:
    active = store.setting("volume_output")
    return {
        "active": active if active in CASE_OUTPUTS else "speaker",
        **{o: volume_cap(store, o) for o in VOLUME_OUTPUTS},
        "inUse": volume_output(store),
    }


async def _max_volume(request: web.Request) -> web.Response:
    return web.json_response(_volume_limits(request.app[STORE]))


async def _set_max_volume(request: web.Request) -> web.Response:
    body = await request.json()
    if not isinstance(body, dict) or not body or not set(body) <= {"active", *VOLUME_OUTPUTS}:
        raise web.HTTPBadRequest(text="give active, speaker, headphones or bluetooth")
    if body.get("active", "speaker") not in CASE_OUTPUTS:
        raise web.HTTPBadRequest(text=f"active must be one of {', '.join(CASE_OUTPUTS)}")
    for output in VOLUME_OUTPUTS:
        percent = body.get(output, 100)
        if isinstance(percent, bool) or not isinstance(percent, int) or not MIN_MAX_VOLUME <= percent <= 100:
            raise web.HTTPBadRequest(text=f"{output} must be a whole number from {MIN_MAX_VOLUME} to 100")
    store = request.app[STORE]
    if "active" in body:
        store.set_setting("volume_output", body["active"])
    for output, key in VOLUME_OUTPUTS.items():
        if output in body:
            store.set_setting(key, str(body[output]))
    await request.app[PLAYER].apply_volume_cap()
    return web.json_response(_volume_limits(store))


async def _parent_pin(request: web.Request) -> web.Response:
    pin = request.app[PARENT_PIN]
    return web.json_response({"set": pin.is_set(), "wait": pin.wait_s()})


async def _pin_body(request: web.Request, *keys: str) -> list[str | None]:
    body = await request.json()
    if not isinstance(body, dict):
        raise web.HTTPBadRequest(text="expected an object")
    values = [body.get(k) for k in keys]
    if not all(v is None or isinstance(v, str) for v in values):
        raise web.HTTPBadRequest(text="pins are strings")
    return values


async def _check_parent_pin(request: web.Request) -> web.Response:
    [given] = await _pin_body(request, "pin")
    pin = request.app[PARENT_PIN]
    try:
        ok = await pin.check(given or "")
    except Wait as wait:
        return web.json_response({"ok": False, "wait": wait.seconds})
    except ValueError as err:
        raise web.HTTPBadRequest(text=str(err)) from None
    return web.json_response({"ok": ok, "wait": pin.wait_s()})


async def _set_parent_pin(request: web.Request) -> web.Response:
    new, current = await _pin_body(request, "pin", "current")
    pin = request.app[PARENT_PIN]
    try:
        ok = await pin.set(new or "", current)
    except Wait as wait:
        return web.json_response({"ok": False, "wait": wait.seconds})
    except ValueError as err:
        raise web.HTTPBadRequest(text=str(err)) from None
    return web.json_response({"ok": ok, "wait": pin.wait_s()})


def setup_done(store: Store, pin: ParentPin) -> bool:
    """Whether the first-start setup (language, look, PIN, Wi-Fi, time zone)
    is behind this device. One that never heard of it counts as set up once
    it has a PIN or something on its shelves: it was in use before."""
    flag = store.setting("setup_done")
    if flag in ("0", "1"):
        return flag == "1"
    return pin.is_set() or bool(store.items())


async def _setup(request: web.Request) -> web.Response:
    return web.json_response({"done": setup_done(request.app[STORE], request.app[PARENT_PIN])})


async def _set_setup(request: web.Request) -> web.Response:
    """done false: the setup began, and shows again until it was finished,
    also once a PIN is chosen on the way."""
    body = await request.json()
    done = body.get("done") if isinstance(body, dict) else None
    if not isinstance(done, bool):
        raise web.HTTPBadRequest(text="done must be true or false")
    request.app[STORE].set_setting("setup_done", "1" if done else "0")
    return web.json_response({"done": done})


async def _timezone(request: web.Request) -> web.Response:
    store = request.app[STORE]
    zone = timezone.stored(store)
    first = await timezone.guess(store)
    return web.json_response({"zone": zone, "guess": first, "zones": timezone.choices(zone or first)})


async def _set_timezone(request: web.Request) -> web.Response:
    body = await request.json()
    zone = body.get("zone") if isinstance(body, dict) else None
    if not timezone.valid(zone):
        raise web.HTTPBadRequest(text="zone must be an IANA time zone, e.g. Europe/Berlin")
    request.app[STORE].set_setting("timezone", zone)
    if STATUS in request.app:
        request.app[STATUS].wake()  # the clock follows at once
    return web.json_response({"zone": zone})


async def _bluetooth(request: web.Request) -> web.Response:
    return web.json_response(request.app[BLUETOOTH].state())


async def _flag(request: web.Request, default: bool | None = None) -> bool:
    body = await request.json() if request.can_read_body else {}
    on = body.get("on", default) if isinstance(body, dict) else None
    if not isinstance(on, bool):
        raise web.HTTPBadRequest(text="on must be true or false")
    return on


async def _device_id(request: web.Request) -> str:
    body = await request.json()
    device_id = body.get("id") if isinstance(body, dict) else None
    if not isinstance(device_id, str):
        raise web.HTTPBadRequest(text="id must be a string")
    return device_id


def _bluetooth_refused(why: str | None, status: int = 202) -> web.Response:
    if why == "unknown":
        raise web.HTTPNotFound()
    if why is not None:
        return web.json_response({"error": why}, status=409)
    return web.Response(status=status)


async def _bluetooth_enabled(request: web.Request) -> web.Response:
    await request.app[BLUETOOTH].set_enabled(await _flag(request))
    return web.Response(status=204)


async def _bluetooth_scan(request: web.Request) -> web.Response:
    return _bluetooth_refused(await request.app[BLUETOOTH].scan(await _flag(request, True)), 204)


async def _bluetooth_connect(request: web.Request) -> web.Response:
    return _bluetooth_refused(request.app[BLUETOOTH].connect(await _device_id(request)))


async def _bluetooth_disconnect(request: web.Request) -> web.Response:
    return _bluetooth_refused(request.app[BLUETOOTH].disconnect(await _device_id(request)))


async def _bluetooth_forget(request: web.Request) -> web.Response:
    return _bluetooth_refused(await request.app[BLUETOOTH].forget(request.match_info["id"]), 204)


async def _wifi(request: web.Request) -> web.Response:
    return web.json_response(await request.app[WIFI].state())


async def _wifi_enabled(request: web.Request) -> web.Response:
    body = await request.json()
    on = body.get("on") if isinstance(body, dict) else None
    if not isinstance(on, bool):
        raise web.HTTPBadRequest(text="on must be true or false")
    await request.app[WIFI].set_enabled(on)
    return web.json_response({"enabled": on})


_scans: set[asyncio.Task] = set()


async def _wifi_scan(request: web.Request) -> web.Response:
    task = asyncio.create_task(request.app[WIFI].scan())
    _scans.add(task)
    task.add_done_callback(_scans.discard)
    return web.Response(status=204)


async def _wifi_connect(request: web.Request) -> web.Response:
    body = await request.json()
    if not isinstance(body, dict):
        raise web.HTTPBadRequest(text="expected an object")
    network_id, ssid = body.get("id"), body.get("ssid")
    if not (isinstance(network_id, str) and network_id) and not (isinstance(ssid, str) and ssid):
        raise web.HTTPBadRequest(text="give id or ssid")
    started = request.app[WIFI].connect(network_id if isinstance(network_id, str) else None,
                                        ssid if isinstance(ssid, str) else None)
    if not started:
        return web.json_response({"error": "off"}, status=409)
    return web.Response(status=202)


async def _wifi_forget(request: web.Request) -> web.Response:
    why = await request.app[WIFI].forget(request.match_info["id"])
    if why is None:
        return web.Response(status=204)
    if why == "unknown":
        raise web.HTTPNotFound()
    return web.json_response({"error": why}, status=500)


async def _wifi_start_adding(request: web.Request) -> web.Response:
    body = await request.json()
    ssid = body.get("ssid") if isinstance(body, dict) else None
    if not isinstance(ssid, str) or not ssid:
        raise web.HTTPBadRequest(text="give ssid")
    why = await request.app[WIFI].start_adding(ssid)
    if why is None:
        return web.Response(status=204)
    if why == "unknown":
        raise web.HTTPNotFound()
    return web.json_response({"error": why}, status=409)


async def _wifi_stop_adding(request: web.Request) -> web.Response:
    await request.app[WIFI].stop_adding()
    return web.Response(status=204)


async def _wifi_hotspot(request: web.Request) -> web.Response:
    body = await request.json()
    on = body.get("on") if isinstance(body, dict) else None
    if not isinstance(on, bool):
        raise web.HTTPBadRequest(text="on must be true or false")
    why = await request.app[WIFI].set_hotspot(on)
    if why is None:
        return web.Response(status=204)
    return web.json_response({"error": why}, status=409)


async def _device(request: web.Request) -> web.Response:
    return web.json_response(await device.info(request.app[LIBRARY]))


async def _health(request: web.Request) -> web.Response:
    return web.json_response({"version": os.environ.get("GPI_RELEASE") or None, "ui": bool(request.app[SOCKETS])})


async def _update(request: web.Request) -> web.Response:
    return web.json_response(request.app[UPDATES].state())


async def _update_check(request: web.Request) -> web.Response:
    updates = request.app[UPDATES]
    if not updates.check():
        return web.json_response({"error": "busy"}, status=409)
    return web.json_response(updates.state(), status=202)


async def _update_install(request: web.Request) -> web.Response:
    updates = request.app[UPDATES]
    if not updates.install():
        return web.json_response({"error": "not_available"}, status=409)
    return web.json_response(updates.state(), status=202)


async def _update_cancel(request: web.Request) -> web.Response:
    await request.app[UPDATES].cancel()
    return web.Response(status=204)


async def _update_seen(request: web.Request) -> web.Response:
    request.app[UPDATES].seen()
    return web.Response(status=204)


def _site_info(request: web.Request) -> dict:
    """The upload site's links: through the hotspot while it's on."""
    wifi = request.app.get(WIFI)
    if wifi is not None and wifi.hotspot_on():
        return info(request.app[UPLOADS], ip=HOTSPOT_IP, hotspot=True)
    return info(request.app[UPLOADS])


async def _upload_info(request: web.Request) -> web.Response:
    return web.json_response(_site_info(request))


async def _upload_open(request: web.Request) -> web.Response:
    body = await request.json()
    request.app[UPLOADS].set_screen(bool(body.get("open")))
    return web.json_response(_site_info(request))


async def _upload_reset(request: web.Request) -> web.Response:
    request.app[UPLOADS].reset()
    return web.json_response(_site_info(request))


async def _cover(request: web.Request) -> web.StreamResponse:
    item_id = request.match_info["id"]
    path = request.app[COVERS] / f"{item_id}.jpg"
    if not _SAFE_ID.match(item_id) or not path.is_file():
        raise web.HTTPNotFound()
    return web.FileResponse(path, headers={"Cache-Control": "max-age=3600"})


async def _ws(request: web.Request) -> web.WebSocketResponse:
    ws = web.WebSocketResponse(heartbeat=30)
    await ws.prepare(request)
    app = request.app
    app[SOCKETS].add(ws)
    player = app[PLAYER]
    try:
        await ws.send_json(player.state())
        if SCREEN in app:
            await ws.send_json(app[SCREEN].message())
        if STATUS in app:
            await ws.send_json(app[STATUS].message())
        if TIMER in app:
            await ws.send_json(app[TIMER].message())
        async for msg in ws:
            if msg.type != WSMsgType.TEXT:
                continue
            try:
                cmd = json.loads(msg.data)
                kind = str(cmd.get("type"))
                with TELEMETRY.span(f"ui {kind}", {"gpi.command": kind}, cmd.get("traceparent"), server=True):
                    await _command(player, cmd)
            except (ValueError, KeyError, TypeError, AttributeError) as err:
                log.warning("bad message %r: %s", msg.data[:200], err)
    finally:
        app[SOCKETS].discard(ws)
    return ws


async def _command(player: Players, cmd: dict):
    match cmd["type"]:
        case "play":
            track = cmd.get("track")
            await player.play(str(cmd["itemId"]), None if track is None else int(track))
        case "toggle":
            await player.toggle()
        case "next":
            await player.next()
        case "prev":
            await player.previous()
        case "seek":
            await player.seek_by(float(cmd["by"]))
        case other:
            log.warning("unknown command %r", other)
