#!/usr/bin/env python3
"""The sounds of fishing: the line that flies, the float that lands, a nibble, the bite, the reel, a fish out of the water and
back in it, and the few notes for a catch. Played by game/interact/fishing/sounds.gd.

Run: python tools/audio/build_fishing_sounds.py        (writes game/interact/fishing/sounds/*.ogg)
The same deterministic synthesis as tools/audio/build_handwork_sounds.py: no samples, no recordings. The notes are taken from
D major, warm and short, so that they sit in any of the game's music.
"""
from pathlib import Path
import sys
import numpy as np
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_handwork_sounds as kit
from build_handwork_sounds import t_of, band, noise, hump, knock, SR

OUT = Path(__file__).resolve().parents[2] / 'game/interact/fishing/sounds'
D4, FS4, A4, B4, D5, E5, FS5, A5, B5, D6 = 293.66, 369.99, 440.0, 493.88, 587.33, 659.26, 739.99, 880.0, 987.77, 1174.66


def bloop(t, at, f0, f1, rise, fall, level=1.0):
    """a bubble: a note that slides up while it closes"""
    u = np.maximum(t - at, 0)
    f = f0 + (f1 - f0) * (1 - np.exp(-u / rise))
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.where(t >= at, level * np.sin(ph) * np.exp(-u / fall) * np.minimum(u / .003, 1), 0)


def pluck(t, at, f, ring, level=1.0):
    """a small wooden bar: the root, its fourth partial, a soft knock"""
    u = np.maximum(t - at, 0)
    y = np.sin(2 * np.pi * f * u) * np.exp(-u / ring) + .22 * np.sin(2 * np.pi * f * 3.98 * u) * np.exp(-u / (ring * .18)) + .10 * np.sin(2 * np.pi * f * 2.0 * u) * np.exp(-u / (ring * .5))
    return np.where(t >= at, level * y * np.minimum(u / .002, 1), 0)


def cast():
    t = t_of(.95)
    air = noise(t, 500, 5200) * hump(t, .02, .10, .07) * .8
    zip_ = np.zeros_like(t)
    k, at = 0, .12
    while at < .82:
        zip_ += knock(t, at, [(2300 - 500 * at, .5, 1), (3900, .3, .6)], .006) * (.55 - .35 * (at / .82))
        at += .0125 + .016 * (at / .82) ** 2; k += 1
    return air + zip_ * .7


def plop():
    t = t_of(.55)
    return bloop(t, .0, 300, 760, .030, .055) + bloop(t, .085, 420, 980, .025, .030, .35) + noise(t, 900, 6000) * hump(t, 0, .006, .030) * .22


def nibble():
    t = t_of(.30)
    return bloop(t, .0, 560, 900, .018, .026) + bloop(t, .055, 700, 1050, .016, .016, .30)


def bite():
    t = t_of(.9)
    y = bloop(t, .0, 150, 420, .050, .11) + bloop(t, .11, 210, 620, .040, .060, .55) + bloop(t, .20, 340, 860, .030, .035, .30)
    return y + noise(t, 500, 4200) * hump(t, .0, .012, .080) * .38


def reel():
    t = t_of(.42)
    y = np.zeros_like(t)
    for k in range(8): y += knock(t, .012 + k * .050, [(1500, .6, 1), (2650, .4, .7), (620, .5, 1.2)], .009) * (.8 + .2 * (k % 2))
    return y + noise(t, 1500, 5000) * .02


def splash():
    t = t_of(1.05)
    y = noise(t, 350, 6500) * hump(t, 0, .018, .13) + noise(t, 1500, 9000) * hump(t, .10, .05, .20) * .30
    for at, f in ((.16, 520), (.27, 760), (.36, 610), (.50, 900), (.63, 720)): y += bloop(t, at, f, f * 1.9, .02, .022, .22)
    return y


def catch():
    t = t_of(1.7)
    return pluck(t, 0, A4, .26, .8) + pluck(t, .115, D5, .28, .85) + pluck(t, .23, FS5, .42, 1.0) + pluck(t, .23, A4, .40, .35)


def new():
    t = t_of(2.6)
    y = pluck(t, 0, D5, .24, .75) + pluck(t, .105, FS5, .24, .8) + pluck(t, .21, A5, .28, .85) + pluck(t, .36, D6, .60, 1.0)
    return y + pluck(t, .36, FS5, .60, .4) + pluck(t, .36, D5, .70, .35) + pluck(t, .53, B5, .35, .30) + pluck(t, .62, D6, .55, .28)


def great():
    t = t_of(4.8)
    y = np.zeros_like(t)
    for k, f in enumerate([D4, A4, D5, FS5, A5, D6]): y += pluck(t, .085 * k, f, 1.15, .75)
    for k, f in enumerate([B4, D5, FS5, B5]): y += pluck(t, 1.02 + .085 * k, f, .95, .62)
    for k, f in enumerate([D4, A4, D5, FS5, A5, D6]): y += pluck(t, 1.95 + .07 * k, f, 1.3, .8)
    return y * np.clip((4.8 - t) / 1.8, 0, 1) ** 1.5  # the last chord is let go slowly


if __name__ == '__main__':
    kit.OUT = OUT
    for make in (cast, plop, nibble, bite, reel, splash, catch, new, great): kit.write(make.__name__, make())
