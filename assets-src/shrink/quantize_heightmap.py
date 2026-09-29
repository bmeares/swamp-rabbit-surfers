#!/usr/bin/env python3
"""Build 4 size pass: game/data/heightmap_4m.bin (a zlib stream of little-endian uint16 heights, 4578 x 5549, 5.9 mm per
step) with the low bits rounded off (--bits N, default 3: 35.8 MB -> ~18 MB, largest height change 2.4 cm; the Android stage uses 4: ~13.5 MB, 4.7 cm) (LiDAR noise; the terrain is
bilinear at 4 m).  Same file format, the loaders are untouched.  Regenerate from tools/osm/osm_to_world.py, then rerun this.
Idempotent: a file whose low bits are already clear is left alone.   SRS_GAME=... points at another project copy."""
import os, zlib
import numpy as np
import sys
BITS = int(sys.argv[sys.argv.index("--bits") + 1]) if "--bits" in sys.argv else 3
root = os.environ.get("SRS_GAME") or os.path.join(os.path.dirname(__file__), "..", "..", "game")
p = os.path.join(root, "data", "heightmap_4m.bin")
raw = zlib.decompress(open(p, "rb").read())
a = np.frombuffer(raw, "<u2")
if not (a & ((1 << BITS) - 1)).any():
    print("already quantized"); raise SystemExit
before = os.path.getsize(p)
q = (((a.astype(np.uint32) + (1 << (BITS - 1))) >> BITS) << BITS).clip(0, 65535 - (1 << BITS) + 1).astype("<u2")
open(p + ".tmp", "wb").write(zlib.compress(q.tobytes(), 9))
os.replace(p + ".tmp", p)
print("heightmap_4m.bin %.1f MB -> %.1f MB, max change %.3f m" % (before / 1e6, os.path.getsize(p) / 1e6, np.abs(q.astype(np.int32) - a.astype(np.int32)).max() * 388.925 / 65535))
