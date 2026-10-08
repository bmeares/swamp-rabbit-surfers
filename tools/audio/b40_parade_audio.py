#!/usr/bin/env python3
"""b40 EVENTS: Christmas-parade audio (Bennett: no ballpark organ / "charge" stings at the parade).

python3 tools/audio/b40_parade_audio.py --write
Writes game/assets/audio/parade/ (48 kHz Vorbis, all synthesised, deterministic, seeded from crc32(name)):
  parade_street_cheer.ogg  stereo 40 s seamless loop: a warm street crowd (murmur, clapping, swells of cheering),
                           kids' "woo!"s, light sleigh bells passing and a distant marching drumline. Calm, not loud.
  parade_sting_bells.ogg   one-shot ~1.6 s: a sleigh-bell shake and a rising glockenspiel arpeggio (combos, requests).
  parade_sting_brass.ogg   one-shot ~2.2 s: a light brass + glockenspiel fanfare with a snare roll (cheer level-ups).
Shared sounds are untouched: crowd_stadium (with its organ) stays for the Drive games at Fluor Field.
"""
import os, sys, zlib
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, ".."))
import srs_write_gate
import synth as Y
import b37_audio as B
import sampler as S

SR = 48000
OUT = os.path.join(HERE, "../../game/assets/audio/parade")

def rng(name):
    return np.random.default_rng(zlib.crc32(name.encode()))

def wput(buf, ev, t, g=1.0, p=0.0):  # stereo add with wrap-around (seamless loops)
    n = buf.shape[0]
    i = int(t * SR) % n
    a = (p + 1) * np.pi / 4
    k = 0
    while k < len(ev):
        m = min(len(ev) - k, n - i)
        buf[i:i + m, 0] += ev[k:k + m] * g * np.cos(a)
        buf[i:i + m, 1] += ev[k:k + m] * g * np.sin(a)
        k += m
        i = 0

def woo(r):  # a kid's "woo!": rising then falling, on "u" opening to "o"
    k = r.uniform(0.9, 1.15)
    d = r.uniform(0.45, 0.8)
    return Y.voice(r, d, [(0, 330 * k), (0.35, 560 * k), (1, 420 * k)], str(r.choice(["u", "o"])), 1.25, 0.04)

def clap(r):
    m = Y.T(0.03)
    x = Y.cfilt(np.concatenate([r.standard_normal(m) * np.hanning(m), np.zeros(Y.T(0.02))]), Y.mul(Y.band(900, 5000), Y.peaks((1500, 400, 1.0), (2600, 600, .6))))
    return x

def drum_hit(r, f=180.0, decay=0.08):
    n = Y.T(0.25)
    t = np.arange(n) / SR
    body = np.sin(2 * np.pi * f * (1 + 0.4 * np.exp(-t / 0.02)) * t) * np.exp(-t / decay)
    return body * 0.8

