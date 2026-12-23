"""Run the device service: python3 -m gpi_service --data <dir>."""

import argparse
import asyncio
import logging
import os
import signal
import time
from pathlib import Path

from aiohttp import web

from . import library, pad, switch, telemetry
from .audio import AudioRoute
from .bluetooth import Bluetooth
from .telemetry import TELEMETRY
from .api import broadcast, make_app, screen_sleep_s
from .listen_timer import ListenTimer, boot_id
from .players import Players
from .power_sounds import PowerSounds
from .screen import Screen
from .soloist import Soloist
from .soloist_setup import SoloistSetup, online
from .speech import CLIPS_DIR, Speech
from .spotify_shelf import SpotifyShelf, add_routes as add_spotify_routes
from .spotify_stall import StallWatch
from . import timezone
from .status import Status, clock_synced
from .store import Store, volume_cap
from .update import Updates
from .upload import Uploads, make_upload_app
from .wifi import Wifi

log = logging.getLogger("gpi_service")


async def serve(args):
    data = Path(args.data)
    covers = data / "cache" / "covers"
    store = Store(data / "gpi.db")

    app: web.Application | None = None

    def send(message: dict):
        if app is not None:
            broadcast(app, message)

    # Answer the UI at once with the library from the last scan; MPD starts
    # in parallel at boot and is connected in the background.
    soloist = Soloist(args.soloist) if args.soloist else None
    player = Players(None, store, send, soloist)
    def utc_offset() -> int | None:
        zone = timezone.stored(store)
        return timezone.offset_minutes(zone) if zone else None

    status = Status(send, utc_offset=utc_offset)
    player.online = lambda: status.wifi == "connected"
    player.on_play_failed = lambda item_id, reason: send({"type": "playFailed", "itemId": item_id, "reason": reason})

    def screen_send(message: dict):
        send(message)
        if message["on"]:
            status.wake()

    screen = Screen(screen_sleep_s(store), screen_send)

    async def rescan(always_tell: bool = True):
        """After changes from the upload page (which may change only a
        cover: the UI always reloads), and at start."""
        if player.mpd is None:
            return  # the scan at start comes next
        before = store.items()
        started = time.monotonic()
        with TELEMETRY.span("library.scan"):
            await library.scan(player.mpd, data / "library", covers, store)
        TELEMETRY.record("gpi.library.scan.duration", time.monotonic() - started, description="Library rescans")
        items = store.items()
        for kind in ("album", "audiobook"):
            count = sum(1 for item in items if item.kind == kind)
            TELEMETRY.gauge("gpi.library.items", count, {"kind": kind}, unit="{item}", description="Items on the shelves")
        if always_tell or store.items() != before:
            send({"type": "library"})
            await player.forget_missing()

    uploads = Uploads(store, data / "library", covers, rescan)

    def wifi_changed():
        send({"type": "wifi"})
        status.wake()  # the status bar follows at once

    wifi = Wifi(store, wifi_changed)

    def route_changed(route: str):
        status.set_audio(route)
        send({"type": "bluetooth"})

    audio = AudioRoute(store, player, route_changed)
    player.before_play = audio.ensure
    bluetooth = Bluetooth(store, lambda: send({"type": "bluetooth"}), audio.set)
    shelf = None
    soloist_setup = None
    if soloist is not None:
        soloist_setup = SoloistSetup(soloist, data)
        shelf = SpotifyShelf(player, uploads, rescan, lambda: send({"type": "spotify"}), setup=soloist_setup)
    speech = Speech(Path(args.learn_clips), volume=lambda: volume_cap(store), route=lambda: store.audio_route)
    timer = ListenTimer(store, player, speech, send)
    switch_level = switch.reader()
    power_sounds = PowerSounds(
        store,
        Speech(Path(args.learn_clips), volume=lambda: volume_cap(store), route=lambda: store.audio_route),
        lambda: switch.is_off(switch_level),
        boot_id(),
    )

    def installing(on: bool):
        # The screen stays on while an update installs.
        screen.set_sleep_after(0 if on else screen_sleep_s(store))

    updates = Updates(data, lambda: send({"type": "update"}), busy=installing)
    app = make_app(player, store, covers, screen, status, uploads, data / "library", data / "look.env", wifi, shelf, speech, timer, bluetooth, updates)
    runner = web.AppRunner(app, access_log=None)
    await runner.setup()
    await web.TCPSite(runner, "127.0.0.1", args.port).start()
    log.info("listening on 127.0.0.1:%d", args.port)
    upload_runner = None
    if args.upload_port:
        # The home network: only the upload page, behind its code.
        upload_app = make_upload_app(uploads, wifi)
        add_spotify_routes(upload_app, shelf, links=True)
        upload_runner = web.AppRunner(upload_app, access_log=None)
        await upload_runner.setup()
        await web.TCPSite(upload_runner, None, args.upload_port).start()
        log.info("upload page on port %d", args.upload_port)

    timer.resume()
    updates.start()

    async def start_playback():
        player.mpd = await _connect_mpd(args.mpd_host, args.mpd_port)
        await rescan(always_tell=False)
        await player.start()
        await player.watch()

    tasks = [
        asyncio.create_task(start_playback()),
        asyncio.create_task(status.run(lambda: screen.on)),
        asyncio.create_task(switch.watch(switch_level)),
    ]
    if soloist is not None:
        tasks.append(asyncio.create_task(soloist.run()))
        tasks.append(asyncio.create_task(soloist_setup.watch()))
        tasks.append(asyncio.create_task(StallWatch(player.spotify, dbm=status.dbm, restart=soloist_setup.restart, online=online).run()))
    async def start_wifi():
        await wifi.cleanup()
        await wifi.apply_setting()

    wifi_start = asyncio.create_task(start_wifi())

    async def start_bluetooth():
        await audio.settle_early()
        await bluetooth.start()
        await audio.settle()

    bluetooth_start = asyncio.create_task(start_bluetooth())
    # Not in `tasks`, which run until the service stops: this one ends once
    # telemetry is on (or at once when it's off). After the API is up:
    # loading the SDK takes a while on the Pi.
    telemetry_start = asyncio.create_task(telemetry.start_when_clock_set("gpi-service", clock_synced))
    start_sound = asyncio.create_task(power_sounds.on())
    if args.pad:

        def on_button(action: str, pressed: bool):
            if screen.button(action, pressed):
                send({"type": "button", "action": action, "pressed": pressed})

        tasks.append(asyncio.create_task(pad.run(on_button)))

    stop = asyncio.Event()
    loop = asyncio.get_running_loop()
    for sig in (signal.SIGTERM, signal.SIGINT):
        loop.add_signal_handler(sig, stop.set)
    done, _ = await asyncio.wait([asyncio.create_task(stop.wait()), *tasks], return_when=asyncio.FIRST_COMPLETED)
    for task in done:
        if task.exception():
            log.error("task failed", exc_info=task.exception())

    for task in (*tasks, telemetry_start, wifi_start, bluetooth_start, start_sound):
        task.cancel()
    off_sound = asyncio.create_task(power_sounds.off())  # while the rest stops
    screen.close()
    await bluetooth.close()
    await updates.close()
    await timer.close()
    await player.stop()
    await runner.cleanup()
    if upload_runner is not None:
        await upload_runner.cleanup()
    if player.mpd is not None:
        player.mpd.disconnect()
    await off_sound
    store.close()
    await asyncio.to_thread(TELEMETRY.shutdown)


