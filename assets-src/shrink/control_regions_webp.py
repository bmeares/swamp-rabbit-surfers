#!/usr/bin/env python3
"""Build 4 size pass, lossless: game/data/control_4m_regions.webp.bin = control_4m_regions.bin (SRC1) with every region's
zlib'd 256x256 uint32 control map replaced by a lossless WebP of the same bytes (RGBA8, one pixel per uint32); layout
b"SRW1" + the SRC1 header + the same records (blob = WebP).  16.4 -> ~9.4 MB of blobs.  terrain.gd _ctl_blob decodes the
WebP (Image.load_webp_from_buffer) and hands back the zlib blob the rest of the code expects.  The SRC1 file stays the source
of truth (tools/osm write_control_regions, web/build_stage.py); export presets exclude it.  Re-run after regenerating it.
Usage: python3 assets-src/shrink/control_regions_webp.py"""
import io, os, struct, zlib
import numpy as np
from PIL import Image
root = os.environ.get("SRS_GAME") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game")
src = open(os.path.join(root, "data", "control_4m_regions.bin"), "rb").read()
assert src[:4] == b"SRC1"
rs, fs, cnt = struct.unpack("<III", src[4:16])
k = rs // fs + 1
out = bytearray(b"SRW1") + src[4:16]
pos = 16
for _ in range(cnt):
    x, y, ln = struct.unpack("<iiI", src[pos:pos + 12]); pos += 12
    blob = src[pos:pos + ln]; pos += ln
    ids = src[pos:pos + k * k]; pos += k * k
    raw = zlib.decompress(blob)
    assert len(raw) == rs * rs * 4
    a = np.frombuffer(raw, np.uint8).reshape(rs, rs, 4)
    b = io.BytesIO()
    Image.fromarray(np.ascontiguousarray(a), "RGBA").save(b, "WEBP", lossless=True, quality=100, method=6, exact=True)
    d = b.getvalue()
    assert np.array_equal(np.array(Image.open(io.BytesIO(d)).convert("RGBA")), a)
    out += struct.pack("<iiI", x, y, len(d)) + d + ids
assert pos == len(src)
open(os.path.join(root, "data", "control_4m_regions.webp.bin"), "wb").write(bytes(out))
print("control_4m_regions.webp.bin %.2f MB (control_4m_regions.bin %.2f MB)" % (len(out) / 1e6, len(src) / 1e6))
