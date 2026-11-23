"""Run the device service: python3 -m gpi_service --data <dir>."""

import argparse
import asyncio
import logging
import signal
from pathlib import Path

from aiohttp import web

from . import library, pad
from .api import broadcast, make_app
from .player import Player
from .screen import Screen
from .status import Status
from .store import Store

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
    player = Player(None, store, send)
    status = Status(send)

    def screen_send(message: dict):
        send(message)
        if message["on"]:
            status.wake()

    screen = Screen(float(store.setting("screen_sleep_s")), screen_send)
    app = make_app(player, store, covers, screen, status)
    runner = web.AppRunner(app, access_log=None)
    await runner.setup()
    await web.TCPSite(runner, "127.0.0.1", args.port).start()
    log.info("listening on 127.0.0.1:%d", args.port)

    async def start_playback():
        player.mpd = await _connect_mpd(args.mpd_host, args.mpd_port)
        before = store.items()
        await library.scan(player.mpd, data / "library", covers, store)
        if store.items() != before:
            send({"type": "library"})
        await player.start()
        await player.watch()

    tasks = [
        asyncio.create_task(start_playback()),
        asyncio.create_task(status.run(lambda: screen.on)),
    ]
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

    for task in tasks:
        task.cancel()
    screen.close()
    await player.stop()
    await runner.cleanup()
    if player.mpd is not None:
        player.mpd.disconnect()
    store.close()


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
    parser = argparse.ArgumentParser(prog="gpi_service")
    parser.add_argument("--data", default="/var/lib/gpi", help="data dir: library/, gpi.db, cache/")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--mpd-host", default="localhost")
    parser.add_argument("--mpd-port", type=int, default=6600)
    parser.add_argument("--no-pad", dest="pad", action="store_false", help="don't read the gamepad")
    parser.add_argument("-v", "--verbose", action="store_true")
    args = parser.parse_args()
    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="%(levelname)s %(name)s: %(message)s",
    )
    asyncio.run(serve(args))


if __name__ == "__main__":
    main()
