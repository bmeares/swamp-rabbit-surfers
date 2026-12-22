#!/usr/bin/env python3
"""The sounds of work done by hand: ribbon, wheel stand, pump and cloth at Mary's bike valet, pots and water at the pocket
habitat, roller and paper at the print table, and the few notes that go with them. Played by game/content/handwork/sounds.gd.

Run: python tools/audio/build_handwork_sounds.py        (writes game/content/handwork/sounds/*.ogg)
Pure deterministic synthesis with numpy: no samples, no recordings. 44.1 kHz mono Vorbis, everything brought to the same
peak; how loud it plays is said where it is played. The notes are D, F sharp, A and B, so they sit inside the Gymnopedie
that plays through Mary's chapter.
"""
from pathlib import Path
import subprocess
import numpy as np

OUT = Path(__file__).resolve().parents[2] / 'game/content/handwork/sounds'
SR = 44100
rng = np.random.default_rng(2912)
D4, FS4, A4, B4, D5, E5, FS5, A5, D6, FS6 = 293.66, 369.99, 440.0, 493.88, 587.33, 659.26, 739.99, 880.0, 1174.66, 1479.98


def t_of(secs): return np.arange(int(secs * SR)) / SR


def band(y, lo, hi, order=2):
    f = np.maximum(np.fft.rfftfreq(len(y), 1 / SR), 1.0)
    return np.fft.irfft(np.fft.rfft(y) / np.sqrt(1 + (lo / f) ** (2 * order)) / np.sqrt(1 + (f / hi) ** (2 * order)), len(y))


def noise(t, lo, hi):
    y = band(rng.standard_normal(len(t)), lo, hi)
    return y / np.abs(y).max()


def hump(t, at, rise, fall):
    u = t - at
    return np.where(u < 0, 0, np.where(u < rise, np.sin(np.clip(u / rise, 0, 1) * np.pi / 2) ** 2, np.exp(-np.maximum(u - rise, 0) / fall)))


def knock(t, at, tones, fall):
    u = np.maximum(t - at, 0)
    y = sum(level * np.sin(2 * np.pi * f * u) * np.exp(-u / (fall * k)) for f, level, k in tones)
    return np.where(t >= at, y * np.minimum(u / .0015, 1), 0)


def thump(t, at, f0, f1, fall):
    u = np.maximum(t - at, 0)
    phase = 2 * np.pi * (f1 * u + (f0 - f1) * .03 * (1 - np.exp(-u / .03)))
    return np.where(t >= at, np.sin(phase) * np.exp(-u / fall) * np.minimum(u / .004, 1), 0)


def bar(t, at, f, ring, level=1.0):
    """A felt-soft celesta bar: mostly the note itself, a quiet octave, a strike that is gone at once."""
    u = np.maximum(t - at, 0)
    y = np.sin(2 * np.pi * f * u) * np.exp(-u / (ring * .42)) + .2 * np.sin(4 * np.pi * f * u) * np.exp(-u / (ring * .18)) \
        + .06 * np.sin(2 * np.pi * 2.76 * f * u) * np.exp(-u / .035)
    return np.where(t >= at, y * np.minimum(u / .004, 1) * level, 0)


def wood(t, at, f, level=1.0):
    """A marimba bar: warm, short, a fourth harmonic."""
    u = np.maximum(t - at, 0)
    y = np.sin(2 * np.pi * f * u) * np.exp(-u / .16) + .22 * np.sin(2 * np.pi * 3.93 * f * u) * np.exp(-u / .035)
    return np.where(t >= at, y * np.minimum(u / .004, 1) * level, 0)


def snip():
    t = t_of(.36)
    slide = noise(t, 2600, 7600) * (hump(t, .0, .075, .012) * .20 + hump(t, .10, .05, .010) * .24)
    metal = [(2780, 1, 1), (4130, .6, .8), (5870, .3, .5)]
    return slide + .34 * knock(t, .092, metal, .010) + .5 * knock(t, .158, metal, .014) + .35 * noise(t, 700, 2600) * hump(t, .16, .002, .016)


def take():
    # the kickstand folds up, a hand closes round the grip
    t = t_of(.40)
    steel = [(690, 1, 1), (1130, .55, .7), (2050, .25, .5)]
    return .55 * knock(t, .02, steel, .022) + .8 * knock(t, .105, [(f * .86, a, k) for f, a, k in steel], .030) \
        + .30 * thump(t, .105, 190, 120, .03) + .16 * noise(t, 500, 2200) * hump(t, .20, .03, .045)


def click():
    # rubber into steel, the clack of the stand, and one small bell for the pleasure of it
    t = t_of(1.05)
    tube = [(512, 1, 1.2), (1046, .7, 1), (1733, .42, .7), (2890, .18, .4)]
    return .85 * thump(t, .0, 150, 74, .055) + .20 * noise(t, 200, 1100) * hump(t, .0, .006, .03) \
        + .80 * knock(t, .055, tube, .030) + .42 * knock(t, .118, [(f * 1.035, a, k) for f, a, k in tube], .020) \
        + bar(t, .125, D6, .85, .20) + bar(t, .165, A5, .75, .13)


def pump():
    t = t_of(.42)
    air = noise(t, 900, 3600) * (.62 + .38 * noise(t, 6, 30))
    return air * hump(t, .015, .11, .055) * .75 + .5 * thump(t, .20, 170, 92, .035) + .10 * noise(t, 300, 900) * hump(t, .26, .05, .05)


def wipe():
    t = t_of(.42)
    return noise(t, 700, 3000) * (hump(t, .0, .07, .055) * .8 + hump(t, .19, .06, .06) * .62) + .10 * np.sin(2 * np.pi * (900 + 500 * t) * t) * hump(t, .08, .05, .03)


