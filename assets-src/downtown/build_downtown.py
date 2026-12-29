#!/usr/bin/env python3
"""City of Greenville Downtown Design District SketchUp model -> game/assets/v2/downtown/*.glb + downtown_catalog.json.

Input: the skpdump output of "Downtown Design District - Comprehensive Model.skp" (assets-src/downtown/work/comp,
made by skpdump/run.sh dump ... comp; the SketchUp C API under Wine, see README in docs/CHECKPOINT-downtown.md).

The model's BUILDINGS group is the city's massing model: loose faces (the city's modelling rules explode every
component), one white material, no textures or signage. Buildings are its mesh islands (faces sharing vertices),
fragments merged when their footprints overlap by more than half of the smaller one. Restyle (DESIGN.md art
direction): flat colour blocks + trim + window grid through game/world/building.gdshader: per vertex COLOR = wall
colour, UV = (floor(wall facet length) + seed, metres along the facet), UV2 = (building base y, facet top y) in world
metres; LOD1 = stacked prisms of the roof-height tiers.

usage: python3 build_downtown.py [--verify-only]
"""
import hashlib, json, math, os, re, sys, time
from collections import Counter, defaultdict

import numpy as np
import shapely
import shapely.affinity as saff
from shapely.geometry import Polygon, MultiPolygon, Point, shape
from shapely.ops import transform as stf
from shapely.strtree import STRtree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import geo, glb  # noqa: E402

ROOT = geo.ROOT
DUMP = os.path.join(HERE, "work", "comp")
OUT = os.path.join(ROOT, "game", "assets", "v2", "downtown")
TILE = 256.0
SKIRT = 3.0          # m of wall below the surveyed base (game terrain lower than the city's)
MIN_H = 2.0          # islands flatter than this are plazas / slabs, not buildings
LOD1_TIERS = 3
LOD1_CAP = 8000
# sRGB wall colours (world_builder WALLS + downtown brick/limestone/glass tones)
LOW = ["#A65341", "#B8664A", "#8E5A48", "#D9B78C", "#E8E5D7", "#CA7852", "#ADAFA7", "#C4A27C"]
TALL = ["#C9C2B2", "#ADAFA7", "#8FA3AE", "#D9B78C", "#9C6B55", "#B7B1A4", "#7F8E99"]
DT = np.dtype([("node", "<i4"), ("mat", "<i4"), ("tag", "<i4"), ("flags", "<i4"), ("p", "<f4", (9,)), ("uv", "<f4", (6,))])


def log(*a):
    print(*a, flush=True)


def srgb_to_linear(c):
    c = np.asarray(c, float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def hexcol(h):
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (1, 3, 5)])


def h01(s, salt=""):
    return int(hashlib.sha1((salt + s).encode()).hexdigest()[:8], 16) / 0xFFFFFFFF


def polys_of(g):
    if g.is_empty:
        return []
    if isinstance(g, Polygon):
        return [g]
    return [p for p in getattr(g, "geoms", []) if isinstance(p, Polygon) and p.area > 0]


def load():
    info = json.load(open(os.path.join(DUMP, "info.json")))
    mats = json.load(open(os.path.join(DUMP, "materials.json")))
    nodes = json.load(open(os.path.join(DUMP, "nodes.json")))
    g = np.fromfile(os.path.join(DUMP, "geom.bin"), dtype=DT)
    bnode = [n["id"] for n in nodes if n["depth"] == 1 and n["name"] == "BUILDINGS"][0]
    tags = [t["name"] for t in info["tags"]]
    sel = (g["node"] == bnode) & ((g["flags"] & 1) == 1)
    b = g[sel]
    log("BUILDINGS group: %d tris, %d visible; materials %s; tags %s" % (
        (g["node"] == bnode).sum(), len(b), dict(Counter(mats[m]["name"] for m in b["mat"])), dict(Counter(tags[t] for t in b["tag"]))))
    return info, b, tags


def islands(P):
    q = np.round(P.reshape(-1, 3) * 100).astype(np.int64)
    u, inv = np.unique(q, axis=0, return_inverse=True)
    tri = inv.ravel().reshape(-1, 3)
    n = len(u)
    r = np.concatenate([tri[:, 0], tri[:, 1]])
    c = np.concatenate([tri[:, 1], tri[:, 2]])
    nc, lab = connected_components(coo_matrix((np.ones(len(r)), (r, c)), shape=(n, n)), directed=False)
    return nc, lab[tri[:, 0]], tri


