"""Software update in the device service, against a fake GitHub and a fake
updater: what it offers, what it downloads, and how it reports an install."""

import asyncio
import json
import shutil

import pytest
from aiohttp import web

from gpi_service.api import make_app
from gpi_service.player import Player
from gpi_service.store import Store
from gpi_service.update import Updates, build_of, read_env

from .fake_mpd import FakeMPD
from .release_kit import make_key, make_release, signer_line

FILES = {"ui/app.so": "app", "service/gpi_service/__init__.py": ""}
TOKEN = "github_pat_secret"


@pytest.fixture(scope="module")
def keys(tmp_path_factory):
    folder = tmp_path_factory.mktemp("keys")
    return make_key(folder, "release"), make_key(folder, "other")


class GitHub:
    """Releases and their files; downloads redirect to another host, as
    GitHub's do."""

    def __init__(self, tmp_path):
        self.tmp = tmp_path
        self.releases: list[dict] = []
        self.files: dict[str, bytes] = {}
        self.api_auth: list[str | None] = []
        self.file_auth: list[str | None] = []
        self.status = 200
        self.hold: asyncio.Event | None = None  # downloads wait for it halfway
        self.base = self.files_base = ""

    def publish(self, key, version, *, prerelease=False, draft=False, notes="", level=1) -> dict:
        folder = self.tmp / f"release-{len(self.releases)}"
        manifest = make_release(folder, key, version, FILES, level=level)
        assets = []
        for path in sorted(p for p in folder.iterdir() if p.is_file()):
            ident = f"{len(self.files)}"
            self.files[ident] = path.read_bytes()
            assets.append({"name": path.name, "url": f"{self.base}/assets/{ident}", "size": path.stat().st_size})
        release = {"tag_name": f"v{version}", "draft": draft, "prerelease": prerelease, "body": notes, "assets": assets}
        self.releases.insert(0, release)  # newest first
        return manifest

    def asset(self, name: str, version: str | None = None) -> str:
        """The id of a release's file (the newest release's by default)."""
        release = next(r for r in self.releases if version is None or r["tag_name"] == f"v{version}")
        suffix = name if name.startswith("manifest") else ".tar.gz"
        return next(a["url"].rsplit("/", 1)[1] for a in release["assets"] if a["name"].endswith(suffix))

    async def _releases(self, request):
        self.api_auth.append(request.headers.get("Authorization"))
        if self.status != 200:
            return web.json_response({"message": "Not Found"}, status=self.status)
        assert request.match_info["repo"] == "someone/helma"
        return web.json_response(self.releases)

    async def _asset(self, request):
        self.api_auth.append(request.headers.get("Authorization"))
        assert request.headers["Accept"] == "application/octet-stream"
        raise web.HTTPFound(f"{self.files_base}/file/{request.match_info['id']}")

    async def _file(self, request):
        self.file_auth.append(request.headers.get("Authorization"))
        data = self.files[request.match_info["id"]]
        response = web.StreamResponse()
        await response.prepare(request)
        await response.write(data[: len(data) // 2])
        if self.hold is not None and data[:2] == b"\x1f\x8b":  # the tarball
            await self.hold.wait()
        await response.write(data[len(data) // 2 :])
        return response


@pytest.fixture
async def github(tmp_path, aiohttp_server):
    hub = GitHub(tmp_path)
    api = web.Application()
    api.router.add_get("/repos/{repo:.+}/releases", hub._releases)
    api.router.add_get("/assets/{id}", hub._asset)
    files = web.Application()
    files.router.add_get("/file/{id}", hub._file)
    hub.base = str((await aiohttp_server(api)).make_url("")).rstrip("/")
    # Another host name, so the redirect leaves the API's.
    hub.files_base = str((await aiohttp_server(files)).make_url("")).rstrip("/").replace("127.0.0.1", "localhost")
    return hub


class Device:
    def __init__(self, tmp_path, keys, github):
        self.data = tmp_path / "data"
        self.data.mkdir()
        self.source = tmp_path / "source"
        self.source.mkdir()
        (self.source / "repo").write_text("someone/helma\n")
        self.signers = tmp_path / "release-signers"
        self.signers.write_text(signer_line(keys[0]))
        self.level = tmp_path / "system-level"
        self.level.write_text("1\n")
        self.status = tmp_path / "status.json"
        self.github = github
        self.changes = 0
        self.busy: list[bool] = []
        self.started = 0
        self.handed: dict[str, bytes] = {}  # the inbox when the updater started
        self.updater = ["verifying", "installing", "restarting", "done"]  # what the fake updater reports
        self.updater_starts = True
        self.power = "ok"

    def updates(self, version="0.1.0+10", boot="boot-1") -> Updates:
        def changed():
            self.changes += 1

        async def start_updater():
            self.started += 1
            inbox = self.data / "update" / "inbox"
            self.handed = {p.name: p.read_bytes() for p in inbox.iterdir()}
            if self.updater_starts and self.updater:
                asyncio.create_task(self.run_updater())
            return self.updater_starts

        async def power():
            return self.power

        return Updates(
            self.data,
            changed,
            version=version,
            busy=self.busy.append,
            api=self.github.base,
            source=self.source,
            signers=self.signers,
            level=self.level,
            status=self.status,
            start_updater=start_updater,
            power=power,
            boot=boot,
            poll=0.01,
        )

    async def run_updater(self, ident="run-1", error=None):
        for state in self.updater:
            self.write_status(state, ident, error if state in ("failed", "rolledBack") else None)
            await asyncio.sleep(0.03)

    def write_status(self, state, ident="run-1", error=None, boot="boot-1", version="0.1.0+11", **more):
        """`more`: step and progress, which an older updater doesn't write."""
        status = {"id": ident, "state": state, "version": version, "build": 11, "error": error, "boot": boot, **more}
        self.status.write_text(json.dumps(status))


@pytest.fixture
def device(tmp_path, keys, github):
    return Device(tmp_path, keys, github)


async def until(condition, timeout=3.0):
    for _ in range(int(timeout / 0.01)):
        if condition():
            return
        await asyncio.sleep(0.01)
    assert condition()


async def checked(updates: Updates) -> dict:
    assert updates.check()
    await until(lambda: updates.phase != "checking")
    return updates.state()


def test_read_env_and_build(tmp_path):
    path = tmp_path / "update.env"
    path.write_text("# comment\nGPI_UPDATE_REPO=a/b\n\nGPI_UPDATE_TOKEN = t=1 \nnonsense\n")
    assert read_env(path) == {"GPI_UPDATE_REPO": "a/b", "GPI_UPDATE_TOKEN": "t=1"}
    assert read_env(tmp_path / "none") == {}
    assert [build_of(v) for v in ("0.2.0+123", "0.2.0+7-dirty", "0.2.0", None)] == [123, 7, 0, 0]


async def test_finds_a_newer_release(device, github, keys):
    manifest = github.publish(keys[0], "0.1.0+11", notes="  Faster start.\nNew games.  ")
    updates = device.updates()
    state = await checked(updates)
    assert state == {
        "state": "available",
        "version": "0.1.0+10",
        "available": {"version": "0.1.0+11", "size": manifest["artifact"]["size"], "notes": "Faster start.\nNew games."},
        "progress": None,
        "step": None,
        "error": None,
        "notice": None,
    }
    assert json.loads((updates.inbox / "manifest.json").read_text()) == manifest
    assert (updates.inbox / "manifest.json.sig").is_file()
    assert device.changes >= 2  # checking, then available
    assert github.api_auth == [None, None, None] and github.file_auth == [None, None]


async def test_up_to_date(device, github, keys):
    assert (await checked(device.updates()))["state"] == "upToDate"  # no releases at all
    github.publish(keys[0], "0.1.0+10")
    github.publish(keys[0], "0.1.0+9")
    state = await checked(device.updates())
    assert (state["state"], state["available"]) == ("upToDate", None)


async def test_takes_the_highest_build_not_the_newest_release(device, github, keys):
    github.publish(keys[0], "0.1.0+12")
    github.publish(keys[0], "0.1.0+11")  # published later
    assert (await checked(device.updates()))["available"]["version"] == "0.1.0+12"


async def test_drafts_and_prereleases_do_not_count(device, github, keys):
    github.publish(keys[0], "0.1.0+11")
    github.publish(keys[0], "0.1.0+12", prerelease=True)
    github.publish(keys[0], "0.1.0+13", draft=True)
    updates = device.updates()
    assert (await checked(updates))["available"]["version"] == "0.1.0+11"
    (device.data / "update.env").write_text("GPI_UPDATE_PRERELEASE=1\n")
    assert (await checked(updates))["available"]["version"] == "0.1.0+12"


async def test_a_release_signed_by_another_key_is_not_offered(device, github, keys):
    github.publish(keys[1], "0.1.0+12")
    updates = device.updates()
    state = await checked(updates)
    assert (state["state"], state["error"], state["available"]) == ("failed", "signature", None)
    assert not (updates.inbox / "manifest.json").exists()
    github.publish(keys[0], "0.1.0+11")
    assert (await checked(updates))["available"]["version"] == "0.1.0+11"


async def test_a_changed_manifest_is_not_offered(device, github, keys):
    github.publish(keys[0], "0.1.0+11")
    ident = github.asset("manifest.json")
    github.files[ident] = github.files[ident].replace(b'"build": 11', b'"build": 99')
    assert (await checked(device.updates()))["error"] == "signature"


async def test_the_token_goes_to_the_api_only(device, github, keys):
    github.publish(keys[0], "0.1.0+11")
    (device.data / "update.env").write_text(f"GPI_UPDATE_TOKEN={TOKEN}\n")
    updates = device.updates()
    await checked(updates)
    assert updates.install()
    await until(lambda: updates.notice is not None)
    assert github.api_auth and set(github.api_auth) == {f"Bearer {TOKEN}"}
    assert len(github.file_auth) == 3 and set(github.file_auth) == {None}


async def test_another_repository(device, github, keys):
    (device.data / "update.env").write_text("GPI_UPDATE_REPO=else/where\n")
    github.status = 404  # as for a private repository without a token
    state = await checked(device.updates())
    assert (state["state"], state["error"]) == ("failed", "unreachable")
    (device.data / "update.env").write_text("GPI_UPDATE_REPO=../../etc\n")
    assert (await checked(device.updates()))["error"] == "unreachable"
    assert len(github.api_auth) == 1  # never asked for the second


async def test_offline(device, github, keys, unused_tcp_port):
    updates = device.updates()
    updates.api = f"http://127.0.0.1:{unused_tcp_port}"
    state = await checked(updates)
    assert (state["state"], state["error"]) == ("failed", "offline")


async def test_a_device_without_release_keys_needs_setup(device, github, keys):
    github.publish(keys[0], "0.1.0+11")
    device.signers.unlink()
    state = await checked(device.updates())
    assert (state["state"], state["error"]) == ("failed", "needs_setup")
    assert github.api_auth == []


async def test_a_release_for_a_newer_system_needs_setup(device, github, keys):
    github.publish(keys[0], "0.1.0+11", level=2)
    updates = device.updates()
    state = await checked(updates)
    assert (state["state"], state["available"]["version"]) == ("needsSetup", "0.1.0+11")
    assert not updates.install()


async def test_install_downloads_and_follows_the_updater(device, github, keys):
    manifest = github.publish(keys[0], "0.1.0+11")
    updates = device.updates()
    seen = []
    updates.changed = lambda: seen.append((updates.phase, updates.state()["progress"]))
    assert not updates.install()  # nothing found yet
    await checked(updates)
    assert updates.install() and not updates.install() and not updates.check()
    assert updates.state()["state"] == "downloading"
    await until(lambda: updates.notice is not None)

    name = manifest["artifact"]["name"]
    assert device.started == 1
    assert sorted(device.handed) == sorted([name, "manifest.json", "manifest.json.sig"])
    assert device.handed[name] == github.files[github.asset(name)]
    assert json.loads(device.handed["manifest.json"]) == manifest
    phases = [phase for phase, _ in seen]
    assert [p for i, p in enumerate(phases) if i == 0 or phases[i - 1] != p] == [
        "checking", "available", "downloading", "verifying", "installing", "restarting", "idle",
    ]  # fmt: skip
    progress = [p for phase, p in seen if phase == "downloading" and p is not None]
    assert progress == sorted(progress) and progress[-1] == 1.0
    assert device.busy == [True, False]
    state = updates.state()
    assert (state["state"], state["available"]) == ("idle", None)
    assert state["notice"] == {"id": "run-1", "result": "done", "version": "0.1.0+11", "error": None}

    # Shown once: the next service (after the restart) doesn't bring it up.
    updates.seen()
    assert updates.state()["notice"] is None
    again = device.updates(version="0.1.0+11")
    again.start()
    assert again.state()["notice"] is None and again.state()["state"] == "idle"
    assert not updates.inbox.exists()


async def test_a_refused_install_is_reported(device, github, keys):
    github.publish(keys[0], "0.1.0+11")
    device.updater = ["verifying", "failed"]
    updates = device.updates()
    await checked(updates)
    device.run_updater = lambda: Device.run_updater(device, error="signature")
    assert updates.install()
    await until(lambda: updates.notice is not None)
    assert updates.state()["notice"] == {"id": "run-1", "result": "failed", "version": "0.1.0+11", "error": "signature"}
    assert device.busy == [True, False]


async def test_a_download_that_is_not_the_named_file(device, github, keys):
    manifest = github.publish(keys[0], "0.1.0+11")
    ident = github.asset(manifest["artifact"]["name"])
    github.files[ident] = github.files[ident][:-1] + b"x"
    updates = device.updates()
    await checked(updates)
    assert updates.install()
    await until(lambda: updates.phase == "failed")
    assert updates.state()["error"] == "checksum"
    assert device.started == 0 and device.busy == [True, False]
    assert sorted(p.name for p in updates.inbox.iterdir()) == ["manifest.json", "manifest.json.sig"]

    github.files[ident] += b"and more"
    await checked(updates)
    assert updates.install()
    await until(lambda: updates.phase == "failed")
    assert updates.state()["error"] == "checksum"


async def test_no_install_on_low_power_or_a_full_disk(device, github, keys, monkeypatch):
    github.publish(keys[0], "0.1.0+11")
    updates = device.updates()
    await checked(updates)
    device.power = "low"
    assert updates.install()
    await until(lambda: updates.phase == "failed")
    assert updates.state()["error"] == "power"

    device.power = "wasLow"
    await checked(updates)
    monkeypatch.setattr(shutil, "disk_usage", lambda path: shutil._ntuple_diskusage(10**9, 10**9, 1000))
    assert updates.install()
    await until(lambda: updates.phase == "failed")
    assert updates.state()["error"] == "disk"
    assert device.started == 0 and github.file_auth.count(None) == 4  # manifests only


async def test_cancel_stops_a_download(device, github, keys):
    manifest = github.publish(keys[0], "0.1.0+11")
    github.hold = asyncio.Event()
    updates = device.updates()
    await checked(updates)
    assert updates.install()
    await until(lambda: (updates.state()["progress"] or 0) > 0)
    await updates.cancel()
    assert updates.state()["state"] == "available"
    assert sorted(p.name for p in updates.inbox.iterdir()) == ["manifest.json", "manifest.json.sig"]
    assert device.busy == [True, False] and device.started == 0

    # And once more, to the end.
    github.hold.set()
    assert updates.install()
    await until(lambda: updates.notice is not None)
    assert manifest["artifact"]["name"] in device.handed
    assert not updates.inbox.exists()  # cleared with the result


async def test_an_updater_that_cannot_start_needs_setup(device, github, keys):
    github.publish(keys[0], "0.1.0+11")
    device.updater_starts = False
    updates = device.updates()
    await checked(updates)
    assert updates.install()
    await until(lambda: updates.phase == "failed")
    assert updates.state()["error"] == "needs_setup"
    assert device.busy == [True, False]


async def test_start_in_the_middle_of_an_install(device):
    """The updater restarted the service: it carries on following."""
    device.write_status("restarting")
    updates = device.updates(version="0.1.0+11")
    updates.start()
    state = updates.state()
    assert (state["state"], state["available"]["version"], state["notice"]) == ("restarting", "0.1.0+11", None)
    assert not updates.check() and not updates.install()
    device.write_status("done")
    await until(lambda: updates.notice is not None)
    assert updates.state()["state"] == "idle" and updates.state()["notice"]["result"] == "done"
    assert device.busy == [True, False]
    await updates.close()


async def test_start_after_the_new_release_was_switched_back(device):
    device.write_status("rolledBack", error="unhealthy")
    updates = device.updates()
    updates.start()
    assert updates.state()["notice"] == {"id": "run-1", "result": "rolledBack", "version": "0.1.0+11", "error": "unhealthy"}
    assert updates.state()["state"] == "idle" and device.busy == []


async def test_start_after_the_power_went_out(device):
    # Before the switch: nothing changed, and nothing will finish it.
    device.write_status("installing", boot="boot-0")
    updates = device.updates()
    updates.start()
    assert updates.state()["notice"] == {"id": "run-1", "result": "failed", "version": "0.1.0+11", "error": "interrupted"}
    # After the switch: the boot's confirm unit writes how it ended.
    device.write_status("restarting", ident="run-2", boot="boot-0")
    updates = device.updates()
    updates.start()
    assert updates.state()["state"] == "restarting"
    device.write_status("rolledBack", ident="run-2", error="unhealthy")
    await until(lambda: updates.notice is not None)
    assert updates.state()["notice"]["result"] == "rolledBack"


async def test_start_without_a_status(device):
    updates = device.updates()
    updates.start()
    assert updates.state()["state"] == "idle" and updates.state()["notice"] is None
    updates.seen()  # nothing to mark


async def test_api(device, github, keys, tmp_path, aiohttp_client, monkeypatch):
    github.publish(keys[0], "0.1.0+11")
    updates = device.updates()
    store = Store(tmp_path / "gpi.db")
    player = Player(FakeMPD({}), store, lambda m: None)
    client = await aiohttp_client(make_app(player, store, tmp_path / "covers", updates=updates))
    monkeypatch.setenv("GPI_RELEASE", "0.1.0+10")

    assert (await (await client.get("/api/update")).json())["state"] == "idle"
    assert (await client.post("/api/update/install")).status == 409
    response = await client.post("/api/update/check")
    assert (response.status, (await response.json())["state"]) == (202, "checking")
    assert (await client.post("/api/update/check")).status == 409
    await until(lambda: updates.phase == "available")
    assert (await (await client.get("/api/update")).json())["available"]["version"] == "0.1.0+11"

    assert await (await client.get("/api/health")).json() == {"version": "0.1.0+10", "ui": False}
    ws = await client.ws_connect("/api/ws")
    assert await (await client.get("/api/health")).json() == {"version": "0.1.0+10", "ui": True}
    await ws.close()

    github.hold = asyncio.Event()
    assert (await client.post("/api/update/install")).status == 202
    assert (await client.post("/api/update/cancel")).status == 204
    assert (await (await client.get("/api/update")).json())["state"] == "available"
    github.hold.set()
    assert (await client.post("/api/update/install")).status == 202
    await until(lambda: updates.notice is not None)
    assert (await (await client.get("/api/update")).json())["notice"]["result"] == "done"
    assert (await client.post("/api/update/seen")).status == 204
    assert (await (await client.get("/api/update")).json())["notice"] is None
    store.close()


async def test_the_updaters_step_and_progress_are_passed_on(device, github, keys):
    github.publish(keys[0], "0.1.0+11")
    device.updater = []  # the test writes the status itself
    updates = device.updates()
    await checked(updates)
    assert updates.install()
    await until(lambda: updates.phase == "verifying")
    state = updates.state()
    assert (state["step"], state["progress"]) == (None, None)  # the updater hasn't said anything yet

    def shown():
        state = updates.state()
        return state["state"], state["step"], state["progress"], state["available"]["version"]

    for state, step, progress in [
        ("verifying", "copy", 0.05),
        ("installing", "unpack", 0.3),
        ("installing", "link", 0.5),
        ("restarting", "restart", 0.69),
        ("restarting", "check", 0.8),
        ("restarting", "rollback", None),
    ]:
        device.write_status(state, step=step, progress=progress)
        await until(lambda: shown() == (state, step, progress, "0.1.0+11"))
    changes = device.changes
    await asyncio.sleep(0.05)
    assert device.changes == changes  # nothing new: nothing told
    device.write_status("rolledBack", error="unhealthy", step=None, progress=None)
    await until(lambda: updates.notice is not None)
    state = updates.state()
    assert (state["state"], state["step"], state["progress"]) == ("idle", None, None)


async def test_an_updater_that_says_no_progress(device, github, keys):
    """One installed before it wrote step and progress."""
    device.write_status("restarting")
    updates = device.updates(version="0.1.0+11")
    updates.start()
    state = updates.state()
    assert (state["state"], state["step"], state["progress"]) == ("restarting", None, None)
    device.write_status("restarting", step=7, progress="much")  # nonsense is no progress either
    await asyncio.sleep(0.05)
    assert (updates.state()["step"], updates.state()["progress"]) == (None, None)
    await updates.close()


async def test_start_in_the_health_check_shows_how_far_it_is(device):
    device.write_status("restarting", step="check", progress=0.82)
    updates = device.updates(version="0.1.0+11")
    updates.start()
    state = updates.state()
    assert (state["state"], state["step"], state["progress"], state["available"]["version"]) == ("restarting", "check", 0.82, "0.1.0+11")
    await updates.close()
