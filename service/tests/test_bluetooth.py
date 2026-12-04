import asyncio

import pytest

from gpi_service import bluetooth as bt
from gpi_service.api import make_app
from gpi_service.bluetooth import ADAPTER, DEVICE, TRANSPORT, Bluetooth, kind, name, plays_sound, reason
from gpi_service.bluez import BluezError, Unavailable
from gpi_service.player import Player
from gpi_service.store import Store

from .fake_mpd import FakeMPD

HCI = "/org/bluez/hci0"
HEADPHONES_CLASS = 0x240418  # Audio/Video, headphones
SPEAKER_CLASS = 0x240414  # Audio/Video, loudspeaker
PHONE_CLASS = 0x5A020C


def dev_path(n: int) -> str:
    return f"{HCI}/dev_00_11_22_33_44_{n:02X}"


def device(n: int, name="Dev", cls=HEADPHONES_CLASS, paired=False, connected=False, rssi=None) -> dict:
    address = f"00:11:22:33:44:{n:02X}"
    props = {
        "Address": address,
        "Alias": name or address.replace(":", "-"),
        "Class": cls,
        "Paired": paired,
        "Trusted": paired,
        "Connected": connected,
        "UUIDs": [],
    }
    if name:
        props["Name"] = name
    if rssi is not None:
        props["RSSI"] = rssi
    return props


class FakeBus:
    """Just enough of BlueZ on the bus: an adapter, devices, pairing and
    connecting (which brings up an audio stream), and its signals."""

    def __init__(self, devices: dict[str, dict] | None = None, powered=False):
        self.present = True
        self.fail_start = 0  # start() raises Unavailable this many times
        self.listener = None
        self.tree = {
            HCI: {ADAPTER: {"Powered": powered, "Alias": "host", "Discoverable": False, "Pairable": False, "Discovering": False}}
        }
        for path, props in (devices or {}).items():
            self.tree[path] = {DEVICE: props}
        self.calls: list[tuple] = []
        self.errors: dict[tuple[str, str], BluezError] = {}  # (path, method) -> raised once
        self.nearby: dict[str, dict] = {}  # found by StartDiscovery
        self.pair_asked: list[bool] = []  # may_pair() during each Pair
        self.stream = True  # Connect brings up an audio stream

    async def start(self, listener):
        if self.fail_start:
            self.fail_start -= 1
            raise Unavailable("no bus")
        self.listener = listener

    async def objects(self):
        return {p: {i: dict(v) for i, v in ifaces.items()} for p, ifaces in self.tree.items()}

    def _change(self, path, interface, **changed):
        self.tree[path][interface].update(changed)
        self.listener.bluez_changed(path, interface, changed, [])

    def _add(self, path, interfaces):
        self.tree[path] = interfaces
        self.listener.bluez_added(path, {i: dict(v) for i, v in interfaces.items()})

    def _remove(self, path):
        interfaces = list(self.tree.pop(path, {}))
        self.listener.bluez_removed(path, interfaces)

    async def set_property(self, path, interface, prop, value):
        self.calls.append(("set", path, prop, value))
        self._change(path, interface, **{prop: value})
        if interface == ADAPTER and prop == "Powered" and not value:
            for p in list(self.tree):
                if DEVICE in self.tree.get(p, {}) and self.tree[p][DEVICE]["Connected"]:
                    self.drop(p)

    async def call(self, path, interface, method, *args):
        self.calls.append((method, path, *args))
        await asyncio.sleep(0)
        if (err := self.errors.pop((path, method), None)) is not None:
            raise err
        match method:
            case "StartDiscovery":
                self._change(HCI, ADAPTER, Discovering=True)
                for p, props in self.nearby.items():
                    self._add(p, {DEVICE: dict(props)})
            case "StopDiscovery":
                self._change(HCI, ADAPTER, Discovering=False)
            case "Pair":
                self.pair_asked.append(self.listener.may_pair(path))
                self._change(path, DEVICE, Paired=True)
            case "Connect":
                self._change(path, DEVICE, Connected=True)
                if self.stream:
                    self._add(f"{path}/sep1/fd0", {TRANSPORT: {"Device": path, "State": "idle"}})
            case "ConnectProfile":
                if self.stream:
                    self._add(f"{path}/sep1/fd2", {TRANSPORT: {"Device": path, "State": "idle"}})
            case "Disconnect":
                self.drop(path)
            case "RemoveDevice":
                (target,) = args
                if self.tree[target][DEVICE]["Connected"]:
                    self.drop(target)
                self._remove(target)

    def drop(self, path):
        """The device went away (switched off, out of range, disconnected)."""
        for p in [p for p in self.tree if p.startswith(path + "/")]:
            self._remove(p)
        self._change(path, DEVICE, Connected=False)

    def come_back(self, path):
        """A trusted device connects by itself (switched on again)."""
        self._change(path, DEVICE, Connected=True)
        self._add(f"{path}/sep1/fd1", {TRANSPORT: {"Device": path, "State": "idle"}})


