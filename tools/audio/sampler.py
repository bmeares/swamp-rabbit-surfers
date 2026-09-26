#!/usr/bin/env python3
"""Offline multisample player for the music renderer (tools/audio/music_synth.py). numpy + scipy only.

Instrument.sfz(path)            reads an SFZ (regions: sample, key/lokey/hikey/pitch_keycenter, lovel/hivel,
                                tune, volume, loop_mode/loop_start/loop_end, ampeg_release)
Instrument.files(dir, parse)    maps loose files by the pitch name in the file name (VCSL layout), with
                                velocity layers from words like soft/medium/loud or pp/mp/f
inst.note(midi, vel, dur, ...)  the nearest sample (in key range, velocity layer) pitch-shifted with a
                                polyphase windowed-sinc resampler (scipy.signal.resample_poly, ratio accurate
                                to < 0.05 cent), looped with a crossfade if it has to sustain longer than the
                                recording, then attack / hold / release envelope, velocity gain and a
                                velocity-dependent low-pass (soft notes are darker, as on the real instrument).
                                Returns stereo (n, 2) float64.
room(x, seed, ...)              stereo convolution reverb with a synthesized room impulse (early reflections
                                + a decaying-noise tail whose highs die faster than its lows)
warm(x, ...)                    high-pass 35 Hz, -dB high shelf and a gentle top roll-off: warm and distant
lufs(x) / true_peak_db(x)       ITU-R BS.1770-4 integrated loudness (K-weighted, gated) and 4x-oversampled peak
Decoded samples are cached as .npy next to the sources (assets-src/audio/samples/_cache, not in git).
"""
import os, re, subprocess, hashlib
from fractions import Fraction
import numpy as np
from scipy import signal

SR = 48000
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets-src/audio/samples"))
CACHE = os.path.join(ROOT, "_cache")
NOTES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}

def note_num(name):
    """'C4' = 60, 'F#1', 'Db3', 'A-1' -> MIDI number."""
    m = re.fullmatch(r"([A-Ga-g])([#b]?)(-?\d)", name)
    if not m:
        return None
    return NOTES[m.group(1).upper()] + {"#": 1, "b": -1, "": 0}[m.group(2)] + 12 * (int(m.group(3)) + 1)

def decode(path):
    """Any audio file -> float32 (n, 2) at 48 kHz (SoX resampler), cached."""
    os.makedirs(CACHE, exist_ok=True)
    st = os.stat(path)
    key = hashlib.sha1(("%s|%d|%d" % (os.path.abspath(path), st.st_size, int(st.st_mtime))).encode()).hexdigest()[:16]
    cp = os.path.join(CACHE, key + ".npy")
    if os.path.exists(cp):
        return np.load(cp)
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-af", "aresample=resampler=soxr:precision=28", "-f", "f32le",
                          "-ar", str(SR), "-ac", "2", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<f4").reshape(-1, 2).copy()
    np.save(cp, x)
    return x

def native_sr(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries", "stream=sample_rate", "-of", "csv=p=0", path],
                         capture_output=True, text=True, check=True).stdout
    return int(out.strip())

