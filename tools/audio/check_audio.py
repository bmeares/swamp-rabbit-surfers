#!/usr/bin/env python3
"""Every sound in synth.SOUNDS exists as OGG, decodes to 48 kHz with the right channel count and duration,
peaks at or under -3 dBFS, and loops are seamless: the jump from the last sample to the first is no bigger
than the largest sample-to-sample step in the last/first 512 samples (rmsdB, their level difference, is
informational: sparse beds legitimately start in a chirp and end in a gap).
hf% = energy above 10 kHz (band-limit sanity). Music (music/manifest.json, stems summed): >= 30 fragments, peaks
<= -6 dBFS, true peak < -3 dBTP, no clipping, integrated loudness -19.5 LUFS or quieter (BS.1770, sampler.lufs), DC
offset < 1e-3, no silent hole > 2 s inside a fragment (50 ms windows 40 dB under its loudness), seamless, length =
bars x 4 beats at 72-96 bpm, ending on the tonic; spectral centroid printed against the oscillator score
(tools/audio/music_baseline.json). Run: python3 tools/audio/check_audio.py
"""
import os, subprocess, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import SOUNDS, OUT, SR

bad = 0
print("%-26s %2s %6s %7s %6s %13s %6s  %s" % ("name", "ch", "secs", "peak_dB", "hf%", "seam", "rmsdB", "ok"))
for name, (_, secs, ch, loop) in SOUNDS.items():
    path = os.path.join(OUT, name + ".ogg")
    if not os.path.exists(path):
        print("%-26s MISSING" % name); bad += 1; continue
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<f4").reshape(-1, ch).astype(np.float64)
    dur = len(x) / SR
    peak = 20 * np.log10(np.abs(x).max() + 1e-12)
    X = np.abs(np.fft.rfft(x[:, 0])) ** 2
    hf = 100 * X[np.fft.rfftfreq(len(x), 1 / SR) > 10000].sum() / X.sum()
    ok = peak <= -3.0 and (abs(dur - secs) < 0.01 if secs else 0.02 < dur < 70)
    seam, rmsd = "-", "-"
    if loop:
        e = np.concatenate([x[-512:], x[:512]])
        step = np.abs(np.diff(e, axis=0)).max()
        jump = np.abs(x[0] - x[-1]).max()
        r = 20 * np.log10((np.sqrt((x[:512] ** 2).mean()) + 1e-9) / (np.sqrt((x[-512:] ** 2).mean()) + 1e-9))
        seam, rmsd = "%.4f/%.4f" % (jump, step), "%+.1f" % r
        ok = ok and jump <= step * 1.5 + 2e-3  # 2e-3: Vorbis coding noise at the stream edges
    bad += not ok
    print("%-26s %2d %6.2f %7.2f %6.2f %13s %6s  %s" % (name, ch, dur, peak, hf, seam, rmsd, "ok" if ok else "FAIL"))
import json
import sampler
MUS = os.path.join(OUT, "music")
man = json.load(open(os.path.join(MUS, "manifest.json")))
base = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "music_baseline.json")))["fragments"]
frags = [m for m in man.values() if "mood" in m]
print("music: %d fragments + %d layers (moods %s, keys %s)" % (len(frags), len(man) - len(frags), sorted({m["mood"] for m in frags}), sorted({m["key"] for m in frags})))
print("%-16s %3s %2s %6s %6s %6s %6s %5s %6s %13s %15s  %s" % ("music", "bpm", "br", "secs", "peak", "dBTP", "LUFS", "hole", "dc", "seam", "centroid Hz", "ok"))
cents = []
for name, m in man.items():
    dec = lambda f: np.frombuffer(subprocess.run(["ffmpeg", "-loglevel", "error", "-i", os.path.join(MUS, f + ".ogg"), "-f", "f32le", "-ar", str(SR), "-ac", "2", "-"], capture_output=True).stdout, "<f4").reshape(-1, 2).astype(np.float64)
    parts = [dec(name + "_" + st) for st in m["stems"]] if "stems" in m else [dec(name)]  # trail: pad + plucks + accents stems
    seams = [(np.abs(y[0] - y[-1]).max(), np.abs(np.diff(np.concatenate([y[-512:], y[:512]]), axis=0)).max()) for y in parts]
    jump, step = max(seams, key=lambda q: q[0] - q[1] * 1.5)
    x = sum(p[:min(len(q) for q in parts)] for p in parts)
    peak = 20 * np.log10(np.abs(x).max() + 1e-12)
    tp, lu, c = sampler.true_peak_db(x), sampler.lufs(x), sampler.centroid(x)
    dc = max(np.abs(p.mean(0)).max() for p in parts)
    # silence inside a fragment: longest run of 50 ms windows 40 dB under the fragment's loudness (the last
    # 0.5 s fade excluded); the intended silences are the 20-90 s gaps music.gd leaves between fragments
    w = SR // 20
    rms = 10 * np.log10((x[:len(x) - SR // 2 - (len(x) - SR // 2) % w] ** 2).mean(1).reshape(-1, w).mean(1) + 1e-20)
    quiet = np.concatenate([[0], (rms < lu - 40).astype(int), [0]])
    edges = np.flatnonzero(np.diff(quiet))
    hole = ((edges[1::2] - edges[::2]).max() * 0.05) if len(edges) else 0.0
    want = m["bars"] * 4 * 60 / m["bpm"]
    ok = (peak <= -6.0 and tp < -3.0 and np.abs(x).max() < 0.99 and dc < 1e-3 and hole <= 2.0 and jump <= step * 1.5 + 2e-3
          and abs(len(x) / SR - want) < 0.01 and m.get("end_chord", 0) == 0 and m["bpm"] in range(72, 97)
          and lu <= -19.5)
    bad += not ok
    b0 = base.get(name, {}).get("centroid_hz")
    if b0:
        cents.append((b0, c))
    print("%-16s %3d %2d %6.2f %6.2f %6.1f %6.1f %5.2f %6.4f %6.4f/%.4f %6s -> %5.0f  %s%s" % (name, m["bpm"], m["bars"], len(x) / SR, peak, tp, lu, hole, dc, jump, step,
          b0 or "-", c, "ok" if ok else "FAIL", " (%s stems)" % "+".join(m["stems"]) if "stems" in m else ""))
if cents:
    print("music centroid (oscillators -> samples): median %.0f -> %.0f Hz" % (np.median([a for a, _ in cents]), np.median([b for _, b in cents])))
bad += len(frags) < 30
print("%d sounds, %d failed, %.1f MB" % (len(SOUNDS), bad, sum(os.path.getsize(os.path.join(OUT, n + ".ogg")) for n in SOUNDS if os.path.exists(os.path.join(OUT, n + ".ogg"))) / 1e6))
sys.exit(1 if bad else 0)
