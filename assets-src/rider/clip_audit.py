"""b36 wardrobe clipping audit, step 2 (step 1: clip_audit_dump.gd poses the wardrobe glb in Godot).

    blender -b --python-exit-code 1 -P assets-src/rider/clip_audit.py -- <dump dir> [build ...] [--json out.json]

Every outfit x every clip frame the game plays (glb clips + motion/* + water/*), Godot skinning, metres:
  skin   skin vertices (body + the exposed body faces merged into the outfit) hidden by the outfit's cloth at rest
         (7 of 8 horizontal rays hit cloth within 35 cm), each bound to its cloth point (nearest cloth surface point at
         rest, followed through the pose by triangle + barycentrics), that in a posed frame sit > TOL outside that point
         along its posed normal AND are exposed (2+ of those rays escape the cloth): legs through skirts, elbows
         through sleeves, hands through gloves, torso through jackets -- not skin seen through an opening. Skin binds
         only to cloth on the same limb (BIND_OK), so an arm leaving an armhole or swinging off a coat's side panel is
         not counted
  layer  cloth vertices of one cloth island inside another island at rest that come out through their bound point, exposed
  hair   vertices of a shown hair mesh that are clear of cloth and body at rest and end up inside them (collars, hoods)
  helmet rest-pose hair vertices outside the helmet / hat shell where that shell covers the head (ray from the head
         centre: the shell's outer face is hit closer than the hair; faces still covered by another outer face of the
         same shell, like a hat cuff's top cap inside its crown, are skipped, and so are undersides -- faces looking
         down, a cuff's bottom or the helmet lip -- since hair below them comes out from under the shell, not through it)
         -- hair through a helmet or hat
Hair shown per outfit follows game/player/gear_visuals.gd: helmet outfits show hair_tucked (+ hair_under_<style>
when the glb has it); on foot every style; riding helmet = tucked (+ under piece); hats = the same as the helmets (before b36, glbs without hair_under_*:
every non-bulky style stayed whole under a hat).
"""
import bpy, sys, os, json, math
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

TOL = 0.004
NEAR = 0.03
argv = sys.argv[sys.argv.index("--") + 1:]
JOUT = None
if "--json" in argv:
    JOUT = argv[argv.index("--json") + 1]
    del argv[argv.index("--json"):argv.index("--json") + 2]
ONLY = None
if "--only" in argv:
    ONLY = argv[argv.index("--only") + 1].split(",")
    del argv[argv.index("--only"):argv.index("--only") + 2]
D = argv[0]
BUILDS = argv[1:] or ["male", "female"]
HELMET_OUTFITS = ["cycling", "skater"]
TUCK_HAT = ["afro", "bun", "cap", "curls"]   # gear_visuals.TUCK_HAIR
RIDE_CLIPS = ["pedal", "coast", "skate", "fly"]


