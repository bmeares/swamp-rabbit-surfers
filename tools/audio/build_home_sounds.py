#!/usr/bin/env python3
"""The small sounds of her cottage: cushion, chair, quilt, lamp switch, purring cat, a felt-soft piano (seven notes that
always go together), seeds, watering can, scissors, vase. Played by game/home/sounds.gd.

Run: python tools/audio/build_home_sounds.py            (writes game/home/sounds/*.ogg)
Pure deterministic synthesis with numpy: no samples, no recordings. 44.1 kHz mono Vorbis. Every sound is brought to the same
peak, how loud it plays is said where it is played.
"""
from pathlib import Path
import subprocess
import numpy as np

OUT = Path(__file__).resolve().parents[2] / 'game/home/sounds'
SR = 44100
rng = np.random.default_rng(1207)


def t_of(secs): return np.arange(int(secs * SR)) / SR


def band(y, lo, hi, order=2):
    f = np.maximum(np.fft.rfftfreq(len(y), 1 / SR), 1.0)
    return np.fft.irfft(np.fft.rfft(y) / np.sqrt(1 + (lo / f) ** (2 * order)) / np.sqrt(1 + (f / hi) ** (2 * order)), len(y))


def hump(t, at, rise, fall):
    u = t - at
    return np.where(u < 0, 0, np.where(u < rise, np.sin(np.clip(u / rise, 0, 1) * np.pi / 2) ** 2, np.exp(-np.maximum(u - rise, 0) / fall)))


def rustle(t, humps, lo=500, hi=3200):
    y = band(rng.standard_normal(len(t)), lo, hi)
    flutter = 1 + .5 * band(rng.standard_normal(len(t)), 3, 24) / .02
    return y * np.clip(flutter, .2, 2.2) * sum(level * hump(t, at, rise, fall) for at, rise, fall, level in humps)


def thump(t, at, f0, f1, fall):
    u = np.maximum(t - at, 0)
    phase = 2 * np.pi * (f1 * u + (f0 - f1) * .03 * (1 - np.exp(-u / .03)))
    return np.where(t >= at, np.sin(phase) * np.exp(-u / fall) * np.minimum(u / .004, 1), 0)


def knock(t, at, tones, fall):
    u = np.maximum(t - at, 0)
    y = sum(level * np.sin(2 * np.pi * f * u) * np.exp(-u / (fall * k)) for f, level, k in tones)
    return np.where(t >= at, y * np.minimum(u / .0015, 1), 0)


def cushion():
    t = t_of(.62)
    return .9 * thump(t, .03, 118, 62, .075) + rustle(t, [(.0, .05, .10, .55), (.17, .06, .11, .28)], 420, 2600)


def chair():
    t = t_of(.55)
    wood = [(287, 1, 1), (463, .55, .8), (741, .3, .55), (1180, .12, .4)]
    return .7 * knock(t, .05, wood, .035) + .42 * knock(t, .175, [(f * 1.09, a, k) for f, a, k in wood], .028) + rustle(t, [(.0, .05, .10, .30)], 500, 2800)


def quilt():
    t = t_of(1.25)
    return .55 * thump(t, .10, 96, 54, .10) + rustle(t, [(.0, .12, .13, .5), (.34, .12, .16, .62), (.72, .10, .14, .34)], 380, 2300)


def purr():
    secs = 2.4          # a whole number of breaths and of flutters, so it loops
    t = t_of(secs)
    n = len(t)
    y = band(rng.standard_normal(n), 55, 420)
    breath = .5 - .5 * np.cos(2 * np.pi * t / 1.2)
    turn = np.sign(np.sin(2 * np.pi * t / 2.4))
    flutter = np.maximum(0, np.sin(2 * np.pi * 25 * t)) ** 1.6
    tone = .22 * np.sin(2 * np.pi * 50 * t) + .12 * np.sin(2 * np.pi * 100 * t)
    return (y / np.abs(y).max() * 1.2 + tone) * flutter * (.24 + .76 * breath ** 1.3) * (1 + .16 * turn)


