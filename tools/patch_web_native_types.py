#!/usr/bin/env python3
"""Adapt guarded native-only APIs in the generated Web stage.

Web omits Terrain3D and RenderingDevice. Godot still parses unused code.
Native source remains unchanged; atomic replacement breaks staged hard links.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import tempfile
from typing import NamedTuple

ROOT = Path(__file__).resolve().parents[1]
RELATIVE = Path("world/terrain.gd")
FORMAT = "srs-web-native-types-v1"
NATIVE_LINE = "\tvar texture_assets: Array[Terrain3DTextureAsset] = []\n"
WEB_LINE = "\tvar texture_assets = []\n"
FUNCTION = "func _terrain3d():\n"
GUARD = 'var use_terrain3d := ClassDB.class_exists("Terrain3D") and not "--no-terrain3d" in OS.get_cmdline_user_args()\n'
FOLLOWING = '\tfor i in MATS.size():\n\t\tvar ta = ClassDB.instantiate("Terrain3DTextureAsset")\n'


class Variant(NamedTuple):
    relative: Path
    native: str
    web: str
    function: str
    guard: str
    following: str
    reason: str
    related: tuple[tuple[str, str], ...] = ()


TERRAIN = Variant(
    RELATIVE, NATIVE_LINE, WEB_LINE, FUNCTION, GUARD, FOLLOWING,
    "Web omits Terrain3D; parse its unused guarded branch without the native texture-asset array type.",
)
LAWN = Variant(
    Path("world/world_builder.gd"),
    "\tvar turf: Terrain3DTextureAsset = terrain.t3d.assets.get_texture(0)\n",
    "\tvar turf = terrain.t3d.assets.get_texture(0)\n",
    "func _edge_lawn(m: ShaderMaterial):\n",
    '\tif not terrain or not terrain.get("t3d") or not terrain.t3d.assets: return\n',
    "\tif turf and turf.albedo_texture:\n",
    "Remove the guarded Terrain3D lawn annotation and yield to the browser during cold city construction.",
)
DECK = Variant(
    Path("world/deck_graphics.gd"),
    "\tvar device := RenderingServer.get_rendering_device()\n",
    '\tvar device = RenderingServer.call("get_rendering_device") if RenderingServer.has_method("get_rendering_device") else null\n',
    "static func install() -> String:\n",
    '\tif str(book.get("engine", "")) != engine(): return "made for another engine"\n',
    '\tif device == null: return "no graphics device"\n',
    "WebGL lacks the RenderingDevice used for Steam Deck pipeline caches.",
    (("var driver := device.get_device_pipeline_cache_uuid()", "var driver: String = device.get_device_pipeline_cache_uuid()"),),
)
SNAPSHOT = Variant(
    Path("coop/snapshot.gd"),
    "\tif RenderingServer.get_rendering_device() == null:",
    '\tif not RenderingServer.has_method("get_rendering_device") or RenderingServer.call("get_rendering_device") == null:',
    "func _fetch():\n",
    "\t_here = false\n",
    "",  # trailing inline comment
    "Use the existing WebGL snapshot fallback when RenderingDevice is not compiled into Godot.",
    (("\tvar card := RenderingServer.get_rendering_device()\n", '\tvar card = RenderingServer.call("get_rendering_device")\n'),
     ("\tvar raw := RenderingServer.texture_get_rd_texture(texture)\n", '\tvar raw: RID = RenderingServer.call("texture_get_rd_texture", texture)\n')),
)
VARIANTS = {"": TERRAIN, "-lawn": LAWN, "-deck": DECK, "-snapshot": SNAPSHOT}

# Web never reads the native world cache. The cold build can otherwise keep
# the browser inside a single Wasm call for over a minute. Each of these
# helpers has exactly one caller. Preserve execution order across frame breaks.
BUILD_LOOPS = {
    "_cached_span": ("for bi in _fb_n():",),
    "_road_net": ("for r in road_records:",),
    "_junctions": ("for key in inc:",),
    "_buildings": ("for bi in list:", "for li in later.size():"),
    "_scatter": ("for poly in parks:", "for rd in w.roads:"),
    "_inventory_trees": ("for o in range(0, b.size(), 12):",),
    "_neighborhood_dressing": ("for r in w.roads:",),
    "_duke_lamps": ('for q in w.get("lamps", []):',),
    "_kerb_props": ("for e in _ways:",),
    "_parked_cars": ("for wi in ways.size():",),
    "_parked_lots": ("for lot: Dictionary in lots:",),
    "_furniture": ("for id in props:",),
    "_landmarks": ('for lm in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")) + _extra_lms:',),
}
YIELD_FRAME = "if async_boot and WebLaunch.frame_due(): await WebLaunch.next_frame()"


def web_build_steps(source: str) -> str:
    for method, loops in BUILD_LOOPS.items():
        source, calls = re.subn(rf"^(\t+)({method}\()", r"\1await \2", source, flags=re.M)
        function = f"\nfunc {method}("
        if calls != 1 or source.count(function) != 1:
            raise ValueError(f"review Web loading anchors for {method}")
        start = source.index(function)
        end = source.index("\nfunc ", start + 1)
        body = source[start:end]
        for loop in loops:
            anchor = "\n\t" + loop
            if body.count(anchor) != 1:
                raise ValueError(f"review Web loading anchors in {method}: {loop}")
            offset = body.index("\n", body.index(anchor) + len(anchor))
            body = body[:offset] + "\n\t\t" + YIELD_FRAME + body[offset:]
        source = source[:start] + body + source[end:]
    return source


def patched_source(source: str, variant: Variant = TERRAIN) -> str:
    """Accept only the known guarded branch and its related declarations."""
    if variant.web in source:
        raise ValueError(f"{variant.relative} already contains the Web-only type patch")
    anchor = variant.native + variant.following
    if any(source.count(part) != 1 for part in (anchor, variant.native, variant.function, variant.guard)):
        raise ValueError(f"{variant.relative} changed; review the Web native-type patch anchors")
    start = source.index(variant.function) + len(variant.function)
    end = source.find("\nfunc ", start)
    body = source[start:end if end >= 0 else len(source)]
    if anchor not in body or (variant != TERRAIN and variant.guard + anchor not in body):
        raise ValueError(f"{variant.relative} changed; native-type patch anchors left their guarded branch")
    for before, after in variant.related:
        if source.count(before) != 1 or after in source:
            raise ValueError(f"{variant.relative} changed; review the related Web native-type patch anchors")
        source = source.replace(before, after, 1)
    if variant == LAWN:
        source = web_build_steps(source)
    return source.replace(variant.native, variant.web, 1)


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _atomic_write(path: Path, data: bytes) -> None:
    # Replace the directory entry, never truncate: the target may be a
    # staged hard link, or an existing provenance file.
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as out:
            out.write(data)
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def apply_patch(source: Path, stage: Path, manifest: Path, *, check: bool = False, variant: Variant = TERRAIN) -> dict:
    target = stage / variant.relative
    if target.resolve() == source.resolve():
        raise ValueError("Web stage must not resolve to the native source file")
    if any(path.is_symlink() for path in (stage, target.parent, target)):
        raise ValueError("Web stage runtime path must not contain symlinks")
    protected = {source.resolve(), *((stage / spec.relative).resolve() for spec in VARIANTS.values())}
    if manifest.resolve() in protected or manifest.resolve().is_relative_to(ROOT / "game"):
        raise ValueError("Web provenance must not resolve to a source or stage file")
    original = source.read_bytes()
    expected = patched_source(original.decode("utf-8"), variant).encode("utf-8")
    current = target.read_bytes()
    if current not in (original, expected):
        raise ValueError("unexpected staged source; refresh the stage before applying its Web variant")
    record = {
        "format": FORMAT,
        "file": variant.relative.as_posix(),
        "source_sha256": sha256(original),
        "web_sha256": sha256(expected),
        "reason": variant.reason,
        "replacement": {"native": variant.native.rstrip("\n"), "web": variant.web.rstrip("\n")},
    }
    if variant.related:
        record["related"] = [{"native": a.rstrip("\n"), "web": b.rstrip("\n")} for a, b in variant.related]
    if variant == LAWN:
        record["browser_frame_breaks"] = {name: list(anchors) for name, anchors in BUILD_LOOPS.items()}
    if check:
        if current != expected:
            raise ValueError("staged source is missing its generated Web native-type patch")
        if json.loads(manifest.read_text()) != record:
            raise ValueError("Web native-type provenance does not match source and stage")
    else:
        if current != expected:
            _atomic_write(target, expected)
        serialized = (json.dumps(record, indent=2, sort_keys=True) + "\n").encode()
        if not manifest.is_file() or manifest.is_symlink() or manifest.read_bytes() != serialized:
            _atomic_write(manifest, serialized)
    if source.read_bytes() != original:
        raise ValueError("native source changed during Web staging")
    return record


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage", type=Path, required=True)
    parser.add_argument("--manifest", type=Path)
    parser.add_argument("--check", action="store_true", help="verify exact variant and provenance without writing")
    args = parser.parse_args()
    manifest = args.manifest or args.stage.parent / "web-native-types-patch.json"
    try:
        for suffix, variant in VARIANTS.items():
            # Minimal terrain-only probes omit the rest of the game.
            if suffix and not (args.stage / "project.godot").exists() and not (args.stage / variant.relative).exists():
                continue
            output = manifest.with_stem(manifest.stem + suffix)
            record = apply_patch(ROOT / "game" / variant.relative, args.stage, output,
                                 check=args.check, variant=variant)
            print(f"Web native-type patch: {record['web_sha256']} ({output})")
    except (OSError, ValueError, UnicodeError) as exc:
        parser.exit(1, f"Web native-type patch: {exc}\n")


if __name__ == "__main__":
    main()
