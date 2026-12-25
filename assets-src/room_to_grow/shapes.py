"""Rounded, chunky solids for Tina's play yard (numpy only), on top of the fishing kit's lofts and balls.

A part is a dict {pos, idx, col, nrm}: meters, y up, a thing's front to -Z, col = (r, g, b, finish), sRGB.
finish (alpha, read by game/content/room_to_grow/art/paint.gdshader): 1 matte wood and cloth, .8 leaves, .5 glossy paint,
.65 loose ground (sand, chips).
"""
import json, struct, sys
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "assets-src" / "fishing"))
import solids as S  # noqa: E402
from solids import rot  # noqa: E402

MATTE, LEAF, GLOSS, LOOSE = 1.0, .8, .5, .65


def rgb(c, finish=MATTE):
    return S.hexed(c, finish) if isinstance(c, str) else np.asarray(c, float)


def tint(c, k):
    """lighter (k > 0) or darker, towards warm cream and plum rather than white and black"""
    a = rgb(c)[:3]
    b = rgb("#fff3d6" if k > 0 else "#4a2c3a")[:3]
    a = a + (b - a) * abs(k)
    return "#%02x%02x%02x" % tuple(int(round(v * 255)) for v in a)


def closed(p):
    """faces look outwards, normals are smooth within the part"""
    P, I = p["pos"], p["idx"]
    c = P.mean(0)
    vol = np.einsum("ij,ij->", P[I[:, 0]] - c, np.cross(P[I[:, 1]] - c, P[I[:, 2]] - c))
    if vol < 0: p = {**p, "idx": I[:, ::-1]}
    return sheet(p)


def sheet(p, crease=.35):
    return {"pos": p["pos"], "idx": p["idx"], "col": p["col"], "nrm": S.normals(p, crease)}


def both(p):
    """a thin thing seen from either side"""
    n = len(p["pos"])
    return {"pos": np.concatenate([p["pos"]] * 2), "col": np.concatenate([p["col"]] * 2),
            "idx": np.concatenate([p["idx"], p["idx"][:, ::-1] + n]), "nrm": np.concatenate([p["nrm"], -p["nrm"]])}


def join(*parts):
    flat = []
    for p in parts:
        if p is None: continue
        flat += p if isinstance(p, list) else [p]
    out, base = {k: [] for k in ("pos", "idx", "col", "nrm")}, 0
    for p in flat:
        for k in ("pos", "col", "nrm"): out[k].append(p[k])
        out["idx"].append(p["idx"] + base)
        base += len(p["pos"])
    return {k: np.concatenate(v) for k, v in out.items()}


def move(p, at=(0, 0, 0), turn=None, scale=1.0):
    k = np.broadcast_to(np.asarray(scale, float), 3)
    pos, nrm = p["pos"] * k, p["nrm"] / k
    if turn is not None: pos, nrm = pos @ np.asarray(turn).T, nrm @ np.asarray(turn).T
    nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
    idx = p["idx"][:, ::-1] if np.prod(k) < 0 else p["idx"]
    return {"pos": pos + np.asarray(at, float), "idx": idx, "col": p["col"], "nrm": nrm}


def yaw(a): return rot((0, 1, 0), a)


# ---- solids ------------------------------------------------------------------------------------------------------------
def rbox(size, at=(0, 0, 0), col="#ffffff", r=None, turn=None, finish=MATTE, n=1):
    """a box with round edges: no thing in a play yard has a corner to bump into"""
    h = np.asarray(size, float) / 2
    r = min(h.min() * .98, min(.05, h.min() * .75) if r is None else r)
    ang = np.linspace(-np.pi / 4, 0, n + 1)
    P, I = [], []
    for ax in range(3):
        for s in (-1, 1):
            u, v = (ax + 1) % 3, (ax + 2) % 3
            steps = [(-1, a) for a in ang] + [(1, -a) for a in ang[::-1]]
            m = len(steps)
            base = len(P)
            for (sv, av) in steps:
                for (su, au) in steps:
                    d = np.zeros(3); d[ax] = s; d[u] = np.tan(au); d[v] = np.tan(av)
                    d /= np.linalg.norm(d)
                    c = np.zeros(3); c[ax] = s * (h[ax] - r); c[u] = su * (h[u] - r); c[v] = sv * (h[v] - r)
                    P.append(np.concatenate([c + d * r, d]))
            for j in range(m - 1):
                for i in range(m - 1):
                    k = base + j * m + i
                    q = [k, k + 1, k + m + 1, k + m]
                    if s < 0: q = q[::-1]
                    I += [(q[0], q[1], q[2]), (q[0], q[2], q[3])]
    P = np.array(P)
    p = {"pos": P[:, :3], "nrm": P[:, 3:], "idx": np.array(I), "col": np.tile(rgb(col, finish), (len(P), 1))}
    return move(p, at, turn)


