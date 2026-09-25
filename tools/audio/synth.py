#!/usr/bin/env python3
"""Procedural audio for Swamp Rabbit Surfers (DESIGN.md "Sound"): numpy synthesis -> Vorbis OGG.

python3 tools/audio/synth.py [name ...]   # all sounds, or just the named ones
Writes game/assets/v2/audio/<name>.ogg, 48 kHz; beds stereo, point sources mono; peaks -3 dBFS.
Deterministic: every sound seeds its own RNG from crc32(name).
Loops are seamless by construction: noise is shaped in the frequency domain over the whole loop
(circular), filters and reverb are circular FFT products, LFOs have whole cycles per loop and events
wrap modulo the loop length. So the last sample runs straight into the first.
"""
import os, sys, zlib, subprocess
import numpy as np

SR = 48000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../game/assets/v2/audio")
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

# --- beds (stereo loops) -------------------------------------------------------------------------

def wind_light(r, n):
    g = np.stack([slow(n, r, 0.12, 0.3, 1.0) for _ in range(2)], 1) * 0.6 + slow(n, r, 0.08, 0.2, 1.0)[:, None] * 0.4
    body = stereo(n, r, mul(pink, band(50, 450)), 0.6)
    air = stereo(n, r, mul(pink, band(300, 1400, 1)), 0.4)
    return body * g + air * g ** 2 * 0.45

def wind_mountain(r, n):
    g = np.stack([slow(n, r, 0.2, 0.15, 1.0) for _ in range(2)], 1) * 0.5 + slow(n, r, 0.1, 0.1, 1.0)[:, None] * 0.5
    rumble = stereo(n, r, mul(brown, band(20, 160)), 0.8)
    body = stereo(n, r, mul(pink, band(80, 700)), 0.5)
    pines = stereo(n, r, mul(pink, band(1800, 7000)), 0.3)  # needles hiss in the gusts
    return rumble * (0.4 + 0.6 * g) * 0.3 + body * g + pines * g ** 2.5 * 0.4

def river_reach(r, n):
    mix = stereo(n, r, mul(pink, band(150, 3500)), 0.4) * np.stack([slow(n, r, 5, 0.6, 1.0) for _ in range(2)], 1) * 0.5
    mix += stereo(n, r, mul(brown, band(60, 300)), 0.7) * 0.5
    for _ in range(int(n / SR * 28)):  # bubbles: short upward chirps (resonance of collapsing air pockets)
        f0 = r.uniform(380, 1500)
        d = r.uniform(0.015, 0.06)
        ev = glide(d, [(0, f0), (1, f0 * r.uniform(1.3, 1.9))], ((1, 1.0),), att=0.002, rel=d * 0.8)
        b = np.zeros(n)
        put(b, ev, r.uniform(0, n / SR), r.uniform(0.2, 1.0) * 0.5)
        pan(mix, b, r.uniform(-0.7, 0.7))
    return np.stack([cfilt(mix[:, i], lp(6500)) for i in range(2)], 1)

def river_falls_near(r, n):
    roar = stereo(n, r, mul(pink, band(60, 9000, 1)), 0.4) * np.stack([slow(n, r, 0.5, 0.85, 1.0) for _ in range(2)], 1)
    spl = np.stack([cfilt(grains(n, r, 2500), band(900, 6000)) for _ in range(2)], 1)
    return roar + spl / (spl.std() + 1e-9) * 0.35

def river_falls_far(r, n):
    return stereo(n, r, mul(pink, band(35, 900)), 0.6) * np.stack([slow(n, r, 0.3, 0.8, 1.0) for _ in range(2)], 1)

def _city(r, n, cars_every, rumble, hum):
    mix = stereo(n, r, mul(brown, band(30, 220)), 0.7) * rumble
    mix += stereo(n, r, mul(pink, band(200, 900)), 0.5) * rumble * 0.25
    t = r.uniform(0, cars_every)
    while t < n / SR:  # distant cars passing: a swell of tire roar sweeping across
        w = r.uniform(2.0, 4.5)
        m = T(w * 2)
        x = np.linspace(-2, 2, m)
        car = spec(m, r, mul(pink, band(150, r.uniform(1400, 2600)))) * np.exp(-x ** 2 * 1.5)
        side = r.choice([-1, 1])
        for i, ch in enumerate([np.cos, np.sin]):
            b = np.zeros(n)
            put(b, car * ch((side * np.linspace(-0.8, 0.8, m) + 1) * np.pi / 4), t, r.uniform(0.2, 0.6))
            mix[:, i] += b
        t += r.uniform(0.5, 1.5) * cars_every
    tt = np.arange(n) / SR
    for f, a in [(60, 1.0), (120, 0.6), (180, 0.25)]:  # ponytail: US mains hum, whole cycles per loop
        mix += (hum * a * np.sin(2 * np.pi * f * tt))[:, None]
    return mix

