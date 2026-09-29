"""Clipping check for the player wardrobe (and any rider-style glb with body / hair_* / outfit_* nodes).

blender -b -P assets-src/npc/check_clipping.py -- <glb> [out.json]

Samples walk, pedal and skate (6 frames each) on the evaluated (skinned) meshes:
  hair   hair_* vertices that end up inside an outfit shell or the body (collars, hoods, helmets, neck)
  skin   body vertices covered by an outfit shell at rest that poke out of it when posed
  layer  vertices of one outfit shell that sit inside another shell at rest and poke out when posed
Depths above TOL count. Inside/outside uses the nearest-surface normal of each closed island (outward winding).

Body-masked builds (build 3: covered body faces removed, exposed ones merged into the outfit_* node): pass
  --ref ref.json   rest coordinates of the FULL body (make it once from the pre-mask glb with --dump-ref ref.json)
and the skin metric then follows the same vertices as before (body-origin vertices found in `body` or in outfit_*),
so "skin" counts formerly-covered body vertices that still render and poke out of the garment. Without --ref the
old behaviour is unchanged.
"""
import bpy, bmesh, sys, json, os
from mathutils import Vector
from mathutils.bvhtree import BVHTree

TOL = 0.004
NEAR = 0.03
argv = sys.argv[sys.argv.index("--") + 1:]
REF = DUMP = None
if "--ref" in argv:
    REF = json.load(open(argv[argv.index("--ref") + 1]))
    del argv[argv.index("--ref"):argv.index("--ref") + 2]
if "--dump-ref" in argv:
    DUMP = argv[argv.index("--dump-ref") + 1]
    del argv[argv.index("--dump-ref"):argv.index("--dump-ref") + 2]
glb = argv[0]
out = argv[1] if len(argv) > 1 else None
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.fps = 24
bpy.ops.import_scene.gltf(filepath=glb)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
meshes = {o.name: o for o in bpy.data.objects if o.type == "MESH" and o.vertex_groups}


def islands(ob):
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    seen, out_ = set(), []
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        st, fs = [f0], []
        seen.add(f0.index)
        while st:
            f = st.pop()
            fs.append(f.index)
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        st.append(g)
        vs = sorted({v for fi in fs for v in me.polygons[fi].vertices})
        out_.append((fs, vs))
    bm.free()
    return out_


ISL = {n: islands(o) for n, o in meshes.items() if n.startswith("outfit_") or n == "body"}
if DUMP:
    bpy.context.view_layer.update()
    json.dump([[round(c, 6) for c in v.co] for v in meshes["body"].data.vertices], open(DUMP, "w"))
    print("DUMPED", DUMP, len(meshes["body"].data.vertices))
    sys.exit(0)
BODYV = {}  # outfit -> its vertices that are body-origin (matched against the full-body reference)
if REF:
    from mathutils.kdtree import KDTree
    kd = KDTree(len(REF))
    for i, c in enumerate(REF):
        kd.insert(Vector(c), i)
    kd.balance()
    for n in list(ISL):
        if n.startswith("outfit_"):
            me_ = meshes[n].data
            BODYV[n] = {v.index for v in me_.vertices if kd.find(v.co)[2] < 2e-5}
            ISL[n] = [(fs, vs) for fs, vs in ISL[n] if not all(v in BODYV[n] for v in vs)]
BODY_TORSO_ISL = None


