#!/usr/bin/env python3
"""Under the Dogwoods. A two-minute original for the NOMA Square trio.

Run tools/audio/fetch_samples.sh to install the CC0 instruments. Pass an
output directory to audition a mix without changing the game.
"""
import sys
from pathlib import Path

import numpy as np

import music_directions as mix
import music_synth as music
import sampler
from sampler import place

OUT = Path(__file__).resolve().parents[2] / "game/assets/v3/audio/music"
BEAT = 60 / 96
# Bass, shell voicing, then a colour tone in the guitar's top voice.
CHORDS = {
    "F":  (41, 53, 57, 64, 67, 72),
    "Bb": (34, 53, 58, 62, 67, 72),
    "Fa": (33, 53, 57, 60, 64, 67),
    "D7": (38, 54, 57, 60, 64, 69),
    "Gm": (43, 53, 58, 62, 65, 69),
    "C7": (36, 52, 58, 62, 65, 69),
    "C":  (36, 52, 58, 62, 67, 72),
    "F6": (41, 53, 57, 60, 62, 69),
    "Dm": (38, 53, 57, 60, 64, 69),
    "Am": (33, 52, 55, 60, 64, 69),
    "Eb": (39, 55, 58, 62, 65, 70),
    "Db": (37, 53, 56, 60, 63, 68),
    "Bbm": (34, 53, 58, 61, 67, 70),
}
# Eighth-note grid, pitched from middle C = 60. Pairs of notes at the end of
# one line anticipate the next. The empty bars are for the guitar to answer.
HEAD = [
    [(0,69,2),(3,72,1),(4,76,2),(7,74,1)],
    [(0,72,3),(4,67,1),(5,65,2)],
    [(1,67,1),(2,69,3),(6,72,1),(7,76,1)],
    [(0,78,3),(5,76,1),(6,74,2)],
    [(0,77,2),(3,74,1),(4,70,2),(7,69,1)],
    [(0,67,3),(4,64,2),(6,62,1),(7,64,1)],
    [(0,65,4),(5,69,1),(6,72,3)], [],
]
BRIDGE = [
    [(1,74,2),(4,77,2),(6,81,2)],
    [(0,79,3),(4,76,2),(7,72,1)],
    [(0,74,3),(4,70,2),(6,67,2)],
    [(1,65,1),(2,68,3),(6,72,1),(7,73,1)],
    [(0,74,2),(3,72,2),(6,69,1),(7,67,1)],
    [(0,69,4),(5,67,1),(6,64,1),(7,62,1)],
    [(0,65,2),(3,69,2),(6,70,2)],
    [(0,67,3),(5,64,1),(6,65,1),(7,67,1)],
]
A = "F Bb Fa D7 Gm C7 F6 C".split()
B = "Dm Am Eb Db Bb Fa Gm C".split()
OUTRO = "Bb Bbm Fa D7 Gm C7 F6 F".split()
SECTIONS = [A, A, B, A, B, OUTRO]