async def settle(n=20):
    for _ in range(n):
        await asyncio.sleep(0)


@pytest.fixture(autouse=True)
def fast(monkeypatch):
    monkeypatch.setattr(bt, "NOTIFY_S", 0)
    monkeypatch.setattr(bt, "START_EVERY_S", 0)
    monkeypatch.setattr(bt, "RECONNECT_AFTER_S", 0)
    monkeypatch.setattr(bt, "REVIVE_AFTER_S", 0)


class Env:
    def __init__(self, tmp_path, devices=None, powered=False, enabled=False, last=""):
        self.store = Store(tmp_path / "gpi.db")
        self.store.set_setting("bluetooth_enabled", "1" if enabled else "0")
        self.store.set_setting("bluetooth_last", last)
        self.bus = FakeBus(devices, powered=powered)
        self.routes: list[tuple] = []
        self.changes = 0

        async def route(where, address=None):
            self.routes.append((where, address))
            self.store.audio_route = where
            return where

        def changed():
            self.changes += 1

        self.bt = Bluetooth(self.store, changed, route, bus=self.bus)

    def by_name(self, wanted, section="devices"):
        return next(d for d in self.bt.state()[section] if d["name"] == wanted)


@pytest.fixture
def make(tmp_path):
    envs = []

    def make(**kw):
        env = Env(tmp_path, **kw)
        envs.append(env)
        return env

    yield make
    for env in envs:
        env.store.close()


def test_what_plays_sound():
    assert plays_sound({"Class": HEADPHONES_CLASS}) and plays_sound({"Class": SPEAKER_CLASS})
    assert not plays_sound({"Class": PHONE_CLASS}) and not plays_sound({})
    assert plays_sound({"UUIDs": ["0000110B-0000-1000-8000-00805F9B34FB"]})
    assert plays_sound({"Icon": "audio-card"})
    assert not plays_sound({"Class": 0x240410})  # a microphone
    assert kind({"Class": HEADPHONES_CLASS}) == "headphones" and kind({"Icon": "audio-headset"}) == "headphones"
    assert kind({"Class": SPEAKER_CLASS}) == "speaker" and kind({}) == "speaker"
    assert name({"Address": "00:11:22:33:44:55", "Alias": "00-11-22-33-44-55"}) is None
    assert name({"Address": "00:11", "Alias": "Kitchen", "Name": "JBL"}) == "Kitchen"


