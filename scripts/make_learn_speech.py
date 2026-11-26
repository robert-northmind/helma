#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy"]
# ///
"""Records what the learning games say, into
app/assets/learn/de/<clip>.wav (24 kHz mono), with OpenAI's
text-to-speech (model gpt-4o-mini-tts, voice "marin").

    OPENAI_API_KEY=sk-... uv run scripts/make_learn_speech.py
    uv run scripts/make_learn_speech.py --key-file <file> --all

Only missing clips are recorded; --all records every clip again. All of
them cost well under a dollar. The clip names are what the app asks its
Speaker for (app/lib/features/learn/domain/games.dart).
"""
import concurrent.futures
import json
import os
import pathlib
import sys
import time
import urllib.error
import urllib.request
import wave

import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from learn_words import LETTERS, NUMBERS  # noqa: E402

MODEL = "gpt-4o-mini-tts"
VOICE = "marin"
# How she speaks; the same for every clip.
INSTRUCTIONS = (
    "Sprich wie eine freundliche, warme Erzieherin im Kindergarten, die mit "
    "einem fünfjährigen Kind spricht: deutlich, ruhig und fröhlich, in klarem "
    "Hochdeutsch. Wenn ein einzelner Laut in Anführungszeichen steht, sprich "
    "nur den Laut, lang gehalten, nicht den Buchstabennamen."
)
OUT = pathlib.Path(__file__).parent.parent / "app/assets/learn/de"
RATE = 24000


def clips() -> dict[str, str]:
    """Clip name → what is said. [[ ]] holds a bare sound (phonemes)."""
    n = NUMBERS
    low = [w.lower() for w in n]
    c = {
        "menu": "Was möchtest du spielen?",
        "g_count": "Wie viele?",
        "g_track": "Zahlenweg.",
        "g_next": "Was kommt danach?",
        "g_more": "Wo sind mehr?",
        "g_clock": "Welche Uhr?",
        "g_set": "Uhr stellen.",
        "g_letters": "Buchstaben.",
        "g_first": "Womit fängt es an?",
        "how_pick": "Such mit den Pfeilen aus. Dann drück A.",
        "again": "Probier es noch einmal.",
        "round_done": "Geschafft! Die Runde ist zu Ende.",
        "session_done": "Das war's für heute. Bis bald!",
        "count_q": "Wie viele sind es?",
        "more_q": "Wo sind mehr?",
        "track_intro": "Hüpf bis zur Zehn! Drück A und würfle.",
        "roll_prompt": "Drück A und würfle.",
        "roll_1": "Eins! Geh einen Schritt.",
        "roll_2": "Zwei! Geh zwei Schritte.",
        "move_1": "Noch ein Schritt. Drück den Pfeil nach rechts.",
        "move_2": "Noch zwei Schritte. Drück den Pfeil nach rechts.",
        "track_won": "Geschafft! Du bist bei der Zehn.",
        "set_how": "Dreh den Zeiger mit den Pfeilen. Drück A, wenn es stimmt.",
    }
    for i in range(1, 13):
        c[f"n{i}"] = f"{n[i]}."
        # "ein Uhr", but "halb eins" and "auf die Eins".
        uhr = "ein" if i == 1 else low[i]
        c[f"clock_q_{i}"] = f"Welche Uhr zeigt {uhr} Uhr?"
        c[f"half_q_{i}"] = f"Welche Uhr zeigt halb {low[i]}?"
        c[f"is_{i}"] = f"Das ist {uhr} Uhr."
        c[f"is_half_{i}"] = f"Das ist halb {low[i]}."
        c[f"hour_x_{i}"] = (
            f"{uhr.capitalize()} Uhr: Der kleine Zeiger zeigt auf die {n[i]}."
        )
        c[f"half_x_{i}"] = (
            f"Halb {low[i]}: Der kleine Zeiger ist auf halbem Weg zur {n[i]}. "
            "Der große Zeiger zeigt nach unten."
        )
        c[f"set_q_{i}"] = f"Stell die Uhr auf {uhr} Uhr."
        c[f"sethalf_q_{i}"] = f"Stell die Uhr auf halb {low[i]}."
    for i in range(1, 11):
        c[f"count_a_{i}"] = "Es ist eins." if i == 1 else f"Es sind {low[i]}."
        c[f"here_{i}"] = "Hier ist eins." if i == 1 else f"Hier sind {low[i]}."
        c[f"andhere_{i}"] = (
            "Und hier ist eins." if i == 1 else f"Und hier sind {low[i]}."
        )
        c[f"more_a_{i}"] = f"{n[i]} ist mehr."
    for i in range(1, 10):
        c[f"next_q_{i}"] = f"Was kommt nach der {n[i]}?"
        c[f"next_a_{i}"] = f"Nach der {n[i]} kommt die {n[i + 1]}."
    for letter, (sound, words) in LETTERS.items():
        # The sound is said inside its sentence, so there is no gap.
        s = f"„{sound}“"
        own = words[0][1]
        c[f"snd_{letter}"] = f"{s} – wie {own}."
        c[f"teach_{letter}"] = f"Ein neuer Buchstabe: {s} – wie {own}."
        c[f"askl_{letter}"] = f"{s} – wie {own}. Welcher Buchstabe ist das?"
        c[f"isl_{letter}"] = f"Dieser Buchstabe klingt so: {s} – wie {own}."
        c[f"startq_{letter}"] = f"Was fängt an mit {s}?"
        for word, said, _ in words:
            c[f"w_{word}"] = f"{said}."
            c[f"starts_{word}"] = f"{said} fängt an mit {s}."
    return c


