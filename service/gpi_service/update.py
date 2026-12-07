"""Software update for Parent mode → Software update (docs/releases.md).

New versions are GitHub releases of the repository in system/update/repo,
made by scripts/make_release.sh: a tarball, `manifest.json` (version,
build, the tarball's SHA-256) and `manifest.json.sig`. This service only
looks and downloads; it runs as `gpi` and can't install anything. The
install is the root updater's (system/update/gpi-update, started as
gpi-update.service), which trusts nothing from here: it checks the
signature, the checksum and the build itself. The check here only saves a
big download that would be refused anyway.

Nothing happens by itself: `check` runs when the screen opens or a parent
asks, `install` when a parent says so.

    check     the repository's newest releases -> the one with the highest
              build whose manifest is signed by a release key; newer than
              this one: `available`
    install   downloads the tarball into the inbox (`downloading`, with
              progress), then starts the updater and follows its
              status.json: verifying -> installing -> restarting. The
              updater restarts this service; the next one picks the
              result up (`notice`) until the UI has shown it (`seen`).

Settings in <data>/update.env, all optional (config/update.env.example):
GPI_UPDATE_REPO (another repository), GPI_UPDATE_API (another API base,
e.g. a local stand-in for testing), GPI_UPDATE_TOKEN (a read-only token
while the repository is private) and GPI_UPDATE_PRERELEASE=1 (also take
prereleases, for testing). The token is only sent to GitHub's API, never
on to where a download redirects, and never logged.

state(): {state, version, available, progress, step, error, notice}
    state      idle | checking | upToDate | available | needsSetup |
               downloading | verifying | installing | restarting | failed
    version    the running release ("0.2.0+123"), or null
    available  {version, size, notes} | null: the release found (also
               while it installs, and with needsSetup: it needs
               scripts/setup_device.sh run again first)
    progress   0..1: of the download while downloading; of the whole
               install while the updater runs (null from an updater that
               doesn't say); else null
    step       what the updater is doing: copy (verifying) | unpack | link
               (installing) | restart | check (the new release has to
               prove healthy) | rollback (restarting; it didn't, and the
               release before comes back) | null
    error      with failed: offline (GitHub not reached) | unreachable
               (GitHub said no: no such repository, or a missing or bad
               token) | signature | power (under-voltage: charge first) |
               disk | checksum | needs_setup | bad_package | older |
               missing | interrupted | failed
    notice     {result: done | rolledBack | failed, version, error} | null:
               how the last install ended, until `seen`
"""

import asyncio
import hashlib
import json
import logging
import os
import re
import shutil
from collections.abc import Awaitable, Callable
from contextlib import asynccontextmanager
from pathlib import Path
from urllib.parse import urljoin, urlsplit

import aiohttp

from . import device
from .listen_timer import boot_id
from .telemetry import TELEMETRY

log = logging.getLogger(__name__)

API = "https://api.github.com"
UNIT = "gpi-update.service"
SOURCE = Path(__file__).resolve().parents[2] / "system" / "update"  # in the release
SIGNERS = Path("/etc/gpi/release-signers")
LEVEL = Path("/etc/gpi/system-level")
STATUS = Path("/opt/gpi/update/status.json")
NAMESPACE = "helma-release"
LOOK_AT = 3  # newest releases whose manifests are read
MAX_MANIFEST = 64 * 1024  # bytes
MAX_SIGNATURE = 16 * 1024
MAX_NOTES = 600  # characters of a release's text shown
MARGIN = 50 * 1024**2  # bytes free after an install
START_TIMEOUT = 30.0  # s for the updater to write its first status
POLL = 1.0  # s between looks at the updater's status
FOLLOW_TIMEOUT = 1200.0  # s: the updater's own limit is shorter

IN_FLIGHT = ("verifying", "installing", "restarting")
RESULTS = ("done", "rolledBack", "failed")

_REPO = re.compile(r"^[A-Za-z0-9_.-]{1,100}/[A-Za-z0-9_.-]{1,100}$")
_VERSION = re.compile(r"^[0-9]+(\.[0-9]+){0,3}\+([0-9]+)(-dirty)?$")
_ARTIFACT = re.compile(r"^helma-[0-9A-Za-z._-]{1,80}\.tar\.gz$")
_SHA256 = re.compile(r"^[0-9a-f]{64}$")


class Failed(Exception):
    """`code`: state()'s error."""

    def __init__(self, code: str, message: str = ""):
        super().__init__(message or code)
        self.code = code


