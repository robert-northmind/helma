"""Bluetooth for Settings -> Parent mode -> Bluetooth: headphones and
speakers the GPi plays to. On/off, searching, pairing and connecting,
disconnecting and forgetting, through BlueZ (bluez.py).

Only the GPi starts a pairing: it isn't discoverable, its agent (bluez.py)
refuses any pairing it didn't start, and it is pairable only while it pairs.
Paired devices are trusted, so headphones that come back on connect by
themselves. One device is connected at a time: connecting one disconnects
the other.

The sound follows the device: once BlueZ has an audio stream to it (an
A2DP MediaTransport1, set up by PulseAudio's Bluetooth module), `route("bluetooth", address)`
moves playback there (audio.py); when it ends, `route("speaker")` moves it
back. Both pause what plays first.

On/off is the `bluetooth_enabled` setting (off by default), applied again
when the service starts (BlueZ's AutoEnable is off, see
system/bluetooth/main.conf). The device connected last (`bluetooth_last`) is
tried once at start and when Bluetooth is switched on.

Device names say who a family is ("Mia's headphones") and object paths hold
the device's address, so neither goes into logs or telemetry: the UI and
the logs get a random id per device, new each start.
"""

import asyncio
import logging
import secrets
import time
from collections.abc import Awaitable, Callable
from typing import Any

from .bluez import BluezError, SystemBus, Unavailable
from .store import Store
from .telemetry import TELEMETRY

log = logging.getLogger(__name__)

ADAPTER = "org.bluez.Adapter1"
DEVICE = "org.bluez.Device1"
TRANSPORT = "org.bluez.MediaTransport1"
AUDIO_SINK = "0000110b-0000-1000-8000-00805f9b34fb"  # A2DP: plays sound

# The name headphones and phones nearby see (not the hostname, which may be
# a child's name).
NAME = "GPi"
# A search ends by itself after this long: it slows Wi-Fi and connecting.
SCAN_S = 30
MAX_NEARBY = 8
# At boot the bus and BlueZ come up after the service: how long to keep
# trying.
START_ATTEMPTS = 60
START_EVERY_S = 2.0
# How long until the UI hears about a change, so a search's flood of signal
# updates becomes a few messages.
NOTIFY_S = 0.3
# The adapter has just powered on: wait this long before connecting.
RECONNECT_AFTER_S = 1.0
# The sound couldn't move to a connected device: try again after this long.
ROUTE_RETRY_S = 5.0
# A device connected without an audio stream (PulseAudio restarted, or wasn't
# up yet when it connected): how long to wait before asking for one, and how
# often.
REVIVE_AFTER_S = 4.0
REVIVE_ATTEMPTS = 3
# The device connected last dropped out without being asked to (switched
# off, out of range, or PulseAudio restarted and took its stream along):
# one try to get it back after this long.
REDIAL_AFTER_S = 5.0
# ... at most once in this long per device: headphones a parent moved to a
# phone, or ones that keep dropping out, aren't pulled back again and again.
REDIAL_EVERY_S = 600.0
# How often to try moving the sound to a device again before giving up.
ROUTE_RETRIES = 3

# Audio/Video minor classes that play sound (Bluetooth Assigned Numbers):
# headset, hands-free, loudspeaker, headphones, portable, car, hi-fi, and a
# display with loudspeaker. 0: not said.
_AUDIO_MINORS = {0, 1, 2, 5, 6, 7, 8, 10, 15}
_HEADPHONE_MINORS = {1, 2, 6}


def _minor(props: dict) -> int | None:
    cls = props.get("Class")
    if not isinstance(cls, int) or (cls >> 8) & 0x1F != 4:  # major class Audio/Video
        return None
    return (cls >> 2) & 0x3F


