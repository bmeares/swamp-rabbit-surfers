"""Check the Sunday Rides storefronts against the original v2 gameplay contracts.

    python3 assets-src/check_sunday_shops.py [game/assets/v2/buildings]

The digest covers the original scene graph, bindings, shell bounds, markers,
collision geometry and selectable sign and awning payloads across both tiers.
"""

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from build_sunday_shops import BUILDINGS
from validate_assets import accessor, read_glb

CONTRACT = "e9f7cb801247313be62c6f9c66ce7b63b3e7f05f42b88075c591617ab24105a6"


def contract(doc, buf, name):
    """Ignore packing offsets, generator and the shell's replaceable vertex data."""
    keep = {
        key: value
        for key, value in doc.items()
        if key not in ("asset", "buffers", "bufferViews", "accessors", "meshes")
    }
    digest = hashlib.sha256()

    def add(value):
        digest.update(json.dumps(value, sort_keys=True, separators=(",", ":")).encode())

    add(keep)
    for mesh in doc["meshes"]:
        if mesh["name"] == name:
            (p,) = mesh["primitives"]
            position = doc["accessors"][p["attributes"]["POSITION"]]
            add([name, p["material"], p.get("mode", 4), position["min"], position["max"]])
            continue
        add(mesh)
        for p in mesh["primitives"]:
            for index in [p["indices"], *p["attributes"].values()]:
                a = doc["accessors"][index]
                view = doc["bufferViews"][a["bufferView"]]
                add(a)
                add({k: v for k, v in view.items() if k != "byteOffset"})
                start = view.get("byteOffset", 0)
                digest.update(buf[start : start + view["byteLength"]])
    return digest.digest()


def check(path, name, limit, far):
    doc, buf = read_glb(path)
    assert len(buf) == doc["buffers"][0]["byteLength"], path
    shell = next(m for m in doc["meshes"] if m["name"] == name)
    (prim,) = shell["primitives"]
    attrs = prim["attributes"]
    assert set(attrs) == {"POSITION", "TEXCOORD_0", "NORMAL", "TANGENT", "COLOR_0"}, path
    surface = {k: np.asarray(accessor(doc, buf, i)) for k, i in attrs.items()}
    xyz = surface["POSITION"]
    assert all(len(v) == len(xyz) and np.isfinite(v).all() for v in surface.values()), path
    spec = doc["accessors"][attrs["POSITION"]]
    assert np.array_equal([xyz.min(0), xyz.max(0)], [spec["min"], spec["max"]]), path
    assert doc["accessors"][prim["indices"]]["componentType"] == 5123, path
    ids = np.asarray(accessor(doc, buf, prim["indices"])).reshape(-1, 3)
    assert np.array_equal(np.unique(ids), np.arange(len(xyz))), path
    a, b, c = xyz[ids].transpose(1, 0, 2)
    normal = surface["NORMAL"]
    assert (np.sum(np.cross(b - a, c - a) * normal[ids[:, 0]], axis=1) > 0).all(), path
    assert np.allclose(np.linalg.norm(normal, axis=1), 1, atol=1e-5), path
    assert np.allclose(np.sum(normal * surface["TANGENT"][:, :3], axis=1), 0, atol=1e-5), path
    uv = surface["TEXCOORD_0"]
    cells = (uv * 4).astype(int) @ [1, 4]
    assert (cells[ids] == cells[ids[:, :1]]).all(), path
    assert {7, 10, 11} <= set(cells) <= {1, 7, 10, 11, 13}, path
    assert np.all(surface["COLOR_0"][:, 3] == 1), path
    triangles = len(ids) + sum(
        doc["accessors"][p["indices"]]["count"] // 3
        for m in doc["meshes"]
        if m["name"] in ("sign", "awning")
        for p in m["primitives"]
    )
    assert (1 if far else 5000) <= triangles <= limit, (path, triangles, limit)
    return contract(doc, buf, name), triangles


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=BUILDINGS)
    directory = parser.parse_args().directory
    modules = json.loads((BUILDINGS / "storefront_catalog.json").read_text())["modules"]
    assert len(modules) == 16
    digest = hashlib.sha256()
    total = [0, 0]
    for module in modules:
        for far, entry in enumerate((module, module["lod1"])):
            path = directory / Path(entry["path"]).name
            signature, count = check(path, module["name"], entry["triangles"], far)
            digest.update(signature)
            total[far] += count
    assert digest.hexdigest() == CONTRACT, "storefront gameplay contract changed"
    print(f"16 storefronts passed, {total[0]} near and {total[1]} LOD1 triangles")


if __name__ == "__main__":
    main()