def city_hum_day(r, n):
    return _city(r, n, 3.5, 1.0, 0.02)

def city_hum_night(r, n):
    return _city(r, n, 12.0, 0.6, 0.05)

# Birds: a few Upstate species, each song re-drawn with jittered pitch and timing every time.
def cardinal(r):
    k = r.uniform(0.93, 1.07)
    kind = r.integers(3)
    if kind == 0:
        return seq([(r.uniform(0.05, 0.1), glide(r.uniform(0.18, 0.26), [(0, 4300 * k), (0.7, 2000 * k), (1, 2250 * k)])) for _ in range(r.integers(4, 8))])
    if kind == 1:
        return seq([(r.uniform(0.03, 0.06), glide(r.uniform(0.09, 0.13), [(0, 1900 * k), (1, 3900 * k)])) for _ in range(r.integers(6, 11))])
    a = [(0.08, glide(0.25, [(0, 4100 * k), (1, 2100 * k)])) for _ in range(2)]
    return seq(a + [(0.03, glide(0.07, [(0, 3600 * k), (1, 2500 * k)])) for _ in range(r.integers(4, 8))])

def wren(r):
    k = r.uniform(0.93, 1.07)
    ph = lambda: seq([(0.0, glide(0.07, [(0, 3100 * k), (1, 4500 * k)])), (0.015, glide(0.06, [(0, 4500 * k), (1, 2800 * k)])), (0.015, glide(0.08, [(0, 2800 * k), (0.5, 3900 * k), (1, 3500 * k)]))])
    return seq([(0.02, ph()) for _ in range(r.integers(3, 6))])

def robin(r):
    k = r.uniform(0.94, 1.06)
    out = []
    for _ in range(r.integers(3, 7)):
        for j in range(r.integers(2, 5)):
            out.append((0.04 if j else r.uniform(0.25, 0.5), glide(r.uniform(0.1, 0.18), [(0, r.uniform(1900, 3100) * k), (0.5, r.uniform(2200, 3400) * k), (1, r.uniform(1800, 3000) * k)], ((1, 1.0), (2, 0.18)))))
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
    return seq([(0.1, seq([(0, glide(0.07, [(0, 3400 * k), (1, 3000 * k)])), (0.01, glide(0.11, [(0, 2500 * k), (1, 2200 * k)]))])) for _ in range(r.integers(4, 7))])

def _birds(r, n, cast, chorus):
    mix = np.zeros((n, 2))
    for song, period, count in cast:
        for _ in range(count):
            d = r.uniform(0.1, 1.0)
            track = np.zeros(n)
            t = r.uniform(0, period)
            while t < n / SR:
                put(track, pad(song(r), 0.05), t, r.uniform(0.7, 1.0))
                t += period * r.uniform(0.6, 1.5)
            pan(mix, cfilt(track, lp(11000 - 7000 * d)) * (1.0 - 0.75 * d), r.uniform(-0.85, 0.85))
    far = np.zeros(n)
    for _ in range(int(n / SR * chorus)):  # the distant chorus under the soloists
        f = r.uniform(2500, 6000)
        put(far, glide(r.uniform(0.03, 0.09), [(0, f), (1, f * r.uniform(0.7, 1.3))], ((1, 1.0),)), r.uniform(0, n / SR), r.uniform(0.3, 1.0))
    far = cfilt(far, lp(4500))
    far /= far.std() + 1e-9
    fs = np.stack([far, np.roll(far, T(0.37))], 1) * 0.04
    mix = mix / (np.abs(mix).max() + 1e-9) + fs
    return np.stack([reverb(mix[:, i], r, 0.9, 0.18, 5000) for i in range(2)], 1)

def birds_dawn(r, n):
    return _birds(r, n, [(cardinal, 7, 3), (wren, 9, 2), (robin, 5, 3), (dove, 18, 1), (chickadee, 9, 2), (titmouse, 10, 1)], 14)