def switch():
    t = t_of(.16)
    click = band(rng.standard_normal(len(t)), 900, 5200)
    return click * (hump(t, .004, .0008, .004) + .5 * hump(t, .052, .0008, .003)) * .5 + .4 * knock(t, .004, [(612, 1, 1), (1490, .5, .6)], .010)


NOTES = [261.63, 293.66, 329.63, 392.00, 440.00, 523.25, 587.33]     # C D E G A C D: no two of them quarrel


def piano(f):
    t = t_of(2.3)
    y = np.zeros(len(t))
    for k in range(1, 9):
        fk = f * k * np.sqrt(1 + .00036 * k * k)
        if fk > 6000: break
        level = [1, .52, .30, .17, .10, .06, .035, .02][k - 1]
        ring = 1.05 / (1 + .34 * (k - 1)) * (330 / f) ** .28
        for cents, part in ((-1.1, .5), (1.2, .5)):
            fd = fk * 2 ** (cents / 1200)
            y += level * part * np.sin(2 * np.pi * fd * t + .4 * k) * (.72 * np.exp(-t / ring) + .28 * np.exp(-t / (ring * .28)))
    felt = band(rng.standard_normal(len(t)), 120, 900) * np.exp(-t / .016)
    y = y * np.minimum(t / .006, 1) + .10 * felt / np.abs(felt).max()
    return y * np.clip((2.3 - t) / .5, 0, 1) ** 1.5


def seeds():
    t = t_of(.95)
    y = np.zeros(len(t))
    grain = band(rng.standard_normal(len(t)), 1800, 7000)
    for i in range(30):
        at = .02 + .78 * (i + rng.uniform(0, 1)) / 30
        y += np.roll(grain, rng.integers(0, len(t))) * hump(t, at, .001, rng.uniform(.003, .011)) * rng.uniform(.25, 1)
    return y


def pour():
    t = t_of(2.4)
    y = band(rng.standard_normal(len(t)), 700, 4200) * .16
    for i in range(110):      # drops: short rising chirps
        at = rng.uniform(.10, 2.05)
        f = rng.uniform(620, 1900)
        u = np.clip(t - at, 0, None)
        y += np.where(t >= at, np.sin(2 * np.pi * (f * u + f * 2.2 * u * u)) * np.exp(-u / rng.uniform(.006, .022)), 0) * rng.uniform(.03, .15)
    return y * np.clip(t / .22, 0, 1) * np.clip((2.4 - t) / .5, 0, 1)


def snip():
    t = t_of(.34)
    metal = [(3120, 1, 1), (4470, .6, .8), (6210, .3, .5)]
    rub = band(rng.standard_normal(len(t)), 2400, 8000) * hump(t, .02, .05, .012) * .22
    return rub + .30 * knock(t, .085, metal, .012) + .22 * band(rng.standard_normal(len(t)), 500, 2600) * hump(t, .088, .002, .018) * 2


def vase():
    t = t_of(.8)
    glaze = [(1240, .5, .9), (1985, 1, 1), (3130, .4, .6), (4260, .16, .4)]
    return .7 * knock(t, .03, glaze, .085) + .25 * knock(t, .15, [(f * 1.004, a, k) for f, a, k in glaze], .06) + .3 * thump(t, .03, 190, 120, .03) \
        + rustle(t, [(.0, .08, .12, .16)], 1200, 5200)


def write(name, y, peak=-6.0):
    y = y / np.abs(y).max() * 10 ** (peak / 20)
    OUT.mkdir(parents=True, exist_ok=True)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', '-map_metadata', '-1', '-fflags', '+bitexact',
                    '-flags:a', '+bitexact', '-c:a', 'libvorbis', '-q:a', '2.5', str(OUT / (name + '.ogg'))], input=y.astype('<f4').tobytes(), check=True)
    print('%-9s %.2f s  rms %.1f dB  %d bytes' % (name, len(y) / SR, 20 * np.log10(np.sqrt(np.mean(y ** 2))), (OUT / (name + '.ogg')).stat().st_size))


if __name__ == '__main__':
    for make in (cushion, chair, quilt, purr, switch, seeds, pour, snip, vase): write(make.__name__, make())
    for i, f in enumerate(NOTES): write('piano_%d' % i, piano(f))
