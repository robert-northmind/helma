#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy"]
# ///
"""Records what the learning games (and the listening timer) say, and makes
their effects and the sounds for switching on and off, into
app/assets/learn/<language>/<clip>.wav (24 kHz mono), with OpenAI's
text-to-speech (model gpt-4o-mini-tts, voice "marin").

    OPENAI_API_KEY=sk-... uv run scripts/make_learn_speech.py
    uv run scripts/make_learn_speech.py --key-file <file> --lang sv --all
    uv run scripts/make_learn_speech.py --key-file <file> --lang sv --listen

Only missing clips are recorded; --all records every clip again, --lang
keeps to one language (de, sv, en). A language costs well under a dollar.

The voice doesn't always say a letter's sound as written: now and then it
says the letter's name, another sound, the sound twice, or nothing.
--listen checks every clip with a letter's sound twice: whisper-1 writes
it down (it hears a sound said twice, or an m for an n), and gpt-audio-1.5
is asked what was said (it hears the letter's name, or a vowel hung on,
where whisper writes "L" either way). A clip either of them doesn't pass
is recorded again, up to --tries times (default 8); the ones still wrong
are listed, to be judged by ear.
The clip names are what the app asks its Speaker for
(app/lib/features/learn/domain/games.dart) and the same in every
language; what is said is written for each language on its own.
"""
import base64
import concurrent.futures
import json
import io
import os
import pathlib
import re
import sys
import time
import urllib.error
import urllib.request
import wave

import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from learn_words import GAMES, HINTS, LETTERS, NAMES  # noqa: E402

MODEL = "gpt-4o-mini-tts"
VOICE = "marin"
JUDGE = "gpt-audio-1.5"
LANGUAGE = {"de": "German", "sv": "Swedish", "en": "American English"}
# How she speaks; the same for every clip of a language.
INSTRUCTIONS = {
    "de": (
        "Sprich wie eine freundliche, warme Erzieherin im Kindergarten, die mit "
        "einem fünfjährigen Kind spricht: deutlich, ruhig und fröhlich, in klarem "
        "Hochdeutsch. Wenn ein einzelner Laut in Anführungszeichen steht, sprich "
        "nur den Laut, lang gehalten, nicht den Buchstabennamen."
    ),
    "sv": (
        "Tala som en vänlig, varm förskollärare som pratar med ett femårigt "
        "barn: tydligt, lugnt och glatt, på rikssvenska. När ett enstaka ljud "
        "står inom citattecken, säg bara ljudet, långt utdraget, inte "
        "bokstavens namn."
    ),
    "en": (
        "Speak like a warm, friendly American kindergarten teacher talking to "
        "a five-year-old: clear, calm and cheerful. When a single sound stands "
        "in quotation marks, say only that phonics sound, held long, never the "
        "letter's name. A vowel in quotation marks is the short vowel sound "
        "that begins the word after it."
    ),
}
ROOT = pathlib.Path(__file__).parent.parent / "app/assets/learn"
RATE = 24000


