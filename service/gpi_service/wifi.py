"""Wi-Fi for Settings -> Parent mode -> Wi-Fi, through NetworkManager's
`nmcli`: saved networks and the ones nearby, connect, forget, Wi-Fi on/off,
and adding a network whose password a phone sends (see "Adding" below),
also when the GPi is offline: then it opens its own Wi-Fi for the phone
(see "Hotspot").

Saved networks are NetworkManager's Wi-Fi profiles, kept on the data
partition (see scripts/setup_device.sh); the gpi user may change them
(system/polkit/50-gpi.rules). Wi-Fi on/off is the `wifi_enabled` setting,
applied again when the service starts (NetworkManager's own memory of it is
on the read-only root).

Network names (SSIDs) say where a family lives or who they are, so they stay
out of logs and telemetry: log lines name a profile by its UUID. Passwords
never go on a command line (other users can read those in /proc).

Every call copes with nmcli failing or missing (the Mac, or NetworkManager
still starting at boot).
"""

import asyncio
import logging
import os
import re
import secrets
from collections.abc import Awaitable, Callable
from dataclasses import dataclass
from pathlib import Path

from .status import bars
from .store import Store

log = logging.getLogger(__name__)

# How long a connect may take before it counts as failed.
CONNECT_TIMEOUT_S = 30
# Nearby networks shown besides the saved ones.
MAX_NEARBY = 8

# The profile of the hotspot for adding a network from a phone; never
# listed as a saved network, never written to disk.
HOTSPOT_NAME = "gpi-hotspot"
# NetworkManager's address for the GPi on its own ("shared") network.
HOTSPOT_IP = "10.42.0.1"
# The hotspot closes by itself after this long.
HOTSPOT_S = 10 * 60

# NetworkManager device states (NM_DEVICE_STATE_*).
_UNAVAILABLE = 20
_DISCONNECTED = 30
_CONNECTED = 100


@dataclass(frozen=True)
class Result:
    code: int
    out: str
    err: str

    @property
    def ok(self) -> bool:
        return self.code == 0


Runner = Callable[..., Awaitable[Result]]


async def run_ip_neigh() -> str:
    """`ip -4 neigh show dev wlan0`: who the GPi heard from lately."""
    try:
        proc = await asyncio.create_subprocess_exec(
            "ip", "-4", "neigh", "show", "dev", "wlan0",
            stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL,
        )  # fmt: skip
        out, _ = await proc.communicate()
    except OSError:
        return ""
    return out.decode(errors="replace")


def hotspot_name() -> str:
    """GPi-<last 4 hex digits of the Wi-Fi's MAC>: the same on every
    open, different from a neighbour's GPi."""
    try:
        mac = Path("/sys/class/net/wlan0/address").read_text().strip()
        return "GPi-" + mac.replace(":", "")[-4:].upper()
    except OSError:
        return "GPi"


async def run_nmcli(*args: str, stdin: str | None = None) -> Result:
    """`nmcli <args>` in the C locale (messages are matched in English)."""
    try:
        proc = await asyncio.create_subprocess_exec(
            "nmcli",
            *args,
            stdin=asyncio.subprocess.PIPE if stdin is not None else asyncio.subprocess.DEVNULL,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
            env={**os.environ, "LC_ALL": "C"},
        )
        out, err = await proc.communicate(stdin.encode() if stdin is not None else None)
    except OSError as e:
        return Result(127, "", str(e))
    return Result(proc.returncode or 0, out.decode(errors="replace"), err.decode(errors="replace"))


def fields(line: str) -> list[str]:
    """One line of `nmcli -t` output split at its colons; a colon or
    backslash inside a value comes escaped with a backslash."""
    out, cur, escaped = [], [], False
    for c in line:
        if escaped:
            cur.append(c)
            escaped = False
        elif c == "\\":
            escaped = True
        elif c == ":":
            out.append("".join(cur))
            cur = []
        else:
            cur.append(c)
    out.append("".join(cur))
    return out


