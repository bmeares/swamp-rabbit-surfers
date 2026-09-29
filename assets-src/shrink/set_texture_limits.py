#!/usr/bin/env python3
"""Build 4 size pass: cap process/size_limit in game/**/*.png.import (VRAM textures only) by role.

Usage: python3 assets-src/shrink/set_texture_limits.py [--dry]   (then GD_EXCLUSIVE=1 gd --headless --path game --import)

Caps (px, longest side; a limit is only ever lowered):
  landmarks albedo 1024 | landmark normal/orm/emissive 512 (flat normal/orm 256, emissive always 512) | roads albedo 1024, normal/orm 512
  foliage impostors: the cards that are drawn (ps2 *_medium of the 4 card species + the two north-vista atlases) 1024,
  every other impostor atlas 256 (never bound: the ages of a species share one card; the files stay because code checks
  they exist) | foliage kit albedo 1024, normal/orm 512
Also: buildings / props / vehicles normal maps 512 (their albedo is already 1024)
Left alone: buildings albedo, v3/ (other agents), houses / statues / bronze, falls_core, ui, sky, business signs.
"""
import glob, os, re, struct, sys

DRY = "--dry" in sys.argv
ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "game")
os.chdir(os.environ.get("SRS_GAME") or ROOT)
SKIP = ("/external/", "/pipeline/", "/v3/", "falls_core", "statue", "bronze", "house_", "/sky/", "business_sign")
CARDS = {"loblolly_pine_medium", "willow_oak_medium", "red_maple_medium", "southern_magnolia_medium"}
VISTA = {"willow_oak_mature", "loblolly_pine_mature"}


HEROES = {"falls_park", "falls_park_granite", "falls_park_whitewater", "liberty_bridge", "peace_center", "unity_park_bridge",
          "unity_park_playground", "unity_park_splash_pad", "swamp_rabbit_cafe", "fluor_field"}


def role(path, w, h, size):
    name = os.path.basename(path)[:-4]
    flat = size / float(w * h) < 0.03  # png bytes per pixel: a near-uniform map
    if "/foliage/" in path and (name.endswith("_impostor_normal") or name.endswith("_impostor")):
        base = name[: name.rindex("_impostor")]
        if "/ps2/" in path:
            return 1024 if base in CARDS else 256
        return 1024 if base in VISTA else 256
    if "/landmarks/" in path:
        if name.endswith("_albedo"):
            return 1024 if name[: -len("_albedo")] in HEROES else 512  # PS2 direction: 128-512 px atlases; heroes 1024
        if name.endswith("_emissive"):
            return 512  # sparse but structured (lit windows): never below 512
        if name.endswith("_orm"):
            return 256  # per-cell ORM atlases: uniform blocks (as tools/texture_imports.py)
        if name.endswith("_normal"):
            return 256
        if name.endswith("_atlas"):
            return 1024
        return None
    if any(x in path for x in ("/buildings/", "/props/", "/vehicles/")):
        if name.endswith("_normal"):
            return 512
        if "/props/" in path and name.endswith("_albedo"):
            return 512
        return None
    if "/roads/" in path:
        if name.endswith("_albedo"):
            return 1024
        return 512 if name.endswith(("_normal", "_orm")) else None
    if "/foliage/" in path:
        if name.endswith("_albedo"):
            return 512
        return 256 if name.endswith(("_normal", "_orm")) else None
    return None


changed = 0
for f in sorted(glob.glob("assets/**/*.png.import", recursive=True)):
    if any(s in "/" + f for s in SKIP) and not ("/foliage/" in f and "/external/" not in f):
        continue
    if any(s in f for s in ("/external/", "/pipeline/", "falls_core", "statue", "bronze", "house_")):
        continue
    t = open(f).read()
    if 'importer="texture"' not in t or "compress/mode=2" not in t:
        continue
    png = f[:-7]
    with open(png, "rb") as fh:
        w, h = struct.unpack(">II", fh.read(24)[16:24])
    want = role(png, w, h, os.path.getsize(png))
    if want is None:
        continue
    m = re.search(r"process/size_limit=(\d+)", t)
    cur = int(m.group(1)) if m else 0
    eff = min(cur, max(w, h)) if cur else max(w, h)
    if want >= eff:
        continue
    t2 = re.sub(r"process/size_limit=\d+", "process/size_limit=%d" % want, t)
    if t2 == t:
        continue
    changed += 1
    print("%-70s %5d -> %d" % (png, cur, want))
    if not DRY:
        open(f, "w").write(t2)
print("changed", changed)
