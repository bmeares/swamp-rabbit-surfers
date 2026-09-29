#!/usr/bin/env python3
"""Build 4 size pass: lossless.  game/data/{heightmap_4m,canopy_8m,trees_aerial,terrain_tex}.bin are plain zlib streams that
Godot reads with decompress(bytes, DEFLATE); Zopfli produces a smaller stream that inflates to the identical bytes
(heightmap 35.8 -> 33.3 MB, canopy 4.8 -> 4.4 MB).  The decompressed data is checked byte for byte before a file is replaced.
Slow (about 2 minutes per 30 MB).  Idempotent-ish: a file is only replaced when the new stream is smaller.
Usage: python3 assets-src/shrink/recompress_data.py [names...]     (SRS_GAME=... for another project copy)"""
import os, sys, zlib
import zopfli.zlib as zz
root = os.environ.get("SRS_GAME") or os.path.join(os.path.dirname(__file__), "..", "..", "game")
names = sys.argv[1:] or ["heightmap_4m", "canopy_8m", "trees_aerial", "terrain_tex"]
for n in names:
    p = os.path.join(root, "data", n + ".bin")
    if not os.path.exists(p):
        continue
    b = open(p, "rb").read()
    try:
        raw = zlib.decompress(b)
    except zlib.error:
        print(n, "not a plain zlib stream, skipped"); continue
    z = zz.compress(raw, numiterations=3)
    assert zlib.decompress(z) == raw
    if len(z) < len(b):
        open(p + ".tmp", "wb").write(z); os.replace(p + ".tmp", p)
        print("%s %.2f MB -> %.2f MB" % (n, len(b) / 1e6, len(z) / 1e6))
    else:
        print(n, "no gain")
