#!/usr/bin/env python3
"""Steve's concert (game/ui/concert_prelude.gd, game/content/story_concert.gd): the short version of the song for Easy, one
plucked string for trying the buttons, the four sticks of the count-in, and the applause on the lawn.

Run: python tools/audio/build_concert_sounds.py
Writes game/assets/v3/audio/greenville_short.ogg and game/content/sounds/{string,count_in,applause}.ogg

The short version is one cut in the same recording (assets-src/audio/greenville.mp3), nothing else is touched. The first
chorus ends on a D chord with a stop, and there the last chorus comes in on its G: intro, verse, chorus, last chorus and
the real ending, 1:51 instead of 3:35. OUT_S and IN_S also stand in game/data/concert_chart.json ("short"), so that the
notes move with it.
The rest is plain synthesis. The string is a G, the key of the song: the buttons play its first chord. The sticks are one
file, so that nothing can come between them; the song beats every BEAT_S, its first beat FIRST_BEAT_S into the recording.
The applause is the hands of some forty people, no voices.
"""
from pathlib import Path
import subprocess
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SONG = ROOT / 'assets-src/audio/greenville.mp3'
OUT_S, IN_S = 77.706, 181.714      # just before the downbeat the verse would have had, and the last chorus has
BLEND_S = .016
GAIN = .4934                        # the game's greenville.ogg against the source, measured
BEAT_S, FIRST_BEAT_S = 60 / 90, .39
SR = 44100
rng = np.random.default_rng(1902)


def write(y, path, *how):
    y = np.asarray(y, np.float32)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', str(1 if y.ndim == 1 else y.shape[1]), '-i', '-',
                    '-c:a', 'libvorbis', *how, str(path)], input=y.tobytes(), check=True)
    print(path.relative_to(ROOT), f'{len(y) / SR:.2f} s, {path.stat().st_size / 1024:.0f} kB')


def song():
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', str(SONG), '-f', 'f32le', '-ac', '2', '-ar', str(SR), '-'], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).reshape(-1, 2)
    n = int(BLEND_S * SR)
    a, b = int(OUT_S * SR), int(IN_S * SR)
    u = (np.arange(n) / n)[:, None] * np.pi / 2
    seam = x[a - n // 2:a - n // 2 + n] * np.cos(u) + x[b - n // 2:b - n // 2 + n] * np.sin(u)
    return np.concatenate([x[:a - n // 2], seam, x[b - n // 2 + n:]]) * GAIN


def band(y, lo, hi, order=2):
    f = np.maximum(np.fft.rfftfreq(len(y), 1 / SR), 1.0)
    return np.fft.irfft(np.fft.rfft(y) / np.sqrt(1 + (lo / f) ** (2 * order)) / np.sqrt(1 + (f / hi) ** (2 * order)), len(y))


def string(secs=2.2, hz=196.0):
    """A nylon string: a burst of noise that goes round and loses its brightness (Karplus and Strong)."""
    n = int(secs * SR)
    period = SR / hz
    whole = int(period - .5)
    part = period - .5 - whole
    line = band(rng.standard_normal(whole + 2), 60, 3200)
    line -= line.mean()
    pick = int(whole * .18)               # plucked near the sound hole: the note loses the overtones that rest there
    line[pick:] -= .8 * line[:-pick].copy()
    y = np.zeros(n)
    y[:whole + 2] = line
    for i in range(whole + 2, n):
        a, b, c = y[i - whole], y[i - whole - 1], y[i - whole - 2]
        y[i] = .9965 * ((1 - part) * .5 * (a + b) + part * .5 * (b + c))
    y = band(y, 70, 4200)
    t = np.arange(n) / SR
    y += .16 * np.sin(2 * np.pi * 104 * t) * np.exp(-t / .055) * np.abs(y).max()   # the body of the guitar
    y *= np.minimum(t / .0015, 1) * np.minimum((secs - t) / .4, 1)
    return y / np.abs(y).max() * .6


def count_in():
    one = stick()
    y = np.zeros(int((3 * BEAT_S + .3) * SR))
    for beat in range(4):
        i = int(beat * BEAT_S * SR)
        y[i:i + len(one)] += one * (1.0 if beat == 0 else .86)
    return y


def stick():
    t = np.arange(int(.22 * SR)) / SR
    y = sum(level * np.sin(2 * np.pi * f * t + p) * np.exp(-t / fall) for f, level, fall, p in
            [(1510, .9, .013, 0), (2240, 1.0, .010, .7), (3380, .6, .007, 1.9), (5120, .3, .004, .3)])
    y += band(rng.standard_normal(len(t)), 2500, 9000) * .5 * np.exp(-t / .0025)
    y *= np.minimum(t / .0004, 1)
    return y / np.abs(y).max() * .7


def applause(secs=6.4, people=42):
    n = int(secs * SR)
    out = np.zeros((n, 2))
    m = int(.05 * SR)
    t = np.arange(m) / SR
    for k in range(people):
        # everybody has hands, a pace and a moment of their own to begin and to stop
        centre = rng.uniform(900, 2600)
        hands = band(rng.standard_normal(m), centre * .62, centre * 1.7) * np.minimum(t / .0006, 1) * np.exp(-t / rng.uniform(.004, .010))
        hands /= np.abs(hands).max()
        pace = rng.uniform(3.1, 4.9)
        near = rng.uniform(.25, 1.0) ** 1.6
        side = rng.uniform(.12, .88)
        at = rng.uniform(.0, .55) + abs(rng.normal(0, .12))
        stop = min(secs - .3, rng.uniform(3.4, 6.0))
        while at < stop:
            i = int(at * SR)
            tired = np.clip((stop - at) / 1.0, .25, 1.0)
            loud = near * rng.uniform(.65, 1.0) * tired
            e = min(n, i + m)
            out[i:e, 0] += hands[:e - i] * loud * np.sqrt(1 - side)
            out[i:e, 1] += hands[:e - i] * loud * np.sqrt(side)
            at += (1 / pace) * rng.normal(1.0, .055)
    # a lawn between a stage roof and a brick wall: short, soft and dull
    r = np.arange(int(.32 * SR)) / SR
    for c in range(2):
        tail = band(rng.standard_normal(len(r)), 250, 3200) * np.exp(-r / .075) * (r > .012)
        wet = np.fft.irfft(np.fft.rfft(out[:, c], 2 * n) * np.fft.rfft(tail, 2 * n))[:n]
        out[:, c] += wet / np.abs(wet).max() * np.abs(out[:, c]).max() * .34
    out *= np.minimum((n - np.arange(n)) / (.5 * SR), 1)[:, None]
    return out / np.abs(out).max() * .8


if __name__ == '__main__':
    short = song()
    write(short, ROOT / 'game/assets/v3/audio/greenville_short.ogg', '-ar', '48000', '-b:a', '128k')
    write(string(), ROOT / 'game/content/sounds/string.ogg', '-q:a', '5')
    write(count_in(), ROOT / 'game/content/sounds/count_in.ogg', '-q:a', '5')
    write(applause(), ROOT / 'game/content/sounds/applause.ogg', '-q:a', '5')