def log(a, b, r, col="#c48a52", end=None, n=9, finish=MATTE, taper=1.0):
    """a round timber from a to b, its ends softened and paler"""
    a, b = np.asarray(a, float), np.asarray(b, float)
    L = np.linalg.norm(b - a); d = (b - a) / L
    e = min(r * .35, L * .2)
    s = [0, e * .3, e, L - e, L - e * .3, L]
    k = [.62, .88, 1, taper, .88 * taper, .62 * taper]
    p = S.tube([a + d * t for t in s], [r * q for q in k], col, finish, n)
    p = closed(p)
    if end is not None:
        c = p["col"].copy()
        c[:(n + 1)] = rgb(end, finish); c[5 * (n + 1):6 * (n + 1)] = rgb(end, finish); c[-2:] = rgb(end, finish)
        p["col"] = c
    return p


def hose(path, r, col, n=7, finish=MATTE, flat=1.0):
    return closed(S.tube(path, r, col, finish, n, flat))


def ball(at, r, col, n=12, m=8, finish=MATTE, turn=None):
    return closed(S.ball(at, r, col, finish, n, m, turn))


def lathe(profile, col, at=(0, 0, 0), n=16, finish=MATTE, turn=None, crease=.35):
    p = S.lathe(profile, [c for c in col] if isinstance(col, (list, tuple)) else col, finish, n)
    P, I = p["pos"], p["idx"]
    c = np.array([0, (profile[0][1] + profile[-1][1]) / 2, 0])
    if np.einsum("ij,ij->", P[I[:, 0]] - c, np.cross(P[I[:, 1]] - c, P[I[:, 2]] - c)) < 0: p["idx"] = I[:, ::-1]
    return move(sheet(p, crease), at, turn)


def bush(at, r, col, seed=0, n=12, m=8, bumps=.16):
    """a clump of leaves: a ball pushed in and out, paler to the light"""
    rs = np.random.default_rng(seed)
    p = S.ball((0, 0, 0), 1.0, col, LEAF, n, m)
    d = p["pos"]
    w = rs.normal(size=(5, 3)) * 2.6; f = rs.uniform(0, 6.28, 5)
    k = 1 + bumps * sum(np.sin(d @ w[i] + f[i]) for i in range(5)) / 2.2
    q = d * k[:, None] * np.broadcast_to(np.asarray(r, float), 3)
    c = p["col"].copy()
    light = np.clip(.5 + .5 * d[:, 1], 0, 1)[:, None]
    lo, hi = rgb(tint(col, -.28))[:3], rgb(tint(col, .22))[:3]
    c[:, :3] = lo + (hi - lo) * light
    p = {**p, "pos": q + np.asarray(at, float), "col": c}
    m = p["pos"].mean(0); I = p["idx"]
    if np.einsum("ij,ij->", p["pos"][I[:, 0]] - m, np.cross(p["pos"][I[:, 1]] - m, p["pos"][I[:, 2]] - m)) < 0: p["idx"] = I[:, ::-1]
    return sheet(p, -1)


def leaf(at, length, wide, col, lift=.6, turn=0.0, curl=.5, n=5):
    """a single leaf that rises and bends over"""
    t = np.linspace(0, 1, n)
    w = wide * np.sin(np.pi * np.clip(t * .92 + .06, 0, 1)) ** .8
    a = lift + (lift * -curl - lift) * t
    y = np.cumsum(np.sin(a)) / n * length; x = np.cumsum(np.cos(a)) / n * length
    P, C = [], []
    for k in range(n):
        for s in (-1, 0, 1):
            P.append((s * w[k], y[k] - (.18 * w[k] if s == 0 else 0), -x[k]))
            C.append(rgb(tint(col, -.18 + .34 * t[k]), LEAF))
    p = sheet({"pos": np.array(P), "idx": S.grid(n, 3), "col": np.array(C)}, -1)
    return both(move(p, at, yaw(turn)))


