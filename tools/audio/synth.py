#!/usr/bin/env python3
"""Procedural audio for Swamp Rabbit Surfers (DESIGN.md "Sound"): numpy synthesis -> Vorbis OGG.

python3 tools/audio/synth.py [--force] [name ...]   # all sounds, or just the named ones
python3 tools/audio/synth.py --remix                # re-apply tools/audio/mix.json targets to manifest.json
Writes game/assets/v2/audio/<name>.ogg, 48 kHz; beds stereo, point sources mono; peaks -3 dBFS; and its entry in
game/assets/v2/audio/manifest.json (measured LUFS / true peak, and gain_db = the mix target in tools/audio/mix.json
minus the measurement, which audio.gd applies). A bed whose manifest entry says "source": "field" (a recording
imported by tools/audio/import_field.py) is skipped unless --force.
Deterministic: every sound seeds its own RNG from crc32(name).
Loops are seamless by construction: noise is shaped in the frequency domain over the whole loop
(circular), filters and reverb are circular FFT products, LFOs have whole cycles per loop and events
wrap modulo the loop length. So the last sample runs straight into the first.
"""
import os, sys, zlib, subprocess, json
import numpy as np

SR = 48000
OUT = os.environ.get("SRS_AUDIO_OUT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../game/assets/v2/audio")
PEAK = 10 ** (-3.6 / 20)  # a little under -3 dBFS: Vorbis overshoots by a few tenths of a dB
T = lambda s: int(round(s * SR))

# --- building blocks -------------------------------------------------------------------------

def freqs(n):
    return np.maximum(np.fft.rfftfreq(n, 1 / SR), 1.0)

def spec(n, r, shape):
    """Circular noise (loops seamlessly) with magnitude shape(f); unit std."""
    f = freqs(n)
    X = (r.standard_normal(len(f)) + 1j * r.standard_normal(len(f))) * shape(f)
    X[0] = 0
    x = np.fft.irfft(X, n)
    return x / (x.std() + 1e-12)

def cfilt(x, shape):
    """Circular zero-phase filter. One-shots are padded with silence first so nothing wraps audibly."""
    return np.fft.irfft(np.fft.rfft(x) * shape(freqs(len(x))), len(x))

def band(lo, hi, o=2):
    return lambda f: 1 / np.sqrt(1 + (lo / f) ** (2 * o)) / np.sqrt(1 + (f / hi) ** (2 * o))

def lp(hi, o=2):
    return lambda f: 1 / np.sqrt(1 + (f / hi) ** (2 * o))

def hp(lo, o=2):
    return lambda f: 1 / np.sqrt(1 + (lo / f) ** (2 * o))

def peaks(*fbw):  # sum of gaussian resonances [(f, bandwidth, gain)]
    return lambda f: sum(g * np.exp(-0.5 * ((f - c) / b) ** 2) for c, b, g in fbw) + 0.01

pink = lambda f: f ** -0.5
brown = lambda f: 1 / f
mul = lambda *s: (lambda f: np.prod([g(f) for g in s], axis=0))

def slow(n, r, hz, lo=0.0, hi=1.0):
    """Periodic random modulation with content below hz, scaled to lo..hi."""
    m = spec(n, r, lambda f: (f <= max(hz, 1.5 * SR / n)).astype(float))
    m = (m - m.min()) / (m.max() - m.min() + 1e-12)
    return lo + (hi - lo) * m

def adsr(n, a, rel):
    e = np.ones(n)
    na, nr = min(T(a), n // 2), min(T(rel), n // 2)
    if na: e[:na] = 0.5 - 0.5 * np.cos(np.pi * np.arange(na) / na)
    if nr: e[n - nr:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(nr) / nr)
    return e

def ring(f, decay, dur=None, a=1.0):
    t = np.arange(T(dur if dur else decay * 7)) / SR
    return a * np.exp(-t / decay) * np.sin(2 * np.pi * f * t)

def glide(dur, pts, harm=((1, 1.0), (2, 0.1)), att=0.012, rel=None, vib=(0, 0)):
    """Tone following frequency breakpoints [(0..1, Hz)], optional vibrato (Hz, depth fraction)."""
    n = max(T(dur), 8)
    x = np.linspace(0, 1, n)
    ts, fs = zip(*pts)
    f = np.interp(x, ts, fs) * (1 + vib[1] * np.sin(2 * np.pi * vib[0] * x * dur))
    ph = 2 * np.pi * np.cumsum(f) / SR
    return sum(a * np.sin(k * ph) for k, a in harm) * adsr(n, att, rel if rel else dur * 0.45)

def seq(parts):  # [(gap before in s, array)] -> one array
    out = np.zeros(sum(T(g) + len(a) for g, a in parts))
    p = 0
    for g, a in parts:
        p += T(g)
        out[p:p + len(a)] += a
        p += len(a)
    return out

def put(buf, ev, t, g=1.0):  # add ev at t seconds, wrapping around the loop
    i = (np.arange(len(ev)) + T(t)) % len(buf)
    buf[i] += ev * g

def pad(x, s=0.3):
    return np.concatenate([x, np.zeros(T(s))])

def grains(n, r, rate, amp=None):
    """Sparse random impulses (Poisson, rate per s; rate/amp may be arrays over time)."""
    rate = np.broadcast_to(rate, (n,))
    x = (r.random(n) < rate / SR) * r.uniform(0.3, 1.0, n)
    return x * (amp if amp is not None else 1.0)

def reverb(x, r, t60=0.8, wet=0.2, tone=6000):
    """Circular convolution with decaying noise: seamless on loops (pad one-shots first)."""
    n = len(x)
    m = min(T(t60), n)
    ir = np.zeros(n)
    ir[:m] = r.standard_normal(m) * np.exp(-6.9 * np.arange(m) / m)
    ir = cfilt(ir, lp(tone))
    ir /= np.sqrt((ir ** 2).sum())
    return x + wet * np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir), n)

def pan(mix, x, p):  # equal-power pan, p in -1..1
    a = (p + 1) * np.pi / 4
    mix[:, 0] += x * np.cos(a)
    mix[:, 1] += x * np.sin(a)

def stereo(n, r, shape, corr=0.5):  # decorrelated noise pair, subtle width
    c = spec(n, r, shape)
    return np.stack([corr * c + (1 - corr) * spec(n, r, shape), corr * c + (1 - corr) * spec(n, r, shape)], 1)


# --- smooth textures (no impulses: every grain has a Hann envelope, so nothing clicks) ----------------

def turb(n, r, hz, depth):
    """Smooth random gain 1 +- depth (content below hz), circular, never negative."""
    m = spec(n, r, lambda f: 1 / np.sqrt(1 + (f / hz) ** 4))
    return np.clip(1 + depth * m, 0.05, None)

def hann(m):
    return 0.5 - 0.5 * np.cos(2 * np.pi * np.arange(m) / m)

