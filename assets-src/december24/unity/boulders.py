"""Rounds the gem-cut boulders around the splash pad and the playground's stepping stones.
Every facetted stone in the two models gives way to a river boulder of the same size and place; nothing else changes.
    python3 assets-src/december24/unity/boulders.py            (looks at the shipped files, writes them only when stones were found)"""
import json, math, random, struct, sys
import numpy as np
from pathlib import Path
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
ROOT = Path(__file__).resolve().parents[3]
KIND = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}
SIZE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def boulder(lo, hi, rnd):
    c, h = (lo+hi)/2, (hi-lo)/2
    sides, rings = 14, 7
    a0, k1, k2, lean = rnd.random()*6.28, rnd.random()*6.28, rnd.random()*6.28, rnd.uniform(-.10, .10)
    P = []
    for i in range(rings+1):
        t = -.62+(math.pi/2+.62)*i/rings
        for j in range(sides):
            a = math.tau*j/sides+a0
            r = abs(math.cos(t))**.72*(1+.055*math.sin(2*a+k1)+.035*math.sin(3*a+k2))
            y = math.copysign(abs(math.sin(t))**.86, math.sin(t))*(1+.05*math.sin(a+k2)*math.cos(t))
            P.append((c[0]+h[0]*(r*math.cos(a)+lean*y), lo[1]+(hi[1]-lo[1])*(.36+.64*y), c[2]+h[2]*(r*math.sin(a)-lean*y)))
    P = np.array(P)
    F = []
    for i in range(rings):
        for j in range(sides):
            a, b, d, e = i*sides+j, i*sides+(j+1) % sides, (i+1)*sides+(j+1) % sides, (i+1)*sides+j
            F += [(a, d, b), (a, e, d)] if i < rings-1 else [(a, e, b)]
    F = np.array(F)
    P[-sides:] = P[-sides:].mean(0)
    N = np.zeros_like(P)
    f = np.cross(P[F[:, 1]]-P[F[:, 0]], P[F[:, 2]]-P[F[:, 0]])
    for k in range(3):
        np.add.at(N, F[:, k], f)
    N[-sides:] = N[-sides:].sum(0)
    return P, N/np.linalg.norm(N, axis=1, keepdims=True), F