async def _connect_mpd(host: str, port: int, attempts: int = 30):
    """At boot MPD may still be starting: retry for up to `attempts` seconds."""
    from mpd.asyncio import MPDClient  # after the API is up: faster first answer

    for attempt in range(1, attempts + 1):
        mpd = MPDClient()
        try:
            await mpd.connect(host, port)
            return mpd
        except OSError as err:
            if attempt == attempts:
                raise
            log.info("waiting for MPD (%s)", err)
            await asyncio.sleep(1)
    raise AssertionError("unreachable")


def main():
    # Library folders made from the upload page stay writable for the gpi
    # group (the admin account copies music over SSH, see setup_device.sh).
    os.umask(0o002)
    parser = argparse.ArgumentParser(prog="gpi_service")
    parser.add_argument("--data", default="/var/lib/gpi", help="data dir: library/, gpi.db, cache/")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--mpd-host", default="localhost")
    parser.add_argument("--mpd-port", type=int, default=6600)
    parser.add_argument(
        "--soloist",
        default="ws://127.0.0.1:8766",
        help="Spotify Soloist's WebSocket API, for Spotify items; '': no Spotify",
    )
    parser.add_argument("--learn-clips", default=CLIPS_DIR, help="the learning games' spoken clips: <language>/<name>.wav")
    parser.add_argument("--no-pad", dest="pad", action="store_false", help="don't read the gamepad")
    parser.add_argument("--upload-port", type=int, default=8080, help="upload page on the home network; 0: off")
    parser.add_argument("-v", "--verbose", action="store_true")
    args = parser.parse_args()
    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="%(levelname)s %(name)s: %(message)s",
    )
    asyncio.run(serve(args))


if __name__ == "__main__":
    main()
