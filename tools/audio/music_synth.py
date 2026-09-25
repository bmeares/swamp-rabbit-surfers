#!/usr/bin/env python3
"""Generative ambient score, warm acoustic: a library of short musical fragments for game/audio/music.gd.

python3 tools/audio/music_synth.py [name ...]
Writes game/assets/v2/audio/music/<mood>_<key>_<n>.ogg (trail: <name>_pad.ogg + <name>_plucks.ogg stems) + manifest.json (48 kHz stereo, peaks <= -6 dBFS).
Moods: trail (sparse fingerpicked plucks + pad), downtown (fuller: plucks, bass, piano), night (pads only,
very quiet). Keys: D major, G major, A minor. 4 fragments per mood and key, 8 or 16 bars at 72-96 bpm.
Every fragment ends on the tonic chord (last bar a held I / i with the top note on a chord tone), so any
fragment can follow any other of the same key and mood. Layers: a brushed-percussion loop (festivals) and
a music-box motif (December lights).
Seamless: notes and reverb wrap around the fragment length (circular), so each file also loops cleanly.
Instruments: Karplus-Strong plucks with a body filter, detuned-saw pads (additive, band-limited) under a
slowly moving low-pass, additive piano with slight inharmonicity, noise brushes, a music-box tine.
"""
import json, os, sys, zlib, subprocess
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import SR, T, cfilt, lp, band, peaks, adsr, put, reverb, mul

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../game/assets/v2/audio/music")
KEYS = {"D": (50, "major"), "G": (43, "major"), "Am": (45, "minor")}  # tonic MIDI (low register)
SCALE = {"major": [0, 2, 4, 5, 7, 9, 11], "minor": [0, 2, 3, 5, 7, 8, 10]}
# 8-bar progressions as scale degrees (0 = I / i), one chord per bar, all ending on the tonic
PROGS = {"major": [[0, 3, 5, 4, 0, 3, 4, 0], [0, 5, 3, 4, 0, 5, 3, 0], [5, 3, 0, 4, 5, 3, 4, 0], [0, 4, 5, 3, 0, 1, 4, 0], [3, 0, 4, 5, 3, 0, 4, 0]],
         "minor": [[0, 5, 2, 6, 0, 3, 4, 0], [0, 3, 6, 2, 5, 3, 4, 0], [5, 6, 0, 0, 5, 3, 6, 0], [0, 6, 5, 6, 0, 3, 6, 0], [3, 0, 5, 6, 3, 5, 4, 0]]}
MOODS = {"trail": ([76, 80, 84, 88], -6.6), "downtown": ([84, 88, 92, 96], -6.6), "night": ([72, 76], -15.0)}  # bpm choices, peak dBFS
hz = lambda m: 440.0 * 2 ** ((m - 69) / 12)

