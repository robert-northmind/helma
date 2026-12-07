"""The root updater (system/update/gpi-update) against a device made of
temporary folders: what it installs, what it refuses, and the way back."""

import hashlib
import io
import json
import os
import shutil
import tarfile

import pytest

from .release_kit import gpi_update, make_key, make_release, rewrite_manifest, sign, signer_line

OLD = "0.1.0+10-aaaaaaa-20260101000000"
OLDER = "0.1.0+9-bbbbbbb-20250101000000"


@pytest.fixture(scope="module")
def keys(tmp_path_factory):
    folder = tmp_path_factory.mktemp("keys")
    return make_key(folder, "release"), make_key(folder, "other")


class FakeSystem:
    """The player follows `current`: health answers with the release that
    link points at, unless `broken` names versions that never come up."""

    def __init__(self, paths, broken=(), ui=True, flapping=False):
        self.paths = paths
        self.broken = set(broken)
        self.ui = ui
        self.flapping = flapping
        self.boot = "boot-1"
        self.now = 0.0
        self.restarted = 0
        self.checks = 0

    def sleep(self, seconds):
        self.now += seconds

    def clock(self):
        return self.now

    def sync(self):
        pass

    def restart(self):
        self.restarted += 1

    def restarts(self):
        self.checks += 1
        return (str(self.checks), "0") if self.flapping else ("0", "0")

    def health(self):
        version = gpi_update._env(self.paths.current / "release.env").get("GPI_RELEASE")
        if version in self.broken:
            return None
        return {"version": version, "ui": self.ui}


@pytest.fixture
def device(tmp_path, keys):
    """A device on 0.1.0+10 with one older release, accepting `keys[0]`."""
    paths = gpi_update.Paths(
        inbox=tmp_path / "inbox",
        signers=tmp_path / "etc" / "release-signers",
        level=tmp_path / "etc" / "system-level",
        opt=tmp_path / "opt",
    )
    paths.inbox.mkdir()
    paths.signers.parent.mkdir()
    paths.signers.write_text("# release keys\n" + signer_line(keys[0]))
    paths.level.write_text("1\n")
    for name, version, build in ((OLD, "0.1.0+10", 10), (OLDER, "0.1.0+9", 9)):
        release = paths.releases / name
        (release / "ui").mkdir(parents=True)
        (release / "ui" / "sound.wav").write_text("la la la")
        (release / "ui" / "app.so").write_text(f"app {build}")
        (release / "service" / "gpi_service").mkdir(parents=True)
        (release / "release.env").write_text(f"GPI_RELEASE={version}\nGPI_COMMIT=aaaaaaa\nGPI_BUILD={build}\n")
    os.symlink(f"releases/{OLD}", paths.current)
    return paths


FILES = {"ui/sound.wav": "la la la", "ui/app.so": "app 11", "service/gpi_service/__init__.py": "", "system/mpd.conf": "# mpd\n"}


def release(device, keys, version="0.1.0+11", files=FILES, **kwargs) -> dict:
    return make_release(device.inbox, keys[0], version, files, **kwargs)


def status(device) -> dict:
    return json.loads(device.status.read_text())


def refused(device, system=None) -> dict:
    """Install, expecting a refusal that leaves the device as it was."""
    system = system or FakeSystem(device)
    assert gpi_update.Updater(device, system).install() is False
    assert os.readlink(device.current) == f"releases/{OLD}"
    assert sorted(p.name for p in device.releases.iterdir()) == sorted([OLD, OLDER])
    assert not device.staging.exists() and not device.pending.exists()
    assert system.restarted == 0
    result = status(device)
    assert result["state"] == "failed"
    return result


def test_installs_a_signed_release(device, keys):
    release(device, keys)
    system = FakeSystem(device)
    assert gpi_update.Updater(device, system).install() is True

    new = device.current.resolve()
    assert new.parent == device.releases.resolve() and new.name.startswith("0.1.0+11-0a1b2c3-")
    assert (new / "release.env").read_text() == "GPI_RELEASE=0.1.0+11\nGPI_COMMIT=0a1b2c3\nGPI_BUILD=11\n"
    assert (new / "ui" / "app.so").read_text() == "app 11"
    assert os.access(new / "ui" / "flutter-pi", os.X_OK)
    assert system.restarted == 1
    assert status(device) == {
        "id": status(device)["id"],
        "state": "done",
        "version": "0.1.0+11",
        "build": 11,
        "error": None,
        "boot": "boot-1",
        "step": None,
        "progress": 1.0,
    }
    assert not device.pending.exists() and not device.staging.exists()
    # The one before stays for the way back; older ones go.
    assert sorted(p.name for p in device.releases.iterdir()) == sorted([OLD, new.name])
    # What didn't change shares its disk space with the release before.
    assert (new / "ui" / "sound.wav").stat().st_ino == (device.releases / OLD / "ui" / "sound.wav").stat().st_ino
    assert (new / "ui" / "app.so").stat().st_ino != (device.releases / OLD / "ui" / "app.so").stat().st_ino
    assert (device.releases / OLD / "ui" / "app.so").read_text() == "app 10"


