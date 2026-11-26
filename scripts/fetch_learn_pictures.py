#!/usr/bin/env python3
"""Fetches the learning games' pictures from OpenMoji (CC BY-SA 4.0) into
app/assets/learn/pictures/<word>.png, 192 px (macOS: uses `sips`).

    python3 scripts/fetch_learn_pictures.py
"""
import pathlib
import subprocess
import sys
import urllib.request

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from learn_words import LETTERS  # noqa: E402

BASE = "https://raw.githubusercontent.com/hfg-gmuend/openmoji/master/color/618x618"
out = pathlib.Path(__file__).parent.parent / "app/assets/learn/pictures"
out.mkdir(parents=True, exist_ok=True)

failed = []
for _, words in LETTERS.values():
    for word, _, code in words:
        target = out / f"{word}.png"
        if target.exists():
            continue
        try:
            urllib.request.urlretrieve(f"{BASE}/{code}.png", target)
            subprocess.run(["sips", "-Z", "192", str(target)], check=True,
                           capture_output=True)
        except Exception as e:  # noqa: BLE001
            target.unlink(missing_ok=True)
            failed.append(f"{word} ({code}): {e}")
print(f"{len(list(out.glob('*.png')))} pictures in {out}")
for f in failed:
    print("FAILED", f)
sys.exit(1 if failed else 0)