def birds_day(r, n):
    return _birds(r, n, [(cardinal, 14, 1), (wren, 16, 1), (robin, 18, 1), (dove, 30, 1), (chickadee, 15, 1), (titmouse, 17, 1)], 4)

def cicadas_summer_evening(r, n):
    carrier = spec(n, r, mul(band(3800, 7200, 3), peaks((5200, 600, 1.0))))
    mix = np.zeros((n, 2))
    for _ in range(6):  # dog-day cicadas: swell, sustain, fade with a slowing pulse
        d = r.uniform(0.2, 1.0)
        track = np.zeros(n)
        t = r.uniform(0, 20)
        while t < n / SR:
            dur = r.uniform(8, 14)
            m = T(dur)
            x = np.linspace(0, 1, m)
            rate = r.uniform(190, 240) * np.interp(x, [0, 0.8, 1], [1, 1, 0.7])
            am = (0.5 + 0.5 * np.cos(2 * np.pi * np.cumsum(rate) / SR)) ** 3
            env = np.interp(x, [0, 0.2, 0.8, 1], [0, 1, 0.9, 0]) ** 1.5
            o = r.integers(0, n - m)
            put(track, carrier[o:o + m] * am * env, t)
            t += dur + r.uniform(4, 14)
        pan(mix, track * (1 - 0.7 * d), r.uniform(-0.8, 0.8))
    tt = np.arange(n) / SR
    fr = round(170 * n / SR) / (n / SR)
    chorus = stereo(n, r, band(4000, 6500, 3), 0.3) * (0.75 + 0.25 * np.cos(2 * np.pi * fr * tt))[:, None]
    mix += chorus * slow(n, r, 0.05, 0.25, 0.5)[:, None]
    return np.stack([cfilt(mix[:, i], lp(8500)) for i in range(2)], 1)

def crickets_night(r, n):
    mix = np.zeros((n, 2))
    for _ in range(9):  # field crickets: 3-4 pulses per chirp
        d = r.uniform(0.1, 1.0)
        f = r.uniform(4200, 4900)
        chirp = seq([(0.016, ring(f, 0.004, 0.014) * adsr(T(0.014), 0.002, 0.004)) for _ in range(r.integers(3, 5))])
        track = np.zeros(n)
        t, per = r.uniform(0, 1), r.uniform(0.35, 0.75)
        while t < n / SR:
            put(track, chirp, t, r.uniform(0.8, 1.0))
            t += per * r.uniform(0.9, 1.1)
        pan(mix, cfilt(track, lp(9000 - 4000 * d)) * (1 - 0.8 * d), r.uniform(-0.9, 0.9))
    tree = np.zeros(n)  # snowy tree crickets: soft, loosely synchronized 2.7 kHz chirps
    t = 0.0
    while t < n / SR:
        for _ in range(4):
            put(tree, glide(0.14, [(0, 2700), (1, 2650)], ((1, 1.0),), att=0.03, rel=0.05), t + r.uniform(-0.03, 0.03), r.uniform(0.1, 0.25))
        t += 0.47
    pan(mix, tree, 0.3)
    pan(mix, np.roll(tree, T(0.11)), -0.4)
    mix /= np.abs(mix).max() + 1e-9
    return np.stack([reverb(mix[:, i], r, 0.6, 0.15) for i in range(2)], 1)

def spring_peepers_night(r, n):
    mix = np.zeros((n, 2))
    for i in range(34):
        near = i < 5
        d = r.uniform(0.05, 0.3) if near else r.uniform(0.5, 1.0)
        f = r.uniform(2700, 3150)
        track = np.zeros(n)
        t, per = r.uniform(0, 1.2), r.uniform(0.8, 1.4)
        while t < n / SR:
            put(track, glide(r.uniform(0.1, 0.15), [(0, f * 0.9), (1, f * 1.04)], ((1, 1.0), (2, 0.05)), att=0.01, rel=0.04), t, r.uniform(0.8, 1.0))
            t += per * r.uniform(0.85, 1.2)
        pan(mix, cfilt(track, lp(8000 - 5000 * d)) * (1 - 0.85 * d), r.uniform(-0.9, 0.9))
    mix /= np.abs(mix).max() + 1e-9
    return np.stack([reverb(mix[:, i], r, 1.0, 0.3, 4500) for i in range(2)], 1)