def test_refuses_another_key(device, keys):
    make_release(device.inbox, keys[1], "0.1.0+11", FILES)
    assert refused(device)["error"] == "signature"


def test_refuses_another_namespace(device, keys):
    release(device, keys)
    sign(keys[0], device.inbox / "manifest.json", namespace="git")
    assert refused(device)["error"] == "signature"


def test_refuses_a_changed_manifest(device, keys):
    release(device, keys)
    rewrite_manifest(device.inbox, None, build=12, version="0.1.0+12")
    assert refused(device)["error"] == "signature"


def test_refuses_without_release_keys(device, keys):
    release(device, keys)
    device.signers.write_text("# no keys yet\n")
    assert refused(device)["error"] == "signature"
    device.signers.unlink()
    assert refused(device)["error"] == "signature"


def test_refuses_a_changed_tarball(device, keys):
    manifest = release(device, keys)
    tarball = device.inbox / manifest["artifact"]["name"]
    data = bytearray(tarball.read_bytes())
    data[-10] ^= 1
    tarball.write_bytes(data)
    assert refused(device)["error"] == "checksum"
    tarball.write_bytes(bytes(data) + b"more")
    assert refused(device)["error"] == "checksum"


@pytest.mark.parametrize("version", ["0.1.0+10", "0.1.0+9", "9.9.9+3"])
def test_refuses_a_build_that_is_not_newer(device, keys, version):
    release(device, keys, version)
    result = refused(device)
    assert (result["error"], result["version"]) == ("older", version)


def test_installed_build_of_a_release_without_gpi_build(device):
    (device.releases / OLD / "release.env").write_text("GPI_RELEASE=0.1.0+42-dirty\nGPI_COMMIT=aaaaaaa\n")
    assert gpi_update.installed_build(device) == 42
    (device.releases / OLD / "release.env").unlink()
    assert gpi_update.installed_build(device) == 0


def test_refuses_a_release_that_needs_a_newer_system(device, keys):
    release(device, keys, level=2)
    assert refused(device)["error"] == "needs_setup"
    device.level.unlink()  # a device set up before updates existed
    assert refused(device)["error"] == "needs_setup"


def test_refuses_without_room(device, keys, monkeypatch):
    manifest = release(device, keys)
    need = manifest["artifact"]["size"] + manifest["artifact"]["unpacked"] + gpi_update.MARGIN
    monkeypatch.setattr(shutil, "disk_usage", lambda path: shutil._ntuple_diskusage(10 * need, 9 * need + 1, need - 1))
    assert refused(device)["error"] == "disk"


def test_refuses_missing_files_and_links(device, keys, tmp_path):
    assert refused(device)["error"] == "missing"
    manifest = release(device, keys)
    tarball = device.inbox / manifest["artifact"]["name"]
    elsewhere = tmp_path / "elsewhere.tar.gz"
    tarball.rename(elsewhere)
    assert refused(device)["error"] == "missing"
    tarball.symlink_to(elsewhere)  # the service's user can't point root at other files
    assert refused(device)["error"] == "missing"


def _tarball(device, keys, entries) -> None:
    """Replace the release's tarball with one holding `entries`
    ([(TarInfo, bytes)]), with a manifest signed for it."""
    manifest = json.loads((device.inbox / "manifest.json").read_text())
    path = device.inbox / manifest["artifact"]["name"]
    with tarfile.open(path, "w:gz") as tar:
        for info, data in entries:
            info.size = len(data)
            tar.addfile(info, io.BytesIO(data))
    rewrite_manifest(
        device.inbox,
        keys[0],
        artifact_size=path.stat().st_size,
        artifact_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
        artifact_unpacked=sum(len(data) for _, data in entries),
    )


def _dir(name):
    info = tarfile.TarInfo(name)
    info.type = tarfile.DIRTYPE
    info.mode = 0o755
    return info, b""


def _link(name, target):
    info = tarfile.TarInfo(name)
    info.type = tarfile.SYMTYPE
    info.linkname = target
    return info, b""


