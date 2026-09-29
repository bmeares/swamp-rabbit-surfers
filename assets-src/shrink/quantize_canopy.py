#!/usr/bin/env python3
"""Build 4 size pass: game/data/canopy_8m.bin (zlib of RG8 = NLCD tree canopy %, land-cover class) with the canopy channel
rounded to a multiple of --step (default 5): 8.7 MB -> ~4.8 MB, mean change 1 % canopy (step 10, the Android stage: ~3.5 MB, 2.5 %) (NLCD itself is +-10 %; the forest density it drives is
a probability per 13 m cell).  Same format, loader untouched.  Regenerate with tools/osm canopy_raster, then rerun this.
Idempotent.   SRS_GAME=... for another project copy."""
import os, zlib
import numpy as np
import sys
STEP = int(sys.argv[sys.argv.index("--step") + 1]) if "--step" in sys.argv else 5
root = os.environ.get("SRS_GAME") or os.path.join(os.path.dirname(__file__), "..", "..", "game")
p = os.path.join(root, "data", "canopy_8m.bin")
raw = zlib.decompress(open(p, "rb").read())
a = np.frombuffer(raw, np.uint8).copy().reshape(-1, 2)
if not (a[:, 0].astype(int) % STEP).any():
    print("already quantized"); raise SystemExit
before = os.path.getsize(p)
a[:, 0] = np.minimum(((a[:, 0].astype(int) + STEP // 2) // STEP) * STEP, 100).astype(np.uint8)
open(p + ".tmp", "wb").write(zlib.compress(a.tobytes(), 9))
os.replace(p + ".tmp", p)
print("canopy_8m.bin %.1f MB -> %.1f MB" % (before / 1e6, os.path.getsize(p) / 1e6))
