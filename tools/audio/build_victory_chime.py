#!/usr/bin/env python3
"""b95 victory chime: the happy tune that marks a won mission (owner: "Change the 'victory' sound effect to a
happy chime tune rather than the fireworks sound"). Explicit --write.

Run: uv run --with numpy --with scipy python tools/audio/build_victory_chime.py --write   (without --write: the plan only)
Pure deterministic synthesis, no samples, recordings or borrowed compositions: a rising glockenspiel / celesta
phrase in C major (C5 E5 G5 | A5 G5 | C6, then a soft C6-E6 dyad ringing out) over a quiet C major pad, about 2.2 s.
Warm, not shrill: celesta-like bars (fundamental, a soft octave, a faint 2.76x bell partial that dies in 40 ms),
a 3 ms felt-mallet attack, the top rolled off at 5.5 kHz. 48 kHz mono Vorbis at nominal 64 kbps,
SRS_AUDIO_PROFILE=b78 (tools/audio/standardize_b78.py --check), loudness-matched to -22.5 LUFS (the Party
fanfares' range) with true peak under -7 dBFS; manifest gain 0 dB.
Writes: game/assets/v2/audio/victory_chime.ogg, its manifest.json entry, its docs/audio-b78-profile.json audit row,
and build/b95/small/victory_chime.json. An unchanged render keeps the existing .ogg (decoded audio compared).
Used by Audio.play_event("victory_chime"): content.gd at a mission's last objective (the victory card), and the
chapter / district celebrations that used to fire fireworks_burst (fireworks stay for real festival fireworks).
"""
from pathlib import Path
import hashlib, json, subprocess, sys
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import srs_write_gate
import sampler as S
from standardize_b78 import measure, probe

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'game/assets/v2/audio'
SR = 48000
NAME = 'victory_chime'
SECS = 2.25
TARGET_LUFS = -22.5
PEAK_CEILING = -7.0
TOP_ROLLOFF = 5500.0
SOURCE = 'Original b95 synthesis; tools/audio/build_victory_chime.py; no samples'

C4, E4, G4 = 261.63, 329.63, 392.00
C5, E5, G5, A5 = 523.25, 659.26, 783.99, 880.00
C6, E6 = 1046.50, 1318.51
# (start s, Hz, ring s, level): the rising phrase, then the final dyad
PHRASE = [(0.00, C5, .55, .80), (0.11, E5, .55, .80), (0.22, G5, .60, .85),
          (0.38, A5, .45, .70), (0.49, G5, .55, .75),
          (0.66, C6, 1.50, 1.00), (0.66, E6, 1.40, .45)]


def lowpass(y, hi, order=4):
    f = np.fft.rfftfreq(len(y), 1 / SR)
    return np.fft.irfft(np.fft.rfft(y) / np.sqrt(1 + (f / hi) ** (2 * order)), len(y))


def highpass(y, lo, order=2):
    f = np.maximum(np.fft.rfftfreq(len(y), 1 / SR), 1.0)
    return np.fft.irfft(np.fft.rfft(y) / np.sqrt(1 + (lo / f) ** (2 * order)), len(y))


def bar(t, f, start, ring, level):
    """A celesta / glockenspiel bar: soft attack, mostly fundamental, a faint inharmonic strike partial."""
    u = t - start
    on = u >= 0
    u = np.where(on, u, 0.0)
    attack = np.minimum(u / .003, 1.0)
    y = (np.sin(2 * np.pi * f * u) * np.exp(-u / (ring * .42))
         + .22 * np.sin(2 * np.pi * 2 * f * u) * np.exp(-u / (ring * .18))
         + .07 * np.sin(2 * np.pi * 2.76 * f * u) * np.exp(-u / .04))
    return np.where(on, y * attack * level, 0.0)


def pad(t, start, secs):
    """A quiet C major pad that swells under the phrase and fades with the last bar."""
    u = t - start
    env = np.clip(u / .35, 0, 1) * np.clip((secs - u) / (secs * .6), 0, 1)
    env = np.where(u >= 0, np.sin(env * np.pi / 2) ** 2, 0.0)
    y = sum(np.sin(2 * np.pi * f * t) + .15 * np.sin(4 * np.pi * f * t) for f in (C4, E4, G4)) / 3
    return y * env


