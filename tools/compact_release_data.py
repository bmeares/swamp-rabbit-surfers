"""Lossless desktop-only storage for the release copy. Never edit the source bakes."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import zipfile

from bake_city_tile_seed import pack_file, pack_index

DATASETS = ("search_index.json", "story_routes.json")
LIMIT = 8 * 1024 * 1024  # game/packed_json.gd


def _tiles(path: Path, quality: str) -> tuple[dict, dict]:
    manifest = json.loads(path.with_suffix(".json").read_bytes())
    if manifest["quality"] != quality or manifest["schema"] != 1:
        raise ValueError(f"Expected the original {quality} tile bake")
    with path.open("rb") as source:
        if hashlib.file_digest(source, "sha256").hexdigest() != manifest["archive_sha256"]:
            raise ValueError(f"Stale {quality} tile archive")
    with zipfile.ZipFile(path) as archive:
        entries = manifest["entries"]
        if len(archive.namelist()) != len(entries) or set(archive.namelist()) != set(entries):
            raise ValueError(f"Wrong {quality} tile inventory")
        payloads = {name: archive.read(name) for name in entries}
    for name, data in payloads.items():
        item = entries[name]
        if len(data) != item["bytes"] or hashlib.sha256(data).hexdigest() != item["sha256"]:
            raise ValueError(f"Invalid {quality} tile {name}")
    return manifest, payloads


def _share_tiles(folder: Path) -> int:
    # Preserve Ultra verbatim (including for old-to-new copy patches). High can
    # borrow only identically named, byte-for-byte equal verified members.
    path = folder / "city_tiles_high.bin"
    _, ultra = _tiles(folder / "city_tiles.bin", "Ultra")
    high, payloads = _tiles(path, "High")
    shared = sorted(name for name, data in payloads.items() if ultra.get(name) == data)
    if not shared:
        return 0
    metadata = path.with_suffix(".json")
    before = path.stat().st_size + metadata.stat().st_size
    with zipfile.ZipFile(path, "w") as archive:
        for name in sorted(payloads.keys() - set(shared)):
            archive.writestr(zipfile.ZipInfo(name), payloads[name])
    high.update(schema=2, shared_entries=shared, archive_sha256=hashlib.sha256(path.read_bytes()).hexdigest())
    metadata.write_text(json.dumps(high, indent=2) + "\n")
    return before - path.stat().st_size - metadata.stat().st_size


def stage_desktop(source: Path, destination: Path):
    """Make a disposable project. Android uses its own ZIP compression and skips city tiles."""
    try:
        from compression import zstd
    except ImportError:  # Python < 3.14
        import zstandard as zstd

    if destination.exists():
        raise FileExistsError(destination)
    subprocess.run(["cp", "-a", "--reflink=auto", source, destination], check=True)
    data = destination / "data"
    saved = 0
    for name in DATASETS:
        path = data / name
        raw = path.read_bytes()
        if not 0 < len(raw) <= LIMIT:
            raise ValueError(f"Invalid size for {name}")
        packed = zstd.compress(raw, level=19)
        if len(packed) > LIMIT or zstd.decompress(packed) != raw:
            raise ValueError(f"Failed to compress {name}")
        # Prefix the exact size for Godot's bounded, single-allocation decoder.
        (data / (name + ".bin")).write_bytes(len(raw).to_bytes(4, "little") + packed)
        path.unlink()
        saved += len(raw) - len(packed) - 4
    tiles = _share_tiles(data / "performance")
    print(f"DESKTOP_DATA saved {saved} JSON bytes, {tiles} shared city tile bytes", flush=True)


def check_desktop_pack(project: Path, pack: Path):
    index = pack_index(pack)
    for name in DATASETS:
        assert "data/" + name not in index, f"Redundant {name} in {pack}"
    paths = ["data/" + name + ".bin" for name in DATASETS]
    paths += [f"data/performance/city_tiles{tier}.{ext}" for tier in ("", "_high") for ext in ("json", "bin")]
    for name in paths:
        if pack_file(pack, index, name) != (project / name).read_bytes():
            raise ValueError(f"Stale {name} in {pack}")


def stage_linux_seed(linux: Path):
    """Index the full PCK before build_small_launchers copies it to linux-content.pck."""
    steam = linux / "Steam"
    folder = steam / "pipeline_cache"
    # Remove any old loose seed left in a resumed build directory.
    if folder.exists():
        shutil.rmtree(folder)
    helper = steam / "seed_pipelines.py"
    helper.unlink(missing_ok=True)
    pack = linux / "swamp_rabbit_surfers.pck"
    index = pack_index(pack)
    prefix = "data/deck_graphics/"
    if not any(name.startswith(prefix) for name in index):
        return
    manifest = json.loads(pack_file(pack, index, prefix + "manifest.json"))
    pipeline, = manifest["entries"]
    shaders = manifest["shaders"]
    files = {}
    for key, name, expected in (("manifest.json", "manifest.json", None),
                                (pipeline["file"], "pipelines.bin", pipeline["compressed_sha256"]),
                                (shaders["file"], "shaders.bin", shaders["sha256"])):
        digest = hashlib.sha256(pack_file(pack, index, prefix + name)).hexdigest()
        if (expected is not None and digest != expected) or key in files:
            raise ValueError(f"Invalid graphics cache in {pack}: {name}")
        files[key] = [*index[prefix + name][:2], digest]
    with pack.open("rb") as source:
        book = {"sha256": hashlib.file_digest(source, "sha256").hexdigest(),
                "bytes": pack.stat().st_size, "files": files}
    folder.mkdir(parents=True)
    (folder / "pack.json").write_text(json.dumps(book, sort_keys=True) + "\n")
    shutil.copy2(Path(__file__).parent / "steamdeck/seed_pipelines.py", helper)
