#!/usr/bin/env python3
"""b40 FEEL: three 30 s music direction samples for Bennett to choose from (the in-game score is not changed).

python3 tools/audio/music_directions.py [out_dir]     (default build/b40/feel/music; samples: tools/audio/fetch_samples.sh)
Writes <out>/A_front_porch.ogg, B_reedy_glass.ogg, C_main_st_keys.ogg (48 kHz stereo Vorbis) and README.txt.
Same CC0 instruments and room as tools/audio/music_synth.py (guitar, ukulele, piano, glockenspiel, organ flue, bowed
vibraphone, cajon, shaker); C adds a small synthesized electric piano, bass and kick. Deterministic (fixed seeds).
"""
import os, sys, subprocess
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sampler as S
import music_synth as M
from sampler import SR, place

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
OUT = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("--") else os.path.join(ROOT, "build/b40/feel/music")
SECS = 30.0
TARGET_LUFS = -20.0

def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12)

def finish(buf, seed, t60, wet, shelf_db=-4.0):
    x = S.warm(S.room(buf, seed, t60, wet), shelf_db=shelf_db)
    n = int(SECS * SR)
    x = x[:n].copy()
    f = int(2.0 * SR)
    x[-f:] *= np.cos(0.5 * np.pi * np.linspace(0, 1, f))[:, None] ** 2
    x[:64] *= np.linspace(0, 1, 64)[:, None]
    x -= x.mean(0)
    g = 10 ** ((TARGET_LUFS - S.lufs(x)) / 20)
    x = x * g
    x = x * S.limit_gain(x, -2.0)[:, None]
    tp = S.true_peak_db(x)
    if tp > -1.5:
        x *= 10 ** ((-1.5 - tp) / 20)
    return x

def write(x, name):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "5", path],
                   input=x.astype("<f4").tobytes(), check=True)
    print("wrote %s  %.1f LUFS  %.1f dBTP" % (path, S.lufs(x), S.true_peak_db(x)))

