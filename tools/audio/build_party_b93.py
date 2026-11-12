#!/usr/bin/env python3
"""b93 Party fun pass: original comic hit, Fort Fight, tag, Cup and Duck Derby cues. Explicit --write.

Run: uv run --with numpy --with scipy python tools/audio/build_party_b93.py --write
Pure deterministic synthesis (modal woodblocks, additive brass, filtered noise); no
samples, recordings or borrowed compositions. 48 kHz mono Vorbis at nominal 64 kbps,
SRS_AUDIO_PROFILE=b78, like every other Party cue. Each cue is loudness-matched to a
LUFS target in the existing Party range (-21..-29) with true peak under -7 dBFS, the
top rolled off (warm, never harsh when heard dozens of times per round), DC removed.
Variant files are <name>_1..N (Audio.VARIANTS); <name>.ogg is a copy of variant 1 so
Audio.stream(<name>) also resolves (the party_round / party_cup convention).
An unchanged cue keeps its existing .ogg (the decoded audio is compared; Vorbis/Ogg encodes are not
byte-stable run to run), so a rerun only rewrites cues whose synthesis changed.
Writes: game/assets/v2/audio/<cue>.ogg, its manifest.json entry, docs/audio-b78-profile.json
audit rows, and build/b93/audio/render.json.
"""
from pathlib import Path
import hashlib, json, shutil, subprocess, sys
import numpy as np
from scipy import signal

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import srs_write_gate
import sampler as S
from standardize_b78 import measure, probe

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'game/assets/v2/audio'
SR = 48000
PEAK_CEILING = -7.0      # dBTP before encoding; the encoded file must stay under -6.2 (check_b53: < -6)
TOP_ROLLOFF = 6500.0     # Hz, warm lowpass on every cue
DRIFT_RETRIGGER = .30   # s, the Cup drift cadence the scrub is cut for
DRIFT_XFADE = .08       # s, equal-power overlap between consecutive scrubs
SOURCE = 'Original b93 Party synthesis; tools/audio/build_party_b93.py; no samples'

# name -> (variants, LUFS target). Frequent cues sit lower so a six-player round stays comfortable.
TARGETS = {
    'party_comic_bonk': (3, -25.0),
    'party_comic_pow': (3, -25.0),
    'party_comic_bop': (3, -26.5),
    'party_explosion': (2, -24.5),
    'party_turret_fire': (4, -30.5),
    'party_turret_overheat': (1, -26.0),
    'party_knockdown': (1, -24.5),
    'party_zap': (1, -26.0),
    'party_powerup': (1, -25.0),
    'party_drift': (3, -28.5),
    'party_drift_boost': (1, -24.5),
    'party_final_lap': (1, -22.5),
    'party_fort_down': (1, -21.5),
    'party_overtime': (1, -22.5),
    # Duck Derby: rubber ducks down the Reedy River and over the falls.
    'party_duck_squeak': (3, -27.0),
    'party_duck_quack': (1, -26.0),
    'party_duck_splash': (2, -25.0),
    'party_falls_roar': (1, -24.0),
    'party_duck_fanfare': (1, -22.0),
}


# ---------------------------------------------------------------- primitives
def timeline(secs):
    return np.arange(round(secs * SR)) / SR


def env(t, attack, decay, start=0.0):
    """Linear attack then exponential decay, zero before `start`."""
    u = t - start
    a = np.clip(u / max(attack, 1e-4), 0, 1)
    return np.where(u >= 0, a * np.exp(-np.maximum(u - attack, 0) / decay), 0.0)


def glide(t, f_start, f_end, tau, start=0.0):
    """Sine whose frequency moves exponentially from f_start to f_end with time constant tau."""
    u = np.maximum(t - start, 0)
    f = f_end + (f_start - f_end) * np.exp(-u / tau)
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def ramp_glide(t, f_start, f_end, secs, start=0.0, vibrato=0.0, rate=6.0):
    """Sine with a linear (in log-frequency) slide, optional vibrato depth (ratio)."""
    u = np.clip((t - start) / secs, 0, 1)
    f = f_start * (f_end / f_start) ** u * (1 + vibrato * np.sin(2 * np.pi * rate * np.maximum(t - start, 0)))
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def band(x, lo=None, hi=None, order=2):
    if lo and hi:
        sos = signal.butter(order, [lo, hi], fs=SR, btype='bandpass', output='sos')
    elif hi:
        sos = signal.butter(order, hi, fs=SR, output='sos')
    else:
        sos = signal.butter(order, lo, fs=SR, btype='highpass', output='sos')
    return signal.sosfilt(sos, x)


