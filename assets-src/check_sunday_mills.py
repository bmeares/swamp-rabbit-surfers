"""Check the mill kit against the original catalog, including the distinct LOD bounds.

Pass --original DIR containing the previous fourteen GLBs for an additional
byte-level comparison of each collision payload and the full attachment graph.
"""

import argparse
import json
from pathlib import Path

import numpy as np
from validate_assets import accessor, read_glb


def contract(doc, binary):
    # The GLB writer may reorder buffer views and accessors when adding vertex
    # colours. Compare the attributes with their payloads, independent of offsets.
    records = {
        key: doc[key] for key in ("scene", "scenes", "nodes", "materials", "textures", "images", "samplers")
    }
    for mesh in doc["meshes"]:
        (prim,) = mesh["primitives"]
        records[mesh["name"]] = prim["material"]
        if not mesh["name"].endswith("-colonly"):
            continue
        for attr, index in {**prim["attributes"], "indices": prim["indices"]}.items():
            acc = doc["accessors"][index].copy()
            view = doc["bufferViews"][acc.pop("bufferView")]
            start = view.get("byteOffset", 0)
            records[mesh["name"], attr] = acc, binary[start : start + view["byteLength"]]
    return records


def check(root, original):
    modules = json.loads((root / "mill_catalog.json").read_text())["modules"]
    assert len(modules) == 7
    for module in modules:
        for far, entry in enumerate((module, module["lod1"])):
            path = root / Path(entry["path"]).name
            doc, data = read_glb(path)
            assert len(doc["materials"]) == 1 and len(doc["images"]) == 4, path
            assert all((root / im["uri"]).is_file() for im in doc["images"]), path
            # Water tower ORM and emission have byte-identical aliases in
            # the shared brick atlas. Verify the logical and physical links.
            logical = [im.get("extras", {}).get("srs_uri", im["uri"]) for im in doc["images"]]
            assert logical == [
                Path(module["textures"][key]).name for key in ("albedo", "normal", "orm", "emissive")
            ], path
            if original:
                assert contract(doc, data) == contract(*read_glb(original / path.name)), path
            markers = {node["name"]: node.get("translation") for node in doc["nodes"]}
            for key, xyz in module["markers_godot_m"].items():
                assert np.allclose(markers[key], xyz, atol=1e-6, rtol=0), (path, key)
            assert {m["name"] for m in doc["meshes"][1:]} == set(module["collision_bounds_godot_m"]), path
            (prim,) = doc["meshes"][0]["primitives"]
            assert prim["material"] == 0
            attrs = {k: np.array(accessor(doc, data, i)) for k, i in prim["attributes"].items()}
            pos = attrs["POSITION"]
            assert set(attrs) == {"POSITION", "NORMAL", "TANGENT", "TEXCOORD_0", "COLOR_0"}
            assert all(len(a) == len(pos) and np.isfinite(a).all() for a in attrs.values()), path
            ids = np.array(accessor(doc, data, prim["indices"])).reshape(-1, 3)
            assert 0 <= ids.min() and ids.max() < len(pos) < 65536, path
            assert (1 if far else 5000) <= len(ids) <= entry["triangles"], path
            tris = pos[ids]
            assert np.array_equal([tris.min((0, 1)), tris.max((0, 1))], entry["visual_bounds_godot_m"]), path
            a, b, c = tris.transpose(1, 0, 2)
            cross = np.cross(b - a, c - a)
            assert (np.linalg.norm(cross, axis=1) > 1e-9).all(), path
            assert ((cross * attrs["NORMAL"][ids[:, 0]]).sum(axis=1) > 0).all(), path
            uv = attrs["TEXCOORD_0"] * 4
            assert uv.min() >= 0 and uv.max() < 4, path
            cells = uv.astype(int) @ [1, 4]
            assert (cells[ids] == cells[ids[:, :1]]).all(), path
            assert set(cells) <= {1, 7, 10, 11}, path
            if module["name"] == "mill_water_tower":
                assert 10 in cells, path
            elif module["name"] != "mill_smokestack":
                assert {1, 11} <= set(cells), path
            print(path.stem, len(ids), "/", entry["triangles"])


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