# --- A: Front Porch -------------------------------------------------------------------------------------------------
def front_porch():
    """G major, 84 bpm: fingerpicked nylon guitar and ukulele strums under a hummable glockenspiel / ukulele theme
    (the "Swamp Rabbit" tune), light cajon and shaker from bar 3."""
    r = np.random.default_rng(4001)
    beat = 60 / 84
    bar = 4 * beat
    p = M.Part(SECS + 2)
    key = "G"
    prog = [0, 4, 5, 3, 0, 4, 3, 0, 0, 3, 4]  # I V vi IV | I V IV I | I IV V
    # the theme, scale steps above G4 per eighth (None = rest), 8 bars then a 2-bar tag
    theme = [[4, None, 2, 4, 5, None, 4, 2], [1, None, None, 2, 1, None, -1, None], [0, None, 2, 4, 7, None, 5, 4], [3, None, None, 2, 3, 4, 5, None],
             [4, None, 2, 4, 5, None, 7, 9], [8, None, 7, None, 5, 4, 3, None], [3, None, 4, 5, 4, None, 1, 2], [0, None, None, None, None, None, None, None],
             [4, None, 5, 7, 9, None, 7, None], [8, None, 7, 5, 4, None, 2, None], [0, None, None, None, None, None, None, None]]
    sc = M.SCALE["major"]
    deg_to_midi = lambda d: 67 + sc[d % 7] + 12 * (d // 7)
    top, trb = 71, [59, 62, 67]
    for b, deg in enumerate(prog):
        t0 = b * bar
        if t0 > SECS: break
        top, trb = M.guitar_bar(p, r, t0, beat, key, deg, "travis" if b >= 2 else "sparse", top, trb, 0.25, b % 4 == 3, 0.9)
        if b >= 1:
            M.uke_strum(p, r, t0, beat, key, deg, 0.26)
        if b >= 2:
            M.cajon_bar(p, r, t0, beat, 0.55)
        lead = "glock" if b < 4 or b >= 8 else "ukulele"
        for e, st in enumerate(theme[b] if b < len(theme) else []):
            if st is None: continue
            dur = beat * (2.5 if e in (0, 4) else 1.0)
            m = deg_to_midi(st) + (12 if lead == "glock" else 0)
            p.add(lead, m, t0 + e * beat / 2 + r.normal(0, 0.005), r.uniform(0.34, 0.42) if lead == "glock" else r.uniform(0.5, 0.6), dur,
                  pan=0.22, release=0.9 if lead == "glock" else 0.4)
    return finish(p.buf, 11, 1.7, 0.26)

# --- B: Reedy Glass ---------------------------------------------------------------------------------------------------
def reedy_glass():
    """D Lydian colour, 60 bpm, lots of air: organ-flue pad and bowed vibraphone swells, a slow piano figure that
    repeats like water over rocks, glockenspiel droplets. Sable / Firewatch-like; no percussion."""
    r = np.random.default_rng(4002)
    beat = 1.0
    bar = 4 * beat
    p = M.Part(SECS + 4)
    key = "D"
    prog = [0, 4, 1, 0, 3, 4, 0, 0]  # I V ii I IV V I (two bars of D to rest)
    for b, deg in enumerate(prog):
        t0 = b * bar
        if t0 > SECS: break
        M.pad_bar(p, r, t0, bar, key, deg, "night", b == len(prog) - 1, 0.34)
    # the water figure: D A E F# (the Lydian G# as a grace on the turn), piano, rolling eighth-note triplets
    fig = [62, 69, 76, 78, 76, 69]
    for b in range(7):
        t0 = b * bar
        shift = {1: -3, 2: -2, 4: 5, 5: -3}.get(b, 0)
        for i, m in enumerate(fig):
            t = t0 + i * beat * 2 / 3 + r.normal(0, 0.012)
            p.add("piano", m + shift, t, r.uniform(0.18, 0.26) * (1.0 if i == 0 else 0.8), 2.4, pan=-0.25 + 0.1 * i, release=1.6)
        if b in (2, 5):
            p.add("piano", 80, t0 + 3.0, 0.2, 2.0, pan=0.3, release=1.8)  # G#: the Lydian lift
    for t, m in [(5.5, 86), (13.2, 90), (17.8, 88), (21.6, 93), (26.0, 86)]:  # droplets
        p.add("glock", m + 12, t, 0.2, 2.0, pan=r.uniform(0.1, 0.5), release=1.6)
    for t, m, d in [(0.5, 74, 7.0), (8.4, 81, 7.0), (16.2, 78, 7.5), (24.0, 74, 5.0)]:  # long bowed swells
        p.add("vibes", m, t, 0.36, d, attack=2.2, release=2.0, bright=0.5, pan=0.15, gain=0.6)
    return finish(p.buf, 23, 3.2, 0.44, shelf_db=-3.0)

# --- C: Main St Keys ------------------------------------------------------------------------------------------------
def ep_note(m, vel, dur, rng):
    """A small FM electric piano (tine + bell bark, slow tremolo), stereo."""
    f = mtof(m)
    rel = 0.25
    n = int((dur + rel + 1.5) * SR)
    t = np.arange(n) / SR
    idx = (0.8 + 2.2 * vel) * np.exp(-t / 0.35) + 0.25
    y = np.sin(2 * np.pi * f * t + idx * np.sin(2 * np.pi * f * t))
    y += 0.08 * vel * np.sin(2 * np.pi * f * 14.0 * t) * np.exp(-t / 0.015)
    env = np.exp(-t / (1.6 + 40.0 / f)) * np.minimum(t / 0.003, 1.0)
    off = t > dur
    env[off] *= np.exp(-(t[off] - dur) / (rel / 3))
    y *= env * vel
    trem = 0.5 + 0.5 * np.sin(2 * np.pi * 4.2 * t + rng.uniform(0, 6.28))
    return np.stack([y * (0.6 + 0.4 * trem), y * (1.0 - 0.4 * trem)], 1) * 0.5

def bass_note(m, dur):
    f = mtof(m)
    n = int((dur + 0.3) * SR)
    t = np.arange(n) / SR
    y = np.sin(2 * np.pi * f * t) + 0.25 * np.sin(4 * np.pi * f * t) + 0.08 * np.sin(6 * np.pi * f * t)
    env = np.exp(-t / 0.9) * np.minimum(t / 0.008, 1.0) * np.where(t > dur, np.exp(-(t - dur) / 0.06), 1.0)
    y = S.lowpass(np.stack([y * env] * 2, 1), 700)
    return y * 0.42

def kick():
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    f = 48 + 70 * np.exp(-t / 0.03)
    y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.16)
    return np.stack([y, y], 1) * 0.5