def noise(n, rng):
    return rng.standard_normal(n)


def modal(t, f0, ratios, amps, decays, start=0.0, drop=0.0):
    """Struck-object modes (woodblock / coconut). `drop` bends the pitch down from above on impact."""
    u = np.maximum(t - start, 0)
    bend = 1 + drop * np.exp(-u / .012)
    y = np.zeros_like(t)
    for r, a, d in zip(ratios, amps, decays):
        y += a * np.sin(2 * np.pi * np.cumsum(f0 * r * bend) / SR) * np.exp(-u / d)
    return y * (t >= start) * np.clip(u / .0008, 0, 1)


def brass(t, f, start, hold, bright=2400.0, decay=.25, vibrato=.004):
    """Soft additive brass: harmonics fade above a cutoff that flares on the attack ("blat")."""
    u = t - start
    on = u >= 0
    u = np.maximum(u, 0)
    cutoff = bright * (.55 + .9 * np.exp(-u / .06))
    phase = 2 * np.pi * np.cumsum(f * (1 + vibrato * np.sin(2 * np.pi * 5.5 * u) * np.clip(u / .2, 0, 1))) / SR
    y = np.zeros_like(t)
    for k in range(1, 12):
        if k * f > 5500:
            break
        y += np.sin(k * phase) / k * np.exp(-(k * f / cutoff) ** 2)
    level = np.clip(u / .012, 0, 1) * np.where(u < hold, 1.0, np.exp(-(u - hold) / decay))
    return y * level * on


def bell(t, f, start, decay=.35):
    u = t - start
    e = env(t, .002, decay, start)
    return e * (np.sin(2 * np.pi * f * u) + .3 * np.sin(2 * np.pi * f * 2.0 * u) * np.exp(-np.maximum(u, 0) / .08)
                + .12 * np.sin(2 * np.pi * f * 2.76 * u) * np.exp(-np.maximum(u, 0) / .05))


def thump(t, f_start, f_end, decay, start=0.0):
    return glide(t, f_start, f_end, .03, start) * env(t, .002, decay, start)


# ---------------------------------------------------------------- comic melee
def comic_bonk(v):
    """Hollow bat-on-noggin: pitched coconut/woodblock body, wooden click, short wobbly boing."""
    rng = np.random.default_rng(9310 + v)
    t = timeline(.40)
    f0 = [520, 590, 465][v]
    body = modal(t, f0, [1, 2.32, 4.1], [1, .38, .12], [.065, .03, .014], drop=.18)
    click = band(noise(len(t), rng), 1200, 3200) * env(t, .0005, .004) * .5
    # Boing: a lower rubbery tone with decaying wobble, after the knock.
    wob = np.sin(2 * np.pi * 13 * np.maximum(t - .03, 0)) * np.exp(-np.maximum(t - .03, 0) / .12)
    f_boing = f0 * .5 * (1 + .06 * wob) * (1 - .12 * np.clip((t - .03) / .3, 0, 1))
    boing = np.sin(2 * np.pi * np.cumsum(f_boing) / SR) * env(t, .015, .09, .03) * .32
    return body + click + boing


def comic_pow(v):
    """Punchy mid thwack with a short brassy stab on top."""
    rng = np.random.default_rng(9320 + v)
    t = timeline(.42)
    root = [233.08, 261.63, 207.65][v]
    body = thump(t, 170, 92, .06) * .9
    slap = band(noise(len(t), rng), 380, 2400) * env(t, .0008, .022) * .75
    stab = (brass(t, root, .006, .05, 2100, .07) + .7 * brass(t, root * 1.5, .006, .05, 2100, .07)) * .32
    return body + slap + stab