def render():
    rng = np.random.default_rng(20531)
    progression = sum(SECTIONS, [])
    length = len(progression) * 4 * BEAT
    p = music.Part(length)
    kick = mix.kick()
    slap = music.perc("vcsl/cajon/Cajon_hit1_mp_*.wav")
    down = music.perc("vcsl/shaker/Mid_ShakerLowFaster_Down_*.wav")
    up = music.perc("vcsl/shaker/Mid_ShakerLowFaster_Up_*.wav")

    def pick(xs):
        return xs[int(rng.integers(len(xs)))]

    for i, chord in enumerate(progression):
        verse, row = divmod(i, 8)
        bass, *voicing = CHORDS[chord]
        thin = i < 4 or i in (31,32,33,46,47)
        rest = i == 47
        rub = (.84, 1., .92, 1.02, .89, .92)[verse]

        def t(eighth):
            return (i * 4 + eighth // 2 + .577 * (eighth % 2)) * BEAT + .017 + rng.normal(0, .004)

        # Split keys. A long left-hand note, a short answer and a gentle
        # chromatic pickup on the way back to the first bar.
        if not rest:
            place(p.buf, mix.bass_note(bass, BEAT * (2.2 if thin else 1.44)), t(0), 0., .81)
            if not thin:
                dest = CHORDS[progression[i+1]][0]
                place(p.buf, mix.bass_note(bass+7, BEAT*.38), t(5), -.014, .6)
                place(p.buf, mix.bass_note(dest-1 if row in (3,7) else bass, BEAT*.81), t(6), 0., .68)
        for when, duration in ([(0,2.32)] if thin else [(0,1.07),(3,.44),(6,.55)]):
            for j, note in enumerate(voicing[:4]):
                vel = (.43 if when == 0 else .271) * rub
                place(p.buf, mix.ep_note(note, vel, BEAT*duration, rng), t(when)+j*.007, -.31+j*.059)
        # Rolled chord on two and four, then a short, clear upper-string reply.
        if not rest:
            for pos in ([2] if thin else [2, 6]):
                for j, note in enumerate(voicing[1:]):
                    p.add("guitar", note, t(pos) + j*.014, rng.uniform(.23,.32), BEAT*.57,
                          pan=.27, gain=.7, release=.16)
        if row in (1, 3, 7) and verse != 2 or i in (33, 38, 46):
            for k, j in enumerate([2, 3, 4, 3, 1]):
                p.add("guitar", voicing[j], t(k+3), (.51-.045*k)*rub, BEAT*1.41,
                      pan=.2, gain=1.08)

        tune = (BRIDGE if verse in (2, 4) else HEAD)[row]
        if verse == 5 and row < 2:
            tune = [[(0,70,2),(3,72,1),(4,77,2),(7,74,1)],
                    [(0,73,3),(5,70,2)]][row]
        if verse == 3 and row in (1,5):
            tune = [[(0,72,2),(3,74,1),(4,77,2),(6,79,2)],
                    [(0,76,2),(3,74,1),(4,72,2),(7,67,1)]][row//4]
        for k, (e, note, beats) in enumerate(tune):
            vel = (.49 - .033*k) * rub
            at, dur = t(e)+.015, beats*.455*BEAT
            if verse in (1,4) or (verse in (2,5) and row < 4):
                p.add("vibes", note, at, vel, dur, .04, 1.28, release=.61, bright=.82)
                if verse == 1 and k == 0:
                    p.add("piano", note-12, at+.014, .28, dur, -.16, .66)
            else:
                p.add("piano", note, at, vel, dur, -.05, 1.33, release=.53, bright=.91)
        if i in (6,14,23,30,39,46):
            p.add("glock", 79 if row == 7 else 81, t(5)+.019, .213, .93, .31, .395)
        if not rest:
            for beat in range(4):
                if not thin and beat % 2 == 0:
                    place(p.buf, kick, t(2*beat)-.005, 0., .71 if beat == 0 else .53)
                if not thin and beat % 2:
                    place(p.buf, pick(slap), t(beat*2)+.007, .14, .83)
                if not thin or beat % 2:
                    place(p.buf, pick(down), t(beat*2), .39, rng.uniform(1.9,2.38))
                    place(p.buf, pick(up), t(beat*2+1), .41, rng.uniform(1.35,1.73))
    audio = mix.finish_loop(p.buf, round(length * sampler.SR), 2066, 1.3, .21, -20.5, -4.2)
    assert np.isfinite(audio).all() and abs(sampler.lufs(audio)+20.5)<1.1
    assert np.max(np.abs(audio[-1]-audio[0])) < .022
    return audio


if __name__ == "__main__":
    mix.OUT = sys.argv[1] if len(sys.argv) > 1 else str(OUT)
    mix.write(render(), "noma")