def weld_islands(co, tris):
    """islands of triangles connected through (position-welded) vertices"""
    key = {}
    rep = np.empty(len(co), dtype=np.int64)
    for i, p in enumerate(np.round(co, 5)):
        rep[i] = key.setdefault((p[0], p[1], p[2]), i)
    parent = list(range(len(co)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for t in tris:
        a, b, c = (find(int(rep[x])) for x in t)
        parent[b] = a
        parent[find(c)] = a
    isl = {}
    for k, t in enumerate(tris):
        isl.setdefault(find(int(rep[t[0]])), []).append(k)
    return list(isl.values()), rep


def bvh(co, tris):
    return BVHTree.FromPolygons([tuple(map(float, p)) for p in co], [tuple(map(int, t)) for t in tris], all_triangles=True)


def signed(tree, p, near=NEAR):
    loc, nrm, idx, d = tree.find_nearest(p, near)
    if loc is None:
        return None
    return (p - loc).dot(nrm)


RAYS = [Vector((math.cos(a), 0.0, math.sin(a))) for a in [k * math.pi / 4 for k in range(8)]]


def hits(tree, p):
    return sum(1 for d in RAYS if tree.ray_cast(p + d * 0.0005, d, 0.35)[0] is not None)


def covered(tree, p):
    """skin hidden by cloth: at least 7 of 8 horizontal rays hit the outfit's cloth within 35 cm (open garments too:
    legs inside a skirt bell count, a calf below its hem does not)"""
    return hits(tree, p) >= 7


def exposed(tree, p):
    return hits(tree, p) <= 6


def BIND_GROUP(bone):
    """limb group of a deform bone: arm.L / arm.R / leg.L / leg.R / torso / head"""
    side = bone[-1] if bone[-2:] in (".L", ".R") else ""
    if bone.startswith(("upper_arm", "forearm", "hand")):
        return "arm." + side
    if bone.startswith(("thigh", "shin", "foot", "toe")):
        return "leg." + side
    return "head" if bone == "head" else "torso"


# cloth groups skin of each group may be bound to (torso skin also under a sleeve's shoulder cap or a skirt's thighs)
BIND_OK = {"arm.L": {"arm.L"}, "arm.R": {"arm.R"}, "leg.L": {"leg.L", "leg.R", "torso"}, "leg.R": {"leg.L", "leg.R", "torso"},
           "torso": {"torso", "arm.L", "arm.R", "leg.L", "leg.R"}, "head": {"head", "torso"}}


def bind(tree, tris_, co, p, near=0.12):
    """the cloth point over p at rest: (triangle row, barycentric weights) of the nearest cloth surface point"""
    loc, nrm, idx, d = tree.find_nearest(p, near)
    if loc is None:
        return None
    a, b, c = (Vector(co[k].tolist()) for k in tris_[idx])
    from mathutils.geometry import barycentric_transform
    w = barycentric_transform(loc, a, b, c, Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
    return idx, (w.x, w.y, w.z)


def bound_signed(tris_, co, bd, p):
    """signed distance of p from its bound cloth point, along that triangle's posed outward normal"""
    idx, (u, v, w) = bd
    a, b, c = (Vector(co[k].tolist()) for k in tris_[idx])
    q = a * u + b * v + c * w
    n = (b - a).cross(c - a)
    if n.length < 1e-12:
        return 0.0
    return (p - q).dot(n.normalized())


def audit(build):
    meta = json.load(open(os.path.join(D, build + "_meta.json")))
    raw = np.fromfile(os.path.join(D, build + "_frames.bin"), dtype=np.float32)
    names = [m["name"] for m in meta["meshes"]]
    M = {m["name"]: m for m in meta["meshes"]}
    off, o = {}, 0
    for m in meta["meshes"]:
        off[m["name"]] = (o, m["nv"])
        o += m["nv"] * 3
    per = o
    nf = len(meta["frames"])
    assert raw.size == per * nf, (raw.size, per, nf)
    F = raw.reshape(nf, per)

    def co(name, f):
        a, n = off[name]
        return F[f, a:a + n * 3].reshape(n, 3)
    frames = meta["frames"]
    # Godot's front faces wind clockwise: reverse them so Blender's triangle normals point outward
    tris = {n: np.array(M[n]["tris"], dtype=np.int64).reshape(-1, 3)[:, ::-1].copy() for n in names}
    skinf = {n: np.array(M[n]["skin"], dtype=bool) for n in names}
    hairs = [n for n in names if n.startswith("hair_") and not n.startswith("hair_under_")]
    unders = {n[len("hair_under_"):]: n for n in names if n.startswith("hair_under_")}
    outfits = [n for n in names if n.startswith("outfit_") and (ONLY is None or n[7:] in ONLY)]
    rep = {"build": build, "tol_m": TOL, "frames": len(frames), "outfits": {}, "helmet": {}}
    # ---- static: hair through the riding helmet / hats (rest)
    head_c = None
    if "helmet_riding" in names:
        hc = co("helmet_riding", 0)
        head_c = Vector(hc.mean(axis=0).tolist())
    shells = {}
    head_tree = bvh(co("face_oval", 0), tris["face_oval"]) if "face_oval" in names else None

    def no_straps(c0, t):
        """drop the chin straps (flat ribbons lying on the skin, which long hair may cover) from a helmet shell"""
        if head_tree is None:
            return t
        keep = []
        for k, tr in enumerate(t):
            m = Vector(c0[tr].mean(axis=0).tolist())
            loc, nrm, idx, d = head_tree.find_nearest(m, 0.05)
            if loc is None or d > 0.006 or m.y > head_c.y - 0.02:
                keep.append(k)
        return t[keep]
    if "helmet_riding" in names:
        shells["riding_helmet"] = bvh(co("helmet_riding", 0), no_straps(co("helmet_riding", 0), tris["helmet_riding"]))
    for o_ in ("outfit_cycling", "outfit_skater"):
        if o_ in names and head_c is not None:  # the helmet is the outfit's cloth above the neck
            c0 = co(o_, 0)
            t = tris[o_]
            keep = [k for k, tr in enumerate(t) if c0[tr].mean(axis=0)[1] > head_c.y - 0.06 and not skinf[o_][tr].any()]
            shells[o_[7:] + "_helmet"] = bvh(c0, no_straps(c0, t[keep]))
    for hid, flat in meta["hats"].items():
        a = np.array(flat, dtype=np.float32).reshape(-1, 3)
        shells[hid] = bvh(a, np.arange(len(a)).reshape(-1, 3)[:, ::-1].copy())


    def internal(tree, p, u):
        """a shell face that another outward face of the same shell still covers further out along u (a hat cuff's
        top cap inside the crown ball): not a visible outer face"""
        t0 = 2e-4
        while t0 < 0.3:
            hit, nrm, idx, dist = tree.ray_cast(p + u * t0, u, 0.3 - t0)
            if hit is None:
                return False
            if nrm.dot(u) > 0.3:
                return True
            t0 += dist + 1e-4
        return False

    def through(tree, hair_co):
        """hair vertices lying beyond a visible outward face of the shell (one that is not buried in the head)"""
        n, worst = 0, 0.0
        for p in hair_co:
            p = Vector(p.tolist())
            d = p - head_c
            L = d.length
            if L < 1e-4:
                continue
            u = d / L
            dh = 0.0
            if head_tree:
                hh = head_tree.ray_cast(head_c, u, L + 0.1)
                dh = hh[3] if hh[0] is not None else 0.0
            t0, bad = 0.0, 0.0
            while t0 < L - TOL:
                hit, nrm, idx, dist = tree.ray_cast(head_c + u * t0, u, L - TOL - t0)
                if hit is None:
                    break
                t = t0 + dist
                if nrm.dot(u) > 0.3 and nrm.y > -0.5 and t > dh - 0.003 and not internal(tree, head_c + u * t, u):
                    bad = max(bad, L - t)
                t0 = t + 1e-4
            if bad > TOL:
                n += 1
                worst = max(worst, bad)
        return n, worst

    def shown_under_helmet(h):
        s = ["hair_tucked"]
        style = h[5:]
        if style in unders:
            s.append(unders[style])
        return s
    for sh, tree in shells.items():
        r = {}
        for h in hairs:
            if sh.startswith("hat_") and not unders:  # before b36: non-bulky styles stayed whole under a hat
                show = ["hair_tucked"] if h[5:] in TUCK_HAT else [h]
            else:
                show = shown_under_helmet(h)
            n, w = 0, 0.0
            for s in show:
                a, b = through(tree, co(s, 0))
                n += a
                w = max(w, b)
            r[h[5:]] = [n, round(w, 4)]
        rep["helmet"][sh] = r
    # ---- dynamic per outfit
    body_t = tris["body"]
    # each limb bone's rest axis (principal direction of the body vertices it dominates): a limb is "under" cloth only
    # when the rays around it, square to that axis, hit cloth of the same limb (a sleeve, a trouser leg, a skirt)
    rb0 = co("body", 0)
    axes = {}
    for bn in set(M["body"]["dom"]):
        pts = rb0[[k for k, d in enumerate(M["body"]["dom"]) if d == bn]]
        if len(pts) > 3 and BIND_GROUP(bn).startswith(("arm", "leg")):
            w, v = np.linalg.eigh(np.cov((pts - pts.mean(axis=0)).T))
            axes[bn] = Vector(v[:, -1].tolist()).normalized()

    def limb_rays(bone):
        a = axes.get(bone)
        if a is None:
            return RAYS
        t = a.orthogonal().normalized()
        b = a.cross(t)
        return [t * math.cos(k * math.pi / 4) + b * math.sin(k * math.pi / 4) for k in range(8)]
    for o_ in outfits:
        ot = tris[o_]
        sk_o = skinf[o_]
        cloth_t = ot[~sk_o[ot].any(axis=1)]
        skin_t_o = ot[sk_o[ot].all(axis=1)]
        rest_o = co(o_, 0)
        rest_b = co("body", 0)
        isl, _ = weld_islands(rest_o, cloth_t)
        isl_t = [cloth_t[i] for i in isl]
        ctree = bvh(rest_o, cloth_t)
        # covered skin: body vertices + outfit skin vertices inside the cloth at rest
        skin_src = [("body", i) for i in range(len(rest_b))] + [(o_, i) for i in np.nonzero(sk_o)[0]]
        cov = []
        # skin binds only to cloth that follows the same limb (an arm hanging against a coat's side panel, or an
        # armpit next to a vest's armhole, is not "under" that panel): cloth triangles with a vertex on a related bone
        dom_o = M[o_]["dom"]
        sub = {}

        def subset(bone):
            key = BIND_GROUP(bone)
            if key not in sub:
                ok = [k for k, t in enumerate(cloth_t) if any(BIND_GROUP(dom_o[v]) in BIND_OK[key] for v in t)]
                st = cloth_t[ok]
                sub[key] = (st, bvh(rest_o, st) if ok else None)
            return sub[key]
        for m_, i in skin_src:
            p = Vector((rest_b if m_ == "body" else rest_o)[i].tolist())
            bone = M[m_]["dom"][i]
            if covered(ctree, p):
                st, stree = subset(bone)
                if stree is None:
                    continue  # no cloth on this limb at all (bare arms in a tank top or a sundress)
                lr = limb_rays(bone)
                own = sum(1 for d in lr if stree.ray_cast(p + d * 0.0005, d, 0.35)[0] is not None)
                if own < sum(1 for d in lr if ctree.ray_cast(p + d * 0.0005, d, 0.35)[0] is not None) - 1:
                    continue  # wrapped mostly by another limb's cloth (an arm in a tank top's armhole), not its own
                bd = bind(stree, st, rest_o, p)
                if bd is not None and bound_signed(st, rest_o, bd, p) < 0:  # inside its cloth at rest (not the neck in a scarf's hole)
                    cov.append((m_, i, bd, st))
        # inner layers
        itrees = [bvh(rest_o, t) for t in isl_t]
        inner = []
        for k, t in enumerate(isl_t):
            vs = np.unique(t)
            others = [j for j in range(len(isl_t)) if j != k]
            for v in vs:
                p = Vector(rest_o[v].tolist())
                for j in others:
                    s = signed(itrees[j], p)
                    if s is not None and s < -0.001:
                        inner.append((v, j, bind(itrees[j], isl_t[j], rest_o, p, NEAR)))
                        break
        # hair shown with this outfit
        hel = o_[7:] in HELMET_OUTFITS and "hair_tucked" in names
        show_h = sorted({x for h in hairs for x in (shown_under_helmet(h) if hel else [h] + shown_under_helmet(h)) if x in names})
        btree0 = bvh(np.vstack([rest_b, rest_o]), np.vstack([body_t, skin_t_o + len(rest_b)]))
        hz = head_c.y - 0.10 if head_c else 1.5
        free = {}
        for h in show_h:
            hc0 = co(h, 0)
            fr = []
            for i, p in enumerate(hc0):
                pv = Vector(p.tolist())
                s = signed(ctree, pv)
                if s is not None and s < 0:
                    continue
                if pv.y < hz:
                    s2 = signed(btree0, pv)
                    if s2 is not None and s2 < 0:
                        continue
                fr.append(i)
            free[h] = fr
        r = {"skin_covered_at_rest": len(cov), "skin": 0, "skin_max": 0.0, "layer": 0, "layer_max": 0.0,
             "hair": {}, "by_clip": {}, "where": []}
        for f in range(1, len(frames)):
            clip = frames[f][0]
            oc = co(o_, f)
            bc = co("body", f)
            tree = bvh(oc, cloth_t)
            bc_ = {"body": bc, o_: oc}
            bclip = r["by_clip"].setdefault(clip, [0, 0, 0])
            for m_, i, bd, st in cov:
                p = Vector(bc_[m_][i].tolist())
                s = bound_signed(st, oc, bd, p)  # through ITS cloth point (not out of an opening)
                if s > TOL and exposed(tree, p):
                    r["skin"] += 1
                    bclip[0] += 1
                    kb = "%s %s" % (M[m_]["dom"][i], clip)
                    r.setdefault("skin_by", {})[kb] = max(r.setdefault("skin_by", {}).get(kb, 0.0), round(s, 3))
                    r["skin_max"] = max(r["skin_max"], s)
                    if len(r["where"]) < 12:
                        r["where"].append(["skin", clip, M[m_]["dom"][i], [round(float(x), 3) for x in p]])
            if inner:
                ptrees = [bvh(oc, t) for t in isl_t]
                for v, j, bd in inner:
                    pv = Vector(oc[v].tolist())
                    s = bound_signed(isl_t[j], oc, bd, pv)
                    if s > TOL and exposed(ptrees[j], pv):
                        r["layer"] += 1
                        bclip[1] += 1
                        kb = "%s %s" % (M[o_]["dom"][v], clip)
                        r.setdefault("layer_by", {})[kb] = max(r.setdefault("layer_by", {}).get(kb, 0.0), round(s, 3))
                        r["layer_max"] = max(r["layer_max"], s)
                        if len(r["where"]) < 24:
                            r["where"].append(["layer", clip, M[o_]["dom"][v], [round(float(x), 3) for x in oc[v]]])
            btree = bvh(np.vstack([bc, oc]), np.vstack([body_t, skin_t_o + len(bc)]))
            for h in show_h:
                if not hel and h.startswith("hair_under_") and clip not in RIDE_CLIPS:
                    continue
                if not hel and h == "hair_tucked" and clip not in RIDE_CLIPS:
                    continue
                hc = co(h, f)
                hr = r["hair"].setdefault(h[5:], [0, 0.0])
                for i in free[h]:
                    p = Vector(hc[i].tolist())
                    s = signed(tree, p)
                    d = -s if s is not None and s < 0 else 0.0
                    if p.y < hz:
                        s2 = signed(btree, p)
                        if s2 is not None and s2 < 0:
                            d = max(d, -s2)
                    if d > TOL:
                        hr[0] += 1
                        bclip[2] += 1
                        hr[1] = round(max(hr[1], d), 4)
                        if len(r["where"]) < 36:
                            r["where"].append(["hair " + h, clip, [round(float(x), 3) for x in p]])
        r["skin_max"] = round(r["skin_max"], 4)
        r["layer_max"] = round(r["layer_max"], 4)
        r["by_clip"] = {k: v for k, v in r["by_clip"].items() if any(v)}
        rep["outfits"][o_[7:]] = r
        hb = {k: v for k, v in r["hair"].items() if v[0]}
        print("AUDIT %-7s %-10s covered %4d  skin %5d (max %.3f)  layer %5d (max %.3f)  hair %s" % (build, o_[7:], len(cov), r["skin"], r["skin_max"], r["layer"], r["layer_max"], hb))
        worst = sorted(r["by_clip"].items(), key=lambda kv: -sum(kv[1]))[:6]
        print("      by clip [skin, layer, hair]:", worst)
        print("      worst skin:", sorted(r.get("skin_by", {}).items(), key=lambda kv: -kv[1])[:8])
        print("      worst layer:", sorted(r.get("layer_by", {}).items(), key=lambda kv: -kv[1])[:8])
    for sh, rr in rep["helmet"].items():
        bad = {k: v for k, v in rr.items() if v[0]}
        print("AUDIT %-7s through %-18s %s" % (build, sh, bad))
    return rep


res = {b: audit(b) for b in BUILDS}
tot = {b: [sum(r["skin"] for r in res[b]["outfits"].values()), sum(r["layer"] for r in res[b]["outfits"].values()),
           sum(v[0] for r in res[b]["outfits"].values() for v in r["hair"].values()),
           sum(v[0] for rr in res[b]["helmet"].values() for v in rr.values())] for b in BUILDS}
for b in BUILDS:
    print("AUDIT TOTAL %s skin %d layer %d hair %d through-shell %d" % (b, *tot[b]))
if JOUT:
    json.dump(res, open(JOUT, "w"), indent=1)