def test_reasons():
    def r(name, text="", pairing=False):
        return reason(BluezError(name, text), pairing)

    assert r("org.bluez.Error.AuthenticationFailed", pairing=True) == "pairing_mode"
    assert r("org.bluez.Error.ConnectionAttemptFailed", "Page Timeout", pairing=True) == "pairing_mode"
    assert r("org.bluez.Error.AuthenticationTimeout", pairing=True) == "pairing_mode"
    assert r("org.bluez.Error.Failed", "br-connection-page-timeout") == "not_found"
    assert r("org.bluez.Error.Failed", "Host is down") == "not_found"
    assert r("org.bluez.Error.Failed", "br-connection-key-missing") == "paired_elsewhere"
    assert r("org.bluez.Error.AuthenticationFailed") == "paired_elsewhere"
    assert r("org.bluez.Error.Failed", "br-connection-profile-unavailable") == "not_audio"
    assert r("org.bluez.Error.Failed", "br-connection-unknown") == "failed"


async def test_start_applies_the_setting_and_names_the_gpi(make):
    env = make(enabled=True)
    env.bus.fail_start = 3  # the system bus comes up after the service
    await env.bt.start()
    adapter = env.bus.tree[HCI][ADAPTER]
    assert adapter["Powered"] and adapter["Alias"] == "GPi" and not adapter["Discoverable"] and not adapter["Pairable"]
    state = env.bt.state()
    assert state | {"devices": [], "nearby": []} == {
        "enabled": True, "available": True, "scanning": False, "audio": "speaker", "devices": [], "nearby": []
    }
    off = make()
    off.bus.tree[HCI][ADAPTER]["Powered"] = True  # BlueZ's own memory
    await off.bt.start()
    assert not off.bus.tree[HCI][ADAPTER]["Powered"]
    assert off.bt.state()["enabled"] is False and off.bt.state()["devices"] == []


async def test_unavailable_without_bluez(make, monkeypatch):
    monkeypatch.setattr(bt, "START_ATTEMPTS", 3)
    env = make(enabled=True)
    env.bus.fail_start = 99
    await env.bt.start()
    assert env.bt.state()["available"] is False
    assert await env.bt.scan() == "unavailable"


async def test_search_lists_audio_devices_nearby_by_signal(make):
    env = make(enabled=True)
    env.bus.nearby = {
        dev_path(1): device(1, "Far headphones", rssi=-80),
        dev_path(2): device(2, "Near speaker", SPEAKER_CLASS, rssi=-40),
        dev_path(3): device(3, "Someone's phone", PHONE_CLASS, rssi=-30),
        dev_path(4): device(4, None, rssi=-50),  # no name yet
    }
    await env.bt.start()
    assert env.bt.state()["nearby"] == []
    assert await env.bt.scan() is None
    await settle()
    state = env.bt.state()
    assert state["scanning"]
    assert [(d["name"], d["kind"]) for d in state["nearby"]] == [("Near speaker", "speaker"), ("Far headphones", "headphones")]
    assert ("SetDiscoveryFilter", HCI, {"Transport": "bredr"}) in env.bus.calls
    assert await env.bt.scan(False) is None
    assert not env.bt.state()["scanning"] and not env.bus.tree[HCI][ADAPTER]["Discovering"]
    assert len(env.bt.state()["nearby"]) == 2, "what the search found stays listed"
    # A name that arrives later shows the device.
    env.bus._change(dev_path(4), DEVICE, Name="Late", Alias="Late")
    assert len(env.bt.state()["nearby"]) == 3, "heard in the search, so it shows once named"


async def test_search_ends_by_itself(make, monkeypatch):
    monkeypatch.setattr(bt, "SCAN_S", 0.01)
    env = make(enabled=True)
    await env.bt.start()
    await env.bt.scan()
    await asyncio.sleep(0.05)
    assert not env.bt.state()["scanning"]
    assert any(c[0] == "StopDiscovery" for c in env.bus.calls)


async def test_search_needs_bluetooth_on(make):
    env = make()
    await env.bt.start()
    assert await env.bt.scan() == "off"