def flat(points, y, col, finish=MATTE, up=(0, 1, 0)):
    """a flat outline (x, z) lying at height y, as a fan"""
    P = np.array([(x, y, z) for x, z in points] + [(np.mean([p[0] for p in points]), y, np.mean([p[1] for p in points]))])
    n = len(points)
    I = np.array([(n, (k + 1) % n, k) for k in range(n)])
    if np.cross(P[I[0, 1]] - P[I[0, 0]], P[I[0, 2]] - P[I[0, 0]])[1] < 0: I = I[:, ::-1]
    return {"pos": P, "idx": I, "col": np.tile(rgb(col, finish), (n + 1, 1)), "nrm": np.tile((0, 1.0, 0), (n + 1, 1))}


def tri(a, b, c, col, thick=.012):
    """a pennant of cloth"""
    P = np.array([a, b, c], float)
    n = np.cross(P[1] - P[0], P[2] - P[0]); n /= np.linalg.norm(n)
    p = {"pos": P, "idx": np.array([(0, 1, 2)]), "col": np.tile(rgb(col), (3, 1)), "nrm": np.tile(n, (3, 1))}
    return both(p)


# ---- painted letters -----------------------------------------------------------------------------------------------------
_faces = {}


def words(text, height, col, at=(0, 0, 0), turn=None, weight=800, wide=None, finish=MATTE):
    """painted letters on the plane that looks to -Z, middle of the line at `at`; in the game's heading face"""
    from fontTools.ttLib import TTFont
    from fontTools.varLib.instancer import instantiateVariableFont
    from fontTools.pens.recordingPen import DecomposingRecordingPen
    from shapely import constrained_delaunay_triangles
    from shapely.geometry import Polygon
    if weight not in _faces:
        f = TTFont(ROOT / "game/ui/fonts/sourcesans3/SourceSans3.ttf")
        _faces[weight] = instantiateVariableFont(f, {"wght": weight})
    font = _faces[weight]
    glyphs, cmap, cap = font.getGlyphSet(), font.getBestCmap(), font["OS/2"].sCapHeight
    dx, T = 0.0, []
    for ch in text:
        name = cmap[ord(ch)]
        pen = DecomposingRecordingPen(glyphs); glyphs[name].draw(pen)
        rings, cur = [], []
        for op, a in pen.value:
            if op == "moveTo": cur = [a[0]]
            elif op == "lineTo": cur.append(a[0])
            elif op == "qCurveTo":
                pts = [cur[-1]] + list(a)
                for i in range(1, len(pts) - 1):
                    p0 = cur[-1]; c = pts[i]
                    e = pts[i + 1] if i == len(pts) - 2 else ((c[0] + pts[i + 1][0]) / 2, (c[1] + pts[i + 1][1]) / 2)
                    for t in (.34, .67, 1): cur.append(tuple((1 - t) ** 2 * p0[j] + 2 * t * (1 - t) * c[j] + t * t * e[j] for j in (0, 1)))
            elif op in ("closePath", "endPath"): rings.append(cur)
        shape, holes = Polygon(), Polygon()          # outlines may overlap: which way round they run tells ink from hole
        for r in rings:
            if len(r) < 3: continue
            turn_ = sum(r[i - 1][0] * r[i][1] - r[i][0] * r[i - 1][1] for i in range(len(r)))
            if turn_ < 0: shape = shape.union(Polygon(r).buffer(0))
            else: holes = holes.union(Polygon(r).buffer(0))
        shape = shape.difference(holes)
        if not shape.is_empty:
            for g in constrained_delaunay_triangles(shape.simplify(5)).geoms:
                T.append([(x + dx, y) for x, y in list(g.exterior.coords)[:3]])
        dx += glyphs[name].width + 22
    T = np.array(T); k = height / cap
    span = (dx - 22) * k
    squeeze = min(1.0, wide / span) if wide else 1.0
    T = (T - (( dx - 22) / 2, cap / 2)) * (k * squeeze, k)
    P = np.stack([-T[..., 0], T[..., 1], np.zeros(T.shape[:2])], -1).reshape(-1, 3)   # read from the front, the viewer looks to +Z
    I = np.arange(len(P)).reshape(-1, 3)
    n = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]])[:, 2]
    I = np.where((n > 0)[:, None], I[:, ::-1], I)
    p = {"pos": P, "idx": I, "col": np.tile(rgb(col, finish), (len(P), 1)), "nrm": np.tile((0, 0, -1.0), (len(P), 1))}
    return move(p, at, turn)


