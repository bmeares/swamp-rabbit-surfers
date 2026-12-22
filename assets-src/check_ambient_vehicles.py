"""Read-only checks on the packed vehicle data. Run with Python 3 and NumPy.

tools/check_ambient_vehicles.gd additionally checks both rigs in the Godot
importer and exercises the actual wheel animation and pooling code.
"""

import hashlib
import json
from pathlib import Path

import numpy as np

from validate_assets import accessor, read_glb

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game/assets/v2/vehicles"


def check_model(entry, path, radius, low, aliases):
    assert hashlib.sha256(path.read_bytes()).hexdigest() == entry["sha256"]
    doc, buf = read_glb(path)
    (skin,) = doc["skins"]
    (material,) = doc["materials"]
    assert material["extensions"]["KHR_materials_emissive_strength"]["emissiveStrength"] == 2
    # Check the actual material inputs. The shipped GLBs share identical
    # normal and ORM textures with the trail atlas after deduplication.
    pbr = material["pbrMetallicRoughness"]
    assert material["occlusionTexture"]["index"] == pbr["metallicRoughnessTexture"]["index"]
    for channel, tex in [
        ("albedo", pbr["baseColorTexture"]),
        ("normal", material["normalTexture"]),
        ("orm", pbr["metallicRoughnessTexture"]),
        ("emissive", material["emissiveTexture"]),
    ]:
        image = doc["images"][doc["textures"][tex["index"]]["source"]]
        ref = f"res://assets/v2/vehicles/ambient_vehicle_{channel}.png"
        expected = aliases.get(ref, ref)
        assert (path.parent / image["uri"]).resolve() == ROOT / "game" / expected.removeprefix("res://")
        assert (path.parent / image["uri"]).read_bytes() == (
            OUT / f"ambient_vehicle_{channel}.png"
        ).read_bytes()
    (mesh,) = doc["meshes"]
    (prim,) = mesh["primitives"]
    tri = np.array(accessor(doc, buf, prim["indices"])).reshape(-1, 3)
    assert len(tri) == entry["triangles"] and prim.get("mode", 4) == 4
    assert 3000 <= len(tri) <= 3819 if low else 8000 <= len(tri) <= 14000
    attributes = {name: np.array(accessor(doc, buf, idx)) for name, idx in prim["attributes"].items()}
    pos, normals = attributes["POSITION"], attributes["NORMAL"]
    assert tri.min() >= 0 and tri.max() < len(pos)
    assert np.isfinite(pos).all() and np.allclose(np.linalg.norm(normals, axis=1), 1)
    assert np.allclose(attributes["WEIGHTS_0"], (1, 0, 0, 0))
    joints = attributes["JOINTS_0"][:, 0]
    # No collapsed strips, inverted triangles or faces shared across moving parts.
    a, b, c = pos[tri].transpose(1, 0, 2)
    cross = np.cross(b - a, c - a)
    assert ((cross * normals[tri].mean(axis=1)).sum(axis=1) > 0).all()
    assert (np.ptp(joints[tri], axis=1) == 0).all()
    # The UV islands drive both the paint mask and the light atlas. Keep each
    # triangle in one cell, clear of neighboring materials even at low mips.
    uv = 4 * attributes["TEXCOORD_0"]
    assert (uv % 1 >= 0.059).all() and (uv % 1 <= 0.941).all()
    cells = np.floor(uv).astype(int) @ [1, 4]
    assert {0, 1, 2, 5, 7, 8, 10, 11, 13, 15} <= set(cells)
    assert (np.ptp(cells[tri], axis=1) == 0).all()
    painted = (cells[tri[:, 0]] == 0).sum()
    assert painted > 100 and len(tri) - painted > 500
    nodes = doc["nodes"]
    markers = {n["name"]: n for n in nodes}
    assert abs(markers["front_reference"]["translation"][2] - pos[:, 2].min()) < 0.0001
    assert pos[joints == 0, 1].min() > 0.09
    for name in ("wheel_front_L", "wheel_front_R", "wheel_rear_L", "wheel_rear_R"):
        index = next(i for i, node in enumerate(skin["joints"]) if nodes[node]["name"] == name)
        wheel = markers[name]
        # The existing bind orientation maps local +Y onto world +X.
        x, y, z, w = wheel["rotation"]
        assert np.allclose([2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w)], [1, 0, 0])
        if "front" in name:
            parent = markers["steer_front_" + name[-1]]
            assert skin["joints"][index] in parent["children"]
            assert parent.get("rotation", [0, 0, 0, 1]) == [0, 0, 0, 1]
            wheel = parent
        origin = np.array(wheel["translation"])
        tire = pos[joints == index]
        assert {2, 8} <= set(cells[joints == index])
        assert abs(tire[:, 1].min()) < 0.0001 and abs(origin[1] - radius) < 0.0001
        assert np.isclose(np.linalg.norm((tire - origin)[:, 1:], axis=1).max(), radius)
        assert origin[0] * (-1 if name.endswith("L") else 1) > 0
        assert origin[2] * (-1 if "front" in name else 1) > 0
    print(path.stem, len(tri), "triangles", len(pos), "vertices")
    return np.array([pos.min(axis=0), pos.max(axis=0)])


def main():
    aliases = json.loads((ROOT / "game/data/texture_alias.json").read_text())
    catalog = json.loads((OUT / "ambient_vehicle_catalog.json").read_text())
    assert {m["name"] for m in catalog["modules"]} == {"sedan", "small_suv", "pickup", "delivery_van"}
    for m in catalog["modules"]:
        for tex in m["textures"].values():
            assert hashlib.sha256((ROOT / tex["file"]).read_bytes()).hexdigest() == tex["sha256"]
        r = m["metadata"]["wheel_radius_m"]
        high = check_model(m, ROOT / m["path"], r, False, aliases)
        low = check_model(m["lod1"], ROOT / m["lod1"]["asset"], r, True, aliases)
        assert np.allclose(high, low, atol=0.002), "LOD bounds differ"
    print("AMBIENT_VEHICLES_PASS")


if __name__ == "__main__":
    main()
