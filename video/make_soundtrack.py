#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy", "scipy"]
# ///
"""Makes the film's soundtrack, build/soundtrack.wav: an original synth
track at 120 BPM in C minor (drum machine with a gated snare, a pulsing
bass, an arpeggio, pads and a brass stab), written here as code, plus a
click for every button press in timeline.js.

    uv run video/make_soundtrack.py
"""
import json
import pathlib
import wave

import numpy as np
from scipy import signal

HERE = pathlib.Path(__file__).parent
SR = 44100
TIMELINE = json.loads((HERE / "timeline.js").read_text().split("=", 1)[1].rstrip().rstrip(";"))
LENGTH = TIMELINE["length"]
BEAT = 60 / TIMELINE["bpm"]
BAR = 4 * BEAT
STEP = BEAT / 4
N = int(SR * (LENGTH + 0.5))
rng = np.random.default_rng(1984)


def hz(note: int) -> float:
    return 440.0 * 2 ** ((note - 69) / 12)


def lowpass(x, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, cutoff, fs=SR, output="sos"), x)


def highpass(x, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, cutoff, btype="high", fs=SR, output="sos"), x)


def saw(freq, n, detune=0.0, phase=0.0):
    t = np.arange(n) / SR
    return signal.sawtooth(2 * np.pi * freq * (1 + detune) * t + phase)


def env(n, attack, decay, sustain=0.0, release=0.0):
    """Attack and decay in seconds over n samples, to `sustain`, then out."""
    t = np.arange(n) / SR
    e = np.where(t < attack, t / max(attack, 1e-6), sustain + (1 - sustain) * np.exp(-(t - attack) / max(decay, 1e-6)))
    if release:
        tail = int(release * SR)
        e[-tail:] *= np.linspace(1, 0, tail)
    return e


class Track:
    def __init__(self):
        self.buf = np.zeros(N)

    def add(self, t, x, gain=1.0):
        i = int(t * SR)
        if i >= N or i < 0:
            return
        x = x[: N - i]
        self.buf[i : i + len(x)] += x * gain


def kick():
    n = int(0.32 * SR)
    t = np.arange(n) / SR
    f = 46 + 120 * np.exp(-t / 0.028)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.11)
    click = highpass(rng.standard_normal(n), 3000) * np.exp(-t / 0.004) * 0.25
    return np.tanh((body + click) * 1.6)


def snare():
    """A snare with the 80s gated reverb: a loud flat tail, cut off."""
    n = int(0.34 * SR)
    t = np.arange(n) / SR
    crack = highpass(rng.standard_normal(n), 1400) * np.exp(-t / 0.05)
    tone = np.sin(2 * np.pi * 185 * t) * np.exp(-t / 0.06) * 0.7
    room = lowpass(highpass(rng.standard_normal(n), 500), 6500)
    gate = np.where(t < 0.2, 0.42, 0.42 * np.exp(-(t - 0.2) / 0.012))
    return np.tanh((crack + tone + room * gate) * 1.2)


def hat(length=0.035):
    n = int(0.3 * SR)
    t = np.arange(n) / SR
    return highpass(rng.standard_normal(n), 8000, 4) * np.exp(-t / length)


def clap_click():
    """The handheld's button: a soft plastic tick."""
    n = int(0.05 * SR)
    t = np.arange(n) / SR
    return (np.sin(2 * np.pi * 2100 * t) * np.exp(-t / 0.004) + highpass(rng.standard_normal(n), 4000) * np.exp(-t / 0.003) * 0.6)


