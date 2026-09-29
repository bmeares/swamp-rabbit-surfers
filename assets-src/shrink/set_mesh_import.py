#!/usr/bin/env python3
"""Build 4 size pass: glb import options that only cost bytes.
  meshes/create_shadow_meshes=false   (buildings (storefront kits included) + landmarks + vehicles + props; the shadow copy is ~1/3 of a scn)
  meshes/generate_lods=false          only where the model already has an explicit <name>_lod1.glb (or IS one): the
                                      distance switching is done by the visibility ranges, auto LODs on top add ~30%
Not touched: house_* kits, statues, falls_core, v3 heroes, npc / rider (skinned, small), external.
Usage: python3 assets-src/shrink/set_mesh_import.py [--all] [--dry]; then GD_EXCLUSIVE=1 gd --headless --path game --import.
--all also covers the house kits (run it once their owners are done)."""
import glob, os, re, sys
DRY = "--dry" in sys.argv
ALL = "--all" in sys.argv
os.chdir(os.environ.get("SRS_GAME") or os.path.join(os.path.dirname(__file__), "..", "..", "game"))
n = 0
for f in sorted(glob.glob("assets/v2/**/*.glb.import", recursive=True)):
    if any(s in f for s in ("/external/", "/pipeline/", "/npc/", "/rider/", "/wildlife/", "/foliage/", "/downtown/", "statue", "falls_core")):
        continue
    if not ALL and "/house_" in f:
        continue
    t = open(f).read()
    t2 = t.replace("meshes/create_shadow_meshes=true", "meshes/create_shadow_meshes=false")
    g = f[:-7]
    has_lod1 = g.endswith("_lod1.glb") or os.path.exists(g[:-4] + "_lod1.glb")
    if has_lod1:
        t2 = t2.replace("meshes/generate_lods=true", "meshes/generate_lods=false")
    if t2 != t:
        n += 1
        if not DRY:
            open(f, "w").write(t2)
print("changed", n)