def plays_sound(props: dict) -> bool:
    """Whether a device can play what the GPi sends: it says it takes A2DP,
    or its icon or class say audio (devices nearby often don't list their
    services until paired)."""
    if AUDIO_SINK in (u.lower() for u in props.get("UUIDs", [])):
        return True
    icon = props.get("Icon", "")
    if icon in ("audio-headphones", "audio-headset", "audio-card", "audio-speakers"):
        return True
    minor = _minor(props)
    return minor is not None and minor in _AUDIO_MINORS


def kind(props: dict) -> str:
    """"headphones" or "speaker" (anything else that plays sound)."""
    if props.get("Icon") in ("audio-headphones", "audio-headset"):
        return "headphones"
    return "headphones" if _minor(props) in _HEADPHONE_MINORS else "speaker"


def name(props: dict) -> str | None:
    """What the device calls itself; None when it hasn't said (BlueZ then
    makes its alias from the address)."""
    alias, address = props.get("Alias"), props.get("Address", "")
    if alias and alias != address.replace(":", "-"):
        return alias
    return props.get("Name") or None


def reason(err: BluezError, pairing: bool) -> str:
    """Why pairing or connecting failed, for the UI: not_found (off or out
    of range), pairing_mode (it didn't take the pairing: not in pairing
    mode), paired_elsewhere (its pairing with the GPi is gone, e.g. it was
    reset), not_audio, failed."""
    text = f"{err.name} {err.text}".lower()
    if "key-missing" in text or (not pairing and "authentication" in text):
        return "paired_elsewhere"
    if "profile-unavailable" in text or "notsupported" in text:
        return "not_audio"
    if pairing and ("authentication" in text or "connectionattemptfailed" in text or "rejected" in text):
        return "pairing_mode"
    if "page-timeout" in text or "host is down" in text or "doesnotexist" in text or "connectionattemptfailed" in text:
        return "not_found"
    if "timeout" in text:
        return "pairing_mode" if pairing else "not_found"
    return "failed"