def orient_consistent(tri, P):
    """SketchUp massing has many reversed faces. Make winding consistent across manifold edges (BFS over edge
    neighbours), then flip each connected shell so its signed volume is positive (normals out). Returns flip mask."""
    from collections import deque
    n = len(tri)
    edges = defaultdict(list)
    for t in range(n):
        a, b, c = tri[t]
        for u, v in ((a, b), (b, c), (c, a)):
            edges[(min(u, v), max(u, v))].append((t, u < v))
    flip = np.zeros(n, bool)
    seen = np.zeros(n, bool)
    shells = np.full(n, -1)
    ns = 0
    for s0 in range(n):
        if seen[s0]:
            continue
        seen[s0] = True
        shells[s0] = ns
        dq = deque([s0])
        while dq:
            t = dq.popleft()
            a, b, c = tri[t]
            for u, v in ((a, b), (b, c), (c, a)):
                lst = edges[(min(u, v), max(u, v))]
                if len(lst) != 2:
                    continue
                for (o, fwd) in lst:
                    if o == t or seen[o]:
                        continue
                    my = (u < v) != flip[t]  # this tri's effective direction on the edge
                    flip[o] = (fwd == my)    # neighbour must run the edge the other way
                    seen[o] = True
                    shells[o] = ns
                    dq.append(o)
        ns += 1
    V = P.reshape(-1, 3, 3).copy()
    V[flip] = V[flip][:, [0, 2, 1]]
    # reference point per shell on its lowest plane (model Z up): an open-bottom massing box (no floor face) then
    # still gets the right sign, the missing floor contributing no volume
    cnt = np.bincount(shells, minlength=ns)
    ref = np.stack([np.bincount(shells, weights=V[:, :, 0].mean(1), minlength=ns) / cnt,
                    np.bincount(shells, weights=V[:, :, 1].mean(1), minlength=ns) / cnt, np.full(ns, np.inf)], 1)
    np.minimum.at(ref[:, 2], shells, V[:, :, 2].min(1))
    V = V - ref[shells][:, None, :]
    vol = np.einsum("ij,ij->i", V[:, 0], np.cross(V[:, 1], V[:, 2]))
    sv = np.bincount(shells, weights=vol, minlength=ns)
    flip ^= sv[shells] < 0
    return flip


def tri_polys(G):
    """(n,3,3) game tris -> shapely polygons of their XZ projection (None when degenerate)."""
    xz = G[:, :, [0, 2]]
    a = 0.5 * np.abs((xz[:, 1, 0] - xz[:, 0, 0]) * (xz[:, 2, 1] - xz[:, 0, 1]) - (xz[:, 2, 0] - xz[:, 0, 0]) * (xz[:, 1, 1] - xz[:, 0, 1]))
    return xz, a


def footprint(G):
    xz, a = tri_polys(G)
    keep = a > 1e-3
    if not keep.any():
        return Polygon()
    ps = shapely.polygons(np.concatenate([xz[keep], xz[keep][:, :1]], 1))
    return shapely.union_all(shapely.buffer(ps, 0.02, join_style="mitre")).buffer(-0.02, join_style="mitre").simplify(0.05).buffer(0)


class UF:
    def __init__(s, n):
        s.p = list(range(n))

    def f(s, a):
        while s.p[a] != a:
            s.p[a] = s.p[s.p[a]]
            a = s.p[a]
        return a

    def u(s, a, b):
        a, b = s.f(a), s.f(b)
        if a != b:
            s.p[max(a, b)] = min(a, b)


def county_footprints(bounds):
    fc = json.load(open(os.path.join(ROOT, "data/geo/buildings.geojson")))["features"]
    x0, z0, x1, z1 = bounds
    polys, props = [], []
    for f in fc:
        sh = shape(f["geometry"])
        lo0, la0, lo1, la1 = sh.bounds
        if lo1 < -82.46 or lo0 > -82.35 or la1 < 34.82 or la0 > 34.875:
            continue
        pg = stf(lambda x, y, z=None: geo.ll_to_game(np.asarray(x), np.asarray(y)), sh).buffer(0)
        if pg.area > 0 and pg.intersects(shapely.box(x0, z0, x1, z1)):
            polys.append(pg)
            props.append(f["properties"])
    return polys, props


def game_footprints(bounds):
    x0, z0, x1, z1 = bounds
    out = []
    for i, line in enumerate(open(os.path.join(ROOT, "game/data/buildings.json"))):
        d = json.loads(line)
        p = d["pts"]
        if not (x0 - 50 < p[0][0] < x1 + 50 and z0 - 50 < p[0][1] < z1 + 50) or len(p) < 3:
            continue
        pg = Polygon(p).buffer(0)
        if pg.area > 0:
            out.append((i, pg, d))
    return out


def glb_aabb_xz(path):
    """Union of the mesh-local POSITION bounds (x, z) of a glb, as world_builder's lm_rects (MeshInstance3D.get_aabb)."""
    import struct
    raw = open(path, "rb").read()
    jl = struct.unpack("<I", raw[12:16])[0]
    js = json.loads(raw[20:20 + jl])
    lo, hi = [np.inf, np.inf], [-np.inf, -np.inf]
    for m in js.get("meshes", []):
        for p in m["primitives"]:
            a = js["accessors"][p["attributes"]["POSITION"]]
            lo = [min(lo[0], a["min"][0]), min(lo[1], a["min"][2])]
            hi = [max(hi[0], a["max"][0]), max(hi[1], a["max"][2])]
    return lo, hi