def read_env(path: Path) -> dict[str, str]:
    """KEY=value lines; # comments and anything else are skipped."""
    try:
        lines = path.read_text().splitlines()
    except OSError:
        return {}
    out = {}
    for line in lines:
        key, sep, value = line.strip().partition("=")
        if sep and key and not key.startswith("#"):
            out[key.strip()] = value.strip()
    return out


def build_of(version: str | None) -> int:
    """123 from "0.2.0+123" (or "...-dirty"); 0 when there is none."""
    match = _VERSION.match(version or "")
    return int(match.group(2)) if match else 0


def _number(path: Path) -> int:
    try:
        return int(path.read_text().strip())
    except (OSError, ValueError):
        return 0


async def _verify(manifest: Path, signature: Path, signers: Path) -> bool:
    """As the updater does: a release key's signature over the manifest."""
    try:
        with open(manifest, "rb") as stdin:
            process = await asyncio.create_subprocess_exec(
                "ssh-keygen", "-Y", "verify", "-f", str(signers), "-I", NAMESPACE, "-n", NAMESPACE, "-s", str(signature),
                stdin=stdin,
                stdout=asyncio.subprocess.DEVNULL,
                stderr=asyncio.subprocess.DEVNULL,
            )
            return await process.wait() == 0
    except OSError:
        return False


async def _start_updater() -> bool:
    try:
        process = await asyncio.create_subprocess_exec(
            "systemctl", "--no-block", "start", UNIT,
            stdout=asyncio.subprocess.DEVNULL,
            stderr=asyncio.subprocess.DEVNULL,
        )
        return await process.wait() == 0
    except OSError:
        return False


async def _power() -> str | None:
    return device.power(await device._run("vcgencmd", "get_throttled"))


