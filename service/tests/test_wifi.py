import asyncio

from gpi_service.api import make_app
from gpi_service.player import Player
from gpi_service.store import Store
from gpi_service.upload import COOKIE, Uploads, make_upload_app
from gpi_service.wifi import Result, Wifi, failure, fields, valid_password

HOME = "11111111-1111-1111-1111-111111111111"
CABIN = "22222222-2222-2222-2222-222222222222"
NEW = "33333333-3333-3333-3333-333333333333"
HOT = "44444444-4444-4444-4444-444444444444"


class FakeNM:
    """nmcli as a dict of states; records every call."""

    def __init__(self):
        self.calls: list[tuple] = []
        self.radio = True
        self.state = 100
        self.active = HOME
        # uuid -> name, ssid, key_mgmt, timestamp
        self.profiles = {
            HOME: ["Home", "Home", "wpa-psk", "1795630259"],
            CABIN: ["Cabin: lake", "Cabin: lake", "wpa-psk", "0"],
        }
        self.air = [("*", "Home", 80, "WPA2"), (" ", "Home", 40, "WPA2"), (" ", "Café\\Free", 55, ""),
                    (" ", "Neighbour", 30, "WPA2"), (" ", "", 70, "WPA2"), (" ", "Office", 66, "WPA2 802.1X"),
                    (" ", "Attic", 20, "WPA3"), (" ", "Old", 10, "WEP")]
        self.up_result: dict[str, Result] = {}
        self.delay = 0.0
        self.stdin: list[str] = []

    async def __call__(self, *args, stdin=None):
        self.calls.append(args)
        a = list(args)
        if a[:2] == ["radio", "wifi"]:
            self.radio = a[2] == "on"
            return Result(0, "", "")
        if "device" in a and "show" in a:
            return Result(0, f"GENERAL.STATE:{self.state} (x)\nGENERAL.CON-UUID:{self.active or ''}\n", "")
        if a[-2:] == ["connection", "show"]:
            esc = lambda v: v.replace("\\", "\\\\").replace(":", "\\:")
            lines = [f"{esc(p[0])}:{u}:802-11-wireless:{p[3]}" for u, p in self.profiles.items()]
            lines.append("lo:x:loopback:1")
            return Result(0, "\n".join(lines) + "\n", "")
        if "connection" in a and "show" in a and "uuid" in a:
            p = self.profiles[a[-1]]
            return Result(0, f"802-11-wireless.ssid:{p[1]}\n" + (f"802-11-wireless-security.key-mgmt:{p[2]}\n" if p[2] else ""), "")
        if "wifi" in a and "list" in a:
            esc = lambda v: v.replace("\\", "\\\\").replace(":", "\\:")
            return Result(0, "".join(f"{u}:{esc(s)}:{sig}:{sec}\n" for u, s, sig, sec in self.air), "")
        if a[:2] == ["connection", "add"]:
            ssid, name = a[a.index("ssid") + 1], a[a.index("con-name") + 1]
            uuid = HOT if name == "gpi-hotspot" else NEW
            self.profiles[uuid] = [name, ssid, a[a.index("wifi-sec.key-mgmt") + 1], "0"]
            return Result(0, f"Connection '{name}' ({uuid}) successfully added.\n", "")
        if a[:2] == ["connection", "edit"]:
            self.stdin.append(stdin)
            return Result(0, "nmcli> " + stdin, "")
        if a[:3] == ["connection", "delete", "id"]:
            gone = [u for u, p in self.profiles.items() if p[0] == a[3]]
            for u in gone:
                del self.profiles[u]
                if self.active == u:
                    self.active = HOME
            return Result(0 if gone else 10, "", "" if gone else "Error: unknown connection")
        if "up" in a:
            await asyncio.sleep(self.delay)
            result = self.up_result.get(a[-1], Result(0, "", ""))
            if result.ok:
                self.active = HOT if a[-1] == "gpi-hotspot" else a[-1]
            return result
        if "connect" in a:
            return Result(0, "", "")
        if "delete" in a:
            del self.profiles[a[-1]]
            return Result(0, "", "")
        if "rescan" in a or "modify" in a:
            return Result(0, "", "")
        return Result(1, "", "unexpected")


def test_fields_and_failures():
    assert fields(r"Cabin\: lake:abc:802-11-wireless:0") == ["Cabin: lake", "abc", "802-11-wireless", "0"]
    assert fields(r"a\\b:c") == ["a\\b", "c"]
    assert failure("Error: Connection activation failed: Secrets were required, but not provided") == "wrong_password"
    assert failure("Error: Connection activation failed: The Wi-Fi network could not be found") == "not_found"
    assert failure("Error: Timeout expired (30 seconds)") == "timeout"
    assert failure("Error: something else") == "failed"


