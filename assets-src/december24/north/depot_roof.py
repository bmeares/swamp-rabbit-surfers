"""The Travelers Rest depot's roof: pieces of an older roof skin were left lying in exactly the same plane as the one that is
drawn, and the two flickered through each other as dark triangles. This takes every upward face out that is wholly covered by
larger faces in its own plane, and one old tile that lies between the skins (both detail levels). The name boards under the two
gables were wider than the gable is there: their corners came out through the roof. They get smaller. The market shed beside it wore a grimy striped tile under its real seams: it gets
the depot's plain green. Running it again changes nothing.

    python3 assets-src/december24/north/depot_roof.py
"""
import json, struct
from pathlib import Path
import numpy as np
from shapely import Polygon
from shapely.ops import unary_union

ROOT = Path(__file__).resolve().parents[3]
TYPES = {5123: "<u2", 5125: "<u4"}
for name in ("travelers_rest_depot", "travelers_rest_depot_lod1"):
    path = ROOT/f"game/assets/v2/landmarks/{name}.glb"
    raw = bytearray(path.read_bytes())
    n = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20+n]); start = 28+n

    def view(i):
        a = doc["accessors"][i]; v = doc["bufferViews"][a["bufferView"]]
        return a, start+v.get("byteOffset", 0)+a.get("byteOffset", 0)
    dropped = 0
    for mesh in doc["meshes"]:
        if mesh["name"].endswith("-colonly"):
            continue
        for prim in mesh["primitives"]:
            a, at = view(prim["attributes"]["POSITION"])
            P = np.frombuffer(raw, "<f4", a["count"]*3, at).reshape(-1, 3).astype(float)
            ia, iat = view(prim["indices"])
            I = np.frombuffer(raw, TYPES[ia["componentType"]], ia["count"], iat).reshape(-1, 3).copy()
            T = P[I]
            nn = np.cross(T[:, 1]-T[:, 0], T[:, 2]-T[:, 0]); area = np.linalg.norm(nn, axis=1)/2
            nn /= np.maximum(1e-9, 2*area[:, None])
            look = np.where((nn[:, 1] > .6) & (nn[:, 1] < .98) & (T[:, :, 1].min(1) > 2.2) & (area > 1e-4))[0]
            uv, uvat = view(prim["attributes"]["TEXCOORD_0"])
            U = np.frombuffer(raw, "<f4", uv["count"]*2, uvat).reshape(-1, 2)
            old = np.zeros(len(T), bool)
            if mesh["name"] == "depot":
                cell = (U[I].mean(1)*8).astype(int)                                  # the older skin's texture tile, only on the roof
                old = (cell[:, 0] == 3) & (cell[:, 1] == 0) & (area > .01)
                W = P.copy()
                for x0, x1 in ((-16.2, -16.05), (-2.38, -2.22)):
                    board = np.all((T[..., 0] > x0) & (T[..., 0] < x1) & (T[..., 1] > 3.7) & (T[..., 1] < 4.46) & (abs(T[..., 2]-1.75) < 1.62), axis=1)
                    v = np.unique(I[board])
                    if len(v) and abs(P[v, 2]-1.75).max() > 1.3:
                        W[v, 1] = 3.97+(P[v, 1]-4.08)*.68
                        W[v, 2] = 1.75+(P[v, 2]-1.75)*.68
                        dropped += 1
                panel = np.all((abs(T[..., 0]+2.4) < .02) & (T[..., 1] > 3.94) & (T[..., 1] < 4.8) & (abs(T[..., 2]-1.75) < 1.67), axis=1) & (cell[:, 0] == 1)
                v = np.unique(I[panel])
                high = v[P[v, 1] > 4.6]
                W[high, 2] = 1.75+np.clip(P[high, 2]-1.75, -.42, .42)
                low = v[P[v, 1] <= 4.6]
                W[low, 2] = 1.75+np.clip(P[low, 2]-1.75, -1.55, 1.55)
                if abs(W-P).max() > 1e-6:
                    new = W.astype("<f4").tobytes(); raw[at:at+len(new)] = new; dropped += 1
            if mesh["name"] == "market_shed":
                cell = (U[I].mean(1)*8).astype(int)
                tile = look[(cell[look, 0] == 3) & (cell[look, 1] == 0)]
                if len(tile):
                    v = np.unique(I[tile])
                    U = U.copy(); U[v] = (4.5/8, .5/8)
                    raw[uvat:uvat+U.nbytes] = U.tobytes()
                    ca, cat = view(prim["attributes"]["COLOR_0"])
                    C = np.frombuffer(raw, "u1", ca["count"]*4, cat).reshape(-1, 4).copy(); C[v] = (5, 38, 32, 255)     # as on the depot
                    raw[cat:cat+C.nbytes] = C.tobytes()
                    dropped += 1
            gone, kept = list(np.where(old)[0]), []                    # kept: area, normal, distance, outline from above
            for t in sorted((q for q in look if not old[q]), key=lambda t: -area[t]):
                g = Polygon(T[t][:, [0, 2]])
                same = [k[3] for k in kept if k[0] > area[t]*1.02 and k[1]@nn[t] > .9995 and abs(k[1]@T[t].mean(0)-k[2]) < .012]
                if same and g.difference(unary_union(same).buffer(2e-3)).area < .03*g.area:
                    gone.append(t)
                else:
                    kept.append((area[t], nn[t], float(nn[t]@T[t, 0]), g))
            if gone:
                print(name, mesh["name"], "takes out", len(gone), "faces,", round(float(area[gone].sum()), 2), "m2")
                dropped += len(gone)
                I[gone] = 0          # no area, nothing drawn; the buffers keep their size
                raw[iat:iat+I.nbytes] = I.tobytes()
    if dropped:
        tmp = path.with_suffix(".part"); tmp.write_bytes(raw); tmp.replace(path)
    print(name, dropped)
