#!/usr/bin/env python3
"""Verify the exported platform's menu textures against its staging imports."""
import hashlib
from pathlib import Path
import sys
import zipfile

from bake_city_tile_seed import pack_index
from check_pack_required import LOADING_ART, check_menu_assets, imported_sources

project, pack = map(Path, sys.argv[1:3])
sources = imported_sources(project)
if pack.suffix == ".apk":
    with zipfile.ZipFile(pack) as archive:
        entries = {name.removeprefix("assets/") for name in archive.namelist() if name.startswith("assets/")}
        digests = {path: hashlib.md5(archive.read("assets/" + path)).hexdigest()
                   for path in entries if sources.get(path) in LOADING_ART}
else:
    index = pack_index(pack)
    entries = set(index)
    digests = {path: index[path][2] for path in entries if sources.get(path) in LOADING_ART}
check_menu_assets({sources.get(path, path) for path in entries})
assert {sources[path] for path in digests} == LOADING_ART, "Missing current loading texture imports"
for path, digest in digests.items():
    assert hashlib.md5((project / path).read_bytes()).hexdigest() == digest, path
print("B9_ART_PACK PASS current loading imports match", pack)
