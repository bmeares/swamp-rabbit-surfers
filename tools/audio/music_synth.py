#!/usr/bin/env python3
"""Generative ambient score, warm acoustic, played on real sampled instruments (tools/audio/sampler.py).

python3 tools/audio/music_synth.py [-j N] [name ...]   (samples: tools/audio/fetch_samples.sh first)
Writes game/assets/v2/audio/music/<mood>_<key>_<n>.ogg + manifest.json (48 kHz stereo OGG Vorbis q3).
Rendering all (no names) rewrites the manifest and removes stale files; N worker processes (default 24).
Trail fragments are three stems on one timeline: <name>_pad.ogg, <name>_plucks.ogg, <name>_accents.ogg
(music.gd: dusk = pad +2 dB / plucks -2 dB; the accents stem is heard only at dawn).

Sets (manifest "mood"), keys, fragments per key (SETS):
  trail, downtown, night        D / G / Am, 12 each (the three moods of the original score)
  dawn                          glockenspiel and guitar harmonics over a soft pad, 4 per key
  rain                          sparse piano and pad (rain / overcast / storm), 4 per key
  night_city                    soft, muted piano (downtown at night), 4 per key
  festival                      ukulele strums and light cajon (festival on Main St), D only, 6
  winter                        slower piano and pad, glockenspiel snow, Am only, 6
Each fragment is 16, 24 or 32 bars (40-110 s) at 58-84 bpm, built from 8-bar progressions (10 per mode, all
ending on the tonic) in the forms AB / ABA / ABCA, with a lead instrument from its set's rotation (guitar,
piano, ukulele, glockenspiel accent, pad-only; dawn: glockenspiel or harmonics) and a melody from one of 8
motif families (statement, sequence, answer, cadence per 8 bars). Within a set and key the lead, the
primary progression and the motif family all change from one fragment index to the next; the manifest
records lead / prog / motif so music.gd never plays two fragments in a row that share lead or progression.
Every fragment ends on a rolled tonic that releases before the file ends, so any can follow any other.
Layers: layer_brushes (cajon + shaker loop, seamless) and layer_music_box (December lights).
Instruments (all CC0, docs/ATTRIBUTION.md): FreePats Spanish Classical Guitar, Upright Piano KW, Ukulele;
VCSL glockenspiel, quiet pipe-organ flue (the pad body), bowed vibraphone (pad shimmer, pad-only melodies),
cajon, shaker. Mix: a synthesized wood-room impulse (sampler.room) per fragment, a warm high shelf, loudness
normalized per set (BS.1770, -20 .. -28.5 LUFS) with true peak kept under -6.6 dBTP. Deterministic: every
random choice comes from a generator seeded by the fragment name (PCM identical run to run).
"""
import json, os, sys, zlib, subprocess, glob
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sampler as S
from sampler import SR, place

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../game/assets/v2/audio/music")
KEYS = {"D": (50, "major"), "G": (43, "major"), "Am": (45, "minor")}  # tonic MIDI (low register)
SCALE = {"major": [0, 2, 4, 5, 7, 9, 11], "minor": [0, 2, 3, 5, 7, 8, 10]}
# 8-bar progressions as scale degrees (0 = I / i), one chord per bar, all ending on the tonic
PROGS = {"major": [[0, 3, 5, 4, 0, 3, 4, 0], [0, 5, 3, 4, 0, 5, 3, 0], [5, 3, 0, 4, 5, 3, 4, 0], [0, 4, 5, 3, 0, 1, 4, 0], [3, 0, 4, 5, 3, 0, 4, 0],
                   [0, 2, 3, 0, 5, 3, 4, 0], [0, 3, 0, 4, 5, 1, 3, 0], [5, 4, 3, 4, 5, 3, 4, 0], [0, 0, 3, 3, 5, 4, 3, 0], [3, 4, 2, 5, 1, 4, 0, 0]],
         "minor": [[0, 5, 2, 6, 0, 3, 4, 0], [0, 3, 6, 2, 5, 3, 4, 0], [5, 6, 0, 0, 5, 3, 6, 0], [0, 6, 5, 6, 0, 3, 6, 0], [3, 0, 5, 6, 3, 5, 4, 0],
                   [0, 3, 4, 0, 5, 6, 4, 0], [5, 2, 6, 0, 5, 2, 4, 0], [0, 2, 6, 3, 0, 5, 4, 0], [3, 4, 5, 6, 0, 3, 4, 0], [0, 0, 5, 5, 3, 3, 4, 0]]}
# melodic motif families: (scale steps from the previous note, None = rest; beats), 8 beats each
MOTIFS = [[(0, 1.5), (1, .5), (1, 2), (-2, 4)],                    # rising answer
          [(0, 2), (-1, 1), (-1, 1), (-1, 4)],                     # falling steps
          [(0, 1), (2, 1), (1, 2), (-1, 1), (-2, 3)],              # arch
          [(0, 3), (0, 1), (1, 2), (-1, 2)],                       # repeated note
          [(0, 1), (1, 1), (1, 2), (None, 1), (-1, 1), (-2, 2)],   # call with a breath
          [(0, 4), (-3, 2), (1, 2)],                               # falling leap
          [(0, .5), (1, .5), (1, 1), (1, 2), (-2, 4)],             # quick climb
          [(0, 2), (3, 2), (-1, 2), (-2, 2)]]                      # leap up, settle