def bursts(n, r, rate, lo, hi, amp=(0.5, 1.0)):
    """Envelope of Hann windows lo..hi s long at `rate` per s (scalar or array over time), wrapping; Poisson thinning."""
    rate = np.broadcast_to(np.asarray(rate, dtype=float), (n,))
    rmax = float(rate.max())
    env = np.zeros(n)
    if rmax <= 0:
        return env
    ts = r.integers(0, n, r.poisson(rmax * n / SR))
    ts = ts[r.random(len(ts)) < rate[ts] / rmax]
    lens = np.geomspace(max(T(lo), 8), max(T(hi), 9), 6).astype(int)
    pick = r.integers(0, len(lens), len(ts))
    a = r.uniform(amp[0], amp[1], len(ts))
    for j, m in enumerate(lens):
        sel = pick == j
        if sel.any():
            idx = (ts[sel][:, None] + np.arange(m)[None, :]) % n
            np.add.at(env, idx, hann(m)[None, :] * a[sel][:, None])
    return env

def texture(n, r, shape, rate, lo, hi, amp=(0.5, 1.0)):
    """Band-limited noise gated by smooth bursts: patter, rustle, splash, crunch (no clicks)."""
    return spec(n, r, shape) * bursts(n, r, rate, lo, hi, amp)

def lr(fn):  # two decorrelated renders of a mono generator -> stereo
    return np.stack([fn(), fn()], 1)

# --- beds (stereo loops) -------------------------------------------------------------------------
# Fallbacks for the field-recorded beds (tools/audio/import_field.py; manifest source "field" is never
# overwritten by synth.py) and the synthesized ones. Restraint (Bennett 2026-09-25, "Firewatch"): mostly
# quiet, broad noise without fixed resonances, slow modulation, highs rolled off.

def wind_light(r, n):  # the default bed: a soft breeze in broadleaf trees, leaves shimmering only in gusts
    g = slow(n, r, 0.06, 0.0, 1.0) ** 1.6 * 0.85 + 0.15
    def ch():
        body = spec(n, r, mul(pink, band(70, 500))) * (0.25 + 0.75 * g) * 0.35
        leaves = spec(n, r, mul(pink, band(900, 5000, 1), lp(6500, 2))) * turb(n, r, 9, 0.55) * g ** 2 * 0.8
        return body + leaves
    return lr(ch)

def wind_mountain(r, n):  # Paris Mountain: broader, slower gusts in pines, no whistle
    g = slow(n, r, 0.08, 0.0, 1.0) ** 1.4 * 0.8 + 0.2
    def ch():
        rumble = spec(n, r, mul(brown, band(30, 180))) * (0.4 + 0.6 * g) * 0.25
        body = spec(n, r, mul(pink, band(90, 800))) * g * 0.7
        pines = spec(n, r, mul(pink, band(700, 3500, 1), lp(5000, 2))) * turb(n, r, 5, 0.4) * g ** 2.2 * 0.5
        return rumble + body + pines
    return lr(ch)

def _water(n, r, bright, churn):
    """Rushing water: layered bands, each with its own slow swell and fast turbulence."""
    def ch():
        x = spec(n, r, mul(brown, band(25, 150))) * turb(n, r, 0.4, 0.25) * 0.45
        x += spec(n, r, mul(pink, band(80, 900))) * turb(n, r, 2.5, 0.3) * 0.9
        x += spec(n, r, band(350, 3200, 1)) * turb(n, r, 7, 0.35) * 0.9 * bright
        x += texture(n, r, band(1500, 6500), 380 * churn, 0.004, 0.02) * 0.9 * bright * churn
        x += spec(n, r, mul(band(3000, 9000, 1), lp(7500, 2))) * turb(n, r, 12, 0.3) * 0.2 * bright
        x += texture(n, r, band(250, 1400), 45 * churn, 0.03, 0.12) * 0.6 * churn  # plunge-pool gulps
        return cfilt(x, lp(8000 * bright + 900, 2))
    return lr(ch)

def river_falls_near(r, n):
    return _water(n, r, 1.0, 1.0)

def river_falls_far(r, n):
    return _water(n, r, 0.12, 0.2)

def river_reach(r, n):  # the Reedy along its banks: gentle flow, a few burbles over rocks
    mix = _water(n, r, 0.35, 0.3) * 0.6
    for _ in range(int(n / SR * 6)):
        f0 = r.uniform(300, 900)
        d = r.uniform(0.03, 0.08)
        ev = glide(d, [(0, f0), (1, f0 * r.uniform(1.2, 1.6))], ((1, 1.0),), att=0.006, rel=d * 0.7)
        b = np.zeros(n)
        put(b, ev, r.uniform(0, n / SR), r.uniform(0.05, 0.2))
        pan(mix, b, r.uniform(-0.6, 0.6))
    return mix

def city_hum_day(r, n):  # downtown air: a far, muffled wash under the trees on Main St (no cars, no mains hum)
    g = slow(n, r, 0.05, 0.6, 1.0)
    return lr(lambda: (spec(n, r, mul(brown, band(40, 300))) * 0.6 + spec(n, r, mul(pink, band(200, 900))) * 0.25) * g)

def city_hum_night(r, n):
    g = slow(n, r, 0.04, 0.5, 1.0)
    return lr(lambda: spec(n, r, mul(brown, band(40, 260))) * 0.6 * g)

def cicadas_summer_evening(r, n):  # a few dog-day cicadas, swelling one at a time, long rests between
    mix = np.zeros((n, 2))
    for i in range(3):
        d = r.uniform(0.3, 1.0)
        c0 = r.uniform(4600, 5600)
        carrier = spec(n, r, band(c0 * 0.75, c0 * 1.3, 2))
        track = np.zeros(n)
        t = r.uniform(0, 15) + i * 12
        while t < n / SR:
            dur = r.uniform(7, 11)
            m = T(dur)
            x = np.linspace(0, 1, m)
            am = turb(m, r, 60, 0.5)
            env = np.interp(x, [0, 0.25, 0.75, 1], [0, 1, 0.85, 0]) ** 1.5
            o = r.integers(0, n - m)
            put(track, carrier[o:o + m] * am * env, t)
            t += dur + r.uniform(14, 30)
        pan(mix, track * (1 - 0.6 * d), r.uniform(-0.8, 0.8))
    return np.stack([cfilt(mix[:, i], lp(7500)) for i in range(2)], 1)

def _chirper(n, r, f, pulses, per, bout, rest, width):
    """One insect: chirps of `pulses` noise-broadened tone pulses, in bouts with rests; pitch drifts per chirp."""
    track = np.zeros(n)
    t = r.uniform(0, rest[1])
    while t < n / SR:
        end = t + r.uniform(*bout)
        while t < end:
            k = f * r.uniform(1 - width, 1 + width)
            ch = seq([(0.018, glide(0.014, [(0, k), (1, k * 0.98)], ((1, 1.0),), att=0.003, rel=0.006)) for _ in range(pulses)])
            put(track, ch, t, r.uniform(0.6, 1.0))
            t += per * r.uniform(0.85, 1.2)
        t += r.uniform(*rest)
    return track * turb(n, r, 40, 0.4)

