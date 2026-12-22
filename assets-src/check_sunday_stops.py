"""Check placement and rendering contracts and deterministic regeneration.

python -B assets-src/check_sunday_stops.py [path/to/assets/v2]
"""

import argparse
import json
from hashlib import sha256
from pathlib import Path

import numpy as np
from build_sunday_stops import ASSETS, BASE, build
from validate_assets import accessor, read_glb
from vehicles import trolley_layout as atlas

# Original bindings and colliders, with new pavilion dividers between bays.
CONTRACT = {
    "props/bcycle_bike": "110690a49adc896824d431ce854b77608131648ec82b2fd5b57da47756bb2a3f",
    "props/bcycle_station": "b821d513783490306799355982feeb148be6e1760431fcbacb2f096678463b71",
    "vehicles/trolley_stop": "3fc98abd0ee67c5b573ee82fd7588e30a7843cdfba155b3d55846eca514ff44d",
    "vehicles/trolley_stop_lod1": "5714cf3bcbcf49ece078f9ec1437347ee13a04e94a3cd87ad361305ba7b09a82",
    "landmarks/adaptive_sports_pavilion": "668eeb6333ea90784d3eae45b3156d02d863d4fa181d5102e8db0241e808082b",
    "landmarks/adaptive_sports_pavilion_lod1": "e59d10f720566d18a6dc74dd07fd13196ccd0f661d506db5c5cfcd63c3970291",
}


def contract(doc, data):
    binding = {
        k: doc[k] for k in ("scene", "scenes", "nodes", "images", "textures", "samplers", "materials")
    }
    meshes = doc["meshes"]
    binding["mesh_names"] = [mesh["name"] for mesh in meshes]
    (prim,) = meshes[0]["primitives"]
    binding["material"] = prim["material"]
    pos = doc["accessors"][prim["attributes"]["POSITION"]]
    binding["bounds"] = np.array([pos["min"], pos["max"]], float).tolist()
    binding["colliders"] = meshes[1:]
    digest = sha256(json.dumps(binding, sort_keys=True).encode())
    for mesh in meshes[1:]:
        assert mesh["name"].endswith("-colonly")
        (p,) = mesh["primitives"]
        for i in [*p["attributes"].values(), p["indices"]]:
            spec = doc["accessors"][i]
            digest.update(json.dumps(spec, sort_keys=True).encode())
            view = doc["bufferViews"][spec["bufferView"]]
            start = view.get("byteOffset", 0)
            digest.update(data[start : start + view["byteLength"]])
    return digest.hexdigest()


def check_uv(key, pos, uv, n, idx):
    assert uv.min() >= 0 and uv.max() <= 1
    a, b, c = uv[idx].transpose(1, 0, 2)
    assert np.min(np.abs(np.linalg.det(np.stack([b - a, c - a], 1)))) > 1e-12
    if "trolley" in key:
        pixels = uv * atlas.SIZE
        labels = np.full(len(pos), -1)
        for code, tile in enumerate(["sign_white", "lamp", "stop_blade", "stop_info"]):
            x, y, w, h = atlas.PANELS[tile] if code >= 2 else atlas.swatch_rect(tile)
            picked = np.all((pixels >= [x, y]) & (pixels <= [w, h]), 1)
            if code < 2:
                assert np.any(picked)
                if tile == "lamp":
                    assert np.all((pos[picked, 1] > 2.65) & (pos[picked, 1] < 2.85))
            else:
                # Adjacent islands share a UV edge. Separate by sign height.
                picked &= pos[:, 1] > 2 if code == 2 else pos[:, 1] < 2
                assert picked.sum() == (8 if code == 2 else 4)
                for side in [-1, 1] if code == 2 else [-1]:
                    f = picked & (n[:, 2] * side > 0.9)
                    assert f.sum() == 4
                    coords = pos[f, :2] * [side, -1]
                    expected = (coords - coords.min(0)) / np.ptp(coords, axis=0) * [w - x, h - y] + [
                        x,
                        y,
                    ]
                    assert np.allclose(pixels[f], expected)
            labels[picked] = code
        assert labels.min() >= 0 and np.all(np.ptp(labels[idx], axis=1) == 0)
        return
    cell = (uv * 4).astype(int) @ [1, 4]
    assert np.all(np.ptp(cell[idx], axis=1) == 0)
    if key.endswith("bike"):
        assert set(cell) == {2, 3, 7}
    elif key.endswith("station"):
        assert set(cell) == {7, 11}
        screen = pos[cell == 11]
        assert len(screen) == 4 and np.allclose(screen.mean(0), [-3.17, 1.34, -0.337])
    else:
        assert set(cell) == {7, 10}
        glow = pos[cell == 10]
        assert np.all(abs(abs(glow[:, 0]) - 2.2) < 0.21)
        assert np.all(abs(glow[:, 1] - 3.3) < 0.09) and np.all(abs(glow[:, 2]) < 0.21)
        assert glow[:, 0].min() < 0 < glow[:, 0].max()


def check(directory):
    for key, (_, limit) in ASSETS.items():
        path = directory / (key + ".glb")
        doc, data = read_glb(path)
        assert contract(doc, data) == CONTRACT[key], key
        if "pavilion" in key:
            # All three bays have continuous clearance from trail to rear edge.
            collider = doc["meshes"][1]["primitives"][0]
            points = np.array(accessor(doc, data, collider["attributes"]["POSITION"]))
            dividers = points[points[:, 1] > .21]
            assert len(dividers)
            for x in (-2.5, 0, 2.5):
                assert min(abs(dividers[:,0] - x)) > 1.13
            for x in (-1.25, 1.25):
                assert (abs(dividers[:,0] - x) < .12).any()
        for im in doc["images"]:
            assert (path.parent / im["uri"]).is_file()
        (p,) = doc["meshes"][0]["primitives"]
        attrs = {k: np.array(accessor(doc, data, i)) for k, i in p["attributes"].items()}
        pos, n, uv, t, col = [
            attrs[k] for k in ("POSITION", "NORMAL", "TEXCOORD_0", "TANGENT", "COLOR_0")
        ]
        for a in attrs.values():
            assert np.isfinite(a).all() and len(a) == len(pos)
        spec = doc["accessors"][p["attributes"]["POSITION"]]
        assert np.array_equal([pos.min(0), pos.max(0)], [spec["min"], spec["max"]])
        assert np.all(col[:, 3] == 1) and np.ptp(col[:, :3]) > 0.5
        assert np.allclose(np.linalg.norm(n, axis=1), 1)
        assert np.allclose(np.linalg.norm(t[:, :3], axis=1), 1)
        assert np.all(abs(t[:, 3]) == 1) and np.max(abs((n * t[:, :3]).sum(1))) < 1e-5
        indices = np.array(accessor(doc, data, p["indices"])).reshape(-1, 3)
        assert 0 < len(indices) <= limit and indices.min() >= 0 and indices.max() < len(pos)
        a, b, c = pos[indices].transpose(1, 0, 2)
        cross = np.cross(b - a, c - a)
        assert np.min((cross * n[indices].mean(1)).sum(1)) > 1e-10
        check_uv(key, pos, uv, n, indices)
        assert path.read_bytes() == build(path, key), f"{key} differs from a fresh build"
        print(key, len(indices), "triangles, placement contracts, geometry, UVs and rebuild OK")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path, default=BASE)
    check(parser.parse_args().directory)
