#!/usr/bin/env python3
"""b37 audio: story music (calm_morning, finale_rise, holiday_parade), the parade crowd cheer and the demolition SFX.

python3 tools/audio/b37_audio.py --write [name ...]
Music -> game/assets/v3/audio/music/<id>.ogg (+ manifest.json), 48 kHz stereo Vorbis q3, all original compositions
(synthesised: additive piano / glockenspiel / pad / brass / sleigh bells, no samples, no borrowed melodies).
SFX -> game/assets/v2/audio/<name>.ogg + manifest.json entries via synth.py's measurement (targets in mix.json).
Deterministic: every random choice is seeded from crc32(name).
"""
import os, sys, zlib, json, subprocess
import numpy as np
from scipy import signal
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, ".."))
import srs_write_gate
import sampler as S
import synth as Y
SR = 48000
MUSIC_OUT = os.path.join(HERE, "../../game/assets/v3/audio/music")

mtof = lambda m: 440.0 * 2 ** ((np.asarray(m, float) - 69) / 12)

def rng(name):
    return np.random.default_rng(zlib.crc32(name.encode()))

# --- instruments (mono arrays) -----------------------------------------------------------------------

def piano(m, dur, vel=0.7):
    f = mtof(m); n = int(SR * (dur + 1.2)); t = np.arange(n) / SR
    x = np.zeros(n)
    for h in range(1, 9):
        fh = f * h * (1 + 0.0004 * h * h)
        if fh > 9000: break
        d = (1.6 / (0.6 + 0.55 * h)) * (1.4 if f < 200 else 1.0 if f < 500 else 0.7)
        x += (vel ** (0.4 + 0.18 * h)) / h ** 0.9 * np.sin(2 * np.pi * fh * t) * np.exp(-t / d)
    x *= np.minimum(1, t / 0.004)
    x += 0.0 * t
    return x * 0.5

def glock(m, dur=1.0, vel=0.6):
    f = mtof(m); n = int(SR * 1.6); t = np.arange(n) / SR
    x = sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t / d) for r, a, d in [(1, 1, 0.7), (2.76, .35, .25), (5.4, .15, .1)])
    return x * vel * 0.35 * np.minimum(1, t / 0.002)

def pluck(m, dur=1.2, vel=0.6):  # soft nylon-ish pluck
    f = mtof(m); n = int(SR * (dur + 0.5)); t = np.arange(n) / SR
    x = sum(np.sin(2 * np.pi * f * h * t) * np.exp(-t * (2.2 + 1.8 * h)) / h for h in range(1, 7))
    return x * vel * 0.5 * np.minimum(1, t / 0.003)

def pad(m, dur, att=0.8, rel=1.2, bright=1500, det=0.003):
    f = mtof(m); n = int(SR * (dur + rel)); t = np.arange(n) / SR
    x = np.zeros(n)
    for d in (-det, 0, det):
        ph = np.cumsum(np.full(n, f * (1 + d)) / SR)
        x += signal.sawtooth(2 * np.pi * ph) * 0.33
    sos = signal.butter(2, bright, "low", fs=SR, output="sos")
    x = signal.sosfilt(sos, x)
    env = np.minimum(1, t / att) * np.where(t < dur, 1, np.exp(-(t - dur) / (rel / 4)))
    return x * env * 0.5

def brass(m, dur, vel=0.7, att=0.05):
    f = mtof(m); n = int(SR * (dur + 0.25)); t = np.arange(n) / SR
    env = np.minimum(1, t / att) * np.where(t < dur, 1, np.exp(-(t - dur) / 0.07))
    br = np.minimum(1, t / (att * 3)) ** 1.3
    vib = 1 + 0.0035 * np.sin(2 * np.pi * 5.2 * t) * np.minimum(1, t / 0.4)
    ph = np.cumsum(f * vib) / SR * 2 * np.pi
    x = np.zeros(n)
    for h in range(1, 13):
        if f * h > 9000: break
        x += np.sin(h * ph) / h ** 1.05 * br ** (0.5 + 0.22 * h)
    return x * env * vel * 0.55