def tones(notes, length=0.16, decay=9.0, volume=0.35):
    """Soft bell notes (Hz), one after the other."""
    out = []
    for hz in notes:
        t = np.arange(int(RATE * length)) / RATE
        wave_ = np.sin(2 * np.pi * hz * t) + 0.3 * np.sin(4 * np.pi * hz * t)
        out.append(wave_ * np.exp(-decay * t) * np.minimum(1, t * 200))
    return (np.concatenate(out) * volume * 32767).astype(np.int16)


def rattle(knocks=7, seconds=0.7):
    """A die tumbling: short knocks, closer together at first."""
    rng = np.random.default_rng(3)
    out = np.zeros(int(RATE * seconds))
    for k in range(knocks):
        start = int(RATE * seconds * (k / knocks) ** 1.4)
        t = np.arange(int(RATE * 0.05)) / RATE
        knock = rng.standard_normal(t.size) * np.exp(-90 * t)
        knock += np.sin(2 * np.pi * (500 + 80 * k) * t) * np.exp(-60 * t)
        out[start : start + t.size] += knock[: out.size - start] * 0.5
    return (np.clip(out, -1, 1) * 0.4 * 32767).astype(np.int16)


EFFECTS = {
    "fx_start": lambda: tones([523, 659, 784], length=0.14),
    "fx_right": lambda: tones([784, 1047], length=0.18),
    "fx_wrong": lambda: tones([262], length=0.22, decay=14, volume=0.25),
    "fx_done": lambda: tones([523, 659, 784, 1047], length=0.2, decay=6),
    "fx_roll": lambda: rattle(),
}


def write(path, samples):
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(samples.tobytes())


def speak(key: str, text: str) -> np.ndarray:
    """[text] as samples, with the silence around it cut and the level
    evened out, so clips follow each other closely and equally loud."""
    request = urllib.request.Request(
        "https://api.openai.com/v1/audio/speech",
        data=json.dumps({
            "model": MODEL,
            "voice": VOICE,
            "input": text,
            "instructions": INSTRUCTIONS,
            "response_format": "pcm",  # 24 kHz, 16 bit, mono
        }).encode(),
        headers={
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
        },
    )
    for attempt in range(6):
        try:
            raw = urllib.request.urlopen(request, timeout=90).read()
            break
        except (urllib.error.URLError, TimeoutError) as e:
            status = getattr(e, "code", None)
            if status in (400, 401, 403) or attempt == 5:
                raise
            time.sleep(2 * (attempt + 1))
    samples = np.frombuffer(raw[: len(raw) // 2 * 2], dtype=np.int16)
    loud = np.flatnonzero(np.abs(samples) > 400)
    if loud.size:
        start = max(0, loud[0] - RATE // 25)
        samples = samples[start : loud[-1] + RATE // 6]
        samples = (samples * (0.8 * 32767 / np.abs(samples).max())).astype(
            np.int16
        )
    return samples


def usual(text: str) -> float:
    """About how many seconds [text] takes to say."""
    return 0.35 + 0.085 * len(text)


def main():
    every = "--all" in sys.argv
    OUT.mkdir(parents=True, exist_ok=True)
    for name, make in EFFECTS.items():
        if every or not (OUT / f"{name}.wav").exists():
            write(OUT / f"{name}.wav", make())

    todo = {
        name: text
        for name, text in clips().items()
        if every or not (OUT / f"{name}.wav").exists()
    }
    if todo:
        key = os.environ.get("OPENAI_API_KEY", "")
        if "--key-file" in sys.argv:
            path = sys.argv[sys.argv.index("--key-file") + 1]
            key = pathlib.Path(path).read_text().strip()
        if not key:
            sys.exit("Set OPENAI_API_KEY, or pass --key-file <file>.")

        def record(item):
            # Now and then the voice swallows a clip or draws it out for
            # seconds: a clip far from the length its text suggests is
            # recorded again, and the closest try is kept.
            name, text = item
            best = None
            for _ in range(4):
                samples = speak(key, text)
                off = abs(np.log(max(len(samples), 1) / RATE / usual(text)))
                if best is None or off < best[0]:
                    best = (off, samples)
                if off < np.log(1.9):
                    break
            write(OUT / f"{name}.wav", best[1])

        with concurrent.futures.ThreadPoolExecutor(6) as pool:
            for done, _ in enumerate(pool.map(record, todo.items()), 1):
                if done % 50 == 0:
                    print(f"{done}/{len(todo)}", flush=True)
    wanted = set(clips()) | set(EFFECTS)
    for stale in OUT.glob("*.wav"):
        if stale.stem not in wanted:
            stale.unlink()
    print(f"{len(todo)} recorded, {len(wanted)} clips in {OUT}")


if __name__ == "__main__":
    main()