class Updates:
    def __init__(
        self,
        data: Path,
        changed: Callable[[], None],
        *,
        version: str | None = None,
        busy: Callable[[bool], None] = lambda on: None,
        api: str = API,
        source: Path = SOURCE,
        signers: Path = SIGNERS,
        level: Path = LEVEL,
        status: Path = STATUS,
        start_updater: Callable[[], Awaitable[bool]] = _start_updater,
        power: Callable[[], Awaitable[str | None]] = _power,
        boot: str | None = None,
        poll: float = POLL,
    ):
        """`data`: the service's data directory. `changed`: state() differs
        now. `busy`: an install runs (keep the screen on) or ended."""
        self.dir = data / "update"
        self.inbox = self.dir / "inbox"
        self.config = data / "update.env"
        self.changed = changed
        self.version = version if version is not None else os.environ.get("GPI_RELEASE") or None
        self.build = build_of(self.version)
        self._tell_busy = busy
        self._busy = False
        self.api = api.rstrip("/")
        self.source = source
        self.signers = signers
        self.level = level
        self.status_file = status
        self.start_updater = start_updater
        self.power = power
        self.boot = boot_id() if boot is None else boot
        self.poll = poll

        self.phase = "idle"
        self.error: str | None = None
        self.progress: float | None = None
        self.step: str | None = None  # the updater's, with its progress
        self.install_progress: float | None = None
        self.found: dict | None = None  # {version, build, size, notes, name, sha256, unpacked, url}
        self.notice: dict | None = None
        self._task: asyncio.Task | None = None

    # -- what the UI sees

    def state(self) -> dict:
        found = self.found
        return {
            "state": self.phase,
            "version": self.version,
            "available": found and {"version": found["version"], "size": found["size"], "notes": found["notes"]},
            "progress": self.progress if self.phase == "downloading" else self.install_progress if self.phase in IN_FLIGHT else None,
            "step": self.step if self.phase in IN_FLIGHT else None,
            "error": self.error if self.phase == "failed" else None,
            "notice": self.notice,
        }

    def _set(self, phase: str, error: str | None = None):
        if (phase, error) != (self.phase, self.error):
            self.phase, self.error = phase, error
            self.changed()

    def busy(self, on: bool):
        if on != self._busy:
            self._busy = on
            self._tell_busy(on)

    @property
    def running(self) -> bool:
        return self._task is not None and not self._task.done()

    # -- at start: an install that restarted this service, or its result

    def start(self):
        """Pick up what the updater did around this start."""
        status = self._status()
        if status is None:
            return
        state = status.get("state")
        if state == "restarting" or (state in IN_FLIGHT and status.get("boot") == self.boot):
            # Mid-install (this is the restart), or the boot after a power
            # cut, where gpi-update-confirm finishes it.
            self.found = {"version": status.get("version"), "size": None, "notes": ""}
            self._mirror(state, status)
            self.busy(True)
            self._task = asyncio.create_task(self._follow(status.get("id"), started=True))
        elif state in IN_FLIGHT:
            # It never got to the switch and the device went off meanwhile.
            self._result({**status, "state": "failed", "error": "interrupted"})
        else:
            self._result(status)

    async def close(self):
        if self._task is not None:
            self._task.cancel()
            await asyncio.gather(self._task, return_exceptions=True)

    def seen(self):
        """The UI showed the notice."""
        if self.notice is None:
            return
        self.dir.mkdir(parents=True, exist_ok=True)
        (self.dir / "seen").write_text(self.notice["id"])
        self.notice = None
        self.changed()

    def _status(self) -> dict | None:
        try:
            status = json.loads(self.status_file.read_text())
        except (OSError, ValueError):
            return None
        return status if isinstance(status, dict) else None

    def _result(self, status: dict):
        """A finished install: the notice, unless the UI has shown it."""
        if status.get("state") not in RESULTS:
            return
        self._clear_inbox()
        seen = None
        try:
            seen = (self.dir / "seen").read_text().strip()
        except OSError:
            pass
        ident = str(status.get("id"))
        if ident != seen:
            self.notice = {
                "id": ident,
                "result": status["state"],
                "version": status.get("version"),
                "error": status.get("error"),
            }

    def _clear_inbox(self):
        shutil.rmtree(self.inbox, ignore_errors=True)

    # -- check

    def check(self) -> bool:
        """Look for a newer release; False while something else runs."""
        if self.running:
            return False
        self.found = None
        self._set("checking")
        self._task = asyncio.create_task(self._guard(self._check()))
        return True

    async def _guard(self, work: Awaitable[None]):
        try:
            await work
        except Failed as failed:
            log.warning("update: %s", failed)
            self._set("failed", failed.code)
        except (aiohttp.ClientError, TimeoutError, OSError) as err:
            log.warning("update: %s: %s", type(err).__name__, err)
            self._set("failed", "offline")
        except asyncio.CancelledError:
            raise
        except Exception:
            log.exception("update failed")
            self._set("failed", "failed")

    def _settings(self) -> tuple[str, dict, bool]:
        """The repository, the headers for GitHub's API, and whether
        prereleases count."""
        env = read_env(self.config)
        repo = env.get("GPI_UPDATE_REPO") or ""
        if not repo:
            try:
                repo = (self.source / "repo").read_text().strip()
            except OSError:
                pass
        if not _REPO.match(repo):
            raise Failed("unreachable", "no repository to update from")
        headers = {"X-GitHub-Api-Version": "2022-11-28", "User-Agent": "helma-updater"}
        if env.get("GPI_UPDATE_TOKEN"):
            headers["Authorization"] = f"Bearer {env['GPI_UPDATE_TOKEN']}"
        return repo, headers, env.get("GPI_UPDATE_PRERELEASE") == "1"

    @asynccontextmanager
    async def _get(self, session: aiohttp.ClientSession, url: str, headers: dict, accept: str):
        """GET that follows redirects itself: the token stays with the
        host it was meant for (a download redirects to a file server)."""
        headers = {**headers, "Accept": accept}
        for _ in range(4):
            response = await session.get(url, headers=headers, allow_redirects=False)
            location = response.headers.get("Location")
            if response.status in (301, 302, 303, 307, 308) and location:
                response.release()
                target = urljoin(url, location)
                if urlsplit(target).netloc != urlsplit(url).netloc:
                    headers = {k: v for k, v in headers.items() if k != "Authorization"}
                url = target
                continue
            try:
                if response.status != 200:
                    raise Failed("unreachable", f"GitHub answered {response.status}")
                yield response
            finally:
                response.release()
            return
        raise Failed("unreachable", "too many redirects")

    async def _fetch(self, session, url: str, headers: dict, limit: int) -> bytes:
        async with self._get(session, url, headers, "application/octet-stream") as response:
            data = b""
            async for chunk in response.content.iter_chunked(16 * 1024):
                data += chunk
                if len(data) > limit:
                    raise Failed("bad_package", "a release file is too big")
            return data

    def _session(self) -> aiohttp.ClientSession:
        return aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=None, sock_connect=15, sock_read=30))

    async def _check(self):
        if not self.signers.is_file():
            # Set up before updates existed: nothing could be installed.
            raise Failed("needs_setup", "no release keys on this device")
        repo, headers, prereleases = self._settings()
        async with self._session() as session:
            api = (read_env(self.config).get("GPI_UPDATE_API") or self.api).rstrip("/")
            url = f"{api}/repos/{repo}/releases?per_page=10"
            async with self._get(session, url, headers, "application/vnd.github+json") as response:
                releases = await response.json()
            best, refused = None, None
            for release in self._candidates(releases, prereleases):
                try:
                    found = await self._read(session, headers, release)
                except Failed as failed:
                    log.warning("update: release %s: %s", release.get("tag_name"), failed)
                    refused = refused or failed
                    continue
                if best is None or found["build"] > best["build"]:
                    best = found
        if best is None and refused is not None:
            raise refused
        if best is None or best["build"] <= self.build:
            self._clear_inbox()
            self._set("upToDate")
            return
        self.inbox.mkdir(parents=True, exist_ok=True)
        (self.inbox / "manifest.json").write_bytes(best.pop("manifest"))
        (self.inbox / "manifest.json.sig").write_bytes(best.pop("signature"))
        for other in self.inbox.iterdir():  # an older download
            if other.name not in ("manifest.json", "manifest.json.sig", best["name"]):
                other.unlink(missing_ok=True)
        self.found = best
        log.info("update: %s is available", best["version"])
        self._set("needsSetup" if best["system"] > _number(self.level) else "available")

    def _candidates(self, releases, prereleases: bool) -> list[dict]:
        """The newest LOOK_AT published releases that have a manifest."""
        out = []
        for release in releases if isinstance(releases, list) else []:
            if not isinstance(release, dict) or release.get("draft"):
                continue
            if release.get("prerelease") and not prereleases:
                continue
            assets = {a.get("name"): a for a in release.get("assets") or [] if isinstance(a, dict)}
            if "manifest.json" in assets and "manifest.json.sig" in assets:
                out.append({**release, "assets": assets})
        return out[:LOOK_AT]

    async def _read(self, session, headers: dict, release: dict) -> dict:
        """A release's manifest, if a release key signed it."""
        assets = release["assets"]
        manifest = await self._fetch(session, assets["manifest.json"]["url"], headers, MAX_MANIFEST)
        signature = await self._fetch(session, assets["manifest.json.sig"]["url"], headers, MAX_SIGNATURE)
        scratch = self.dir / "check"
        shutil.rmtree(scratch, ignore_errors=True)
        scratch.mkdir(parents=True)
        try:
            (scratch / "manifest.json").write_bytes(manifest)
            (scratch / "manifest.json.sig").write_bytes(signature)
            if not await _verify(scratch / "manifest.json", scratch / "manifest.json.sig", self.signers):
                raise Failed("signature", "not signed by a release key")
        finally:
            shutil.rmtree(scratch, ignore_errors=True)
        try:
            m = json.loads(manifest)
            artifact = m["artifact"]
            found = {
                "version": m["version"],
                "build": m["build"],
                "system": m["system"],
                "name": artifact["name"],
                "size": artifact["size"],
                "sha256": artifact["sha256"],
                "unpacked": artifact["unpacked"],
            }
            numbers = (found["build"], found["system"], found["size"], found["unpacked"])
            if any(isinstance(n, bool) or not isinstance(n, int) or n < 0 for n in numbers):
                raise ValueError("a number is missing")
            # The name becomes a file name here.
            if not _ARTIFACT.match(found["name"]) or not _SHA256.match(found["sha256"]):
                raise ValueError("unexpected artifact")
            if build_of(found["version"]) != found["build"]:
                raise ValueError("version and build differ")
            found["url"] = assets[found["name"]]["url"]
        except (ValueError, KeyError, TypeError) as err:
            raise Failed("bad_package", f"manifest: {err}") from None
        notes = release.get("body")
        notes = notes.strip() if isinstance(notes, str) else ""
        found["notes"] = notes if len(notes) <= MAX_NOTES else notes[:MAX_NOTES].rstrip() + "…"
        return {**found, "manifest": manifest, "signature": signature}

    # -- install

    def install(self) -> bool:
        """Download the release found and hand it to the updater; False
        when none is available."""
        if self.running or self.phase != "available" or self.found is None:
            return False
        self.progress = 0.0
        self._set("downloading")
        self.busy(True)
        self._task = asyncio.create_task(self._installing())
        return True

    async def cancel(self):
        """Stop a download (the screen closed). Once the updater runs,
        nothing stops it."""
        if self.phase != "downloading" or self._task is None:
            return
        self._task.cancel()
        await asyncio.gather(self._task, return_exceptions=True)
        if self.phase == "downloading":  # not handed over in the meantime
            self._set("available")

    async def _installing(self):
        try:
            await self._guard(self._install())
        finally:
            if self.phase not in IN_FLIGHT:
                self.busy(False)

    async def _install(self):
        found = self.found
        if await self.power() == "low":
            raise Failed("power", "under-voltage: not installing on an empty battery")
        target = self.inbox / found["name"]
        done = target.stat().st_size if target.is_file() else 0  # from an earlier try
        need = found["size"] * 2 - done + found["unpacked"] + MARGIN
        if shutil.disk_usage(self.dir).free < need:
            raise Failed("disk", f"needs {need} bytes free")
        if done != found["size"] or await asyncio.to_thread(_sha256, target) != found["sha256"]:
            await self._download(found, target)
        self.progress = None
        self.step = self.install_progress = None
        before = (self._status() or {}).get("id")
        self._set("verifying")
        if not await self.start_updater():
            raise Failed("needs_setup", "couldn't start the updater")
        await self._follow(before)

    async def _download(self, found: dict, target: Path):
        _, headers, _ = self._settings()
        part = target.with_name(target.name + ".part")
        digest = hashlib.sha256()
        size = 0
        shown = 0
        try:
            async with self._session() as session, self._get(session, found["url"], headers, "application/octet-stream") as response:
                with open(part, "wb") as f:
                    async for chunk in response.content.iter_chunked(256 * 1024):
                        size += len(chunk)
                        if size > found["size"]:
                            raise Failed("checksum", "the download is bigger than the manifest says")
                        digest.update(chunk)
                        await asyncio.to_thread(f.write, chunk)
                        self.progress = size / found["size"] if found["size"] else 1.0
                        if int(self.progress * 100) != shown:  # tell the UI once per percent
                            shown = int(self.progress * 100)
                            self.changed()
            if size != found["size"] or digest.hexdigest() != found["sha256"]:
                raise Failed("checksum", "the download isn't the file the manifest names")
            os.replace(part, target)
        finally:
            part.unlink(missing_ok=True)

    async def _follow(self, before: str | None, started: bool = False):
        """Mirror the updater's status until it ends. `before`: the id of
        the status that was there before it started (with `started`: its
        own)."""
        loop = asyncio.get_running_loop()
        deadline = loop.time() + FOLLOW_TIMEOUT
        begun = loop.time()
        try:
            while loop.time() < deadline:
                status = self._status() or {}
                state = status.get("state")
                if started or status.get("id") != before:
                    started = True
                    if state in RESULTS:
                        self._finish(status)
                        return
                    if state in IN_FLIGHT:
                        self._mirror(state, status)
                elif loop.time() - begun > START_TIMEOUT:
                    raise Failed("failed", "the updater didn't start")
                await asyncio.sleep(self.poll)
            raise Failed("failed", "the updater didn't finish")
        except Failed as failed:
            self.busy(False)
            log.warning("update: %s", failed)
            self._set("failed", failed.code)

    def _mirror(self, state: str, status: dict):
        """The updater's state, step and progress, as far as it says."""
        step = status.get("step")
        progress = status.get("progress")
        step = step if isinstance(step, str) else None
        progress = min(max(float(progress), 0.0), 1.0) if isinstance(progress, (int, float)) and not isinstance(progress, bool) else None
        if (state, step, progress) != (self.phase, self.step, self.install_progress):
            self.phase, self.error = state, None
            self.step, self.install_progress = step, progress
            self.changed()

    def _finish(self, status: dict):
        self.busy(False)
        result = status["state"]
        log.info("update: %s %s (%s)", status.get("version"), result, status.get("error"))
        TELEMETRY.count("gpi.update.installs", attributes={"result": result}, unit="{install}", description="Installs of a release from Settings")
        self._result(status)
        self.found = None
        self.phase, self.error = "idle", None
        self.step = self.install_progress = None
        self.changed()


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        while chunk := f.read(1024 * 1024):
            digest.update(chunk)
    return digest.hexdigest()