# ---- finish ----------------------------------------------------------------------------------------------------------------
def grounded(p, reach=.45, dark=.16):
    """a little shade near the ground, so that things stand on it"""
    c = p["col"].copy()
    k = np.clip(p["pos"][:, 1] / reach, 0, 1)[:, None]
    k = 1 - dark * (1 - k * k * (3 - 2 * k))
    c[:, :3] = c[:, :3] * k + rgb("#5a3b4a")[:3] * (1 - k) * .35
    return {**p, "col": c}


def _pad(b, c=b"\0"): return b + c * ((4 - len(b) % 4) % 4)


def sound(P, N, C, I):
    """No triangle whose corners look away from it or have no direction: such a corner gets its own vertex with the face's normal.
    (A normal that interpolates to nothing is an undefined light, and the bloom makes a white blob of it.)"""
    face = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]])
    face = face / np.maximum(np.linalg.norm(face, axis=1, keepdims=True), 1e-12)
    long = np.linalg.norm(N, axis=1)
    N = N / np.maximum(long, 1e-6)[:, None]
    bad = (np.einsum("ijk,ik->ij", N[I], face) < .15) | (long[I] < .5)
    t, k = np.nonzero(bad)
    if len(t) == 0: return P, N, C, I
    I = I.copy(); old = I[t, k]
    I[t, k] = len(P) + np.arange(len(t))
    return np.vstack([P, P[old]]), np.vstack([N, face[t]]), np.vstack([C, C[old]]), I


def write_glb(path, models):
    """{name: part} -> one node and one mesh each; returns triangles by name"""
    blob, views, accs, meshes, nodes, count = bytearray(), [], [], [], [], {}

    def add(a, target, comp, typ, ends=False, norm=False):
        a = np.ascontiguousarray(a)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, "target": target})
        blob.extend(_pad(a.tobytes()))
        acc = {"bufferView": len(views) - 1, "componentType": comp, "count": int(a.shape[0]), "type": typ}
        if norm: acc["normalized"] = True
        if ends: acc["min"], acc["max"] = a.min(0).astype(float).tolist(), a.max(0).astype(float).tolist()
        accs.append(acc)
        return len(accs) - 1

    for name, m in models.items():
        I = m["idx"]
        P = np.round(m["pos"], 5)
        area = np.linalg.norm(np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]), axis=1)
        I = I[area > 1e-8]
        P, N, C, I = sound(P, m["nrm"], m["col"], I)
        at = {"POSITION": add(P.astype(np.float32), 34962, 5126, "VEC3", True),
              "NORMAL": add(np.round(N, 5).astype(np.float32), 34962, 5126, "VEC3"),
              "COLOR_0": add(np.round(np.clip(C, 0, 1) * 255).astype(np.uint8), 34962, 5121, "VEC4", norm=True)}
        meshes.append({"name": name, "primitives": [{"attributes": at, "indices": add(I.astype(np.uint32).ravel(), 34963, 5125, "SCALAR"), "material": 0}]})
        nodes.append({"name": name, "mesh": len(meshes) - 1})
        count[name] = len(I)
    doc = {"asset": {"version": "2.0", "generator": "swamp-rabbit-surfers assets-src/room_to_grow"}, "scene": 0,
           "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes,
           "materials": [{"name": "room_to_grow", "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": .8}}],
           "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    js, bb = _pad(json.dumps(doc, separators=(",", ":")).encode(), b" "), bytes(blob)
    Path(path).write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(bb)) + struct.pack("<II", len(js), 0x4E4F534A) + js
                           + struct.pack("<II", len(bb), 0x004E4942) + bb)
    return count
