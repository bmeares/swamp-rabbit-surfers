#!/usr/bin/env python3
"""Select world textures for Godot 4.8 mip streaming; leave UI and icons resident."""
from pathlib import Path
import re
import srs_write_gate
srs_write_gate.require("world texture importer settings")
ROOT = Path(__file__).resolve().parents[1]
paths = list((ROOT/'game/assets/v2/foliage').glob('*impostor*.png.import'))
paths += [ROOT/'game/assets/v2/sky/cloud_deck.png.import', ROOT/'game/assets/v3/textures/surface_atlas.png.import']
for path in paths:
    text = path.read_text()
    text = text.replace('importer="texture"', 'importer="streamed_texture_2d"').replace('type="CompressedTexture2D"', 'type="StreamedTexture2D"')
    # Preserve source/UID; Godot regenerates destinations and native compression variants.
    head = text.split('[params]', 1)[0]
    text = head + '[params]\n\ncompress/high_quality=false\ncompress/hdr_compression=1\ncompress/normal_map=%d\ncompress/channel_pack=0\nroughness/mode=0\nroughness/src_normal=""\nstreaming/min_lod_override=0\nstreaming/max_lod_override=0\n' % (1 if '_normal' in path.name else 2)
    if path.read_text() != text:
        path.write_text(text)
print('STREAMING configured',len(paths),'world textures; UI imports unchanged')
