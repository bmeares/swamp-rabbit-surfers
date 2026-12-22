"""Small round solids for the fishing kit (numpy only): lofts, balls, tubes, fins, boxes; and a glTF writer for them.

A part is a dict of arrays {pos, uv, col, idx}. col is (r, g, b, gloss): sRGB paint that multiplies the picture, and how
wet or polished it is. Parts of one model are joined with `join`, normals are smoothed over touching corners.
"""
import json, struct
import numpy as np

WHITE_UV = (0.9985, 0.9985)      # a white corner of the paint sheet, for parts that carry their own colour


def hexed(c, gloss=0.25):
    c = c.lstrip("#")
    return np.array([int(c[i:i + 2], 16) / 255 for i in (0, 2, 4)] + [gloss], float)


def part(pos, idx, uv=None, col="#ffffff", gloss=0.25):
    pos = np.asarray(pos, float)
    n = len(pos)
    c = hexed(col, gloss) if isinstance(col, str) else np.asarray(col, float)
    return {"pos": pos, "idx": np.asarray(idx, np.int64).reshape(-1, 3),
            "uv": np.tile(WHITE_UV, (n, 1)) if uv is None else np.asarray(uv, float),
            "col": np.tile(c, (n, 1)) if c.ndim == 1 else c}


def join(*parts):
    out, base = {"pos": [], "idx": [], "uv": [], "col": []}, 0
    for p in parts:
        if p is None: continue
        for k in ("pos", "uv", "col"): out[k].append(p[k])
        out["idx"].append(p["idx"] + base)
        base += len(p["pos"])
    return {k: np.concatenate(v) for k, v in out.items()}


def moved(p, at=(0, 0, 0), turn=None, scale=1.0):
    q = dict(p)
    pos = p["pos"] * np.asarray(scale, float)
    if turn is not None: pos = pos @ np.asarray(turn).T
    q["pos"] = pos + np.asarray(at, float)
    if np.prod(np.broadcast_to(np.asarray(scale, float), 3)) < 0: q["idx"] = p["idx"][:, ::-1]
    return q


def rot(axis, a):
    x, y, z = np.asarray(axis, float) / np.linalg.norm(axis)
    c, s = np.cos(a), np.sin(a)
    C = 1 - c
    return np.array([[c + x * x * C, x * y * C - z * s, x * z * C + y * s],
                     [y * x * C + z * s, c + y * y * C, y * z * C - x * s],
                     [z * x * C - y * s, z * y * C + x * s, c + z * z * C]])


def grid(nu, nv, flip=False):
    """indices of a (nu x nv) grid of points, row by row"""
    i = np.arange((nu - 1) * nv).reshape(nu - 1, nv)[:, :-1].ravel()
    t = np.stack([i, i + 1, i + nv, i + 1, i + nv + 1, i + nv], 1).reshape(-1, 3)
    return t[:, ::-1] if flip else t


def ball(at=(0, 0, 0), r=1.0, col="#ffffff", gloss=0.25, n=14, m=9, turn=None):
    th = np.linspace(0, np.pi, m)
    ph = np.linspace(0, 2 * np.pi, n)
    T, P = np.meshgrid(th, ph, indexing="ij")
    pos = np.stack([np.sin(T) * np.cos(P), np.cos(T), np.sin(T) * np.sin(P)], -1).reshape(-1, 3)
    p = part(pos, grid(m, n, True), None, col, gloss)
    return moved(p, at, turn, np.broadcast_to(np.asarray(r, float), 3))


def frames(path):
    path = np.asarray(path, float)
    d = np.gradient(path, axis=0)
    d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
    up = np.array([0, 1, 0.0]) if abs(d[0][1]) < .9 else np.array([0, 0, 1.0])
    out = []
    for k in range(len(path)):
        s = np.cross(up, d[k]); s /= max(np.linalg.norm(s), 1e-9)
        up = np.cross(d[k], s)
        out.append((s, up.copy()))
    return path, out


def tube(path, radii, col="#ffffff", gloss=0.25, n=8, flat=1.0, caps=True, uv=None):
    """a round (or flattened) hose along a path"""
    path, fr = frames(path)
    radii = np.broadcast_to(np.asarray(radii, float), len(path))
    a = np.linspace(0, 2 * np.pi, n + 1)
    pos = np.concatenate([path[k] + radii[k] * (np.cos(a)[:, None] * fr[k][0] + flat * np.sin(a)[:, None] * fr[k][1]) for k in range(len(path))])
    idx = [grid(len(path), n + 1, True)]
    if caps:
        base = len(pos)
        pos = np.concatenate([pos, path[[0, -1]]])
        k = np.arange(n)
        idx.append(np.stack([np.full(n, base), k + 1, k], 1))
        o = (len(path) - 1) * (n + 1)
        idx.append(np.stack([np.full(n, base + 1), o + k, o + k + 1], 1))
    return part(pos, np.concatenate(idx), None, col, gloss)


def lathe(profile, col="#ffffff", gloss=0.25, n=20):
    """profile: [(radius, y), ...] turned about the y axis; col may be one per row"""
    profile = np.asarray(profile, float)
    a = np.linspace(0, 2 * np.pi, n + 1)
    pos = np.concatenate([np.stack([r * np.cos(a), np.full(n + 1, y), r * np.sin(a)], 1) for r, y in profile])
    if isinstance(col, (list, tuple)):
        c = np.concatenate([np.tile(hexed(q, gloss), (n + 1, 1)) for q in col])
    else: c = col
    return part(pos, grid(len(profile), n + 1, profile[0][1] > profile[-1][1]), None, c, gloss)


