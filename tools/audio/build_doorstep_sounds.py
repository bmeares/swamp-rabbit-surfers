#!/usr/bin/env python3
"""The sounds of a front door that answers (game/content/doorstep.gd): knuckles on a hollow door, slippers coming down the hall
behind it, the door falling shut, the intercom downtown, a rolled newspaper picked up. The latch and hinge are front_door.ogg.

Run: python tools/audio/build_doorstep_sounds.py        (writes game/content/sounds/*.ogg)
Pure deterministic synthesis with numpy: no samples, no recordings. 44.1 kHz mono Vorbis, all brought to a peak of -6 dB.
"""
from pathlib import Path
import subprocess
import sys
import numpy as np

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / 'game/content/sounds'
SR = 44100
rng = np.random.default_rng(1604)


def t_of(secs): return np.arange(int(secs * SR)) / SR


def band(y, lo, hi, order=2):
    f = np.maximum(np.fft.rfftfreq(len(y), 1 / SR), 1.0)
    return np.fft.irfft(np.fft.rfft(y) / np.sqrt(1 + (lo / f) ** (2 * order)) / np.sqrt(1 + (f / hi) ** (2 * order)), len(y))


def noise(t, lo, hi):
    y = band(rng.standard_normal(len(t)), lo, hi)
    return y / np.abs(y).max()


def ring(t, at, tones, fall):
    u = np.maximum(t - at, 0)
    y = sum(level * np.sin(2 * np.pi * f * u) * np.exp(-u / (fall * k)) for f, level, k in tones)
    return np.where(t >= at, y * np.minimum(u / .0012, 1), 0)


def thump(t, at, f0, f1, fall):
    u = np.maximum(t - at, 0)
    phase = 2 * np.pi * (f1 * u + (f0 - f1) * .02 * (1 - np.exp(-u / .02)))
    return np.where(t >= at, np.sin(phase) * np.exp(-u / fall) * np.minimum(u / .004, 1), 0)


def puff(t, at, rise, fall):
    u = t - at
    return np.where(u < 0, 0, np.where(u < rise, np.clip(u / rise, 0, 1), np.exp(-np.maximum(u - rise, 0) / fall)))


def knock():
    # one rap: the panel booms a little, the wood itself is dry
    t = t_of(.34)
    panel = [(158, .6, 1.4), (246, .9, 1.1), (402, 1, .85), (636, .72, .6), (1080, .42, .38), (1790, .2, .24)]
    return ring(t, .002, panel, .036) + .30 * noise(t, 900, 4200) * puff(t, .002, .0008, .006)


def steps_inside():
    # slippers on boards behind a closed door, coming nearer
    t = t_of(1.75)
    y = np.zeros(len(t))
    for i, at in enumerate([.03, .39, .74, 1.10, 1.47]):
        near = .42 + .145 * i
        y += near * (.55 * thump(t, at, 150, 96, .040) + .75 * ring(t, at + .004, [(214, 1, 1), (337, .8, .8), (508, .45, .6)], .030)
                     + .34 * noise(t, 320, 1300) * puff(t, at + .02, .03, .05))
    creak = np.sin(2 * np.pi * np.cumsum(236 + 46 * np.sin(2 * np.pi * 1.7 * t)) / SR) * np.maximum(0, noise(t, 25, 60)) * puff(t, .80, .10, .08)
    return band(y + .12 * creak, 90, 1000)


def door_shut():
    # it is drawn to, the latch snaps in
    t = t_of(.62)
    return .62 * thump(t, .02, 168, 92, .060) + .72 * ring(t, .02, [(212, 1, 1), (341, .8, .8), (566, .5, .5)], .034) \
        + .24 * noise(t, 200, 1300) * puff(t, .015, .008, .05) + .36 * ring(t, .115, [(1480, 1, 1), (2210, .7, .7), (3320, .4, .5)], .012) \
        + .10 * noise(t, 120, 500) * puff(t, .02, .02, .13)


def intercom():
    # a buzz far away on the second floor, then somebody presses the button up there
    t = t_of(1.5)
    buzz = sum(np.sin(2 * np.pi * 118 * k * t) / k for k in (1, 2, 3, 5, 7, 9, 12)) * (.75 + .25 * np.sin(2 * np.pi * 23 * t))
    far = band(buzz * np.clip(t / .02, 0, 1) * np.clip((.42 - t) / .03, 0, 1), 260, 1700)
    line = noise(t, 500, 2600) * np.clip((t - 1.02) / .02, 0, 1) * np.clip((1.5 - t) / .28, 0, 1)
    return .55 * far / np.abs(far).max() + .40 * ring(t, 1.0, [(1150, 1, 1), (1890, .6, .7)], .010) + .070 * line


def newspaper():
    t = t_of(.5)
    crackle = noise(t, 1200, 5600) * np.maximum(0, noise(t, 60, 300)) ** 1.2
    return crackle * (puff(t, .0, .05, .09) + .7 * puff(t, .20, .03, .08)) + .25 * noise(t, 250, 1100) * puff(t, .02, .03, .08)


def write(name, y, peak=-6.0):
    y = y - y.mean()
    y[-220:] *= np.linspace(1, 0, 220)
    y = y / np.abs(y).max() * 10 ** (peak / 20)
    OUT.mkdir(parents=True, exist_ok=True)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', '-map_metadata', '-1', '-fflags', '+bitexact',
                    '-flags:a', '+bitexact', '-c:a', 'libvorbis', '-q:a', '3', str(OUT / (name + '.ogg'))], input=y.astype('<f4').tobytes(), check=True)
    f = np.abs(np.fft.rfft(y)) ** 2
    hz = np.fft.rfftfreq(len(y), 1 / SR)
    print('%-13s %.2f s  rms %6.1f dB  centre %5d Hz  %d bytes' % (name, len(y) / SR, 20 * np.log10(np.sqrt(np.mean(y ** 2))), (f * hz).sum() / f.sum(), (OUT / (name + '.ogg')).stat().st_size))


if __name__ == '__main__':
    for make in (knock, steps_inside, door_shut, intercom, newspaper):
        write(make.__name__, make())
