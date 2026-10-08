#!/usr/bin/env python3
"""b40 HERO: Falls Park bank planting -> game/data/falls_landscape.json (world x/z; world_builder._falls_planting).

falls_core.glb (the gorge, 124 x 80 m) has no planting markers, and the park / inventory / aerial scatter all skip its
footprint, so the banks below the Liberty Bridge were one bare lawn slope. Bennett's DJI (parks/Falls Park 2025-10-25,
2025-11-09) shows them wooded: oaks and maples on the steep banks and along the river, shrubs and ferns under them,
open mown lawn on the flat tops, the cascade rocks and the view from / to the bridge clear.

Points sit on falls_park_terrain's grass atlas cells (0, 1), never on its rock / path cells, and stay off the
falls_district paths, the Liberty Bridge deck line and the water. Steep or riverside ground is "bank" (wooded), flat
ground away from the river is "lawn" (a few path-side trees only).
  python3 tools/b40_falls_planting.py            # report only
  python3 tools/b40_falls_planting.py --write    # write game/data/falls_landscape.json
"""
import json, math, os, struct, sys
import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
GAME = os.path.join(ROOT, "game")
OUT = os.path.join(GAME, "data", "falls_landscape.json")
HALF = (62.0, 40.0)
SEED = 4040


def glb(path):
    f = open(path, "rb").read()
    n = struct.unpack("<I", f[12:16])[0]
    j = json.loads(f[20:20 + n])
    b0 = 20 + n + 8

    def acc(i):
        a = j["accessors"][i]
        bv = j["bufferViews"][a["bufferView"]]
        k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        dt = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}[a["componentType"]]
        o = b0 + bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        r = np.frombuffer(f, dt, a["count"] * k, o)
        return r.reshape(-1, k) if k > 1 else r
    return j, acc


def mesh(j, acc, name):
    m = [x for x in j["meshes"] if x["name"] == name][0]["primitives"][0]
    pos = acc(m["attributes"]["POSITION"]).astype(float)
    uv = acc(m["attributes"]["TEXCOORD_0"]).astype(float) if "TEXCOORD_0" in m["attributes"] else None
    idx = acc(m["indices"]).astype(int).reshape(-1, 3)
    return pos, uv, idx


def seg_dist(p, pts):
    """distance from p (2,) to a polyline pts (n, 2)"""
    a, b = pts[:-1], pts[1:]
    ab = b - a
    t = np.clip(((p - a) * ab).sum(1) / np.maximum((ab * ab).sum(1), 1e-9), 0, 1)
    return float(np.min(np.linalg.norm(a + ab * t[:, None] - p, axis=1)))