async def test_pair_and_connect_moves_the_sound(make):
    env = make(enabled=True)
    env.bus.nearby = {dev_path(1): device(1, "Mia's headphones", rssi=-50)}
    await env.bt.start()
    await env.bt.scan()
    await settle()
    entry = env.by_name("Mia's headphones", "nearby")
    assert env.bt.connect(entry["id"]) is None
    assert env.by_name("Mia's headphones", "nearby")["busy"] == "connecting"
    await settle(60)
    props = env.bus.tree[dev_path(1)][DEVICE]
    assert props["Paired"] and props["Trusted"] and props["Connected"]
    assert env.bus.pair_asked == [True], "the agent accepts the pairing the service started"
    assert env.bt.may_pair(dev_path(1)), "its own connections right after, now trusted"
    assert not env.bt.may_pair(dev_path(9)), "but nothing else"
    assert not env.bus.tree[HCI][ADAPTER]["Pairable"], "pairable only while pairing"
    assert ("set", HCI, "Pairable", True) in env.bus.calls
    assert not env.bt.state()["scanning"], "connecting stops the search"
    state = env.bt.state()
    assert state["nearby"] == [] and [d["name"] for d in state["devices"]] == ["Mia's headphones"]
    assert state["devices"][0] | {"id": ""} == {
        "id": "", "name": "Mia's headphones", "kind": "headphones", "connected": True, "busy": None, "error": None
    }
    assert env.routes == [("bluetooth", "00:11:22:33:44:01")]
    assert state["audio"] == "bluetooth"
    assert env.store.setting("bluetooth_last") == dev_path(1)
    assert env.bt.connected_name() == "Mia's headphones"


async def test_disconnect_and_drop_out_bring_the_sound_back(make):
    env = make(enabled=True, devices={dev_path(1): device(1, "Headphones", paired=True)})
    await env.bt.start()
    entry = env.by_name("Headphones")
    env.bt.connect(entry["id"])
    await settle(60)
    assert env.store.audio_route == "bluetooth"
    # Out of range or battery flat.
    env.bus.drop(dev_path(1))
    await settle()
    assert env.routes[-1] == ("speaker", None)
    assert env.store.setting("bluetooth_last") == dev_path(1), "still tried at the next start"
    # Back on: it connects by itself, and the sound follows.
    env.bus.come_back(dev_path(1))
    await settle()
    assert env.routes[-1] == ("bluetooth", "00:11:22:33:44:01")
    # A parent disconnects it.
    assert env.bt.disconnect(entry["id"]) is None
    await settle(40)
    assert env.routes[-1] == ("speaker", None)
    assert not env.by_name("Headphones")["connected"]
    assert env.store.setting("bluetooth_last") == "", "not connected again at start"


async def test_one_device_at_a_time(make):
    env = make(
        enabled=True,
        devices={dev_path(1): device(1, "Headphones", paired=True), dev_path(2): device(2, "Speaker", SPEAKER_CLASS, paired=True)},
    )
    await env.bt.start()
    env.bt.connect(env.by_name("Headphones")["id"])
    await settle(60)
    env.bt.connect(env.by_name("Speaker")["id"])
    await settle(80)
    assert not env.bus.tree[dev_path(1)][DEVICE]["Connected"]
    assert env.bus.tree[dev_path(2)][DEVICE]["Connected"]
    assert env.routes[-1] == ("bluetooth", "00:11:22:33:44:02")
    assert [d["name"] for d in env.bt.state()["devices"]] == ["Speaker", "Headphones"], "connected first"
    # One that connects by itself takes over too.
    env.bus.come_back(dev_path(1))
    await settle(60)
    assert env.routes[-1] == ("bluetooth", "00:11:22:33:44:01")
    assert not env.bus.tree[dev_path(2)][DEVICE]["Connected"]


