"""Replace just the visible mesh. Source the existing scene for authored
collision shapes, sockets, skin binds and selectable textured faces. Running
again on the output is supported. Never write through shared hard links."""

import hashlib
import json
import struct
from pathlib import Path

import numpy as np
from mesh import ROOT, V2, Mesh


def replace(path, data):
    if path.read_bytes() != data:
        temp = path.with_suffix(path.suffix + ".part")
        temp.write_bytes(data)
        temp.replace(path)


def save(path, m):
    b = path.read_bytes()
    size = struct.unpack_from("<I", b, 12)[0]
    doc = json.loads(b[20 : 20 + size])
    data = b[28 + size :]
    old, views = doc["accessors"], doc["bufferViews"]
    doc["accessors"] = []
    doc["bufferViews"] = []
    doc["asset"]["generator"] = "December 24 / town props"
    buf = bytearray()

    def push(a, v, raw):
        a["bufferView"] = len(doc["bufferViews"])
        v["byteOffset"] = len(buf)
        buf.extend(raw)
        buf.extend(bytes(-len(buf) % 4))
        doc["bufferViews"].append(v)
        doc["accessors"].append(a)
        return len(doc["accessors"]) - 1

    def copy(i):
        a = old[i].copy()
        v = views[a["bufferView"]].copy()
        k = v.get("byteOffset", 0)
        return push(a, v, data[k : k + v["byteLength"]])

    def add(v, typ=5126, bounds=False):
        v = np.asarray(v, dtype={5126: "<f4", 5123: "<u2", 5121: "u1"}[typ])
        a = dict(
            componentType=typ, count=len(v), type="SCALAR" if v.ndim == 1 else "VEC" + str(v.shape[1])
        )
        if bounds:
            a.update(min=v.min(0).tolist(), max=v.max(0).tolist())
        if typ == 5121:
            a["normalized"] = True
        return push(
            a, dict(buffer=0, byteLength=v.nbytes, target=34963 if v.ndim == 1 else 34962), v.tobytes()
        )

    vehicle = "skins" in doc
    for skin in doc.get("skins", []):
        skin["inverseBindMatrices"] = copy(skin["inverseBindMatrices"])
    arr = np.concatenate(m.pts)
    if not vehicle:
        # Darken the lower edges, preserving the material slot used by selectable signs.
        arr[:, 6:9] *= np.clip(0.80 + arr[:, 1:2] * 0.28, 0.78, 1)
        mat = dict(
            name="Painted joinery",
            pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=0.79),
            doubleSided=True,
        )
        if "cobra" in path.name:
            for k in ["emissiveTexture", "emissiveFactor", "extensions"]:
                mat[k] = doc["materials"][0][k]
        doc["materials"][0] = mat
        # Compact the shared atlas out of the body. Retain the original
        # selectable face materials and the light lens at their named nodes.
        lookup = {}
        textures = []
        images = []
        for material in doc["materials"]:
            for block in (material, material.get("pbrMetallicRoughness", {})):
                for key, ref in block.items():
                    if not key.endswith("Texture"):
                        continue
                    index = ref["index"]
                    if index not in lookup:
                        tex = doc["textures"][index].copy()
                        images.append(doc["images"][tex["source"]])
                        tex["source"] = len(images) - 1
                        lookup[index] = len(textures)
                        textures.append(tex)
                    ref["index"] = lookup[index]
        if textures:
            doc["images"] = images
            doc["textures"] = textures
        else:
            for k in ("textures", "images", "samplers", "extensionsUsed", "extensionsRequired"):
                doc.pop(k, None)
    assert np.all(np.isfinite(arr)) and np.allclose(np.linalg.norm(arr[:, 3:6], axis=1), 1, atol=0.01), (
        path
    )
    # Weld smooth coincident vertices. Preserve hard edges, paint seams and wheel weights.
    arr, remap = np.unique(arr.round(7), axis=0, return_inverse=True)
    idx = remap.ravel()[m.idx].reshape(-1, 3)
    a, b, c = arr[idx, :3].transpose(1, 0, 2)
    idx = idx[np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-10].ravel()
    assert len(arr) < 65536
    count = 0
    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        mesh = doc["meshes"][node["mesh"]]
        if node["name"].endswith("-colonly") or node["name"] in (
            "glass_left",
            "glass_right",
            "glass_back",
            "sign",
            "map_board",
            "text_plate",
        ):
            for prim in mesh["primitives"]:
                prim["attributes"] = {k: copy(i) for k, i in prim["attributes"].items()}
                if not node["name"].endswith("-colonly"):
                    count += old[prim["indices"]]["count"] // 3
                prim["indices"] = copy(prim["indices"])
            continue
        attrs = dict(
            POSITION=add(arr[:, :3], bounds=True), NORMAL=add(arr[:, 3:6]), TEXCOORD_0=add(arr[:, 9:11])
        )
        if vehicle:
            cols = np.zeros((len(arr), 4))
            cols[:, 0] = arr[:, 11]
            attrs["JOINTS_0"] = add(cols, 5123)
            cols[:, 0] = 1
            attrs["WEIGHTS_0"] = add(cols)
        else:
            attrs["COLOR_0"] = add(np.round(arr[:, 6:9] * 255), 5121)
        mesh["primitives"] = [dict(attributes=attrs, indices=add(idx, 5123), material=0)]
        count += len(idx) // 3
    bounds = [arr[:, :3].min(0).tolist(), arr[:, :3].max(0).tolist()]
    for node in doc["nodes"]:
        if node["name"] == "front_reference":
            node["translation"][2] = bounds[0][2]
    doc["buffers"] = [dict(byteLength=len(buf))]
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out = (
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(js) + len(buf), len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(buf), b"BIN\0")
        + buf
    )
    replace(path, out)
    print(path.stem, count, np.array(bounds).round(3).flatten(), flush=True)
    return count, hashlib.sha256(out).hexdigest(), bounds