class Region:
    def __init__(self, path, lokey, hikey, center, lovel=0, hivel=127, tune=0.0, gain_db=0.0, loop=None, release=None):
        self.path, self.lokey, self.hikey, self.center = path, lokey, hikey, center
        self.lovel, self.hivel, self.tune, self.gain_db, self.loop, self.release = lovel, hivel, tune, gain_db, loop, release
        self._x = None

    @property
    def x(self):
        if self._x is None:
            self._x = decode(self.path).astype(np.float64)
            # trim leading silence (< -60 dBFS) so onsets land on the beat; keep 1 ms of lead-in
            env = np.abs(self._x).max(1)
            on = int(np.argmax(env > 1e-3 * max(env.max(), 1e-9)))
            cut = max(0, on - SR // 1000)
            self._x = self._x[cut:]
            if self.loop:
                s = SR / native_sr(self.path)
                self.loop = (int(self.loop[0] * s) - cut, int(self.loop[1] * s) - cut)
        return self._x

class Instrument:
    def __init__(self, name, regions, release=0.4):
        self.name, self.regions, self.release = name, regions, release
        self._pitched = {}

    @classmethod
    def sfz(cls, path, keep=lambda r: True, name=None):
        base = os.path.dirname(path)
        text = re.sub(r"//.*", "", open(path, encoding="utf-8", errors="replace").read())
        regions, glob, group, cur, mode = [], {}, {}, None, None
        def close():
            if cur is not None:
                o = {**glob, **group, **cur}
                if "sample" in o:
                    lo = int(o.get("lokey", o.get("key", 0)))
                    hi = int(o.get("hikey", o.get("key", 127)))
                    c = int(o.get("pitch_keycenter", o.get("key", lo)))
                    loop = (int(o["loop_start"]), int(o["loop_end"])) if o.get("loop_mode", "no_loop") in ("loop_continuous", "loop_sustain") and "loop_start" in o else None
                    r = Region(os.path.join(base, o["sample"].replace("\\", "/")), lo, hi, c, int(o.get("lovel", 0)), int(o.get("hivel", 127)),
                               float(o.get("tune", 0)), float(o.get("volume", 0)), loop, float(o["ampeg_release"]) if "ampeg_release" in o else None)
                    if keep(r):
                        regions.append(r)
        for tok in re.finditer(r"<(\w+)>|(\w+)=(.*?)(?=\s+\w+=|\s*<|\s*$)", text, re.S | re.M):
            if tok.group(1):
                close()
                mode = tok.group(1)
                cur = {} if mode == "region" else None
                if mode == "group":
                    group = {}
                elif mode == "global":
                    glob = {}
            else:
                k, v = tok.group(2), tok.group(3).strip()
                (cur if mode == "region" else group if mode == "group" else glob)[k] = v
        close()
        return cls(name or os.path.basename(path), regions)

    @classmethod
    def files(cls, folder, rx, vel_of=lambda w: (0, 127), transpose=0, name=None, release=0.4):
        """rx: regex with groups 'note' (and optionally 'vel'); key ranges split halfway between samples."""
        found = []
        for f in sorted(os.listdir(folder)):
            m = re.search(rx, f)
            if m:
                n = note_num(m.group("note"))
                if n is not None:
                    lv, hv = vel_of(m.groupdict().get("vel") or "")
                    found.append((n + transpose, lv, hv, os.path.join(folder, f)))
        regions = []
        for lv, hv in sorted({(a, b) for _, a, b, _ in found}):
            layer = sorted((n, p) for n, a, b, p in found if (a, b) == (lv, hv))
            for i, (n, p) in enumerate(layer):
                lo = 0 if i == 0 else (layer[i - 1][0] + n) // 2 + 1
                hi = 127 if i == len(layer) - 1 else (n + layer[i + 1][0]) // 2
                regions.append(Region(p, lo, hi, n, lv, hv))
        return cls(name or os.path.basename(folder), regions, release)

    def normalize(self, peak=0.5):
        """One gain for the whole instrument so its loudest recording peaks at `peak`: velocity layers
        and the natural balance across the range are kept, but every instrument starts at the same level."""
        g = peak / max(np.abs(r.x).max() for r in self.regions)
        for r in self.regions:
            r._x = r.x * g
        self._pitched.clear()
        return self

    @property
    def span(self):
        return min(r.center for r in self.regions), max(r.center for r in self.regions)

    def region(self, midi, v127, rr=0):
        c = [r for r in self.regions if r.lokey <= midi <= r.hikey] or \
            [min(self.regions, key=lambda r: abs(r.center - midi))]
        cv = [r for r in c if r.lovel <= v127 <= r.hivel] or [min(c, key=lambda r: min(abs(r.lovel - v127), abs(r.hivel - v127)))]
        return cv[rr % len(cv)]

    def pitched(self, r, midi, need):
        """Region r shifted to midi, at least `need` samples long when possible. Cached per (region, note,
        length bucket): the result depends only on those, never on which notes were rendered before."""
        ratio = 2 ** ((midi - r.center + r.tune / 100.0) / 12.0)  # > 1: play faster (higher)
        x = r.x
        bucket = 0 if need * ratio <= len(x) else int(np.ceil((need * ratio - len(x)) / (4 * SR)))
        k = (id(r), midi, bucket)
        y = self._pitched.get(k)
        if y is not None:
            return y
        if bucket:
            x = sustain(x, len(x) + bucket * 4 * SR, r.loop)
        if abs(ratio - 1) < 1e-6:
            y = x
        else:
            f = Fraction(1 / ratio).limit_denominator(400)
            y = signal.resample_poly(x, f.numerator, f.denominator, axis=0, window=("kaiser", 8.0))
        self._pitched[k] = y
        return y

    def note(self, midi, vel=0.7, dur=1.0, release=None, attack=0.0, rr=0, bright=1.0):
        """One note: sounds for dur seconds then releases (seconds); vel 0..1."""
        midi = int(round(midi))
        dur = max(dur, 0.02)
        v = float(np.clip(vel, 0.02, 1.0))
        r = self.region(midi, int(v * 127), rr)
        rel = release if release is not None else (r.release if r.release is not None else self.release)
        n = int((dur + rel) * SR)
        y = self.pitched(r, midi, n)[:n].copy()
        n = len(y)
        env = np.ones(n)
        na = int(attack * SR)
        if na > 1:
            env[:min(na, n)] = np.sin(0.5 * np.pi * np.linspace(0, 1, na)[:n]) ** 2
        h = int(dur * SR)
        if h < n:
            m = n - h
            env[h:] *= np.cos(0.5 * np.pi * np.linspace(0, 1, m)) ** 2 * np.exp(-3.0 * np.linspace(0, 1, m))
        y *= env[:, None]
        fc = min(SR * 0.45, (1800 + 16000 * v ** 2) * bright)  # velocity timbre: soft = darker
        sos = signal.butter(1, fc, "low", fs=SR, output="sos")
        y = signal.sosfilt(sos, y, axis=0)
        return y * 10 ** (r.gain_db / 20) * (0.18 + 0.82 * v ** 1.7)

def sustain(x, need, loop=None):
    """Extend a recording to `need` samples by repeating a loop segment with 60 ms equal-power crossfades."""
    L = len(x)
    a, b = loop if loop and 0 <= loop[0] < loop[1] <= L else (int(L * 0.45), int(L * 0.9))
    if b - a < SR // 5:
        return np.concatenate([x, np.zeros((need - L, x.shape[1]))]) if need > L else x
    xf = min(int(0.06 * SR), (b - a) // 3)
    seg = x[a:b]
    out = [x[:b]]
    length = b
    fade = np.sin(0.5 * np.pi * np.linspace(0, 1, xf))[:, None]
    while length < need:
        prev = out[-1]
        tail = prev[-xf:] * fade[::-1] + seg[:xf] * fade  # crossfade the loop end into the loop start
        out[-1] = prev[:-xf]
        out.append(np.concatenate([tail, seg[xf:]]))
        length += len(seg) - xf
    return np.concatenate(out)

def place(buf, y, t, pan=0.0, gain=1.0, width=1.0):
    """Add stereo note y into buf at t seconds (pan -1..1, equal power; width 0 = collapse to mono)."""
    i = int(round(t * SR))
    if i >= len(buf) or i + len(y) <= 0:
        return
    if i < 0:
        y, i = y[-i:], 0
    y = y[:len(buf) - i]
    mid = y.mean(1, keepdims=True)
    y = mid + (y - mid) * width
    a = (pan + 1) * np.pi / 4
    buf[i:i + len(y), 0] += y[:, 0] * np.cos(a) * np.sqrt(2) * gain
    buf[i:i + len(y), 1] += y[:, 1] * np.sin(a) * np.sqrt(2) * gain

# --- room and tone ---------------------------------------------------------------------------------

def room_ir(seed, t60=1.8, predelay=0.015, damp=0.45, early=6):
    """Stereo impulse: sparse early reflections, then decorrelated noise in three bands whose decay
    times are t60 * (1.25 low, 1.0 mid, damp high): a wood-and-plaster room, not a metal plate."""
    r = np.random.default_rng(seed)
    n = int(SR * t60 * 1.3)
    t = np.arange(n) / SR
    ir = np.zeros((n, 2))
    for ch in range(2):
        nz = r.standard_normal(n)
        lo = signal.sosfilt(signal.butter(2, 400, "low", fs=SR, output="sos"), nz)
        mi = signal.sosfilt(signal.butter(2, (400, 3500), "band", fs=SR, output="sos"), nz)
        hi = signal.sosfilt(signal.butter(2, 3500, "high", fs=SR, output="sos"), nz)
        dec = lambda T60: np.exp(-6.91 * t / T60)
        ir[:, ch] = lo * dec(t60 * 1.25) + mi * dec(t60) + 0.7 * hi * dec(t60 * damp)
    onset = np.clip(t / 0.02, 0, 1) ** 2  # the diffuse tail builds up over 20 ms
    ir *= onset[:, None]
    for k in range(early):
        d = predelay + r.uniform(0.004, 0.045)
        ir[int(d * SR), k % 2] += r.uniform(0.6, 1.4) * 8 * (1 - d * 10)
    ir = np.concatenate([np.zeros((int(predelay * SR), 2)), ir])
    return ir / np.sqrt((ir ** 2).sum(0, keepdims=True))

def room(x, seed=1, t60=1.8, wet=0.3, predelay=0.015, damp=0.45, fold=False):
    """x + wet * room. fold=True wraps the tail around (for seamless loops); otherwise returns x.shape."""
    ir = room_ir(seed, t60, predelay, damp)
    src = signal.sosfilt(signal.butter(2, 180, "high", fs=SR, output="sos"), x, axis=0)  # keep the low end dry and clear
    w = np.stack([signal.fftconvolve(src[:, c], ir[:, c]) for c in range(2)], 1)
    if fold:
        out = w[:len(x)].copy()
        k = len(x)
        while k < len(w):
            m = min(len(x), len(w) - k)
            out[:m] += w[k:k + m]
            k += m
    else:
        out = w[:len(x)]
    return x + wet * out

def _shelf(f0, gain_db, S=0.8):  # RBJ high shelf
    A = 10 ** (gain_db / 40)
    w = 2 * np.pi * f0 / SR
    al = np.sin(w) / 2 * np.sqrt((A + 1 / A) * (1 / S - 1) + 2)
    c = np.cos(w)
    b = [A * ((A + 1) + (A - 1) * c + 2 * np.sqrt(A) * al), -2 * A * ((A - 1) + (A + 1) * c), A * ((A + 1) + (A - 1) * c - 2 * np.sqrt(A) * al)]
    a = [(A + 1) - (A - 1) * c + 2 * np.sqrt(A) * al, 2 * ((A - 1) - (A + 1) * c), (A + 1) - (A - 1) * c - 2 * np.sqrt(A) * al]
    return signal.tf2sos(np.array(b) / a[0], np.array(a) / a[0])

def warm(x, shelf_hz=3800, shelf_db=-4.5, top_hz=12000, hp_hz=35):
    sos = np.concatenate([signal.butter(2, hp_hz, "high", fs=SR, output="sos"), _shelf(shelf_hz, shelf_db),
                          signal.butter(1, top_hz, "low", fs=SR, output="sos")])
    return signal.sosfilt(sos, x, axis=0)

def highpass(x, hz, order=2):
    return signal.sosfilt(signal.butter(order, hz, "high", fs=SR, output="sos"), x, axis=0)

def lowpass(x, hz, order=2):
    return signal.sosfilt(signal.butter(order, hz, "low", fs=SR, output="sos"), x, axis=0)

def limit_gain(x, ceiling_db=-7.0, window=0.03):
    """Gain curve of a transparent peak limiter: the needed gain is min-filtered over a 30 ms window, then smoothed with a
    Hann of the same width, so the gain never exceeds what any sample needs and never moves abruptly."""
    from scipy.ndimage import minimum_filter1d
    need = np.minimum(1.0, 10 ** (ceiling_db / 20) / np.maximum(np.abs(x).max(1), 1e-12))
    w = int(window * SR) | 1
    h = np.hanning(w + 2)[1:-1]
    g = np.convolve(minimum_filter1d(need, w, mode="nearest"), h / h.sum(), "same")
    return np.minimum(g, need)

# --- measurement -----------------------------------------------------------------------------------

_K = np.concatenate([signal.tf2sos([1.53512485958697, -2.69169618940638, 1.19839281085285], [1.0, -1.69065929318241, 0.73248077421585]),
                     signal.tf2sos([1.0, -2.0, 1.0], [1.0, -1.99004745483398, 0.99007225036621])])  # BS.1770 K-weighting at 48 kHz

def lufs(x):
    """Integrated loudness (LUFS) of (n, ch) audio at 48 kHz: 400 ms blocks, 75 % overlap, -70 / -10 LU gates."""
    x = np.atleast_2d(x.T).T
    y = signal.sosfilt(_K, x, axis=0)
    blk, hop = int(0.4 * SR), int(0.1 * SR)
    if len(y) < blk:
        y = np.concatenate([y, np.zeros((blk - len(y), y.shape[1]))])
    idx = np.arange(0, len(y) - blk + 1, hop)
    cs = np.concatenate([np.zeros((1, y.shape[1])), np.cumsum(y ** 2, 0)])
    z = ((cs[idx + blk] - cs[idx]) / blk).sum(1)
    l = -0.691 + 10 * np.log10(z + 1e-20)
    z = z[l > -70]
    if not len(z):
        return -120.0
    rel = -0.691 + 10 * np.log10(z.mean()) - 10
    z = z[-0.691 + 10 * np.log10(z) > rel]
    return float(-0.691 + 10 * np.log10(z.mean()))

def true_peak_db(x):
    y = signal.resample_poly(np.atleast_2d(x.T).T, 4, 1, axis=0)
    return float(20 * np.log10(np.abs(y).max() + 1e-12))

def centroid(x):
    """Spectral centroid (Hz) of the mono sum, energy-weighted over 8192-point frames."""
    m = np.atleast_2d(x.T).T.mean(1)
    f, _, S = signal.stft(m, SR, nperseg=8192)
    P = np.abs(S) ** 2
    return float((f[:, None] * P).sum() / (P.sum() + 1e-20))

def f0(y, lo=40.0, hi=5000.0):
    """Fundamental of a recording (Hz): harmonic-sum over the log spectrum of 0.05-0.6 s."""
    m = y.mean(1)[int(0.05 * SR):int(0.6 * SR)]
    m = m * np.hanning(len(m))
    X = np.abs(np.fft.rfft(m, 1 << 19))
    fr = np.fft.rfftfreq(1 << 19, 1 / SR)
    cand = np.exp(np.linspace(np.log(lo), np.log(hi), 6000))
    score = sum(np.interp(cand * h, fr, X) / h ** 0.3 for h in range(1, 6))
    c = cand[int(np.argmax(score))]
    k = (fr > c * 0.97) & (fr < c * 1.03)
    return float(fr[k][np.argmax(X[k])])

def verify(inst, limit=None):
    """Tuning report: detected pitch of each region's recording vs the MIDI note it is mapped to."""
    rows = []
    for r in inst.regions[:limit]:
        f = f0(r.x)
        cents = 1200 * np.log2(f / (440 * 2 ** ((r.center - 69) / 12))) + r.tune
        rows.append((os.path.basename(r.path), r.center, f, cents))
    return rows