@pytest.mark.parametrize(
    "entries",
    [
        [_dir("ui"), _dir("service"), (tarfile.TarInfo("release.env"), b"GPI_BUILD=99\n")],
        [_dir("ui"), _dir("service"), (tarfile.TarInfo("ui/../../escaped"), b"x")],
        [_dir("ui"), _dir("service"), (tarfile.TarInfo("/etc/escaped"), b"x")],
        [_dir("ui"), _dir("service"), _link("ui/out", "/etc"), (tarfile.TarInfo("ui/out/escaped"), b"x")],
        [_dir("ui"), _dir("service"), _link("ui/out", "../../../current")],
        [_dir("ui"), (tarfile.TarInfo("ui/app.so"), b"x")],  # no service/
    ],
)
def test_refuses_a_tarball_that_leaves_its_folders(device, keys, entries, tmp_path):
    release(device, keys)
    _tarball(device, keys, entries)
    assert refused(device)["error"] == "bad_package"
    assert not list(tmp_path.rglob("escaped"))


def test_refuses_more_than_the_manifest_says(device, keys):
    release(device, keys)
    _tarball(device, keys, [_dir("ui"), _dir("service"), (tarfile.TarInfo("ui/big"), b"x" * 5000)])
    rewrite_manifest(device.inbox, keys[0], artifact_unpacked=100)
    assert refused(device)["error"] == "bad_package"


@pytest.mark.parametrize(
    "changes",
    [{"product": "other"}, {"schema": 2}, {"build": "11"}, {"build": 12}, {"commit": "../x"}, {"artifact_name": "../x.tar.gz"}, {"artifact_sha256": "0"}],
)
def test_refuses_a_signed_manifest_with_bad_fields(device, keys, changes):
    release(device, keys)
    rewrite_manifest(device.inbox, keys[0], **changes)
    assert refused(device)["error"] == "bad_package"


def test_switches_back_when_the_new_release_does_not_come_up(device, keys):
    release(device, keys)
    system = FakeSystem(device, broken={"0.1.0+11"})
    assert gpi_update.Updater(device, system).install() is False
    assert os.readlink(device.current) == f"releases/{OLD}"
    assert system.restarted == 2  # into the new release and back
    assert not device.pending.exists()
    result = status(device)
    assert (result["state"], result["error"], result["version"]) == ("rolledBack", "unhealthy", "0.1.0+11")
    # The failed release is gone; the older one is still there.
    assert sorted(p.name for p in device.releases.iterdir()) == sorted([OLD, OLDER])


def test_switches_back_when_the_ui_does_not_connect(device, keys):
    release(device, keys)
    assert gpi_update.Updater(device, FakeSystem(device, ui=False)).install() is False
    assert status(device)["state"] == "rolledBack"


def test_switches_back_when_the_new_release_keeps_restarting(device, keys):
    release(device, keys)
    assert gpi_update.Updater(device, FakeSystem(device, flapping=True)).install() is False
    assert status(device)["state"] == "rolledBack"
    assert os.readlink(device.current) == f"releases/{OLD}"


def _switched_without_check(device, keys, broken=()):
    """As after a power cut right after the switch: the marker is there."""

    class PowerCut(BaseException):
        pass

    class Cut(FakeSystem):
        def restart(self):
            raise PowerCut()

    release(device, keys)
    with pytest.raises(PowerCut):
        gpi_update.Updater(device, Cut(device)).install()
    assert device.pending.exists() and device.current.resolve().name.startswith("0.1.0+11")
    assert status(device)["state"] == "restarting"
    system = FakeSystem(device, broken=broken)
    system.boot = "boot-2"
    return system


def test_confirm_after_a_power_cut_keeps_a_healthy_release(device, keys):
    system = _switched_without_check(device, keys)
    assert gpi_update.Updater(device, system).confirm() is True
    assert device.current.resolve().name.startswith("0.1.0+11")
    assert not device.pending.exists()
    assert (status(device)["state"], status(device)["boot"], system.restarted) == ("done", "boot-2", 0)


def test_confirm_after_a_power_cut_switches_back_from_a_broken_release(device, keys):
    system = _switched_without_check(device, keys, broken={"0.1.0+11"})
    assert gpi_update.Updater(device, system).confirm() is False
    assert os.readlink(device.current) == f"releases/{OLD}"
    assert (status(device)["state"], system.restarted) == ("rolledBack", 1)
    assert not device.pending.exists()


def test_confirm_without_a_marker_does_nothing(device):
    assert gpi_update.Updater(device, FakeSystem(device)).confirm() is True
    assert not device.status.exists()


