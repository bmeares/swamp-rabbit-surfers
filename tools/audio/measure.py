"""Measurements shared by check_audio.py, import_field.py and synth.py (48 kHz float arrays, (n,) or (n, ch)).

tonal(x): the most sustained narrowband peak 100 Hz - 12 kHz, (dB above the local 1/3-octave mean, Hz). For every 8192-point
  STFT frame and bin: level minus the mean level of the bins within +-1/3 octave, counted only where the bin is
  within 40 dB of the frame's loudest; per bin the MEDIAN over frames, so a bell strike or a bird phrase does not
  count but a hum, a whine or a chorus of identical pure chirps does. Broadband noise reads ~5 dB.
crackle(x): impulsiveness of the band above 3 kHz: the share of (non-silent) 1 ms windows whose peak is more than
  6x the RMS of the surrounding 50 ms, per mille (Gaussian noise and smooth grains: ~0; clicks, impulse crackle: tens).
seam(x): loop wrap discontinuity vs the biggest sample step in the last/first 512 samples.
"""
import numpy as np
from scipy import signal

SR = 48000

def mono(x):
    x = np.asarray(x, dtype=np.float64)
    return x.mean(1) if x.ndim > 1 else x

def tonal(x):
    m = mono(x)
    if len(m) < SR:
        m = np.concatenate([m, np.zeros(SR - len(m))])
    f, _, S = signal.stft(m, SR, nperseg=8192, noverlap=4096)
    L = 10 * np.log10(np.abs(S) ** 2 + 1e-20)
    lo = np.searchsorted(f, f / 2 ** (1 / 3))
    hi = np.minimum(np.maximum(np.searchsorted(f, f * 2 ** (1 / 3)), lo + 9), len(f))
    cs = np.concatenate([np.zeros((1, L.shape[1])), np.cumsum(L, 0)])
    d = L - (cs[hi] - cs[lo]) / (hi - lo)[:, None]
    d = np.where(L > L.max(0, keepdims=True) - 40, d, -30)
    sel = (f > 100) & (f < 12000)  # above 12 kHz: codec cut-off edges, not an audible ring
    sus = np.median(d[sel], axis=1)
    i = int(np.argmax(sus))
    return float(sus[i]), float(f[sel][i])

_HP = signal.butter(4, 3000, "hp", fs=SR, output="sos")

def crackle(x):
    h = signal.sosfilt(_HP, mono(x))
    w = SR // 1000
    h = h[:len(h) // w * w]
    ms = (h ** 2).reshape(-1, w).mean(1)  # per 1 ms
    k = 50
    cs = np.concatenate([[0.0], np.cumsum(ms)])
    i = np.arange(len(ms))
    lo, hi = np.maximum(i - k // 2, 0), np.minimum(i + k // 2 + 1, len(ms))
    loc = np.sqrt((cs[hi] - cs[lo]) / (hi - lo)) + 1e-9  # RMS of the surrounding 50 ms
    pk = np.abs(h).reshape(-1, w).max(1)
    live = loc > np.sqrt((h ** 2).mean()) * 0.05  # ignore silence
    return float(1000 * ((pk > 6 * loc) & live).sum() / max(live.sum(), 1))

def seam(x):
    x = np.atleast_2d(np.asarray(x, dtype=np.float64).T).T
    e = np.concatenate([x[-512:], x[:512]])
    return float(np.abs(x[0] - x[-1]).max()), float(np.abs(np.diff(e, axis=0)).max())