def rain_light(r, n):
    mix = stereo(n, r, mul(pink, band(900, 9000)), 0.3) * 0.25
    drops = np.stack([cfilt(grains(n, r, 350), band(2000, 8000)) for _ in range(2)], 1)
    mix += drops / (drops.std() + 1e-9) * 0.2
    for _ in range(int(n / SR * 4)):  # heavier drips off leaves
        b = np.zeros(n)
        put(b, ring(r.uniform(700, 1600), 0.012), r.uniform(0, n / SR), r.uniform(0.2, 0.5))
        pan(mix, b, r.uniform(-0.8, 0.8))
    return mix

def leaves_rustle_fall(r, n):
    g = slow(n, r, 0.1, 0.05, 1.0)
    mix = stereo(n, r, mul(pink, band(60, 500)), 0.6) * (0.3 + 0.4 * g)[:, None] * 0.6
    flutter = np.stack([slow(n, r, 9, 0.3, 1.0) for _ in range(2)], 1)
    mix += stereo(n, r, band(900, 5000), 0.3) * (g ** 1.5)[:, None] * flutter * 0.35
    crk = np.stack([cfilt(grains(n, r, 50 + 900 * g ** 2), band(1500, 7000)) for _ in range(2)], 1)  # dry leaf crackle
    mix += crk / (crk.std() + 1e-9) * 0.18
    return mix

# --- point loops (mono) ----------------------------------------------------------------------------

def freehub_click_loop(r, n):  # 40 clicks/s at pitch 1.0 (about 3 m/s); the game scales pitch by speed
    x = np.zeros(n)
    click = freehub_click(r, T(0.02))
    for i in range(40):
        put(x, click, i / 40 + r.uniform(-0.002, 0.002), r.uniform(0.75, 1.0))
    return x

def freehub_click(r, n=None):
    c = ring(3300, 0.0015, 0.02) + ring(5900, 0.001, 0.02, 0.6) + ring(8200, 0.0007, 0.02, 0.3)
    return c[:n] if n else pad(c, 0.03)

def chain_pedal_loop(r, n):  # 1.5 s = two crank turns at 80 rpm; 44t chainring -> 58.67 Hz mesh
    tt = np.arange(n) / SR
    mesh = 0.6 + 0.4 * np.cos(2 * np.pi * 88 / (n / SR) * tt) ** 2
    stroke = 0.7 + 0.3 * np.cos(2 * np.pi * 4 / (n / SR) * tt) ** 2
    x = spec(n, r, band(900, 4500)) * mesh * stroke * 0.5
    x += spec(n, r, mul(pink, band(120, 600))) * stroke * 0.3
    for i in range(4):  # a light chain tick per power stroke
        put(x, ring(2600, 0.002, 0.02), i * 0.375 + r.uniform(0, 0.02), 0.6)
    return x

def _tire(r, n, lo, hi):
    return spec(n, r, mul(pink, band(lo, hi))) * slow(n, r, 25, 0.8, 1.0)

def tire_asphalt(r, n):
    return _tire(r, n, 120, 2200) + spec(n, r, band(3000, 7000)) * 0.08

def tire_brick(r, n):
    x = _tire(r, n, 120, 1800) * 0.6
    bump = ring(95, 0.018, 0.1) + ring(310, 0.008, 0.1, 0.5) + cfilt(pad(np.random.default_rng(1).standard_normal(T(0.004)), 0.1), band(400, 3000))[:T(0.1)] * 0.3
    for i in range(int(n / SR * 30)):  # paver joints
        put(x, bump, i / 30 + r.uniform(-0.004, 0.004), r.uniform(0.5, 1.0) * 1.2)
    return x

def tire_mulch(r, n):
    x = spec(n, r, mul(pink, band(60, 400))) * 0.6
    crunch = cfilt(grains(n, r, 900 * slow(n, r, 6, 0.4, 1.0)), band(450, 3200))
    return x + crunch / (crunch.std() + 1e-9) * 0.5

def tire_boards(r, n):
    x = spec(n, r, mul(pink, band(80, 700))) * 0.4
    knock = ring(145, 0.05, 0.25) + ring(420, 0.025, 0.25, 0.6) + ring(1800, 0.004, 0.25, 0.3)
    for i in range(int(n / SR * 16)):  # deck board gaps, hollow under the wheel
        put(x, knock, i / 16 + r.uniform(-0.005, 0.005), r.uniform(0.6, 1.0) * 0.8)
    return x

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