def render():
    t = np.arange(int(SECS * SR)) / SR
    y = sum(bar(t, f, at, ring, lv) for at, f, ring, lv in PHRASE)
    y = y + .16 * pad(t, .15, SECS - .2)
    return y


def master(y):
    y = lowpass(np.asarray(y, dtype=np.float64), TOP_ROLLOFF)
    y = highpass(y, 60.0)
    y -= y.mean()
    fade_in, fade_out = 48, int(.25 * SR)
    y[:fade_in] *= np.linspace(0, 1, fade_in)
    y[-fade_out:] *= np.linspace(1, 0, fade_out) ** 2
    y *= 10 ** ((TARGET_LUFS - S.lufs(y)) / 20)
    y *= min(1.0, 10 ** ((PEAK_CEILING - S.true_peak_db(y)) / 20))
    return y


def decoded(path):
    return subprocess.run(['ffmpeg', '-v', 'error', '-i', str(path), '-f', 'f32le', '-'], capture_output=True, check=True).stdout


def encode(path, y):
    tmp = path.with_suffix('.tmp.ogg')
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-',
                    '-map_metadata', '-1', '-c:a', 'libvorbis', '-b:a', '64000', '-metadata', 'SRS_AUDIO_PROFILE=b78',
                    str(tmp)], input=y.astype('<f4').tobytes(), check=True)
    if path.exists() and decoded(path) == decoded(tmp):
        tmp.unlink()
        return False
    tmp.replace(path)
    return True


def main():
    pcm = master(render())
    print(NAME, 'plan:', round(len(pcm) / SR, 3), 's, LUFS', round(S.lufs(pcm), 2), 'TP', round(S.true_peak_db(pcm), 2))
    srs_write_gate.require('victory_chime.ogg with its manifest and audit entries')
    path = OUT / f'{NAME}.ogg'
    changed = encode(path, pcm)
    info, levels = probe(path), measure(path)
    data = S.decode(str(path)).astype(np.float64).sum(1) / np.sqrt(2)   # mono upmixed at -3 dB a side: fold back
    lu, tp = round(S.lufs(data), 2), round(S.true_peak_db(data), 2)
    assert info['sample_rate'] == SR and info['nominal_bitrate'] == 64000 and info['channels'] == 1 and info['profile'] == 'b78', info
    assert tp < -6.2 and abs(lu - TARGET_LUFS) < 1.0 and 1.5 <= info['duration'] <= 2.5, (lu, tp, info)
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    entry = dict(ch=1, secs=round(info['duration'], 3), lufs=lu, tp=tp, gain_db=0.0, loop=False, source=SOURCE)
    # Re-read just before writing and touch only this cue's rows, so other tools' edits meanwhile survive.
    mpath = OUT / 'manifest.json'
    man = json.loads(mpath.read_text())
    man[NAME] = entry
    mpath.write_text(json.dumps(man, indent=1) + '\n')
    apath = ROOT / 'docs/audio-b78-profile.json'
    audit = json.loads(apath.read_text())
    audit['files'][f'game/assets/v2/audio/{NAME}.ogg'] = dict(source='tools/audio/build_victory_chime.py', sha256=digest, **info,
                                                              lufs=lu, true_peak_dbfs=tp, ffmpeg_lufs=levels['lufs'])
    apath.write_text(json.dumps(audit, indent=2, sort_keys=True) + '\n')
    qa = ROOT / 'build/b95/small'
    qa.mkdir(parents=True, exist_ok=True)
    notes = [dict(at=at, hz=f) for at, f, _, _ in PHRASE]
    (qa / f'{NAME}.json').write_text(json.dumps(dict(entry, sha256=digest, changed=changed, notes=notes), indent=2) + '\n')
    print(NAME, 'written' if changed else 'unchanged', entry)


if __name__ == '__main__':
    main()