class Bluetooth:
    def __init__(
        self,
        store: Store,
        changed: Callable[[], None],
        route: Callable[..., Awaitable[None]],
        bus=None,
        clock: Callable[[], float] = time.monotonic,
    ):
        """changed(): what the Bluetooth screen shows changed: the UI is told
        to ask again. route(where, address=None): move the sound to
        "bluetooth" (the device at `address`) or back to "speaker"."""
        self._store = store
        self._changed = changed
        self._route = route
        self._bus = bus or SystemBus()
        self._clock = clock
        self._ready = False  # the bus is connected and BlueZ answered
        self._objects: dict[str, dict[str, dict[str, Any]]] = {}
        self._ids: dict[str, str] = {}  # path -> id
        self._paths: dict[str, str] = {}  # id -> path
        self._busy: dict[str, str] = {}  # path -> pairing | connecting | disconnecting
        self._errors: dict[str, str] = {}  # path -> why its last try failed
        self._seen: dict[str, float] = {}  # path -> when a search last heard it
        self._scan_started: float | None = None
        self._scanning = False
        self._scan_timer: asyncio.Task | None = None
        self._pairing: str | None = None  # the device this service pairs now
        self._audio: str | None = None  # the device the sound goes to
        self._ops = asyncio.Lock()  # one pairing/connect/forget at a time
        self._tasks: set[asyncio.Task] = set()
        self._notify_handle: asyncio.TimerHandle | None = None
        self._route_lock = asyncio.Lock()
        self._reviving = False
        self._redialed: dict[str, float] = {}  # path -> when last redialled
        self._retry: asyncio.Task | None = None
        self._retries = 0

    # Start

    async def start(self):
        """Connects to BlueZ (retrying while the system starts) and applies
        the setting. Without BlueZ the screen says Bluetooth isn't
        available."""
        for attempt in range(START_ATTEMPTS):
            try:
                await self._bus.start(self)
                break
            except Unavailable as err:
                if attempt == 0:
                    log.info("bluetooth: waiting for the system bus (%s)", err)
                await asyncio.sleep(START_EVERY_S)
        else:
            log.warning("bluetooth: no system bus; Bluetooth stays unavailable")
            return
        for attempt in range(START_ATTEMPTS):
            if self._bus.present and await self._load():
                break
            await asyncio.sleep(START_EVERY_S)
        else:
            log.warning("bluetooth: BlueZ isn't running; Bluetooth stays unavailable")

    async def _load(self) -> bool:
        """Reads BlueZ's objects and applies the setting; False when BlueZ or
        its adapter isn't there (yet)."""
        try:
            self._objects = await self._bus.objects()
        except (BluezError, Unavailable):
            return False
        if self._adapter is None:
            return False
        self._ready = True
        await self._setup_adapter()
        await self._follow_transports()
        self._notify()
        if self.enabled():
            self._spawn(self._reconnect_last())
        self._revive_soon()
        return True

    async def _setup_adapter(self):
        """Its name, never discoverable nor pairable from outside, and on or
        off as the setting says."""
        adapter = self._adapter
        props = self._objects[adapter][ADAPTER]
        for prop, value in (("Alias", NAME), ("Discoverable", False), ("Pairable", False)):
            if props.get(prop) != value:
                await self._set(adapter, ADAPTER, prop, value)
        if props.get("Powered") != self.enabled():
            await self._set(adapter, ADAPTER, "Powered", self.enabled())

    @property
    def _adapter(self) -> str | None:
        return next((p for p, ifaces in sorted(self._objects.items()) if ADAPTER in ifaces), None)

    # Settings

    def enabled(self) -> bool:
        return self._store.setting("bluetooth_enabled") == "1"

    async def set_enabled(self, on: bool):
        self._store.set_setting("bluetooth_enabled", "1" if on else "0")
        log.info("bluetooth: %s", "on" if on else "off")
        if not on:
            await self.scan(False)
        if self._adapter is not None:
            await self._set(self._adapter, ADAPTER, "Powered", on)
        if on:
            self._spawn(self._reconnect_last())
        else:
            # BlueZ ends the connections; the sound comes back for sure.
            await self._audio_to(None)
        self._notify()

    # State

    def _devices(self) -> list[tuple[str, dict]]:
        return [(p, i[DEVICE]) for p, i in self._objects.items() if DEVICE in i and p.startswith(self._adapter or "?")]

    def _id(self, path: str) -> str:
        if path not in self._ids:
            new = secrets.token_hex(4)
            self._ids[path], self._paths[new] = new, path
        return self._ids[path]

    def _entry(self, path: str, props: dict) -> dict:
        return {
            "id": self._id(path),
            "name": name(props),
            "kind": kind(props),
            "connected": bool(props.get("Connected")),
            "busy": self._busy.get(path),
            "error": self._errors.get(path),
        }

    def state(self) -> dict:
        """What the Bluetooth screen shows (GET /api/bluetooth)."""
        available = self._ready and self._adapter is not None and self._bus.present
        powered = available and bool(self._objects[self._adapter][ADAPTER].get("Powered"))
        last = self._store.setting("bluetooth_last")
        devices, nearby = [], []
        if powered:
            for path, props in self._devices():
                if props.get("Paired"):
                    devices.append((path, props))
                elif self._is_nearby(path, props):
                    nearby.append((path, props))
        devices.sort(key=lambda d: (not d[1].get("Connected"), d[0] != last, (name(d[1]) or "~").lower()))
        nearby.sort(key=lambda d: (d[0] not in self._busy, -int(d[1].get("RSSI", -127))))
        return {
            "enabled": self.enabled(),
            "available": available,
            "scanning": self._scanning and powered,
            "audio": self._store.audio_route,
            "devices": [self._entry(p, d) for p, d in devices],
            "nearby": [self._entry(p, d) for p, d in nearby[:MAX_NEARBY]],
        }

    def _is_nearby(self, path: str, props: dict) -> bool:
        """Heard in the latest search (or being paired), plays sound, and
        has a name to show."""
        if path in self._busy or path in self._errors:
            return True
        seen = self._seen.get(path)
        return (
            seen is not None
            and self._scan_started is not None
            and seen >= self._scan_started
            and plays_sound(props)
            and name(props) is not None
        )

    def connected_name(self) -> str | None:
        """The connected device's name, for Parent mode's row."""
        return next((name(d) for _, d in self._devices() if d.get("Connected") and d.get("Paired")), None)

    # Searching

    async def scan(self, on: bool = True) -> str | None:
        """Search for devices nearby for SCAN_S (again), or stop. None, or
        why not: "off", "unavailable"."""
        adapter = self._adapter
        if not on:
            if self._scan_timer is not None:
                self._scan_timer.cancel()
                self._scan_timer = None
            if self._scanning:
                self._scanning = False
                if adapter is not None:
                    await self._call(adapter, ADAPTER, "StopDiscovery", quiet=True)
                self._notify()
            return None
        if not self.enabled():
            return "off"
        if adapter is None or not self._ready:
            return "unavailable"
        if self._scan_timer is not None:
            self._scan_timer.cancel()
        self._scan_started = self._clock()
        self._seen.clear()
        if not self._scanning:
            # Classic Bluetooth only: headphones and speakers use it for
            # sound, and it leaves out the many BLE gadgets around.
            await self._call(adapter, ADAPTER, "SetDiscoveryFilter", {"Transport": "bredr"}, quiet=True)
            self._scanning = True  # before: devices come in at once
            if not await self._call(adapter, ADAPTER, "StartDiscovery", quiet=True):
                self._scanning = False
                self._notify()
                return "unavailable"
        self._scan_timer = asyncio.create_task(self._end_scan())
        self._notify()
        return None

    async def _end_scan(self):
        await asyncio.sleep(SCAN_S)
        self._scan_timer = None
        await self.scan(False)

    # Connecting

    def _path(self, device_id: str) -> str | None:
        path = self._paths.get(device_id)
        return path if path is not None and DEVICE in self._objects.get(path, {}) else None

    def connect(self, device_id: str) -> str | None:
        """Pairs (if needed) and connects; the UI hears how it goes. None,
        or why not: "off", "unknown"."""
        if not self.enabled():
            return "off"
        path = self._path(device_id)
        if path is None:
            return "unknown"
        self._errors.pop(path, None)
        self._busy[path] = "connecting"  # at once, before the lock
        self._notify()
        self._spawn(self._connect(path))
        return None

    async def _connect(self, path: str, quiet: bool = False):
        """quiet: a try of its own (the last device, at start), whose failure
        isn't shown."""
        pairing = False
        async with self._ops:
            try:
                await self.scan(False)  # a search slows connecting down
                for other, props in self._devices():
                    if other != path and props.get("Connected"):
                        if quiet:
                            return  # another device is in use: leave it be
                        await self._disconnect_one(other)
                props = self._objects.get(path, {}).get(DEVICE)
                if props is None:
                    return
                if not props.get("Paired"):
                    pairing = True
                    await self._pair(path)
                    pairing = False
                self._busy[path] = "connecting"
                self._notify()
                try:
                    await self._bus.call(path, DEVICE, "Connect")
                except BluezError as err:
                    if not err.name.endswith(("AlreadyConnected", "InProgress")):
                        raise
                self._store.set_setting("bluetooth_last", path)
                log.info("bluetooth: connected %s", self._id(path))
                self._count("ok")
            except BluezError as err:
                why = reason(err, pairing)
                log.info("bluetooth: %s %s failed: %s", "pairing" if pairing else "connecting", self._id(path), why)
                self._count(why)
                if not quiet:
                    self._errors[path] = why
            except (TimeoutError, Unavailable):
                why = "pairing_mode" if pairing else "not_found"
                log.info("bluetooth: %s %s: no answer", "pairing" if pairing else "connecting", self._id(path))
                self._count(why)
                if not quiet:
                    self._errors[path] = why
            finally:
                self._busy.pop(path, None)
                self._notify()

    async def _pair(self, path: str):
        """Pairs and trusts it; raises BluezError when that fails."""
        adapter = self._adapter
        self._busy[path] = "pairing"
        self._notify()
        self._pairing = path
        await self._call(adapter, ADAPTER, "Pairable", True, set_property=True)
        try:
            try:
                await self._bus.call(path, DEVICE, "Pair")
            except BluezError as err:
                if not err.name.endswith("AlreadyExists"):
                    raise
            # Before the agent stops saying yes: headphones often open their
            # audio connection themselves right after pairing.
            await self._set(path, DEVICE, "Trusted", True)
        finally:
            self._pairing = None
            await self._call(adapter, ADAPTER, "Pairable", False, set_property=True)
        log.info("bluetooth: paired %s", self._id(path))

    def may_pair(self, device: str) -> bool:
        """For the agent: only the pairing this service started, and the
        devices it paired (trusted ones don't ask)."""
        props = self._objects.get(device, {}).get(DEVICE, {})
        return device == self._pairing or bool(props.get("Paired") and props.get("Trusted"))

    def disconnect(self, device_id: str) -> str | None:
        """None, or why not: "unknown"."""
        path = self._path(device_id)
        if path is None:
            return "unknown"
        self._spawn(self._disconnect(path, by_parent=True))
        return None

    async def _disconnect(self, path: str, by_parent: bool = False):
        async with self._ops:
            if by_parent and self._store.setting("bluetooth_last") == path:
                # Not connected again at the next start. Here, after a
                # connect still going on has stored it.
                self._store.set_setting("bluetooth_last", "")
            await self._disconnect_one(path)
            self._notify()

    async def _disconnect_one(self, path: str):
        self._busy[path] = "disconnecting"
        self._notify()
        try:
            await self._call(path, DEVICE, "Disconnect", quiet=True)
            log.info("bluetooth: disconnected %s", self._id(path))
        finally:
            self._busy.pop(path, None)

    async def forget(self, device_id: str) -> str | None:
        """Unpairs it (disconnecting first). None, or why not: "unknown"."""
        path = self._path(device_id)
        if path is None or not self._objects[path][DEVICE].get("Paired"):
            return "unknown"
        if self._store.setting("bluetooth_last") == path:
            self._store.set_setting("bluetooth_last", "")
        async with self._ops:
            if self._objects.get(path, {}).get(DEVICE, {}).get("Connected"):
                await self._disconnect_one(path)
            self._errors.pop(path, None)
            await self._call(self._adapter, ADAPTER, "RemoveDevice", path, quiet=True)
            log.info("bluetooth: forgot %s", self._id(path))
        self._notify()
        return None

    async def _reconnect_last(self):
        """The device connected last, once (at start, or Bluetooth switched
        on), unless something is connected already. Headphones that come
        back on usually connect by themselves too."""
        path = self._store.setting("bluetooth_last")
        props = self._objects.get(path, {}).get(DEVICE)
        if not path or props is None or not props.get("Paired"):
            return
        if any(d.get("Connected") for _, d in self._devices()):
            return
        await asyncio.sleep(RECONNECT_AFTER_S)
        if self.enabled() and not self._ops.locked() and not any(d.get("Connected") for _, d in self._devices()):
            await self._connect(path, quiet=True)

    async def _redial(self, path: str):
        """Once, a while after the last device dropped out by itself. One
        that is off just doesn't answer; one that is back gets the sound
        (paused, like any device that connects)."""
        await asyncio.sleep(REDIAL_AFTER_S)
        props = self._objects.get(path, {}).get(DEVICE)
        if (
            props is None
            or props.get("Connected")
            or self._store.setting("bluetooth_last") != path
            or not self.enabled()
            or not self._objects.get(self._adapter or "", {}).get(ADAPTER, {}).get("Powered")
            or self._ops.locked()
            or any(d.get("Connected") for _, d in self._devices())
            or self._clock() - self._redialed.get(path, -REDIAL_EVERY_S) < REDIAL_EVERY_S
        ):
            return
        self._redialed[path] = self._clock()
        log.info("bluetooth: %s dropped out; trying it once", self._id(path))
        await self._connect(path, quiet=True)

    # BlueZ's signals (bluez.Listener)

    def bluez_added(self, path: str, interfaces: dict[str, dict[str, Any]]):
        for interface, props in interfaces.items():
            self._objects.setdefault(path, {})[interface] = dict(props)
        if DEVICE in interfaces and self._scanning:
            self._seen[path] = self._clock()
        if TRANSPORT in interfaces:
            self._spawn(self._follow_transports())
        if ADAPTER in interfaces and not self._ready:
            self._spawn(self._load())  # came up after the service
        self._notify()

    def bluez_removed(self, path: str, interfaces: list[str]):
        ifaces = self._objects.get(path)
        if ifaces is None:
            return
        for interface in interfaces:
            ifaces.pop(interface, None)
        if not ifaces:
            del self._objects[path]
            self._errors.pop(path, None)
            self._seen.pop(path, None)
        if TRANSPORT in interfaces:
            self._spawn(self._follow_transports())
            self._revive_soon()
        if ADAPTER in interfaces:
            self._spawn(self._audio_to(None))
        self._notify()

    def bluez_changed(self, path: str, interface: str, changed: dict[str, Any], invalidated: list[str]):
        props = self._objects.get(path, {}).get(interface)
        if props is None:
            return
        props.update(changed)
        for prop in invalidated:
            props.pop(prop, None)
        if interface == DEVICE:
            if self._scanning and "RSSI" in changed:
                self._seen[path] = self._clock()
            if changed.get("Connected") is False:
                self._spawn(self._follow_transports())
                if path not in self._busy and self._store.setting("bluetooth_last") == path:
                    self._spawn(self._redial(path))
            elif changed.get("Connected") is True:
                self._revive_soon()
        if interface == ADAPTER and "Discovering" in changed and not changed["Discovering"] and self._scanning:
            # Stopped by BlueZ (e.g. the adapter went off).
            self._scanning = False
        if interface == ADAPTER and changed.get("Powered") is False:
            self._spawn(self._audio_to(None))
        self._notify()

    def bluez_restarted(self, present: bool):
        log.info("bluetooth: BlueZ %s", "back" if present else "gone")
        self._ready = False
        self._scanning = False
        self._busy.clear()
        if present:
            self._spawn(self._load())
        else:
            self._objects = {}
            self._spawn(self._audio_to(None))
        self._notify()

    # Where the sound goes

    def _streaming_target(self) -> str | None:
        """The device with an audio stream (the newest one if several: one
        that connected by itself later wins), else None."""
        streaming = [
            props.get("Device")
            for ifaces in self._objects.values()
            if (props := ifaces.get(TRANSPORT)) is not None and DEVICE in self._objects.get(props.get("Device"), {})
        ]
        others = [d for d in streaming if d != self._audio]
        if others:
            return others[-1]
        return self._audio if self._audio in streaming else None

    async def _follow_transports(self):
        """The sound goes where _streaming_target says."""
        async with self._route_lock:
            await self._move(self._streaming_target())
        self._notify()

    async def _audio_to(self, device: str | None):
        async with self._route_lock:
            await self._move(device)
        self._notify()

    async def _move(self, device: str | None):
        """With _route_lock held."""
        if device is None:
            self._retries = 0  # a new device gets its own tries
        if device == self._audio:
            return
        previous = self._audio
        if device is None:
            log.info("bluetooth: sound to the speaker")
            self._audio = None
            await self._route("speaker")
            return
        address = self._objects.get(device, {}).get(DEVICE, {}).get("Address", "")
        log.info("bluetooth: sound to %s", self._id(device))
        if await self._route("bluetooth", address) == "bluetooth":
            self._audio = device
            self._retries = 0
            # Also one that connected by itself: the one to reconnect.
            self._store.set_setting("bluetooth_last", device)
        else:
            # No sink yet (PulseAudio slow to make it): again in a while,
            # a few times.
            self._audio = None
            if self._retries < ROUTE_RETRIES and (self._retry is None or self._retry.done()):
                self._retries += 1
                self._retry = asyncio.create_task(self._retry_route())
                self._tasks.add(self._retry)
                self._retry.add_done_callback(self._done)
            return
        # One device at a time.
        if previous is not None and self._objects.get(previous, {}).get(DEVICE, {}).get("Connected"):
            self._spawn(self._disconnect(previous))

    def _silent(self) -> list[str]:
        """Connected devices that play sound but have no audio stream."""
        streaming = {ifaces[TRANSPORT].get("Device") for ifaces in self._objects.values() if TRANSPORT in ifaces}
        return [
            path
            for path, props in self._devices()
            if props.get("Connected") and plays_sound(props) and path not in streaming and path not in self._busy
        ]

    def _revive_soon(self):
        if not self._reviving:
            self._reviving = True
            self._spawn(self._revive())

    async def _revive(self):
        """Asks BlueZ for the audio stream of a device that is connected
        without one: PulseAudio, which takes the stream, restarted (a
        deploy) or came up after the device connected (at boot)."""
        try:
            for _ in range(REVIVE_ATTEMPTS):
                await asyncio.sleep(REVIVE_AFTER_S)
                silent = self._silent()
                if not silent:
                    return
                for path in silent:
                    log.info("bluetooth: %s connected without sound; asking for it", self._id(path))
                    await self._call(path, DEVICE, "ConnectProfile", AUDIO_SINK, quiet=True)
        finally:
            self._reviving = False

    async def _retry_route(self):
        await asyncio.sleep(ROUTE_RETRY_S)
        self._retry = None  # so that this try may plan the next
        if self._audio is None:
            await self._follow_transports()

    # Helpers

    async def _set(self, path: str, interface: str, prop: str, value):
        try:
            await self._bus.set_property(path, interface, prop, value)
            self._objects.get(path, {}).get(interface, {})[prop] = value
        except (BluezError, Unavailable) as err:
            log.warning("bluetooth: setting %s failed (%s)", prop, getattr(err, "name", err))

    async def _call(self, path, interface, method, *args, quiet=False, set_property=False) -> bool:
        """A call whose failure is only logged; True when it worked."""
        try:
            if set_property:
                await self._bus.set_property(path, interface, method, *args)
            else:
                await self._bus.call(path, interface, method, *args)
            return True
        except (BluezError, Unavailable, TimeoutError) as err:
            (log.info if quiet else log.warning)("bluetooth: %s failed (%s)", method, getattr(err, "name", err))
            return False

    def _count(self, outcome: str):
        TELEMETRY.count(
            "gpi.bluetooth.connects",
            attributes={"outcome": outcome},
            unit="{connect}",
            description="Bluetooth pairings and connects, by outcome",
        )

    def _notify(self):
        """Tell the UI soon (a few changes at once become one message)."""
        if self._notify_handle is not None:
            return
        try:
            loop = asyncio.get_running_loop()
        except RuntimeError:
            return

        def send():
            self._notify_handle = None
            self._changed()

        self._notify_handle = loop.call_later(NOTIFY_S, send)

    def _spawn(self, coro):
        task = asyncio.create_task(coro)
        self._tasks.add(task)
        task.add_done_callback(self._done)

    def _done(self, task: asyncio.Task):
        self._tasks.discard(task)
        if not task.cancelled() and (err := task.exception()) is not None:
            # Only its type: its text can hold an object path (an address).
            log.error("bluetooth: %s failed: %s", task.get_coro().__name__, type(err).__name__)

    async def close(self):
        await self.scan(False)
        for task in list(self._tasks):
            task.cancel()
