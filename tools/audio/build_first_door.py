#!/usr/bin/env python3
"""The two sounds of her first delivery: a doorbell with two brass bars, and a front door that opens. Played by
game/content/first_door.gd.

Run: python tools/audio/build_first_door.py             (writes game/content/sounds/*.ogg)
Pure deterministic synthesis with numpy: no samples, no recordings. 44.1 kHz mono Vorbis.
"""
from pathlib import Path
import subprocess
import numpy as np

OUT = Path(__file__).resolve().parents[2] / 'game/content/sounds'
SR = 44100
rng = np.random.default_rng(526)


def t_of(secs): return np.arange(int(secs * SR)) / SR


def band(y, lo, hi, order=2):
    f = np.maximum(np.fft.rfftfreq(len(y), 1 / SR), 1.0)
    return np.fft.irfft(np.fft.rfft(y) / np.sqrt(1 + (lo / f) ** (2 * order)) / np.sqrt(1 + (f / hi) ** (2 * order)), len(y))


def bar(t, at, f, fall):
    """A struck brass bar over its tube: the ground tone sings, the crooked upper tones are gone in a moment."""
    u = np.maximum(t - at, 0)
    parts = [(1.0, 1.0, 1.0), (1.003, .35, .9), (2.0, .16, .5), (2.756, .22, .22), (5.404, .10, .09)]
    y = sum(level * np.sin(2 * np.pi * f * k * u) * np.exp(-u / (fall * long)) for k, level, long in parts)
    felt = band(rng.standard_normal(len(t)), 900, 5200) * np.exp(-u / .004)
    return np.where(t >= at, y * np.minimum(u / .002, 1) + .05 * felt, 0)


def doorbell():
    t = t_of(2.6)
    y = bar(t, .02, 659.26, .62) + .92 * bar(t, .56, 523.25, .78)
    hall = np.zeros(len(t))            # it hangs inside: a small wooden hall answers
    for delay, level in ((.013, .30), (.021, .24), (.034, .17), (.055, .10)):
        n = int(delay * SR)
        hall[n:] += level * y[:-n]
    return band(y + hall, 180, 4200) * np.clip((2.6 - t) / .6, 0, 1)


def door():
    t = t_of(1.15)
    def knock(at, tones, fall):
        u = np.maximum(t - at, 0)
        return np.where(t >= at, sum(a * np.sin(2 * np.pi * f * u) * np.exp(-u / (fall * k)) for f, a, k in tones) * np.minimum(u / .0012, 1), 0)
    latch = knock(.05, [(1870, .5, .5), (980, 1, .8), (412, .8, 1)], .012) + .7 * knock(.13, [(1420, .5, .5), (760, 1, .8), (300, .9, 1)], .016)
    swing = (t - .20) / .78
    inside = np.clip(np.sin(np.pi * np.clip(swing, 0, 1)), 0, 1)
    sweep = band(rng.standard_normal(len(t)), 160, 900) * inside ** 1.5 * .55
    pitch = 236 + 58 * np.sin(np.pi * np.clip(swing, 0, 1)) + 9 * np.sin(2 * np.pi * 11 * t)     # one old hinge
    phase = 2 * np.pi * np.cumsum(pitch) / SR
    grain = .5 + .5 * np.sign(np.sin(2 * np.pi * 47 * t + 2.5 * np.sin(2 * np.pi * 3 * t)))
    hinge = (np.sin(phase) + .5 * np.sin(2.01 * phase) + .25 * np.sin(3.02 * phase)) * inside ** 2.2 * grain * .16
    return latch + sweep / np.abs(sweep).max() * .22 + band(hinge, 180, 2400)


def write(name, y, peak=-6.0):
    y = y / np.abs(y).max() * 10 ** (peak / 20)
    OUT.mkdir(parents=True, exist_ok=True)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', '-map_metadata', '-1', '-fflags', '+bitexact',
                    '-flags:a', '+bitexact', '-c:a', 'libvorbis', '-q:a', '3', str(OUT / (name + '.ogg'))], input=y.astype('<f4').tobytes(), check=True)
    print('%-9s %.2f s  rms %.1f dB  %d bytes' % (name, len(y) / SR, 20 * np.log10(np.sqrt(np.mean(y ** 2))), (OUT / (name + '.ogg')).stat().st_size))


if __name__ == '__main__':
    write('doorbell', doorbell())
    write('front_door', door())