def jetpack_thrust_loop(r, n):
    tt = np.arange(n) / SR
    fl = 0.85 + 0.15 * np.cos(2 * np.pi * round(17 * n / SR) / (n / SR) * tt)
    x = spec(n, r, mul(brown, band(30, 400))) * 0.8 + spec(n, r, mul(pink, band(150, 4500))) * 0.5 * fl
    crk = cfilt(grains(n, r, 60), band(1000, 6000))
    return x + crk / (crk.std() + 1e-9) * 0.1

def _engine(r, n, fire, jitter, tone, clatter):
    """Pulse per firing (whole number per loop), unequal cylinders, through a body tone."""
    cyc = round(fire * n / SR)
    x = np.zeros(n)
    for i in range(cyc):
        put(x, np.exp(-np.arange(T(0.004)) / T(0.001)), i * (n / SR) / cyc, r.uniform(1 - jitter, 1))
    x = cfilt(x, mul(band(fire * 0.7, tone), peaks((fire, fire * 0.3, 1.0), (fire * 2, fire * 0.4, 0.5))))
    x /= x.std() + 1e-9
    noise = spec(n, r, mul(pink, band(200, 2000)))
    return x + noise * 0.25 + cfilt(grains(n, r, fire), band(700, 2500)) * clatter

def prop_engine_loop(r, n):  # 2400 rpm 4-cylinder: 80 Hz firing = 2-blade pass; game pitches by throttle
    tt = np.arange(n) / SR
    blade = sum(a * np.sin(2 * np.pi * 80 * k * tt) for k, a in [(1, 1.0), (2, 0.5), (3, 0.25), (4, 0.12), (5, 0.06)])
    return _engine(r, n, 80, 0.25, 1200, 0.0) + blade * 0.5

def bus_engine_loop(r, n):  # diesel six at 800 rpm: 40 Hz firing, some clatter, a faint turbo
    tt = np.arange(n) / SR
    turbo = 0.02 * np.sin(2 * np.pi * 1800 * tt + 3 * np.sin(2 * np.pi * (1 / (n / SR)) * tt))
    return _engine(r, n, 40, 0.3, 500, 6.0) + turbo * 10

def fountain_jets(r, n):
    x = spec(n, r, mul(pink, band(500, 9000))) * slow(n, r, 12, 0.7, 1.0)
    spl = cfilt(grains(n, r, 1800), band(1200, 7000))
    return x * 0.6 + spl / (spl.std() + 1e-9) * 0.4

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

def bus_door(r, n):
    m = T(1.6)
    ps = cfilt(r.standard_normal(m), band(1500, 8000)) * np.exp(-np.arange(m) / T(0.35)) * adsr(m, 0.02, 0.1)
    thunk = lambda: ring(85, 0.04, 0.4) + ring(230, 0.02, 0.4, 0.5)
    x = np.zeros(m)
    x += ps * 0.5
    put(x, thunk(), 0.35)
    put(x, thunk() * 0.6, 0.62)
    return x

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
        put(x, cfilt(pad(grains(T(0.12), r, 2500) * np.exp(-np.arange(T(0.12)) / T(0.04)), 0.05), band(1500, 6500)) * 3, 0.005)
        put(x, nz(0.12, band(1200, 6000)) * 0.4, 0.0)
    elif surf == "asphalt":
        put(x, ring(90 * k, 0.025, 0.12), 0)
        put(x, nz(0.03, band(300, 3000)) * 0.6, 0)
        put(x, nz(0.06, band(1000, 5000)) * 0.35, r.uniform(0.04, 0.07))
    elif surf == "boards":
        knock = lambda: ring(160 * k, 0.07, 0.3) + ring(410 * k, 0.04, 0.3, 0.6) + ring(1100 * k, 0.015, 0.3, 0.3)
        put(x, knock(), 0)
        put(x, knock() * 0.45, r.uniform(0.05, 0.07))
        put(x, nz(0.01, hp(2000)) * 0.3, 0)
    else:  # gravel
        for t0, a in [(0, 1.0), (r.uniform(0.05, 0.07), 0.6)]:
            put(x, cfilt(pad(grains(T(0.1), r, 6000) * np.exp(-np.arange(T(0.1)) / T(0.035)), 0.05), band(600, 5000)) * 3 * a, t0)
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