def test_confirm_when_the_switch_never_happened(device, keys):
    release(device, keys)
    device.state.mkdir()
    (device.releases / "0.1.0+11-0a1b2c3-x").mkdir()
    device.pending.write_text(json.dumps({"previous": OLD, "release": "0.1.0+11-0a1b2c3-x", "version": "0.1.0+11", "build": 11}))
    assert gpi_update.Updater(device, FakeSystem(device)).confirm() is False
    assert os.readlink(device.current) == f"releases/{OLD}"
    assert (status(device)["state"], status(device)["error"]) == ("failed", "interrupted")
    assert not device.pending.exists() and not (device.releases / "0.1.0+11-0a1b2c3-x").exists()


def test_install_first_finishes_an_unconfirmed_one(device, keys):
    system = _switched_without_check(device, keys, broken={"0.1.0+11"})
    # The same release is still in the inbox: switched back, then tried
    # again, and this time it comes up.
    system.restart = lambda: system.broken.clear()
    assert gpi_update.Updater(device, system).install() is True
    assert device.current.resolve().name.startswith("0.1.0+11")
    assert status(device)["state"] == "done"


def test_an_interrupted_install_leaves_no_half_release(device, keys, monkeypatch):
    release(device, keys)

    def interrupted(*args):
        raise gpi_update.Interrupted()

    monkeypatch.setattr(gpi_update, "link_same", interrupted)
    with pytest.raises(gpi_update.Interrupted):
        gpi_update.Updater(device, FakeSystem(device)).install()
    assert (status(device)["state"], status(device)["error"]) == ("failed", "interrupted")
    assert os.readlink(device.current) == f"releases/{OLD}"
    assert sorted(p.name for p in device.releases.iterdir()) == sorted([OLD, OLDER])
    assert not device.staging.exists()


def _written(monkeypatch) -> list[tuple]:
    """Every status written from now on: (state, step, progress)."""
    seen = []
    fields = gpi_update.Updater._fields

    def record(self, error=None):
        out = fields(self, error)
        seen.append((out["state"], out["step"], out["progress"]))
        return out

    monkeypatch.setattr(gpi_update.Updater, "_fields", record)
    return seen


class Ticking(FakeSystem):
    """Time passes with every look at the clock, so progress is written."""

    def clock(self):
        self.now += gpi_update.PROGRESS_EVERY
        return self.now


def test_progress_goes_up_through_the_steps(device, keys, monkeypatch):
    release(device, keys)
    seen = _written(monkeypatch)
    assert gpi_update.Updater(device, Ticking(device)).install() is True
    states = [state for state, _, _ in seen]
    assert [s for i, s in enumerate(states) if i == 0 or states[i - 1] != s] == ["verifying", "installing", "restarting", "done"]
    steps = [step for _, step, _ in seen]
    assert [s for i, s in enumerate(steps) if i == 0 or steps[i - 1] != s] == ["copy", "unpack", "link", "restart", "check", None]
    progress = [p for _, _, p in seen]
    assert progress == sorted(progress) and progress[0] == 0.0 and progress[-1] == 1.0
    # Each step stays in its own part of the whole, and "check" never fills it.
    for state, step, p in seen[:-1]:
        start, end = gpi_update.STEPS[step]
        assert start <= p <= end and p < 1.0, (state, step, p)
    assert seen[0] == ("verifying", "copy", 0.0)
    assert ("installing", "unpack", 0.13) in seen and ("restarting", "restart", 0.69) in seen
    assert json.loads(device.status.read_text())["progress"] == 1.0


def test_progress_is_not_written_all_the_time(device, keys, monkeypatch):
    release(device, keys)
    seen = _written(monkeypatch)
    # The clock only moves in the health check's waits.
    assert gpi_update.Updater(device, FakeSystem(device)).install() is True
    before_check = [entry for entry in seen if entry[1] in ("copy", "unpack", "link", "restart")]
    assert [step for _, step, _ in before_check] == ["copy", "unpack", "link", "restart"]
    checks = [p for _, step, p in seen if step == "check"]
    assert 2 <= len(checks) <= gpi_update.HEALTH_HOLD / gpi_update.PROGRESS_EVERY + 2


def test_going_back_says_so_and_has_no_progress(device, keys, monkeypatch):
    release(device, keys)
    seen = _written(monkeypatch)
    assert gpi_update.Updater(device, FakeSystem(device, broken={"0.1.0+11"})).install() is False
    assert seen[-2:] == [("restarting", "rollback", None), ("rolledBack", None, None)]
    checks = [p for _, step, p in seen if step == "check"]
    assert max(checks) <= gpi_update.STEPS["check"][0] + 0.95 * 0.25 + 0.001


def test_a_refused_release_has_no_progress(device, keys):
    make_release(device.inbox, keys[1], "0.1.0+11", FILES)
    result = refused(device)
    assert (result["step"], result["progress"]) == (None, None)
