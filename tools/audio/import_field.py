#!/usr/bin/env python3
"""Import a field recording (Bennett's phone, or a CC0 download) as an ambience bed or loop.

  python3 tools/audio/import_field.py <file> [<file> ...] --as <bed_name> [options]

Several files are layered (each loudness-matched, then summed; decorrelated takes of the same place make a
fuller bed). Steps: decode (anything ffmpeg reads: .m4a from a phone, .wav, .mp3, .flac) to 48 kHz float; drop
--trim seconds at both ends (handling noise) and any leading/trailing silence; high-pass (--highpass, 40 Hz:
wind rumble, handling thumps) and optional --lowpass; pick the steadiest --secs window (the one whose 3 s
loudness varies least, so a passing car or a voice is skipped) unless --start is given; make a seamless loop
with an equal-power --xfade crossfade of the window's tail into its head; normalise to -18 LUFS with a
transparent peak limiter at -4 dBFS; write game/assets/v2/audio/<bed_name>.ogg (Vorbis q5, 48 kHz, stereo for beds, mono for
point loops); record it in game/assets/v2/audio/manifest.json ("source": "field", measured loudness and the
gain_db audio.gd applies to reach its mix target in tools/audio/mix.json, or --target); and add or replace its
row in docs/ATTRIBUTION.md ("Field recordings"). synth.py never overwrites a field bed (unless --force).

Bed names that fit Bennett's recordings: river_falls_near (the falls, close), river_falls_far, river_reach
(the river banks), wind_light (the default quiet bed: breeze in the trees), trail_dusk (the trail at dusk),
trolley_stop (a downtown trolley stop), city_hum_day (downtown at noon), city_hum_night.
One-shots: --oneshots N (--windows for talk: the most speech-like stretches) cuts the N most distinct events (a laugh, a bark, a phrase of talk) out of the files
instead of a loop, each --len seconds at most, faded in 10 ms and out 150 ms, loudness-normalised, written as
<name>_1..N (mono); audio.gd plays them as the people layer (laugh, chatter, dog_bark).
Then: godot --headless --path game --import, and python3 tools/audio/check_audio.py.
"""
import argparse, datetime, os, re, subprocess, sys
import numpy as np
from scipy import signal
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import synth, sampler, measure

SR = synth.SR
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
ATTR = os.path.join(ROOT, "docs/ATTRIBUTION.md")
OPTIONAL = {"trail_dusk": 2, "trolley_stop": 2}  # beds audio.gd plays only when a recording exists (no synth fallback)
PEOPLE = {"people_murmur": 1, "laugh": 1, "chatter": 1, "dog_bark": 1}  # the people layer (mono, positional)

def load(path, trim):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ar", str(SR), "-ac", "2", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<f4").reshape(-1, 2).astype(np.float64)
    x = x[int(trim * SR):len(x) - int(trim * SR)]
    env = np.abs(x).max(1)
    live = np.flatnonzero(env > env.max() * 10 ** (-50 / 20))
    return x[live[0]:live[-1] + 1] if len(live) else x

def steadiest(x, n, step_s=1.0):
    """Start of the n-sample window whose 3 s block loudness has the smallest spread (and no single loud event)."""
    if len(x) <= n:
        return 0
    blk = 3 * SR
    k = sampler._K if hasattr(sampler, "_K") else None
    y = signal.sosfilt(k, x, axis=0) if k is not None else x
    e = np.array([10 * np.log10((y[i:i + blk] ** 2).mean() + 1e-20) for i in range(0, len(y) - blk, SR)])
    best, bi = 1e9, 0
    w = n // SR - 3
    for s in range(0, max(len(e) - w, 1), int(step_s)):
        seg = e[s:s + w]
        score = seg.std() + 0.5 * (seg.max() - np.median(seg))
        if score < best:
            best, bi = score, s
    return bi * SR

