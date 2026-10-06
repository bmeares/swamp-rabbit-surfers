"""Workbench renders of clip_audit_dump.gd poses (diagnostic strips: skin pink, cloth blue, hair brown, helmet grey).

    blender -b -P assets-src/rider/clip_audit_render.py -- <dump dir> <build> <outfit> <hair> <out.png> clip:frame [clip:frame ...]
      [--views side,front,back,three]   [--helmet]   (riding helmet + hair_tucked + hair_under_<hair> if present)
      [--hat=<id>]   (a gear_visuals hat from the dump, rest frames only)
"""
import bpy, sys, os, json, math
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
views = ["three", "side", "back"]
if "--views" in argv:
    views = argv[argv.index("--views") + 1].split(",")
    del argv[argv.index("--views"):argv.index("--views") + 2]
helm = "--helmet" in argv
if helm:
    argv.remove("--helmet")
hat = None  # --hat=<id>: a gear_visuals hat (rest pose only), worn over hair_tucked + hair_under_<hair>
for a in list(argv):
    if a.startswith("--hat="):
        hat = a[6:]
        argv.remove(a)
D, build, outfit, hair, out = argv[:5]
picks = [a for a in argv[5:] if not a.startswith("--zoom=")]
meta = json.load(open(os.path.join(D, build + "_meta.json")))
M = {m["name"]: m for m in meta["meshes"]}
off, o = {}, 0
for m in meta["meshes"]:
    off[m["name"]] = (o, m["nv"])
    o += m["nv"] * 3
F = np.fromfile(os.path.join(D, build + "_frames.bin"), dtype=np.float32).reshape(len(meta["frames"]), o)
frames = meta["frames"]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"
sc.display.shading.color_type = "MATERIAL"
sc.display.shading.show_cavity = False
sc.render.resolution_x = 360
sc.render.resolution_y = 520
sc.render.film_transparent = False
sc.world = bpy.data.worlds.new("w")
sc.world.color = (0.92, 0.92, 0.9)


def mat(name, rgb):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m


SKIN, CLOTH, HAIR, HELM = mat("skin", (0.95, 0.35, 0.45)), mat("cloth", (0.25, 0.45, 0.85)), mat("hair", (0.35, 0.22, 0.12)), mat("helm", (0.7, 0.7, 0.72))


def g2b(a):  # Godot (x, y up, z back) -> Blender (x, -z, y)
    return np.stack([a[:, 0], -a[:, 2], a[:, 1]], axis=1)


def add(name, f, dx, kind):
    a, n = off[name]
    co = g2b(F[f, a:a + n * 3].reshape(n, 3))
    ab, nb = off["body"]
    bc = g2b(F[f, ab:ab + nb * 3].reshape(nb, 3)).mean(axis=0)  # recentre root motion (climb_out, dive)
    co[:, 0] += dx - bc[0]
    co[:, 1] -= bc[1]
    t = np.array(M[name]["tris"]).reshape(-1, 3)[:, ::-1]
    me = bpy.data.meshes.new(name)
    me.from_pydata(co.tolist(), [], t.tolist())
    skin = np.array(M[name]["skin"], dtype=bool)
    me.materials.append(CLOTH if kind == "cloth" else HAIR if kind == "hair" else HELM if kind == "helm" else SKIN)
    if kind == "cloth":
        me.materials.append(SKIN)
        for k, p in enumerate(me.polygons):
            if skin[t[k]].all():
                p.material_index = 1
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    return ob


def find(clip, k):
    idx = [i for i, fr in enumerate(frames) if fr[0] == clip]
    return idx[min(int(k), len(idx) - 1)] if idx else 0


cols = []
for j, pk in enumerate(picks):
    clip, k = pk.rsplit(":", 1)
    f = find(clip, k)
    dx = j * 1.1
    add("body", f, dx, "skin")
    if "face_oval" in off:
        add("face_oval", f, dx, "skin")
    add("outfit_" + outfit, f, dx, "cloth")
    hel = helm or hat or outfit in ("cycling", "skater")
    if hel:
        add("hair_tucked", f, dx, "hair")
        if "hair_under_" + hair in off:
            add("hair_under_" + hair, f, dx, "hair")
        if helm and outfit not in ("cycling", "skater"):
            add("helmet_riding", f, dx, "helm")
        if hat:
            ha = g2b(np.array(meta["hats"][hat], dtype=np.float64).reshape(-1, 3))
            ab, nb = off["body"]
            bc = g2b(F[f, ab:ab + nb * 3].reshape(nb, 3)).mean(axis=0)
            ha[:, 0] += dx - bc[0]
            ha[:, 1] -= bc[1]
            me = bpy.data.meshes.new(hat)
            me.from_pydata(ha.tolist(), [], np.arange(len(ha)).reshape(-1, 3)[:, ::-1].tolist())
            me.materials.append(HELM)
            ob = bpy.data.objects.new(hat, me)
            sc.collection.objects.link(ob)
    else:
        add("hair_" + hair, f, dx, "hair")
    cols.append(dx)
cam_d = bpy.data.cameras.new("c")
cam_d.type = "ORTHO"
cam = bpy.data.objects.new("c", cam_d)
sc.collection.objects.link(cam)
sc.camera = cam
span = (len(picks) - 1) * 1.1
cx = span / 2
sc.render.resolution_x = int(360 * max(1, len(picks)) * 0.8)
cam_d.ortho_scale = max(2.1, (span + 1.0) * 1.0)
dirs = {"front": (0, 1, 0), "back": (0, -1, 0), "side": (1, 0, 0), "three": (0.7, 0.7, 0.1), "low": (0.5, 0.8, -0.3), "backhi": (0.4, -0.8, 0.35), "back3": (0.7, -0.7, 0.1)}
zoom = None
if any(a.startswith("--zoom=") for a in sys.argv):
    zz = [a for a in sys.argv if a.startswith("--zoom=")][0][7:].split(",")
    if zz[0] == "auto":
        zz[0] = str(float(bpy.data.objects["body"].matrix_world.translation.z + np.array([v.co.z for v in bpy.data.objects["body"].data.vertices]).mean()))
    zoom = (float(zz[0]), float(zz[1]))  # centre height (m; "auto" = the first figure's body centre), ortho scale (m)
    cam_d.ortho_scale = zoom[1]
    sc.render.resolution_x = 520
    sc.render.resolution_y = 520
base, ext = os.path.splitext(out)
for v in views:
    d = Vector(dirs[v]).normalized()
    cam.location = Vector((cx, 0, zoom[0] if zoom else 1.0)) + d * 6
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    if v == "side" and len(picks) > 1:  # side views line the figures up behind each other: spread along y instead
        pass
    sc.render.filepath = "%s_%s%s" % (base, v, ext)
    bpy.ops.render.render(write_still=True)
    print("RENDER", sc.render.filepath)