def failure(err: str) -> str:
    """Why a connect failed, from nmcli's message: wrong_password,
    not_found (out of range, or a 5 GHz network the Pi can't see),
    timeout or failed."""
    text = err.lower()
    if "secrets were required" in text or "supplicant" in text or "802.1x" in text or "password" in text:
        return "wrong_password"
    if "could not be found" in text or "no network with ssid" in text or "not available because" in text:
        return "not_found"
    if "timeout" in text or "timed out" in text:
        return "timeout"
    return "failed"


@dataclass
class Saved:
    id: str  # the profile's UUID
    name: str
    ssid: str
    secure: bool
    never_connected: bool


def valid_password(password: str) -> bool:
    """A WPA password: 8-63 printable ASCII characters, or 64 hex digits.
    Not one that starts or ends with a space: nmcli's editor drops those
    spaces, and the stored password would be wrong."""
    if len(password) == 64:
        return all(c in "0123456789abcdefABCDEF" for c in password)
    return (
        8 <= len(password) <= 63
        and all(" " <= c <= "~" for c in password)
        and password == password.strip(" ")
    )


@dataclass
class Nearby:
    ssid: str
    signal: int  # 0-100
    secure: bool  # needs a password
    enterprise: bool  # can't be added (802.1X or WEP)
    in_use: bool
    key_mgmt: str = ""  # for adding it: wpa-psk or sae (WPA3 only)


