"""For tests of the updater: the updater and packer as modules (they are
scripts outside the package), throwaway signing keys, and small signed
releases."""

import importlib.machinery
import importlib.util
import json
import subprocess
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
NAMESPACE = "helma-release"


def _load(name: str, path: Path):
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


gpi_update = _load("gpi_update", REPO / "system" / "update" / "gpi-update")
pack_release = _load("pack_release", REPO / "scripts" / "pack_release.py")


def make_key(folder: Path, name: str = "key") -> Path:
    """A new ed25519 key without a passphrase; returns the private key's path."""
    folder.mkdir(parents=True, exist_ok=True)
    key = folder / name
    subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-C", "", "-f", str(key)], check=True)
    return key


def signer_line(key: Path) -> str:
    kind, blob = key.with_name(key.name + ".pub").read_text().split()[:2]
    return f'{NAMESPACE} namespaces="{NAMESPACE}" {kind} {blob}\n'


def sign(key: Path, manifest: Path, namespace: str = NAMESPACE):
    manifest.with_name(manifest.name + ".sig").unlink(missing_ok=True)
    subprocess.run(
        ["ssh-keygen", "-q", "-Y", "sign", "-f", str(key), "-n", namespace, str(manifest)],
        check=True,
        capture_output=True,
    )


def make_release(out: Path, key: Path, version: str, files: dict[str, str], level: int = 1, commit: str = "0a1b2c3") -> dict:
    """A signed release in `out` (manifest.json, its .sig, the tarball)
    holding `files` ({path: text}; a path under ui/ or service/gpi_service/
    or system/). Returns the manifest."""
    source = out.parent / (out.name + "-src")
    for top in ("ui", "service/gpi_service", "system"):
        (source / top).mkdir(parents=True, exist_ok=True)
    for path, text in files.items():
        target = source / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text)
    (source / "ui" / "flutter-pi").touch()
    (source / "ui" / "flutter-pi").chmod(0o755)
    parts = {
        "ui": (source / "ui", frozenset()),
        "service/gpi_service": (source / "service" / "gpi_service", frozenset({"__pycache__"})),
        "system": (source / "system", frozenset()),
    }
    manifest = pack_release.pack(out, version, commit, parts, level, 1_800_000_000)
    sign(key, out / "manifest.json")
    return manifest


def rewrite_manifest(folder: Path, key: Path | None, **changes) -> dict:
    """Change manifest.json's fields (artifact's with artifact_<name>) and,
    with a key, sign it again."""
    path = folder / "manifest.json"
    manifest = json.loads(path.read_text())
    for name, value in changes.items():
        if name.startswith("artifact_"):
            manifest["artifact"][name.removeprefix("artifact_")] = value
        else:
            manifest[name] = value
    path.write_text(json.dumps(manifest))
    if key is not None:
        sign(key, path)
    return manifest