def landmark_rects():
    """[id, x, z, heading rad, (lo, hi)] of the landmark glbs world_builder drops OSM boxes under (lm_rects)."""
    out = []
    for lm in json.load(open(os.path.join(ROOT, "game/data/landmarks.json"))):
        v2 = os.path.join(ROOT, "game/assets/v2/landmarks/%s.glb" % lm["id"])
        path = v2 if os.path.exists(v2) else os.path.join(ROOT, "game", str(lm.get("model", "")).replace("res://", ""))
        if lm.get("statue") or not path.endswith(".glb") or not os.path.exists(path):
            continue
        lo, hi = glb_aabb_xz(path)
        if (hi[0] - lo[0]) * (hi[1] - lo[1]) > 100:
            out.append([lm["id"], lm["x"], lm["z"], math.radians(lm.get("heading_deg", 0.0)), lo, hi])
    return out


def under_landmark(rects, x, z):
    for lid, lx, lz, h, lo, hi in rects:
        dx, dz = x - lx, z - lz
        u = dx * math.cos(h) + dz * math.sin(h)
        v = -dx * math.sin(h) + dz * math.cos(h)
        if lo[0] <= u <= hi[0] and lo[1] <= v <= hi[1]:
            return lid
    return None


def heightmap():
    from PIL import Image
    hm = json.load(open(os.path.join(ROOT, "data/elevation/heightmap_4m.json")))
    img = np.array(Image.open(os.path.join(ROOT, "data/elevation/heightmap_4m.png"))).astype(np.float64)

    def th(x, z):  # bilinear, game y (elevation - ground)
        c = (np.asarray(x) - hm["top_left_x_m"]) / hm["px_m"] - 0.5
        r = (np.asarray(z) - hm["top_left_z_m"]) / hm["px_m"] - 0.5
        c0 = np.clip(np.floor(c).astype(int), 0, img.shape[1] - 2)
        r0 = np.clip(np.floor(r).astype(int), 0, img.shape[0] - 2)
        fc, fr = np.clip(c - c0, 0, 1), np.clip(r - r0, 0, 1)
        v = (img[r0, c0] * (1 - fc) * (1 - fr) + img[r0, c0 + 1] * fc * (1 - fr) + img[r0 + 1, c0] * (1 - fc) * fr + img[r0 + 1, c0 + 1] * fc * fr)
        return hm["min_m"] + v / 65535 * hm["vertical_scale_m"] - geo.GROUND_M
    return th


# ------------------------------------------------------------------ styling
def facet_uvs(T, base_y, seed, grade_y):
    """T (n,3,3) local tris (x, y, z; y up). Returns per-vertex uv (n,3,2), uv2 (n,3,2), normals (n,3,3)."""
    n = len(T)
    nr = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    ln = np.linalg.norm(nr, axis=1, keepdims=True)
    nr = nr / np.maximum(ln, 1e-12)
    uv = np.zeros((n, 3, 2))
    uv2 = np.zeros((n, 3, 2))
    uv[:, :, 0] = seed
    uv2[:, :, 0] = grade_y  # window rows / plinth / shopfront band start at the visible ground
    uv2[:, :, 1] = base_y + T[:, :, 1].max()
    wall = np.abs(nr[:, 1]) < 0.5
    wi = np.nonzero(wall)[0]
    if len(wi):
        h = nr[wi][:, [0, 2]]
        h = h / np.maximum(np.linalg.norm(h, axis=1, keepdims=True), 1e-9)
        ang = np.round(np.degrees(np.arctan2(h[:, 1], h[:, 0])) / 2.0).astype(int)
        d = np.round((h[:, 0] * T[wi, 0, 0] + h[:, 1] * T[wi, 0, 2]) / 0.15).astype(int)
        key = ang * 100000 + d
        for k in np.unique(key):
            fi = wi[key == k]
            hh = h[key == k][0]
            t = np.array([-hh[1], hh[0]])  # horizontal axis along the wall
            # split one plane into connected facets (shared vertices)
            V = np.round(T[fi].reshape(-1, 3) * 50).astype(np.int64)
            u_, inv = np.unique(V, axis=0, return_inverse=True)
            tri = inv.ravel().reshape(-1, 3)
            m = len(u_)
            r = np.concatenate([tri[:, 0], tri[:, 1]])
            c = np.concatenate([tri[:, 1], tri[:, 2]])
            nc, lab = connected_components(coo_matrix((np.ones(len(r)), (r, c)), shape=(m, m)), directed=False)
            tl = lab[tri[:, 0]]
            for f in range(nc):
                ff = fi[tl == f]
                a = T[ff][:, :, 0] * t[0] + T[ff][:, :, 2] * t[1]
                a0, L = a.min(), a.max() - a.min()
                uv[ff, :, 0] = math.floor(L) + seed
                uv[ff, :, 1] = a - a0
                uv2[ff, :, 1] = base_y + T[ff][:, :, 1].max()
    return uv, uv2, np.repeat(nr[:, None, :], 3, 1)