def parade_street_cheer(name, secs=40.0):
    r = rng(name)
    n = Y.T(secs)
    mix = np.zeros((n, 2))
    for ch in range(2):  # the murmur along both curbs
        mix[:, ch] += Y.cfilt(Y._crowd(r, n, 34, Y.adult_phrase, 0.9, 1900, 1.3, 0.5), Y.lp(2200)) * 0.30
    # gentle swells of cheering with clapping inside, every 6-10 s
    t = r.uniform(0.5, 2.0)
    while t < secs:
        d = r.uniform(1.8, 3.2)
        m = Y.T(d)
        env = np.exp(-((np.linspace(-1.3, 2.4, m)) ** 2))
        ch = Y.cfilt(r.standard_normal(m), Y.mul(Y.band(260, 3000), Y.peaks((700, 200, 1.0), (1300, 300, .7), (2500, 400, .4)))) * env * 0.5
        for _ in range(8):
            f0 = r.uniform(130, 320)
            v = Y.voice(r, d * .55, [(0, f0), (.3, f0 * 1.22), (1, f0 * .92)], "a", 1.0 if f0 < 180 else 1.15, .07)
            ch[:min(m, len(v))] += v[:m] * 0.12 * r.uniform(.3, 1)
        wput(mix, Y.cfilt(np.concatenate([ch, np.zeros(Y.T(0.4))]), Y.lp(2600)), t, 0.8, r.uniform(-.5, .5))
        for _ in range(r.integers(25, 45)):  # applause inside the swell
            wput(mix, clap(r), t + r.uniform(0, d * 1.2), r.uniform(.05, .16), r.uniform(-.8, .8))
        t += r.uniform(6, 10)
    # steady light clapping along the curb
    for _ in range(int(secs * 3)):
        wput(mix, clap(r), r.uniform(0, secs), r.uniform(.02, .06), r.uniform(-1, 1))
    # kids' woo!s
    for _ in range(int(secs / 2.6)):
        wput(mix, woo(r) * 0.16, r.uniform(0, secs), 1.0, r.uniform(-.9, .9))
    # sleigh bells passing now and then (a short jingle burst, panned)
    for _ in range(int(secs / 7)):
        t0 = r.uniform(0, secs)
        p = r.uniform(-.7, .7)
        for k in range(r.integers(6, 12)):
            wput(mix, B.sleigh(r, r.uniform(.5, .9)), t0 + k * 0.12 + r.uniform(-.01, .01), 0.18, p)
    # a distant marching drumline: a cadence at 112 bpm, faded in and out across the loop
    beat = 60 / 112
    nb = int(secs / beat)
    dl = np.zeros((n, 2))
    for b in range(nb):
        tb = b * beat
        wput(dl, drum_hit(r, 95, 0.12), tb, 0.7 if b % 2 == 0 else 0.45, 0.25)  # bass
        for s in range(2 if b % 4 != 3 else 4):  # snare: eighths, a roll-ish run on beat 4
            wput(dl, B.snare(r, 0.6), tb + s * beat / (2 if b % 4 != 3 else 4), 0.35 + 0.15 * (s == 0), 0.3)
    ph = np.arange(n) / n
    dl *= (0.55 + 0.45 * np.cos(2 * np.pi * ph))[:, None]  # loops seamlessly: whole cycle
    dl = np.stack([Y.cfilt(dl[:, 0], Y.lp(1800)), Y.cfilt(dl[:, 1], Y.lp(1800))], 1)
    mix += dl * 0.22
    return mix

def parade_sting_bells(name):
    r = rng(name)
    x = np.zeros((Y.T(1.7), 2))
    for k in range(9):
        wput(x, B.sleigh(r, r.uniform(.6, 1.0)), k * 0.07, 0.5, -.2)
    for i, m in enumerate([79, 83, 86, 91]):  # G major arpeggio up on the glockenspiel
        wput(x, B.glock(m, 1.0, 0.7), 0.08 + i * 0.09, 0.9, 0.2)
    return x

def parade_sting_brass(name):
    r = rng(name)
    x = np.zeros((Y.T(2.3), 2))
    for i in range(10):  # a short snare roll
        wput(x, B.snare(r, 0.45 + 0.04 * i), i * 0.035, 0.6, 0.3)
    for t0, notes, d in [(0.38, [67, 71, 74], 0.18), (0.6, [67, 71, 74], 0.18), (0.82, [72, 76, 79], 0.9)]:
        for m in notes:
            wput(x, B.brass(m, d, 0.5), t0, 0.32, -.15)
    wput(x, B.glock(91, 1.0, 0.6), 0.82, 0.7, 0.25)
    wput(x, B.glock(86, 1.0, 0.5), 0.82, 0.5, 0.25)
    for k in range(6):
        wput(x, B.sleigh(r, .7), 0.82 + k * 0.1, 0.25, .4)
    return x

def finish(x, lufs, loop):
    x = x - x.mean(0)
    if not loop:
        x = S.room(x, seed=11, t60=1.2, wet=0.18)
    lu = S.lufs(x)
    x = x * 10 ** ((lufs - lu) / 20)
    pk = np.abs(x).max()
    lim = 10 ** (-3.0 / 20)
    if pk > lim:
        x = np.tanh(x / lim * 0.9) / np.tanh(0.9) * lim * 0.98
    return x

if __name__ == "__main__":
    srs_write_gate.require("game/assets/audio/parade")
    os.makedirs(OUT, exist_ok=True)
    for nm, fn, lufs, loop in [("parade_street_cheer", parade_street_cheer, -22.0, True),
                               ("parade_sting_bells", parade_sting_bells, -20.0, False),
                               ("parade_sting_brass", parade_sting_brass, -20.0, False)]:
        x = finish(fn(nm), lufs, loop)
        p = os.path.join(OUT, nm + ".ogg")
        B.write_ogg(x, p, q=3)
        print("wrote", p, "%.1f s, %.1f LUFS, %d bytes" % (len(x) / SR, S.lufs(x), os.path.getsize(p)))
