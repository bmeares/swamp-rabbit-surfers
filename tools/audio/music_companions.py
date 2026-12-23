#!/usr/bin/env python3
"""Companions for the two everyday themes ("Front Porch" and "Main St Keys", tools/audio/music_directions.py), so an hour
of riding does not circle round two loops. The themes themselves are untouched. Same instruments, same room; deterministic.
  porch_roll   "Rolling Home"      trail, day      D major, 96 bpm    ukulele first, the porch tune with a new second strain
  river_waltz  "Carousel Waltz"    trail, day      C major, 3/4       piano, bells and vibraphone in a slow turn
  first_frost  "First Frost"       trail, winter   G major, 72 bpm    the porch tune in bells over a rolling piano
  reedy_glass  "Reedy Glass"       dawn, dusk, night, rain   D major, 60 bpm   water over rocks, no percussion
  coffee_main  "Coffee on Main"    downtown, day   F major, 84 bpm    electric piano, a soft bossa
python3 tools/audio/music_companions.py --write [--only=NAME]   -> game/assets/v2/audio/music_b40/<name>.ogg + manifest.json
Without --write: build/music/<name>.ogg, to listen first.
"""
import json, os, re, subprocess, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sampler as S
import music_synth as M
import music_directions as D
from sampler import SR, place

M.KEYS["C"] = (48, "major")
LUFS = {"porch_roll": -20.5, "river_waltz": -21.0, "first_frost": -21.5, "reedy_glass": -24.5, "coffee_main": -20.5}
STEP = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}

def tune(text):
    """'E5/2 G5/1 -/1': [(beat, midi, beats)]"""
    out, at = [], 0.0
    for name, length in re.findall(r"(-|[A-G][#b]?\d)/([\d.]+)", text):
        if name != "-":
            acc = name.count("#") - name[1:].count("b")
            out.append((at, 12 * (int(name[-1]) + 1) + STEP[name[0]] + acc, float(length)))
        at += float(length)
    return out

