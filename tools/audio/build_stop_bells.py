#!/usr/bin/env python3
"""The bell at Furman Lake, one strike on C5: game/content/stops/bell.ogg. content/stops/bells.gd plays it at other speeds
for the other notes. Pure synthesis with numpy, no recordings.   Run: python tools/audio/build_stop_bells.py"""
from pathlib import Path
import subprocess
import numpy as np
OUT = Path(__file__).resolve().parents[2] / 'game/content/stops/bell.ogg'
SR, C5 = 44100, 523.25
t = np.arange(int(2.6 * SR)) / SR
# hum, prime, tierce, quint, nominal and two high partials of a small hand bell; the high ones are gone first
y = sum(a * np.sin(2 * np.pi * C5 * r * t + p) * np.exp(-t / d) for r, a, d, p in
        [(.5, .20, 1.1, 0), (1, 1, .85, 0), (1.003, .35, .80, 1), (2.0, .42, .42, 0), (3.01, .16, .20, .4), (4.17, .10, .11, 0), (5.43, .05, .06, 0)])
y *= 1 - np.exp(-t / .0022)
y[-4000:] *= np.linspace(1, 0, 4000)
y *= 10 ** (-6 / 20) / np.abs(y).max()
subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', '-map_metadata', '-1', '-fflags', '+bitexact',
                '-flags:a', '+bitexact', '-c:a', 'libvorbis', '-q:a', '3', str(OUT)], input=y.astype('<f4').tobytes(), check=True)
print(OUT, OUT.stat().st_size)