class Wifi:
    def __init__(
        self,
        store: Store,
        changed: Callable[[], None],
        run: Runner = run_nmcli,
        neigh: Callable[[], Awaitable[str]] = run_ip_neigh,
        name: Callable[[], str] = hotspot_name,
    ):
        """changed(): something the Wi-Fi screen shows changed (a connect
        ended, Wi-Fi switched): the UI is told to ask again."""
        self._store = store
        self._changed = changed
        self._run = run
        self._neigh = neigh
        self._name = name
        self._hotspot: dict | None = None  # {ssid, password} while on
        self._hotspot_timer: asyncio.TimerHandle | None = None
        self._hotspot_task: asyncio.Task | None = None
        self._ssids: dict[str, tuple[str, bool]] = {}  # uuid -> (ssid, secure)
        self._errors: dict[str, str] = {}  # uuid -> why its last connect failed
        self._connecting: str | None = None  # uuid; "": a new network
        self._joining: str | None = None  # a new network's name, while joining
        self._adding: dict | None = None  # {ssid, key_mgmt, state, error}
        self._add_task: asyncio.Task | None = None
        self._connect_task: asyncio.Task | None = None
        self._lock = asyncio.Lock()

    def enabled(self) -> bool:
        return self._store.setting("wifi_enabled") != "0"

    async def apply_setting(self, attempts: int = 45, every: float = 2.0):
        """At start: Wi-Fi as the setting says. NetworkManager starts after
        the service at boot (and comes up with Wi-Fi on): retries for a
        while."""
        for _ in range(attempts):
            r = await self._run("radio", "wifi", "on" if self.enabled() else "off")
            if r.ok:
                return
            await asyncio.sleep(every)
        log.info("wifi: couldn't apply on/off at start (%d)", r.code)

    async def set_enabled(self, on: bool):
        self._store.set_setting("wifi_enabled", "1" if on else "0")
        r = await self._run("radio", "wifi", "on" if on else "off")
        if not r.ok:
            log.warning("wifi: radio %s failed (%d)", "on" if on else "off", r.code)
        log.info("wifi: %s", "on" if on else "off")
        self._changed()

    async def state(self) -> dict:
        """What the Wi-Fi screen shows (GET /api/wifi)."""
        device, saved, nearby = await asyncio.gather(self._device(), self._saved(), self._nearby())
        state, current = device
        if not self.enabled():
            state = "off"
        elif self._connecting is not None:
            state = "connecting"
        elif self._hotspot is not None:
            state = "hotspot"
        in_air = {}
        for n in nearby:
            if n.ssid not in in_air or n.signal > in_air[n.ssid].signal:
                in_air[n.ssid] = n
        saved_ssids = {s.ssid for s in saved}
        current_ssid = next((s.ssid for s in saved if s.id == current), None)

        def saved_entry(s: Saved) -> dict:
            air = in_air.get(s.ssid)
            return {
                "id": s.id,
                "name": s.name,
                "current": s.id == current and state == "connected",
                "connecting": s.id == self._connecting,
                "inRange": air is not None,
                "bars": bars_of(air.signal) if air else 0,
                "secure": s.secure,
                "neverConnected": s.never_connected,
                "error": self._errors.get(s.id),
            }

        def rank(s: dict):
            return (not s["current"], not s["connecting"], not s["inRange"], -s["bars"], s["name"].lower())

        others = sorted(
            (n for n in in_air.values() if n.ssid and n.ssid not in saved_ssids),
            key=lambda n: -n.signal,
        )[:MAX_NEARBY]
        return {
            "enabled": self.enabled(),
            "state": state,
            "network": current_ssid if state == "connected" else None,
            "connectingTo": next((s.name for s in saved if s.id == self._connecting), self._joining),
            "saved": sorted((saved_entry(s) for s in saved), key=rank),
            "nearby": [
                {"ssid": n.ssid, "bars": bars_of(n.signal), "secure": n.secure, "enterprise": n.enterprise}
                for n in others
            ],
            "adding": await self._adding_with_hotspot(),
        }

    async def _adding_with_hotspot(self) -> dict | None:
        """adding() plus, while the hotspot is on, {ssid, password,
        joined}: joined once a phone was heard on it."""
        adding = self.adding()
        if adding is not None:
            adding["hotspot"] = None
            if (h := self._hotspot) is not None:
                prefix = HOTSPOT_IP.rsplit(".", 1)[0] + "."
                joined = any(
                    line.startswith(prefix) and "lladdr" in line for line in (await self._neigh()).splitlines()
                )
                adding["hotspot"] = {"ssid": h["ssid"], "password": h["password"], "joined": joined}
        return adding

    async def scan(self):
        """Look for networks again (takes a few seconds), then tell the UI."""
        r = await self._run("device", "wifi", "rescan", "ifname", "wlan0")
        if not r.ok:
            log.info("wifi: rescan refused (%d)", r.code)  # e.g. scanned moments ago
        await asyncio.sleep(4)
        self._changed()

    def connect(self, network_id: str | None = None, ssid: str | None = None) -> bool:
        """Starts connecting to a saved network, or to an open one nearby
        by name; the UI hears when it ends. False while Wi-Fi is off."""
        if not self.enabled():
            return False
        if self._connect_task is not None and not self._connect_task.done():
            self._connect_task.cancel()
        self._connect_task = asyncio.create_task(self._connect(network_id, ssid))
        return True

    async def _connect(self, network_id: str | None, ssid: str | None):
        async with self._lock:
            target = network_id or "new"
            self._connecting = network_id or ""  # "": a new, open one
            self._joining = ssid if network_id is None else None
            self._changed()
            try:
                await self._hotspot_down()  # one radio: it can't do both
                if network_id is not None:
                    self._errors.pop(network_id, None)
                    r = await self._run("--wait", str(CONNECT_TIMEOUT_S), "connection", "up", "uuid", network_id)
                else:
                    r = await self._run(
                        "--wait", str(CONNECT_TIMEOUT_S), "device", "wifi", "connect", ssid or "", "ifname", "wlan0"
                    )
                if r.ok:
                    log.info("wifi: connected (%s)", target)
                    if network_id is not None:
                        # Joins by itself from now on.
                        await self._run("connection", "modify", "uuid", network_id, "connection.autoconnect", "yes")
                else:
                    reason = failure(r.err)
                    log.info("wifi: connect failed (%s): %s", target, reason)
                    if network_id is not None:
                        self._errors[network_id] = reason
            finally:
                self._connecting = None
                self._joining = None
                self._changed()

    # Adding a network: the GPi picks one nearby (start_adding), a phone
    # sends its password through the upload site (add). The profile is made
    # with the password given on nmcli's stdin, then joined; it stays only
    # when that worked, so a wrong password can simply be sent again.

    def adding(self) -> dict | None:
        """{ssid, state: waiting | connecting | connected | failed, error}
        while a network is being added, else None."""
        a = self._adding
        return None if a is None else {"ssid": a["ssid"], "state": a["state"], "error": a["error"]}

    async def start_adding(self, ssid: str) -> str | None:
        """Waits for the password of `ssid`, a network nearby that needs
        one. None, or why not: "off", "unknown" (not nearby, open, or not
        supported)."""
        if not self.enabled():
            return "off"
        near = next((n for n in await self._nearby() if n.ssid == ssid and n.secure and not n.enterprise), None)
        if near is None:
            return "unknown"
        self._adding = {"ssid": ssid, "key_mgmt": near.key_mgmt, "state": "waiting", "error": None}
        log.info("wifi: adding a network")
        self._changed()
        return None

    async def stop_adding(self):
        """The GPi left the screen: no more passwords, no hotspot. One
        already being tried still finishes."""
        if self._adding is not None:
            self._adding = None
            self._changed()
        await self.set_hotspot(False)

    def add(self, password: str) -> str | None:
        """Joins the network being added with `password`; the UI hears how
        it went. None, or why not: "not_adding", "busy", "bad_password"."""
        adding = self._adding
        if adding is None:
            return "not_adding"
        if adding["state"] == "connecting":
            return "busy"
        if not valid_password(password):
            return "bad_password"
        adding["state"], adding["error"] = "connecting", None
        self._add_task = asyncio.create_task(self._add(adding, password, self._hotspot is not None))
        return None

    async def _add(self, adding: dict, password: str, via_hotspot: bool):
        ssid = adding["ssid"]
        uuid = None
        joined = False
        if via_hotspot:
            # The phone gets its answer before the hotspot goes.
            await asyncio.sleep(1.5)
        async with self._lock:
            self._connecting, self._joining = "", ssid
            self._changed()
            try:
                await self._hotspot_down()
                r = await self._run(
                    "connection", "add", "type", "wifi", "con-name", ssid, "ifname", "wlan0", "ssid", ssid,
                    "autoconnect", "no", "wifi-sec.key-mgmt", adding["key_mgmt"],
                )  # fmt: skip
                m = re.search(r"\(([0-9a-fA-F-]{36})\)", r.out)
                if not r.ok or m is None:
                    log.warning("wifi: add failed (%d)", r.code)
                    adding["state"], adding["error"] = "failed", "failed"
                    return
                uuid = m[1]
                # Never logged: nmcli's editor repeats what it was given.
                r = await self._run(
                    "connection", "edit", "uuid", uuid,
                    stdin=f"set 802-11-wireless-security.psk {password}\nsave\nquit\n",
                )  # fmt: skip
                if not r.ok or "Error" in r.out:
                    log.warning("wifi: storing the password failed (%s)", uuid)
                    adding["state"], adding["error"] = "failed", "failed"
                    return
                r = await self._run("--wait", str(CONNECT_TIMEOUT_S), "connection", "up", "uuid", uuid)
                if r.ok:
                    await self._run("connection", "modify", "uuid", uuid, "connection.autoconnect", "yes")
                    joined = True
                    adding["state"] = "connected"
                    log.info("wifi: added and connected (%s)", uuid)
                else:
                    adding["state"], adding["error"] = "failed", failure(r.err)
                    log.info("wifi: adding %s failed: %s", uuid, adding["error"])
            finally:
                if uuid is not None and not joined:
                    await self._run("connection", "delete", "uuid", uuid)
                    self._ssids.pop(uuid, None)
                self._connecting = self._joining = None
                # Didn't work: the hotspot again, for another try.
                if via_hotspot and not joined and self._adding is adding:
                    await self._hotspot_up()
                self._changed()

    # Hotspot: while adding a network, the GPi can open its own Wi-Fi
    # (GPi-XXXX, WPA2, a new 8-digit password each time) so a phone reaches
    # the upload site without any other network: NetworkManager's "shared"
    # mode, the GPi at HOTSPOT_IP. The profile is never saved to disk, closes
    # after HOTSPOT_S, when adding stops, before any connect, and at start
    # (cleanup) after a crash. Then NetworkManager rejoins saved networks.

    def hotspot_on(self) -> bool:
        return self._hotspot is not None

    async def set_hotspot(self, on: bool) -> str | None:
        """None, or why not: "not_adding", "off" (Wi-Fi off), "failed"."""
        if on and self._adding is None:
            return "not_adding"
        if on and not self.enabled():
            return "off"
        async with self._lock:
            ok = await (self._hotspot_up() if on else self._hotspot_down())
        self._changed()
        return None if ok else "failed"

    async def cleanup(self):
        """At start: no hotspot left from before."""
        await self._run("connection", "delete", "id", HOTSPOT_NAME)

    async def _hotspot_up(self) -> bool:
        if self._hotspot is not None:
            return True
        await self._run("connection", "delete", "id", HOTSPOT_NAME)  # a stale one
        ssid, password = self._name(), f"{secrets.randbelow(10**8):08}"
        r = await self._run(
            "connection", "add", "save", "no", "type", "wifi", "ifname", "wlan0", "con-name", HOTSPOT_NAME,
            "autoconnect", "no", "ssid", ssid, "mode", "ap",
            # Channel 1: every phone sees it (12 and 13 aren't allowed everywhere).
            "802-11-wireless.band", "bg", "802-11-wireless.channel", "1",
            "ipv4.method", "shared", "ipv6.method", "disabled",
            "wifi-sec.key-mgmt", "wpa-psk", "wifi-sec.proto", "rsn",
            "wifi-sec.pairwise", "ccmp", "wifi-sec.group", "ccmp",
            # Plain WPA2: with PMF NetworkManager offers WPA3 (SAE) too, which
            # the Pi's Wi-Fi firmware gets wrong as an access point; iPhones
            # then fail to join.
            "wifi-sec.pmf", "disable",
        )  # fmt: skip
        if r.ok:
            r = await self._run(
                "connection", "edit", "id", HOTSPOT_NAME,
                stdin=f"set 802-11-wireless-security.psk {password}\nsave temporary\nquit\n",
            )  # fmt: skip
        if r.ok:
            r = await self._run("--wait", str(CONNECT_TIMEOUT_S), "connection", "up", "id", HOTSPOT_NAME)
        if not r.ok:
            log.warning("wifi: hotspot failed (%d): %s", r.code, r.err.strip()[:200])
            await self._run("connection", "delete", "id", HOTSPOT_NAME)
            return False
        self._hotspot = {"ssid": ssid, "password": password}
        self._hotspot_timer = asyncio.get_running_loop().call_later(HOTSPOT_S, self._hotspot_expired)
        log.info("wifi: hotspot on")
        return True

    def _hotspot_expired(self):
        self._hotspot_timer = None
        self._hotspot_task = asyncio.create_task(self.set_hotspot(False))

    async def _hotspot_down(self) -> bool:
        """The one way the hotspot ends."""
        if self._hotspot is None:
            return True
        if self._hotspot_timer is not None:
            self._hotspot_timer.cancel()
            self._hotspot_timer = None
        self._hotspot = None
        r = await self._run("connection", "delete", "id", HOTSPOT_NAME)
        log.info("wifi: hotspot off")
        return r.ok

    async def forget(self, network_id: str) -> str | None:
        """Deletes a saved network, also the last one (the hotspot adds one
        without any). None when done, else why not: "unknown", "failed"."""
        saved = await self._saved()
        if not any(s.id == network_id for s in saved):
            return "unknown"
        r = await self._run("connection", "delete", "uuid", network_id)
        if not r.ok:
            log.warning("wifi: forget failed (%d)", r.code)
            return "failed"
        self._errors.pop(network_id, None)
        self._ssids.pop(network_id, None)
        log.info("wifi: forgot %s", network_id)
        self._changed()
        return None

    async def _device(self) -> tuple[str, str | None]:
        """(connected | connecting | disconnected | unavailable, the active
        profile's UUID)."""
        r = await self._run("-t", "-f", "GENERAL.STATE,GENERAL.CON-UUID", "device", "show", "wlan0")
        if not r.ok:
            return "unavailable", None
        values = dict(line.split(":", 1) for line in r.out.splitlines() if ":" in line)
        try:
            state = int(values.get("GENERAL.STATE", "").split()[0])
        except (IndexError, ValueError):
            return "unavailable", None
        uuid = values.get("GENERAL.CON-UUID") or None
        if state == _CONNECTED:
            return "connected", uuid
        if state <= _UNAVAILABLE:
            return "unavailable", None
        if state == _DISCONNECTED:
            return "disconnected", None
        return "connecting", uuid

    async def _saved(self) -> list[Saved]:
        r = await self._run("-t", "-f", "NAME,UUID,TYPE,TIMESTAMP", "connection", "show")
        if not r.ok:
            return []
        out = []
        for line in r.out.splitlines():
            f = fields(line)
            if len(f) < 4 or f[2] != "802-11-wireless":
                continue
            name, uuid, _, timestamp = f[:4]
            if uuid not in self._ssids:
                self._ssids[uuid] = await self._ssid_of(uuid, name)
            ssid, secure = self._ssids[uuid]
            if name == HOTSPOT_NAME:
                continue
            out.append(Saved(uuid, name, ssid, secure, timestamp in ("", "0")))
        return out

    async def _ssid_of(self, uuid: str, name: str) -> tuple[str, bool]:
        r = await self._run(
            "-t", "-f", "802-11-wireless.ssid,802-11-wireless-security.key-mgmt", "connection", "show", "uuid", uuid
        )
        values = dict(line.split(":", 1) for line in r.out.splitlines() if ":" in line) if r.ok else {}
        key_mgmt = values.get("802-11-wireless-security.key-mgmt", "")
        return values.get("802-11-wireless.ssid", name), key_mgmt not in ("", "none")

    async def _nearby(self) -> list[Nearby]:
        r = await self._run("-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", "no")
        if not r.ok:
            return []
        out = []
        for line in r.out.splitlines():
            f = fields(line)
            if len(f) < 4 or not f[1]:
                continue  # hidden networks have no name
            security = f[3].strip()
            wpa = "WPA1" in security or "WPA2" in security
            try:
                signal = int(f[2])
            except ValueError:
                signal = 0
            out.append(
                Nearby(
                    ssid=f[1],
                    signal=signal,
                    # OWE ("enhanced open") joins without a password.
                    secure=wpa or "WPA3" in security or "WEP" in security,
                    enterprise="802.1X" in security or "WEP" in security,
                    in_use=f[0].strip() == "*",
                    key_mgmt="wpa-psk" if wpa else "sae",
                )
            )
        return out



def bars_of(signal: int) -> int:
    """NetworkManager's signal (0-100 %) as 1-4 bars, like the status bar
    (whose dBm it roughly matches: % ≈ 2 x (dBm + 100))."""
    return bars(signal / 2 - 100)