def porch_tune(root, stretch=1.0):
    sc = M.SCALE["major"]
    notes = list(D.theme_notes(D.PORCH_THEME, lambda d: root + sc[d % 7] + 12 * (d // 7)))
    return [((b * 4 + e / 2) * stretch, m, (2.5 if strong else 1.0) * stretch) for b, e, m, strong in notes]

def say(p, r, voice, notes, t0, beat, g=1.0, up=0):
    """One melody on one instrument, played by a person: a hair early or late, a hair louder or softer."""
    for at, m, d in notes:
        t, m, d = max(0.0, t0 + at * beat + r.normal(0, .006)), m + up, d * beat
        if voice == "glock": p.add("glock", m, t, r.uniform(.30, .38) * g, min(d, 2.5), pan=.27, release=1.0)
        elif voice == "ukulele": p.add("ukulele", m, t, r.uniform(.5, .6) * g, d, pan=.2, release=.4)
        elif voice == "piano": p.add("piano", m, t, r.uniform(.29, .37) * g, d + .3 * beat, pan=.18, release=1.1, bright=.85)
        elif voice == "vibes": p.add("vibes", m, t, .42 * g, d, attack=.12, release=1.6, bright=.6, gain=.8, pan=.08)
        elif voice == "harmonic": M.harmonic(p, m, t, .36 * g, d * 1.2, pan=.05)
        elif voice == "ep": place(p.buf, D.ep_note(m, .5 * g, d, r), t, .22)

def loop(p, total_s, seed, t60, wet, name, shelf=-4.0):
    return D.finish_loop(p.buf, int(round(total_s * SR)), seed, t60, wet, LUFS[name], shelf_db=shelf)

def shaker(p, r, t0, beat, beats, swing=.5, g=1.0):
    down, up = M.perc("vcsl/shaker/Mid_ShakerLowFaster_Down_*.wav"), M.perc("vcsl/shaker/Mid_ShakerLowFaster_Up_*.wav")
    for k in range(beats):
        place(p.buf, down[r.integers(len(down))] * r.uniform(2.5, 2.9) * g * (1.1 if k == 0 else .9), max(0.0, t0 + k * beat + r.normal(0, .004)), .38)
        place(p.buf, up[r.integers(len(up))] * r.uniform(1.4, 1.8) * g, t0 + (k + swing) * beat + r.normal(0, .004), .42)

def porch_roll():
    r = np.random.default_rng(4201); bpm = 96; beat = 60 / bpm; bar = 4 * beat
    A, B = D.PORCH_PROG, [3, 4, 2, 5, 1, 4, 0, 0]
    second = tune("B4/1.5 A4/.5 B4/1 D5/1  C#5/1.5 B4/.5 A4/2  A4/1.5 F#4/.5 A4/1 C#5/1  D5/1.5 C#5/.5 B4/2 "
                  "G4/1 A4/1 B4/1 E5/1  C#5/1.5 D5/.5 E5/2  F#5/1.5 E5/.5 D5/1 A4/1  D5/3 -/1")
    first = porch_tune(62)
    plan = [(A[:4], [], "sparse", 0), (A, [("ukulele", first, 0)], "arp", 1), (B, [("piano", second, 0)], "travis", 2),
            (A, [("glock", first, 24)], "travis", 2), ([3, 0, 3, 0, 1, 5, 4, 4], [], None, 0),
            (B, [("vibes", second, 0)], "arp", 0), (A, [("ukulele", first, 0), ("glock", first, 24)], "travis", 2),
            (B, [("ukulele", second, 0), ("piano", second, 12)], "travis", 2), (A[:4], [], "sparse", 1)]
    total = sum(len(x[0]) for x in plan); p = M.Part(total * bar + 3); top, trb = 69, [57, 62, 66]; at = 0
    for prog, voices, pat, rhythm in plan:
        for i, deg in enumerate(prog):
            t0 = (at + i) * bar
            M.pad_bar(p, r, t0, bar, "D", deg, "trail", False, .28)
            if pat: top, trb = M.guitar_bar(p, r, t0, beat, "D", deg, pat, top, trb, .3, i % 4 == 3, .85)
            else:
                for j, m in enumerate(M.voices(M.chord_pcs("D", deg), [67, 71, 74], 64, 81)[:2]): M.harmonic(p, m, t0 + (1 + j * 1.5) * beat, .28, 3 * beat, gain=.5)
            if rhythm == 2 and i: M.uke_strum(p, r, t0, beat, "D", deg, .2)
            if rhythm == 2: M.cajon_bar(p, r, t0, beat, .42)
            elif rhythm == 1: shaker(p, r, t0, beat, 4, g=.8)
        for voice, notes, up in voices: say(p, r, voice, notes, at * bar, beat, .85 if len(voices) > 1 else 1.0, up)
        at += len(prog)
    return loop(p, total * bar, 81, 1.7, .26, "porch_roll"), total, bpm

def river_waltz():
    r = np.random.default_rng(4202); bpm = 100; beat = 60 / bpm; bar = 3 * beat
    A = [0, 2, 3, 0, 3, 0, 1, 4, 0, 2, 3, 0, 3, 4, 0, 0]; B = [5, 2, 3, 0, 1, 5, 3, 4]
    first = tune("E5/2 G5/1  G5/2 E5/1  A5/2 G5/1  E5/3  F5/1 E5/1 D5/1  E5/2 C5/1  D5/2 F5/1  D5/3 "
                 "E5/2 G5/1  G5/2 E5/1  A5/2 G5/1  C6/3  A5/1 G5/1 F5/1  D5/2 B4/1  C5/3  -/3")
    second = tune("A5/1 C6/1 B5/1  G5/3  F5/1 A5/1 G5/1  E5/3  D5/1 F5/1 A5/1  E5/2 C5/1  F5/1 A5/1 F5/1  G5/3")
    plan = [(A[:4], [], 1), (A, [("piano", first, 0)], 1), (B, [("ukulele", second, -12)], 1), (A, [("glock", first, 12)], 2),
            ([3, 0, 1, 4, 3, 0, 4, 4], [], 0), (B, [("vibes", second, 0)], 1), (A, [("piano", first, 0), ("glock", first, 12)], 2),
            (B, [("ukulele", second, -12), ("glock", second, 12)], 2), ([3, 4, 0, 0], [], 1)]
    total = sum(len(x[0]) for x in plan); p = M.Part(total * bar + 3); mid = [60, 64, 67]; at = 0
    for prog, voices, full in plan:
        for i, deg in enumerate(prog):
            t0 = (at + i) * bar; b, _ = M.bass_of("C", deg); mid = M.voices(M.chord_pcs("C", deg)[:3], mid, 55, 72)
            M.pad_bar(p, r, t0, bar, "C", deg, "trail", False, .28 if full else .34)
            p.add("guitar", b, max(0.0, t0 + r.normal(0, .005)), .5 if full else .36, bar * .95, pan=-.12, release=.5)
            for k in ((1, 2) if full else (1,)):
                for j, m in enumerate(mid): p.add("guitar", m, t0 + k * beat + j * .012 + r.normal(0, .004), r.uniform(.26, .32) * (1 if k == 1 else .85), beat * 1.1, pan=-.12 + .1 * j, release=.4)
            if full == 2: shaker(p, r, t0, beat, 3, g=.55)
        for voice, notes, up in voices: say(p, r, voice, notes, at * bar, beat, .85 if len(voices) > 1 else 1.0, up)
        at += len(prog)
    return loop(p, total * bar, 82, 2.0, .3, "river_waltz"), total, bpm

ROLL = [0, 7, 14, 16, 14, 7]
def rolling(p, r, t0, bar, root, key_root, vel, n=6, pan=-.2):
    """Root, fifth, ninth and tenth, up and down like water."""
    pcs = [(key_root + s) % 12 for s in M.SCALE["major"]]
    for i in range(n):
        m = root + ROLL[i % 6]
        if m % 12 not in pcs: m -= 1   # minor chords: the lower third, and the ninth that belongs to the key
        p.add("piano", m, max(0.0, t0 + i * bar / n + r.normal(0, .010)), vel * r.uniform(.85, 1.1) * (1.15 if i == 0 else .85), bar * .55, pan=pan + .08 * i, release=1.5, bright=.7)

def first_frost():
    r = np.random.default_rng(4203); bpm = 72; beat = 60 / bpm; bar = 4 * beat
    A, B = D.PORCH_PROG, [5, 3, 0, 4, 5, 3, 4, 0]; roots = [55, 57, 59, 48, 50, 52, 54]
    first = porch_tune(67)
    second = tune("G5/2 F#5/1 E5/1  E5/3 D5/1  D5/2 B4/2  A4/3 B4/1  B4/1 E5/1 G5/2  G5/1.5 F#5/.5 E5/2  D5/1 E5/1 F#5/2  G5/4")
    plan = [(A[:4], [], 1), (A, [("glock", first, 12)], 1), (B, [("vibes", second, 0)], 1), (A, [("piano", first, 0), ("glock", first, 12)], 2),
            ([3, 0, 1, 4], [], 0), (B, [("harmonic", second, 0), ("glock", second, 12)], 1), (A, [("glock", first, 12), ("vibes", first, 0)], 2)]
    total = sum(len(x[0]) for x in plan); p = M.Part(total * bar + 4); at = 0
    for prog, voices, full in plan:
        for i, deg in enumerate(prog):
            t0 = (at + i) * bar
            M.pad_bar(p, r, t0, bar, "G", deg, "night", False, .36)
            if full: rolling(p, r, t0, bar, roots[deg], 7, .19, 8)
            if full == 2: shaker(p, r, t0, beat, 4, g=.45)   # a harness a long way off
            if i % 4 == 3: p.add("glock", M.voices(M.chord_pcs("G", deg), [91, 95, 98], 88, 101)[1], t0 + 3.5 * beat, .16, 1.5, pan=-.35, release=1.4)
        for voice, notes, up in voices: say(p, r, voice, notes, at * bar, beat, .8 if len(voices) > 1 else .95, up)
        at += len(prog)
    return loop(p, total * bar, 83, 2.6, .38, "first_frost"), total, bpm

def reedy_glass():
    r = np.random.default_rng(4204); bpm = 60; beat = 1.0; bar = 4.0
    A, B = [0, 3, 5, 4, 1, 3, 4, 0], [3, 0, 1, 5, 3, 0, 4, 4]; roots = [50, 52, 54, 43, 45, 47, 49]
    slow = porch_tune(62, 2.0)
    swell = tune("B4/2 D5/2  A4/4  G4/2 B4/2  F#4/4  B4/2 D5/2  F#5/4  E5/4  C#5/4")
    plan = [(A, [], 1), (B, [("vibes", swell, 0)], 1),
            ([d for d in D.PORCH_PROG for _ in (0, 1)], [("harmonic", slow, 12)], 1), ([3, 3, 0, 0], [], 0), (A, [("piano", tune("F#5/3 A5/1  B5/4  A5/3 F#5/1  E5/4  G5/3 E5/1  D5/4  C#5/2 E5/2  D5/4"), 0)], 1)]
    total = sum(len(x[0]) for x in plan); p = M.Part(total * bar + 5); at = 0
    for prog, voices, full in plan:
        for i, deg in enumerate(prog):
            t0 = (at + i) * bar
            M.pad_bar(p, r, t0, bar, "D", deg, "night", False, .34)
            if full: rolling(p, r, t0, bar, roots[deg], 2, .2, 6, -.25)
            if i % 4 == 1: p.add("glock", M.voices(M.chord_pcs("D", deg), [86, 90, 93], 84, 98)[r.integers(3)], t0 + 2.5 + r.uniform(0, .6), .17, 2.0, pan=r.uniform(.05, .45), release=1.6)
        for voice, notes, up in voices: say(p, r, voice, notes, at * bar, beat, .8, up)
        at += len(prog)
    return loop(p, total * bar, 84, 3.2, .42, "reedy_glass", -3.0), total, bpm

def coffee_main():
    r = np.random.default_rng(4205); bpm = 84; beat = 60 / bpm; bar = 4 * beat; sw = .54
    F9, D9, G9, C13, A7, D7, B7 = ([57, 60, 64, 67], 41), ([53, 57, 60, 64], 38), ([58, 62, 65, 69], 43), ([58, 62, 64, 69], 36), ([55, 60, 64, 69], 45), ([57, 60, 65, 69], 38), ([57, 62, 65, 69], 46)
    A, B = [F9, D9, G9, C13, A7, D7, G9, C13], [B7, A7, G9, F9, B7, A7, G9, C13]
    first = tune("-/.5 C5/.5 E5/1 D5/.5 C5/1.5  A4/2.5 C5/.5 D5/1  -/.5 D5/.5 F5/1 E5/.5 D5/1.5  A4/1 Bb4/1 D5/1 E5/1 "
                 "-/.5 E5/.5 G5/1 E5/1 C5/1  F5/1.5 E5/.5 D5/2  Bb4/1 D5/1 F5/1 D5/1  C5/3 -/1")
    second = tune("D5/2 F5/2  E5/3 C5/1  D5/2 Bb4/2  C5/3 -/1  F5/1.5 D5/.5 F5/2  G5/1.5 E5/.5 C5/2  D5/1 F5/1 A5/2  G5/3 -/1")
    swing = lambda notes: [(a + (sw - .5 if a % 1 == .5 else 0), m, d) for a, m, d in notes]
    first, second = swing(first), swing(second)
    plan = [(A[:4], [], 1), (A, [("piano", first, 0)], 2), (B, [("vibes", second, 0)], 2), (A, [("ukulele", first, 0)], 2),
            ([B7, A7, G9, C13], [], 0), (B, [("ep", second, 0)], 1), (A, [("piano", first, 0), ("glock", first, 12)], 2), (B, [("vibes", second, 0)], 2), (A[4:], [], 1)]
    total = sum(len(x[0]) for x in plan); p = M.Part(total * bar + 3); kk = D.kick(); slap = M.perc("vcsl/cajon/Cajon_hit1_mp_*.wav"); at = 0
    for prog, voices, drums in plan:
        for i, (ch, root) in enumerate(prog):
            t0 = (at + i) * bar
            for hit, d, v in ([(0, 1.3, .5), (1.5, .9, .38), (3, .8, .36)] if i % 2 == 0 else [(.5, 1.2, .42), (2, 1.0, .4), (3.5, .5, .32)]) if drums else [(0, 3.4, .42)]:
                for j, m in enumerate(ch): place(p.buf, D.ep_note(m, v * r.uniform(.9, 1.05), d * beat, r), t0 + hit * beat + j * .008 + abs(r.normal(0, .004)), -.1 + .07 * j)
            for hit, m, d in ([(0, root, 1.4), (1.5, root + 7, .45), (2, root + 7, 1.4), (3.5, root, .45)] if drums else [(0, root, 3.0)]):
                place(p.buf, D.bass_note(m, d * beat) * .9, t0 + hit * beat, 0.0)
            if drums: shaker(p, r, t0, beat, 4, sw, .9 if drums == 2 else .7)
            if drums == 2:
                for k in (0, 2): place(p.buf, kk * (.75 if k == 0 else .6), t0 + k * beat, 0.0)
                for k in ((1.5, 3) if i % 2 == 0 else (1, 2.5)): place(p.buf, slap[r.integers(len(slap))] * .7, t0 + k * beat + r.normal(0, .004), .12)
        for voice, notes, up in voices: say(p, r, voice, notes, at * bar, beat, .85 if len(voices) > 1 else 1.0, up)
        at += len(prog)
    p.buf = S.lowpass(p.buf, 10000)
    return loop(p, total * bar, 85, 1.3, .22, "coffee_main", -5.0), total, bpm

ALL = {f.__name__: f for f in (porch_roll, river_waltz, first_frost, reedy_glass, coffee_main)}

def render(job):
    name, out = job
    x, bars, bpm = ALL[name]()
    path = os.path.join(out, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "2", path],
                   input=x.astype("<f4").tobytes(), check=True)
    seam = float(np.abs(x[0] - x[-1]).max() / (np.abs(np.diff(x, axis=0)).max() + 1e-9))
    return name, {"secs": round(len(x) / SR, 3), "bars": bars, "bpm": bpm, "lufs": round(float(S.lufs(x)), 1), "tp": round(float(S.true_peak_db(x)), 1), "kb": os.path.getsize(path) // 1024}, seam

if __name__ == "__main__":
    out = os.path.join(D.ROOT, "build/music")
    if "--write" in sys.argv:
        sys.path.insert(0, os.path.join(D.ROOT, "tools")); import srs_write_gate; srs_write_gate.require("game/assets/v2/audio/music_b40")
        out = D.SCORE_OUT
    os.makedirs(out, exist_ok=True)
    only = [a[7:] for a in sys.argv if a.startswith("--only=")]
    man_path = os.path.join(out, "manifest.json")
    man = json.load(open(man_path)) if os.path.exists(man_path) else {}
    with ProcessPoolExecutor(5) as pool:
        for name, info, seam in pool.map(render, [(n, out) for n in ALL if not only or n in only]):
            man[name] = info; print("%-12s %s  seam %.2f" % (name, info, seam), flush=True)
    json.dump(man, open(man_path, "w"), indent=1)
