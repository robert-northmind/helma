"""Run the device service: python3 -m gpi_service --data <dir>."""

import argparse
import asyncio
import logging
import signal
from pathlib import Path

from aiohttp import web
from mpd.asyncio import MPDClient

from . import library, pad
from .api import broadcast, make_app
from .player import Player
from .store import Store

log = logging.getLogger("gpi_service")


async def serve(args):
    data = Path(args.data)
    covers = data / "cache" / "covers"
    store = Store(data / "gpi.db")
    mpd = MPDClient()
    await mpd.connect(args.mpd_host, args.mpd_port)

    app: web.Application | None = None

    def send(message: dict):
        if app is not None:
            broadcast(app, message)

    player = Player(mpd, store, send)
    app = make_app(player, store, covers)
    await library.scan(mpd, data / "library", covers, store)
    await player.start()

    runner = web.AppRunner(app, access_log=None)
    await runner.setup()
    await web.TCPSite(runner, "127.0.0.1", args.port).start()
    log.info("listening on 127.0.0.1:%d", args.port)

    tasks = [asyncio.create_task(player.watch())]
    if args.pad:
        tasks.append(asyncio.create_task(pad.run(lambda a, down: send({"type": "button", "action": a, "pressed": down}))))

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
    await player.stop()
    await runner.cleanup()
    mpd.disconnect()
    store.close()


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