# set: keys, fragments per key, bpm range, lead rotation, LUFS target, room (t60 s, wet), pad velocity
SETS = {"trail": (("D", "G", "Am"), 12, (66, 84), ("guitar", "piano", "ukulele", "glock", "pad"), -20.5, (1.9, 0.30), 0.42),
        "downtown": (("D", "G", "Am"), 12, (72, 84), ("guitar", "piano", "ukulele", "glock"), -20.0, (1.5, 0.24), 0.36),
        "night": (("D", "G", "Am"), 12, (58, 66), ("pad", "piano", "guitar"), -28.5, (2.8, 0.42), 0.40),
        "dawn": (("D", "G", "Am"), 4, (60, 72), ("glock", "harmonics"), -23.0, (2.2, 0.36), 0.34),
        "rain": (("D", "G", "Am"), 4, (58, 68), ("piano", "pad"), -24.0, (2.6, 0.40), 0.42),
        "night_city": (("D", "G", "Am"), 4, (60, 70), ("piano", "guitar"), -26.0, (1.6, 0.30), 0.32),
        "festival": (("D",), 6, (76, 84), ("ukulele", "guitar", "glock"), -21.0, (1.2, 0.20), 0.26),
        "winter": (("Am",), 6, (58, 64), ("piano", "pad", "glock"), -24.0, (3.0, 0.42), 0.42)}
SLOW = ("night", "rain", "winter", "dawn")
LUFS = {"layer_brushes": -25.0, "layer_music_box": -20.5, **{k: v[4] for k, v in SETS.items()}}
LIMIT_DB = 3.0  # most peak reduction allowed on transients (piano / glockenspiel attacks)
TP_MAX = -6.6  # dBTP before Vorbis (check_audio.py: decoded peaks <= -6 dBFS)
ROOM = {k: v[5] for k, v in SETS.items()}
hz = lambda m: 440.0 * 2 ** ((m - 69) / 12)

# --- instruments ------------------------------------------------------------------------------------

_I = {}
def inst(name):
    if name in _I:
        return _I[name]
    R = S.ROOT
    one = lambda pat: sorted(glob.glob(os.path.join(R, pat)))[0]
    vel3 = lambda w: {"soft": (0, 50), "medium": (51, 95), "loud": (96, 127)}.get(w, (0, 127))
    if name == "guitar":
        i = S.Instrument.sfz(one("guitar/*/*.sfz"), name="guitar")
    elif name == "piano":
        i = S.Instrument.sfz(one("piano/*/*.sfz"), name="piano")
    elif name == "ukulele":  # keep the pitched regions (C4-C6), not the tap / chuck
        i = S.Instrument.sfz(one("ukulele/*/*.sfz"), keep=lambda r: r.lokey >= 55, name="ukulele")
    elif name == "glock":  # VCSL names octaves from C3 = 60: +12 puts them where they sound
        i = S.Instrument.files(os.path.join(R, "vcsl/glockenspiel"), r"glock_(?P<vel>soft|medium|loud)_(?P<note>[A-G]#?\d)_", vel3, 12, "glock", 1.2)
    elif name == "organ":
        i = S.Instrument.files(os.path.join(R, "vcsl/organ"), r"Man3Quiet_(?P<note>[A-G]#?\d)_", transpose=12, name="organ", release=1.6)
    elif name == "vibes":
        i = S.Instrument.files(os.path.join(R, "vcsl/vibes_bowed"), r"bowed_(?P<note>[A-G]#?\d)_", transpose=12, name="vibes", release=1.6)
    if name in ("guitar", "ukulele"):  # fine-tune each recording to equal temperament (measured, < 60 cents)
        for fn, _, _, c in S.verify(i):
            r = next(r for r in i.regions if os.path.basename(r.path) == fn)
            if 3 < abs(c) < 60:
                r.tune -= c
    _I[name] = i.normalize(0.5)
    return _I[name]

_P = {}
def perc(pat):
    if pat not in _P:
        _P[pat] = [S.decode(f).astype(np.float64) for f in sorted(glob.glob(os.path.join(S.ROOT, pat)))]
    return _P[pat]

# --- harmony --------------------------------------------------------------------------------------------

def chord_pcs(key, deg, color=False):
    """Pitch classes (root first) of the diatonic triad on deg; color adds the diatonic 9th (or 7th on ii / vi)."""
    tonic, mode = KEYS[key]
    sc = SCALE[mode]
    pcs = [(tonic + sc[(deg + i) % 7]) % 12 for i in (0, 2, 4)]
    if color:
        pcs.append((tonic + sc[(deg + (6 if deg in (1, 5) and mode == "major" else 1)) % 7]) % 12)
    return pcs