def orient(T, fp_local):
    """Flip walls whose normal points into the footprint (SketchUp reversed faces)."""
    nr = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    nr /= np.maximum(np.linalg.norm(nr, axis=1, keepdims=True), 1e-12)
    wall = np.abs(nr[:, 1]) < 0.5
    c = T.mean(1)
    probe = c[:, [0, 2]] + nr[:, [0, 2]] * 0.25
    back = c[:, [0, 2]] - nr[:, [0, 2]] * 0.25
    fpb = fp_local.buffer(-0.05)
    inside_f = shapely.contains_xy(fpb, probe[:, 0], probe[:, 1])
    inside_b = shapely.contains_xy(fpb, back[:, 0], back[:, 1])
    flip = wall & inside_f & ~inside_b
    flip |= (nr[:, 1] < -0.5) & (c[:, 1] > T[:, :, 1].max() - 0.3)  # top faces facing down
    T = T.copy()
    T[flip] = T[flip][:, [0, 2, 1]]
    return T, int(flip.sum())


def rings(g):
    for p in polys_of(g):
        yield np.asarray(p.exterior.coords)[:-1]
        for r in p.interiors:
            yield np.asarray(r.coords)[:-1]


def prism_tris(region, y0, y1, cap):
    """Walls of region (shapely, local xz) from y0 to y1, plus a cap polygon at y1. -> (n,3,3)."""
    out = []
    for ring in rings(region):
        a = ring
        b = np.roll(ring, -1, 0)
        for p, q in zip(a, b):
            if np.hypot(*(q - p)) < 0.05:
                continue
            A, B = [p[0], y0, p[1]], [q[0], y0, q[1]]
            C, D = [q[0], y1, q[1]], [p[0], y1, p[1]]
            out += [[A, B, C], [A, C, D]]
    if cap is not None and not cap.is_empty:
        tg = shapely.constrained_delaunay_triangles(cap)
        for t in getattr(tg, "geoms", []):
            c = np.asarray(t.exterior.coords)[:3]
            out.append([[c[0][0], y1, c[0][1]], [c[1][0], y1, c[1][1]], [c[2][0], y1, c[2][1]]])
    return np.array(out, float).reshape(-1, 3, 3)


def lod1_tris(T, fp_local):
    nr = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    nr /= np.maximum(np.linalg.norm(nr, axis=1, keepdims=True), 1e-12)
    roof = nr[:, 1] > 0.3
    top = T[:, :, 1].max()
    rp = []
    if roof.any():
        R = T[roof]
        xz = R[:, :, [0, 2]]
        area = 0.5 * np.abs((xz[:, 1, 0] - xz[:, 0, 0]) * (xz[:, 2, 1] - xz[:, 0, 1]) - (xz[:, 2, 0] - xz[:, 0, 0]) * (xz[:, 1, 1] - xz[:, 0, 1]))
        k = area > 0.05
        for tri, hgt, ar in zip(xz[k], R[k][:, :, 1].max(1), area[k]):
            rp.append((hgt, ar, tri))
    if not rp:
        levels = [top]
    else:
        hs = np.array([r[0] for r in rp])
        ws = np.array([r[1] for r in rp])
        order = np.argsort(hs)
        cl = []  # [weighted sum, weight, max]
        for i in order:
            if cl and hs[i] - cl[-1][2] < 2.0:
                cl[-1][0] += hs[i] * ws[i]; cl[-1][1] += ws[i]; cl[-1][2] = hs[i]
            else:
                cl.append([hs[i] * ws[i], ws[i], hs[i], hs[i]])
        while len(cl) > LOD1_TIERS:  # merge the pair of neighbours with the least area
            j = min(range(len(cl) - 1), key=lambda j: min(cl[j][1], cl[j + 1][1]))
            a, b = cl[j], cl[j + 1]
            cl[j] = [a[0] + b[0], a[1] + b[1], b[2], a[3]]
            del cl[j + 1]
        levels = [c[2] for c in cl]
        mins = [c[3] for c in cl]
    regions = [fp_local.simplify(0.75).buffer(0)]
    for li in range(1, len(levels)):
        sel = [shapely.polygons(np.concatenate([r[2], r[2][:1]])) for r in rp if r[0] >= mins[li] - 0.5]
        reg = shapely.union_all(shapely.buffer(sel, 0.05, join_style="mitre")).buffer(-0.05, join_style="mitre").simplify(0.75).buffer(0) if sel else Polygon()
        reg = reg.intersection(regions[-1]).buffer(0)
        reg = shapely.MultiPolygon([p for p in polys_of(reg) if p.area > 4.0]) if polys_of(reg) else Polygon()
        if reg.is_empty:
            break
        regions.append(reg)
    out = []
    y0 = -SKIRT
    for i, reg in enumerate(regions):
        y1 = levels[i]
        nxt = regions[i + 1] if i + 1 < len(regions) else None
        cap = reg.difference(nxt).buffer(0) if nxt is not None else reg
        out.append(prism_tris(reg, y0, y1, cap))
        y0 = y1
    return np.concatenate(out) if out else np.zeros((0, 3, 3))