def coords(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    mw = ob.matrix_world
    c = [mw @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    return c


def bvhs(name, co):
    me = meshes[name].data
    res = []
    for fs, vs in ISL[name]:
        polys = [list(me.polygons[fi].vertices) for fi in fs]
        res.append((BVHTree.FromPolygons(co, polys), set(vs)))
    return res


def signed(tree, p):
    loc, nrm, idx, d = tree.find_nearest(p, NEAR)
    if loc is None:
        return None
    return (p - loc).dot(nrm)


def set_clip(clip, frame):
    act = next(a for a in bpy.data.actions if a.name == clip)
    arm.animation_data_create()
    arm.animation_data.action = act
    if hasattr(arm.animation_data, "action_slot") and act.slots:
        arm.animation_data.action_slot = act.slots[0]
    sc.frame_set(frame)


def frames(clip, n=6):
    act = next(a for a in bpy.data.actions if a.name == clip)
    f0, f1 = act.frame_range
    return [int(f0 + (f1 - f0) * k / n) for k in range(n)]


outfits = sorted(n for n in meshes if n.startswith("outfit_"))
hairs = sorted(n for n in meshes if n.startswith("hair_"))
clips = [c for c in ("walk", "pedal", "skate") if any(a.name == c for a in bpy.data.actions)]


def dominant(ob):
    names = {g.index: g.name for g in ob.vertex_groups}
    out_ = []
    for v in ob.data.vertices:
        best = max(v.groups, key=lambda g: g.weight, default=None)
        out_.append(names[best.group] if best else "")
    return out_


DOM = {n: dominant(o) for n, o in meshes.items()}


def near_info(trees, p, name):
    """(signed distance, dominant bone of the nearest face) for the nearest shell, or None"""
    best = None
    for tree, vs in trees:
        loc, nrm, idx, d = tree.find_nearest(p, NEAR)
        if loc is None:
            continue
        if best is None or d < best[2]:
            poly = meshes[name].data.polygons[idx_map[name][id(tree)][idx]]
            best = ((p - loc).dot(nrm), DOM[name][poly.vertices[0]], d)
    return best


def inside_any(trees, p, name, bone=None):
    for tree, vs in trees:
        loc, nrm, idx, d = tree.find_nearest(p, NEAR)
        if loc is None:
            continue
        if (p - loc).dot(nrm) < -0.001:
            if bone is None:
                return True
            poly = meshes[name].data.polygons[idx_map[name][id(tree)][idx]]
            if DOM[name][poly.vertices[0]] == bone:
                return True
    return False


idx_map = {}


def bvhs(name, co):
    me = meshes[name].data
    res = []
    idx_map.setdefault(name, {})
    for fs, vs in ISL[name]:
        polys = [list(me.polygons[fi].vertices) for fi in fs]
        t = BVHTree.FromPolygons(co, polys)
        idx_map[name][id(t)] = fs
        res.append((t, set(vs)))
    return res


def depth_out(trees, p):
    """how far p is outside every shell (0 if inside one)"""
    m = None
    for tree, vs in trees:
        loc, nrm, idx, d = tree.find_nearest(p, NEAR)
        if loc is None:
            continue
        s_ = (p - loc).dot(nrm)
        if s_ < 0:
            return 0.0
        m = s_ if m is None else min(m, s_)
    return m or 0.0


def depth_in(trees, p):
    m = 0.0
    for tree, vs in trees:
        loc, nrm, idx, d = tree.find_nearest(p, NEAR)
        if loc is None:
            continue
        s_ = (p - loc).dot(nrm)
        m = max(m, -s_)
    return m


arm.data.pose_position = "REST"
bpy.context.view_layer.update()
rest = {n: coords(o) for n, o in meshes.items()}
arm.data.pose_position = "POSE"
body_rest_trees = bvhs("body", rest["body"])
report = {"glb": os.path.basename(glb), "tol_m": TOL, "outfits": {}}
for o in outfits:
    rt = bvhs(o, rest[o])
    # skin covered at rest by a shell driven by the same bone
    vis = [("body", i) for i in range(len(rest["body"]))] + ([(o, i) for i in sorted(BODYV.get(o, ()))])
    cov = [(m, i) for m, i in vis if inside_any(rt, rest[m][i], o, DOM[m][i])]
    # outfit vertices inside another shell of the same outfit (same bone) at rest: inner layers
    isl_of = {}
    for k, (fs, vs) in enumerate(ISL[o]):
        for v in vs:
            isl_of[v] = k
    inner = []
    for k, (tree, vs) in enumerate(rt):
        others = [x for j, x in enumerate(rt) if j != k]
        for v in vs:
            if inside_any(others, rest[o][v], o, DOM[o][v]):
                inner.append(v)
    # hair: vertices outside every outfit shell and outside the neck/torso at rest (tucks and helmet-hidden hair excluded)
    hz = arm.data.bones["head"].head_local.z + 0.03
    hair_free = {h: [i for i, p in enumerate(rest[h]) if not inside_any(rt, p, o) and not (p.z < hz and inside_any(body_rest_trees, p, "body"))] for h in hairs}
    r = {"skin_covered_at_rest": len(cov), "skin": 0, "skin_max": 0.0, "layer": 0, "layer_max": 0.0, "hair": {}, "where": []}
    for clip in clips:
        for f in frames(clip):
            set_clip(clip, f)
            bpy.context.view_layer.update()
            oc = coords(meshes[o])
            bc = coords(meshes["body"])
            trees = bvhs(o, oc)
            cc = {"body": bc, o: oc}
            for m_, i in cov:
                pp = cc[m_][i]
                d = depth_out(trees, pp)
                if d > TOL:
                    k_ = "skin %s %s z%.1f" % (DOM[m_][i], clip, pp.z)
                    r.setdefault("by", {})[k_] = r.setdefault("by", {}).get(k_, 0) + 1
                    r["skin"] += 1
                    r["skin_max"] = max(r["skin_max"], d)
                    if len(r["where"]) < 8:
                        r["where"].append(["skin", clip, f, DOM[m_][i], [round(x, 3) for x in pp]])
            for v in inner:
                k = isl_of[v]
                others = [x for j, x in enumerate(trees) if j != k]
                d = depth_out(others, oc[v])
                if d > TOL:
                    k_ = "layer %s %s z%.1f" % (DOM[o][v], clip, oc[v].z)
                    r.setdefault("by", {})[k_] = r.setdefault("by", {}).get(k_, 0) + 1
                    r["layer"] += 1
                    r["layer_max"] = max(r["layer_max"], d)
                    if len(r["where"]) < 16:
                        r["where"].append(["layer", clip, f, DOM[o][v], [round(x, 3) for x in oc[v]]])
            btrees = bvhs("body", bc)
            for h in hairs:
                hc = coords(meshes[h])
                hr = r["hair"].setdefault(h, [0, 0.0])
                for i in hair_free[h]:
                    d = depth_in(trees, hc[i])
                    if hc[i].z < hz:
                        d = max(d, depth_in(btrees, hc[i]))
                    if d > TOL:
                        k_ = "hair %s %s z%.2f dz%.2f" % (h[5:], clip, hc[i].z, rest[h][i].z - arm.data.bones["head"].head_local.z)
                        r.setdefault("hby", {})[k_] = r.setdefault("hby", {}).get(k_, 0) + 1
                        hr[0] += 1
                        hr[1] = max(hr[1], d)
                        if len(r["where"]) < 24:
                            r["where"].append(["hair " + h, clip, f, [round(x, 3) for x in hc[i]]])
    report["outfits"][o] = r
    bad_h = {h.replace("hair_", ""): (v[0], round(v[1], 3)) for h, v in r["hair"].items() if v[0]}
    print("CLIP %-18s skin %4d (max %.3f)  layer %4d (max %.3f)  hair %s" % (o, r["skin"], r["skin_max"], r["layer"], r["layer_max"], bad_h))
    print("    hair by:", sorted(r.get("hby", {}).items(), key=lambda kv: -kv[1])[:6])
    print("    by:", sorted(r.get("by", {}).items(), key=lambda kv: -kv[1])[:8])
if out:
    json.dump(report, open(out, "w"), indent=1)
