#!/usr/bin/env python3
"""Build 4 size pass, lossless: game/data/heightmap_4m.rgba.bin = the heightmap's float16 bytes stored as a lossless WebP
(two samples per RGBA pixel), which Godot decodes natively (Image.load_webp_from_buffer) into the identical bytes
terrain.gd reads from heightmap_4m.bin (zlib).  33.3 MB (zopfli zlib) -> ~18.5 MB.  Rounding low mantissa bits on top would
only save 2-5 MB more at up to 25-50 cm error on hilltops, and shifts the sidewalk conform (T-junction healing tolerance
0.04 m in world_builder._walk_conform_arrays), so the data stays bit-exact.
The .bin stays the source of truth for tools; the export presets exclude it, terrain.gd prefers the .rgba.bin.
Re-run after every heightmap regeneration.   Usage: python3 assets-src/shrink/heightmap_webp.py"""
import io, json, os, zlib
import numpy as np
from PIL import Image
root = os.environ.get("SRS_GAME") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game")
meta = json.load(open(os.path.join(root, "data", "heightmap_4m.json")))
W, H = int(meta["cols"]), int(meta["rows"])
assert W % 2 == 0, "two samples per pixel needs an even width"
raw = zlib.decompress(open(os.path.join(root, "data", "heightmap_4m.bin"), "rb").read())
assert len(raw) == int(meta["bytes"]) == W * H * 2
a = np.frombuffer(raw, np.uint8).reshape(H, W // 2, 4)
b = io.BytesIO()
Image.fromarray(np.ascontiguousarray(a), "RGBA").save(b, "WEBP", lossless=True, quality=100, method=6, exact=True)
d = b.getvalue()
back = np.array(Image.open(io.BytesIO(d)).convert("RGBA"))
assert np.array_equal(back, a), "webp round trip is not exact"
out = os.path.join(root, "data", "heightmap_4m.rgba.bin")
open(out, "wb").write(d)
print("heightmap_4m.rgba.bin %.2f MB (heightmap_4m.bin %.2f MB)" % (len(d) / 1e6, os.path.getsize(os.path.join(root, "data", "heightmap_4m.bin")) / 1e6))
