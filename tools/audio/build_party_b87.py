#!/usr/bin/env python3
"""Deterministic original racing and blaster cues; 48 kHz / mono Vorbis 64 kbps. --write required."""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import srs_write_gate
from standardize_b78 import measure, probe

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'game/assets/v2/audio'
SR = 48000


def chime(notes, step=.075, duration=.8):
    t = np.arange(round(duration * SR)) / SR
    y = np.zeros_like(t)
    for i, frequency in enumerate(notes):
        u = t - i * step
        age = np.maximum(u, 0)
        envelope = np.where(u >= 0, np.minimum(age / .012, 1) * np.exp(-age / .13), 0)
        y += (np.sin(2 * np.pi * frequency * u) + .12 * np.sin(2 * np.pi * frequency * 2 * u)) * envelope
    return y


def sweep(start, end, duration=.65, seed=8701, impact=False):
    t = np.arange(round(duration * SR)) / SR
    rng = np.random.default_rng(seed)
    noise = rng.normal(0, 1, len(t))
    f = np.fft.rfftfreq(len(t), 1 / SR)
    noise = np.fft.irfft(np.fft.rfft(noise) * np.exp(-(f / 1400) ** 4), n=len(t))
    phase = 2 * np.pi * (start * t + (end - start) * t ** 2 / (2 * duration))
    envelope = np.sin(np.pi * np.minimum(t / duration, 1)) ** 2 * np.exp(-t / (.12 if impact else .4))
    return (np.sin(phase) + noise * (.85 if impact else .25)) * envelope


def main():
    srs_write_gate.require('original Greenville Cup and Bounce Blasters cues and their manifest/audit entries')
    cues = {
        'party_blaster_pew': (sweep(880, 140, duration=.55, seed=8704), -23),
        'party_race_boost': (sweep(160, 580) + chime([392, 523.25], .09, .65) * .25, -24),
        'party_race_launch': (sweep(420, 170, seed=8702), -25),
        'party_race_hit': (sweep(160, 75, seed=8703, impact=True), -23),
        'party_race_guard': (chime([523.25, 783.99, 1046.5], .045, .8), -25),
        'party_race_pickup': (chime([392, 523.25, 659.25], .06, .8), -25),
        'party_race_lap': (chime([523.25, 659.25, 783.99, 1046.5], .10, 1.15), -23),
    }
    manifest_path = OUT / 'manifest.json'
    manifest = json.loads(manifest_path.read_text())
    audit_path = ROOT / 'docs/audio-b78-profile.json'
    audit = json.loads(audit_path.read_text())
    report = {}
    for name, (y, target) in cues.items():
        y -= y.mean()
        y *= .2 / max(float(np.max(np.abs(y))), 1e-9)
        fade = min(480, len(y) // 10)
        y[:fade] *= np.linspace(0, 1, fade)
        y[-fade:] *= np.linspace(1, 0, fade)
        path = OUT / (name + '.ogg')

        def encode(samples):
            subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', '-map_metadata', '-1', '-c:a', 'libvorbis', '-b:a', '64000', '-metadata', 'SRS_AUDIO_PROFILE=b78', str(path)], input=samples.astype('<f4').tobytes(), check=True)

        encode(y)
        levels = measure(path)
        gain = min(target - levels['lufs'], -7 - levels['true_peak_dbfs'])
        encode(y * 10 ** (gain / 20))
        info, levels = probe(path), measure(path)
        assert info['sample_rate'] == SR and info['nominal_bitrate'] == 64000
        assert levels['true_peak_dbfs'] < -6.5 and abs(levels['lufs'] - target) < .8, (name, levels)
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        source = 'Original deterministic b87 racing cue; tools/audio/build_party_b87.py'
        manifest[name] = dict(source=source, ch=1, secs=info['duration'], lufs=levels['lufs'], tp=levels['true_peak_dbfs'], gain_db=0.0, loop=False)
        audit['files'][path.relative_to(ROOT).as_posix()] = dict(source='tools/audio/build_party_b87.py', sha256=digest, **info, **levels)
        report[name] = dict(sha256=digest, **info, **levels)
        print(name, levels, flush=True)
    manifest_path.write_text(json.dumps(manifest, indent=1) + '\n')
    audit_path.write_text(json.dumps(audit, indent=2, sort_keys=True) + '\n')
    destination = ROOT / 'build/b87-qa/racing-audio.json'
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(report, indent=2) + '\n')


if __name__ == '__main__':
    main()
