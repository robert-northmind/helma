"""Parent PIN: four digits that keep Parent mode (Manage library, Wi-Fi,
Bluetooth, software update) away from the kids.

There is no default: the first time Parent mode opens, the UI asks for a
new PIN. It is stored salted and hashed (`parent_pin` setting), never in
logs or telemetry. After FREE_TRIES wrong PINs in a row each further try
waits, 30 s and then twice as long each time (at most MAX_WAIT_S). The
count of wrong tries is kept in the store, so switching the GPi off and on
doesn't skip the wait (the wait starts again from the boot).

Forgotten PIN, over SSH (as the service's user, from its directory):

    cd /opt/gpi/current/service
    sudo -u gpi python3 -m gpi_service.parent_pin --data /var/lib/gpi reset

The next time Parent mode opens, it asks for a new PIN.
"""

import argparse
import asyncio
import hashlib
import hmac
import logging
import re
import secrets
import time
from collections.abc import Callable
from pathlib import Path

from .store import Store

log = logging.getLogger(__name__)

PIN = re.compile(r"^[0-9]{4}$")
FREE_TRIES = 3
FIRST_WAIT_S = 30
MAX_WAIT_S = 15 * 60
# Four digits are 10,000 PINs, so the hash only keeps the PIN from being
# read straight off the card; the waits are what stop guessing. Kept cheap
# for the Pi (about 0.1 s).
_ITERATIONS = 20_000


def hash_pin(pin: str, salt: bytes | None = None) -> str:
    salt = salt or secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac("sha256", pin.encode(), salt, _ITERATIONS)
    return f"pbkdf2-sha256${_ITERATIONS}${salt.hex()}${digest.hex()}"


def matches(stored: str, pin: str) -> bool:
    try:
        scheme, iterations, salt, digest = stored.split("$")
        if scheme != "pbkdf2-sha256":
            return False
        got = hashlib.pbkdf2_hmac("sha256", pin.encode(), bytes.fromhex(salt), int(iterations))
    except ValueError:
        return False
    return hmac.compare_digest(got.hex(), digest)


def wait_after(fails: int) -> int:
    """Seconds to wait before the next try after `fails` wrong ones in a row."""
    if fails < FREE_TRIES:
        return 0
    return min(FIRST_WAIT_S * 2 ** (fails - FREE_TRIES), MAX_WAIT_S)


class Wait(Exception):
    """Too many wrong tries: the next one is allowed in `seconds`."""

    def __init__(self, seconds: int):
        super().__init__(f"wait {seconds} s")
        self.seconds = seconds


class ParentPin:
    def __init__(self, store: Store, clock: Callable[[], float] = time.monotonic):
        self._store = store
        self._clock = clock
        self._until = clock() + wait_after(self._fails())

    def is_set(self) -> bool:
        return bool(self._store.setting("parent_pin"))

    def wait_s(self) -> int:
        """Seconds until the next try is allowed; 0: now."""
        if self._fails() < FREE_TRIES:
            return 0  # also right after a reset over SSH
        return max(0, int(-(-(self._until - self._clock()) // 1)))

    async def check(self, pin: str) -> bool:
        """Whether `pin` is the PIN. Raises Wait while tries must wait, and
        ValueError for something that isn't four digits or when no PIN is
        set."""
        if not PIN.match(pin):
            raise ValueError("pin must be four digits")
        stored = self._store.setting("parent_pin")
        if not stored:
            raise ValueError("no pin set")
        if wait := self.wait_s():
            raise Wait(wait)
        if await asyncio.to_thread(matches, stored, pin):
            if self._fails():
                self._store.set_setting("parent_pin_fails", "0")
            return True
        fails = self._fails() + 1
        self._store.set_setting("parent_pin_fails", str(fails))
        self._until = self._clock() + wait_after(fails)
        log.info("parent pin: wrong (%d in a row)", fails)
        return False

    async def set(self, pin: str, current: str | None = None) -> bool:
        """Sets a new PIN. Once one is set, `current` must match it (a
        wrong one counts as a wrong try; False). Raises like check()."""
        if not PIN.match(pin):
            raise ValueError("pin must be four digits")
        if self.is_set() and not await self.check(current or ""):
            return False
        stored = await asyncio.to_thread(hash_pin, pin)
        self._store.set_setting("parent_pin", stored)
        self._store.set_setting("parent_pin_fails", "0")
        log.info("parent pin: set")
        return True

    def _fails(self) -> int:
        try:
            return max(0, int(self._store.setting("parent_pin_fails")))
        except ValueError:
            return 0


def reset(store: Store):
    """Forgets the PIN and the wrong tries: Parent mode asks for a new one."""
    store.set_setting("parent_pin", "")
    store.set_setting("parent_pin_fails", "0")


def main():
    parser = argparse.ArgumentParser(prog="gpi_service.parent_pin", description="Parent PIN")
    parser.add_argument("--data", default="/var/lib/gpi", help="the service's data dir (gpi.db)")
    parser.add_argument("command", choices=["reset"], help="reset: forget the PIN")
    args = parser.parse_args()
    db = Path(args.data) / "gpi.db"
    if not db.exists():
        parser.error(f"{db} not found")
    store = Store(db)
    reset(store)
    store.close()
    print("Parent PIN reset. Parent mode asks for a new one the next time it opens.")


if __name__ == "__main__":
    main()