def in_range(pc, lo, hi):
    return [m for m in range(lo, hi + 1) if m % 12 == pc]

def nearest(pc, target, lo, hi):
    c = in_range(pc, lo, hi)
    return min(c, key=lambda m: abs(m - target)) if c else target

def voices(pcs, prev, lo, hi, k=3):
    """k upper voices from pcs in [lo, hi], each close to the previous voicing (smooth voice leading)."""
    cand = sorted(m for pc in pcs for m in in_range(pc, lo, hi))
    best, bs = None, 1e9
    for i in range(len(cand)):
        for j in range(i + 1, len(cand)):
            for l in range(j + 1, len(cand)):
                v = [cand[i], cand[j], cand[l]][:k]
                if len({m % 12 for m in v}) < min(3, k) or v[-1] - v[0] > 12:
                    continue
                s = sum(abs(a - b) for a, b in zip(v, prev)) + (0 if pcs[0] % 12 in {m % 12 for m in v} else 1)
                if s < bs:
                    best, bs = v, s
    return best or sorted(cand[:k])

def bass_of(key, deg, lo=40, hi=52):
    """Guitar bass (standard tuning, low E = 40) and the alternating note: the fifth above on a higher
    string, or below when that would climb past G3."""
    tonic, mode = KEYS[key]
    root = (tonic + SCALE[mode][deg]) % 12
    b = in_range(root, lo, hi)[0]
    return b, (b + 7 if b + 7 <= 55 else b - 5)

# --- parts -------------------------------------------------------------------------------------------

class Part:
    """A stem being written: stereo buffer longer than the fragment (tails are faded later)."""
    def __init__(self, secs):
        self.buf = np.zeros((int((secs + 6.0) * SR), 2))

    def add(self, ins, midi, t, vel, dur, pan=0.0, gain=1.0, **kw):
        place(self.buf, inst(ins).note(midi, vel, dur, **kw), t, pan, gain)

def guitar_bar(p, r, t0, beat, key, deg, pattern, top_prev, trb_prev, rest, color, dyn=1.0):
    """One bar of fingerpicking. Travis: thumb alternates root / fifth on every beat, fingers on the
    off-beats with a pinch (bass + melody) on beat 1; arp: p-i-m-a-m-i eighths; sparse: bass on 1 and 3,
    a few treble notes. Returns (top note, treble voicing) for voice leading into the next bar."""
    pcs = chord_pcs(key, deg, color)
    b, alt = bass_of(key, deg)
    tr = voices(pcs[:3] + pcs[3:], trb_prev, 55, 74)
    top = nearest(pcs[r.integers(len(pcs[:3]))], top_prev + r.integers(-2, 3), 64, 79)
    hum = lambda: r.normal(0, 0.006)
    thumb = lambda e, m, v: p.add("guitar", m, t0 + e * beat / 2 + hum(), v * dyn, 1.9 * beat, pan=-0.28, release=0.35)
    fing = lambda e, m, v, d=1.6: p.add("guitar", m, t0 + e * beat / 2 + 0.004 + abs(hum()), v * dyn, d * beat, pan=-0.02 + 0.08 * (m - 60) / 12, release=0.3)
    if pattern == "travis":
        for e, m in ((0, b), (2, alt), (4, b if r.random() < 0.6 else b + 12 if b + 12 <= 52 else b), (6, alt)):
            thumb(e, m, r.uniform(0.46, 0.55) if e in (0, 4) else r.uniform(0.36, 0.43))
        fing(0, top, r.uniform(0.5, 0.6), 2.2)
        for e, m in ((1, tr[1]), (3, tr[2]), (5, tr[0]), (7, tr[1])):
            if r.random() > rest:
                fing(e, m, r.uniform(0.3, 0.44))
    elif pattern == "arp":
        thumb(0, b, r.uniform(0.52, 0.6))
        thumb(4, alt, r.uniform(0.4, 0.48))
        seq = [None, tr[0], tr[1], top, None, tr[2], tr[1], tr[0]]
        for e, m in enumerate(seq):
            if m is not None and (e in (3,) or r.random() > rest * 0.6):
                fing(e, m, r.uniform(0.44, 0.54) if m == top else r.uniform(0.28, 0.4), 2.4)
    else:  # sparse
        thumb(0, b, r.uniform(0.5, 0.58))
        fing(0, top, r.uniform(0.44, 0.54), 3.0)
        if r.random() > rest:
            fing(3, tr[1], r.uniform(0.28, 0.36), 2.0)
            fing(3, tr[2], r.uniform(0.26, 0.34), 2.0)
        thumb(4, alt, r.uniform(0.38, 0.45))
        if r.random() > rest + 0.2:
            fing(6, tr[0], r.uniform(0.26, 0.34), 1.6)
    return top, tr

