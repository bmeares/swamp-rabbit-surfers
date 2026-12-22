"""Check exported house geometry, night-light UVs and placement contracts.

Run with an optional --original directory containing the previous GLBs to
check every marker, collider buffer and material binding against that export.
"""

import argparse
import json
from pathlib import Path

import numpy as np
from validate_assets import accessor, read_glb


def unpack(path):
    doc, blob = read_glb(path)
    visual = {}
    collision = {}
    for mesh in doc["meshes"]:
        (prim,) = mesh["primitives"]
        refs = {**prim["attributes"], "indices": prim["indices"]}
        if mesh["name"].endswith("-colonly"):
            # Compare attribute bytes independent of accessor ordering and packing.
            records = {}
            for name, index in refs.items():
                acc = doc["accessors"][index].copy()
                view = doc["bufferViews"][acc.pop("bufferView")]
                start = view.get("byteOffset", 0)
                records[name] = acc, blob[start : start + view["byteLength"]]
            collision[mesh["name"]] = records
        else:
            assert not visual and prim["material"] == 0
            visual = {name: np.asarray(accessor(doc, blob, index)) for name, index in refs.items()}
    assert set(collision) == {"roof-colonly", "porch-colonly", "shell-colonly"}
    contract = {
        key: doc.get(key) for key in ("scene", "scenes", "nodes", "materials", "textures", "samplers", "images")
    }
    return contract, collision, visual


def check(directory, original):
    catalog = json.loads((directory / "house_catalog.json").read_text())
    pairs = {}
    budgets = [[], []]
    for md in catalog["modules"]:
        name = md["name"]
        for far in range(1 + int("lod1" in md)):
            path = directory / (name + ("_lod1" if far else "") + ".glb")
            contract, collision, v = unpack(path)
            if original:
                old, geometry, _ = unpack(original / path.name)
                assert contract == old and collision == geometry, path
            markers = {node["name"]: node.get("translation") for node in contract["nodes"]}
            for key, vec in md["markers_godot_m"].items():
                assert np.allclose(markers[key], vec, atol=1e-6, rtol=0), (name, key)
            p = v["POSITION"]
            assert np.allclose([p.min(0), p.max(0)], md["visual_bounds_godot_m"], atol=1e-6, rtol=0), path
            ids = v["indices"].reshape(-1, 3)
            assert 0 <= ids.min() and ids.max() < len(p) < 65536, path
            assert len(ids) <= (2000 if far else 2500 if "_bungalow_" in name else md["triangles"]), path
            budgets[far].append(len(ids))
            assert all(len(a) == len(p) and np.isfinite(a).all() for k, a in v.items() if k != "indices")
            a, b, c = p[ids].transpose(1, 0, 2)
            normal = np.cross(b - a, c - a)
            assert np.all(np.linalg.norm(normal, axis=1) > 1e-9), path
            assert np.all(np.sum(normal * v["NORMAL"][ids[:, 0]], axis=1) > 0), path
            uv = v["TEXCOORD_0"] * 4
            assert uv.min() >= 0 and uv.max() < 4, path
            cells = uv.astype(int) @ [1, 4]
            assert (cells[ids] == cells[ids[:, :1]]).all(), path
            assert 5 in cells if "_bungalow_" in name else {10, 11} <= set(cells), path
            key = (md["style"], far)
            if key not in pairs:
                pairs[key] = (collision, v)
            else:
                old_collision, other = pairs.pop(key)
                assert old_collision == collision, path
                for field, values in v.items():
                    assert np.array_equal(other[field], values) == (field != "COLOR_0"), (path, field)
    assert not pairs
    for i, counts in enumerate(budgets):
        print(
            f"LOD{i} passed for {len(counts)} houses, {min(counts)} to {max(counts)} triangles, {sum(counts)} total"
        )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "directory",
        nargs="?",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "game/assets/v2/buildings",
    )
    parser.add_argument("--original", type=Path)
    args = parser.parse_args()
    check(args.directory, args.original)