def main():
    lms = json.load(open(os.path.join(GAME, "data", "landmarks.json")))
    lm = next(l for l in lms if l["id"] == "falls_park")
    a = -math.radians(lm["heading_deg"])  # osm_to_world._falls_frame
    to_w = lambda lx, lz: (lm["x"] + lx * math.cos(a) + lz * math.sin(a), lm["z"] - lx * math.sin(a) + lz * math.cos(a))
    j, acc = glb(os.path.join(GAME, "assets", "v3", "falls_core.glb"))
    pos, uv, idx = mesh(j, acc, "falls_park_terrain")
    wpos, _, _ = mesh(j, acc, "water")
    wat = np.array([to_w(x, z) for x, _, z in wpos[:: 3]])
    jb, _ = glb(os.path.join(GAME, "assets", "v2", "landmarks", "liberty_bridge.glb"))
    lights = {n["name"]: n["translation"] for n in jb["nodes"] if n.get("name", "").startswith("deck_light_")}
    deck = []
    for k in sorted({int(n.split("_")[2]) for n in lights}):
        p, q = lights["deck_light_%d_-1" % k], lights["deck_light_%d_1" % k]
        deck.append(to_w((p[0] + q[0]) / 2, (p[2] + q[2]) / 2))
    ends = [n for n in jb["nodes"] if n.get("name") in ("deck_line_a", "deck_line_b")]
    deck = [to_w(ends[0]["translation"][0], ends[0]["translation"][2])] + deck + [to_w(ends[1]["translation"][0], ends[1]["translation"][2])]
    deck = np.array(deck)
    fd = json.load(open(os.path.join(GAME, "data", "falls_district.json")))
    paths = [(np.array(p["pts"], float), p.get("width_m", 2.0) * 0.5) for p in fd["paths"] if len(p["pts"]) >= 2]
    cx, cz = to_w(0, 0)
    paths = [(P, hw) for P, hw in paths if np.min(np.linalg.norm(P - [cx, cz], axis=1)) < 140]

    # pass 2 (main's review: "the after shot buries the falls and the Liberty Bridge under trees"): the views that must
    # stay open, from the drone pose of the DJI clips, along the Liberty deck and from the S Main St bridge, to the falls
    # (cascade sheets + granite ledges) and the deck. A tree is a 4.5 m crown from 3 to 14 m over its ground.
    cpos, _, _ = mesh(j, acc, "cascade_sheets")
    lpos, _, _ = mesh(j, acc, "granite_ledges")
    targets = [(*to_w(v[0], v[2]), v[1]) for v in np.concatenate([cpos[::25], lpos[::20]])]
    targets += [(dx, dz, 3.5) for dx, dz in deck[::2]]
    eyes = [(40.0, 150.0, 14.3), (-45.0, 165.0, 35.0), (-20.0, 60.0, 20.0)] + [(dx, dz, 4.5) for dx, dz in deck[1:-1:2]] + [(-23.0, -48.0, 9.5)]
    rays = [(e, t) for e in eyes for t in targets if math.dist(e[:2], t[:2]) > 6.0]
    E = np.array([r[0] for r in rays]); T = np.array([r[1] for r in rays])

    def blocks(x, z, gy):
        d = T[:, :2] - E[:, :2]
        L2 = np.maximum((d * d).sum(1), 1e-6)
        t = np.clip(((np.array([x, z]) - E[:, :2]) * d).sum(1) / L2, 0.0, 1.0)
        near = np.linalg.norm(E[:, :2] + d * t[:, None] - [x, z], axis=1) < 4.5
        y = E[:, 2] + (T[:, 2] - E[:, 2]) * t
        hit = near & (y > gy + 3.0) & (y < gy + 14.0) & (t > 0.03) & (t < 0.97)
        return hit.mean() > 0.004

    rng = np.random.default_rng(SEED)
    tri = pos[idx]
    cell = (np.floor(uv[idx[:, 0], 0] * 4) + 4 * np.floor(uv[idx[:, 0], 1] * 4)).astype(int)
    nrm = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    area = np.linalg.norm(nrm, axis=1) * 0.5
    ny = np.abs(nrm[:, 1]) / np.maximum(np.linalg.norm(nrm, axis=1), 1e-9)
    grass = np.isin(cell, [0, 1]) & (area > 1e-4)
    # candidates: ~1 per 1.5 m2 of grass, area-weighted
    ids = np.flatnonzero(grass)
    cnt = rng.poisson(area[ids] / 1.5)
    cand = []
    for t, c in zip(ids, cnt):
        for _ in range(c):
            r1, r2 = rng.random(), rng.random()
            if r1 + r2 > 1:
                r1, r2 = 1 - r1, 1 - r2
            p = tri[t, 0] + (tri[t, 1] - tri[t, 0]) * r1 + (tri[t, 2] - tri[t, 0]) * r2
            if abs(p[0]) > HALF[0] - 1.5 or abs(p[2]) > HALF[1] - 1.5:
                continue
            cand.append((to_w(p[0], p[2]), ny[t], float(p[1])))
    rng.shuffle(cand)
    trees, shrubs, ground = [], [], []
    stats = {"candidates": len(cand), "bank": 0, "lawn": 0}

    def far(lst, p, d):
        return all((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 >= d * d for q in lst)
    for (x, z), up, gy in cand:
        p = np.array([x, z])
        dw = float(np.min(np.linalg.norm(wat - p, axis=1)))
        dp = min((seg_dist(p, P) - hw for P, hw in paths), default=99.0)
        dd = seg_dist(p, deck) - 1.85
        steep = up < 0.93  # > ~21 degrees
        bank = steep or (dw < 9.0 and up < 0.985)  # pass 2: the steep banks and the river edge; flat tops stay lawn
        stats["bank" if bank else "lawn"] += 1
        if dw < 1.2 or dp < 0.6:
            continue
        if bank:
            if dp > 2.6 and dd > 11.0 and dw > 2.5 and far(trees, p, 8.5) and not blocks(x, z, gy):  # crowns clear of the views
                trees.append([round(x, 2), round(z, 2), "dogwood" if rng.random() < 0.15 else "willow_oak"])
            elif dp > 1.5 and dd > 3.0 and far(trees, p, 2.2) and far(shrubs, p, 4.2):
                shrubs.append([round(x, 2), round(z, 2), "shrub_flowering" if rng.random() < 0.3 else "shrub_round"])
            elif far(ground, p, 1.35) and dp > 0.8:
                ground.append([round(x, 2), round(z, 2), "fern_cluster" if dw < 10.0 or rng.random() < 0.4 else "grass_cluster_%d" % rng.integers(1, 4)])
        else:  # mown lawn: a few shade trees beside the walks, a little ground cover at the edges
            if 2.8 < dp < 7.0 and dd > 7.0 and far(trees, p, 16.0) and rng.random() < 0.08 and not blocks(x, z, gy):
                trees.append([round(x, 2), round(z, 2), "willow_oak"])
            elif dp < 2.5 and far(ground, p, 4.0) and rng.random() < 0.2:
                ground.append([round(x, 2), round(z, 2), "grass_cluster_%d" % rng.integers(1, 4)])
    stats.update(trees=len(trees), shrubs=len(shrubs), ground=len(ground))
    print("b40 falls planting:", stats)
    doc = {"version": 1, "source": "tools/b40_falls_planting.py: falls_core.glb grass cells, DJI parks/Falls Park 2025-10-25 / 2025-11-09",
           "trees": trees, "shrubs": shrubs, "ground": ground}
    if "--write" in sys.argv:
        json.dump(doc, open(OUT, "w"), separators=(",", ":"))
        print("wrote", OUT)


if __name__ == "__main__":
    main()
