"""Minimal glTF 2.0 binary writer (numpy only): one node + one mesh per entry, one shared material.

Attributes: POSITION, NORMAL, COLOR_0 (RGBA float, sRGB-coded like the box buildings), TEXCOORD_0, TEXCOORD_1; uint32 indices.
building.gdshader reads COLOR = wall colour, UV = (floor(wall length) + seed, metres along the wall),
UV2 = (base y, top y) in world metres (see docs/CHECKPOINT-downtown.md).
"""
import json, struct
import numpy as np


def _pad(b, c=b"\0"):
    return b + c * ((4 - len(b) % 4) % 4)


def write(path, meshes, material_name="downtown_block"):
    """meshes: list of dicts {name, pos (n,3), nrm (n,3), col (n,4), uv (n,2), uv2 (n,2), idx (m,) uint32,
    translation (3,) optional, collision_only bool optional}."""
    bin_ = bytearray()
    views, accs, gmeshes, nodes = [], [], [], []

    def add(arr, target, comp, typ, minmax=False):
        a = np.ascontiguousarray(arr)
        off = len(bin_)
        bin_.extend(_pad(a.tobytes()))
        views.append({"buffer": 0, "byteOffset": off, "byteLength": a.nbytes, "target": target})
        acc = {"bufferView": len(views) - 1, "componentType": comp, "count": int(a.shape[0]), "type": typ}
        if minmax:
            acc["min"] = a.min(0).astype(float).tolist()
            acc["max"] = a.max(0).astype(float).tolist()
        accs.append(acc)
        return len(accs) - 1

    for m in meshes:
        attrs = {"POSITION": add(m["pos"].astype(np.float32), 34962, 5126, "VEC3", True)}
        if not m.get("collision_only"):
            attrs["NORMAL"] = add(m["nrm"].astype(np.float32), 34962, 5126, "VEC3")
            attrs["COLOR_0"] = add(m["col"].astype(np.float32), 34962, 5126, "VEC4")
            attrs["TEXCOORD_0"] = add(m["uv"].astype(np.float32), 34962, 5126, "VEC2")
            attrs["TEXCOORD_1"] = add(m["uv2"].astype(np.float32), 34962, 5126, "VEC2")
        prim = {"attributes": attrs, "indices": add(m["idx"].astype(np.uint32), 34963, 5125, "SCALAR"), "mode": 4}
        if not m.get("collision_only"):
            prim["material"] = 0
        gmeshes.append({"name": m["name"], "primitives": [prim]})
        node = {"name": m["name"], "mesh": len(gmeshes) - 1}
        if m.get("translation") is not None:
            node["translation"] = [float(v) for v in m["translation"]]
        nodes.append(node)
    doc = {
        "asset": {"version": "2.0", "generator": "swamp-rabbit-surfers assets-src/downtown/glb.py"},
        "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": gmeshes,
        "materials": [{"name": material_name, "doubleSided": True,
                       "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0, "roughnessFactor": 0.85}}],
        "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(bin_)}],
    }
    js = _pad(json.dumps(doc, separators=(",", ":")).encode(), b" ")
    bb = bytes(bin_)
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(bb))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(bb), 0x004E4942) + bb
    open(path, "wb").write(out)
    return len(out)
