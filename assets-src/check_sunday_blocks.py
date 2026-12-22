"""Verify every side-street shell, LOD, material, selector, anchor and collider.

Run python3 assets-src/check_sunday_blocks.py [buildings-directory].
Pass --original DIR to compare against the twelve original GLBs directly.
"""

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from validate_assets import accessor, read_glb

# Hash the unchanged scene graph and the raw non-shell streams so these
# checks remain useful when no separate copy of the old kit is available.
EXPECTED = {
    "mixed_use_3f": "e446ad72663e9781022bb7a0ec5cfb8ac6abc094f536206d1ec8ad5ff5cb1f7a",
    "mixed_use_3f_lod1": "4f9749a7c9e658abb128924745b18c9c830b325d7dcbb04bd0540cd2cea0d1e3",
    "townhouse_row_3": "6b6016a7503bacb7f66ee0f35c2cb6bb1a0a113297d1b615e85af38716e9850a",
    "townhouse_row_3_lod1": "fb2f9d56d2f834c7ca82a177b0081f98f22d0a373664541f9f277fdc8df32e44",
    "townhouse_row_5": "eb74717359af21695319920adb077e50778e2cd2f1216483e1403baa11babf62",
    "townhouse_row_5_lod1": "dbd4bcb35679530d32d255dcb2e2c9749baccd167dd837b924f1f44873b2268d",
    "warehouse_brick_2f": "5fc7c28625a29d6bd2a530f98c655832d8b1f888026d8ba15c0dc186565c5f49",
    "warehouse_brick_2f_lod1": "b21b48c60411677d90172755c38424b9ffbacbad4173eaf2e3d66dc41c9ba690",
    "warehouse_brick_3f": "f7f730370e69953704a4c176e46118818310be10833e0bb338dc38d6f147d6a7",
    "warehouse_brick_3f_lod1": "6998086fc3700f18d68917281fbe1e3224865f4f2f0e276e903da18fa5b15ee5",
    "warehouse_brick_4f": "489006e39d8446fe575416aedf27cefead737f17d97945cb59e6a40a60483662",
    "warehouse_brick_4f_lod1": "58498df41b6da47ccc85a59c3faf27051bba9e1b729875616f78d834f6519ab6",
}


def contract(doc, data, name):
    records = {
        k: doc[k]
        for k in ("scene", "scenes", "nodes", "materials", "textures", "images", "samplers", "extras")
    }
    records["meshes"] = []
    for mesh in doc["meshes"]:
        (prim,) = mesh["primitives"]
        item = [mesh["name"], prim["material"], prim.get("mode", 4)]
        records["meshes"].append(item)
        if mesh["name"] == name:
            continue
        for key, i in sorted({**prim["attributes"], "indices": prim["indices"]}.items()):
            acc = doc["accessors"][i].copy()
            view = doc["bufferViews"][acc.pop("bufferView")].copy()
            start = view.pop("byteOffset", 0)
            item.append([key, acc, view, data[start : start + view["byteLength"]].hex()])
    return json.dumps(records, sort_keys=True, separators=(",", ":")).encode()


def check(root, original):
    modules = {}
    for catalog in ("neighborhood_civic_catalog", "warehouse_catalog"):
        for module in json.loads((root / (catalog + ".json")).read_text())["modules"]:
            modules[module["name"]] = module
    assert len(EXPECTED) == 12
    for stem, digest in EXPECTED.items():
        name = stem.removesuffix("_lod1")
        module = modules[name]
        entry = module if stem == name else module["lod1"]
        path = root / (stem + ".glb")
        assert path.name == Path(entry["path"]).name, path
        doc, data = read_glb(path)
        fixed = contract(doc, data, name)
        assert hashlib.sha256(fixed).hexdigest() == digest, path
        if original:
            assert fixed == contract(*read_glb(original / path.name), name), path
        assert all((root / im["uri"]).is_file() for im in doc["images"]), path
        logical = {im.get("extras", {}).get("srs_uri", im["uri"]) for im in doc["images"]}
        assert logical == {Path(t["file"]).name for t in module["textures"]}, path
        markers = {n["name"]: n.get("translation", [0, 0, 0]) for n in doc["nodes"]}
        for key, xyz in module["markers_godot_m"].items():
            assert markers[key] == xyz, (path, key)
        faces = {}
        for m in doc["meshes"]:
            (prim,) = m["primitives"]
            if not m["name"].endswith("-colonly"):
                faces[m["name"]] = doc["accessors"][prim["indices"]]["count"] // 3
        assert len(doc["meshes"]) - len(faces) == module["colliders"], path
        assert sum(faces.values()) <= entry["triangles"], path
        shell = next(m for m in doc["meshes"] if m["name"] == name)["primitives"][0]
        attrs = {key: np.array(accessor(doc, data, i)) for key, i in shell["attributes"].items()}
        assert set(attrs) == {"POSITION", "NORMAL", "TANGENT", "TEXCOORD_0", "COLOR_0"}, path
        pos = attrs["POSITION"]
        assert all(len(a) == len(pos) and np.isfinite(a).all() for a in attrs.values()), path
        ids = np.array(accessor(doc, data, shell["indices"])).reshape(-1, 3)
        assert 0 <= ids.min() and ids.max() < len(pos) < 65536, path
        tris = pos[ids]
        assert np.array_equal([tris.min((0, 1)), tris.max((0, 1))], entry["visual_bounds_godot_m"]), path
        a, b, c = tris.transpose(1, 0, 2)
        cross = np.cross(b - a, c - a)
        area = np.linalg.norm(cross, axis=1)
        assert (area > 1e-9).all(), path
        normals = attrs["NORMAL"][ids]
        assert np.allclose(normals, (cross / area[:, None])[:, None, :], atol=0.001), path
        uv = attrs["TEXCOORD_0"] * 4
        assert uv.min() >= 0 and uv.max() < 4, path
        cells = uv.astype(int) @ [1, 4]
        assert (cells[ids] == cells[ids[:, :1]]).all(), path
        assert {1, 11} <= set(cells) <= {1, 7, 10, 11}, path
        print(stem, sum(faces.values()), "/", entry["triangles"], "triangles,", len(faces), "visual surfaces")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "directory",
        type=Path,
        nargs="?",
        default=Path(__file__).resolve().parents[1] / "game/assets/v2/buildings",
    )
    parser.add_argument("--original", type=Path)
    args = parser.parse_args()
    check(args.directory, args.original)