def build(models):
    import sys

    changes = {}
    for name, fun in models.items():
        if len(sys.argv) > 1 and name not in sys.argv[1:]:
            continue
        root = V2 / ("vehicles" if (V2 / "vehicles" / (name + ".glb")).exists() else "props")
        for low in [False, True]:
            path = root / (name + ("_lod1" if low else "") + ".glb")
            if low and not path.exists():
                continue
            m = Mesh(low)
            fun(m)
            changes[path.stem] = save(path, m)
    for path in [V2 / "props/street_prop_catalog.json", V2 / "vehicles/ambient_vehicle_catalog.json"]:
        doc = json.loads(path.read_text())
        touched = False
        for row in doc["modules"]:
            for r in [row, row.get("lod1", {})]:
                name = Path(r.get("path", r.get("asset", ""))).stem
                if name not in changes:
                    continue
                touched = True
                r["triangles"], r["sha256"], bounds = changes[name]
                if "visual_bounds_godot_m" in r:
                    r["visual_bounds_godot_m"] = bounds
                if path.parent.name == "props" and "textures" in r:
                    model = ROOT / r["path"]
                    b = model.read_bytes()
                    doc2 = json.loads(b[20 : 20 + struct.unpack_from("<I", b, 12)[0]])
                    files = {Path(im["uri"]).name for im in doc2.get("images", [])}

                    def used(v):
                        return Path(v if isinstance(v, str) else v["file"]).name in files

                    original = r["textures"]
                    r["textures"] = (
                        {k: v for k, v in original.items() if used(v)}
                        if isinstance(original, dict)
                        else [v for v in original if used(v)]
                    )
                    meta = r.get("metadata", {})
                    meta.pop("texture_stem", None)
                    meta["paint"] = "COLOR_0"

        if touched:
            replace(path, (json.dumps(doc, indent=2, ensure_ascii=False) + "\n").encode())