def _de() -> dict[str, str]:
    n = ["", "Eins", "Zwei", "Drei", "Vier", "Fünf", "Sechs", "Sieben",
         "Acht", "Neun", "Zehn", "Elf", "Zwölf"]
    low = [w.lower() for w in n]
    c = {
        "menu": "Was möchtest du spielen?",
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
    for letter, (sound, words) in LETTERS["de"].items():
        # The sound is said inside its sentence, so there is no gap.
        s = f"„{sound}“"
        own = words[0][1]
        c[f"snd_{letter}"] = f"{s} – wie {own}."
        c[f"teach_{letter}"] = f"Ein neuer Buchstabe: {s} – wie {own}."
        c[f"askl_{letter}"] = f"{s} – wie {own}. Welcher Buchstabe ist das?"
        c[f"isl_{letter}"] = f"Dieser Buchstabe klingt so: {s} – wie {own}."
        c[f"startq_{letter}"] = f"Was fängt an mit {s}?"
        for picture, said in words:
            c[f"w_{picture}"] = f"{said}."
            c[f"starts_{picture}"] = f"{said} fängt an mit {s}."
    return c


def _sv() -> dict[str, str]:
    n = ["", "ett", "två", "tre", "fyra", "fem", "sex", "sju", "åtta",
         "nio", "tio", "elva", "tolv"]
    # The numeral as a thing: "visaren pekar på trean".
    an = ["", "ettan", "tvåan", "trean", "fyran", "femman", "sexan",
          "sjuan", "åttan", "nian", "tian", "elvan", "tolvan"]
    c = {
        "menu": "Vad vill du spela?",
        "how_pick": "Välj med pilarna. Tryck sedan på A.",
        "again": "Försök en gång till.",
        "round_done": "Bra jobbat! Rundan är slut.",
        "session_done": "Det var allt för idag. Vi ses snart!",
        "count_q": "Hur många är det?",
        "more_q": "Var finns flest?",
        "track_intro": "Hoppa ända till tian! Tryck på A och slå tärningen.",
        "roll_prompt": "Tryck på A och slå tärningen.",
        "roll_1": "En etta! Gå ett steg.",
        "roll_2": "En tvåa! Gå två steg.",
        "move_1": "Ett steg till. Tryck på pilen åt höger.",
        "move_2": "Två steg till. Tryck på pilen åt höger.",
        "track_won": "Du klarade det! Du är framme vid tian.",
        "set_how": "Vrid visaren med pilarna. Tryck på A när det stämmer.",
    }
    for i in range(1, 13):
        c[f"n{i}"] = f"{n[i].capitalize()}."
        # Like German: the half hour is named by the hour it leads to.
        c[f"clock_q_{i}"] = f"Vilken klocka visar klockan {n[i]}?"
        c[f"half_q_{i}"] = f"Vilken klocka visar halv {n[i]}?"
        c[f"is_{i}"] = f"Klockan är {n[i]}."
        c[f"is_half_{i}"] = f"Klockan är halv {n[i]}."
        c[f"hour_x_{i}"] = f"Klockan {n[i]}: Den lilla visaren pekar på {an[i]}."
        c[f"half_x_{i}"] = (
            f"Halv {n[i]}: Den lilla visaren är halvvägs till {an[i]}. "
            "Den stora visaren pekar rakt ner."
        )
        c[f"set_q_{i}"] = f"Ställ klockan på {n[i]}."
        c[f"sethalf_q_{i}"] = f"Ställ klockan på halv {n[i]}."
    for i in range(1, 11):
        one = "en" if i == 1 else n[i]
        c[f"count_a_{i}"] = f"Det är {one}."
        c[f"here_{i}"] = f"Här är {one}."
        c[f"andhere_{i}"] = f"Och här är {one}."
        c[f"more_a_{i}"] = f"{n[i].capitalize()} är fler."
    for i in range(1, 10):
        c[f"next_q_{i}"] = f"Vad kommer efter {an[i]}?"
        c[f"next_a_{i}"] = f"Efter {an[i]} kommer {an[i + 1]}."
    for letter, (sound, words) in LETTERS["sv"].items():
        s = f"”{sound}”"
        own = words[0][1].lower()
        c[f"snd_{letter}"] = f"{s} – som i {own}."
        c[f"teach_{letter}"] = f"En ny bokstav: {s} – som i {own}."
        c[f"askl_{letter}"] = f"{s} – som i {own}. Vilken bokstav är det?"
        c[f"isl_{letter}"] = f"Den här bokstaven låter så här: {s} – som i {own}."
        c[f"startq_{letter}"] = f"Vad börjar på {s}?"
        for picture, said in words:
            c[f"w_{picture}"] = f"{said}."
            c[f"starts_{picture}"] = f"{said} börjar på {s}."
    return c


def _en() -> dict[str, str]:
    n = ["", "one", "two", "three", "four", "five", "six", "seven", "eight",
         "nine", "ten", "eleven", "twelve"]
    c = {
        "menu": "What would you like to play?",
        "how_pick": "Choose with the arrows. Then press A.",
        "again": "Try again.",
        "round_done": "Well done! That's the end of the round.",
        "session_done": "That's all for today. See you soon!",
        "count_q": "How many are there?",
        "more_q": "Which has more?",
        "track_intro": "Hop all the way to ten! Press A to roll the dice.",
        "roll_prompt": "Press A to roll the dice.",
        "roll_1": "One! Take one step.",
        "roll_2": "Two! Take two steps.",
        "move_1": "One more step. Press the right arrow.",
        "move_2": "Two more steps. Press the right arrow.",
        "track_won": "You made it! You're at ten.",
        "set_how": "Turn the hand with the arrows. Press A when it's right.",
    }
    for i in range(1, 13):
        c[f"n{i}"] = f"{n[i].capitalize()}."
        # The games keep a half hour as the hour it leads to (German "halb
        # drei", Swedish "halv tre"); English names the hour before: "half
        # past two".
        before = n[(i - 2) % 12 + 1]
        c[f"clock_q_{i}"] = f"Which clock shows {n[i]} o'clock?"
        c[f"half_q_{i}"] = f"Which clock shows half past {before}?"
        c[f"is_{i}"] = f"That's {n[i]} o'clock."
        c[f"is_half_{i}"] = f"That's half past {before}."
        c[f"hour_x_{i}"] = (
            f"{n[i].capitalize()} o'clock: the small hand points to the {n[i]}."
        )
        c[f"half_x_{i}"] = (
            f"Half past {before}: the small hand is halfway between the "
            f"{before} and the {n[i]}. The big hand points straight down."
        )
        c[f"set_q_{i}"] = f"Set the clock to {n[i]} o'clock."
        c[f"sethalf_q_{i}"] = f"Set the clock to half past {before}."
    for i in range(1, 11):
        c[f"count_a_{i}"] = "There is one." if i == 1 else f"There are {n[i]}."
        c[f"here_{i}"] = "Here is one." if i == 1 else f"Here are {n[i]}."
        c[f"andhere_{i}"] = (
            "And here is one." if i == 1 else f"And here are {n[i]}."
        )
        c[f"more_a_{i}"] = f"{n[i].capitalize()} is more."
    for i in range(1, 10):
        c[f"next_q_{i}"] = f"What comes after {n[i]}?"
        c[f"next_a_{i}"] = f"After {n[i]} comes {n[i + 1]}."
    for letter, (sound, words) in LETTERS["en"].items():
        s = f"“{sound}”"
        own = words[0][1].lower()
        c[f"snd_{letter}"] = f"{s}, like {own}."
        c[f"teach_{letter}"] = f"A new letter: {s}, like {own}."
        c[f"askl_{letter}"] = f"{s}, like {own}. Which letter is it?"
        c[f"isl_{letter}"] = f"This letter sounds like this: {s}, like {own}."
        c[f"startq_{letter}"] = f"What starts with {s}?"
        for picture, said in words:
            c[f"w_{picture}"] = f"{said}."
            c[f"starts_{picture}"] = f"{said} starts with {s}."
    return c


def clip_name(name: str) -> str:
    """A clip's name as its file has it: a-z, 0-9 and _ only (the service
    plays nothing else), so letters are small and å, ä, ö written out. The
    same as `clipName` in games.dart."""
    return name.lower().replace("å", "aa").replace("ä", "ae").replace("ö", "oe")


def sounds(lang: str) -> dict[str, str]:
    """Clip name → the letter whose sound the clip says."""
    out = {}
    for letter, (_, words) in LETTERS[lang].items():
        for kind in ("snd", "teach", "askl", "isl", "startq"):
            out[clip_name(f"{kind}_{letter}")] = letter
        for picture, _ in words:
            out[f"starts_{picture}"] = letter
    return out


def hints(lang: str) -> dict[str, str]:
    """Clip name → what the voice is told besides, for the clips that say
    a letter's sound and need it (HINTS in learn_words.py)."""
    return {
        name: HINTS[lang][letter]
        for name, letter in sounds(lang).items()
        if letter in HINTS[lang]
    }


# What the listening timer says (service/gpi_service/listen_timer.py):
# two minutes before the end, and at the end after the jingle.
TIMER = {
    "de": {"timer_soon": "Noch zwei Minuten!", "timer_up": "Die Zeit ist um!"},
    "sv": {"timer_soon": "Två minuter kvar!", "timer_up": "Nu är tiden slut!"},
    "en": {"timer_soon": "Two more minutes!", "timer_up": "Time's up!"},
}


def clips(lang: str) -> dict[str, str]:
    """Clip name → what is said, in [lang]."""
    c = {"de": _de, "sv": _sv, "en": _en}[lang]()
    c.update(TIMER[lang])
    for game, name in zip(GAMES, NAMES[lang]):
        c[f"g_{game}"] = name if name.endswith("?") else f"{name}."
    return {clip_name(name): text for name, text in c.items()}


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


def music_box(notes, bpm=132, volume=0.32, tail=0.5):
    """A little tune on a music box: (Hz, beat, beats) per note, beats
    from the start; each note rings on and fades, for [tail] seconds after
    the last one ends."""
    beat = 60 / bpm
    end = max(at + length for _, at, length in notes) * beat + tail
    out = np.zeros(int(RATE * end))
    for hz, at, length in notes:
        t = np.arange(int(RATE * (length * beat + 1.0))) / RATE
        tone = (
            np.sin(2 * np.pi * hz * t)
            + 0.35 * np.sin(2 * np.pi * 2 * hz * t) * np.exp(-6 * t)
            + 0.12 * np.sin(2 * np.pi * 3.01 * hz * t) * np.exp(-9 * t)
        )
        tone *= np.exp(-3.2 * t) * np.minimum(1, t * 400)
        start = int(RATE * at * beat)
        out[start : start + t.size] += tone[: out.size - start]
    fade = min(out.size, int(RATE * 0.3))
    out[-fade:] *= np.linspace(1, 0, fade)
    out /= max(1.0, np.abs(out).max())
    return (out * volume * 32767).astype(np.int16)


# Note frequencies (Hz).
C5, D5, E5, F5, G5, A5, C6, E6 = 523.3, 587.3, 659.3, 698.5, 784.0, 880.0, 1046.5, 1318.5
C4, G4 = 261.6, 392.0

EFFECTS = {
    # Switching on: a soft chord, strummed upwards. Off: slowly back down,
    # with a low note under the last one.
    "power_on": lambda: music_box(
        [(G4, 0, 1), (C5, 0.12, 1), (E5, 0.24, 1), (G5, 0.36, 2)], bpm=150, tail=0.3
    ),
    "power_off": lambda: music_box(
        [(G5, 0, 1), (E5, 0.25, 1), (C5, 0.5, 1), (C4, 0.5, 1)], bpm=130, tail=0.2
    ),
    # Two soft notes: "two more minutes".
    "timer_chime": lambda: music_box([(E6, 0, 1), (C6, 1, 2)], bpm=100, volume=0.28),
    # Winding down to rest, with a low note under the last one.
    "timer_jingle": lambda: music_box(
        [
            (G5, 0, 1), (E5, 1, 1), (C5, 2, 1),
            (A5, 3, 1), (G5, 4, 1), (E5, 5, 1),
            (F5, 6, 1), (D5, 7, 1), (G4, 7, 1),
            (C5, 8, 3), (C4, 8, 3), (E5, 8.5, 2.5),
        ]
    ),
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


def speak(key: str, text: str, lang: str, hint: str = "") -> np.ndarray:
    """[text] as samples, with the silence around it cut and the level
    evened out, so clips follow each other closely and equally loud."""
    request = urllib.request.Request(
        "https://api.openai.com/v1/audio/speech",
        data=json.dumps({
            "model": MODEL,
            "voice": VOICE,
            "input": text,
            "instructions": f"{INSTRUCTIONS[lang]} {hint}".strip(),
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


def written(key: str, samples: np.ndarray, lang: str) -> str:
    """What whisper-1 hears in [samples], as text."""
    audio = io.BytesIO()
    with wave.open(audio, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(samples.tobytes())
    mark = "----learnclip"
    fields = {"model": "whisper-1", "language": lang, "response_format": "text"}
    body = b"".join(
        f'--{mark}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode()
        for k, v in fields.items()
    ) + (
        f'--{mark}\r\nContent-Disposition: form-data; name="file"; '
        'filename="clip.wav"\r\nContent-Type: audio/wav\r\n\r\n'
    ).encode() + audio.getvalue() + f"\r\n--{mark}--\r\n".encode()
    request = urllib.request.Request(
        "https://api.openai.com/v1/audio/transcriptions",
        data=body,
        headers={
            "Authorization": f"Bearer {key}",
            "Content-Type": f"multipart/form-data; boundary={mark}",
        },
    )
    for attempt in range(6):
        try:
            return urllib.request.urlopen(request, timeout=90).read().decode().strip()
        except (urllib.error.URLError, TimeoutError) as e:
            status = getattr(e, "code", None)
            if status in (400, 401, 403) or attempt == 5:
                raise
            time.sleep(2 * (attempt + 1))
    return ""


def judged(key: str, samples: np.ndarray, lang: str, letter: str, text: str) -> bool:
    """Whether gpt-audio-1.5 hears [letter]'s sound in [samples] (a clip
    saying [text]) where [text] has it in quotation marks: once, not the
    letter's name, not with a vowel after it, and the rest all said."""
    question = (
        f"This is a {LANGUAGE[lang]} clip for a phonics game for a five-year-old. "
        f"The script is: {text}\n"
        "Where the script has a sound in quotation marks, the speaker must say the "
        f"phonics sound of the letter {letter} (the sound the word with it starts "
        "with) exactly once: not the letter's name as in the alphabet, not repeated "
        "(like 'l, l' or 'w-w-w'), with no vowel after it, and not another sound "
        "(tell n and m apart carefully). Listen carefully. Answer with JSON only: "
        '{"verdict": "sound" | "name" | "repeated" | "vowel_added" | '
        '"wrong_sound" | "missing", "rest_ok": true | false}, where rest_ok says '
        "whether the rest of the script was said correctly."
    )
    audio = io.BytesIO()
    with wave.open(audio, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(samples.tobytes())
    request = urllib.request.Request(
        "https://api.openai.com/v1/chat/completions",
        data=json.dumps({
            "model": JUDGE,
            "modalities": ["text"],
            "messages": [{"role": "user", "content": [
                {"type": "text", "text": question},
                {"type": "input_audio", "input_audio": {
                    "data": base64.b64encode(audio.getvalue()).decode(),
                    "format": "wav",
                }},
            ]}],
        }).encode(),
        headers={
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
        },
    )
    for attempt in range(6):
        try:
            reply = json.loads(urllib.request.urlopen(request, timeout=120).read())
            answer = reply["choices"][0]["message"]["content"] or ""
        except (urllib.error.URLError, TimeoutError, ValueError, KeyError) as e:
            status = getattr(e, "code", None)
            if status in (400, 401, 403, 404) or attempt == 5:
                raise
            time.sleep(2 * (attempt + 1))
            continue
        # Now and then it answers in words instead: that clip doesn't pass.
        try:
            found = json.loads(answer[answer.index("{") : answer.rindex("}") + 1])
        except ValueError:
            return False
        return found.get("verdict") == "sound" and found.get("rest_ok") is True
    return False


# How whisper writes a letter's sound where that isn't the letter alone
# or drawn out ("m", "Mmm", "Ah"): language → letter → what may stand
# there. English short vowels come out as "ah", "eh", "ih", "uh"; a short
# O is "ah" too. Not listed on purpose: letter names ("tea", "kay") and
# sounds with a vowel hung on ("nuh", "lul").
HEARD = {
    # The German E of Ente is "Äh"; the S of Sonne a buzzing "Zzz"; the W
    # (written "Vvvv") a "Vvv".
    "de": {"Z": r"ts+|z+", "E": r"e+h*|ä+h*", "S": r"s+|z+", "W": r"w+|v+"},
    "sv": {},
    "en": {
        "M": r"h?m+", "O": r"a+h+|o+h*|aw", "C": r"k|c", "E": r"e+h*",
        "W": r"w+u?h?", "Y": r"y+u?h?", "I": r"i+h*",
    },
}


def _words(text: str) -> list[str]:
    return re.sub(r"[^\w ]", " ", text).split()


def sound_heard(lang: str, letter: str, text: str, heard: str) -> bool:
    """Whether [heard] (what whisper wrote for a clip saying [text]) has
    [letter]'s sound where [text] has it in quotation marks: the letter
    alone or drawn out ("m", "Mmm", "Ah"), once. Not another letter, not
    its name ("be", "är"), not twice ("NN", as whisper writes "N, N"),
    not left out; and the sentence around it is all there. Strict: whisper
    is unsure about a bare sound, so a good clip may fail and be recorded
    again, which costs little."""
    before, _, after = re.split(r"([„“”][^„“”]+[“”])", text, maxsplit=1)
    lead, tail = _words(before), _words(after)
    got = _words(heard)
    # Whisper may split or join a word further on ("egen kott"), so the
    # sound is looked for by its place, and the rest only by its length.
    if abs(len(got) - len(lead) - len(tail) - 1) > 1 and not (
        letter == "H" and len(got) == len(lead) + len(tail)
    ):
        return False
    said = got[len(lead) :]
    if tail:
        follows = tail[0].lower()
        # A hiss runs into the next word: "Ssssom i sol".
        if said and re.fullmatch(f"{letter.lower()}{{2,}}{follows[1:]}", said[0].lower()):
            return follows[0] == letter.lower()
        if follows not in [w.lower() for w in said[:2]]:
            return False
        said = said[: [w.lower() for w in said].index(follows)]
    if len(said) > 1:
        return False
    if not said:
        return letter == "H"  # a breath, which whisper doesn't write
    one = said[0]
    if 2 <= len(one) <= 3 and one.isupper() and len(set(one)) == 1:
        return False  # "NN": the sound twice
    if len(one) > 8:
        return False  # held far too long
    shape = HEARD[lang].get(letter, f"{letter.lower()}+h*")
    return re.fullmatch(shape, one.lower()) is not None


def usual(text: str) -> float:
    """About how many seconds [text] takes to say."""
    return 0.35 + 0.085 * len(text)


def main():
    every = "--all" in sys.argv
    listen = "--listen" in sys.argv
    langs = list(INSTRUCTIONS)
    if "--lang" in sys.argv:
        langs = [sys.argv[sys.argv.index("--lang") + 1]]
    key = os.environ.get("OPENAI_API_KEY", "")
    if "--key-file" in sys.argv:
        path = sys.argv[sys.argv.index("--key-file") + 1]
        key = pathlib.Path(path).read_text().strip()
    tries = 8
    if "--tries" in sys.argv:
        tries = int(sys.argv[sys.argv.index("--tries") + 1])
    for lang in langs:
        record_language(lang, key, every)
        if listen:
            listen_to(lang, key, tries)


def record_language(lang: str, key: str, every: bool):
    out = ROOT / lang
    out.mkdir(parents=True, exist_ok=True)
    for name, make in EFFECTS.items():
        if every or not (out / f"{name}.wav").exists():
            write(out / f"{name}.wav", make())

    todo = {
        name: text
        for name, text in clips(lang).items()
        if every or not (out / f"{name}.wav").exists()
    }
    if todo:
        if not key:
            sys.exit("Set OPENAI_API_KEY, or pass --key-file <file>.")

        told = hints(lang)

        def record(item):
            # Now and then the voice swallows a clip or draws it out for
            # seconds: a clip far from the length its text suggests is
            # recorded again, and the closest try is kept.
            name, text = item
            best = None
            for _ in range(4):
                samples = speak(key, text, lang, told.get(name, ""))
                off = abs(np.log(max(len(samples), 1) / RATE / usual(text)))
                if best is None or off < best[0]:
                    best = (off, samples)
                if off < np.log(1.9):
                    break
            write(out / f"{name}.wav", best[1])

        with concurrent.futures.ThreadPoolExecutor(6) as pool:
            for done, _ in enumerate(pool.map(record, todo.items()), 1):
                if done % 50 == 0:
                    print(f"{lang} {done}/{len(todo)}", flush=True)
    wanted = set(clips(lang)) | set(EFFECTS)
    for stale in out.glob("*.wav"):
        if stale.stem not in wanted:
            stale.unlink()
    print(f"{lang}: {len(todo)} recorded, {len(wanted)} clips in {out}")


def listen_to(lang: str, key: str, tries: int = 8):
    """Has every clip with a letter's sound checked by whisper and by
    gpt-audio-1.5, and records the ones again that either doesn't pass."""
    out = ROOT / lang
    texts, told = clips(lang), hints(lang)

    def heard(samples, letter, text):
        """None if both pass, else what whisper wrote (or why it failed)."""
        written_down = written(key, samples, lang)
        if not sound_heard(lang, letter, text, written_down):
            return written_down
        if not judged(key, samples, lang, letter, text):
            return f"{written_down} (gpt-audio-1.5: not the sound)"
        return None

    def check(item):
        name, letter = item
        text = texts[name]
        with wave.open(str(out / f"{name}.wav")) as w:
            samples = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16)
        wrong = heard(samples, letter, text)
        if wrong is None:
            return None
        for again in range(1, tries + 1):
            samples = speak(key, text, lang, told.get(name, ""))
            if abs(np.log(max(len(samples), 1) / RATE / usual(text))) > np.log(1.9):
                continue
            wrong = heard(samples, letter, text)
            if wrong is None:
                write(out / f"{name}.wav", samples)
                return (name, again, None)
        return (name, tries, wrong)

    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        results = [r for r in pool.map(check, sounds(lang).items()) if r]
    fixed = [r for r in results if r[2] is None]
    print(f"{lang}: {len(sounds(lang))} clips with a sound, "
          f"{len(fixed)} recorded again, {len(results) - len(fixed)} still unsure:")
    for name, _, wrong in sorted(r for r in results if r[2] is not None):
        print(f"  {name}: {texts[name]!r} was heard as {wrong!r}")

if __name__ == "__main__":
    main()