async def test_failures_say_why(make):
    env = make(enabled=True, devices={dev_path(1): device(1, "Old", paired=True)})
    env.bus.nearby = {dev_path(2): device(2, "New", rssi=-40)}
    await env.bt.start()
    await env.bt.scan()
    await settle()
    env.bus.errors[(dev_path(1), "Connect")] = BluezError("org.bluez.Error.Failed", "br-connection-page-timeout")
    env.bt.connect(env.by_name("Old")["id"])
    await settle(60)
    assert env.by_name("Old")["error"] == "not_found" and env.routes == []
    env.bus.errors[(dev_path(2), "Pair")] = BluezError("org.bluez.Error.AuthenticationFailed", "")
    env.bt.connect(env.by_name("New", "nearby")["id"])
    await settle(60)
    new = env.by_name("New", "nearby")
    assert new["error"] == "pairing_mode" and new["busy"] is None, "listed until it works"
    assert not env.bus.tree[HCI][ADAPTER]["Pairable"]
    # Trying again clears the error, and works this time.
    env.bt.connect(new["id"])
    assert env.by_name("New", "nearby")["error"] is None
    await settle(60)
    assert env.by_name("New")["connected"]
    env.bus.errors[(dev_path(1), "Connect")] = BluezError("org.bluez.Error.Failed", "br-connection-key-missing")
    env.bt.connect(env.by_name("Old")["id"])
    await settle(60)
    assert env.by_name("Old")["error"] == "paired_elsewhere"


async def test_forget(make):
    env = make(enabled=True, devices={dev_path(1): device(1, "Headphones", paired=True)}, last=dev_path(1))
    await env.bt.start()
    await settle(60)
    assert env.by_name("Headphones")["connected"], "the last one is connected again at start"
    entry = env.by_name("Headphones")
    assert await env.bt.forget(entry["id"]) is None
    await settle()
    assert dev_path(1) not in env.bus.tree
    assert env.bt.state()["devices"] == [] and env.routes[-1] == ("speaker", None)
    assert env.store.setting("bluetooth_last") == ""
    assert await env.bt.forget(entry["id"]) == "unknown"
    assert env.bt.connect("nope") == "unknown" and env.bt.disconnect("nope") == "unknown"


async def test_failed_reconnect_at_start_shows_nothing(make):
    env = make(enabled=True, devices={dev_path(1): device(1, "Headphones", paired=True)}, last=dev_path(1))
    env.bus.errors[(dev_path(1), "Connect")] = BluezError("org.bluez.Error.Failed", "br-connection-page-timeout")
    await env.bt.start()
    await settle(60)
    assert env.by_name("Headphones")["error"] is None


async def test_off_disconnects_and_brings_the_sound_back(make):
    env = make(enabled=True, devices={dev_path(1): device(1, "Headphones", paired=True)})
    await env.bt.start()
    env.bt.connect(env.by_name("Headphones")["id"])
    await settle(60)
    await env.bt.scan()
    await env.bt.set_enabled(False)
    await settle()
    assert env.store.setting("bluetooth_enabled") == "0"
    assert not env.bus.tree[HCI][ADAPTER]["Powered"]
    assert env.routes[-1] == ("speaker", None)
    state = env.bt.state()
    assert not state["enabled"] and not state["scanning"] and state["devices"] == []
    assert env.bt.connect("x") == "off"
    await env.bt.set_enabled(True)
    await settle(60)
    assert env.bus.tree[HCI][ADAPTER]["Powered"]
    assert env.by_name("Headphones")["connected"], "the last one again"


async def test_bluez_restart(make):
    env = make(enabled=True, devices={dev_path(1): device(1, "Headphones", paired=True)})
    await env.bt.start()
    env.bt.connect(env.by_name("Headphones")["id"])
    await settle(60)
    env.bt.bluez_restarted(False)
    await settle()
    assert env.routes[-1] == ("speaker", None)
    assert env.bt.state()["available"] is False
    env.bus.tree[dev_path(1)][DEVICE]["Connected"] = False
    for p in [p for p in env.bus.tree if p.startswith(dev_path(1) + "/")]:
        del env.bus.tree[p]
    env.bt.bluez_restarted(True)
    await settle(60)
    assert env.bt.state()["available"] and env.by_name("Headphones")["connected"]
    assert env.routes[-1][0] == "bluetooth"