def guitar_roll(p, r, t0, key, until, vel=0.5):
    """The closing tonic: a slow thumb roll across the strings, left to ring, released before `until`."""
    b, alt = bass_of(key, 0)
    pcs = chord_pcs(key, 0)
    notes = [b, alt] + voices(pcs, [59, 62, 67], 55, 72) + [nearest(pcs[0], 69, 62, 74)]
    for j, m in enumerate(sorted(set(notes))):
        t = t0 + j * 0.055 + r.normal(0, 0.004)
        p.add("guitar", m, t, vel * (1.0 - 0.04 * j), max(0.4, until - t - 0.7), pan=-0.28 + 0.07 * j, release=0.7)

def pad_bar(p, r, t0, span, key, deg, mood, last, vel):
    """Organ (quiet flue) triad an octave above the chord, bowed vibraphone doubling the top voice."""
    tonic, mode = KEYS[key]
    pcs = chord_pcs(key, deg)
    low = [tonic + SCALE[mode][(deg + i) % 7] + 12 * ((deg + i) // 7) + 12 for i in (0, 2, 4)]
    v = voices(pcs, low, 52, 72) + ([nearest(pcs[0], low[0] + 24, 64, 76)] if mood in SLOW else [])
    dur = span + (0.0 if last else 0.9)
    for j, m in enumerate(v):
        p.add("organ", m, t0 + j * 0.03, vel, dur, attack=1.4, release=1.8 if not last else 1.2, bright=0.35, gain=0.55)
    p.add("vibes", v[-1] + (12 if v[-1] < 64 else 0), t0 + 0.15, 0.4, dur, attack=1.2, release=1.6, bright=0.5, gain=0.35)

def melody(r, key, prog, beat, fam, lo, hi, stop, play, slow=False, sparse=False):
    """Motif development per 8 bars: statement (bars 1-2), sequence a step up or down (3-4), answer from a
    sister family (5-6), a pickup and a held tonic chord tone (7-8). slow: statement and answer at half
    speed. Strong beats land on chord tones; play(midi, t_s, dur_s, accent) sounds each note."""
    tonic, mode = KEYS[key]
    pcs_scale = {(tonic + s) % 12 for s in SCALE[mode]}
    scale = [m for m in range(lo, hi + 1) if m % 12 in pcs_scale]
    A, B = MOTIFS[fam], MOTIFS[(fam + 3) % len(MOTIFS)]
    k = 2.0 if slow else 1.0
    cur = scale[len(scale) // 2 + int(r.integers(-2, 3))]
    snap = lambda m, t: min((x for x in scale if x % 12 in chord_pcs(key, prog[min(len(prog) - 1, int(t // 4))])), key=lambda x: abs(x - m))
    for sb in range(0, len(prog) * 4, 32):
        shift = int(r.choice([-1, 1]))
        segs = [(A, 0, 0), (B, 16, 0)] if slow else [(A, 0, 0), (A, 8, shift), (B, 16, 0)]
        if sparse and not slow:
            segs = [s for s in segs if s[2] == 0]
        for mot, off, sh in segs:
            t = sb + off
            for q, (step, beats) in enumerate(mot):
                d = beats * k
                if step is not None:
                    if q == 0:
                        cur = snap(scale[int(np.clip(scale.index(snap(cur, t)) + sh, 0, len(scale) - 1))], t)
                    else:
                        cur = scale[int(np.clip(scale.index(cur) + step, 0, len(scale) - 1))]
                        if t % 4 == 0:
                            cur = snap(cur, t)
                    if (t + d) * beat > stop:
                        break
                    play(cur, t * beat + r.normal(0, 0.007), d * beat, 1.0 if t % 2 == 0 else 0.85)
                t += d
        # cadence: a pickup on beat 3 of bar 7, then the tonic chord tone held through bar 8
        t = sb + 26
        if t * beat < stop:
            pick = scale[int(np.clip(scale.index(cur) + int(r.choice([-1, 1])), 0, len(scale) - 1))]
            play(pick, t * beat, 2 * beat, 0.8)
            home = chord_pcs(key, 0)[int(r.integers(0, 2)) * 2]  # root or fifth of the tonic
            cur = min((x for x in scale if x % 12 == home), key=lambda x: abs(x - pick))
            play(cur, (t + 2) * beat, max(0.3, min(4 * beat, stop - (t + 2) * beat)), 1.0)

def harmonic(p, m, t, vel, dur, pan=-0.05, gain=1.0):
    """Guitar 'harmonic': a soft high note with the body thump filtered out, left to ring (glassy)."""
    y = S.highpass(inst("guitar").note(m, vel, dur, release=1.6, bright=1.3), hz(m) * 0.75)
    place(p.buf, y, t, pan, gain)

def piano_roll(p, r, t0, key, until, vel=0.4, bright=1.0):
    b, _ = bass_of(key, 0, 36, 48)
    pcs = chord_pcs(key, 0)
    for j, m in enumerate([b] + voices(pcs, [60, 64, 67], 55, 72) + [nearest(pcs[0], 74, 67, 79)]):
        t = t0 + j * 0.07 + r.normal(0, 0.004)
        p.add("piano", m, t, vel * (1.0 - 0.05 * j), max(0.4, until - t - 1.1), pan=0.1 + 0.04 * j, release=1.1, bright=bright)

def uke_roll(p, r, t0, key, until, vel=0.4):
    for j, m in enumerate(voices(chord_pcs(key, 0), [64, 67, 72], 60, 76) + [nearest(chord_pcs(key, 0)[0], 74, 69, 79)]):
        t = t0 + j * 0.035 + r.normal(0, 0.003)
        p.add("ukulele", m, t, vel, max(0.3, min(2.5, until - t - 0.5)), pan=0.25, release=0.5)

def uke_strum(p, r, t0, beat, key, deg, vel):
    """Island strum on the eighths (D - D U - U D U): downs low to high, ups high to low, short and light."""
    v = voices(chord_pcs(key, deg), [64, 67, 71], 60, 76)
    for e, kind in enumerate("D-DU-UDU"):
        if kind == "-":
            continue
        order = v if kind == "D" else v[::-1]
        a = (1.0 if e in (0, 2) else 0.75) * vel * r.uniform(0.9, 1.08)
        for j, m in enumerate(order):
            p.add("ukulele", m, t0 + e * beat / 2 + j * 0.011 + r.normal(0, 0.003), a * (1 - 0.06 * j), 0.42 * beat, pan=0.3, release=0.12)

def cajon_bar(p, r, t0, beat, g=1.0):
    low, ghost, slap = perc("vcsl/cajon/Cajon_hit3_p_*.wav"), perc("vcsl/cajon/Cajon_hit2_pp_*.wav"), perc("vcsl/cajon/Cajon_hit1_mp_*.wav")
    down, up = perc("vcsl/shaker/Mid_ShakerLowFaster_Down_*.wav"), perc("vcsl/shaker/Mid_ShakerLowFaster_Up_*.wav")
    pk = lambda xs: xs[r.integers(len(xs))]
    for b in range(4):
        t = t0 + b * beat
        if b % 2 == 0:
            place(p.buf, pk(low) * 0.9 * g, t + r.normal(0, 0.004), 0.0)
        elif r.random() < 0.5:
            place(p.buf, pk(ghost) * 2.0 * g, t + beat / 2 + r.normal(0, 0.004), 0.0)
        if b % 2 == 1:
            place(p.buf, pk(slap) * 1.0 * g, t + r.normal(0, 0.004), 0.1)
        place(p.buf, pk(down) * r.uniform(3.0, 3.6) * g, t + r.normal(0, 0.005), 0.35)
        place(p.buf, pk(up) * r.uniform(1.8, 2.4) * g, t + beat / 2 + r.normal(0, 0.005), 0.4)

# --- fragments ---------------------------------------------------------------------------------------

def plan(mood, key, idx, r):
    """The rotation: lead, primary progression and motif family all step with the fragment index."""
    keys, count, (lo, hi), leads = SETS[mood][:4]
    mode = KEYS[key][1]
    n = len(PROGS[mode])
    koff = zlib.crc32((mood + key).encode())
    lead = leads[idx % len(leads)]
    pid = (idx * 3 + koff) % n
    fam = (idx * 5 + koff // 7) % len(MOTIFS)
    bpm = int(r.integers(lo, hi + 1))
    opts = [b for b in (16, 24, 32) if 40.0 <= b * 240.0 / bpm <= 110.0]
    bars = opts[(idx + koff) % len(opts)]
    others = [i for i in range(n) if i != pid]
    b_, c_ = [int(x) for x in r.choice(others, 2, replace=False)]
    form = {16: [pid, b_], 24: [pid, b_, pid], 32: [pid, b_, c_, pid]}[bars]
    return lead, pid, fam, bpm, bars, form

def fragment(mood, key, idx, r):
    lead, pid, fam, bpm, bars, form = plan(mood, key, idx, r)
    mode = KEYS[key][1]
    beat = 60.0 / bpm
    bar = 4 * beat
    secs = bars * bar
    prog = [d for f in form for d in PROGS[mode][f]]
    pad, fg, acc = Part(secs), Part(secs), Part(secs)
    end = secs - 0.35  # everything has released by here
    slow = mood in SLOW
    pad_vel = SETS[mood][6] * (1.25 if lead == "pad" else 1.0)
    muted = mood == "night_city"
    pattern = ["travis", "arp", "sparse"][(idx // len(SETS[mood][3])) % 3] if mood not in ("night", "night_city") else "sparse"
    if mood == "downtown" and pattern == "sparse":
        pattern = "travis"
    color = r.random() < 0.6
    # pad under everything
    for b, deg in enumerate(prog):
        last = b == bars - 1
        pad_bar(pad, r, b * bar, bar if not last else end - b * bar - 1.2, key, deg, mood, last, pad_vel)
    # accompaniment
    guitar_acc = lead in ("guitar", "glock", "ukulele") and mood in ("trail", "downtown", "festival", "night", "night_city") \
        and not (mood == "festival" and lead == "ukulele")
    top, tr = 69, [57, 62, 66]
    for b, deg in enumerate(prog):
        t0 = b * bar
        if b == bars - 1:
            break
        dyn = (0.9 + 0.2 * np.sin(np.pi * b / bars)) * (0.8 if lead != "guitar" else 0.75)
        if guitar_acc:
            rest = {"trail": 0.4, "downtown": 0.2, "festival": 0.3}.get(mood, 0.6)
            top, tr = guitar_bar(fg, r, t0, beat, key, deg, pattern, top, tr, rest, color and deg != 0, dyn * (0.8 if muted or mood == "night" else 1.0))
        if lead == "piano" or (mood in ("rain", "winter") and lead != "pad"):  # left hand: bass, then a broken chord
            bright = 0.45 if muted else 0.85
            fg.add("piano", bass_of(key, deg, 36, 48)[0], t0 + 0.01, 0.3 if not muted else 0.24, bar + 0.3, pan=0.05, release=1.0, bright=bright)
            vv = voices(chord_pcs(key, deg, color and not slow), [55, 60, 64], 52, 67)
            hits = [(1.0, vv[0]), (1.5, vv[1]), (2.0, vv[2])] if not slow else [(1.0, vv[0]), (2.5, vv[1])]
            for bt, m in hits:
                if r.random() < (0.85 if not slow else 0.6):
                    fg.add("piano", m, t0 + bt * beat + r.normal(0, 0.006), r.uniform(0.18, 0.24), bar - bt * beat + 0.3, pan=0.12, release=0.9, bright=bright)
        if mood == "downtown" and lead != "piano":  # piano bass an octave under the guitar, soft shells
            fg.add("piano", bass_of(key, deg)[0] - 12, t0 + 0.01, 0.3, bar + 0.2, pan=0.1, release=0.9)
            if r.random() < 0.5:
                for m in voices(chord_pcs(key, deg), [60, 64, 67], 57, 72)[1:]:
                    fg.add("piano", m, t0 + beat / 2 + r.normal(0, 0.006), 0.22, bar - beat, pan=0.25, release=0.8)
        if mood == "festival":
            uke_strum(fg, r, t0, beat, key, deg, 0.34 if lead == "ukulele" else 0.26)
            cajon_bar(fg, r, t0, beat, 0.8)
        if lead == "pad" and b % 2 == 0 and r.random() < 0.5:  # pad-only: a low piano root now and then
            fg.add("piano", bass_of(key, deg, 36, 48)[0], t0 + 0.02, 0.2, 2 * bar, pan=0.05, release=1.8, bright=0.7)
        if mood == "dawn":  # the other dawn voice as a sparse accent
            if lead == "glock" and b % 2 == 0 and r.random() < 0.7:
                for j, m in enumerate(voices(chord_pcs(key, deg), [67, 71, 74], 64, 81)):
                    harmonic(fg, m, t0 + (j * 0.5 + 1) * beat, 0.3, 2.5 * beat, gain=0.5)
            elif lead == "harmonics" and r.random() < 0.35:
                fg.add("glock", nearest(chord_pcs(key, deg)[int(r.integers(3))], 88, 81, 96), t0 + beat * float(r.choice([0, 2])), 0.26, 2.5, pan=0.35, release=1.0, gain=2.4)
        if mood == "winter" and lead != "glock" and r.random() < 0.25:  # snow: a high glockenspiel note
            fg.add("glock", nearest(chord_pcs(key, deg)[int(r.integers(3))], 91, 84, 98), t0 + beat * float(r.choice([1, 2, 3])), 0.24, 2.5, pan=0.4, release=1.0, gain=2.2)
    # lead melody
    mstop = end - 1.3
    players = {
        "piano": (lambda m, t, d, a: fg.add("piano", m, t, (0.34 if not muted else 0.28) * a * r.uniform(0.9, 1.08), d + 0.5 * beat, pan=0.22, release=1.3,
                                            bright=0.5 if muted else 1.0), (67, 86)),
        "guitar": (lambda m, t, d, a: fg.add("guitar", m, t, 0.5 * a * r.uniform(0.9, 1.08), d + 0.3, pan=-0.08, release=0.45), (62, 79)),
        "ukulele": (lambda m, t, d, a: fg.add("ukulele", m, t, 0.42 * a * r.uniform(0.9, 1.08), d * 0.9, pan=0.25, release=0.3), (64, 84)),
        "glock": (lambda m, t, d, a: fg.add("glock", m, t, 0.3 * a, min(d, 2.5), pan=0.3, release=1.0, gain=5.0), (81, 98)),
        "pad": (lambda m, t, d, a: fg.add("vibes", m, t, 0.45, d, attack=0.25, release=1.8, bright=0.6, gain=0.85), (64, 84)),
        "harmonics": (lambda m, t, d, a: harmonic(fg, m, t, 0.34 * a, d), (67, 84)),
    }
    play, (lo, hi) = players[lead]
    sparse = lead == "glock" or mood in ("rain", "night") or muted
    melody(r, key, prog, beat, fam, lo, hi, mstop, play, slow=slow or lead == "pad", sparse=sparse)
    # closing bar: the lead's family rolls the tonic
    t0 = (bars - 1) * bar
    if lead == "piano" or mood in ("rain", "winter"):
        piano_roll(fg, r, t0, key, end, 0.3 if slow or muted else 0.34, 0.5 if muted else 1.0)
    elif lead in ("guitar", "glock", "harmonics") or (guitar_acc and lead != "ukulele"):
        guitar_roll(fg, r, t0, key, end, 0.42 if mood not in SLOW + ("night_city",) else 0.3)
    elif lead == "ukulele":
        uke_roll(fg, r, t0, key, end)
    if mood == "downtown" and lead != "piano":
        fg.add("piano", nearest(chord_pcs(key, 0)[0], 74, 69, 80), t0 + beat, 0.36, end - t0 - beat - 1.2, pan=0.22, release=1.1)
    if mood == "festival":
        place(fg.buf, perc("vcsl/cajon/Cajon_hit3_p_*.wav")[0] * 0.8, t0, 0.0)
    if mood == "trail":  # dawn accents stem: glockenspiel (even fragments) or ukulele rolls (odd)
        for b, deg in enumerate(prog):
            pcs = chord_pcs(key, deg)
            t0 = b * bar
            if b == bars - 1:
                if idx % 2 == 0:
                    acc.add("glock", nearest(pcs[0], 86, 79, 96), t0 + beat, 0.32, min(3.0, end - t0 - beat - 1.0), pan=0.35, release=1.0, gain=3.0)
                continue
            if idx % 2 == 0 and r.random() < 0.3:
                acc.add("glock", nearest(pcs[r.integers(3)], 88, 79, 98), t0 + beat * float(r.choice([0.0, 1.0, 2.0])), r.uniform(0.25, 0.36), 2.5, pan=0.35, release=1.0, gain=3.0)
            elif idx % 2 == 1 and r.random() < 0.35:
                tt = t0 + beat * float(r.choice([1.0, 2.0]))
                for j, m in enumerate(voices(pcs, [64, 67, 71], 60, 79)):
                    acc.add("ukulele", m, tt + j * 0.03, r.uniform(0.3, 0.38), 1.6 * beat, pan=0.3, release=0.4, gain=0.7)
    meta = {"mood": mood, "key": key, "bpm": bpm, "bars": bars, "end_chord": prog[-1], "lead": lead, "prog": pid, "motif": fam,
            "form": "".join("ABC"[sorted(set(form), key=form.index).index(f)] for f in form), "pattern": pattern if guitar_acc else "-"}
    if mood == "trail":
        meta["stems"] = ["pad", "plucks", "accents"]
        return {"pad": pad.buf, "plucks": fg.buf, "accents": acc.buf}, meta, secs
    return {"": pad.buf + fg.buf}, meta, secs

def brushes(r):
    """4 bars at 84 bpm, a seamless loop: cajon bass on 1 and the 'and' of 2, a soft slap on 2 and 4,
    shaker eighths (down strokes accented)."""
    beat = 60 / 84
    secs = 16 * beat
    p = Part(secs)
    low, ghost, slap = perc("vcsl/cajon/Cajon_hit3_p_*.wav"), perc("vcsl/cajon/Cajon_hit2_pp_*.wav"), perc("vcsl/cajon/Cajon_hit1_mp_*.wav")
    down, up = perc("vcsl/shaker/Mid_ShakerLowFaster_Down_*.wav"), perc("vcsl/shaker/Mid_ShakerLowFaster_Up_*.wav")
    pk = lambda xs: xs[r.integers(len(xs))]
    for b in range(16):
        t = b * beat
        if b % 2 == 0:
            place(p.buf, pk(low) * 0.9, t + r.normal(0, 0.004), 0.0)
        elif r.random() < 0.6:
            place(p.buf, pk(ghost) * 2.2, t + beat / 2 + r.normal(0, 0.004), 0.0)
        if b % 2 == 1:
            place(p.buf, pk(slap) * 1.2, t + r.normal(0, 0.004), 0.1)
        place(p.buf, pk(down) * r.uniform(3.2, 3.8), t + r.normal(0, 0.005), 0.35)
        place(p.buf, pk(up) * r.uniform(2.0, 2.6), t + beat / 2 + r.normal(0, 0.005), 0.4)
    n = int(round(secs * SR))
    x = p.buf[:n].copy()
    k = n
    while k < len(p.buf):  # wrap the ring-out onto the start: seamless
        m = min(n, len(p.buf) - k)
        x[:m] += p.buf[k:k + m]
        k += m
    x = S.warm(S.room(x, 5, 0.7, 0.22, fold=True), shelf_db=-3.0)
    return {"": x}, {"bpm": 84, "bars": 4}, secs, True

def music_box(r):
    """D major, 8 bars at 72 bpm, ends on D: the December motif on glockenspiel over soft piano chords."""
    beat = 60 / 72
    secs = 32 * beat
    mel = [74, 78, 81, 78, 76, 78, 74, None, 79, 78, 76, 73, 74, 76, 78, None, 81, 79, 78, 76, 78, 79, 81, None, 83, 81, 78, 76, 73, 76, 74, None]
    chords = [0, 0, 3, 0, 3, 0, 5, 0]
    p = Part(secs)
    end = secs - 0.35
    for i, m in enumerate(mel):
        if m:
            t = i * beat + r.uniform(0, 0.012)
            p.add("glock", m + 12, t, r.uniform(0.28, 0.36), min(2.4, end - t - 1.0), pan=0.2 + r.uniform(-0.1, 0.1), release=1.0)
    for b, deg in enumerate(chords):
        t0 = b * 4 * beat
        d = (end - t0 - 1.2) if b == 7 else 4 * beat + 0.3
        for m in voices(chord_pcs("D", deg), [57, 62, 66], 54, 69):
            p.add("piano", m, t0 + r.normal(0, 0.006), 0.22, d, pan=-0.15, release=1.0)
        p.add("piano", nearest(chord_pcs("D", deg)[0], 40, 36, 47), t0, 0.22, d, pan=-0.1, release=1.0)
    return {"": p.buf}, {"bpm": 72, "bars": 8, "end_chord": 0}, secs


def jobs():
    out = {}
    for mood, (keys, count) in ((m, v[:2]) for m, v in SETS.items()):
        for key in keys:
            for i in range(count):
                out["%s_%s_%d" % (mood, key, i + 1)] = (mood, key, i)
    out["layer_brushes"] = "brushes"
    out["layer_music_box"] = "music_box"
    return out

def finish(x, secs, mood, seed, loop=False):
    """Room, warm tone, crop to the fragment length; one-shots fade their last 0.3 s to silence."""
    n = int(round(secs * SR))
    if not loop:
        t60, wet = ROOM.get(mood, (1.8, 0.3))
        x = S.warm(S.room(x, seed, t60, wet))[:n].copy()
        f = int(0.3 * SR)
        x[-f:] *= np.cos(0.5 * np.pi * np.linspace(0, 1, f))[:, None] ** 2
        x[:48] *= np.linspace(0, 1, 48)[:, None]
    return x - x.mean(0)

def render(name):
    job = jobs()[name]
    r = np.random.default_rng(zlib.crc32(name.encode()))
    res = brushes(r) if job == "brushes" else music_box(r) if job == "music_box" else fragment(*job, r)
    stems, meta, secs = res[:3]
    loop = len(res) > 3
    mood = job[0] if isinstance(job, tuple) else name
    seed = zlib.crc32((name + "room").encode()) % 1000  # one room per fragment, shared by its stems
    stems = {k: finish(v, secs, mood, seed, loop) for k, v in stems.items()}
    mix = sum(stems.values())
    g = 10 ** ((LUFS[mood] - S.lufs(mix)) / 20)
    g = min(g, 10 ** ((TP_MAX + LIMIT_DB - S.true_peak_db(mix)) / 20))  # at most LIMIT_DB of peak limiting, else quieter
    lg = S.limit_gain(mix * g, TP_MAX - 0.4)[:, None]  # one gain curve for all stems, so they still sum to the mix
    stems = {k: v * g * lg for k, v in stems.items()}
    mix = sum(stems.values())
    g = min(1.0, 10 ** ((TP_MAX - S.true_peak_db(mix)) / 20))
    os.makedirs(OUT, exist_ok=True)
    for k, v in stems.items():
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "3",
                        os.path.join(OUT, name + ("_" + k if k else "") + ".ogg")], input=(v * g).astype("<f4").tobytes(), check=True)
    meta.update(name=name, secs=round(len(mix) / SR, 4), lufs=round(S.lufs(mix * g), 1), tp=round(S.true_peak_db(mix * g), 1),
                centroid=round(S.centroid(mix * g)))
    return name, meta

if __name__ == "__main__":
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("game/assets/v2/audio/music + manifest.json")  # b36: real data build only with --write (docs/TESTING.md)
    from multiprocessing import Pool
    args = sys.argv[1:]
    nj = 24
    if args[:1] == ["-j"]:
        nj, args = int(args[1]), args[2:]
    J = jobs()
    names = args or list(J)
    mpath = os.path.join(OUT, "manifest.json")
    man = json.load(open(mpath)) if args and os.path.exists(mpath) else {}
    with Pool(min(nj, len(names))) as pool:
        for nm, meta in pool.imap_unordered(render, names):
            man[nm] = meta
            print("wrote %-18s %6.2f s %3d bpm %2d bars %-9s prog %d motif %d %6.1f LUFS %5.1f dBTP" % (nm, meta["secs"], meta["bpm"], meta["bars"],
                  meta.get("lead", "-"), meta.get("prog", -1), meta.get("motif", -1), meta["lufs"], meta["tp"]), flush=True)
    if not args:  # full render: drop files no longer in the pool
        keep = {n + ("_" + s if s else "") + ".ogg" for n, m in man.items() for s in (m.get("stems") or [""])}
        for f in os.listdir(OUT):
            base = f[:-7] if f.endswith(".import") else f
            if base.endswith(".ogg") and base not in keep:
                os.remove(os.path.join(OUT, f))
    json.dump(dict(sorted(man.items())), open(mpath, "w"), indent=1)