def crickets_night(r, n):  # three field crickets at different distances, singing in bouts (no tree-cricket drone)
    mix = lr(lambda: spec(n, r, mul(pink, band(120, 1500))) * 0.02)  # still night air under them
    for f0 in (r.uniform(3800, 4100), r.uniform(4300, 4600), r.uniform(4800, 5200)):
        d = r.uniform(0.2, 1.0)
        tr = _chirper(n, r, f0, int(r.integers(3, 5)), r.uniform(0.5, 0.9), (3, 8), (6, 16), 0.04)
        pan(mix, cfilt(tr, lp(8000 - 4000 * d)) * (1 - 0.75 * d), r.uniform(-0.9, 0.9))
    mix /= np.abs(mix).max() + 1e-9
    return np.stack([reverb(mix[:, i], r, 0.6, 0.15) for i in range(2)], 1)

def spring_peepers_night(r, n):  # a distant pond: a few peepers near, the rest a soft far chorus in bouts
    mix = lr(lambda: spec(n, r, mul(pink, band(120, 1500))) * 0.02)
    for i in range(6):
        near = i < 2
        d = r.uniform(0.2, 0.4) if near else r.uniform(0.6, 1.0)
        f = 2400 + 180 * i + r.uniform(0, 120)
        track = np.zeros(n)
        t, per = r.uniform(0, 6), r.uniform(1.0, 1.8)
        while t < n / SR:
            end = t + r.uniform(3, 7)
            while t < end:
                k = f * r.uniform(0.95, 1.05)
                put(track, glide(r.uniform(0.1, 0.15), [(0, k * 0.9), (1, k * 1.04)], ((1, 1.0), (2, 0.05)), att=0.012, rel=0.04), t, r.uniform(0.7, 1.0))
                t += per * r.uniform(0.85, 1.25)
            t += r.uniform(8, 18)
        pan(mix, cfilt(track, lp(7000 - 4500 * d)) * (1 - 0.85 * d), r.uniform(-0.9, 0.9))
    mix /= np.abs(mix).max() + 1e-9
    return np.stack([reverb(mix[:, i], r, 1.0, 0.3, 4500) for i in range(2)], 1)

def rain_light(r, n):  # soft patter on leaves: dense smooth grains + hiss + a few drips (no crackle)
    def ch():
        x = spec(n, r, mul(pink, band(700, 7000), lp(6000))) * 0.3
        x += texture(n, r, band(1200, 6000), 900, 0.002, 0.006) * 0.35
        x += texture(n, r, band(400, 1800), 60, 0.01, 0.03) * 0.25
        return x
    mix = lr(ch)
    for _ in range(int(n / SR * 2)):  # heavier drips off leaves
        b = np.zeros(n)
        put(b, ring(r.uniform(700, 1400), 0.01) * adsr(T(0.07), 0.002, 0.03), r.uniform(0, n / SR), r.uniform(0.1, 0.25))
        pan(mix, b, r.uniform(-0.8, 0.8))
    return mix

def leaves_rustle_fall(r, n):  # dry leaves: soft skitters in the gusts (smooth grains, never a crackle)
    g = slow(n, r, 0.08, 0.0, 1.0) ** 1.5
    def ch():
        x = spec(n, r, mul(pink, band(80, 600))) * (0.2 + 0.5 * g) * 0.4
        x += spec(n, r, mul(band(1500, 6000), lp(7000))) * g ** 2 * 0.12
        x += texture(n, r, mul(band(1500, 6000), lp(7000)), 20 + 200 * g, 0.03, 0.09, (0.3, 1.0)) * 0.5
        return x
    return lr(ch)

# --- point loops (mono) ----------------------------------------------------------------------------

# Rider loops (Bennett 2026-09-25: "biking on asphalt or grass sounds unpleasant"): no fixed-rate impulses that
# turn into a buzz when the game raises the pitch with speed, everything low-passed under 5 kHz so pitch 1.4
# stays under 7 kHz (no aliasing, no hiss), slow random texture instead of fast modulation.

def freehub_click_loop(r, n):  # 24 soft pawl ticks/s at pitch 1.0 (about 3 m/s coasting), irregular spacing
    x = np.zeros(n)
    k = 24
    for i in range(k):
        put(x, freehub_click(r, T(0.02)), (i + r.uniform(-0.15, 0.15)) / k, r.uniform(0.5, 1.0))
    return cfilt(x, lp(4500))

def freehub_click(r, n=None):  # a soft pawl tick: one damped partial, a little body
    c = ring(2600 * r.uniform(0.95, 1.05), 0.0012, 0.02) * adsr(T(0.02), 0.0005, 0.01) + ring(800, 0.002, 0.02, 0.5)
    return c[:n] if n else pad(c, 0.03)

def chain_pedal_loop(r, n):  # 1.5 s = two crank turns at 80 rpm: a quiet low whirr that swells with each stroke
    tt = np.arange(n) / SR
    stroke = 0.75 + 0.25 * np.cos(2 * np.pi * 4 / (n / SR) * tt) ** 2
    x = spec(n, r, mul(pink, band(150, 1200), lp(2500))) * stroke * turb(n, r, 3, 0.1)
    for i in range(4):  # the faintest link tick per stroke
        put(x, ring(1800, 0.0015, 0.02) * adsr(T(0.02), 0.0005, 0.01), i * 0.375 + r.uniform(0, 0.03), 0.15)
    return cfilt(x, lp(4000))

def tire_asphalt(r, n):  # smooth low hum of the tyre on tarmac, a faint fine grain on top
    hum = spec(n, r, mul(pink, band(70, 600), lp(900))) * turb(n, r, 1.5, 0.08)
    grit = texture(n, r, mul(band(1200, 4000), lp(4500)), 2500, 0.004, 0.012, (0.3, 1.0)) * 0.04
    air = spec(n, r, mul(band(1500, 4000), lp(4500))) * 0.015  # a faint continuous floor under the grain
    return cfilt(hum + grit + air, lp(4500))

def tire_brick(r, n):  # pavers: the asphalt hum, rougher, with soft irregular joint thumps
    x = tire_asphalt(r, n) * 0.8
    thump = ring(85, 0.02, 0.12) * adsr(T(0.12), 0.004, 0.08) + ring(240, 0.008, 0.12, 0.3) * adsr(T(0.12), 0.004, 0.05)
    t = 0.0
    while t < n / SR:
        put(x, thump, t, r.uniform(0.15, 0.35))
        t += r.uniform(0.08, 0.2)
    return cfilt(x, lp(4000))

def tire_grass(r, n):  # a soft swish of blades against the tyre, swelling and easing
    x = spec(n, r, mul(pink, band(400, 3500), lp(4000))) * turb(n, r, 2.5, 0.35)
    return x + spec(n, r, mul(pink, band(60, 300))) * 0.25

def tire_gravel(r, n):  # light crunch: soft smooth grains over a low roll (also mulch)
    x = spec(n, r, mul(pink, band(60, 400))) * 0.35
    x += texture(n, r, mul(band(500, 3000), lp(3500)), 160 * slow(n, r, 1.5, 0.6, 1.0), 0.012, 0.035, (0.3, 1.0)) * 0.45
    x += spec(n, r, mul(band(1500, 3500), lp(4000))) * 0.03
    return cfilt(x, lp(4500))