async def test_no_names_or_addresses_in_logs(make, caplog):
    caplog.set_level("DEBUG")
    env = make(enabled=True)
    env.bus.nearby = {dev_path(1): device(1, "Mia's headphones", rssi=-50)}
    await env.bt.start()
    await env.bt.scan()
    await settle()
    env.bt.connect(env.by_name("Mia's headphones", "nearby")["id"])
    await settle(60)
    env.bus.drop(dev_path(1))
    await settle()
    text = caplog.text
    assert "bluetooth: connected" in text
    assert "Mia" not in text and "00:11:22" not in text and "00_11_22" not in text and "dev_" not in text


async def test_api(make, aiohttp_client):
    env = make(enabled=False, devices={dev_path(1): device(1, "Headphones", paired=True)})
    await env.bt.start()
    mpd = FakeMPD({})
    app = make_app(Player(mpd, env.store, lambda m: None), env.store, env.store and __import__("pathlib").Path("/nonexistent"), bluetooth=env.bt)
    client = await aiohttp_client(app)
    state = await (await client.get("/api/bluetooth")).json()
    assert state["enabled"] is False and state["devices"] == []
    assert (await client.post("/api/bluetooth/scan", json={"on": True})).status == 409
    assert (await client.post("/api/bluetooth/enabled", json={"on": "yes"})).status == 400
    assert (await client.post("/api/bluetooth/enabled", json={"on": True})).status == 204
    await settle(60)
    state = await (await client.get("/api/bluetooth")).json()
    (entry,) = state["devices"]
    assert (await client.post("/api/bluetooth/scan")).status == 204
    assert (await client.post("/api/bluetooth/scan", json={"on": False})).status == 204
    assert (await client.post("/api/bluetooth/connect", json={"id": "nope"})).status == 404
    assert (await client.post("/api/bluetooth/connect", json={"id": 5})).status == 400
    assert (await client.post("/api/bluetooth/connect", json={"id": entry["id"]})).status == 202
    await settle(60)
    assert (await (await client.get("/api/bluetooth")).json())["audio"] == "bluetooth"
    assert (await client.post("/api/bluetooth/disconnect", json={"id": entry["id"]})).status == 202
    await settle(40)
    assert (await client.delete(f"/api/bluetooth/devices/{entry['id']}")).status == 204
    assert (await client.delete(f"/api/bluetooth/devices/{entry['id']}")).status == 404


async def test_sound_moves_once_the_sink_is_there(make, monkeypatch):
    """PulseAudio was slow: the first move failed and is tried again."""
    monkeypatch.setattr(bt, "ROUTE_RETRY_S", 0)
    env = make(enabled=True, devices={dev_path(1): device(1, "Headphones", paired=True)})
    fails = [True]

    async def route(where, address=None):
        env.routes.append((where, address))
        if where == "bluetooth" and fails.pop(0) if fails else False:
            return "speaker"
        env.store.audio_route = where
        return where

    env.bt._route = route
    await env.bt.start()
    env.bt.connect(env.by_name("Headphones")["id"])
    await settle(80)
    assert env.routes == [("bluetooth", "00:11:22:33:44:01")] * 2
    assert env.store.audio_route == "bluetooth"
    env.bus.drop(dev_path(1))
    await settle()
    assert env.routes[-1] == ("speaker", None)


async def test_a_stream_lost_while_connected_is_asked_for_again(make):
    """PulseAudio restarted (a deploy): BlueZ ended the stream, the device
    stayed connected."""
    env = make(enabled=True, devices={dev_path(1): device(1, "Headphones", paired=True)})
    await env.bt.start()
    env.bt.connect(env.by_name("Headphones")["id"])
    await settle(80)
    assert env.store.audio_route == "bluetooth"
    env.bus._remove(f"{dev_path(1)}/sep1/fd0")
    await settle(80)
    assert ("ConnectProfile", dev_path(1), bt.AUDIO_SINK) in env.bus.calls
    assert env.store.audio_route == "bluetooth"
    assert ("speaker", None) in env.routes, "paused on the way"