def skirt_tris(fp_local):
    return prism_tris(fp_local.simplify(0.05).buffer(0), -SKIRT, 0.02, None)


def canal_tower(T, uv, uv2, seed):
    """101 N Main above the Methodical podium. The City mesh spans several buildings.
    Project just the outer tower walls onto the same bays in both LODs and the far tile.
    The measured roof corners are local XZ, clockwise from the plaza's north end.
    """
    corners = np.array([[43.266, -34.043], [35.176, -12.931], [-16.927, -32.401], [-9.555, -53.008]])
    # The shaft starts at local y=12.87; LOD1 also splits it horizontally at y=20.93.
    low = T[:, :, 1].min(1)
    shaft = (low > 12.8) & (low < 22) & (np.ptp(T[:, :, 1], axis=1) > 5)
    # P. Hughes, Wikimedia Commons: Greenville - 101 N. Main St.jpg (ends: 14 strips, sides: 36).
    for side, bays in enumerate((14, 36, 14, 36)):
        start = corners[side]
        edge = corners[(side + 1) % 4] - start
        delta = T[:, :, [0, 2]] - start
        distance = delta @ np.array([-edge[1], edge[0]]) / np.linalg.norm(edge)
        wall = shaft & (np.abs(distance).max(1) < .06)
        along = delta[wall] @ edge / (edge @ edge)
        if not len(along) or abs(along.min()) > .003 or abs(along.max() - 1) > .003:
            raise ValueError("Recheck the Canal tower elevations against the survey")
        # Negative face ID selects fluted office walls in building.gdshader. Apply
        # before welding so a shared podium corner keeps its own original mapping.
        uv[wall, :, 0] = seed - (side + 2)
        uv[wall, :, 1] = along * bays
        uv2[wall] = [32.68, 86.41]


def pack(T, col, base_y, seed, grade_y, canal=False):
    uv, uv2, nr = facet_uvs(T, base_y, seed, grade_y)
    if canal:
        canal_tower(T, uv, uv2, seed)
    pos = T.reshape(-1, 3)
    nrm = nr.reshape(-1, 3)
    uvv = uv.reshape(-1, 2)
    uv2v = uv2.reshape(-1, 2)
    key = np.concatenate([np.round(pos * 1000), np.round(nrm * 1000), np.round(uvv * 1000), np.round(uv2v * 1000)], 1).astype(np.int64)
    u, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    # the raw sRGB numbers, as world_builder's boxes feed Color("#...") to building.gdshader (Godot's glTF importer
    # passes COLOR_0 through unconverted, checked in Godot 4.7.2)
    c = np.tile(np.append(col, 1.0), (len(first), 1))
    return {"pos": pos[first], "nrm": nrm[first], "uv": uvv[first], "uv2": uv2v[first], "col": c, "idx": inv.ravel().astype(np.uint32)}


def classify(T, fp, off, th):
    """bridge / skywalk / canopy: most of the footprint is covered from below by faces (a deck underside) standing more
    than 3 m above the game terrain (data/elevation heightmap) under them."""
    nr = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    ar = 0.5 * np.abs(nr[:, 1])
    nr /= np.maximum(np.linalg.norm(nr, axis=1, keepdims=True), 1e-12)
    c = T.mean(1) + off
    down = nr[:, 1] < -0.5
    flat = np.abs(nr[:, 1]) > 0.5
    ter = np.full(len(T), np.inf)
    if flat.any():
        ter[flat] = th(c[flat, 0], c[flat, 2])
    lifted = down & (c[:, 1] > ter + 3.0)
    ground = flat & (T[:, :, 1].max(1) + off[1] < ter + 1.5)
    share = float(ar[lifted].sum() / max(fp.area, 1e-6))
    gshare = float(ar[ground].sum() / max(fp.area, 1e-6))
    r = fp.minimum_rotated_rectangle
    q = np.asarray(r.exterior.coords)
    s = sorted([np.linalg.norm(q[1] - q[0]), np.linalg.norm(q[2] - q[1])])
    elong = s[1] / max(s[0], 0.1)
    if gshare < 0.2 and share > 0.5 and (elong > 2.5 or fp.area / max(r.area, 1e-6) < 0.5):
        return "bridge", round(share, 3)
    if gshare < 0.2 and share > 0.6:
        return "elevated", round(share, 3)
    return "building", round(share, 3)


def slugify(s):
    return re.sub(r"[^a-z0-9]+", "_", s.lower()).strip("_")[:40]