def tire_boards(r, n):  # hollow ticks of the deck boards (every other gap heard), over a wooden rumble
    x = spec(n, r, mul(pink, band(80, 500))) * 0.3
    tick = (ring(180, 0.03, 0.2) + ring(520, 0.012, 0.2, 0.35)) * adsr(T(0.2), 0.002, 0.1)
    t = 0.0
    while t < n / SR:
        put(x, tick, t, r.uniform(0.3, 0.7))
        t += r.uniform(0.09, 0.16)
    return cfilt(x, lp(3500))

def _breath(r, n, cycle, inh, exh, lo, hi, g):
    x = np.zeros(n)
    t = 0.0
    while t < n / SR - 1e-6:
        for when, d, band_, a in [(0, inh, band(lo * 1.4, hi * 1.2), 0.6), (inh + 0.08, exh, band(lo, hi), 1.0)]:
            m = T(d)
            e = np.sin(np.pi * np.linspace(0, 1, m)) ** 1.6
            put(x, spec(m, r, mul(band_, peaks((lo * 2, lo, 1.0), (hi * 0.6, hi * 0.3, 0.6)))) * e, t + when, a * g * r.uniform(0.85, 1.0))
        t += cycle
    return x

def breath_normal_loop(r, n):  # 3 breaths of 3.2 s
    return _breath(r, n, 3.2, 1.1, 1.5, 350, 1800, 1.0)

def breath_hard_loop(r, n):  # 4 breaths of 1.3 s, open mouth
    return _breath(r, n, 1.3, 0.45, 0.62, 500, 2800, 1.0)

def jetpack_thrust_loop(r, n):  # a soft whoosh (no crackle, no roar)
    return spec(n, r, mul(brown, band(40, 400))) * turb(n, r, 8, 0.2) * 0.6 + spec(n, r, mul(pink, band(200, 3500), lp(4000))) * turb(n, r, 15, 0.25) * 0.4

def prop_engine_loop(r, n):  # the little plane: a noise-based propeller buzz at 80 Hz blade pass, no pure tones
    tt = np.arange(n) / SR
    f = round(80 * n / SR) / (n / SR)
    blade = 0.55 + 0.45 * np.cos(2 * np.pi * f * tt) ** 2
    x = spec(n, r, mul(pink, band(90, 1400))) * blade * turb(n, r, 30, 0.15)
    return cfilt(x, lp(2200)) + spec(n, r, mul(brown, band(40, 200))) * 0.3

def bus_roll_loop(r, n):  # Greenlink (electric) and the trolley: rubber on asphalt and a soft body rattle, no engine
    x = spec(n, r, mul(pink, band(90, 1100))) * turb(n, r, 3, 0.15)
    return x + texture(n, r, band(300, 1500), 6, 0.02, 0.06, (0.2, 0.5)) * 0.4

def fountain_jets(r, n):
    x = spec(n, r, mul(pink, band(400, 7000), lp(6000))) * turb(n, r, 8, 0.25)
    return x * 0.6 + texture(n, r, band(1000, 6000), 500, 0.003, 0.012) * 0.35


# Voices: glottal harmonics through vowel formants, pitched and shaped per syllable.
VOW = {"a": (850, 1300, 2600), "e": (500, 1900, 2600), "i": (320, 2300, 3000), "o": (520, 900, 2500), "u": (360, 800, 2300)}

def voice(r, dur, fpts, vowel, fs=1.0, att=0.02):
    n = T(dur)
    x = np.linspace(0, 1, n)
    f0 = np.interp(x, *zip(*fpts))
    ph = 2 * np.pi * np.cumsum(f0) / SR
    src = sum(np.sin(k * ph) / k for k in range(1, int(4500 / f0.max()) + 1)) + 0.05 * r.standard_normal(n)
    F = [f * fs for f in VOW[vowel]]
    y = cfilt(pad(src * adsr(n, att, min(0.06, dur * 0.4)), 0.05), peaks((F[0], 80 * fs, 1.0), (F[1], 110 * fs, 0.6), (F[2], 170 * fs, 0.3)))
    return y

def kid_utterance(r):
    fs, v = 1.25, lambda: str(r.choice(list(VOW)))
    k = r.uniform(0.85, 1.15)
    kind = r.integers(4)
    if kind == 0:  # "heyyy!"
        return voice(r, r.uniform(0.4, 0.8), [(0, 300 * k), (0.3, 450 * k), (1, 420 * k)], str(r.choice(["e", "a"])), fs)
    if kind == 1:  # giggle
        return seq([(0.05, voice(r, 0.1, [(0, (430 - 20 * i) * k), (1, (400 - 20 * i) * k)], "a", fs)) for i in range(r.integers(3, 7))])
    if kind == 2:  # "wheee"
        return voice(r, r.uniform(0.6, 1.0), [(0, 380 * k), (0.4, 600 * k), (1, 340 * k)], "i", fs, 0.05)
    return seq([(r.uniform(0.01, 0.05), voice(r, r.uniform(0.1, 0.2), [(0, r.uniform(260, 380) * k), (1, r.uniform(240, 360) * k)], v(), fs)) for _ in range(r.integers(3, 7))])

def _crowd(r, n, talkers, make, busy, lpf, t60, wet):
    x = np.zeros(n)
    for _ in range(talkers):
        g = r.uniform(0.2, 1.0)
        t = r.uniform(0, busy)
        while t < n / SR:
            u = make(r)
            put(x, u, t, g)
            t += len(u) / SR + r.uniform(0.3, 1.0) * busy
    x = cfilt(x, lp(lpf))
    x /= np.abs(x).max() + 1e-9
    return reverb(x, r, t60, wet, 3000)

def playground_kids_distant(r, n):
    x = _crowd(r, n, 12, kid_utterance, 3.0, 2600, 0.9, 0.5)
    for _ in range(int(n / SR / 4)):  # a swing chain squeak now and then
        put(x, glide(0.3, [(0, 900), (1, 1150)], ((1, 1.0),)), r.uniform(0, n / SR), 0.08)
    return x

def adult_phrase(r):
    male = r.random() < 0.5
    f0 = r.uniform(95, 140) if male else r.uniform(175, 235)
    fs = 1.0 if male else 1.15
    m = r.integers(4, 11)
    if r.random() < 0.08:  # a laugh
        return seq([(0.05, voice(r, 0.09, [(0, f0 * 1.5), (1, f0 * 1.3)], "a", fs)) for _ in range(4)])
    return seq([(r.uniform(0.02, 0.06), voice(r, r.uniform(0.1, 0.22), [(0, f0 * (1 - 0.15 * i / m) * r.uniform(0.95, 1.1)), (1, f0 * (1 - 0.15 * i / m))], str(r.choice(list(VOW))), fs)) for i in range(m)])

def market_crowd_distant(r, n):
    x = _crowd(r, n, 26, adult_phrase, 1.5, 2400, 1.1, 0.45)
    for _ in range(int(n / SR / 3)):  # distant clinks: jars, a cash box
        put(x, ring(r.uniform(2200, 3800), 0.05) * 0.05, r.uniform(0, n / SR))
    return x

