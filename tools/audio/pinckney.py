#!/usr/bin/env python3
"""The Long Way Home. An original 6/8 duet for the cottage record player.

Run tools/audio/fetch_samples.sh first if the CC0 instruments aren't installed.
With no arguments this writes the game asset. A directory argument can be
used to audition a mix without changing the game.
"""
from pathlib import Path
import sys

import numpy as np

import music_directions as mix
import music_synth as music
import sampler

OUT = Path(__file__).resolve().parents[2] / "game/assets/v3/audio/music"
# Drop D. Bass, third or fifth, common tone, upper color and open string.
VOICINGS = {
    "D": (38, 50, 57, 62, 66),
    "D9": (38, 50, 57, 64, 66),
    "D/F#": (42, 50, 57, 62, 64),
    "G": (43, 50, 59, 62, 66),
    "G6": (43, 50, 55, 59, 64),
    "Gm": (43, 50, 55, 58, 64),
    "A": (45, 52, 57, 61, 64),
    "Asus": (45, 52, 55, 62, 64),
    "A/C#": (49, 52, 57, 61, 64),
    "Bm": (47, 54, 57, 62, 66),
    "Bm/A": (45, 54, 59, 62, 66),
    "Bm7": (47, 54, 57, 62, 69),
    "Em": (40, 52, 55, 59, 62),
    "Em9": (40, 50, 55, 59, 66),
    "F#m": (42, 49, 57, 61, 64),
    "F#7": (42, 52, 58, 61, 66),
}
# Melody in eighth notes. Each tuple is (offset in bar, MIDI note, duration).
# Piano takes the first turn. The guitar answers, and they trade back for the
# last eight bars. The G minor is the long breath before each return.
INTRO = [
    ("D9", []), ("D/F#", []),
    ("G", [(2, 71, 1.4), (4, 69, 1.5)]),
    ("Asus", [(0, 64, 2.7), (4, 64, .7), (5, 66, .8)]),
]
A = [
    ("D", [(0, 69, 2.5), (3, 66, .85), (4, 64, 1.45)]),
    ("A/C#", [(0, 61, 2.6), (4, 64, .83), (5, 66, .72)]),
    ("Bm", [(0, 69, 1.94), (2, 71, .75), (3, 74, 2.45)]),
    ("G", [(0, 71, 2.45), (3.5, 69, 1.97)]),
    ("D/F#", [(0, 66, 2.48), (3, 62, 1.76), (5, 64, .7)]),
    ("Em9", [(0, 67, 1.83), (2, 66, .69), (3, 64, 1.87)]),
    ("G6", [(0, 62, 3), (3, 59, 2.03)]),
    ("A", [(0, 61, 2.), (3.5, 57, .97), (5, 64, .86)]),
]
BRIDGE = [
    ("Bm7", [(0, 66, 1.7), (2, 69, .82), (3, 71, 2.7)]),
    ("F#7", [(0, 70, 3.51), (4, 66, 1.38)]),
    ("Bm/A", [(0, 62, 1.95), (2, 66, .73), (3, 71, 1.54), (5, 73, .81)]),
    ("G", [(0, 74, 3.63), (4.5, 71, 1.2)]),
    ("D/F#", [(0, 69, 1.74), (2, 66, .85), (3, 64, 1.95), (5, 62, .7)]),
    ("Gm", [(0, 67, 3.), (3, 64, 1.2), (4.5, 62, 1.23)]),
    ("Em", [(0, 59, 2.63), (3, 62, 1.71)]),
    ("Asus", [(0, 64, 2.51), (3.5, 64, .81), (5, 66, .86)]),
]
CODA = [
    ("G6", [(0, 71, 2.36), (3, 69, 2.39)]),
    ("Gm", [(0, 67, 2.63), (3, 64, 1.82)]),
    ("D9", [(0, 62, 3.28)]),
    ("D", []),
]


def render():
    score = INTRO + A + A[:6] + [("Gm", [(0, 62, 1.9), (2, 64, 1.3), (4, 67, 1.65)]),
                                 ("D", [(0, 66, 2.4), (3, 62, 1.8)])] + BRIDGE + A + CODA
    unit = 60 / 61 / 3
    total = len(score) * 6 * unit
    p = music.Part(total)
    rng = np.random.default_rng(1947)
    # The tiny common push on eighths 2 and 5 follows the picking hand.
    for i, (chord, tune) in enumerate(score):
        start = 6 * unit * i
        strings = VOICINGS[chord]
        pattern = [(0, 2, 3, 1, 4, 2), (0, 2, 4, 3, 1, 2), (0, 3, 2, 1, 3, 4)][i % 3]
        answer = 12 <= i < 20 or 32 <= i < 36
        sparse = i < 4 or i >= 36 or i in (19, 25, 27)
        shape = .94 + .093 * np.sin(i * np.pi / 4)
        for j, s in enumerate(pattern):
            if (sparse or answer) and j not in (0, 2, 3, 4):
                continue
            if i == 39 and j >= 3:
                continue
            velocity = (.47, .29, .32, .4, .337, .234)[j] * shape
            offset = (.012 if j % 3 == 1 else 0.) + rng.uniform(-.009, .009)
            p.add("guitar", strings[s], start + j * unit + .013 + offset, velocity,
                  unit * (4.66 if j == 0 else 2.73), pan=-.26, gain=.82 if answer else 1.02)
        if 4 <= i < 36 and (i % 2 == 0 or answer) and i != 26:
            for k in (1, 2):
                p.add("piano", strings[k], start + .021 * k, .248, 4.84 * unit, .14, .61, bright=.78)
        for index, (offset, note, length) in enumerate(tune):
            onset = start + (offset + .093) * unit + rng.normal(0, .009)
            duration = length * unit
            velocity = (.49 - .041 * index) * shape
            if answer:
                music.harmonic(p, note, onset, velocity, duration, pan=-.07, gain=1.39)
            else:
                p.add("piano", note, onset, velocity, duration, .165, 1.27,
                      release=.64, bright=.83)
        if i in (6, 12, 23, 30, 38):
            # A quiet bell two eighths behind the line, like the Unity Park keys.
            p.add("glock", {6: 86, 12: 81, 23: 86, 30: 86, 38: 81}[i],
                  start + (4.2 if i != 38 else 1.95) * unit, .198, 1.12, .35, .347)
        if i in (13, 15, 17, 19, 33, 35):
            p.add("piano", strings[3] + 12, start + 3.77 * unit, .297, 1.96 * unit, .25, .83)
    audio = mix.finish_loop(p.buf, round(total * sampler.SR), 1947, 1.58, .248, -21.5, -4.2)
    assert np.isfinite(audio).all() and abs(sampler.lufs(audio) + 21.5) < 1.1
    assert abs(audio[-1] - audio[0]).max() < .022
    return audio


if __name__ == "__main__":
    mix.OUT = sys.argv[1] if len(sys.argv) > 1 else str(OUT)
    mix.write(render(), "pinckney")