def loop(x, n, xf):
    """n samples looping seamlessly: the xf samples after the window are crossfaded (equal power) into its head."""
    if len(x) < n + xf:
        n = len(x) - xf
    y = x[:n].copy()
    t = np.linspace(0, np.pi / 2, xf)[:, None]
    y[:xf] = x[:xf] * np.sin(t) + x[n:n + xf] * np.cos(t)
    return y

def events(x, count, maxlen, gap=1.0, smooth=0.02, minlen=0.0):
    """[(start, end)] sample ranges of the `count` most prominent events: 20 ms envelope of the mono mix,
    peaks at least `gap` s apart ranked by height over the local (5 s median) floor; each runs from 60 ms
    before the rise to where the envelope falls 20 dB under its peak (at most maxlen s)."""
    from scipy.ndimage import median_filter
    m = x.mean(1)
    w = max(int(smooth * SR) // 4 * 4, 8)
    hop = SR // 200  # 5 ms hops
    cs = np.concatenate([[0.0], np.cumsum(m ** 2)])
    c = np.arange(0, len(m), hop)
    lo, hi = np.maximum(c - w // 2, 0), np.minimum(c + w // 2, len(m))
    env = np.sqrt((cs[hi] - cs[lo]) / np.maximum(hi - lo, 1)) + 1e-9
    db = 20 * np.log10(env)
    floor = median_filter(db, size=1000, mode="nearest")
    prom = db - floor
    out = []
    order = np.argsort(-prom)
    taken = np.zeros(len(db), bool)
    for i in order:
        if len(out) >= count or prom[i] < 8:
            break
        if taken[max(0, i - int(gap * SR / hop)):i + int(gap * SR / hop)].any():
            continue
        a = i
        while a > 0 and db[a - 1] > db[i] - 20 and (i - a) * hop < 0.5 * SR:
            a -= 1
        b = i
        while b < len(db) - 1 and db[b + 1] > db[i] - 20 and (b - a) * hop < maxlen * SR:
            b += 1
        taken[a:b + 1] = True
        if (b - a) * hop < minlen * SR:
            continue
        out.append((max(0, a * hop - int(0.06 * SR)), min(len(m), b * hop + int(0.15 * SR)), float(prom[i])))
    return sorted(out)

def windows(x, count, secs):
    """[(start, end, score)]: `count` non-overlapping secs-long windows with the most syllable-rate loudness
    modulation (the std of the 50 ms envelope in dB), i.e. the most speech-like stretches of a talk recording."""
    m = x.mean(1)
    hop = SR // 20
    env = 10 * np.log10(np.array([(m[i:i + hop] ** 2).mean() for i in range(0, len(m) - hop, hop)]) + 1e-12)
    n = int(secs * 20)
    sc = np.array([env[i:i + n].std() - 0.3 * abs(env[i:i + n].mean() - np.median(env)) for i in range(0, len(env) - n, 5)])
    out = []
    for j in np.argsort(-sc):
        i = j * 5
        if all(abs(i - o) >= n for o, _ in out):
            out.append((i, sc[j]))
        if len(out) >= count:
            break
    return sorted((i * hop, i * hop + n * hop, float(q)) for i, q in out)

def attribution(bed, files, credit, url, lic):
    row = "| %s | %s | %s | %s | `%s` (tools/audio/import_field.py, %s) |" % (
        ", ".join(os.path.basename(f) for f in files), credit, url or "-", lic, bed, datetime.date.today().isoformat())
    s = open(ATTR).read() if os.path.exists(ATTR) else ""
    head = "\n## Field recordings (ambience beds)\n\n| Recording | Author | Source | License | Used as |\n|---|---|---|---|---|\n"
    if "## Field recordings (ambience beds)" not in s:
        s = s.rstrip("\n") + "\n" + head
    lines = [l for l in s.split("\n") if not re.search(r"\| `%s` \(tools/audio/import_field.py" % re.escape(bed), l)]
    i = max(j for j, l in enumerate(lines) if l.startswith("|---") and j > next(k for k, m in enumerate(lines) if m.startswith("## Field recordings")))
    while i + 1 < len(lines) and lines[i + 1].startswith("|"):
        i += 1
    lines.insert(i + 1, row)
    open(ATTR, "w").write("\n".join(lines).rstrip("\n") + "\n")

def oneshots(a):
    man = synth.load_manifest()
    for k in [k for k in man if re.fullmatch(re.escape(a.bed) + r"_\d+", k)]:  # replace the whole set
        man.pop(k)
        for ext in (".ogg", ".ogg.import"):
            if os.path.exists(os.path.join(synth.OUT, k + ext)):
                os.remove(os.path.join(synth.OUT, k + ext))
    cand = []
    for f in a.files:
        x = load(f, a.trim)
        x = signal.sosfiltfilt(signal.butter(2, a.highpass, "hp", fs=SR, output="sos"), x, axis=0)
        if a.lowpass:
            x = signal.sosfiltfilt(signal.butter(2, a.lowpass, "lp", fs=SR, output="sos"), x, axis=0)
        for s0, s1, pr in (windows(x, a.oneshots, a.len) if a.windows else events(x, a.oneshots, a.len, 1.0, a.smooth, a.minlen)):
            cand.append((pr, f, x[s0:s1].mean(1), s0))
    cand.sort(key=lambda c: -c[0])
    if a.target is not None:
        synth.MIX.setdefault("people", {})[a.bed + "_"] = a.target
    for i, (pr, f, y, s0) in enumerate(cand[:a.oneshots]):
        y = y - y.mean()
        fi, fo = (int(0.3 * SR), int(0.5 * SR)) if a.windows else (int(0.01 * SR), int(0.15 * SR))
        y[:fi] *= np.linspace(0, 1, fi)
        y[-fo:] *= np.linspace(1, 0, fo) ** 2
        st = np.stack([y, y], 1)
        y *= 10 ** ((-20 - sampler.lufs(st)) / 20)
        y *= sampler.limit_gain(y[:, None], -4.0)
        nm = "%s_%d" % (a.bed, i + 1)
        path = os.path.join(synth.OUT, nm + ".ogg")
        synth.write_ogg(y[:, None], path, 1)
        e = synth.measure_entry(synth.decode(path, 1), nm, "field", **{"from": ["%s@%.2fs" % (os.path.basename(f), s0 / SR)], "author": a.author, "url": a.url, "license": a.license, "loop": False})
        man[nm] = e
        print("%s: %s, %.2f s, prominence %.0f dB, %.1f LUFS, heard %.1f LUFS, peak %.1f dBFS" % (nm, e["from"][0], e["secs"], pr, e["lufs"], e["lufs"] + e["gain_db"], e["tp"] + e["gain_db"]))
    synth.save_manifest(man)
    attribution(a.bed + "_1..%d" % min(a.oneshots, len(cand)), a.files, a.author, a.url, a.license)

def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("files", nargs="+")
    ap.add_argument("--as", dest="bed", required=True)
    ap.add_argument("--secs", type=float, default=60.0, help="loop length (default 60 s, or all there is)")
    ap.add_argument("--start", type=str, default="", help="window start in s (one value, or one per file, comma separated); default: steadiest")
    ap.add_argument("--trim", type=float, default=1.0, help="seconds dropped at both ends (default 1)")
    ap.add_argument("--xfade", type=float, default=3.0)
    ap.add_argument("--highpass", type=float, default=40.0)
    ap.add_argument("--lowpass", type=float, default=0.0)
    ap.add_argument("--mono", action="store_true", help="write mono (point loops); default: the channels synth.py uses for this name")
    ap.add_argument("--target", type=float, default=None, help="loudness as heard in LUFS (default: tools/audio/mix.json)")
    ap.add_argument("--author", default="Bennett Meares (own recording)")
    ap.add_argument("--url", default="")
    ap.add_argument("--license", default="Swamp Rabbit Surfers project (own recording)")
    ap.add_argument("--note", default="", help="free text for the manifest (place, date, phone)")
    ap.add_argument("--oneshots", type=int, default=0, help="cut N one-shot events (<name>_1..N) instead of a loop")
    ap.add_argument("--len", type=float, default=3.0, help="longest one-shot, s")
    ap.add_argument("--windows", action="store_true", help="one-shots: the most speech-like --len windows instead of events (conversation)")
    ap.add_argument("--minlen", type=float, default=0.0, help="shortest one-shot, s")
    ap.add_argument("--smooth", type=float, default=0.02, help="envelope window for finding events, s (0.25 for laughs and talk)")
    a = ap.parse_args()
    if a.oneshots:
        return oneshots(a)
    if a.bed not in synth.SOUNDS and a.bed not in OPTIONAL and a.bed not in PEOPLE and a.target is None:
        sys.exit("unknown bed %r: use one audio.gd plays (%s) or pass --target LUFS" % (a.bed, ", ".join(sorted(set(synth.MIX["beds"]) | set(OPTIONAL)))))
    ch = 1 if a.mono or a.bed in PEOPLE or (a.bed in synth.SOUNDS and synth.SOUNDS[a.bed][2] == 1) else 2
    starts = [float(v) for v in a.start.split(",")] if a.start else []
    n, xf = int(a.secs * SR), int(a.xfade * SR)
    layers, used = [], []
    for i, f in enumerate(a.files):
        x = load(f, a.trim)
        x = signal.sosfiltfilt(signal.butter(2, a.highpass, "hp", fs=SR, output="sos"), x, axis=0)
        if a.lowpass:
            x = signal.sosfiltfilt(signal.butter(2, a.lowpass, "lp", fs=SR, output="sos"), x, axis=0)
        s0 = int(starts[min(i, len(starts) - 1)] * SR) if starts else steadiest(x, n + xf)
        seg = x[s0:s0 + n + xf]
        used.append("%s@%.1fs" % (os.path.basename(f), s0 / SR))
        seg = seg * 10 ** ((-20 - sampler.lufs(seg)) / 20)
        layers.append(seg)
    m = min(len(l) for l in layers)
    x = sum(l[:m] for l in layers) / np.sqrt(len(layers))
    y = loop(x, min(n, m - xf), xf)
    y -= y.mean(0)
    if ch == 1:
        y = y.mean(1, keepdims=True)
    st = np.repeat(y, 2, 1) if ch == 1 else y
    y *= 10 ** ((-18 - sampler.lufs(st)) / 20)
    k = int(0.05 * SR)  # transparent peak limiter to -4 dBFS (a splash, a gust), computed circularly so the seam stays clean
    lim = sampler.limit_gain(np.concatenate([y[-k:], y, y[:k]]), -4.0)[k:-k]
    y *= lim[:, None]
    path = os.path.join(synth.OUT, a.bed + ".ogg")
    synth.write_ogg(y, path, ch)
    man = synth.load_manifest()
    if a.target is not None:
        synth.MIX["beds"][a.bed] = a.target
    elif a.bed in OPTIONAL:
        synth.MIX["beds"].setdefault(a.bed, -34)
    e = synth.measure_entry(synth.decode(path, ch), a.bed, "field", **{"from": used, "author": a.author, "url": a.url, "license": a.license, "loop": True})
    if a.note:
        e["note"] = a.note
    man[a.bed] = e
    synth.save_manifest(man)
    attribution(a.bed, a.files, a.author, a.url, a.license)
    print("%s: %s -> %.1f s %s, %.1f LUFS, %.1f dBTP, tonal %.1f dB, crackle %.1f, gain %.1f dB (heard %.0f LUFS)" % (
        a.bed, " + ".join(used), len(y) / SR, "mono" if ch == 1 else "stereo", e["lufs"], e["tp"], e["tonal_db"], e["crackle"], e["gain_db"], e["lufs"] + e["gain_db"]))

if __name__ == "__main__":
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("game/assets/v2/audio + manifest + docs/ATTRIBUTION.md")  # b36: real data build only with --write (docs/TESTING.md)
    main()
