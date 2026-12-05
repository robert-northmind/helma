#!/usr/bin/env python3
"""Pack a Helma release for the device's updater: the tarball and the
manifest that scripts/make_release.sh signs (docs/releases.md).

    scripts/pack_release.py --ui app/build/flutter-pi/aarch64-generic \\
        --service service/gpi_service --vendor service/vendor --system system \\
        --version 0.2.0+123 --commit 0a1b2c3 --out <folder>

Writes <out>/helma-<version, + as ->.tar.gz with ui/, service/gpi_service/,
service/vendor/ and system/ (the layout scripts/deploy.sh installs), and
<out>/manifest.json:

    {"schema": 1, "product": "helma", "version": "0.2.0+123", "build": 123,
     "commit": "0a1b2c3", "system": <system/LEVEL>, "created": <UTC time>,
     "artifact": {"name", "size", "sha256", "unpacked": bytes of its files}}

The device installs a release only with a build above its own, and with a
system level it has (system/update/gpi-update). Files are owned by root in
the tarball, 0755 or 0644, in name order. Standard library only.
"""

import argparse
import gzip
import hashlib
import json
import os
import re
import sys
import tarfile
import time
from pathlib import Path

SKIP = {".DS_Store"}


def files(root: Path, skip_dirs: frozenset = frozenset()):
    """Folders and files under `root`, in name order, as relative paths."""
    for folder, dirs, names in os.walk(root):
        dirs[:] = sorted(d for d in dirs if d not in skip_dirs)
        rel = Path(folder).relative_to(root)
        yield rel, Path(folder)
        for name in sorted(names):
            if name not in SKIP and not name.startswith("._"):
                yield rel / name, Path(folder) / name


def add(tar: tarfile.TarFile, name: str, path: Path, mtime: int) -> int:
    if path.is_symlink():
        sys.exit(f"{path}: links aren't packed")
    info = tarfile.TarInfo(name)
    info.mtime = mtime
    info.uname = info.gname = "root"
    if path.is_dir():
        info.type = tarfile.DIRTYPE
        info.mode = 0o755
        tar.addfile(info)
        return 0
    info.size = path.stat().st_size
    info.mode = 0o755 if path.stat().st_mode & 0o111 else 0o644
    with open(path, "rb") as f:
        tar.addfile(info, f)
    return info.size


def pack(out: Path, version: str, commit: str, parts: dict, level: int, mtime: int) -> dict:
    """`parts`: {folder in the tarball: (source folder, folder names left
    out)}. Returns the manifest."""
    match = re.fullmatch(r"[0-9]+(\.[0-9]+){0,3}\+([0-9]+)(-dirty)?", version)
    if not match:
        sys.exit(f"version {version!r}: want <name>+<build>, e.g. 0.2.0+123")
    out.mkdir(parents=True, exist_ok=True)
    name = f"helma-{version.replace('+', '-')}.tar.gz"
    tarball = out / name
    unpacked = 0
    # mtime 0 in the gzip header: the same input gives the same bytes.
    with open(tarball, "wb") as raw, gzip.GzipFile(fileobj=raw, mode="wb", mtime=0) as zipped:
        with tarfile.open(fileobj=zipped, mode="w", format=tarfile.PAX_FORMAT) as tar:
            made = set()
            for target, (source, skip_dirs) in sorted(parts.items()):
                if not source.is_dir():
                    sys.exit(f"{source}: no such folder")
                source = source.resolve()
                above = Path(target).parts[:-1]
                for depth in range(1, len(above) + 1):
                    parent = "/".join(above[:depth])
                    if parent not in made:
                        made.add(parent)
                        add(tar, parent, source, mtime)
                for rel, path in files(source, skip_dirs):
                    unpacked += add(tar, str(Path(target) / rel), path, mtime)
    digest = hashlib.sha256()
    with open(tarball, "rb") as f:
        while chunk := f.read(1024 * 1024):
            digest.update(chunk)
    manifest = {
        "schema": 1,
        "product": "helma",
        "version": version,
        "build": int(match.group(2)),
        "commit": commit,
        "system": level,
        "created": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(mtime)),
        "artifact": {"name": name, "size": tarball.stat().st_size, "sha256": digest.hexdigest(), "unpacked": unpacked},
    }
    (out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--ui", type=Path, required=True, help="the flutter-pi bundle")
    parser.add_argument("--service", type=Path, required=True, help="service/gpi_service")
    parser.add_argument("--vendor", type=Path, help="service/vendor (telemetry libraries)")
    parser.add_argument("--system", type=Path, required=True, help="system/, with LEVEL")
    parser.add_argument("--version", required=True, help="<name>+<build>, e.g. 0.2.0+123")
    parser.add_argument("--commit", required=True)
    parser.add_argument("--time", type=int, default=int(time.time()), help="files' time, Unix seconds (the commit's)")
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    parts = {
        "ui": (args.ui, frozenset()),
        # Bytecode is the device's own business; vendor's is made for it.
        "service/gpi_service": (args.service, frozenset({"__pycache__"})),
        "system": (args.system, frozenset()),
    }
    if args.vendor:
        parts["service/vendor"] = (args.vendor, frozenset())
    level = int((args.system / "LEVEL").read_text().strip())
    manifest = pack(args.out, args.version, args.commit, parts, level, args.time)
    print(f"{manifest['artifact']['name']}: {manifest['artifact']['size']} bytes, build {manifest['build']}, system level {level}")


if __name__ == "__main__":
    main()