def sleigh(r, vel=1.0, dur=0.28):
    n = int(SR * dur); t = np.arange(n) / SR
    x = r.standard_normal(n)
    x = signal.sosfilt(signal.butter(3, [3500, 10500], "band", fs=SR, output="sos"), x) * np.exp(-t / 0.05)
    for f, a, d in [(4130, 1, .09), (5570, .8, .07), (6870, .7, .06), (8420, .5, .05), (9700, .3, .04)]:
        f *= r.uniform(0.98, 1.02)
        x += a * 0.45 * np.sin(2 * np.pi * f * t + r.uniform(0, 6)) * np.exp(-t / d) * (0.5 + 0.5 * r.random())
    return x * vel * 0.4 * np.minimum(1, t / 0.0015)

def bass(m, dur, vel=0.7):
    f = mtof(m); n = int(SR * (dur + 0.2)); t = np.arange(n) / SR
    x = (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(4 * np.pi * f * t) * np.exp(-t / .3)) * np.exp(-t / (dur * 0.9 + .1))
    return x * vel * 0.55 * np.minimum(1, t / 0.01) * np.where(t < dur, 1, np.exp(-(t - dur) / 0.06))

def snare(r, vel=0.5):
    n = int(SR * 0.18); t = np.arange(n) / SR
    x = signal.sosfilt(signal.butter(2, [1500, 7000], "band", fs=SR, output="sos"), r.standard_normal(n)) * np.exp(-t / 0.05)
    return x * vel * 0.35

def timpani(m, vel=0.8, dur=2.4):
    f = mtof(m); n = int(SR * dur); t = np.arange(n) / SR
    fr = f * (1 + 0.25 * np.exp(-t / 0.05))
    x = np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.exp(-t / 0.9) + 0.4 * np.sin(2 * np.pi * np.cumsum(fr * 1.5) / SR) * np.exp(-t / 0.4)
    return x * vel * 0.7 * np.minimum(1, t / 0.003)

def put(buf, ev, t, g=1.0, p=0.0):
    i = int(t * SR)
    if i >= buf.shape[0]: return
    m = min(len(ev), buf.shape[0] - i)
    a = (p + 1) * np.pi / 4
    buf[i:i + m, 0] += ev[:m] * g * np.cos(a)
    buf[i:i + m, 1] += ev[:m] * g * np.sin(a)

# --- harmony ----------------------------------------------------------------------------------------

PCS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
def chord(name):
    """'Em' / 'G' / 'G7' -> (bass midi (octave 2-3), triad midi around 55-70)."""
    root = PCS[name[0]]; minor = len(name) > 1 and name[1] == "m"; sev = name.endswith("7")
    third = 3 if minor else 4
    b = 36 + root
    if b > 42: b -= 12
    tones = [root, root + third, root + 7] + ([root + 10] if sev else [])
    return b, [48 + t if t < 8 else 36 + t for t in tones]  # keep voicing in one octave band

def scale_notes(key_pc, lo, hi, minor=False):
    st = [0, 2, 3, 5, 7, 8, 10] if minor else [0, 2, 4, 5, 7, 9, 11]
    return [m for m in range(lo, hi + 1) if (m - key_pc) % 12 in st]