def comic_bop(v):
    """Lighter rubbery bop: a plunger-like falling blip with a soft tick."""
    rng = np.random.default_rng(9330 + v)
    t = timeline(.28)
    f = [700, 790, 610][v]
    blip = glide(t, f, f * .45, .028) * env(t, .002, .055)
    blip += .25 * glide(t, f * 2, f * .9, .028) * env(t, .002, .03)
    tick = band(noise(len(t), rng), 900, 2400) * env(t, .0005, .003) * .25
    low = thump(t, 210, 140, .04) * .35
    return blip + tick + low


# ---------------------------------------------------------------- Fort Fight
def explosion(v):
    """Cartoon ka-boom: little pop, soft low thump, filtered noise puff, tiny debris patter."""
    rng = np.random.default_rng(9340 + v)
    t = timeline(.95)
    n = noise(len(t), rng)
    pop = glide(t, 900, 420, .01) * env(t, .001, .012) * .35
    # Gently saturated so the low body reads as a round thump without a peaky crest.
    boom = np.tanh(1.8 * thump(t, [88, 78][v], [42, 38][v], .2, .022)) * .55
    puff = (band(n, None, 320) * env(t, .012, .30, .022) * 2.0
            + band(n, 320, 1100) * env(t, .006, .14, .022) * 1.4
            + band(n, 1100, 2800) * env(t, .003, .045, .022) * .4)
    debris = np.zeros_like(t)
    for i, at in enumerate(np.sort(rng.uniform(.18, .78, 11))):
        f = rng.uniform(900, 1900)
        debris += modal(t, f, [1, 2.4], [1, .3], [.009, .004], start=at) * .22 * (1 - i / 13)
    y = pop + boom + puff
    # A soft tape-style squash rounds the noise peaks: a fat cartoon puff instead of a spiky blast.
    y = np.tanh(2.2 * y / np.abs(y).max())
    return y + debris * 2.2 / np.abs(pop + boom + puff).max()


def turret_fire(v):
    """Pitching-machine thwip-pop; the audible part ends before 0.12 s for ~7 shots a second."""
    rng = np.random.default_rng(9350 + v)
    k = [1.0, .94, 1.06, 1.12][v]
    t = timeline(.16)
    n = noise(len(t), rng)
    thwip = band(n, 700 * k, 2600 * k) * env(t, .006, .012) * .5
    pop = glide(t, 330 * k, 165 * k, .015, .008) * env(t, .001, .016, .008)
    click = modal(t, 1250 * k, [1, 2.3], [1, .3], [.006, .003], start=.008) * .35
    return (thwip + pop + click) * np.clip((.14 - t) / .03, 0, 1)


def turret_overheat():
    """Steam hiss with a descending toy whistle."""
    rng = np.random.default_rng(9360)
    t = timeline(1.05)
    hiss = band(noise(len(t), rng), 1300, 4200) * env(t, .03, .42) * .3
    whistle = ramp_glide(t, 1350, 480, .75, .04, vibrato=.012, rate=7)
    whistle = (whistle + .12 * whistle ** 2) * env(t, .03, .5, .04) * np.clip((.95 - t) / .15, 0, 1) * .5
    return hiss + whistle


def fort_down():
    """Fort crumbles (soft tumbling thuds), then a triumphant brass sting."""
    rng = np.random.default_rng(9370)
    t = timeline(1.7)
    n = noise(len(t), rng)
    crumble = band(n, None, 700) * env(t, .02, .22) * 1.2
    for i, at in enumerate(np.sort(rng.uniform(0, .42, 9))):
        crumble += thump(t, rng.uniform(120, 190), 70, .05, at) * (.6 - i * .045)
    sting = np.zeros_like(t)
    for f, at in [(392.0, .34), (523.25, .44)]:
        sting += brass(t, f, at, .07, 2600, .06) * .5
    for f in [523.25, 659.25, 783.99]:
        sting += brass(t, f, .56, .5, 2600, .3) * .45
    sting += bell(t, 1046.5, .56, .45) * .22
    return crumble + sting