async def test_state_lists_saved_and_nearby(tmp_path):
    nm = FakeNM()
    wifi = Wifi(Store(tmp_path / "gpi.db"), lambda: None, nm)
    s = await wifi.state()
    assert s["enabled"] and s["state"] == "connected" and s["network"] == "Home"
    assert [n["name"] for n in s["saved"]] == ["Home", "Cabin: lake"]
    home, cabin = s["saved"]
    assert home["current"] and home["inRange"] and home["bars"] == 3 and home["secure"]
    assert not cabin["inRange"] and cabin["neverConnected"] and cabin["error"] is None
    # Not saved, named, strongest first; the enterprise one marked.
    assert [(n["ssid"], n["secure"], n["enterprise"]) for n in s["nearby"]] == [
        ("Office", True, True), ("Café\\Free", False, False), ("Neighbour", True, False), ("Attic", True, False),
        ("Old", True, True)]


async def test_connect_reports_and_remembers_failures(tmp_path):
    nm = FakeNM()
    told = []
    wifi = Wifi(Store(tmp_path / "gpi.db"), lambda: told.append(1), nm)
    nm.up_result[CABIN] = Result(4, "", "Error: Connection activation failed: Secrets were required, but not provided")
    nm.delay = 0.05
    assert wifi.connect(CABIN)
    await asyncio.sleep(0.01)
    s = await wifi.state()
    assert s["state"] == "connecting" and s["connectingTo"] == "Cabin: lake"
    await asyncio.sleep(0.1)
    s = await wifi.state()
    assert s["state"] == "connected" and s["saved"][1]["error"] == "wrong_password"
    assert len(told) == 2  # started, ended
    assert ("--wait", "30", "connection", "up", "uuid", CABIN) in nm.calls

    nm.up_result.pop(CABIN)
    wifi.connect(CABIN)
    await asyncio.sleep(0.1)
    assert (await wifi.state())["saved"][1]["error"] is None
    assert ("connection", "modify", "uuid", CABIN, "connection.autoconnect", "yes") in nm.calls

    wifi.connect(ssid="Café\\Free")
    await asyncio.sleep(0.1)
    assert ("--wait", "30", "device", "wifi", "connect", "Café\\Free", "ifname", "wlan0") in nm.calls


async def test_off_is_kept_and_blocks_connects(tmp_path):
    nm = FakeNM()
    store = Store(tmp_path / "gpi.db")
    wifi = Wifi(store, lambda: None, nm)
    await wifi.set_enabled(False)
    assert not nm.radio and store.setting("wifi_enabled") == "0"
    assert (await wifi.state())["state"] == "off"
    assert not wifi.connect(HOME)
    nm.radio = True  # NetworkManager starts with Wi-Fi on after a reboot
    await Wifi(store, lambda: None, nm).apply_setting()
    assert not nm.radio


async def test_apply_setting_waits_for_networkmanager(tmp_path):
    store = Store(tmp_path / "gpi.db")
    store.set_setting("wifi_enabled", "0")
    calls = []

    async def late(*args, stdin=None):
        calls.append(args)
        return Result(0 if len(calls) >= 3 else 8, "", "")

    await Wifi(store, lambda: None, late).apply_setting(every=0)
    assert len(calls) == 3


async def test_forget_also_the_last(tmp_path):
    nm = FakeNM()
    wifi = Wifi(Store(tmp_path / "gpi.db"), lambda: None, nm)
    assert await wifi.forget("nope") == "unknown"
    assert await wifi.forget(CABIN) is None
    assert CABIN not in nm.profiles
    assert await wifi.forget(HOME) is None
    assert not nm.profiles


async def test_api(tmp_path, aiohttp_client):
    nm = FakeNM()
    store = Store(tmp_path / "gpi.db")
    wifi = Wifi(store, lambda: None, nm)
    client = await aiohttp_client(make_app(Player(None, store, lambda m: None), store, tmp_path, wifi=wifi))
    body = await (await client.get("/api/wifi")).json()
    assert body["network"] == "Home" and len(body["saved"]) == 2
    assert (await client.post("/api/wifi/enabled", json={"on": "no"})).status == 400
    assert (await client.post("/api/wifi/connect", json={})).status == 400
    assert (await client.post("/api/wifi/connect", json={"id": CABIN})).status == 202
    assert (await client.post("/api/wifi/scan")).status == 204
    assert (await client.delete("/api/wifi/networks/nope")).status == 404
    assert (await client.delete(f"/api/wifi/networks/{CABIN}")).status == 204
    assert (await client.post("/api/wifi/hotspot", json={"on": True})).status == 409  # not adding
    assert (await client.post("/api/wifi/enabled", json={"on": False})).status == 200
    assert (await client.post("/api/wifi/connect", json={"id": HOME})).status == 409
    await asyncio.sleep(0.05)