def chord(key, deg):  # MIDI triad (root position, low register) for a scale degree
    tonic, mode = KEYS[key]
    sc = SCALE[mode]
    return [tonic + sc[(deg + i) % 7] + 12 * ((deg + i) // 7) for i in (0, 2, 4)]

# --- instruments ----------------------------------------------------------------------------------

def pluck(f, dur, r, vel=1.0, t60=3.0):
    """Karplus-Strong, block-vectorized (each block of N depends only on the previous N+1 samples), then
    resampled to fix the integer-delay tuning error, then a guitar-body filter."""
    N = int(SR / f)
    n = T(dur * 1.05) + N + 2
    y = np.zeros(n)
    exc = r.uniform(-1, 1, N)
    k = 3
    y[1:N + 1] = np.convolve(exc, np.ones(k) / k, "same")  # soft (flesh, not pick) excitation
    d = 10 ** (-3 / (f * t60))
    i = N + 1
    while i < n:
        m = min(N, n - i)
        y[i:i + m] = d * 0.5 * (y[i - N:i - N + m] + y[i - N - 1:i - N - 1 + m])
        i += m
    ratio = f / (SR / (N + 0.5))
    m = T(dur)
    out = np.interp(np.arange(m) * ratio, np.arange(n), y)
    out = cfilt(np.concatenate([out, np.zeros(T(0.05))]), mul(peaks((110, 40, 1.0), (220, 70, 0.7), (500, 300, 0.5), (1500, 900, 0.3)), lp(4200)))[:m]
    return out * adsr(m, 0.001, min(0.3, dur / 3)) * vel

def pad(midis, dur, t0, r, fc_mid=900):
    """Two detuned saws per note, additive to ~2.5 kHz; low-pass cutoff drifts with global time t0."""
    n = T(dur)
    t = np.arange(n) / SR
    fc = fc_mid * (1 + 0.35 * np.sin(2 * np.pi * (t + t0) / 23.0))  # slow filter movement
    out = np.zeros(n)
    for m in midis:
        f0 = hz(m)
        for det in (-0.0045, 0.0045):
            ff = f0 * (1 + det)
            ph = r.uniform(0, 2 * np.pi)
            for kk in range(1, int(2500 / ff) + 1):
                out += (1 / kk) / np.sqrt(1 + (kk * ff / fc) ** 4) * np.sin(2 * np.pi * kk * ff * t + ph * kk)
    return out * adsr(n, min(1.2, dur * 0.3), min(1.6, dur * 0.4)) / len(midis)

def piano(f, dur, r, vel=1.0):
    n = T(dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for k in range(1, min(14, int(7000 / f)) + 1):
        fk = k * f * np.sqrt(1 + 0.0004 * k * k)
        dec = 3.0 * (f / 262) ** -0.4 / k ** 0.8
        for dt, a in ((0, 1.0), (0.5, 0.6)):  # two strings, a hair apart
            out += a * vel / k ** 1.4 * np.exp(-t / dec) * np.sin(2 * np.pi * (fk + dt) * t)
    ham = np.zeros(n)
    ham[:T(0.006)] = r.standard_normal(T(0.006)) * 0.15
    return (out + cfilt(ham, lp(2000))) * adsr(n, 0.003, min(0.4, dur / 3))

def tine(f, dur):  # music box
    t = np.arange(T(dur)) / SR
    return (np.exp(-t / 1.4) * np.sin(2 * np.pi * f * t) + 0.25 * np.exp(-t / 0.25) * np.sin(2 * np.pi * f * 3.0 * t)
            + 0.08 * np.exp(-t / 0.08) * np.sin(2 * np.pi * f * 5.4 * t)) * adsr(len(t), 0.002, 0.2)

def spread(mix, x, p):  # equal-power pan
    a = (p + 1) * np.pi / 4
    mix[:, 0] += x * np.cos(a)
    mix[:, 1] += x * np.sin(a)

# --- fragments ------------------------------------------------------------------------------------

def fragment(mood, key, idx, r):
    mode = KEYS[key][1]
    bpm = int(r.choice(MOODS[mood][0]))
    bars = 8 if idx % 2 == 0 else 16
    beat = 60.0 / bpm
    n = T(bars * 4 * beat)
    mix = np.zeros((n, 2))
    padmix = np.zeros((n, 2))
    prog = list(PROGS[mode][r.integers(len(PROGS[mode]))])
    if bars == 16:  # two progressions back to back, both landing on the tonic
        prog += PROGS[mode][r.integers(len(PROGS[mode]))]
    for b, deg in enumerate(prog):
        t0 = b * 4 * beat
        c = chord(key, deg)
        last = b == bars - 1
        # pad: one chord per bar (night: two bars each), voiced an octave up, overlapping a little
        if mood != "night" or b % 2 == 0 or last:
            span = (1 if mood != "night" or last else 2) * 4 * beat
            voicing = [c[0] + 12, c[1] + 12, c[2] + 12] + ([c[0] + 24] if mood == "night" else [])
            for ch, s in ((0, -0.35), (1, 0.35)):
                p = pad(voicing, span + (0.6 if not last else 0.0), t0, r, 700 if mood == "night" else 950)
                buf = np.zeros(n)
                put(buf, p, t0)
                padmix[:, ch] += buf * (0.5 if mood == "trail" else (0.4 if mood == "downtown" else 0.9))
        if mood == "night":
            continue
        # fingerpicking: bass on beats 1 and 3 (root, fifth), treble on the eighths from the chord tones
        tones = [c[0] + 12, c[1] + 12, c[2] + 12, c[0] + 24, c[1] + 24]
        rest = 0.35 if mood == "trail" else 0.12
        if last:  # a slow strum of the tonic and let it ring
            for j, m in enumerate([c[0], c[2], c[0] + 12, c[1] + 12, c[2] + 12, c[0] + 24]):
                buf = np.zeros(n)
                put(buf, pluck(hz(m), 4 * beat, r, 0.7, 4.0), t0 + j * 0.035)
                spread(mix, buf, -0.3 + 0.12 * j)
            if mood == "downtown":
                buf = np.zeros(n)
                put(buf, piano(hz(c[0] + 24), 4 * beat, r, 0.5), t0 + beat)
                spread(mix, buf, 0.1)
            continue
        for e in range(8):
            buf = np.zeros(n)
            if e in (0, 4):
                put(buf, pluck(hz(c[0] if e == 0 else c[2] - 12 if c[2] - 12 >= c[0] else c[2]), 2 * beat, r, 0.8, 2.5), t0 + e * beat / 2)
                spread(mix, buf, -0.25)
            elif r.random() > rest:
                put(buf, pluck(hz(tones[r.integers(len(tones))]), 1.5 * beat, r, r.uniform(0.35, 0.6), 2.0), t0 + e * beat / 2 + r.uniform(0, 0.012))
                spread(mix, buf, r.uniform(0.0, 0.35))
        if mood == "downtown":  # bass pluck + a sparse piano line on chord and scale tones
            buf = np.zeros(n)
            put(buf, pluck(hz(c[0] - 12), 3 * beat, r, 0.7, 3.0), t0)
            spread(mix, buf, 0.0)
            sc = SCALE[mode]
            for q in range(r.integers(1, 3)):
                step = r.integers(0, 4) * beat
                m = c[r.integers(3)] + 24 if r.random() < 0.7 else KEYS[key][0] + 24 + sc[r.integers(7)]
                buf = np.zeros(n)
                put(buf, piano(hz(m), 2.5 * beat, r, r.uniform(0.35, 0.6)), t0 + step)
                spread(mix, buf, r.uniform(-0.1, 0.3))
    rv = lambda x: np.stack([reverb(x[:, i], r, 2.4, 0.35, 5000) for i in range(2)], 1)
    meta = {"mood": mood, "key": key, "bpm": bpm, "bars": bars, "end_chord": prog[-1]}
    if mood == "trail":  # stems, so music.gd can rebalance at dusk (pad +2 dB, plucks -2 dB)
        meta["stems"] = ["pad", "plucks"]
        return {"pad": rv(padmix), "plucks": rv(mix)}, meta
    return rv(mix + padmix), meta

def brushes(r):  # 4 bars at 84 bpm: swirls on each beat, taps on 2 and 4, ghost eighths, a soft kick
    beat = 60 / 84
    n = T(16 * beat)
    mix = np.zeros((n, 2))
    for b in range(16):
        m = T(beat)
        sw = cfilt(r.standard_normal(m), band(2500, 9000)) * np.sin(np.pi * np.linspace(0, 1, m)) ** 2 * 0.25
        buf = np.zeros(n)
        put(buf, sw, b * beat)
        spread(mix, buf, 0.3 if b % 2 else -0.3)
        hit = np.zeros(n)
        if b % 2 == 1:
            put(hit, cfilt(np.concatenate([r.standard_normal(T(0.03)) * np.linspace(1, 0, T(0.03)), np.zeros(T(0.05))]), band(1500, 6000)) * 0.8, b * beat)
        put(hit, cfilt(np.concatenate([r.standard_normal(T(0.015)) * np.linspace(1, 0, T(0.015)), np.zeros(T(0.05))]), band(2000, 7000)) * 0.2, b * beat + beat / 2)
        if b % 2 == 0:
            t = np.arange(T(0.25)) / SR
            put(hit, np.exp(-t / 0.08) * np.sin(2 * np.pi * 58 * t) * 0.6, b * beat)
        spread(mix, hit, 0.0)
    return np.stack([reverb(mix[:, i], r, 0.8, 0.2) for i in range(2)], 1), {"bpm": 84, "bars": 4}

def music_box(r):  # D major, 8 bars at 72 bpm, ends on D
    beat = 60 / 72
    n = T(32 * beat)
    mel = [74, 78, 81, 78, 76, 78, 74, None, 79, 78, 76, 73, 74, 76, 78, None, 81, 79, 78, 76, 78, 79, 81, None, 83, 81, 78, 76, 73, 76, 74, None]
    mix = np.zeros((n, 2))
    for i, m in enumerate(mel):
        if m:
            buf = np.zeros(n)
            put(buf, tine(hz(m + 12), 2.5), i * beat + r.uniform(0, 0.01))
            spread(mix, buf, r.uniform(-0.2, 0.2))
    return np.stack([reverb(mix[:, i], r, 1.8, 0.3) for i in range(2)], 1), {"bpm": 72, "bars": 8, "end_chord": 0}

def jobs():
    out = {}
    for mood in MOODS:
        for key in KEYS:
            for i in range(4):
                out["%s_%s_%d" % (mood, key, i + 1)] = (lambda m, k, i_: lambda r: fragment(m, k, i_, r))(mood, key, i)
    out["layer_brushes"] = brushes
    out["layer_music_box"] = music_box
    return out

def render(name, fn):
    r = np.random.default_rng(zlib.crc32(name.encode()))
    x, meta = fn(r)
    stems = x if isinstance(x, dict) else {"": x}
    stems = {k: v - v.mean(0) for k, v in stems.items()}
    peak = MOODS.get(name.split("_")[0], (None, -6.6))[1]
    g = 10 ** (peak / 20) / np.abs(sum(stems.values())).max()  # one gain: the stems sum to the -6.6 dBFS mix
    os.makedirs(OUT, exist_ok=True)
    for k, v in stems.items():
        x = v * g
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "5",
                        os.path.join(OUT, name + ("_" + k if k else "") + ".ogg")], input=x.astype("<f4").tobytes(), check=True)
    meta.update(name=name, secs=round(len(x) / SR, 4))
    return meta

if __name__ == "__main__":
    J = jobs()
    mpath = os.path.join(OUT, "manifest.json")
    man = json.load(open(mpath)) if os.path.exists(mpath) else {}
    for nm in sys.argv[1:] or J:
        man[nm] = render(nm, J[nm])
        print("wrote", nm, man[nm]["secs"], "s")
    json.dump(dict(sorted(man.items())), open(mpath, "w"), indent=1)