# ---------------------------------------------------------------- rider / tag
def knockdown():
    """Body flop: thud, two tumbling bumps, and a hint of slide whistle falling."""
    rng = np.random.default_rng(9380)
    t = timeline(.62)
    n = noise(len(t), rng)
    flop = np.zeros_like(t)
    for at, gain in [(0, 1.0), (.14, .5), (.25, .28)]:
        flop += thump(t, 120, 62, .07, at) * gain + band(n, None, 650) * env(t, .002, .035, at) * gain * .9
    whistle = ramp_glide(t, 950, 360, .36, .02, vibrato=.008, rate=6) * env(t, .02, .2, .02) * .17
    return flop + whistle


def zap():
    """Foam/laser-tag hit: bright short pew-zap and a soft splat."""
    rng = np.random.default_rng(9390)
    t = timeline(.36)
    pew = glide(t, 1700, 560, .03) * env(t, .002, .05)
    pew = np.tanh(1.6 * pew) * .8 + .2 * glide(t, 3400, 1120, .03) * env(t, .002, .02)
    splat = band(noise(len(t), rng), 250, 1300) * env(t, .004, .045, .05) * .7
    blob = thump(t, 230, 150, .045, .05) * .45
    return pew + splat + blob


def powerup():
    """Rising sparkle arpeggio."""
    t = timeline(.8)
    y = np.zeros_like(t)
    for i, f in enumerate([523.25, 659.25, 783.99, 1046.5, 1318.5]):
        y += bell(t, f, i * .055, .2 + i * .03) * (.55 + .08 * i)
    y += bell(t, 2093.0, .3, .25) * .12
    return y


# ---------------------------------------------------------------- Cup racing
def drift(v):
    """Tyre/wheel slide scrub. Slow raised-cosine ends so 0.3 s retriggers overlap without a seam."""
    rng = np.random.default_rng(9400 + v)
    t = timeline(DRIFT_RETRIGGER + DRIFT_XFADE)
    grain = band(noise(len(t), rng), None, 45)
    grain = 1 + .5 * grain / max(np.abs(grain).max(), 1e-9)
    scrub = band(noise(len(t), rng), 300, 1500) * grain
    squeal_f = [780, 840, 900][v] * (1 + .01 * np.sin(2 * np.pi * 9 * t))
    squeal = np.sin(2 * np.pi * np.cumsum(squeal_f) / SR) * .12
    # Equal-power sine/cosine ends of DRIFT_XFADE: a retrigger every DRIFT_RETRIGGER seconds crossfades the
    # previous scrub's release against the new attack, so a held slide is continuous.
    edge = np.ones_like(t)
    m = round(DRIFT_XFADE * SR)
    edge[:m] = np.sin(np.linspace(0, np.pi / 2, m))
    edge[-m:] = np.cos(np.linspace(0, np.pi / 2, m))
    return (scrub + squeal) * edge


def drift_boost():
    """Mini-turbo release: rising whoosh, then a pitched pop with a little fifth chime."""
    rng = np.random.default_rng(9410)
    t = timeline(.62)
    n = noise(len(t), rng)
    whoosh = np.zeros_like(t)
    for i, (lo, hi) in enumerate([(250, 600), (500, 1200), (1000, 2400), (1800, 3800)]):
        whoosh += band(n, lo, hi) * env(t, .04 + .025 * i, .06, .02 * i) * (.8 - .12 * i)
    pop = (glide(t, 520, 800, .02, .1) + .3 * glide(t, 1040, 1600, .02, .1)) * env(t, .002, .07, .1) * .7
    chime = (bell(t, 783.99, .13, .14) + bell(t, 1174.66, .17, .16)) * .18
    return whoosh + pop + chime


def final_lap():
    """Short bright fanfare: brass pickup triplet into a held note, bell on top."""
    t = timeline(1.25)
    y = np.zeros_like(t)
    for f, at, hold in [(392.0, 0, .06), (523.25, .1, .06), (659.25, .2, .06), (783.99, .3, .38)]:
        y += brass(t, f, at, hold, 2800, .2) * .5
    y += brass(t, 523.25, .3, .38, 2200, .2) * .25
    y += (bell(t, 1567.98, .3, .4) + bell(t, 2093.0, .34, .35) * .6) * .2
    return y


