#!/usr/bin/env python3
"""Generative ambient score, warm acoustic, played on real sampled instruments (tools/audio/sampler.py).

python3 tools/audio/music_synth.py [name ...]      (samples: tools/audio/fetch_samples.sh first)
Writes game/assets/v2/audio/music/<mood>_<key>_<n>.ogg + manifest.json (48 kHz stereo OGG Vorbis).
Trail fragments are three stems on one timeline: <name>_pad.ogg, <name>_plucks.ogg, <name>_accents.ogg
(music.gd: dusk = pad +2 dB / plucks -2 dB; the accents stem is heard only at dawn).

Moods: trail (fingerpicked nylon guitar, a sparse piano phrase, a soft pad; dawn accents of glockenspiel or
ukulele), downtown (fuller: Travis-picked guitar, piano bass, comping and melody), night (a slow pad and a
few soft sustained piano notes). Keys: D major, G major, A minor. 4 fragments per mood and key, 8 or 16
bars at 72-96 bpm. Every fragment ends on the tonic chord (the last bar a rolled tonic that rings out and
releases before the file ends), so any fragment can follow any other of the same key and mood.
Layers: layer_brushes (festival percussion loop: cajon + shaker, seamless) and layer_music_box (December
lights: glockenspiel melody over soft piano).
Instruments (all CC0, docs/ATTRIBUTION.md): FreePats Spanish Classical Guitar, Upright Piano KW, Ukulele;
VCSL glockenspiel, quiet pipe-organ flue (the pad body), bowed vibraphone (pad shimmer), cajon, shaker.
Mix: a synthesized wood-room impulse (sampler.room) per fragment, then a warm high shelf; loudness
normalized to LUFS targets (BS.1770) with true peak kept under -6.6 dBTP. Deterministic: every random
choice comes from a generator seeded by the fragment name.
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
PROGS = {"major": [[0, 3, 5, 4, 0, 3, 4, 0], [0, 5, 3, 4, 0, 5, 3, 0], [5, 3, 0, 4, 5, 3, 4, 0], [0, 4, 5, 3, 0, 1, 4, 0], [3, 0, 4, 5, 3, 0, 4, 0]],
         "minor": [[0, 5, 2, 6, 0, 3, 4, 0], [0, 3, 6, 2, 5, 3, 4, 0], [5, 6, 0, 0, 5, 3, 6, 0], [0, 6, 5, 6, 0, 3, 6, 0], [3, 0, 5, 6, 3, 5, 4, 0]]}
MOODS = {"trail": [76, 80, 84, 88], "downtown": [84, 88, 92, 96], "night": [72, 76]}  # bpm choices
LUFS = {"trail": -20.5, "downtown": -20.0, "night": -28.5, "layer_brushes": -25.0, "layer_music_box": -20.5}  # night 8 dB under trail (music.gd BASE_DB)
LIMIT_DB = 3.0  # most peak reduction allowed on transients (piano / glockenspiel attacks)
TP_MAX = -6.6  # dBTP before Vorbis (check_audio.py: decoded peaks <= -6 dBFS)
ROOM = {"trail": (1.9, 0.30), "downtown": (1.5, 0.24), "night": (2.8, 0.42)}  # t60 s, wet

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

def piano_phrase(p, r, t0, beat, key, prog_at, n_notes, lo, hi, vel, until, pan=0.22):
    """A sparse melody with sustain: stepwise through the scale, long notes landing on chord tones."""
    tonic, mode = KEYS[key]
    sc = sorted({(tonic + s) % 12 for s in SCALE[mode]})
    scale = [m for m in range(lo, hi + 1) if m % 12 in sc]
    t = t0
    m = scale[len(scale) // 2 + r.integers(-2, 3)]
    for q in range(n_notes):
        pcs = chord_pcs(key, prog_at(t))
        if q in (0, n_notes - 1) or r.random() < 0.5:  # strong notes on chord tones
            m = min((x for x in scale if x % 12 in pcs), key=lambda x: abs(x - m))
        length = beat * float(r.choice([1.5, 2.0, 2.0, 3.0, 4.0] if q < n_notes - 1 else [4.0]))
        if t + length > until:
            break
        p.add("piano", m, t + r.normal(0, 0.008), r.uniform(vel * 0.85, vel * 1.1), length + beat, pan=pan, release=1.4)
        t += length
        i = scale.index(m) if m in scale else len(scale) // 2
        m = scale[int(np.clip(i + r.choice([-2, -1, -1, 1, 1, 2]), 0, len(scale) - 1))]

def pad_bar(p, r, t0, span, key, deg, mood, last):
    """Organ (quiet flue) triad an octave above the chord, bowed vibraphone doubling the top voice."""
    tonic, mode = KEYS[key]
    pcs = chord_pcs(key, deg)
    low = [tonic + SCALE[mode][(deg + i) % 7] + 12 * ((deg + i) // 7) + 12 for i in (0, 2, 4)]
    v = voices(pcs, low, 52, 72) + ([nearest(pcs[0], low[0] + 24, 64, 76)] if mood == "night" else [])
    dur = span + (0.0 if last else 0.9)
    vel = {"trail": 0.42, "downtown": 0.36, "night": 0.4}[mood]
    for j, m in enumerate(v):
        p.add("organ", m, t0 + j * 0.03, vel, dur, attack=1.4, release=1.8 if not last else 1.2, bright=0.35, gain=0.55)
    p.add("vibes", v[-1] + (12 if v[-1] < 64 else 0), t0 + 0.15, 0.4, dur, attack=1.2, release=1.6, bright=0.5, gain=0.35)

# --- fragments ---------------------------------------------------------------------------------------

def fragment(mood, key, idx, r):
    mode = KEYS[key][1]
    bpm = int(r.choice(MOODS[mood]))
    bars = 8 if idx % 2 == 0 else 16
    beat = 60.0 / bpm
    bar = 4 * beat
    secs = bars * bar
    prog = list(PROGS[mode][r.integers(len(PROGS[mode]))])
    if bars == 16:  # two progressions back to back, both landing on the tonic
        prog += PROGS[mode][r.integers(len(PROGS[mode]))]
    prog_at = lambda t: prog[min(bars - 1, int(t / bar))]
    pad, fg, acc = Part(secs), Part(secs), Part(secs)
    pattern = ["travis", "arp", "sparse", "travis"][idx] if mood == "trail" else ("travis" if idx % 2 == 0 else "arp")
    color = r.random() < 0.6
    rest = 0.3 if mood == "trail" else 0.1
    top, tr = 69, [57, 62, 66]
    end = secs - 0.35  # everything has released by here
    for b, deg in enumerate(prog):
        t0 = b * bar
        last = b == bars - 1
        if mood != "night" or b % 2 == 0 or last:  # night: two bars per pad chord
            span = bar if mood != "night" or last else min(2 * bar, (bars - 1) * bar - t0)
            pad_bar(pad, r, t0, span if not last else end - t0 - 1.2, key, deg, mood, last)
        if mood == "night":
            continue
        if last:
            guitar_roll(fg, r, t0, key, end)
            if mood == "downtown":
                fg.add("piano", nearest(chord_pcs(key, 0)[0], 74, 69, 80), t0 + beat, 0.4, end - t0 - beat - 1.2, pan=0.22, release=1.1)
            continue
        dyn = 0.9 + 0.2 * np.sin(np.pi * b / bars)  # a gentle swell through the phrase
        top, tr = guitar_bar(fg, r, t0, beat, key, deg, pattern, top, tr, rest, color and deg != 0, dyn)
        if mood == "downtown":  # piano: low root with pedal, a soft shell chord on the "and" of 1
            fg.add("piano", bass_of(key, deg)[0] - 12, t0 + 0.01, 0.32, bar + 0.2, pan=0.1, release=0.9)  # an octave under the guitar
            if r.random() < 0.6:
                for m in voices(chord_pcs(key, deg), [60, 64, 67], 57, 72)[1:]:
                    fg.add("piano", m, t0 + beat / 2 + r.normal(0, 0.006), 0.24, bar - beat, pan=0.25, release=0.8)
    if mood == "downtown":  # a melody over most of the fragment
        piano_phrase(fg, r, bar * r.integers(0, 2) + beat, beat, key, prog_at, 6 * bars // 8 + 2, 67, 84, 0.46, (bars - 1) * bar)
    elif mood == "trail" and r.random() < 0.75:  # a sparse phrase in one half
        h = r.integers(0, 2) * (bars // 2) * bar
        piano_phrase(fg, r, h + bar + beat, beat, key, prog_at, int(r.integers(3, 6)), 69, 86, 0.36, min(h + (bars // 2) * bar, (bars - 1) * bar))
    elif mood == "night":  # a few soft sustained notes, a low root now and then
        for b in range(0, bars - 1, 2):
            if r.random() < 0.7:
                pcs = chord_pcs(key, prog[b])
                t = b * bar + beat * float(r.choice([1.0, 2.0, 2.5]))
                fg.add("piano", nearest(pcs[r.integers(3)], 74 + r.integers(-3, 6), 64, 81), t, r.uniform(0.2, 0.28), 2.5 * bar - (t - b * bar), pan=0.2, release=2.0)
            if r.random() < 0.3:
                fg.add("piano", nearest(chord_pcs(key, prog[b])[0], 40, 33, 45), b * bar + 0.02, 0.2, 2 * bar, pan=0.05, release=2.0)
        fg.add("piano", nearest(chord_pcs(key, 0)[0], 76, 69, 81), (bars - 1) * bar + beat, 0.24, end - (bars - 1) * bar - beat - 1.8, pan=0.2, release=1.6)
    if mood == "trail":  # dawn accents: glockenspiel (even fragments) or ukulele rolls (odd)
        for b, deg in enumerate(prog):
            pcs = chord_pcs(key, deg)
            t0 = b * bar
            if b == bars - 1:
                if idx % 2 == 0:
                    acc.add("glock", nearest(pcs[0], 86, 79, 96), t0 + beat, 0.32, min(3.0, end - t0 - beat - 1.0), pan=0.35, release=1.0, gain=3.0)
                continue
            if idx % 2 == 0 and r.random() < 0.4:
                acc.add("glock", nearest(pcs[r.integers(3)], 88, 79, 98), t0 + beat * float(r.choice([0.0, 1.0, 2.0])), r.uniform(0.25, 0.36), 2.5, pan=0.35, release=1.0, gain=3.0)
            elif idx % 2 == 1 and r.random() < 0.45:
                tt = t0 + beat * float(r.choice([1.0, 2.0]))
                for j, m in enumerate(voices(pcs, [64, 67, 71], 60, 79)):
                    acc.add("ukulele", m, tt + j * 0.03, r.uniform(0.3, 0.38), 1.6 * beat, pan=0.3, release=0.4, gain=0.7)
    meta = {"mood": mood, "key": key, "bpm": bpm, "bars": bars, "end_chord": prog[-1], "pattern": pattern if mood != "night" else "pad"}
    stems = {"pad": pad.buf, "plucks": fg.buf}
    if mood == "trail":
        stems["accents"] = acc.buf
        meta["stems"] = ["pad", "plucks", "accents"]
        return stems, meta, secs
    return {"": stems["pad"] + stems["plucks"]}, meta, secs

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
    for mood in MOODS:
        for key in KEYS:
            for i in range(4):
                out["%s_%s_%d" % (mood, key, i + 1)] = (lambda m, k, i_: lambda r: fragment(m, k, i_, r))(mood, key, i)
    out["layer_brushes"] = brushes
    out["layer_music_box"] = music_box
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

def render(name, fn):
    r = np.random.default_rng(zlib.crc32(name.encode()))
    res = fn(r)
    stems, meta, secs = res[:3]
    loop = len(res) > 3
    mood = name.split("_")[0] if name.startswith(("trail", "downtown", "night")) else name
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
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "6",
                        os.path.join(OUT, name + ("_" + k if k else "") + ".ogg")], input=(v * g).astype("<f4").tobytes(), check=True)
    meta.update(name=name, secs=round(len(mix) / SR, 4), lufs=round(S.lufs(mix * g), 1), tp=round(S.true_peak_db(mix * g), 1))
    return meta

if __name__ == "__main__":
    J = jobs()
    mpath = os.path.join(OUT, "manifest.json")
    man = json.load(open(mpath)) if os.path.exists(mpath) else {}
    for nm in sys.argv[1:] or J:
        man[nm] = render(nm, J[nm])
        print("wrote %-18s %6.2f s %6.1f LUFS %5.1f dBTP" % (nm, man[nm]["secs"], man[nm]["lufs"], man[nm]["tp"]))
    json.dump(dict(sorted(man.items())), open(mpath, "w"), indent=1)