def run(path, wanted):
    b = path.read_bytes()
    n = struct.unpack("<I", b[12:16])[0]
    doc = json.loads(b[20:20+n]); blob = b[28+n:]
    node = next(x for x in doc["nodes"] if x.get("name") == path.stem)
    prim = doc["meshes"][node["mesh"]]["primitives"][0]

    def arr(i):
        a = doc["accessors"][i]; v = doc["bufferViews"][a["bufferView"]]
        return np.frombuffer(blob, KIND[a["componentType"]], a["count"]*SIZE[a["type"]], v.get("byteOffset", 0)+a.get("byteOffset", 0)).reshape(a["count"], -1).copy()
    A = {k: arr(i) for k, i in prim["attributes"].items()}
    F = arr(prim["indices"]).reshape(-1, 3).astype(np.int64)
    key = np.unique(np.round(A["POSITION"], 4), axis=0, return_inverse=True)[1].ravel()
    G = key[F]
    m = key.max()+1
    lab = connected_components(coo_matrix((np.ones(len(G)*2), (np.r_[G[:, 0], G[:, 1]], np.r_[G[:, 1], G[:, 2]])), (m, m)), False)[1]
    of = lab[G[:, 0]]
    drop, new, rnd = np.zeros(len(F), bool), [], random.Random(7)
    for c in np.unique(of):
        f = F[of == c]
        i = np.unique(f)
        p = A["POSITION"][i]
        lo, hi = p.min(0).astype(float), p.max(0).astype(float)
        cell = tuple(np.floor(A["TEXCOORD_0"][i].mean(0)*4).astype(int))
        if wanted(lo, hi, len(f), cell):
            drop |= of == c
            new.append((lo, hi, A["TEXCOORD_0"][i].mean(0)))
    print(path.name, "stones", len(new), "triangles out", int(drop.sum()))
    if not new or "--write" not in sys.argv:
        return
    F = F[~drop]
    for lo, hi, uv in new:
        P, N, f = boulder(lo, hi, rnd)
        F = np.r_[F, f+len(A["POSITION"])]
        for k in A:
            v = {"POSITION": P, "NORMAL": N, "TEXCOORD_0": np.tile(uv, (len(P), 1)), "TANGENT": np.tile((1, 0, 0, 1), (len(P), 1)), "COLOR_0": np.tile(A[k][0], (len(P), 1)) if k == "COLOR_0" else None}[k]
            A[k] = np.r_[A[k], v.astype(A[k].dtype)]
    used, F = np.unique(F, return_inverse=True)
    F = F.reshape(-1, 3)
    out = bytearray(); views = []
    remap = {i: A[k][used] for k, i in prim["attributes"].items()}; remap[prim["indices"]] = F.astype("<u4").ravel()
    for i, a in enumerate(doc["accessors"]):
        data = remap[i] if i in remap else arr(i)
        if i in remap:
            a["count"] = len(data)
            if i == prim["indices"]: a["componentType"] = 5125
            if i == prim["attributes"]["POSITION"]: a["min"], a["max"] = data.min(0).astype(float).tolist(), data.max(0).astype(float).tolist()
        views.append(dict(buffer=0, byteOffset=len(out), byteLength=data.nbytes)); a["bufferView"] = len(views)-1; a.pop("byteOffset", None)
        out += data.tobytes(); out += bytes(-len(out) % 4)
    for im in doc.get("images", []):
        if "bufferView" in im:
            v = doc["bufferViews"][im["bufferView"]]; d = blob[v.get("byteOffset", 0):v.get("byteOffset", 0)+v["byteLength"]]
            views.append(dict(buffer=0, byteOffset=len(out), byteLength=len(d))); im["bufferView"] = len(views)-1
            out += d; out += bytes(-len(out) % 4)
    doc["bufferViews"] = views; doc["buffers"] = [dict(byteLength=len(out))]
    js = json.dumps(doc, separators=(",", ":")).encode(); js += b" "*(-len(js) % 4)
    tmp = path.with_suffix(".tmp")
    tmp.write_bytes(struct.pack("<4sIIII", b"glTF", 2, 28+len(js)+len(out), len(js), 0x4E4F534A)+js+struct.pack("<II", len(out), 0x004E4942)+bytes(out))
    tmp.replace(path)     # a new file: the old one is shared by hard link with other copies of the game
    print("  written", len(F), "triangles")


L = ROOT/"game/assets/v2/landmarks"
if __name__ == "__main__":
    if "--list" in sys.argv:
        seen = {}
        def show(lo, hi, n, cell):
            r = math.hypot(*((lo+hi)/2)[[0, 2]]); s = hi-lo
            if s.max() < 2.6 and s.min() > .12: seen.setdefault((cell, n), []).append((round(r, 1), *s.round(2)))
            return False
        for f in ("unity_park_splash_pad", "unity_park_playground"):
            seen.clear(); run(L/f"{f}.glb", show)
            for k, v in sorted(seen.items(), key=lambda q: -len(q[1]))[:60]: print("  ", k, len(v), v[0])
    else:
        run(L/"unity_park_splash_pad.glb", lambda lo, hi, n, cell: tuple(cell) == (3, 1) and math.hypot(*((lo+hi)/2)[[0, 2]]) > 10.8 and (hi-lo).min() > .3)
        run(L/"unity_park_playground.glb", lambda lo, hi, n, cell: tuple(cell) == (3, 1) and .3 < (hi-lo)[0] < 1.3 and .1 < (hi-lo)[1] < .7 and 2.5 <= (lo+hi)[0]/2 <= 12 and -11 < (lo+hi)[2]/2 < -6.5)