def main():
    t0 = time.time()
    info, b, tags = load()
    P = b["p"].reshape(-1, 3, 3).astype(np.float64)
    G = geo.model_to_game(P.reshape(-1, 3), info).reshape(-1, 3, 3)
    nc, tl, tv = islands(P)
    log("mesh islands: %d" % nc)
    fl = orient_consistent(tv, P)
    G[fl] = G[fl][:, [0, 2, 1]]
    log("winding: %d of %d triangles flipped to consistent outward shells" % (fl.sum(), len(fl)))
    order = np.argsort(tl, kind="stable")
    starts = np.searchsorted(tl[order], np.arange(nc + 1))
    isl = [order[starts[i]:starts[i + 1]] for i in range(nc)]
    fps = [footprint(G[ix]) for ix in isl]
    area = np.array([f.area for f in fps])
    tree = STRtree(fps)
    uf = UF(nc)
    for i in range(nc):
        if area[i] < 0.5:
            continue
        for j in tree.query(fps[i]):
            if j <= i or area[j] < 0.5:
                continue
            ov = fps[i].intersection(fps[j]).area
            if ov > 0.5 * min(area[i], area[j]):
                uf.u(i, j)
    orphans = 0
    for i in range(nc):  # vertical-only fragments (no footprint): into the building their centroid stands in
        if area[i] >= 0.5:
            continue
        c = G[isl[i]].reshape(-1, 3).mean(0)
        pt = Point(c[0], c[2])
        hit = [j for j in tree.query(pt.buffer(0.5)) if area[j] >= 0.5 and fps[j].buffer(0.5).contains(pt)]
        if hit:
            uf.u(i, hit[0])
        else:
            orphans += 1
    groups = defaultdict(list)
    for i in range(nc):
        if area[uf.f(i)] >= 0.5 or area[i] >= 0.5:
            groups[uf.f(i)].append(i)
    blds, dropped = [], Counter()
    for root, members in groups.items():
        ix = np.concatenate([isl[m] for m in members])
        T = G[ix]
        fp = shapely.union_all([fps[m] for m in members if area[m] >= 0.5]).buffer(0)
        H = T[:, :, 1].max() - T[:, :, 1].min()
        if fp.is_empty:
            dropped["no footprint"] += 1
            continue
        if H < MIN_H:
            dropped["flat (< %.0f m): plaza / slab" % MIN_H] += 1
            continue
        if fp.area < 4.0:
            dropped["tiny (< 4 m2)"] += 1
            continue
        blds.append({"ix": ix, "fp": fp, "members": members, "tagset": Counter(tags[t] for t in b["tag"][ix])})
    log("buildings: %d (merged from %d islands; dropped %s; %d orphan fragments)" % (len(blds), nc, dict(dropped), orphans))

    # ---- verification / matching
    allfp = shapely.union_all([x["fp"] for x in blds])
    bounds = allfp.bounds
    cpolys, cprops = county_footprints(bounds)
    ctree = STRtree(cpolys)
    gfps = game_footprints(bounds)
    gtree = STRtree([g[1] for g in gfps])
    lms = json.load(open(os.path.join(ROOT, "game/data/landmarks.json")))
    th = heightmap()
    lrects = landmark_rects()
    from shapely.geometry import LineString
    w = json.load(open(os.path.join(ROOT, "game/data/world.json")))
    rlines = [LineString(r["pts"]) for r in w["roads"] if len(r["pts"]) > 1 and r["class"] not in ("pedestrian", "footway", "path", "cycleway", "steps")]
    rtree = STRtree(rlines)
    names_used = Counter()
    ver = []
    for bd in blds:
        fp = bd["fp"]
        best = (0, -1)
        for j in ctree.query(fp):
            ov = fp.intersection(cpolys[j]).area
            if ov > best[0]:
                best = (ov, j)
        bd["county"] = None
        if best[1] >= 0:
            j = best[1]
            iou = best[0] / fp.union(cpolys[j]).area
            dc = fp.centroid.distance(cpolys[j].centroid)
            bd["county"] = {"iou": round(iou, 3), "centroid_err_m": round(dc, 2), "name": cprops[j].get("name"),
                            "base_elev_m": round(cprops[j].get("base_elev_ft", 0) * 0.3048, 2) if cprops[j].get("base_elev_ft") else None,
                            "height_m": round(cprops[j].get("height_ft", 0) * 0.3048, 2)}
        bd["landmark"] = [lm["id"] for lm in lms if fp.buffer(3.0).contains(Point(lm["x"], lm["z"]))]
    # ---- geometry, files
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        if f.endswith(".glb") or f.endswith(".glb.import"):
            os.remove(os.path.join(OUT, f))
    os.makedirs(os.path.join(OUT, "tiles"), exist_ok=True)
    for f in os.listdir(os.path.join(OUT, "tiles")):
        os.remove(os.path.join(OUT, "tiles", f))
    cat = []
    tiles = defaultdict(list)
    tot0 = tot1 = flips = 0
    blds.sort(key=lambda x: (x["fp"].centroid.x, x["fp"].centroid.y))
    for bd in blds:
        fp = bd["fp"]
        c = fp.centroid
        T = bd["ix"]
        T = G[T].copy()
        base = T[:, :, 1].min()
        T[:, :, 0] -= c.x
        T[:, :, 2] -= c.y
        T[:, :, 1] -= base
        fpl = saff.translate(fp, -c.x, -c.y)
        nf = 0
        flips += nf
        kind, lift = classify(T, fp, np.array([c.x, base, c.y]), th)
        if kind != "building" and (bd["county"] or {}).get("iou", 0) > 0.5:
            kind = "building"  # a county building footprint under it: a building on a slope / over a void
        if kind == "building" and (bd["county"] or {}).get("iou", 0) < 0.3:  # road bridges: a street runs along it
            q = np.asarray(fp.minimum_rotated_rectangle.exterior.coords)
            sd = sorted([np.linalg.norm(q[1] - q[0]), np.linalg.norm(q[2] - q[1])])
            rl = sum(rlines[j].intersection(fp).length for j in rtree.query(fp))
            if sd[1] / max(sd[0], 0.1) >= 2.5 and rl > 0.5 * sd[1]:
                kind = "bridge"
        nm = (bd["county"] or {}).get("name") if (bd["county"] or {}).get("iou", 0) > 0.3 else None
        base_slug = slugify(nm) if nm else "dt_%s%04d_%s%04d" % ("m" if c.x < 0 else "p", abs(round(c.x)), "m" if c.y < 0 else "p", abs(round(c.y)))
        names_used[base_slug] += 1
        slug = base_slug if names_used[base_slug] == 1 else "%s_%d" % (base_slug, names_used[base_slug])
        if slug == "dt_p0105_m0696":
            # The upper bay over North Laurens projects 1.77 m beyond the ground floor.
            # Keep the detailed survey and its origin. Use the street wall for the skirt,
            # collision, LOD1 and the catalogue consumed by the Three.js frontage kit.
            mask = Polygon([(125.9, -665.5), (128.73, -673.3), (132., -672.), (129., -664.)])
            corrected = max(polys_of(fp.difference(mask)), key=lambda p: p.area).simplify(.05)
            if not 10.7 < fp.area - corrected.area < 11.3:
                raise ValueError("Recheck North Laurens ground floor against the new survey")
            fp = bd["fp"] = corrected
            fpl = saff.translate(fp, -c.x, -c.y)
        height = float(T[:, :, 1].max())
        seed = h01(slug, "seed")
        pal = TALL if height > 18.0 else LOW
        col = hexcol(pal[int(h01(slug, "col") * len(pal)) % len(pal)])
        base_y = float(base)  # game y of the surveyed base (elevation - 275.5)
        L0 = np.concatenate([T, skirt_tris(fpl)])
        L1 = lod1_tris(T, fpl)
        if len(L1) >= len(L0) * 0.9 or len(L1) == 0:
            L1 = L0
        if len(L1) > LOD1_CAP:
            L1 = L1[:LOD1_CAP]
        ring0 = np.asarray(polys_of(fp)[0].exterior.coords) if polys_of(fp) else np.zeros((1, 2))
        tmin = float(th(ring0[:, 0], ring0[:, 1]).min())
        grade_y = min(max(base_y, tmin), base_y + 0.5 * height)
        canal = slug == "dt_p0105_m0696"
        m0 = pack(L0, col, base_y, seed, grade_y, canal)
        m1 = pack(L1, col, base_y, seed, grade_y)
        coll = {"name": slug + "_hull-colonly", "pos": m1["pos"], "idx": m1["idx"], "collision_only": True}
        if canal:  # keep the exact surveyed hull, including its original index buffer
            m1 = pack(L1, col, base_y, seed, grade_y, canal=True)
        glb.write(os.path.join(OUT, slug + ".glb"), [dict(m0, name=slug), coll])
        glb.write(os.path.join(OUT, slug + "_lod1.glb"), [dict(m1, name=slug + "_lod1")])
        k = (math.floor(c.x / TILE), math.floor(c.y / TILE))
        if kind == "building" and under_landmark(lrects, c.x, c.y) is None:
            tiles[k].append((slug, m1, np.array([c.x, base_y, c.y])))
        n0, n1 = len(m0["idx"]) // 3, len(m1["idx"]) // 3
        tot0 += n0
        tot1 += n1
        pgs = [np.round(np.asarray(p.simplify(0.1).exterior.coords)[:-1], 2).tolist() for p in sorted(polys_of(fp), key=lambda p: -p.area)]
        ter = th(np.array([q[0] for q in pgs[0]]), np.array([q[1] for q in pgs[0]]))
        cat.append({
            "slug": slug, "path": "res://assets/v2/downtown/%s.glb" % slug, "lod1": "res://assets/v2/downtown/%s_lod1.glb" % slug,
            "position": [round(c.x, 3), round(base_y, 3), round(c.y, 3)], "tile": list(k),
            "footprint": pgs, "footprint_area_m2": round(fp.area, 1), "height_m": round(height, 2),
            "base_elev_m": round(base + geo.GROUND_M, 2), "grade_y": round(grade_y, 3), "terrain_under_footprint_y": [round(float(ter.min()), 2), round(float(ter.max()), 2)],
            "tris_lod0": n0, "tris_lod1": n1, "lod1_ratio": round(n1 / max(n0, 1), 3),
            "colour": "#%02X%02X%02X" % tuple(int(round(v * 255)) for v in col), "seed": round(seed, 4),
            "source": {"model": "Downtown Design District - Comprehensive Model.skp", "group": "BUILDINGS", "islands": len(bd["members"]),
                       "tags": dict(bd["tagset"])},
            "kind": kind, "under_landmark": under_landmark(lrects, c.x, c.y), "elevated_underside_share": lift, "county_match": bd["county"], "landmarks": bd["landmark"], "textures": [],
        })
    # per-tile merged LOD1 (one draw call per tile for the far ring): glb node at the tile centre (y 0), so instanced
    # with an identity transform its vertices land at their world positions
    tcat = []
    for k, items in sorted(tiles.items()):
        ms = []
        for slug, m1, off in items:
            mm = dict(m1)
            mm["pos"] = m1["pos"] + off
            ms.append(mm)
        ctr = np.array([(k[0] + 0.5) * TILE, 0.0, (k[1] + 0.5) * TILE])  # node at the tile centre (visibility ranges)
        pos = np.concatenate([m["pos"] for m in ms]) - ctr
        idx, o = [], 0
        for m in ms:
            idx.append(m["idx"] + o)
            o += len(m["pos"])
        merged = {"name": "downtown_tile_%d_%d" % k, "pos": pos, "nrm": np.concatenate([m["nrm"] for m in ms]),
                  "col": np.concatenate([m["col"] for m in ms]), "uv": np.concatenate([m["uv"] for m in ms]),
                  "uv2": np.concatenate([m["uv2"] for m in ms]), "idx": np.concatenate(idx), "translation": ctr}
        fn = "tiles/tile_%d_%d_lod1.glb" % k
        glb.write(os.path.join(OUT, fn), [merged])
        tcat.append({"tile": list(k), "path": "res://assets/v2/downtown/" + fn, "buildings": [s for s, _, _ in items], "tris": len(merged["idx"]) // 3})
    # suppression stats: game footprints (game/data/buildings.json) covered > 50% by the downtown footprints
    dtree = STRtree([x["fp"] for x in blds])
    sup = 0
    for i, pg, d in gfps:
        ov = sum(pg.intersection(blds[j]["fp"]).area for j in dtree.query(pg))
        if ov > 0.5 * pg.area:
            sup += 1
    good = [x["county_match"] for x in cat if x["county_match"] and x["county_match"]["iou"] > 0.6]
    errs = np.array([g["centroid_err_m"] for g in good])
    dz = np.array([x["base_elev_m"] - x["county_match"]["base_elev_m"] for x in cat if x["county_match"] and x["county_match"]["iou"] > 0.6 and x["county_match"]["base_elev_m"]])
    summary = {
        "buildings": len(cat), "kinds": dict(Counter(x["kind"] for x in cat)),
        "tris_lod0_buildings_only": sum(x["tris_lod0"] for x in cat if x["kind"] == "building"),
        "tris_lod1_buildings_only": sum(x["tris_lod1"] for x in cat if x["kind"] == "building"), "tris_lod0": tot0, "tris_lod1": tot1, "tiles": len(tcat), "walls_flipped": flips,
        "game_footprints_in_bounds": len(gfps), "game_footprints_suppressed_gt50pct": sup,
        "county_match_iou_gt_0.6": len(good), "centroid_err_m_p50_p90": [round(float(np.percentile(errs, 50)), 2), round(float(np.percentile(errs, 90)), 2)],
        "base_minus_county_base_m_p5_p50_p95": [round(float(v), 2) for v in np.percentile(dz, [5, 50, 95])],
        "placeable": sum(1 for x in cat if x["kind"] == "building" and not x["under_landmark"]),
        "under_landmark_glbs": dict(Counter(x["under_landmark"] for x in cat if x["under_landmark"])),
        "landmarks_covered": sorted({l for x in cat for l in x["landmarks"]}),
    }
    catalog = {
        "schema_version": 1,
        "source": "City of Greenville, Downtown Design District - Comprehensive Model.skp (SketchUp 2025, georeferenced; "
                  "BUILDINGS massing group). Converted with assets-src/downtown (SketchUp C API via Wine) -> build_downtown.py.",
        "frame": "game frame (data/geo/frame.json): X east, Z south, Y = elevation - 275.5 m; position = footprint centroid at the "
                 "surveyed base (glb origin, +Y up). footprint: world XZ rings (first = the main part).",
        "shader": "res://world/building.gdshader: COLOR wall colour (sRGB numbers, as the boxes), UV = (floor(facet length) + seed, m along facet), "
                  "UV2 = (grade_y: the game terrain low point under the footprint, or the base if higher; facet top y) in world "
                  "metres assuming the node sits at `position`.",
        "lod1_beyond_m": 150.0, "tile_m": TILE, "summary": summary, "tiles": tcat, "buildings": cat,
    }
    json.dump(catalog, open(os.path.join(OUT, "downtown_catalog.json"), "w"), indent=1)
    log(json.dumps(summary, indent=1))
    log("done in %.0f s" % (time.time() - t0))


if __name__ == "__main__":
    main()