def overtime():
    """Tense rising two-note sting (tritone up) over soft timpani-like thumps, tremolo on the held note."""
    t = timeline(1.3)
    y = np.zeros_like(t)
    for f, at, hold in [(220.0, 0, .2), (311.13, .3, .55)]:
        trem = 1 + .18 * np.sin(2 * np.pi * 11 * np.maximum(t - at, 0)) * np.clip((t - at - .1) / .2, 0, 1)
        swell = .8 + .3 * np.clip((t - at) / max(hold, .01), 0, 1)
        y += (brass(t, f, at, hold, 1800, .18) + .5 * brass(t, f * 2, at, hold, 1800, .18)) * trem * swell * .45
        y += thump(t, 110, 70, .12, at) * .8
    return y


# ---------------------------------------------------------------- Duck Derby
def squeak_voice(t, f, start, secs, nasal=.35):
    """Squeezed rubber toy: a pinched whistle with a little odd-harmonic buzz from the air reed."""
    u = t - start
    on = (u >= 0) & (u < secs)
    x = np.clip(u / secs, 0, 1)
    gate = np.sin(np.pi * x) ** .6 * on
    # Upward squeeze then a slower sag as the air runs out; a fast flutter from the reed.
    shape = 1 + .28 * np.sin(np.pi * np.minimum(x * 1.6, 1)) - .12 * x
    ff = f * shape * (1 + .015 * np.sin(2 * np.pi * 38 * np.maximum(u, 0)))
    ph = 2 * np.pi * np.cumsum(ff) / SR
    tone = np.sin(ph) + nasal * np.sin(3 * ph) + .5 * nasal * np.sin(2 * ph) + .2 * nasal * np.sin(5 * ph)
    return tone * gate


def duck_squeak(v):
    """Signature rubber-duck squeak: short pitched whistle, up-then-down glide, a breath of air."""
    rng = np.random.default_rng(9420 + v)
    f, secs, nasal = [(1150, .2, .35), (1320, .16, .3), (980, .25, .42)][v]
    t = timeline(secs + .08)
    voice = squeak_voice(t, f, .005, secs, nasal)
    air = band(noise(len(t), rng), 2000, 5000) * env(t, .01, secs * .5, .005) * .12
    return voice + air


def duck_quack():
    """Cartoon toy quack: buzzy sawtooth through a nasal 'a' formant pair, a 'kw' onset, pitch falling."""
    rng = np.random.default_rng(9430)
    t = timeline(.3)
    f = 330 * (1 + .25 * np.exp(-t / .03)) * (1 - .15 * np.clip(t / .25, 0, 1))
    saw = signal.sawtooth(2 * np.pi * np.cumsum(f) / SR)
    voiced = band(saw, 900, 1400, 2) * 1.2 + band(saw, 2000, 2800, 2) * .7 + band(saw, 500, 700, 2) * .4
    gate = np.clip(t / .015, 0, 1) * np.where(t < .17, 1.0, np.exp(-(t - .17) / .03))
    kw = band(noise(len(t), rng), 1500, 3500) * env(t, .001, .012) * .5
    return np.tanh(2.0 * voiced) * gate + kw


def duck_splash(v):
    """Duck plops in: filtered noise burst, low plunk, then a bubbly tail."""
    rng = np.random.default_rng(9440 + v)
    t = timeline([.52, .58][v])  # not on a 0.1 s LUFS-block boundary: the encoder trims ~128 samples
    n = noise(len(t), rng)
    burst = band(n, 500, 3200) * env(t, .010, .07) * 1.1 + band(n, 180, 600) * env(t, .006, .11) * .9
    plunk = glide(t, [260, 220][v], [120, 100][v], .03) * env(t, .002, .06) * .6
    bubbles = np.zeros_like(t)
    for i, at in enumerate(np.sort(rng.uniform(.08, t[-1] - .08, 9))):
        f0 = rng.uniform(500, 1100)
        bubbles += glide(t, f0, f0 * 1.6, .02, at) * env(t, .002, .018, at) * .3 * (1 - i / 11)
    # A soft squash rounds the noise crest so the splash reaches its loudness under the peak ceiling.
    y = burst + plunk
    return np.tanh(1.4 * y / np.abs(y).max()) + bubbles * 1.4 / np.abs(y).max()