def bass_note(note, dur):
    n = int(dur * SR)
    x = saw(hz(note), n) * 0.6 + signal.square(2 * np.pi * hz(note - 12) * np.arange(n) / SR) * 0.4
    e = env(n, 0.003, 0.09, 0.25, 0.01)
    # A filter that closes over the note: the "pluck" of a sequenced bass.
    out = np.zeros(n)
    for k, cut in enumerate((1400, 800, 420)):
        seg = slice(k * n // 3, (k + 1) * n // 3 if k < 2 else n)
        out[seg] = lowpass(x, cut)[seg]
    return out * e


def pluck(note, dur=0.22, bright=3800):
    n = int(dur * SR)
    x = saw(hz(note), n, 0.004) + saw(hz(note), n, -0.004) + signal.square(2 * np.pi * hz(note) * np.arange(n) / SR) * 0.5
    return lowpass(x, bright) * env(n, 0.002, 0.07, 0.0, 0.01) * 0.3


def pad(notes, dur, cutoff=1500, attack=0.6):
    n = int(dur * SR)
    x = np.zeros(n)
    for note in notes:
        for d in (-0.006, 0.0, 0.007):
            x += saw(hz(note), n, d, rng.uniform(0, 6.28))
    t = np.arange(n) / SR
    e = np.minimum(1, t / attack) * np.minimum(1, (dur - t) / 0.35).clip(0)
    lfo = 1 + 0.25 * np.sin(2 * np.pi * 0.25 * t)
    return lowpass(x, cutoff) * e * lfo / (3 * len(notes))


def brass(notes, dur):
    n = int(dur * SR)
    x = np.zeros(n)
    for note in notes:
        for d in (-0.008, 0.0, 0.009):
            x += saw(hz(note), n, d)
    return lowpass(x, 2600) * env(n, 0.012, 0.16, 0.5, 0.05) / (2 * len(notes))


def riser(dur):
    """Noise that opens up: darker bands fade into brighter ones."""
    n = int(dur * SR)
    x = np.linspace(0, 1, n)
    noise = rng.standard_normal(n)
    cuts = (500, 1500, 4000, 9000, 16000)
    out = np.zeros(n)
    for k, cut in enumerate(cuts):
        centre = k / (len(cuts) - 1)
        out += lowpass(noise, cut) * np.clip(1 - np.abs(x - centre) * (len(cuts) - 1), 0, 1)
    return out * x**2


def impact():
    n = int(2.4 * SR)
    t = np.arange(n) / SR
    boom = np.sin(2 * np.pi * np.cumsum(38 + 60 * np.exp(-t / 0.08)) / SR) * np.exp(-t / 0.6)
    crash = highpass(rng.standard_normal(n), 3500) * np.exp(-t / 0.7) * 0.35
    return boom + crash


def reverb(x, seconds=1.6, wet=1.0):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    ir = rng.standard_normal(n) * np.exp(-t / (seconds / 5))
    ir = lowpass(ir, 5000)
    ir /= np.sqrt(np.sum(ir**2))
    return signal.fftconvolve(x, ir)[: len(x)] * wet


def delay(x, time, feedback=0.42, taps=5):
    out = np.zeros(len(x))
    d = int(time * SR)
    for k in range(1, taps + 1):
        if k * d < len(x):
            out[k * d :] += x[: len(x) - k * d] * feedback**k
    return out


# i | i | VI | VII in C minor, a bar each.
CHORDS = [(36, (60, 63, 67)), (36, (60, 63, 67)), (32, (56, 60, 63)), (34, (58, 62, 65))]
BARS = int(LENGTH / BAR)


def section(bar):
    t = bar * BAR
    if t < 4:
        return "intro"
    if 24 <= t < 32:
        return "break"
    if t >= 36:
        return "end"
    return "full"


drums, bass, arp, pads, lead, fx = Track(), Track(), Track(), Track(), Track(), Track()
KICK, SNARE, HAT, OPEN = kick(), snare(), hat(), hat(0.11)
kicks = []

for bar in range(BARS):
    t0 = bar * BAR
    root, chord = CHORDS[bar % 4]
    sec = section(bar)
    if sec == "intro":
        for b in (0, 2):  # a heartbeat
            drums.add(t0 + b * BEAT, KICK, 0.8); kicks.append(t0 + b * BEAT)
            drums.add(t0 + b * BEAT + 0.28, KICK, 0.45)
        pads.add(t0, pad([48, 55, 60, 63], BAR + 0.3, 500 + 500 * bar), 0.9)
        continue
    if sec == "end":
        continue
    full = sec == "full"
    learn = 20 <= t0 < 24
    looks = 16 <= t0 < 20
    for b in range(4):
        if full or b == 0:
            drums.add(t0 + b * BEAT, KICK, 1.0); kicks.append(t0 + b * BEAT)
        if full and b in (1, 3) and not learn:
            drums.add(t0 + b * BEAT, SNARE, 0.85)
        if learn and b in (1, 3):
            drums.add(t0 + b * BEAT, clap_click(), 0.9)
    if full:
        for s in range(16):
            drums.add(t0 + s * STEP, OPEN if s % 4 == 2 else HAT, 0.2 if s % 4 == 2 else (0.13 if s % 2 else 0.07))
    # Bass: sixteenths on the root, jumping an octave.
    pattern = [0, 0, 12, 0, 0, 12, 0, 0, 0, 0, 12, 0, 0, 12, 0, 12]
    for s in range(16):
        if full:
            bass.add(t0 + s * STEP, bass_note(root + pattern[s], STEP * 0.95), 0.55 if not learn else 0.4)
        elif s % 8 == 0:
            bass.add(t0 + s * STEP, bass_note(root, BEAT * 1.6), 0.6)
    # Arpeggio over two octaves.
    ladder = [chord[0], chord[1], chord[2], chord[0] + 12, chord[1] + 12, chord[2] + 12, chord[1] + 12, chord[0] + 12]
    for s in range(16):
        if full:
            arp.add(t0 + s * STEP, pluck(ladder[s % 8] + (12 if learn else 0), bright=5200 if learn else 3600), 0.5)
        elif s % 4 == 0:
            arp.add(t0 + s * STEP, pluck(ladder[(s // 4) * 2 % 8] + 12, 0.4, 2600), 0.55)
    pads.add(t0, pad([chord[0] - 12, chord[1], chord[2], chord[0] + 12], BAR + 0.1, 1100 if full else 1700, 0.25 if full else 0.5), 0.5 if full else 0.85)
    # Brass stabs where the picture has room for them.
    if full and (4 <= t0 < 8 or looks or 32 <= t0 < 36):
        hits = [(0, 0.34), (1.5, 0.2), (2.5, 0.2), (3, 0.3)] if bar % 2 == 0 else [(0, 0.34), (1.5, 0.2), (2.5, 0.45)]
        for b, d in hits:
            top = [chord[2] + 12, chord[1] + 12, chord[0] + 12, chord[2] + 12][int(b) % 4]
            lead.add(t0 + b * BEAT, brass([chord[0], chord[1], chord[2], top], d + 0.1), 0.6)

# Fills, risers and hits at the changes of scene.
for start, dur in ((2.6, 1.4), (15.0, 1.0), (30.0, 2.0), (35.0, 1.0)):
    fx.add(start, riser(dur), 0.3)
for s in range(4):  # a roll out of the looks
    drums.add(19.5 + s * STEP, SNARE, 0.5 + 0.08 * s)
for s in range(4):  # out of the breakdown: eighths, then sixteenths
    drums.add(31.0 + s * STEP * 2, SNARE, 0.3 + 0.05 * s)
for s in range(8):
    drums.add(31.5 + s * STEP / 2, SNARE, 0.4 + 0.06 * s)
for t in (4.0, 32.0, 36.0):
    fx.add(t, impact(), 0.75)
# The last chord rings out.
lead.add(36.0, brass([48, 60, 63, 67, 72], 2.6), 0.75)
pads.add(36.0, pad([36, 48, 55, 60, 63, 67], 4.6, 1400, 0.02), 1.1)
bass.add(36.0, bass_note(24, 2.5), 0.8)
for i, note in enumerate((72, 75, 79, 84, 79, 75, 72, 67)):
    arp.add(36.5 + i * BEAT / 2, pluck(note, 0.5, 3000), 0.4 * (0.85**i))

clicks = Track()
for t, _key in TIMELINE["presses"]:
    clicks.add(t, clap_click(), 0.5)
# The switch at the start: a click, then the hum of the screen.
clicks.add(3.2, clap_click(), 0.9)

# The pad and the bass duck under each kick, as a compressor would.
duck = np.ones(N)
for t in kicks:
    i = int(t * SR)
    n = min(int(0.22 * SR), N - i)
    duck[i : i + n] = np.minimum(duck[i : i + n], 0.35 + 0.65 * np.linspace(0, 1, n) ** 1.5)

arp_wet = arp.buf + delay(arp.buf, BEAT * 0.75)
dry = (
    drums.buf * 0.9
    + bass.buf * duck * 0.8
    + arp_wet * 0.55
    + pads.buf * duck * 0.7
    + lead.buf * 0.6
    + fx.buf * 0.7
    + clicks.buf * 0.55
)
send = arp_wet * 0.35 + lead.buf * 0.5 + pads.buf * 0.3 + fx.buf * 0.5 + highpass(drums.buf, 400) * 0.12
wet = reverb(send, 2.2)
left = dry + wet + delay(arp.buf, BEAT * 0.5, 0.3, 3) * 0.2
right = dry + np.roll(wet, 331) + delay(arp.buf, BEAT * 1.0, 0.3, 3) * 0.2
mix = np.stack([left, right], axis=1)
mix = highpass(mix.T, 28).T
mix = np.tanh(mix / np.percentile(np.abs(mix), 99.7) * 1.1)
mix *= 0.89 / np.abs(mix).max()
fade = int(1.2 * SR)
end = int(LENGTH * SR)
mix[end - fade : end] *= np.linspace(1, 0, fade)[:, None]
mix = mix[:end]

out = HERE / "build" / "soundtrack.wav"
out.parent.mkdir(exist_ok=True)
with wave.open(str(out), "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((mix * 32767).astype("<i2").tobytes())
print(out)
