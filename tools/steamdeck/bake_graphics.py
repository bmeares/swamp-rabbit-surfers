"""Package a finished, isolated Deck run for launch.sh and for the game itself. No player data is copied.

launch.sh uses assets-src/cache/steamdeck on a fresh install (seed_pipelines.py). An update inside the game only brings a
new content pack, so the same files also go into game/data/deck_graphics (--game), where world/deck_graphics.gd finds them.
Run the candidate build on a Deck at Ultra with an empty XDG_DATA_HOME, see everything once, then package that folder.
"""
import argparse
import gzip
import hashlib
import json
from pathlib import Path
import tempfile
import zipfile

import seed_pipelines as installer


def digest(data):
    return hashlib.sha256(data).hexdigest()


def bake(source, destination, engine, game=None):
    pipeline, = (source / "vulkan").glob("pipelines.forward_plus.*.cache")
    data = pipeline.read_bytes()
    device = installer.cache_header(data)
    compressed = gzip.compress(data, compresslevel=6, mtime=0)
    entry = dict(device, renderer="forward_plus", file="seed.cache.gz", target=pipeline.name,
                 bytes=len(data), sha256=digest(data), compressed_sha256=digest(compressed))
    with tempfile.TemporaryDirectory() as temporary:
        stage = Path(temporary)
        (stage / entry["file"]).write_bytes(compressed)
        shaders = {}
        archive = stage / "shaders.zip"
        root = source / "shader_cache"
        with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as out:
            for file in sorted(root.glob("*/*/*.vulkan.cache")):
                name = file.relative_to(root).as_posix()
                shader = file.read_bytes()
                installer._shader_header(shader)
                shaders[name] = {"bytes": len(shader), "sha256": digest(shader)}
                out.writestr(zipfile.ZipInfo(name), shader, compress_type=zipfile.ZIP_DEFLATED)
        manifest = {"schema": 1, "engine": engine, "entries": [entry],
                    "shaders": {"file": archive.name, "sha256": digest(archive.read_bytes()), "entries": shaders}}
        (stage / "manifest.json").write_text(json.dumps(manifest, separators=(",", ":")) + "\n")
        result = installer.seed(stage, stage / "test", engine, "forward_plus", [device])
        if not result.startswith("installed matching graphics cache"):
            raise ValueError(result)
        destination.mkdir(parents=True, exist_ok=True)
        for name in (archive.name, entry["file"], "manifest.json"):
            (destination / name).write_bytes((stage / name).read_bytes())
        if game:  # *.json and *.bin are what the export takes along
            game.mkdir(parents=True, exist_ok=True)
            for name, inside in ((archive.name, "shaders.bin"), (entry["file"], "pipelines.bin"), ("manifest.json", "manifest.json")):
                part = game / (inside + ".part")
                part.write_bytes((stage / name).read_bytes())
                part.replace(game / inside)
        print(engine, result, "shaders", len(shaders), "MB", round(archive.stat().st_size / 1e6, 1), "pipelines MB", round(len(data) / 1e6, 1),
              "packed", round(len(compressed) / 1e6, 1))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Isolated app data directory with vulkan and shader_cache")
    parser.add_argument("destination", type=Path)
    parser.add_argument("--engine", required=True, help="Exact --version of the binary from this run")
    parser.add_argument("--game", type=Path, help="also write game/data/deck_graphics")
    args = parser.parse_args()
    bake(args.source, args.destination, args.engine, args.game)
