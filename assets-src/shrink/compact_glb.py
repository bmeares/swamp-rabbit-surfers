#!/usr/bin/env python3
"""Lossless glb vertex compaction: every primitive gets its own tightly packed copy of only the vertices it indexes.
Fixes glbs whose primitives share one big vertex buffer (a 672-vertex awning that references all 24,718 vertices of the
facade, 3-4x in the imported scn) and LOD meshes that kept the LOD0 vertices.  No visual change (same triangles, same
attributes, same order of indices).  Also re-packs interleaved buffers and drops unreferenced bytes.
Usage: compact_glb.py file.glb [more.glb ...]   (rewrites in place, prints before/after sizes; skips sparse / morph files)"""
import json, struct, sys, os
import numpy as np

CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16}


def read_glb(path):
    b = open(path, "rb").read()
    assert b[:4] == b"glTF"
    off = 12
    js = None
    binc = b""
    while off < len(b):
        l, t = struct.unpack("<II", b[off:off + 8])
        d = b[off + 8: off + 8 + l]
        if t == 0x4E4F534A:
            js = json.loads(d)
        elif t == 0x004E4942:
            binc = d
        off += 8 + l
    return js, binc


def acc_array(j, binc, ai):
    a = j["accessors"][ai]
    dt = np.dtype(CT[a["componentType"]])
    n = NC[a["type"]]
    if "bufferView" not in a:
        return np.zeros((a["count"], n), dt)
    bv = j["bufferViews"][a["bufferView"]]
    stride = bv.get("byteStride") or dt.itemsize * n
    base = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    esz = dt.itemsize * n
    if stride == esz:
        arr = np.frombuffer(binc, dt, a["count"] * n, base).reshape(a["count"], n)
    else:
        raw = np.frombuffer(binc, np.uint8, (a["count"] - 1) * stride + esz, base)
        arr = np.ndarray((a["count"], n), dt, raw, 0, (stride, dt.itemsize)).copy()
    return arr


def compact(path):
    j, binc = read_glb(path)
    if any("sparse" in a for a in j.get("accessors", [])) or any("targets" in p for m in j.get("meshes", []) for p in m["primitives"]):
        return None
    for m in j.get("meshes", []):
        for p in m["primitives"]:
            if "indices" not in p or p.get("mode", 4) != 4:
                return None
    new_bin = bytearray()
    new_views = []

    def add_view(data, target=None):
        while len(new_bin) % 4:
            new_bin.append(0)
        v = {"buffer": 0, "byteOffset": len(new_bin), "byteLength": len(data)}
        if target:
            v["target"] = target
        new_bin.extend(data)
        new_views.append(v)
        return len(new_views) - 1

    # image views first (verbatim)
    img_map = {}
    for im in j.get("images", []):
        if "bufferView" in im:
            bv = j["bufferViews"][im["bufferView"]]
            o = bv.get("byteOffset", 0)
            im["bufferView"] = add_view(binc[o:o + bv["byteLength"]])
    old_acc = j["accessors"]
    new_acc = []
    used = set()
    mesh_acc_keys = {}
    # primitives: remap
    for m in j["meshes"]:
        for p in m["primitives"]:
            idx = acc_array(j, binc, p["indices"]).reshape(-1)
            uniq, inv = np.unique(idx, return_inverse=True)
            attrs = {}
            for k, ai in p["attributes"].items():
                arr = acc_array(j, binc, ai)[uniq]
                a = dict(old_acc[ai])
                a.pop("bufferView", None); a.pop("byteOffset", None); a.pop("sparse", None)
                a["count"] = int(len(uniq))
                if k == "POSITION":
                    a["min"] = arr.min(axis=0).astype(float).tolist(); a["max"] = arr.max(axis=0).astype(float).tolist()
                a["bufferView"] = add_view(np.ascontiguousarray(arr).tobytes(), 34962)
                new_acc.append(a); attrs[k] = len(new_acc) - 1
            ia = dict(old_acc[p["indices"]])
            ia.pop("bufferView", None); ia.pop("byteOffset", None)
            ct = 5123 if len(uniq) < 65535 else 5125
            ia["componentType"] = ct
            ia["count"] = int(len(inv))
            ia["max"] = [int(inv.max())]; ia["min"] = [int(inv.min())]
            ia["bufferView"] = add_view(inv.astype(CT[ct]).tobytes(), 34963)
            new_acc.append(ia)
            p["attributes"] = attrs
            p["indices"] = len(new_acc) - 1
    # every other accessor (skins, animation): copy verbatim, keep referenced indices valid
    other = {}
    def keep(ai):
        if ai not in other:
            arr = acc_array(j, binc, ai)
            a = dict(old_acc[ai]); a.pop("byteOffset", None)
            a["bufferView"] = add_view(np.ascontiguousarray(arr).tobytes())
            new_acc.append(a); other[ai] = len(new_acc) - 1
        return other[ai]
    for s in j.get("skins", []):
        if "inverseBindMatrices" in s:
            s["inverseBindMatrices"] = keep(s["inverseBindMatrices"])
    for an in j.get("animations", []):
        for sm in an["samplers"]:
            sm["input"] = keep(sm["input"]); sm["output"] = keep(sm["output"])
    j["accessors"] = new_acc
    j["bufferViews"] = new_views
    j["buffers"] = [{"byteLength": len(new_bin)}]
    while len(new_bin) % 4:
        new_bin.append(0)
    jb = json.dumps(j, separators=(",", ":")).encode()
    while len(jb) % 4:
        jb += b" "
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(jb) + 8 + len(new_bin))
    out += struct.pack("<II", len(jb), 0x4E4F534A) + jb + struct.pack("<II", len(new_bin), 0x004E4942) + bytes(new_bin)
    return out


if __name__ == "__main__":
    for p in sys.argv[1:]:
        before = os.path.getsize(p)
        out = compact(p)
        if out is None:
            print("skip", p); continue
        if len(out) < before * 0.98:
            open(p, "wb").write(out)
            print("%s %d -> %d" % (p, before, len(out)))
        else:
            print("unchanged", p)