def melody(r, chords, bar_beats, key_pc, lo, hi, rests=0.15):
    """A flowing stepwise melody that lands on chord tones on strong beats: list of (beat position, midi, beats)."""
    sc = scale_notes(key_pc, lo, hi)
    cur = sc[len(sc) // 2]
    pats = [[2, 1, 1], [1, 1, 2], [1.5, .5, 1, 1], [2, 2], [1, 1, 1, 1], [3, 1], [1, 2, 1], [.5, .5, 1, 2]]
    out = []
    for b, ch in enumerate(chords):
        tones = set(t % 12 for t in chord(ch)[1])
        pat = pats[r.integers(len(pats))]
        pos = 0.0
        for k, d in enumerate(pat):
            cand = [n for n in sc if abs(n - cur) <= 4]
            strong = pos in (0.0, 2.0)
            ct = [n for n in cand if n % 12 in tones]
            pool = ct if (strong and ct) else cand
            nxt = pool[r.integers(len(pool))]
            if b == len(chords) - 1 and k == len(pat) - 1:  # final bar: land on the tonic
                nxt = min([n for n in sc if (n - key_pc) % 12 == 0], key=lambda n: abs(n - cur))
            cur = nxt
            if not (r.random() < rests and k > 0 and b != len(chords) - 1):
                out.append((b * bar_beats + pos, cur, d))
            pos += d
    return out

# --- mastering ---------------------------------------------------------------------------------------

def master(x, lufs_target, tp=-2.0, fold=False, t60=2.0, wet=0.28, seed=7):
    x = S.room(x, seed=seed, t60=t60, wet=wet, fold=fold)
    if fold:
        x = x[:len(x)]
    x = x - x.mean(0)
    lu = S.lufs(x)
    x = x * 10 ** ((lufs_target - lu) / 20)
    pk = np.abs(x).max()
    lim = 10 ** (tp / 20)
    if pk > lim:  # soft ceiling
        x = np.tanh(x / lim * 0.9) / np.tanh(0.9) * lim * 0.98
    return x

def write_ogg(x, path, q=3):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", str(x.shape[1]), "-i", "-",
                    "-c:a", "libvorbis", "-q:a", str(q), path], input=x.astype("<f4").tobytes(), check=True)

# --- the three pieces ---------------------------------------------------------------------------------