def ready():
    t = t_of(1.6)
    return bar(t, .0, A5, .7, .75) + bar(t, .10, D6, .95, .9)


def match():
    t = t_of(2.6)
    y = sum(bar(t, at, f, ring, lv) for at, f, ring, lv in [(.0, D5, .8, .7), (.09, FS5, .8, .7), (.18, A5, .9, .8), (.30, D6, 1.6, 1.0), (.30, FS6, 1.4, .32)])
    u = np.clip(t / .3, 0, 1) * np.clip((2.0 - t) / 1.4, 0, 1)
    return y + .10 * u * sum(np.sin(2 * np.pi * f * t) for f in (D4, FS4, A4))


def not_mine():
    t = t_of(.62)
    return wood(t, .0, FS4, .8) + wood(t, .15, D4, .9)


def evening():
    # the afternoon goes by: a slow harp, up and out over the river
    secs = 6.4
    t = t_of(secs)
    y = np.zeros(len(t))
    for i, f in enumerate([D4 / 2, A4 / 2, D4, FS4, A4, B4, D5, FS5, A5, B4 * 2, D6]):
        at = .05 + i * .30 + .012 * i * i
        u = np.maximum(t - at, 0)
        ring = 2.4 * (293 / f) ** .35
        pluck = sum(np.sin(2 * np.pi * f * k * u + .3 * k) * np.exp(-u / (ring / (1 + .55 * (k - 1)))) * a for k, a in ((1, 1), (2, .36), (3, .14), (4, .06)))
        y += np.where(t >= at, pluck * np.minimum(u / .006, 1), 0) * (.62 + .03 * i)
    return y * np.clip((secs - t) / 1.6, 0, 1) ** 1.4


def pot():
    t = t_of(.5)
    clay = [(498, 1, 1), (913, .6, .8), (1570, .32, .5), (2410, .12, .3)]
    return .8 * knock(t, .012, clay, .036) + .30 * knock(t, .085, [(f * 1.02, a, k) for f, a, k in clay], .026) + .45 * thump(t, .012, 160, 90, .04)


def plant():
    # a trowel of earth, then two pats
    t = t_of(.95)
    crumbs = noise(t, 350, 2600) * (.5 + .5 * noise(t, 12, 70))
    return crumbs * (hump(t, .0, .09, .10) * .9 + hump(t, .40, .012, .05) * .5 + hump(t, .62, .012, .05) * .42) \
        + .75 * thump(t, .40, 120, 72, .05) + .62 * thump(t, .62, 126, 76, .045)


def splash():
    t = t_of(1.3)
    y = noise(t, 700, 3800) * hump(t, .02, .16, .30) * .22
    for i in range(46):
        at = rng.uniform(.05, .95)
        f = rng.uniform(560, 1700)
        u = np.maximum(t - at, 0)
        y += np.where(t >= at, np.sin(2 * np.pi * (f * u + f * 2.4 * u * u)) * np.exp(-u / rng.uniform(.008, .024)), 0) * rng.uniform(.05, .22)
    return y * np.clip((1.3 - t) / .4, 0, 1)


def flutter():
    # small wings arriving
    t = t_of(.8)
    beat = np.maximum(0, np.sin(2 * np.pi * (17 * t + 3 * t * t))) ** 2
    return noise(t, 900, 4200) * beat * hump(t, .02, .16, .22)


def roll():
    # tacky ink under a rubber roller, one stroke
    t = t_of(.5)
    tack = noise(t, 400, 2400) * (.35 + .65 * np.maximum(0, noise(t, 40, 160)))
    return tack * hump(t, .0, .10, .16) + .22 * thump(t, .0, 96, 66, .11)


def press():
    # the lever comes down: a wooden creak, a soft heavy landing
    t = t_of(.95)
    f = 210 + 90 * t
    creak = np.sin(2 * np.pi * np.cumsum(f) / SR) * (.5 + .5 * np.sign(np.sin(2 * np.pi * 47 * t))) * hump(t, .04, .16, .10) * .22
    return band(creak, 200, 2200) + .95 * thump(t, .46, 118, 58, .10) + .34 * knock(t, .46, [(330, 1, 1), (612, .5, .7)], .030)


def peel():
    # paper lifts off fresh ink from one corner to the other
    t = t_of(1.05)
    crackle = noise(t, 1400, 6200) * np.maximum(0, noise(t, 90, 420)) ** 1.3
    return crackle * hump(t, .02, .50, .20) * 1.1 + .18 * noise(t, 500, 2200) * hump(t, .60, .10, .12)


def write(name, y, peak=-6.0):
    y = y - y.mean()
    y[-220:] *= np.linspace(1, 0, 220)
    y = y / np.abs(y).max() * 10 ** (peak / 20)
    OUT.mkdir(parents=True, exist_ok=True)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', '-map_metadata', '-1', '-fflags', '+bitexact',
                    '-flags:a', '+bitexact', '-c:a', 'libvorbis', '-q:a', '3', str(OUT / (name + '.ogg'))], input=y.astype('<f4').tobytes(), check=True)
    f = np.abs(np.fft.rfft(y)) ** 2
    hz = np.fft.rfftfreq(len(y), 1 / SR)
    print('%-9s %.2f s  rms %6.1f dB  centre %5d Hz  %d bytes' % (name, len(y) / SR, 20 * np.log10(np.sqrt(np.mean(y ** 2))), (f * hz).sum() / f.sum(), (OUT / (name + '.ogg')).stat().st_size))


if __name__ == '__main__':
    for make in (snip, take, click, pump, wipe, ready, match, not_mine, evening, pot, plant, splash, flutter, roll, press, peel):
        write(make.__name__, make())