def bicycle_bell(r, n):
    b = lambda: sum(ring(2350 * ra, dec, 1.3, a) + ring(2350 * ra * 1.003, dec, 1.3, a * 0.5) for ra, a, dec in [(1, 1.0, 0.35), (2.32, 0.45, 0.2), (4.25, 0.2, 0.1), (6.63, 0.08, 0.05)])
    x = np.zeros(T(1.6))
    put(x, b(), 0)
    put(x, b() * 0.85, 0.17)
    return cfilt(x, lp(12000))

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

def horn(r, n=None):  # short soft double tap: two detuned band-limited reeds (~a major third apart)
    f = r.uniform(380, 460)
    tap = lambda d: sum(glide(d, [(0, f * m), (1, f * m)], tuple((k, 1 / k) for k in range(1, 9)), att=0.015, rel=0.03) for m in (1, 1.26))
    x = seq([(0, tap(r.uniform(0.12, 0.16))), (r.uniform(0.07, 0.1), tap(r.uniform(0.18, 0.26)))])
    return cfilt(pad(x, 0.3), mul(band(250, 2500), peaks((900, 400, 1.0))))

def trolley_bell(r, n=None):  # bright clang, one or two strikes
    f = r.uniform(1250, 1500)
    b = lambda: sum(ring(f * ra, dec, 1.8, a) for ra, a, dec in [(1, 1.0, 0.5), (2.4, 0.5, 0.3), (3.9, 0.3, 0.18), (5.6, 0.15, 0.1), (1.003, 0.4, 0.5)])
    x = np.zeros(T(2.4))
    put(x, b(), 0)
    if r.random() < 0.8:
        put(x, b() * 0.8, r.uniform(0.25, 0.35))
    return cfilt(x, lp(10000))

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
for nm, s in [("wind_light", 45), ("wind_mountain", 50), ("river_reach", 40), ("river_falls_near", 40), ("river_falls_far", 40),
              ("city_hum_day", 45), ("city_hum_night", 45), ("birds_dawn", 60), ("birds_day", 60), ("cicadas_summer_evening", 48),
              ("crickets_night", 45), ("spring_peepers_night", 40), ("rain_light", 40), ("leaves_rustle_fall", 42), ("crowd_stadium", 60)]:
    SOUNDS[nm] = (globals()[nm], s, 2, True)
for nm, s in [("freehub_click_loop", 1.0), ("chain_pedal_loop", 1.5), ("tire_asphalt", 2.0), ("tire_brick", 2.0), ("tire_mulch", 2.0),
              ("tire_boards", 2.0), ("breath_normal_loop", 9.6), ("breath_hard_loop", 5.2), ("jetpack_thrust_loop", 3.0),
              ("prop_engine_loop", 2.0), ("bus_engine_loop", 3.0), ("fountain_jets", 8.0), ("splash_pad", 30.0),
              ("playground_kids_distant", 32.0), ("market_crowd_distant", 36.0)]:
    SOUNDS[nm] = (globals()[nm], s, 1, True)
for nm in ["freehub_click", "bus_door", "church_bell", "church_bell_noon", "ui_click", "ui_confirm", "ui_back", "coin_pickup",
           "quest_complete", "park_discovered", "photo_shutter", "hammock_creak", "plane_touchdown", "bicycle_bell"]:
    SOUNDS[nm] = (globals()[nm], None, 1, False)
for i in range(1, 4):
    SOUNDS["fireworks_burst_%d" % i] = (lambda r, n: fireworks_burst(r), None, 1, False)
    SOUNDS["thunder_distant_%d" % i] = (lambda r, n: thunder_distant(r), None, 1, False)
for i in range(1, 3):
    SOUNDS["horn_%d" % i] = (lambda r, n: horn(r), None, 1, False)
    SOUNDS["trolley_bell_%d" % i] = (lambda r, n: trolley_bell(r), None, 1, False)
for surf in ["grass", "asphalt", "boards", "gravel"]:
    for i in range(1, 5):
        SOUNDS["step_%s_%d" % (surf, i)] = ((lambda s: lambda r, n: _step(r, s))(surf), None, 1, False)

def render(name):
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
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", path], input=x.astype("<f4").tobytes(), check=True)
    return path

if __name__ == "__main__":
    for nm in sys.argv[1:] or SOUNDS:
        render(nm)
        print("wrote", nm)
