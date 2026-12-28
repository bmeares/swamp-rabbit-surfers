"""Verify the actual cottage masters, including the join across a complete loop."""
import hashlib
import json
from pathlib import Path
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools/audio"))
import music_astra as mixer

MUSIC = ROOT / "game/assets/v2/audio/music_b40"
ALBUM = json.loads((MUSIC / "manifest.json").read_text())
for key, seconds in {"five_flowers": 150, "river_windows": 160}.items():
    assert key in ALBUM, f"No album entry for {key}"
    entry = ALBUM[key]
    target = MUSIC / (key + ".ogg")
    assert entry["sha256"] == hashlib.sha256(target.read_bytes()).hexdigest()
    x = mixer.decode(target).astype(float)
    assert x.shape == (mixer.SR * seconds, 2), x.shape
    level = mixer.S.lufs(x)
    peak = max(mixer.S.true_peak_db(x[max(0, i - 256):i + 12 * mixer.SR + 256])
               for i in range(0, len(x), 12 * mixer.SR))
    step = abs(x[0] - x[-1]).max()
    natural = np.percentile(abs(np.diff(x[:mixer.SR], axis=0)), 99)
    assert abs(entry["secs"] - seconds) < .001
    assert abs(level - entry["lufs"]) < .1 and peak < -2, (level, peak)
    assert step < max(.0003, natural), (step, natural)
    assert np.max(abs(x[0] - x[-1])) < .01
    # The quietest two seconds should still carry music on a loop.
    blocks = x.reshape(-1, mixer.SR * 2, 2)
    assert np.min(np.mean(blocks ** 2, axis=(1, 2))) > 1e-6
    print(f"{entry['title']}  {seconds}s  {level:.2f} LUFS  {peak:.2f} dBTP  join {20*np.log10(max(step,1e-9)):.1f} dB")