def main_st_keys():
    """A minor / C, 76 bpm, lazily swung: warm electric-piano sevenths, round bass, soft kick, cajon slap and shaker,
    a little piano melody on top; a Saturday-morning-on-Main-St groove (lo-fi, no vinyl crackle)."""
    r = np.random.default_rng(4003)
    beat = 60 / 76
    bar = 4 * beat
    sw = beat * 0.58  # swung eighth
    p = M.Part(SECS + 2)
    chords = [([57, 60, 64, 67], 45), ([53, 57, 60, 64], 41), ([55, 59, 62, 65], 43), ([52, 55, 59, 64], 40)]  # Am7 Fmaj7 G7 Em7
    mel = [[None, 76, None, 74, 72, None, 69, None], [72, None, None, 69, 67, None, None, None], [None, 74, 72, 74, 76, None, 74, None], [71, None, None, None, None, None, None, None]]
    kk = kick()
    slap = M.perc("vcsl/cajon/Cajon_hit1_mp_*.wav")
    down, up = M.perc("vcsl/shaker/Mid_ShakerLowFaster_Down_*.wav"), M.perc("vcsl/shaker/Mid_ShakerLowFaster_Up_*.wav")
    pk = lambda xs: xs[r.integers(len(xs))]
    nb = int(SECS / bar) + 1
    for b in range(nb):
        t0 = b * bar
        ch, root = chords[b % 4]
        # keys: on 1 and the swung "and" of 2, voiced a little differently each pass
        for hit, d, v in [(0.0, beat * 1.4, 0.55), (beat + sw, beat * 2.2, 0.42)]:
            for j, m in enumerate(ch):
                place(p.buf, ep_note(m + (12 if (b // 4) % 2 and j == 0 else 0), v * r.uniform(0.9, 1.05), d, r), t0 + hit + j * 0.008 + r.normal(0, 0.004), -0.1 + 0.07 * j)
        for hit, m, d in [(0.0, root, beat * 1.5), (beat * 2 + sw, root + 7, beat * 0.4), (beat * 3, root, beat * 0.9)]:
            place(p.buf, bass_note(m, d), t0 + hit, 0.0)
        if b >= 1:
            for k in range(4):
                tb = t0 + k * beat
                if k in (0, 2): place(p.buf, kk * (0.9 if k == 0 else 0.7), tb, 0.0)
                if k in (1, 3): place(p.buf, pk(slap) * 1.1, tb + r.normal(0, 0.004), 0.12)
                place(p.buf, pk(down) * r.uniform(2.6, 3.0), tb + r.normal(0, 0.004), 0.38)
                place(p.buf, pk(up) * r.uniform(1.6, 2.0), tb + sw + r.normal(0, 0.004), 0.42)
        if b >= 2:
            for e, m in enumerate(mel[(b - 2) % 4]):
                if m is None: continue
                t = t0 + (e // 2) * beat + (sw if e % 2 else 0.0) + r.normal(0, 0.006)
                p.add("piano", m, t, r.uniform(0.34, 0.42), beat * (2.0 if e in (0, 4) else 0.8), pan=0.2, release=0.6)
    # a touch of tape wobble: slow pitch drift by resampling the mix through a 0.3 Hz delay modulation
    x = p.buf
    n = len(x)
    tt = np.arange(n)
    d = 0.0012 * SR * (1 + np.sin(2 * np.pi * 0.3 * tt / SR))
    idx = np.clip(tt - d, 0, n - 1)
    lo = np.floor(idx).astype(int)
    fr = (idx - lo)[:, None]
    x = x[lo] * (1 - fr) + x[np.minimum(lo + 1, n - 1)] * fr
    x = S.lowpass(x, 9000)
    return finish(x, 31, 1.2, 0.2, shelf_db=-5.0)

README = """Swamp Rabbit Surfers: music direction samples (b40 FEEL). 30 s each, same CC0 instruments as the current score
(tools/audio/music_directions.py renders them). The game's music is unchanged until Bennett picks one.

A_front_porch.ogg  Front Porch (folk, A Short Hike-like). G major at 84 bpm. Fingerpicked nylon guitar and ukulele
  strums carry a hummable "Swamp Rabbit" theme on glockenspiel, handed to the ukulele in the middle, with light cajon
  and shaker from bar 3. It's warm, sunny and melodic: a tune you could whistle on the trail. It's the closest to
  today's score, but with a recurring theme instead of drifting fragments, so missions and the title could quote it.

B_reedy_glass.ogg  Reedy Glass (ambient, Sable / Firewatch-like). D with a Lydian lift at 60 bpm and no
  percussion. Organ-flue pads and bowed vibraphone swells breathe under a slow rolling piano figure, like water over
  the falls' rocks, with the odd glockenspiel droplet. It's spacious and contemplative, sitting under the nature
  ambience instead of over it. It fits golden hour on the river and night rides, and it leaves the most room for the
  falls and the birds.

C_main_st_keys.ogg  Main St Keys (lo-fi, warm groove). A minor to C at 76 bpm, lazily swung. Electric-piano
  sevenths, round bass, a soft kick, cajon slap and shaker, a small piano melody and a touch of tape wobble. It's
  relaxed and urban, like Saturday morning coffee on Main St. It would suit downtown and menus best. It could be the
  downtown layer with A or B on the trail.
"""

# ==================================================================================================================
# b40 score: Bennett picked "A + C layered" (2026-10-07). Full-length seamless loops, several minutes each, built from
# 8-bar sections that change lead, progression, accompaniment and density (with breathing sections for the ambience):
#   porch_day   A Front Porch: trail, nature, home, title screen              G major, 84 bpm, 68 bars (~3.2 min)
#   porch_soft  A at night / in rain: harmonics, soft piano, pad, no drums     G major, 70 bpm, 48 bars (~2.7 min)
#   keys_day    C Main St Keys: downtown core and menus                        A minor, 76 bpm, 64 bars (~3.4 min)
#   keys_soft   C at night / in rain: keys, bass, piano, no drums              A minor, 66 bpm, 44 bars (~2.7 min)
# python3 tools/audio/music_directions.py --score --write   -> game/assets/v2/audio/music_b40/<name>.ogg + manifest.json
SCORE_OUT = os.path.join(ROOT, "game/assets/v2/audio/music_b40")
SCORE_LUFS = {"porch_day": -20.5, "porch_soft": -25.5, "keys_day": -20.5, "keys_soft": -25.5}
PORCH_THEME = [[4, None, 2, 4, 5, None, 4, 2], [1, None, None, 2, 1, None, -1, None], [0, None, 2, 4, 7, None, 5, 4], [3, None, None, 2, 3, 4, 5, None],
               [4, None, 2, 4, 5, None, 7, 9], [8, None, 7, None, 5, 4, 3, None], [3, None, 4, 5, 4, None, 1, 2], [0, None, None, None, None, None, None, None]]
PORCH_PROG = [0, 4, 5, 3, 0, 4, 3, 0]

def fold_loop(buf, n):
    """Wrap everything past the loop length back onto the start: the last sample runs straight into the first."""
    x = buf[:n].copy()
    k = n
    while k < len(buf):
        m = min(n, len(buf) - k)
        x[:m] += buf[k:k + m]
        k += m
    return x

def finish_loop(buf, n, seed, t60, wet, lufs, shelf_db=-4.0):
    x = fold_loop(buf, n)
    x = S.warm(S.room(x, seed, t60, wet, fold=True), shelf_db=shelf_db)
    x -= x.mean(0)
    x *= 10 ** ((lufs - S.lufs(x)) / 20)
    x *= S.limit_gain(x, -3.0)[:, None]
    tp = S.true_peak_db(x)
    if tp > -2.0:
        x *= 10 ** ((-2.0 - tp) / 20)
    return x

def theme_notes(theme, deg_to_midi):
    for b, bar in enumerate(theme):
        for e, st in enumerate(bar):
            if st is not None:
                yield b, e, deg_to_midi(st), e in (0, 4)

def porch(soft=False):
    r = np.random.default_rng(4101 if not soft else 4102)
    bpm = 70 if soft else 84
    beat = 60 / bpm
    bar = 4 * beat
    key = "G"
    sc = M.SCALE["major"]
    d2m = lambda d: 67 + sc[d % 7] + 12 * (d // 7)
    P = M.PROGS["major"]
    if soft:   # (prog, lead, guitar pattern, uke, cajon, pad velocity)
        plan = [(PORCH_PROG, None, "sparse", False, False, 0.36), (PORCH_PROG, "theme_harm", "sparse", False, False, 0.34),
                (P[5], "gen_piano", "sparse", False, False, 0.36), (P[1], "breathe", None, False, False, 0.30),
                (PORCH_PROG, "theme_piano", "sparse", False, False, 0.34), (P[8], "gen_vibes", "sparse", False, False, 0.32)]
    else:
        plan = [(PORCH_PROG, None, "sparse", False, False, 0.34), (PORCH_PROG, "theme_glock", "travis", True, True, 0.32),
                (PORCH_PROG, "theme_uke", "arp", False, True, 0.32), (P[3], "gen_piano", "travis", True, True, 0.34),
                (P[1], "breathe", None, False, False, 0.30), (P[6], "gen_vibes", "arp", False, False, 0.34),
                (P[4], "gen_glock", "travis", True, True, 0.32), (PORCH_PROG, "theme_full", "travis", True, True, 0.32),
                (PORCH_PROG[:4], None, "sparse", False, False, 0.34)]
    total = sum(len(s[0]) for s in plan)
    n = int(round(total * bar * SR))
    p = M.Part(total * bar + 2)
    top, trb = 71, [59, 62, 67]
    b0 = 0
    for si, (prog, lead, pat, uke, caj, padv) in enumerate(plan):
        t_sec = b0 * bar
        for i, deg in enumerate(prog):
            t0 = (b0 + i) * bar
            M.pad_bar(p, r, t0, bar, key, deg, "night" if soft else "trail", False, padv * (1.15 if lead == "breathe" else 1.0))
            if pat:
                dyn = (0.7 if soft else 0.85) * (0.9 + 0.15 * np.sin(np.pi * i / len(prog)))
                top, trb = M.guitar_bar(p, r, t0, beat, key, deg, pat, top, trb, 0.5 if soft else 0.3, i % 4 == 3, dyn)
            if uke and i > 0:
                M.uke_strum(p, r, t0, beat, key, deg, 0.22)
            if caj:
                M.cajon_bar(p, r, t0, beat, 0.45 if i else 0.3)
            if lead == "breathe" and i % 2 == 0:  # space for the birds: a few guitar harmonics over the pad
                for j, m in enumerate(M.voices(M.chord_pcs(key, deg), [67, 71, 74], 64, 81)[:2]):
                    M.harmonic(p, m, t0 + (1 + j * 1.5) * beat, 0.26, 3 * beat, gain=0.5)
        if lead and lead.startswith("theme"):
            for b, e, m, strong in theme_notes(PORCH_THEME[:len(prog)], d2m):
                t = t_sec + b * bar + e * beat / 2 + r.normal(0, 0.005)
                d = beat * (2.5 if strong else 1.0)
                if lead == "theme_glock":
                    p.add("glock", m + 12, t, r.uniform(0.32, 0.4), min(d, 2.5), pan=0.25, release=0.9)
                elif lead == "theme_uke":
                    p.add("ukulele", m, t, r.uniform(0.5, 0.6), d, pan=0.22, release=0.4)
                elif lead == "theme_harm":
                    M.harmonic(p, m, t, 0.36, d * 1.2, pan=0.1)
                elif lead == "theme_piano":
                    p.add("piano", m, t, r.uniform(0.24, 0.3), d + 0.4, pan=0.2, release=1.2, bright=0.7)
                else:  # theme_full: glock on top, ukulele an octave under
                    p.add("glock", m + 12, t, r.uniform(0.3, 0.36), min(d, 2.5), pan=0.3, release=0.9)
                    p.add("ukulele", m, t + 0.01, r.uniform(0.42, 0.5), d, pan=-0.1, release=0.4)
        elif lead and lead.startswith("gen"):
            fam = {"gen_piano": 2, "gen_vibes": 5, "gen_glock": 6}[lead]
            ins = {"gen_piano": ("piano", 67, 84), "gen_vibes": ("vibes", 64, 81), "gen_glock": ("glock", 81, 96)}[lead]
            def play(m, t, d, a, ins=ins, t_sec=t_sec):
                if ins[0] == "piano":
                    p.add("piano", m, t_sec + t, (0.26 if soft else 0.32) * a * r.uniform(0.9, 1.08), d + 0.5 * beat, pan=0.22, release=1.3, bright=0.7 if soft else 1.0)
                elif ins[0] == "vibes":
                    p.add("vibes", m, t_sec + t, 0.42, d, attack=0.25, release=1.8, bright=0.6, gain=0.8)
                else:
                    p.add("glock", m, t_sec + t, 0.28 * a, min(d, 2.5), pan=0.3, release=1.0, gain=4.0)
            M.melody(r, key, prog, beat, fam, ins[1], ins[2], len(prog) * bar - 0.5, play, slow=soft or ins[0] == "vibes", sparse=soft or ins[0] == "glock")
        b0 += len(prog)
    lufs = SCORE_LUFS["porch_soft" if soft else "porch_day"]
    return finish_loop(p.buf, n, 61 if soft else 51, 2.4 if soft else 1.7, 0.36 if soft else 0.26, lufs), total, bpm

# C: Main St Keys. Chords as (voicing, bass root, scale degree in A minor for melody snapping)
KEYS_A = [([57, 60, 64, 67], 45, 0), ([53, 57, 60, 64], 41, 5), ([55, 59, 62, 65], 43, 6), ([52, 55, 59, 62], 40, 4)]   # Am7 Fmaj7 G7 Em7
KEYS_B = [([53, 57, 60, 62], 38, 3), ([55, 59, 62, 65], 43, 6), ([55, 59, 60, 64], 48, 2), ([55, 57, 60, 64], 45, 0),     # Dm7 G7 Cmaj7 Am7
          ([53, 57, 60, 64], 41, 5), ([50, 55, 59, 62], 40, 4), ([53, 57, 60, 62], 38, 3), ([52, 56, 59, 62], 40, 4)]    # Fmaj7 Em7 Dm7 E7
KEYS_THEME = [[None, 76, None, 74, 72, None, 69, None], [72, None, None, 69, 67, None, None, None], [None, 74, 72, 74, 76, None, 74, None], [71, None, None, None, None, None, None, None]]

def keys(soft=False):
    r = np.random.default_rng(4103 if not soft else 4104)
    bpm = 66 if soft else 76
    beat = 60 / bpm
    bar = 4 * beat
    sw = beat * 0.58
    A2, B = KEYS_A * 2, KEYS_B
    if soft:   # (chords, lead, drums, bass)
        plan = [(A2, None, 0, True), (A2, "theme_piano", 0, True), (B, "gen_vibes", 0, True), (A2, "theme_ep", 0, True), (A2[:4], None, 0, False)]
    else:
        plan = [(A2, None, 0, True), (A2, "theme_piano", 2, True), (A2, "theme_glock", 2, True), (B, "gen_piano", 2, True),
                (A2, "breakdown", 1, False), (B, "gen_ep", 2, True), (A2, "theme_piano", 2, True), (A2[:4], None, 1, True)]
    total = sum(len(s[0]) for s in plan)
    n = int(round(total * bar * SR))
    p = M.Part(total * bar + 2)
    kk = kick()
    slap = M.perc("vcsl/cajon/Cajon_hit1_mp_*.wav")
    down, up = M.perc("vcsl/shaker/Mid_ShakerLowFaster_Down_*.wav"), M.perc("vcsl/shaker/Mid_ShakerLowFaster_Up_*.wav")
    pk = lambda xs: xs[r.integers(len(xs))]
    b0 = 0
    for si, (chords, lead, drums, bass) in enumerate(plan):
        t_sec = b0 * bar
        for i, (ch, root, deg) in enumerate(chords):
            t0 = (b0 + i) * bar
            ev = 0.42 if soft else 0.55
            hits = [(0.0, beat * 2.6, ev)] if soft or lead == "breakdown" else [(0.0, beat * 1.4, ev), (beat + sw, beat * 2.2, ev * 0.78)]
            if not soft and si % 2 == 1 and i % 2 == 1:
                hits.append((beat * 3 + sw, beat * 0.6, ev * 0.6))  # a little push into the next bar
            for hit, d, v in hits:
                for j, m in enumerate(ch):
                    place(p.buf, ep_note(m + (12 if (si % 2 and j == 0) else 0), v * r.uniform(0.9, 1.05), d, r), t0 + hit + j * 0.008 + r.normal(0, 0.004), -0.1 + 0.07 * j)
            if bass:
                pat = [(0.0, root, beat * 2.5)] if soft else [(0.0, root, beat * 1.5), (beat * 2 + sw, root + 7, beat * 0.4), (beat * 3, root, beat * 0.9)]
                for hit, m, d in pat:
                    place(p.buf, bass_note(m, d) * (0.8 if soft else 1.0), t0 + hit, 0.0)
            for k in range(4):
                tb = t0 + k * beat
                if drums == 2:
                    if k in (0, 2): place(p.buf, kk * (0.9 if k == 0 else 0.7), tb, 0.0)
                    if k in (1, 3): place(p.buf, pk(slap) * 1.1, tb + r.normal(0, 0.004), 0.12)
                if drums >= 1:
                    place(p.buf, pk(down) * r.uniform(2.6, 3.0) * (1.0 if drums == 2 else 0.8), tb + r.normal(0, 0.004), 0.38)
                    place(p.buf, pk(up) * r.uniform(1.6, 2.0) * (1.0 if drums == 2 else 0.8), tb + sw + r.normal(0, 0.004), 0.42)
            if lead == "breakdown" and i % 2 == 0:  # the street breathes: a soft vibes tone over the keys
                p.add("vibes", ch[-1] + 12, t0 + beat * 0.5, 0.34, bar * 1.6, attack=0.6, release=1.6, bright=0.5, gain=0.5)
        if lead and lead.startswith("theme"):
            for rep in range(len(chords) // 4):
                for b, row in enumerate(KEYS_THEME):
                    for e, m in enumerate(row):
                        if m is None: continue
                        if rep == 1 and b == 3: m = 69  # second pass resolves to A
                        t = t_sec + (rep * 4 + b) * bar + (e // 2) * beat + (sw if e % 2 else 0.0) + r.normal(0, 0.006)
                        d = beat * (2.0 if e in (0, 4) else 0.8)
                        if lead == "theme_piano":
                            p.add("piano", m, t, r.uniform(0.32, 0.4) * (0.75 if soft else 1.0), d, pan=0.2, release=0.6, bright=0.7 if soft else 1.0)
                        elif lead == "theme_glock":
                            p.add("glock", m + 12, t, r.uniform(0.26, 0.32), min(d, 2.0), pan=0.3, release=0.8)
                        else:
                            place(p.buf, ep_note(m + 12, 0.5, d, r), t, 0.25)
        elif lead and lead.startswith("gen"):
            prog = [c[2] for c in chords]
            def play(m, t, d, a, lead=lead, t_sec=t_sec):
                if lead == "gen_piano":
                    p.add("piano", m, t_sec + t, 0.34 * a * r.uniform(0.9, 1.08), d + 0.3 * beat, pan=0.22, release=0.8)
                elif lead == "gen_vibes":
                    p.add("vibes", m, t_sec + t, 0.4, d, attack=0.25, release=1.8, bright=0.6, gain=0.75)
                else:
                    place(p.buf, ep_note(m + 12, 0.5 * a, d, r), t_sec + t, 0.25)
            lo, hi = (64, 81) if lead != "gen_ep" else (57, 72)
            M.melody(r, "Am", prog, beat, {"gen_piano": 4, "gen_vibes": 1, "gen_ep": 7}[lead], lo, hi, len(chords) * bar - 0.5, play,
                     slow=lead == "gen_vibes", sparse=soft)
        b0 += len(chords)
    x = fold_loop(p.buf, n)
    # tape wobble with a whole number of cycles per loop (seamless)
    cyc = max(1, round(0.3 * n / SR))
    tt = np.arange(n)
    dly = 0.0012 * SR * (1 + np.sin(2 * np.pi * cyc * tt / n))
    idx = (tt - dly) % n
    lo_i = np.floor(idx).astype(int)
    fr = (idx - lo_i)[:, None]
    x = x[lo_i] * (1 - fr) + x[(lo_i + 1) % n] * fr
    x = S.lowpass(x, 8000 if soft else 9000)
    lufs = SCORE_LUFS["keys_soft" if soft else "keys_day"]
    return finish_loop(x, n, 71 if soft else 31, 1.6 if soft else 1.2, 0.28 if soft else 0.2, lufs, shelf_db=-5.0), total, bpm

def render_score():
    import json
    os.makedirs(SCORE_OUT, exist_ok=True)
    man = {}
    for name, fn in [("porch_day", lambda: porch(False)), ("porch_soft", lambda: porch(True)), ("keys_day", lambda: keys(False)), ("keys_soft", lambda: keys(True))]:
        x, bars, bpm = fn()
        path = os.path.join(SCORE_OUT, name + ".ogg")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "2", path],
                       input=x.astype("<f4").tobytes(), check=True)
        man[name] = {"secs": round(len(x) / SR, 3), "bars": bars, "bpm": bpm, "lufs": round(S.lufs(x), 1), "tp": round(S.true_peak_db(x), 1),
                     "kb": os.path.getsize(path) // 1024}
        print("wrote %-11s %6.1f s %3d bars %3d bpm %6.1f LUFS %5.1f dBTP %5d KB" % (name, man[name]["secs"], bars, bpm, man[name]["lufs"], man[name]["tp"], man[name]["kb"]), flush=True)
    json.dump(man, open(os.path.join(SCORE_OUT, "manifest.json"), "w"), indent=1)

if __name__ == "__main__" and "--score" in sys.argv:
    sys.path.insert(0, os.path.join(ROOT, "tools")); import srs_write_gate; srs_write_gate.require("game/assets/v2/audio/music_b40")
    render_score()
    sys.exit(0)

if __name__ == "__main__":
    write(front_porch(), "A_front_porch")
    write(reedy_glass(), "B_reedy_glass")
    write(main_st_keys(), "C_main_st_keys")
    open(os.path.join(OUT, "README.txt"), "w").write(README)
