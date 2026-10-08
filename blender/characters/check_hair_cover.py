# b40 POLISH2: does every hair part cover the scalp of every face part? (Bennett: "a bit of skin poking through hair")
#   blender -b --factory-startup -P blender/characters/check_hair_cover.py -- [glb ...]
# For each face_* x hair_* pair of a built kit glb (rest pose; both are weighted 100 % to the head bone, so they move as one):
# every skin-coloured head-surface vertex (not the ears / nose) / face centre whose ray from the head centre hits the hair is covered only if the hair hit
# lies further out than the skin point (plus MARGIN). Prints the uncovered count per pair; exit 1 when any pair has some.
import bpy, sys, os, glob
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import bmesh

MARGIN = 0.0015  # m
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
glbs = args or sorted(glob.glob(os.path.join(ROOT, "game/assets/characters/npc/*.glb")) + glob.glob(os.path.join(ROOT, "game/assets/characters/rider/*.glb")))
SKIP_HAIR = ("hair_bald",)  # a fringe of hair round a bare crown; hair_under_* is worn under the riding helmet (skipped below)
bad_total = 0
for path in glbs:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    objs = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
    def world_bm(o):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.transform(o.matrix_world)
        return bm
    faces = [n for n in objs if n.startswith("face_")]
    hairs = [n for n in objs if n.startswith("hair_") and n not in SKIP_HAIR and not n.startswith("hair_under_")]
    lod1 = path.endswith("_lod1.glb")
    for fn in faces:
        fb = world_bm(objs[fn])
        uv = fb.loops.layers.uv.active
        # skin points of the head ellipsoid: loops on the skin channel (UV.x ~ 2/8), vertices and face centres
        pts = []
        for f in fb.faces:
            ch = round(f.loops[0][uv].uv.x * 8 - 0.01) if uv else 2
            if ch != 2: continue
            if uv and abs(f.loops[0][uv].uv.y) > 0.01 and abs(1.0 - f.loops[0][uv].uv.y) > 0.01: continue  # shaded skin: ears / nose (they stand out of the head on purpose)
            pts.append(f.calc_center_median())
            for v in f.verts: pts.append(v.co.copy())
        if not pts: continue
        lo = min(p.z for p in pts); hi = max(p.z for p in pts)
        c = sum(pts, Vector()) / len(pts)
        c.z = lo + (hi - lo) * 0.5
        for hn in hairs:
            hb = world_bm(objs[hn])
            bvh = BVHTree.FromBMesh(hb)
            bad = 0
            worst = 0.0
            for p in pts:
                d = p - c
                L = d.length
                if L < 1e-4 or d.normalized().z < -0.2: continue  # below the ears: the face / nape (never meant to be covered)
                n = d.normalized()
                hit = bvh.ray_cast(c, n, L * 2.0)
                if hit[0] is None: continue  # not under the hair (forehead, face)
                # the farthest hair surface along the ray (a cap may also have inner faces near its edge)
                far = (hit[0] - c).length
                o = hit[0] + n * 1e-4
                for _ in range(6):
                    h2 = bvh.ray_cast(o, n, L * 2.0)
                    if h2[0] is None: break
                    far = (h2[0] - c).length
                    o = h2[0] + n * 1e-4
                if far < L + MARGIN:
                    import math
                    if os.environ.get("HC_DEBUG") and bad < 6:
                        print("  HC_DBG %s %s az %.0f el %.0f short %.4f hits %s" % (fn, hn, math.degrees(math.atan2(n.x, -n.y)), math.degrees(math.asin(n.z)), L + MARGIN - far, (hit[0] - c).length))
                    bad += 1
                    worst = max(worst, L + MARGIN - far)
            hb.free()
            if bad:
                print("HAIR_COVER %s %s %s uncovered %d worst %.4f m" % (os.path.basename(path), fn, hn, bad, worst))
                if not lod1: bad_total += bad
        fb.free()
print("HAIR_COVER DONE uncovered (LOD0) %d" % bad_total)
sys.exit(1 if bad_total else 0)