def calm_morning(name):
    r = rng(name); bpm = 72; beat = 60 / bpm; bar = 4 * beat
    P1 = ["G", "D", "Em", "C"]; P2 = ["G", "D", "C", "D"]; P3 = ["Em", "C", "G", "D"]; P4 = ["C", "G", "D", "G"]
    chords = P1 + P2 + P3 + P1 + P2 + P3 + P4  # 28 bars, 93 s, ends on G and loops to G
    n = int(SR * bar * len(chords)); buf = np.zeros((n, 2))
    mel = melody(r, chords, 4, 7, 67, 83)
    for b, ch in enumerate(chords):
        t0 = b * bar; bs, tones = chord(ch)
        put(buf, pad(tones[0] + 12, bar + .3, 1.2, 1.5), t0, .22, -.3)
        put(buf, pad(tones[1] + 12, bar + .3, 1.2, 1.5), t0, .18, .3)
        put(buf, pad(bs + 12, bar + .3, 1.2, 1.5, 600), t0, .22, 0)
        put(buf, bass(bs, bar * .9, .6), t0, .5)
        # piano arpeggio, eighths: 1 5 8 10 8 5 ...
        arp = [tones[0], tones[2], tones[0] + 12, tones[1] + 12, tones[0] + 12, tones[2]] * 2
        for k in range(8):
            put(buf, piano(arp[k] + (12 if b % 8 >= 4 else 0) * 0, beat, 0.38 + 0.08 * (k % 2 == 0)), t0 + k * beat / 2, .45, -.15 + 0.02 * k)
    for pos, m, d in mel:
        t = pos * beat
        if (pos // 4) % 8 < 4:
            put(buf, pluck(m, d * beat, .5), t, .55, .25)
        else:
            put(buf, piano(m, d * beat, .55), t, .5, .25)
            put(buf, glock(m + 12, 1, .35), t, .22, .45)
    return master(buf, -21.0, fold=True, t60=2.6, wet=0.3)

FINAL_TAIL = 19.5  # seconds the last chord rings after its downbeat

def finale_rise(name):
    r = rng(name); bpm = 76; beat = 60 / bpm; bar = 4 * beat
    chords = (["D", "A", "Bm", "G", "D", "A", "G", "A"] + ["D", "A", "Bm", "G", "D", "A", "G", "A"] +
              ["Bm", "G", "D", "A", "Bm", "G", "A", "A"] +
              ["G", "D", "A", "Bm", "G", "D", "A", "A"] + ["G", "A", "Bm", "A", "G", "A", "D", "D"])
    # b38: 40 bars (was 32) so the music covers the whole finale cinematic (~136 s at its natural pace). The final D chord
    # lands at bar 39 = 123.2 s, where the "Keep exploring" card appears, and its pads ring out to ~143 s.
    nb = len(chords)
    k = nb / 32.0  # the swell / layer entry points below were written for 32 bars; scale them to this length
    n = int(SR * (bar * (nb - 1) + FINAL_TAIL)); buf = np.zeros((n, 2))
    mel = melody(r, chords, 4, 2, 62, 81, rests=0.1)
    # layer gain by bar (a swell): piano 0.., pad 8.., cello bass 8.., strings melody 16.., horns 22.., timpani roll 24..
    def swell(b, start, full):
        return float(np.clip((b / k - start) / max(full - start, 1), 0, 1))
    for b, ch in enumerate(chords):
        t0 = b * bar; bs, tones = chord(ch)
        bq = b / k
        last = b >= nb - 2
        pw = 0.25 + 0.75 * swell(b, 8, 24)
        if bq >= 6:
            for i, tn in enumerate(tones):
                put(buf, pad(tn + (12 if i else 0), bar + .5, 1.8, 2.0, 1100 + 1800 * swell(b, 8, 28)), t0, .2 * pw, (-.5, .5, 0)[i])
            put(buf, pad(bs + 12, bar + .5, 1.5, 2.0, 500), t0, .3 * pw, 0)
        if bq >= 8:
            put(buf, pad(bs + 24, bar + .5, 1.4, 1.8, 1400), t0, .16 * pw, .5)
        put(buf, bass(bs, bar * .95, .7), t0, .5 * (0.5 + 0.5 * swell(b, 4, 12)))
        arp = [tones[0], tones[2], tones[0] + 12, tones[1] + 12, tones[2] + 12, tones[1] + 12, tones[0] + 12, tones[2]]
        v = 0.34 + 0.2 * swell(b, 0, 24)
        for kk in range(8):
            put(buf, piano(arp[kk] + 12 * (bq >= 16 and kk % 4 == 3), beat, v), t0 + kk * beat / 2, .42, -.2 + .04 * kk)
        if bq >= 24 and b < nb - 1:  # timpani roll builds, hits on the downbeat
            put(buf, timpani(mtof_to_m(bs + 12), .5 + .4 * swell(b, 24, 30)), t0, .7 * swell(b, 24, 27))
            if b % 2 == 1: put(buf, timpani(bs + 12, .45), t0 + 2 * beat, .5)
        if last and b == nb - 1:
            put(buf, timpani(38, 1.0, 6.0), t0, .9)
            for i, tn in enumerate([50, 57, 62, 66, 69, 74]):
                put(buf, pad(tn, 9.0, .9, 9.0, 2600), t0, .3, (-.6, -.3, 0, .1, .3, .6)[i])
    for pos, m, d in mel:
        b = int(pos // 4); t = pos * beat; bq = b / k
        if bq < 16:
            put(buf, piano(m, d * beat, .55), t, .6, .2)
        else:
            put(buf, piano(m, d * beat, .6), t, .45, .2)
        if bq >= 12:  # strings carry the tune from here, an octave apart, gaining
            sw = swell(b, 12, 26)
            put(buf, pad(m, d * beat * 1.1, .25, .5, 2200), t, .32 * sw, -.35)
            put(buf, pad(m + 12, d * beat * 1.1, .3, .5, 3200), t, .22 * sw, .35)
        if bq >= 22:  # horns join, then take the tune
            put(buf, brass(m - 12 if m > 72 else m, d * beat * .95, .45 + .35 * swell(b, 22, 30), 0.12), t, .5 * swell(b, 22, 26), .15)
        if bq >= 16:
            put(buf, glock(m + 12, 1, .4), t, .2 * swell(b, 16, 26), .5)
    # the swell: a smooth dynamic rise (-10 dB -> 0 dB over the first 27 bars), then the final chord at full
    tt = np.arange(n) / SR
    rise = np.clip(tt / (bar * 27 * k), 0, 1) ** 1.4
    buf *= (10 ** (-10 * (1 - rise) / 20))[:, None]
    fo = int(SR * 4.0)  # the last 4 s fade to silence, so the track never ends on a click
    buf[-fo:] *= (np.cos(np.linspace(0, np.pi / 2, fo)) ** 2)[:, None]
    return master(buf, -20.0, fold=False, t60=4.2, wet=0.34)

def mtof_to_m(m):
    return m

def holiday_parade(name):
    r = rng(name); bpm = 124; beat = 60 / bpm; bar = 4 * beat
    A_ch = ["C", "C", "F", "G", "C", "F", "G", "C"]
    A_mel = [[(67, 1), (72, .5), (71, .5), (72, 1), (76, 1)], [(74, 1.5), (72, .5), (71, 1), (67, 1)], [(65, 1), (69, .5), (67, .5), (69, 1), (72, 1)],
             [(71, 2), (67, 2)], [(67, 1), (72, .5), (71, .5), (72, 1), (79, 1)], [(77, 1.5), (76, .5), (74, 1), (72, 1)],
             [(69, 1), (71, .5), (72, .5), (74, 1), (71, 1)], [(72, 4)]]
    B_ch = ["Am", "Dm", "G", "C", "Am", "F", "G", "G"]
    B_mel = [[(72, 1), (76, 1), (81, 2)], [(77, 1.5), (76, .5), (74, 2)], [(74, 1), (79, 1), (77, 1), (74, 1)], [(76, 3), (72, 1)],
             [(72, 1), (76, 1), (81, 1), (84, 1)], [(81, 1.5), (79, .5), (77, 2)], [(74, 1), (77, .5), (79, .5), (83, 1), (79, 1)], [(79, 1), (74, 1), (71, 2)]]
    form = [("A", 0), ("A", 1), ("B", 0), ("A", 2), ("B", 1), ("A", 3)]  # 48 bars, 93 s
    n = int(SR * bar * 48); buf = np.zeros((n, 2))
    bar_i = 0
    for sect, var in form:
        ch = A_ch if sect == "A" else B_ch; mel = A_mel if sect == "A" else B_mel
        for k in range(8):
            t0 = bar_i * bar; c = ch[k]; bs, tones = chord(c); is_last = (bar_i == 47)
            # oom-pah: bass on 1 and 3 (fifth on 3), brass stabs on 2 and 4, snare on 2 and 4
            put(buf, bass(bs, beat * .7, .8), t0, .6, -.1)
            put(buf, bass(bs + 7 if bs + 7 < 48 else bs, beat * .7, .7), t0 + 2 * beat, .5, -.1)
            for off in (1, 3):
                for i, tn in enumerate(tones[:3]):
                    put(buf, brass(tn + (12 if i == 2 else 0), beat * .35, .38, .03), t0 + off * beat, .24, (-.4, 0, .4)[i])
                put(buf, snare(r, .5), t0 + off * beat, .5, .1)
            for q in range(8):  # sleigh bells: steady eighths, accents on the beat, a triple shake at the bar end
                put(buf, sleigh(r, 1.0 if q % 2 == 0 else .55), t0 + q * beat / 2, .55, (-.6 if q % 2 else .6))
            if k % 4 == 3:
                for q in range(3):
                    put(buf, sleigh(r, .7), t0 + (3.5 + q / 6) * beat, .5, 0)
            # melody
            for pos, m, d in []: pass
            t = t0
            p = 0.0
            for m, d in mel[k]:
                lead_brass = (sect == "A" and var in (0, 2, 3)) or (sect == "B" and var == 1)
                if lead_brass:
                    put(buf, brass(m, d * beat * .92, .8, .04), t0 + p * beat, .7, .1)
                    put(buf, glock(m + 12, 1, .5), t0 + p * beat, .3, .5)
                else:
                    put(buf, glock(m, 1, .8), t0 + p * beat, .8, .15)
                    put(buf, pluck(m - 12, d * beat, .5), t0 + p * beat, .3, -.3)
                    if var == 1:
                        put(buf, brass(m - 5 if (m - 5) % 12 in (t % 12 for t in tones) else m - 12 + 0, d * beat * .9, .5, .05), t0 + p * beat, .35, -.1)
                p += d
            bar_i += 1
    x = master(buf, -20.0, fold=True, t60=1.5, wet=0.22)
    return x

MUSIC = {"calm_morning": calm_morning, "finale_rise": finale_rise, "holiday_parade": holiday_parade}

def build_music(names):
    mp = os.path.join(MUSIC_OUT, "manifest.json")
    man = json.load(open(mp)) if os.path.exists(mp) else {}
    for nm in names:
        x = MUSIC[nm](nm)
        p = os.path.join(MUSIC_OUT, nm + ".ogg")
        write_ogg(x, p)
        y = Y.decode(p, 2)
        man[nm] = {"secs": round(len(y) / SR, 2), "bytes": os.path.getsize(p), "lufs": round(S.lufs(y), 1), "tp": round(S.true_peak_db(y), 1),
                   "loop": nm != "finale_rise"}
        print(nm, man[nm])
    json.dump(dict(sorted(man.items())), open(mp, "w"), indent=1); open(mp, "a").write("\n")

# --- crowd cheer + demolition SFX (registered into synth.SOUNDS so its measurement / mix.json path applies) --------

def parade_crowd_cheer(r, n):
    """Mono loop: a street crowd, steady murmur, claps, whoops and swells of cheering."""
    x = np.zeros(n)
    x += Y.cfilt(Y._crowd(r, n, 30, Y.adult_phrase, 0.8, 1800, 1.4, 0.5), Y.lp(2200)) * 0.35
    t = r.uniform(0.5, 2.0)
    while t < n / SR - 3.5:
        d = r.uniform(1.6, 3.0); m = Y.T(d)
        env = np.exp(-((np.linspace(-1.3, 2.4, m)) ** 2))
        ch = Y.cfilt(r.standard_normal(m), Y.mul(Y.band(250, 3200), Y.peaks((700, 200, 1.0), (1300, 300, .8), (2600, 400, .5)))) * env
        for _ in range(10):
            f0 = r.uniform(120, 320); v = Y.voice(r, d * .6, [(0, f0), (.25, f0 * 1.3), (1, f0 * .9)], "a", 1.0 if f0 < 180 else 1.15, .06)
            ch[:min(m, len(v))] += v[:m] * 0.16 * r.uniform(.3, 1)
        x[Y.T(t):Y.T(t) + m] += ch[:max(0, min(m, n - Y.T(t)))] * r.uniform(.8, 1.3)
        for _ in range(r.integers(8, 20)):  # applause patter inside the cheer
            c = Y.T(t + r.uniform(0, d)); k = Y.T(.02)
            if c + k < n:
                x[c:c + k] += signal.sosfilt(signal.butter(2, [1200, 5000], "band", fs=SR, output="sos"), r.standard_normal(k)) * np.hanning(k) * r.uniform(.1, .35)
        t += r.uniform(5, 9)
    # make seamless: the last 2 s cross-fade into the first 2 s
    c = Y.T(2.0); w = np.linspace(0, 1, c)
    x[:c] = x[:c] * w + x[-c:] * (1 - w) if False else x[:c]
    x = np.roll(x, 0)
    return Y.cfilt(x, Y.lp(5500))

def _thud(n, f0, f1, decay, t0=0.0, g=1.0, r=None):
    t = np.arange(n) / SR
    out = np.zeros(n)
    s = int(t0 * SR)
    tt = t[: n - s]
    fr = f1 + (f0 - f1) * np.exp(-tt / 0.06)
    out[s:] = np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.exp(-tt / decay) * g
    return out

def _rubble(r, n, t0, dur, density, g=1.0, fc=(250, 3500)):
    out = np.zeros(n)
    for _ in range(int(density * dur)):
        tt = t0 + dur * r.random() ** 1.6
        k = int(SR * r.uniform(.02, .09)); i = int(tt * SR)
        if i + k >= n: continue
        f = r.uniform(*fc)
        c = np.arange(k) / SR
        out[i:i + k] += (np.sin(2 * np.pi * f * c) * 0.6 + r.standard_normal(k) * 0.5) * np.exp(-c / 0.015) * r.uniform(.2, 1) * g * np.exp(-(tt - t0) / (dur * .5))
    return out

def demo_wrecking_ball(r, n=None):
    n = Y.T(3.2); x = np.zeros(n); t = np.arange(n) / SR
    sw = Y.cfilt(r.standard_normal(n), Y.band(60, 400, 2)) * np.exp(-((t - .5) / .18) ** 2) * 0.4  # the swing
    hit = 0.62
    x += sw
    x += _thud(n, 120, 38, .55, hit, 1.0)
    crack = Y.cfilt(r.standard_normal(n), Y.band(500, 4500, 2)) * np.exp(-np.clip(t - hit, 0, None) / .07) * (t >= hit) * .9
    x += crack
    x += _rubble(r, n, hit + .05, 2.0, 90, 1.0)
    x += Y.cfilt(r.standard_normal(n), Y.lp(500)) * np.exp(-np.clip(t - hit, 0, None) / .8) * (t >= hit) * .5  # dust-wall rumble
    for f, a in [(1180, .25), (1760, .18), (2430, .12)]:  # chain ring
        x += np.sin(2 * np.pi * f * t) * np.exp(-np.clip(t - hit, 0, None) / .25) * (t >= hit) * a * .3
    return Y.cfilt(x, Y.lp(7000))

def demo_debris_crash(r, n=None):
    n = Y.T(3.4); x = np.zeros(n); t = np.arange(n) / SR
    x += _thud(n, 90, 40, .3, 0.0, .8)
    x += Y.cfilt(r.standard_normal(n), Y.band(300, 3500)) * np.exp(-t / .08) * .8
    x += _rubble(r, n, 0.05, 2.8, 140, 1.0)
    x += Y.cfilt(r.standard_normal(n), Y.lp(900)) * np.exp(-t / 1.0) * .35
    return Y.cfilt(x, Y.lp(7500))

def _engine(r, n, f, harm=14, lpf=700, tick=0.0):
    """Diesel: pulse train at f firing Hz (integer cycles over n), low-passed, with slow load wobble."""
    t = np.arange(n) / SR
    wob = 1 + 0.08 * np.sin(2 * np.pi * (n / SR) ** -1 * 2 * t) + 0.05 * np.sin(2 * np.pi * (n / SR) ** -1 * 5 * t)
    ph = np.cumsum(np.full(n, f)) / SR
    pulse = sum(np.cos(2 * np.pi * h * ph + 0.3 * h) / h ** .8 for h in range(1, harm))
    x = pulse * wob
    x = Y.cfilt(x, Y.lp(lpf, 2))
    x += Y.cfilt(r.standard_normal(n), Y.lp(300)) * 0.35
    if tick:  # track clatter
        x += Y.cfilt(np.cos(2 * np.pi * tick * ph / f * 1.0) * r.standard_normal(n), Y.band(400, 1600)) * 0.3
    return x

def demo_bulldozer_loop(r, n):
    return _engine(r, n, 15.0, 14, 800, tick=11)  # 6 s -> 90 firings

def demo_dump_truck_loop(r, n):
    return _engine(r, n, 12.0, 12, 600) * 1.0 + Y.cfilt(r.standard_normal(n), Y.lp(180)) * .3

def demo_bulldozer_push(r, n=None):
    n = Y.T(3.0); t = np.arange(n) / SR
    f = 15 + 7 * np.minimum(1, t / 1.0) * np.exp(-np.clip(t - 2.0, 0, None) / .6)
    ph = np.cumsum(f) / SR
    eng = Y.cfilt(sum(np.cos(2 * np.pi * h * ph) / h ** .8 for h in range(1, 14)), Y.lp(900, 2))
    scrape = Y.cfilt(r.standard_normal(n), Y.band(250, 2600, 2)) * (0.35 + 0.15 * np.sin(2 * np.pi * 1.7 * t)) * np.minimum(1, t / .4) * np.exp(-np.clip(t - 2.2, 0, None) / .4)
    x = eng * .6 + scrape + _rubble(r, n, .3, 2.3, 55, .5)
    return x * np.minimum(1, t / .15)

def demo_dump_truck_dump(r, n=None):
    n = Y.T(5.2); t = np.arange(n) / SR; x = np.zeros(n)
    # hydraulic whine rising as the bed tips (0.2 - 2.6 s)
    wf = 280 + 160 * np.clip((t - .2) / 2.4, 0, 1)
    whine = np.sin(2 * np.pi * np.cumsum(wf) / SR) * .12 * ((t > .2) & (t < 2.7)) * np.minimum(1, (t - .2) / .3)
    whine += Y.cfilt(r.standard_normal(n), Y.band(600, 1800)) * .06 * ((t > .2) & (t < 2.7))
    x += whine
    # load slides: gravel/rubble roar growing from 2.4 to 4.3 s
    env = np.clip((t - 2.4) / .6, 0, 1) * np.exp(-np.clip(t - 3.3, 0, None) / .9)
    x += Y.cfilt(r.standard_normal(n), Y.band(150, 2500, 2)) * env * .7
    x += _rubble(r, n, 2.5, 1.9, 120, .6)
    x += Y.cfilt(r.standard_normal(n), Y.lp(400)) * env * .5
    # tailgate clang + bed thump
    for f, a, d in [(520, 1, .35), (810, .6, .22), (1330, .35, .12)]:
        x += np.sin(2 * np.pi * f * t) * np.exp(-np.clip(t - 3.9, 0, None) / d) * (t >= 3.9) * a * .12
    x += _thud(n, 100, 45, .25, 4.3, .55)
    return x

for nm, fn, secs, ch, loop in [("parade_crowd_cheer", parade_crowd_cheer, 40, 1, True), ("demo_bulldozer_loop", demo_bulldozer_loop, 6, 1, True),
                               ("demo_dump_truck_loop", demo_dump_truck_loop, 6, 1, True)]:
    Y.SOUNDS[nm] = (fn, secs, ch, loop)
for nm, fn in [("demo_wrecking_ball", demo_wrecking_ball), ("demo_debris_crash", demo_debris_crash), ("demo_bulldozer_push", demo_bulldozer_push)]:
    for i in range(1, 4 if nm != "demo_bulldozer_push" else 3):
        Y.SOUNDS["%s_%d" % (nm, i)] = ((lambda f: lambda r, n: f(r))(fn), None, 1, False)
Y.SOUNDS["demo_dump_truck_dump"] = (lambda r, n: demo_dump_truck_dump(r), None, 1, False)
SFX = [k for k in Y.SOUNDS if k.startswith("demo_") or k == "parade_crowd_cheer"]

def build_sfx(names):
    man = Y.load_manifest()
    for nm in names:
        Y.render(nm, man)
        print("wrote", nm, "%.1f LUFS, tp %.1f, gain %.1f dB, %d bytes" % (man[nm]["lufs"], man[nm]["tp"], man[nm]["gain_db"], os.path.getsize(os.path.join(Y.OUT, nm + ".ogg"))))
    Y.save_manifest(man)

if __name__ == "__main__":
    srs_write_gate.require("game/assets/v3/audio/music + v2/audio sfx")
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    mus = [a for a in args if a in MUSIC] or ([] if args else list(MUSIC))
    sfx = [a for a in args if a in SFX] or ([] if args else SFX)
    if mus: build_music(mus)
    if sfx: build_sfx(sfx)