def splash_pad(r, n):
    w = fountain_jets(r, n)
    w /= np.abs(w).max()
    k = _crowd(r, n, 8, kid_utterance, 2.5, 3200, 0.5, 0.3)
    return w * 0.55 + k * 0.6


# --- one-shots (mono) ------------------------------------------------------------------------------

def bell(prime, dur, a=1.0):
    t = np.arange(T(dur)) / SR
    x = 0
    for ratio, amp, dec in [(0.5, 0.5, 6.0), (1.0, 0.45, 4.0), (1.2, 0.45, 3.2), (1.5, 0.25, 2.2), (2.0, 0.7, 2.6), (2.5, 0.25, 1.4), (3.0, 0.2, 1.1), (4.0, 0.12, 0.7), (5.33, 0.06, 0.4)]:
        for dt in (0, 0.7):  # pairs a hair apart: the slow warble of a real bell
            x = x + amp * 0.5 * np.exp(-t / (dec * dur / 8)) * np.sin(2 * np.pi * (prime * ratio + dt) * t)
    strike = np.zeros_like(t)
    strike[:T(0.012)] = np.random.default_rng(int(prime)).standard_normal(T(0.012)) * np.linspace(1, 0, T(0.012))
    return (x + cfilt(strike, lp(3000)) * 0.4) * a * adsr(len(t), 0.002, 0.5)

def church_bell(r, n):
    return bell(196, 9)

def church_bell_noon(r, n):  # four-bell rounds and a few changes, then twelve strikes of the tenor
    tones = [349.2, 311.1, 277.2, 261.6]
    rows = [[0, 1, 2, 3], [0, 1, 2, 3], [1, 0, 3, 2], [1, 3, 0, 2], [3, 1, 2, 0], [3, 2, 1, 0], [2, 3, 0, 1], [0, 1, 2, 3]]
    x = np.zeros(T(64))
    t = 0.2
    for row in rows:
        for b in row:
            put(x, bell(tones[b], 4, 0.45), t + r.uniform(-0.01, 0.01))
            t += 0.5
        t += 0.5
    t += 1.5
    for _ in range(12):
        put(x, bell(196, 9), t)
        t += 2.6
    return x

def bus_door(r, n):  # Greenlink doors: a soft pneumatic sigh, no clunk
    m = T(1.2)
    ps = cfilt(r.standard_normal(m), mul(band(500, 3500), lp(3000))) * np.exp(-np.arange(m) / T(0.3)) * adsr(m, 0.06, 0.4)
    return pad(ps * 0.5, 0.1)

def mallet(f, dur=0.6, bright=0.25):
    return ring(f, dur / 5, dur) + ring(f * 3.93, dur / 25, dur, bright) + ring(f * 9.2, dur / 80, dur, bright * 0.3)

def ui_click(r, n):
    return cfilt(pad(mallet(1400, 0.12, 0.15), 0.05), lp(6000)) * 0.6

def ui_confirm(r, n):
    return _notes([(0, 784), (0.08, 1175)], 0.6)

def ui_back(r, n):
    return _notes([(0, 988), (0.08, 740)], 0.5) * 0.8

def _notes(notes, dur, voice_=mallet):
    x = np.zeros(T(max(t for t, _ in notes) + dur + 0.1))
    for t, f in notes:
        put(x, voice_(f, dur), t)
    return cfilt(x, lp(7000))

def coin_pickup(r, n):
    b = lambda f, d: ring(f, d / 4, d) + ring(f * 2.0, d / 8, d, 0.3) + ring(f * 3.0, d / 16, d, 0.1)
    return _notes([(0, 988), (0.07, 1319)], 0.5, b)

def _pad(freqs_, dur):
    t = np.arange(T(dur)) / SR
    return sum(np.sin(2 * np.pi * f * t) + 0.2 * np.sin(4 * np.pi * f * t) for f in freqs_) * adsr(len(t), 0.35, dur * 0.7) / len(freqs_)

def quest_complete(r, n):
    x = _notes([(0, 523.3), (0.11, 659.3), (0.22, 784), (0.33, 1046.5)], 1.2)
    y = np.zeros(max(len(x), T(2.6)))
    y[:len(x)] += x
    p = _pad([261.6, 329.6, 392], 2.3)
    y[T(0.2):T(0.2) + len(p)] += p * 0.35
    return y

def park_discovered(r, n):  # soft Fmaj9 chime over a warm pad
    chime = lambda f, d: ring(f, d / 4, d) + ring(f * 2.76, d / 14, d, 0.12) + ring(f * 5.4, d / 30, d, 0.04)
    x = _notes([(0, 349.2), (0.14, 440), (0.28, 523.3), (0.42, 659.3), (0.56, 784)], 2.4, chime)
    y = np.zeros(T(3.6))
    y[:len(x)] += x
    p = _pad([174.6, 261.6, 349.2, 440], 3.2)
    y[T(0.1):T(0.1) + len(p)] += p * 0.3
    return cfilt(y, lp(4500))

def photo_shutter(r, n):
    x = np.zeros(T(0.4))
    clk = lambda: cfilt(pad(r.standard_normal(T(0.008)) * np.linspace(1, 0, T(0.008)), 0.05), band(1800, 7000))
    put(x, clk(), 0.0)
    put(x, ring(150, 0.015, 0.1) * 0.5, 0.01)
    put(x, clk() * 0.7, 0.085)
    return x

def hammock_creak(r, n):
    x = np.zeros(T(2.6))
    for t0, dur, f0, f1 in [(0.05, 0.75, 45, 130), (1.3, 0.6, 60, 110)]:
        m = T(dur)
        rate = np.interp(np.linspace(0, 1, m), [0, 0.5, 1], [f0, f1, f0 * 1.2])
        ph = np.cumsum(rate) / SR
        imp = (np.diff(np.floor(ph), prepend=0) > 0) * r.uniform(0.6, 1.0, m)  # stick-slip pulses
        c = cfilt(pad(imp * np.sin(np.pi * np.linspace(0, 1, m)), 0.1), peaks((380, 60, 1.0), (950, 120, 0.6), (2100, 200, 0.25)))
        put(x, c, t0)
    return x

