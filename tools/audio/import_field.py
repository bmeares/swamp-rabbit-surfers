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
    a = ap.parse_args()
    if a.bed not in synth.SOUNDS and a.bed not in OPTIONAL and a.target is None:
        sys.exit("unknown bed %r: use one audio.gd plays (%s) or pass --target LUFS" % (a.bed, ", ".join(sorted(set(synth.MIX["beds"]) | set(OPTIONAL)))))
    ch = 1 if a.mono or (a.bed in synth.SOUNDS and synth.SOUNDS[a.bed][2] == 1) else 2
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
    e = synth.measure_entry(synth.decode(path, ch), a.bed, "field", **{"from": used, "author": a.author, "url": a.url, "license": a.license})
    if a.note:
        e["note"] = a.note
    man[a.bed] = e
    synth.save_manifest(man)
    attribution(a.bed, a.files, a.author, a.url, a.license)
    print("%s: %s -> %.1f s %s, %.1f LUFS, %.1f dBTP, tonal %.1f dB, crackle %.1f, gain %.1f dB (heard %.0f LUFS)" % (
        a.bed, " + ".join(used), len(y) / SR, "mono" if ch == 1 else "stereo", e["lufs"], e["tp"], e["tonal_db"], e["crackle"], e["gain_db"], e["lufs"] + e["gain_db"]))

if __name__ == "__main__":
    main()