def test_valid_password():
    assert valid_password("12345678") and valid_password("a b\\c\"d'e#f") and valid_password("x" * 63)
    assert valid_password("xyz" * 21 + "q") is False  # 64 characters, not hex
    assert valid_password("0123456789abcdef" * 4)
    assert not valid_password("short") and not valid_password("x" * 65) and not valid_password("tab\there!")
    assert not valid_password("räksmörgås")
    assert not valid_password(" lead and trail ") and valid_password("in  the middle")


async def test_add_from_a_phone(tmp_path):
    nm = FakeNM()
    told = []
    store = Store(tmp_path / "gpi.db")
    wifi = Wifi(store, lambda: told.append(1), nm)
    assert wifi.add("password1") == "not_adding"
    assert await wifi.start_adding("Café\\Free") == "unknown"  # open: joins without
    assert await wifi.start_adding("Office") == "unknown"
    assert await wifi.start_adding("Old") == "unknown"
    assert await wifi.start_adding("Gone") == "unknown"
    assert await wifi.start_adding("Neighbour") is None
    assert (await wifi.state())["adding"] == {"ssid": "Neighbour", "state": "waiting", "error": None, "hotspot": None}
    assert wifi.add("short") == "bad_password"

    # A wrong password: the profile goes again, and the phone may try again.
    nm.up_result[NEW] = Result(4, "", "Error: Connection activation failed: Secrets were required, but not provided")
    nm.delay = 0.05
    assert wifi.add("wrong pass") is None
    assert wifi.add("again123") == "busy"
    await asyncio.sleep(0.01)
    s = await wifi.state()
    assert s["state"] == "connecting" and s["connectingTo"] == "Neighbour"
    await asyncio.sleep(0.1)
    assert wifi.adding() == {"ssid": "Neighbour", "state": "failed", "error": "wrong_password"}
    assert NEW not in nm.profiles

    nm.up_result.pop(NEW)
    assert wifi.add("right pass") is None
    await asyncio.sleep(0.1)
    assert wifi.adding()["state"] == "connected"
    assert nm.profiles[NEW][:3] == ["Neighbour", "Neighbour", "wpa-psk"]
    assert ("connection", "modify", "uuid", NEW, "connection.autoconnect", "yes") in nm.calls
    assert nm.stdin[-1] == "set 802-11-wireless-security.psk right pass\nsave\nquit\n"
    # Never on a command line.
    assert not any("pass" in arg for call in nm.calls for arg in call)
    await wifi.stop_adding()
    assert (await wifi.state())["adding"] is None

    # WPA3 only: SAE.
    assert await wifi.start_adding("Attic") is None
    await wifi.set_enabled(False)
    assert await wifi.start_adding("Attic") == "off"


async def test_add_through_the_sites(tmp_path, aiohttp_client):
    nm = FakeNM()
    store = Store(tmp_path / "gpi.db")
    wifi = Wifi(store, lambda: None, nm)

    async def rescan():
        pass

    uploads = Uploads(store, tmp_path / "library", tmp_path / "covers", rescan)
    gpi = await aiohttp_client(make_app(Player(None, store, lambda m: None), store, tmp_path, wifi=wifi))
    phone = await aiohttp_client(make_upload_app(uploads, wifi))

    # Closed until Helma shows a screen for it.
    resp = await phone.get("/wifi")
    assert resp.status == 200 and "Parent mode → Wi-Fi" in await resp.text()
    uploads.set_screen(True)

    assert (await gpi.post("/api/wifi/add", json={"ssid": "Nope"})).status == 404
    assert (await gpi.post("/api/wifi/add", json={})).status == 400
    assert (await phone.get("/api/network")).status == 401
    resp = await phone.get(f"/wifi?t={uploads.token()}", allow_redirects=False)
    assert resp.status == 302 and resp.headers["Location"] == "/wifi" and COOKIE in resp.cookies
    resp = await phone.get("/wifi")
    assert "Wi-Fi password" in await resp.text()

    assert (await phone.get("/api/network")).status == 404
    assert (await gpi.post("/api/wifi/add", json={"ssid": "Neighbour"})).status == 204
    assert await (await phone.get("/api/network")).json() == {"ssid": "Neighbour", "state": "waiting", "error": None}
    resp = await phone.post("/api/network", json={"password": "1234"})
    assert resp.status == 400 and (await resp.json())["code"] == "bad_password"
    resp = await phone.post("/api/network", json={"password": "right pass"})
    assert resp.status == 202 and (await resp.json())["state"] == "connecting"
    await asyncio.sleep(0.05)
    assert (await (await gpi.get("/api/wifi")).json())["adding"]["state"] == "connected"
    assert (await gpi.delete("/api/wifi/add")).status == 204
    resp = await phone.post("/api/network", json={"password": "right pass"})
    assert resp.status == 409 and (await resp.json())["code"] == "not_adding"