def _step(r, surf):
    x = np.zeros(T(0.35))
    k = r.uniform(0.9, 1.1)
    nz = lambda d, b: cfilt(pad(r.standard_normal(T(d)) * np.exp(-np.arange(T(d)) / T(d / 4)), 0.05), b)
    if surf == "grass":
        put(x, ring(80 * k, 0.02, 0.1) * 0.3, 0)
        put(x, cfilt(pad(texture(T(0.12), r, band(1500, 6000), 900, 0.002, 0.006) * np.exp(-np.arange(T(0.12)) / T(0.04)), 0.05), lp(7000)) * 1.2, 0.005)
        put(x, nz(0.12, band(1200, 6000)) * 0.4, 0.0)
    elif surf == "asphalt":
        put(x, ring(90 * k, 0.025, 0.12), 0)
        put(x, nz(0.03, band(300, 3000)) * 0.6, 0)
        put(x, nz(0.06, band(1000, 5000)) * 0.35, r.uniform(0.04, 0.07))
    elif surf == "brick":  # b40 pavers (Main St, Falls Park walks): a firmer heel click with a little hollow body, then the toe
        put(x, ring(110 * k, 0.02, 0.1) * 0.8, 0)
        put(x, ring(620 * k, 0.012, 0.08, 0.35), 0)
        put(x, nz(0.025, band(900, 4200)) * 0.75, 0)
        put(x, nz(0.04, band(1800, 6000)) * 0.3, r.uniform(0.05, 0.075))
    elif surf == "boards":
        knock = lambda: ring(160 * k, 0.07, 0.3) + ring(410 * k, 0.04, 0.3, 0.6) + ring(1100 * k, 0.015, 0.3, 0.3)
        put(x, knock(), 0)
        put(x, knock() * 0.45, r.uniform(0.05, 0.07))
        put(x, nz(0.01, hp(2000)) * 0.3, 0)
    else:  # gravel
        for t0, a in [(0, 1.0), (r.uniform(0.05, 0.07), 0.6)]:
            put(x, cfilt(pad(texture(T(0.1), r, band(600, 4500), 1500, 0.002, 0.006) * np.exp(-np.arange(T(0.1)) / T(0.035)), 0.05), lp(6000)) * 1.2 * a, t0)
        put(x, ring(85 * k, 0.02, 0.1) * 0.4, 0)
    return x

def plane_touchdown(r, n):
    x = np.zeros(T(2.0))
    for t0 in (0.0, r.uniform(0.06, 0.1)):  # both mains chirp
        m = T(0.14)
        put(x, cfilt(pad(r.standard_normal(m) * adsr(m, 0.005, 0.1), 0.05), peaks((1650, 90, 1.0), (3300, 150, 0.3))) * 1.5, t0)
    put(x, ring(60, 0.12, 0.7) * 1.2 + cfilt(pad(r.standard_normal(T(0.1)) * np.linspace(1, 0, T(0.1)), 0.6), lp(400))[:T(0.7)], 0.02)
    m = T(1.6)
    put(x, cfilt(r.standard_normal(m), mul(pink, band(60, 900))) * np.exp(-np.arange(m) / T(0.5)) * 0.3, 0.1)
    return x

def bicycle_bell(r, n):  # a friendly "ding-ding": damped, low-passed, no long ring
    b = lambda: sum(ring(2350 * ra, dec, 0.9, a) for ra, a, dec in [(1, 1.0, 0.16), (1.003, 0.5, 0.16), (2.32, 0.3, 0.08), (4.25, 0.08, 0.04)])
    x = np.zeros(T(1.1))
    put(x, b() * adsr(T(0.9), 0.001, 0.3), 0)
    put(x, b() * adsr(T(0.9), 0.001, 0.3) * 0.8, 0.17)
    return cfilt(x, lp(6000))

# --- bird calls (mono one-shots): Audio plays single calls from nearby perched birds (wildlife.gd) -----------
# Upstate species; each file is one phrase with a short outdoor tail. Songs are re-drawn per variant.

def cardinal(r):
    k = r.uniform(0.93, 1.07)
    kind = r.integers(3)
    if kind == 0:  # "cheer cheer cheer"
        return seq([(r.uniform(0.05, 0.1), glide(r.uniform(0.18, 0.26), [(0, 4300 * k), (0.7, 2000 * k), (1, 2250 * k)])) for _ in range(r.integers(3, 6))])
    if kind == 1:  # "birdie birdie"
        return seq([(r.uniform(0.03, 0.06), glide(r.uniform(0.09, 0.13), [(0, 1900 * k), (1, 3900 * k)])) for _ in range(r.integers(4, 8))])
    a = [(0.08, glide(0.25, [(0, 4100 * k), (1, 2100 * k)])) for _ in range(2)]
    return seq(a + [(0.03, glide(0.07, [(0, 3600 * k), (1, 2500 * k)])) for _ in range(r.integers(3, 6))])

def blue_jay(r):  # the soft "queedle" / bell call, not the jeer
    k = r.uniform(0.94, 1.06)
    h = ((1, 1.0), (2, 0.25), (3, 0.08))
    note = lambda: seq([(0, glide(0.09, [(0, 1500 * k), (1, 2300 * k)], h, att=0.01)), (0.01, glide(0.12, [(0, 2300 * k), (0.6, 1700 * k), (1, 1800 * k)], h, att=0.01))])
    return seq([(0.12, note()) for _ in range(r.integers(1, 3))])

def wren(r):
    k = r.uniform(0.93, 1.07)
    ph = lambda: seq([(0.0, glide(0.07, [(0, 3100 * k), (1, 4500 * k)])), (0.015, glide(0.06, [(0, 4500 * k), (1, 2800 * k)])), (0.015, glide(0.08, [(0, 2800 * k), (0.5, 3900 * k), (1, 3500 * k)]))])
    return seq([(0.02, ph()) for _ in range(r.integers(3, 5))])

def robin(r):
    k = r.uniform(0.94, 1.06)
    out = []
    for _ in range(r.integers(2, 4)):
        for j in range(r.integers(2, 4)):
            out.append((0.04 if j else r.uniform(0.25, 0.5), glide(r.uniform(0.1, 0.18), [(0, r.uniform(1900, 3100) * k), (0.5, r.uniform(2200, 3400) * k), (1, r.uniform(1800, 3000) * k)], ((1, 1.0), (2, 0.18)))))
    return seq(out)

def mockingbird(r):  # borrowed phrases, each repeated two or three times
    out = []
    for _ in range(r.integers(2, 4)):
        f = r.uniform(1800, 3800)
        ph = glide(r.uniform(0.12, 0.25), [(0, f), (r.uniform(0.3, 0.7), f * r.uniform(0.7, 1.4)), (1, f * r.uniform(0.8, 1.2))], ((1, 1.0), (2, 0.12)))
        for _ in range(r.integers(2, 4)):
            out.append((r.uniform(0.06, 0.12), ph))
        out.append((0.25, np.zeros(1)))
    return seq(out)

def dove(r):
    k = r.uniform(0.95, 1.05)
    h = ((1, 1.0), (2, 0.06), (3, 0.02))
    s = lambda d, a, b: glide(d, [(0, a * k), (0.4, b * k), (1, b * k * 0.95)], h, att=0.08, rel=0.2)
    return seq([(0.0, s(0.32, 480, 560)), (0.08, s(0.55, 620, 560)), (0.35, s(0.45, 560, 500)), (0.3, s(0.45, 550, 495)), (0.3, s(0.45, 545, 490))])

def chickadee(r):
    k = r.uniform(0.96, 1.04)
    h = ((1, 1.0),)
    return seq([(0, glide(r.uniform(0.3, 0.42), [(0, 3950 * k), (1, 3900 * k)], h, att=0.03)), (0.05, glide(r.uniform(0.35, 0.45), [(0, 3550 * k), (0.5, 3450 * k), (1, 3500 * k)], h, att=0.03))])