def falls_roar():
    """Ducks over the waterfall: rushing-water swell rising to a crash, then a rumbling wash-out."""
    rng = np.random.default_rng(9450)
    t = timeline(2.0)
    n = noise(len(t), rng)
    rise = np.clip(t / .9, 0, 1) ** 2
    after = np.where(t < .9, 1.0, np.exp(-(t - .9) / .45))
    swell = band(n, 400, 2600) * rise * after * .8
    crash = band(n, 200, 3000) * env(t, .04, .35, .88) * 1.4
    rumble = band(noise(len(t), rng), None, 160, 4) * np.clip(t / .6, 0, 1) * np.where(t < 1.0, 1.0, np.exp(-(t - 1.0) / .55)) * 3.0
    boom = thump(t, 90, 45, .3, .9) * .7
    tail = np.clip((2.0 - t) / .25, 0, 1)
    y = swell + crash + rumble + boom
    # Water is dense, not spiky: squash the noise crest so the roar reaches its loudness under the ceiling.
    return np.tanh(2.2 * y / np.abs(y).max()) * tail


def duck_fanfare():
    """Squeaky victory sting: a toy-voiced five-note fanfare ending on a long squeak."""
    t = timeline(1.75)
    y = np.zeros_like(t)
    for f, at, secs in [(784.0, 0, .09), (784.0, .12, .09), (987.77, .24, .09), (1174.66, .36, .14), (1567.98, .56, .5)]:
        y += squeak_voice(t, f, at, secs, .35) * (.8 if secs < .3 else 1.0)
    y += squeak_voice(t, 1567.98 * 1.12, 1.12, .24, .4) * .7
    for f, at in [(392.0, 0), (493.88, .24), (587.33, .36), (784.0, .56)]:
        y += bell(t, f, at, .25) * .25
    return y


def renders():
    out = {}
    for name, fn in [('party_comic_bonk', comic_bonk), ('party_comic_pow', comic_pow), ('party_comic_bop', comic_bop),
                     ('party_explosion', explosion), ('party_turret_fire', turret_fire), ('party_drift', drift),
                     ('party_duck_squeak', duck_squeak), ('party_duck_splash', duck_splash)]:
        for v in range(TARGETS[name][0]):
            out[f'{name}_{v + 1}'] = fn(v)
    for name, fn in [('party_turret_overheat', turret_overheat), ('party_knockdown', knockdown), ('party_zap', zap),
                     ('party_powerup', powerup), ('party_drift_boost', drift_boost), ('party_final_lap', final_lap),
                     ('party_fort_down', fort_down), ('party_overtime', overtime), ('party_duck_quack', duck_quack),
                     ('party_falls_roar', falls_roar), ('party_duck_fanfare', duck_fanfare)]:
        out[name] = fn()
    return out


# ---------------------------------------------------------------- mastering + encode
def master(y, target):
    """Warm top, no DC/subsonic, short edge fades, loudness to target, peak ceiling."""
    y = np.asarray(y, dtype=np.float64)
    y = band(y, None, TOP_ROLLOFF, 4)
    y = band(y, 30, None, 2)
    y -= y.mean()
    fade_in, fade_out = 96, min(480, len(y) // 8)
    y[:fade_in] *= np.linspace(0, 1, fade_in)
    y[-fade_out:] *= np.linspace(1, 0, fade_out)
    y *= 10 ** ((target - S.lufs(y)) / 20)
    y *= min(1.0, 10 ** ((PEAK_CEILING - S.true_peak_db(y)) / 20))
    return y


def decoded(path):
    return subprocess.run(['ffmpeg', '-v', 'error', '-i', str(path), '-f', 'f32le', '-'], capture_output=True, check=True).stdout


def encode(path, y):
    """Encode; keep the existing file when it already decodes to the same audio (Ogg serials are random)."""
    tmp = path.with_suffix('.tmp.ogg')
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-',
                    '-map_metadata', '-1', '-c:a', 'libvorbis', '-b:a', '64000', '-metadata', 'SRS_AUDIO_PROFILE=b78',
                    str(tmp)], input=y.astype('<f4').tobytes(), check=True)
    if path.exists() and decoded(path) == decoded(tmp):
        tmp.unlink()
        return False
    tmp.replace(path)
    return True