def _hotspot_wifi(tmp_path, nm, told=None):
    async def neigh():
        return nm.neigh

    nm.neigh = ""
    return Wifi(Store(tmp_path / "gpi.db"), (lambda: told.append(1)) if told is not None else (lambda: None),
                nm, neigh, lambda: "Helma-1A2B")


async def test_hotspot_while_adding(tmp_path):
    nm = FakeNM()
    wifi = _hotspot_wifi(tmp_path, nm)
    assert await wifi.set_hotspot(True) == "not_adding"
    await wifi.cleanup()
    assert ("connection", "delete", "id", "gpi-hotspot") in nm.calls

    assert await wifi.start_adding("Neighbour") is None
    assert await wifi.set_hotspot(True) is None
    add = next(c for c in nm.calls if c[:2] == ("connection", "add") and "gpi-hotspot" in c)
    assert add[2:4] == ("save", "no") and "ap" in add and "shared" in add
    assert add[add.index("wifi-sec.pmf") + 1] == "disable"  # no WPA3: iPhones failed
    assert nm.stdin[-1].endswith("\nsave temporary\nquit\n")  # never on disk
    password = nm.stdin[-1].split()[2]
    assert len(password) == 8 and password.isdigit()
    assert not any(password in arg for call in nm.calls for arg in call)
    s = await wifi.state()
    assert s["state"] == "hotspot" and s["network"] is None
    assert s["adding"]["hotspot"] == {"ssid": "Helma-1A2B", "password": password, "joined": False}
    nm.neigh = "10.42.0.57 lladdr 36:df:c5:00:00:01 REACHABLE\n10.42.0.99  FAILED\n"
    assert (await wifi.state())["adding"]["hotspot"]["joined"]

    # Leaving the screen ends it.
    await wifi.stop_adding()
    assert not wifi.hotspot_on() and HOT not in nm.profiles


async def test_password_through_the_hotspot(tmp_path, monkeypatch):
    monkeypatch.setattr("gpi_service.wifi.asyncio.sleep", _fast_sleep)
    nm = FakeNM()
    wifi = _hotspot_wifi(tmp_path, nm)
    await wifi.start_adding("Neighbour")
    await wifi.set_hotspot(True)

    # Wrong: the hotspot comes back for another try.
    nm.up_result[NEW] = Result(4, "", "Error: Connection activation failed: Secrets were required, but not provided")
    assert wifi.add("wrong pass") is None
    await wifi._add_task
    assert wifi.adding()["error"] == "wrong_password" and wifi.hotspot_on()
    downs = [i for i, c in enumerate(nm.calls) if c == ("connection", "delete", "id", "gpi-hotspot")]
    first_up = nm.calls.index(("--wait", "30", "connection", "up", "uuid", NEW))
    assert any(i < first_up for i in downs)  # off before joining

    nm.up_result.pop(NEW)
    wifi.add("right pass")
    await wifi._add_task
    assert wifi.adding()["state"] == "connected" and not wifi.hotspot_on()


async def test_hotspot_closes_by_itself(tmp_path, monkeypatch):
    monkeypatch.setattr("gpi_service.wifi.HOTSPOT_S", 0.05)
    nm = FakeNM()
    wifi = _hotspot_wifi(tmp_path, nm)
    await wifi.start_adding("Neighbour")
    await wifi.set_hotspot(True)
    await asyncio.sleep(0.1)
    assert not wifi.hotspot_on() and HOT not in nm.profiles
    assert wifi.adding()["state"] == "waiting"


async def test_upload_links_follow_the_hotspot(tmp_path, aiohttp_client):
    nm = FakeNM()
    store = Store(tmp_path / "gpi.db")
    wifi = Wifi(store, lambda: None, nm, lambda: _empty(), lambda: "Helma-1A2B")

    async def rescan():
        pass

    uploads = Uploads(store, tmp_path / "library", tmp_path / "covers", rescan)
    gpi = await aiohttp_client(make_app(Player(None, store, lambda m: None), store, tmp_path, uploads=uploads, wifi=wifi))
    assert (await gpi.post("/api/wifi/add", json={"ssid": "Neighbour"})).status == 204
    assert (await gpi.post("/api/wifi/hotspot", json={"on": True})).status == 204
    body = await (await gpi.get("/api/upload")).json()
    assert body["wifiUrl"].startswith("http://10.42.0.1:8080/wifi?t=")
    assert body["wifiAddress"] == "10.42.0.1:8080/wifi"
    assert (await gpi.post("/api/wifi/hotspot", json={"on": False})).status == 204
    assert not wifi.hotspot_on()


async def _empty():
    return ""


_real_sleep = asyncio.sleep


async def _fast_sleep(seconds):
    await _real_sleep(0)