def titmouse(r):
    k = r.uniform(0.94, 1.06)
    return seq([(0.1, seq([(0, glide(0.07, [(0, 3400 * k), (1, 3000 * k)])), (0.01, glide(0.11, [(0, 2500 * k), (1, 2200 * k)]))])) for _ in range(r.integers(3, 5))])

BIRDS = ["cardinal", "blue_jay", "mockingbird", "wren", "robin", "chickadee", "titmouse", "dove"]

def bird_call(r, species):
    x = pad(globals()[species](r), 0.9)
    x = cfilt(x, mul(hp(900 if species != "dove" else 250), lp(9000)))
    return reverb(x, r, 0.7, 0.12, 5000)


# --- events: fireworks, ballpark ------------------------------------------------------------------------

def fireworks_burst(r, n=None):
    """Launch whistle rising into a boom, then a soft crackle tail; outdoor echo (reverb)."""
    w = r.uniform(1.1, 1.8)
    f0, f1 = r.uniform(700, 1000), r.uniform(1900, 2800)
    whistle = glide(w, [(0, f0), (1, f1)], ((1, 1.0), (2, 0.08)), att=0.3, rel=0.08, vib=(r.uniform(5, 9), 0.01))
    m = T(w)
    whistle = whistle * 0.25 + cfilt(r.standard_normal(m), band(1500, 5000)) * np.linspace(0.02, 0.06, m)  # plus a breathy hiss
    x = np.zeros(T(w + 6.0))
    put(x, whistle, 0)
    tb = w + r.uniform(0.05, 0.2)
    k = T(1.5)
    boom = ring(r.uniform(40, 55), 0.35, 1.5) * 1.3 + cfilt(r.standard_normal(k) * np.exp(-np.arange(k) / T(0.25)), mul(pink, lp(350))) * 0.9
    put(x, boom, tb)
    k = T(3.0)
    rate = 900 * np.exp(-np.arange(k) / T(0.9))
    crk = cfilt(np.concatenate([grains(k, r, rate), np.zeros(T(0.2))]), band(1500, 7000))[:k]
    put(x, crk / (np.abs(crk).max() + 1e-9) * 0.35 * np.exp(-np.arange(k) / T(1.2)), tb + 0.25)
    return reverb(x, r, 1.8, 0.35, 3000)

def thunder_distant(r, n=None):
    """Distant roll: brown noise under 300 Hz with a few overlapping swells, soft onset (no crack)."""
    d = r.uniform(4.0, 8.0)
    m = T(d)
    x = cfilt(r.standard_normal(m + T(1.0)), mul(brown, band(25, r.uniform(220, 320))))[:m]
    env = np.zeros(m)
    t = np.linspace(0, d, m)
    for _ in range(r.integers(3, 6)):  # rolls
        c, w = r.uniform(0.6, d * 0.7), r.uniform(0.4, 1.4)
        env += r.uniform(0.4, 1.0) * np.exp(-((t - c) / w) ** 2)
    env *= adsr(m, 0.5, d * 0.45)
    return reverb(np.concatenate([x * env, np.zeros(T(1.5))]), r, 2.5, 0.4, 600)

def trolley_bell(r, n=None):  # the trolley's gentle "clang-clang": a warm mid bell, damped, one or two strikes
    f = r.uniform(880, 1050)
    b = lambda: sum(ring(f * ra, dec, 1.4, a) for ra, a, dec in [(1, 1.0, 0.3), (1.004, 0.4, 0.3), (2.0, 0.35, 0.18), (3.0, 0.12, 0.08), (4.2, 0.05, 0.05)]) * adsr(T(1.4), 0.002, 0.6)
    x = np.zeros(T(2.0))
    put(x, b(), 0)
    if r.random() < 0.8:
        put(x, b() * 0.75, r.uniform(0.3, 0.4))
    return cfilt(x, lp(5000))

def _organ(notes, beat):  # ballpark organ: drawbar harmonics, a Leslie-ish wobble
    x = np.zeros(T(beat * (len(notes) + 2)))
    for i, (mid, d) in enumerate(notes):
        m = T(beat * d)
        t = np.arange(m) / SR
        f = 440 * 2 ** ((mid - 69) / 12)
        tone = sum(a * np.sin(2 * np.pi * f * h * t) for h, a in [(0.5, 0.4), (1, 1.0), (2, 0.6), (3, 0.4), (4, 0.25), (6, 0.12), (8, 0.08)])
        put(x, tone * (1 + 0.15 * np.sin(2 * np.pi * 6.5 * t)) * adsr(m, 0.01, 0.05), sum(q[1] for q in notes[:i]) * beat)
    return x

def crowd_stadium(r, n):
    mix = np.zeros((n, 2))
    for ch in range(2):  # murmur: many distant talkers, two independent crowds for width
        mix[:, ch] += cfilt(_crowd(r, n, 40, adult_phrase, 0.8, 1600, 1.6, 0.6), lp(1800)) * 0.5
    t = r.uniform(3, 8)
    while t < n / SR - 1:  # cheers: a swell of many "ay"s over a roar
        d = r.uniform(2.0, 3.5)
        m = T(d)
        env = np.exp(-((np.linspace(-1.2, 2.5, m)) ** 2))
        cheer = cfilt(r.standard_normal(m), mul(band(250, 3000), peaks((700, 200, 1.0), (1200, 300, 0.7), (2400, 400, 0.4)))) * env
        for _ in range(12):
            f0 = r.uniform(110, 300)
            v = voice(r, d * 0.6, [(0, f0), (0.3, f0 * 1.25), (1, f0 * 0.9)], "a", 1.0 if f0 < 170 else 1.15, 0.08)
            cheer[:min(m, len(v))] += v[:m] * 0.15 * r.uniform(0.3, 1)
        b = cfilt(np.concatenate([cheer, np.zeros(T(0.5))]), lp(2500))
        for ch in range(2):
            put(mix[:, ch], b * r.uniform(0.7, 1.0) * r.uniform(1.0, 2.0), t + r.uniform(0, 0.05))
        t += r.uniform(8, 16)
    riff = _organ([(67, 0.5), (72, 0.5), (76, 0.5), (79, 1.0), (76, 0.5), (79, 2.0)], 60 / 132)  # the "charge" arpeggio
    for t0 in (r.uniform(10, 18), r.uniform(38, 46)):
        wet = reverb(np.concatenate([riff, np.zeros(T(2.0))]), r, 2.5, 0.8, 3500) * 0.12
        b = np.zeros(n)
        put(b, wet, t0)
        pan(mix, b, 0.2)
    return mix

# --- registry: name -> (generator, seconds or None for one-shots, channels, loop) ---------------------

SOUNDS = {}
for nm, s in [("wind_light", 50), ("wind_mountain", 50), ("river_reach", 45), ("river_falls_near", 45), ("river_falls_far", 45),
              ("city_hum_day", 45), ("city_hum_night", 45), ("cicadas_summer_evening", 60), ("crickets_night", 50),
              ("spring_peepers_night", 45), ("rain_light", 40), ("leaves_rustle_fall", 42), ("crowd_stadium", 60)]:
    SOUNDS[nm] = (globals()[nm], s, 2, True)