def box(size, at=(0, 0, 0), col="#ffffff", gloss=0.2, turn=None, soft=0.0):
    """a box, its corners taken off by `soft`"""
    x, y, z = np.asarray(size, float) / 2
    P, I = [], []
    for ax in range(3):
        for s in (-1, 1):
            h = np.array([x, y, z])
            u, v = [(1, 2), (2, 0), (0, 1)][ax]
            hu, hv = h[u] - soft, h[v] - soft
            q = []
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                w = np.zeros(3); w[ax] = s * h[ax]; w[u] = a * hu; w[v] = b * hv
                q.append(w)
            k = len(P); P += q
            I += [(k, k + 1, k + 2), (k, k + 2, k + 3)] if s > 0 else [(k, k + 2, k + 1), (k, k + 3, k + 2)]
    P = np.array(P)
    if soft > 0:                       # edges and corners between the six faces
        from itertools import product
        def find(p): return int(np.argmin(np.linalg.norm(P - p, axis=1)))
        h = np.array([x, y, z])
        for ax in range(3):
            u, v = (ax + 1) % 3, (ax + 2) % 3
            for a, b in product((-1, 1), (-1, 1)):
                p = [np.zeros(3) for _ in range(4)]
                for i, (e, side) in enumerate(((-1, 0), (1, 0), (1, 1), (-1, 1))):
                    p[i][ax] = e * (h[ax] - soft)
                    p[i][u] = a * (h[u] - (soft if side else 0)); p[i][v] = b * (h[v] - (0 if side else soft))
                k = [find(q) for q in p]
                n = np.cross(P[k[1]] - P[k[0]], P[k[2]] - P[k[0]])
                out = np.zeros(3); out[u] = a; out[v] = b
                if n @ out < 0: k = k[::-1]
                I += [(k[0], k[1], k[2]), (k[0], k[2], k[3])]
        for a, b, c in product((-1, 1), repeat=3):
            s = np.array([a, b, c])
            k = [find(s * (h - soft * (1 - np.eye(3)[i]))) for i in range(3)]
            n = np.cross(P[k[1]] - P[k[0]], P[k[2]] - P[k[0]])
            I.append(tuple(k if n @ s > 0 else k[::-1]))
    p = part(P, I, None, col, gloss)
    p = moved(p, at, turn)
    p["flat"] = True
    return p


def hard(p):
    """every triangle its own corners, for things with edges"""
    i = p["idx"].ravel()
    return {"pos": p["pos"][i], "uv": p["uv"][i], "col": p["col"][i], "idx": np.arange(len(i)).reshape(-1, 3), "group": True}


def normals(p, crease=0.35):
    """smooth over corners that touch, except where faces meet at more than the crease (cosine)"""
    P, I = p["pos"], p["idx"]
    fn = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]])
    area = np.linalg.norm(fn, axis=1, keepdims=True)
    unit = fn / np.maximum(area, 1e-12)
    key = np.round(P / 1e-5).astype(np.int64)
    _, same = np.unique(key, axis=0, return_inverse=True)
    same = same.ravel()
    at = [[] for _ in range(same.max() + 1)]
    for f, tri in enumerate(I):
        for v in tri: at[same[v]].append(f)
    own = np.zeros_like(P)
    for f, tri in enumerate(I):
        for v in tri: own[v] += fn[f]
    own /= np.maximum(np.linalg.norm(own, axis=1, keepdims=True), 1e-12)
    out = np.zeros_like(P)
    for v in range(len(P)):
        fs = at[same[v]]
        w = [f for f in fs if unit[f] @ own[v] > crease]
        n = fn[w].sum(0) if w else own[v]
        out[v] = n / max(np.linalg.norm(n), 1e-12)
    return out


def _pad(b, c=b"\0"): return b + c * ((4 - len(b) % 4) % 4)


def write_glb(path, models):
    """models: {name: part}. One node and one mesh each."""
    bin_, views, accs, meshes, nodes = bytearray(), [], [], [], []

    def add(a, target, comp, typ, ends=False):
        a = np.ascontiguousarray(a)
        views.append({"buffer": 0, "byteOffset": len(bin_), "byteLength": a.nbytes, "target": target})
        bin_.extend(_pad(a.tobytes()))
        acc = {"bufferView": len(views) - 1, "componentType": comp, "count": int(a.shape[0]), "type": typ}
        if ends: acc["min"], acc["max"] = a.min(0).astype(float).tolist(), a.max(0).astype(float).tolist()
        accs.append(acc)
        return len(accs) - 1

    total = 0
    for name, m in models.items():
        n = m["nrm"] if "nrm" in m else normals(m)
        attrs = {"POSITION": add(m["pos"].astype(np.float32), 34962, 5126, "VEC3", True), "NORMAL": add(n.astype(np.float32), 34962, 5126, "VEC3"),
                 "COLOR_0": add(m["col"].astype(np.float32), 34962, 5126, "VEC4"), "TEXCOORD_0": add(m["uv"].astype(np.float32), 34962, 5126, "VEC2")}
        meshes.append({"name": name, "primitives": [{"attributes": attrs, "indices": add(m["idx"].astype(np.uint32).ravel(), 34963, 5125, "SCALAR"), "mode": 4, "material": 0}]})
        nodes.append({"name": name, "mesh": len(meshes) - 1})
        total += len(m["idx"])
    doc = {"asset": {"version": "2.0", "generator": "swamp-rabbit-surfers assets-src/fishing"}, "scene": 0,
           "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes,
           "materials": [{"name": "fishing", "doubleSided": True, "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 0.5}}],
           "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(bin_)}]}
    js, bb = _pad(json.dumps(doc, separators=(",", ":")).encode(), b" "), bytes(bin_)
    out = struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(bb)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(bb), 0x004E4942) + bb
    open(path, "wb").write(out)
    return total