def stats(path):
    """Decoded-file measurements (sampler.py: BS.1770 at 48 kHz, 4x true peak)."""
    # S.decode upmixes mono to two channels at -3 dB each; fold back to the mono signal.
    data = S.decode(str(path)).astype(np.float64).sum(1) / np.sqrt(2)
    rms = float(np.sqrt(np.mean(data ** 2)))
    loud = np.abs(data) > 10 ** (-40 / 20) * np.abs(data).max()
    audible = float(np.nonzero(loud)[0][-1] / SR)
    return dict(decoded_lufs=round(S.lufs(data), 2), decoded_tp=round(S.true_peak_db(data), 2),
                rms_dbfs=round(20 * np.log10(rms + 1e-12), 2), dc=float(abs(data.mean())), audible_secs=round(audible, 3))


def base_of(name):
    return name.rsplit('_', 1)[0] if name.rsplit('_', 1)[-1].isdigit() else name


def main():
    srs_write_gate.require('b93 Party comic, Fort Fight, tag and Cup cues with manifest/audit entries')
    manifest_path = OUT / 'manifest.json'
    manifest = json.loads(manifest_path.read_text())
    audit_path = ROOT / 'docs/audio-b78-profile.json'
    audit = json.loads(audit_path.read_text())
    report = {}

    def record(name, path):
        info, levels, extra = probe(path), measure(path), stats(path)
        assert info['sample_rate'] == SR and info['nominal_bitrate'] == 64000 and info['channels'] == 1, (name, info)
        assert extra['decoded_tp'] < -6.2 and levels['true_peak_dbfs'] < -6.2, (name, levels, extra)
        assert extra['dc'] < 1e-3 and 0.15 < info['duration'] < 3, (name, info, extra)
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        # ffmpeg's ebur128 reports -70 LUFS for clips under one 400 ms block; sampler.lufs pads the block
        # (how the other short Party cues were measured), so the decoded figures are the recorded levels.
        levels = dict(lufs=extra['decoded_lufs'], true_peak_dbfs=extra['decoded_tp'], ffmpeg_lufs=levels['lufs'])
        manifest[name] = dict(ch=1, secs=info['duration'], lufs=levels['lufs'], tp=levels['true_peak_dbfs'],
                              gain_db=0.0, loop=False, source=SOURCE)
        audit['files'][path.relative_to(ROOT).as_posix()] = dict(source='tools/audio/build_party_b93.py', sha256=digest, **info, **levels)
        report[name] = dict(sha256=digest, **info, **levels, **extra)
        print(name, round(info['duration'], 3), levels, extra, flush=True)

    for name, y in renders().items():
        target = TARGETS[base_of(name)][1]
        pcm = master(y, target)
        path = OUT / f'{name}.ogg'
        encode(path, pcm)
        record(name, path)
        assert abs(report[name]['decoded_lufs'] - target) < 1.0, (name, report[name], target)
        if name.endswith('_1') and TARGETS.get(base_of(name), (1,))[0] > 1:
            alias = OUT / f'{base_of(name)}.ogg'
            if not alias.exists() or alias.read_bytes() != path.read_bytes():
                shutil.copyfile(path, alias)
            record(base_of(name), alias)
    # Re-read just before writing and merge only this builder's rows, so edits other tools made meanwhile survive.
    fresh = json.loads(manifest_path.read_text())
    fresh.update({k: manifest[k] for k in report})
    manifest_path.write_text(json.dumps(fresh, indent=1) + '\n')
    fresh = json.loads(audit_path.read_text())
    fresh['files'].update({f'game/assets/v2/audio/{k}.ogg': audit['files'][f'game/assets/v2/audio/{k}.ogg'] for k in report})
    audit_path.write_text(json.dumps(fresh, indent=2, sort_keys=True) + '\n')
    qa = ROOT / 'build/b93/audio'
    qa.mkdir(parents=True, exist_ok=True)
    (qa / 'render.json').write_text(json.dumps(report, indent=2) + '\n')


if __name__ == '__main__':
    main()