async def test_no_stream_asked_for_once_disconnected(make):
    env = make(enabled=True, devices={dev_path(1): device(1, "Headphones", paired=True)})
    await env.bt.start()
    env.bt.connect(env.by_name("Headphones")["id"])
    await settle(80)
    env.bus.drop(dev_path(1))
    await settle(80)
    assert not any(c[0] == "ConnectProfile" for c in env.bus.calls)


async def test_the_last_device_dropping_out_is_tried_once(make, monkeypatch):
    monkeypatch.setattr(bt, "REDIAL_AFTER_S", 0)
    env = make(enabled=True, devices={dev_path(1): device(1, "Headphones", paired=True)})
    await env.bt.start()
    env.bt.connect(env.by_name("Headphones")["id"])
    await settle(80)
    connects = sum(c[0] == "Connect" for c in env.bus.calls)
    # Switched off: no answer.
    env.bus.errors[(dev_path(1), "Connect")] = BluezError("org.bluez.Error.Failed", "br-connection-page-timeout")
    env.bus.drop(dev_path(1))
    await settle(80)
    assert sum(c[0] == "Connect" for c in env.bus.calls) == connects + 1, "once, not again and again"
    assert env.store.audio_route == "speaker"
    assert env.by_name("Headphones")["error"] is None, "a try of its own: nothing shown"
    # Back, and dropped again soon: not pulled back again and again.
    env.bus.come_back(dev_path(1))
    await settle(80)
    env.bus.drop(dev_path(1))
    await settle(80)
    assert sum(c[0] == "Connect" for c in env.bus.calls) == connects + 1
    # Much later (PulseAudio restarted): back.
    monkeypatch.setattr(bt, "REDIAL_EVERY_S", 0)
    env.bus.come_back(dev_path(1))
    await settle(80)
    env.bus.drop(dev_path(1))
    await settle(80)
    assert env.by_name("Headphones")["connected"] and env.store.audio_route == "bluetooth"


async def test_a_redial_leaves_another_device_in_use_alone(make, monkeypatch):
    monkeypatch.setattr(bt, "REDIAL_AFTER_S", 0.05)
    env = make(
        enabled=True,
        devices={dev_path(1): device(1, "Headphones", paired=True), dev_path(2): device(2, "Speaker", SPEAKER_CLASS, paired=True)},
    )
    await env.bt.start()
    env.bt.connect(env.by_name("Headphones")["id"])
    await settle(80)
    env.bus.drop(dev_path(1))  # battery empty
    env.bus.come_back(dev_path(2))  # a sibling switches on the speaker
    await settle(40)
    await asyncio.sleep(0.1)
    await settle(80)
    assert env.by_name("Speaker")["connected"] and not env.by_name("Headphones")["connected"]
    assert env.store.audio_route == "bluetooth"
    assert env.store.setting("bluetooth_last") == dev_path(2), "the one in use is the one to reconnect"


async def test_no_try_after_disconnecting_or_switching_devices(make, monkeypatch):
    monkeypatch.setattr(bt, "REDIAL_AFTER_S", 0)
    env = make(
        enabled=True,
        devices={dev_path(1): device(1, "Headphones", paired=True), dev_path(2): device(2, "Speaker", SPEAKER_CLASS, paired=True)},
    )
    await env.bt.start()
    env.bt.connect(env.by_name("Headphones")["id"])
    await settle(80)
    env.bt.connect(env.by_name("Speaker")["id"])
    await settle(120)
    assert not env.by_name("Headphones")["connected"] and env.by_name("Speaker")["connected"]
    env.bt.disconnect(env.by_name("Speaker")["id"])
    await settle(120)
    assert not env.by_name("Speaker")["connected"] and not env.by_name("Headphones")["connected"]
