#!/usr/bin/env python3
"""Every sound in synth.SOUNDS exists as OGG (or as a field recording, manifest "source": "field"), decodes to
48 kHz with the right channel count and duration, peaks at or under -3 dBFS, and loops are seamless: the jump from
the last sample to the first is no bigger than the largest sample-to-sample step in the last/first 512 samples.
Mix (game/assets/v2/audio/manifest.json against tools/audio/mix.json): every sound has an entry; beds and loops
are within 1.5 LU of their loudness target as heard (file LUFS + gain_db; ambience ~-30, the falls -22); every
sound's heard true peak (tp + gain_db) is at or under -6 dBFS. Ringing: no bed or loop has a sustained narrowband
peak more than 18 dB above its local spectrum (measure.tonal). Crackle: beds and continuous loops have under
5 per mille impulsive 1 ms windows above 3 kHz (measure.crackle; the freehub pawl and board/brick joints are
rhythmic by design and allowed 80). Retired sounds (horns, the diesel bus, the bird beds) are gone.
tonal = sustained peak dB @ Hz, crk = crackle per mille, heard = LUFS as heard (beds, loops) or peak (events).
Music (music/manifest.json, stems summed): >= 30 fragments, peaks <= -6 dBFS, true peak < -3 dBTP, no clipping,
integrated loudness -19.5 LUFS or quieter (BS.1770, sampler.lufs), DC offset < 1e-3, no silent hole > 2 s inside
a fragment (50 ms windows 40 dB under its loudness), seamless, length = bars x 4 beats at 58-84 bpm (fragments 40-110 s), ending on the
tonic; spectral centroid printed against the oscillator score (tools/audio/music_baseline.json).
Run: python3 tools/audio/check_audio.py
"""
import os, re, subprocess, sys, json
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import SOUNDS, OUT, SR, RETIRED, MIX, target
import measure

RHYTHMIC = {"freehub_click_loop": 80.0, "tire_boards": 80.0, "tire_brick": 80.0}
bad = 0
mf = json.load(open(os.path.join(OUT, "manifest.json"))) if os.path.exists(os.path.join(OUT, "manifest.json")) else {}
extra = [n for n, e in mf.items() if n not in SOUNDS and e.get("source") == "field"]  # optional beds, the people layer
missing = [n for n in ["people_murmur"] + ["%s_%d" % (k, i) for k, c in (("laugh", 6), ("chatter", 6), ("dog_bark", 4)) for i in range(1, c + 1)] if n not in mf]
print("%-26s %2s %6s %7s %6s %6s %6s %13s %6s %6s  %s" % ("name", "ch", "secs", "peak_dB", "lufs", "gain", "heard", "tonal", "crk", "src", "ok"))
for name in list(SOUNDS) + extra:
    _, secs, ch, loop = SOUNDS[name] if name in SOUNDS else (None, None, mf[name].get("ch", 2), mf[name].get("loop", True))
    path = os.path.join(OUT, name + ".ogg")
    e = mf.get(name, {})
    field = e.get("source") == "field"
    if not os.path.exists(path):
        print("%-26s MISSING" % name); bad += 1; continue
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<f4").reshape(-1, ch).astype(np.float64)
    dur = len(x) / SR
    peak = 20 * np.log10(np.abs(x).max() + 1e-12)
    why = []
    if peak > -3.0: why.append("peak")
    if not (abs(dur - secs) < 0.01 if secs and not field else (0.02 < dur < 70 if not loop else 10 < dur < 70)): why.append("duration")
    if loop:
        jump, step = measure.seam(x)
        if jump > step * 1.5 + 2e-3: why.append("seam %.4f/%.4f" % (jump, step))  # 2e-3: Vorbis coding noise at the stream edges
    if not e or "gain_db" not in e:
        why.append("no manifest entry"); heard = float("nan"); t, hz, crk = 0, 0, 0
    else:
        try:
            kind, want = target(name)  # tools/audio/mix.json (a stale gain_db shows up here)
        except KeyError:
            kind, want = next(iter(e["target"].items()))  # a bed imported with --target
        heard = e["lufs"] + e["gain_db"] if kind == "lufs" else e["tp"] + e["gain_db"]
        if e["tp"] + e["gain_db"] > -6.0 + 0.05: why.append("heard peak %.1f" % (e["tp"] + e["gain_db"]))
        capped = e["tp"] + e["gain_db"] > -6.1
        if abs(heard - want) > 1.5 and not (capped and heard < want): why.append("target %.0f" % want)
        t, hz = measure.tonal(x) if loop else (0.0, 0.0)
        crk = measure.crackle(x) if loop else 0.0
        if loop and t > 18.0: why.append("ringing %.0f dB @ %.0f Hz" % (t, hz))
        if loop and crk > RHYTHMIC.get(name, 5.0): why.append("crackle")
    bad += bool(why)
    print("%-26s %2d %6.2f %7.2f %6.1f %6.1f %6.1f %13s %6s %6s  %s" % (name, ch, dur, peak, e.get("lufs", float("nan")), e.get("gain_db", float("nan")), heard,
          ("%.1f @ %5.0f" % (t, hz)) if loop else "-", ("%.1f" % crk) if loop else "-", "field" if field else "synth", "ok" if not why else "FAIL " + ", ".join(why)))
for n in missing:
    print("%-26s MISSING (tools/audio/fetch_field.sh)" % n); bad += 1
people = [n for n in extra if re.match(r"(people_murmur|laugh_|chatter_|dog_bark_)", n)]
loud = [n for n in people if mf[n]["lufs"] + mf[n]["gain_db"] > -28.0]
print("people layer: %d sounds, loudest %.1f LUFS within 5 m (limit -28)%s" % (len(people), max([mf[n]["lufs"] + mf[n]["gain_db"] for n in people] or [-99]), "" if not loud else " FAIL too loud: %s" % loud))
bad += len(loud)
gone = [n for n in RETIRED if os.path.exists(os.path.join(OUT, n + ".ogg"))]
print("retired (horns, diesel bus engine, bird beds, mulch tyre): %s" % ("all removed" if not gone else "FAIL still present: %s" % gone))
bad += len(gone)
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
          and abs(len(x) / SR - want) < 0.01 and m.get("end_chord", 0) == 0 and m["bpm"] in range(58, 85)
          and ("mood" not in m or 40.0 <= len(x) / SR <= 110.0)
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