for nm, s in [("freehub_click_loop", 1.0), ("chain_pedal_loop", 1.5), ("tire_asphalt", 4.0), ("tire_brick", 4.0), ("tire_grass", 4.0),
              ("tire_gravel", 4.0), ("tire_boards", 4.0), ("breath_normal_loop", 9.6), ("breath_hard_loop", 5.2), ("jetpack_thrust_loop", 3.0),
              ("prop_engine_loop", 2.0), ("bus_roll_loop", 4.0), ("fountain_jets", 8.0), ("splash_pad", 30.0),
              ("playground_kids_distant", 32.0), ("market_crowd_distant", 36.0)]:
    SOUNDS[nm] = (globals()[nm], s, 1, True)
for nm in ["freehub_click", "bus_door", "church_bell", "church_bell_noon", "ui_click", "ui_confirm", "ui_back", "coin_pickup",
           "quest_complete", "park_discovered", "photo_shutter", "hammock_creak", "plane_touchdown", "bicycle_bell"]:
    SOUNDS[nm] = (globals()[nm], None, 1, False)
for i in range(1, 4):
    SOUNDS["fireworks_burst_%d" % i] = (lambda r, n: fireworks_burst(r), None, 1, False)
    SOUNDS["thunder_distant_%d" % i] = (lambda r, n: thunder_distant(r), None, 1, False)
    for sp in BIRDS:
        SOUNDS["bird_%s_%d" % (sp, i)] = ((lambda s: lambda r, n: bird_call(r, s))(sp), None, 1, False)
for i in range(1, 3):
    SOUNDS["trolley_bell_%d" % i] = (lambda r, n: trolley_bell(r), None, 1, False)
for surf in ["grass", "asphalt", "boards", "gravel", "brick"]:
    for i in range(1, 5):
        SOUNDS["step_%s_%d" % (surf, i)] = ((lambda s: lambda r, n: _step(r, s))(surf), None, 1, False)
# Retired 2026-09-25 (Bennett: "too much construction noise", "trucks are NOT pleasant", "a strange ringing"):
# deleted from game/assets/v2/audio by render_all / --prune.
RETIRED = ["horn_1", "horn_2", "bus_engine_loop", "birds_dawn", "birds_day", "tire_mulch"]

MAN = os.path.join(OUT, "manifest.json")
MIX = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "mix.json")))

def target(name):
    """(kind, dB): kind "lufs" (beds, loops, people: loudness as heard at full gain / at 5 m) or "peak" (one-shots: peak as heard)."""
    for kind, tab in (("lufs", MIX["beds"]), ("lufs", MIX["loops"]), ("lufs", MIX.get("people", {})), ("peak", MIX["events"])):
        if name in tab:
            return kind, tab[name]
        for k, v in tab.items():
            if k.endswith("_") and name.startswith(k):
                return kind, v
    raise KeyError("no mix target for %s in tools/audio/mix.json" % name)

def measure_entry(x, name, source, **extra):
    """Manifest entry for 48 kHz audio x (n, ch) as written: loudness as heard (mono counts in both speakers)."""
    import sampler, measure
    st = np.stack([x[:, 0], x[:, 0]], 1) if x.shape[1] == 1 else x
    lu, tp = sampler.lufs(st), sampler.true_peak_db(st)
    kind, want = target(name)
    gain = want - (lu if kind == "lufs" else tp)
    gain = min(gain, -6.0 - tp)  # nothing ever peaks above -6 dBFS at its mix gain
    e = {"source": source, "ch": int(x.shape[1]), "secs": round(len(x) / SR, 3), "lufs": round(lu, 2), "tp": round(tp, 2),
         "gain_db": round(gain, 2), "target": {kind: want}, "tonal_db": round(measure.tonal(x)[0], 1), "crackle": round(measure.crackle(x), 1)}
    e.update(extra)
    return e

def load_manifest():
    return json.load(open(MAN)) if os.path.exists(MAN) else {}

def save_manifest(m):
    json.dump(dict(sorted(m.items())), open(MAN, "w"), indent=1)
    open(MAN, "a").write("\n")

def write_ogg(x, path, ch):
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", path], input=x.astype("<f4").tobytes(), check=True)

def decode(path, ch):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").reshape(-1, ch).astype(np.float64)

def render(name, man=None):
    fn, secs, ch, loop = SOUNDS[name]
    r = np.random.default_rng(zlib.crc32(name.encode()))
    n = T(secs) if secs else 0
    x = np.asarray(fn(r, n), dtype=np.float64)
    if loop:
        assert len(x) == n, name
    else:  # one-shot: trim trailing silence, 5 ms fade out
        nz = np.nonzero(np.abs(x) > np.abs(x).max() * 1e-3)[0]
        x = x[:nz[-1] + T(0.02)]
        x[-T(0.005):] *= np.linspace(1, 0, T(0.005))
    x = x - (x.mean(0) if loop else 0)
    x = x * (PEAK / (np.abs(x).max() + 1e-12))
    if ch == 2 and x.ndim == 1:
        x = np.stack([x, x], 1)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".ogg")
    write_ogg(x, path, ch)
    y = decode(path, ch)
    if np.abs(y).max() > 10 ** (-3.05 / 20):  # Vorbis overshoot on a sharp transient: back off and re-encode
        x = x * 10 ** (-3.3 / 20) / np.abs(y).max()
        write_ogg(x, path, ch)
        y = decode(path, ch)
    if man is not None:
        man[name] = measure_entry(y, name, "synth")
    return path

def remix(man):
    """Re-apply tools/audio/mix.json to every manifest entry (after editing a target) without re-rendering."""
    for nm, e in man.items():
        try:
            kind, want = target(nm)
        except KeyError:
            continue
        g = want - (e["lufs"] if kind == "lufs" else e["tp"])
        e["gain_db"] = round(min(g, -6.0 - e["tp"]), 2)
        e["target"] = {kind: want}

if __name__ == "__main__":
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("game/assets/v2/audio + manifest.json")  # b36: real data build only with --write (docs/TESTING.md)
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    force = "--force" in sys.argv
    man = load_manifest()
    if "--remix" in sys.argv:  # python3 tools/audio/synth.py --remix
        remix(man)
        save_manifest(man)
        print("remixed %d entries from tools/audio/mix.json" % len(man))
        sys.exit(0)
    for nm in args or SOUNDS:
        if man.get(nm, {}).get("source") == "field" and not force:
            print("keep", nm, "(field recording: %s)" % man[nm].get("from", "?"))
            continue
        render(nm, man)
        print("wrote", nm, "%.1f LUFS, gain %.1f dB" % (man[nm]["lufs"], man[nm]["gain_db"]))
    for nm in RETIRED:
        for p in (os.path.join(OUT, nm + ".ogg"), os.path.join(OUT, nm + ".ogg.import")):
            if os.path.exists(p):
                os.remove(p)
                print("removed", os.path.basename(p))
        man.pop(nm, None)
    save_manifest(man)
