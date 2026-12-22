"""Check Greenville's rebuilt street GLBs against the original exports.

python3 -B assets-src/check_sunday_lanterns.py [game/assets/v2/props]
"""

import argparse
import json
from hashlib import sha256
from pathlib import Path

import numpy as np
from build_sunday_lanterns import ASSETS, LENS, PROPS, build
from validate_assets import accessor, read_glb

# Scene, nodes, transforms, exact ground contact points, mesh names,
# material/atlas references, bounds and every original collision stream.
CONTRACT = {
    "lamp_post_cobra": "8527fec86682d8b35c0cb632288c5f409fb427550517c3606495219820ce151b",
    "lamp_post_cobra_lod1": "44a9fc221c9d7252003795861d0d4a1c1cdc3b7126eeb93b2951d638bdb1f4ad",
    "fire_hydrant": "e101ad8451c72d61798b45d63c397950ffd2a92f5b6c3396f9833707ae649eb1",
    "traffic_signal": "2760cc268e001c8e98c9e2d8dbc0c6ec65701745a07ccbd5e5f5c2859893a2e5",
    "stop_sign": "138b6af0af2a355da483eee818c17ad27cc51d871d4237ddeccfaf599c9df017",
}


def contract(doc, data):
    fixed = {
        k: v
        for k, v in doc.items()
        if k not in ("asset", "meshes", "accessors", "bufferViews", "buffers")
    }
    visual, *colliders = doc["meshes"]
    (prim,) = visual["primitives"]
    fixed["mesh"] = visual["name"]
    fixed["material"] = prim["material"]
    fixed["colliders"] = colliders
    pos = prim["attributes"]["POSITION"]
    points = np.array(accessor(doc, data, pos))
    fixed["foot"] = np.unique(points[points[:, 1] == 0], axis=0).tolist()
    fixed["bounds"] = [doc["accessors"][pos][key] for key in ("min", "max")]
    digest = sha256(json.dumps(fixed, sort_keys=True).encode())
    for mesh in colliders:
        assert mesh["name"] == "structure-colonly"
        (p,) = mesh["primitives"]
        for i in [*p["attributes"].values(), p["indices"]]:
            a = doc["accessors"][i]
            view = doc["bufferViews"][a["bufferView"]]
            start = view.get("byteOffset", 0)
            digest.update(json.dumps(a, sort_keys=True).encode())
            digest.update(data[start : start + view["byteLength"]])
    return digest.hexdigest()


CHIPS = {
    "lamp_post_cobra": {1, 3, 4, LENS, 15},
    "lamp_post_cobra_lod1": {3, LENS},
    "fire_hydrant": {4},
    "traffic_signal": {5, 7, 13, 14, 15, 21, 24, 25},
    "stop_sign": {3, 9, 20, 21},
}


def check(path):
    name = path.stem
    doc, data = read_glb(path)
    assert contract(doc, data) == CONTRACT[name], (
        name,
        "changed scene, material, contact, bounds or collision",
    )
    (prim,) = doc["meshes"][0]["primitives"]
    assert prim.get("mode", 4) == 4
    for image in doc["images"]:
        assert (path.parent / image["uri"]).is_file(), image["uri"]
    attrs = prim["attributes"]
    p, n, t, color, uv = [
        np.asarray(accessor(doc, data, attrs[k]))
        for k in ("POSITION", "NORMAL", "TANGENT", "COLOR_0", "TEXCOORD_0")
    ]
    assert np.isfinite(np.column_stack((p, n, t, color, uv))).all()
    spec = doc["accessors"][attrs["POSITION"]]
    assert np.array_equal([p.min(0), p.max(0)], [spec["min"], spec["max"]])
    assert np.allclose(np.linalg.norm(n, axis=1), 1)
    assert np.allclose(np.linalg.norm(t[:, :3], axis=1), 1)
    assert np.max(np.abs((t[:, :3] * n).sum(1))) < 1e-5
    assert (abs(t[:, 3]) == 1).all()
    assert (color[:, 3] == 1).all() and np.ptp(color[:, :3]) > 0.1
    indices = np.asarray(accessor(doc, data, prim["indices"])).reshape(-1, 3)
    assert np.array_equal(np.unique(indices), np.arange(len(p)))
    assert 0 < len(indices) <= ASSETS[name][1]
    a, b, c = p[indices].transpose(1, 0, 2)
    assert ((np.cross(b - a, c - a) * n[indices].mean(1)).sum(1) > 1e-10).all()
    assert (abs(np.linalg.det(uv[indices[:, 1:]] - uv[indices[:, :1]])) > 1e-12).all()
    grid = 4 if name.startswith("lamp_") else 16
    tile = np.floor(uv * grid).astype(int)
    assert (abs(uv * grid - tile - 0.5) < 0.17).all()
    if grid == 16:
        tile[:, 1] = 15 - tile[:, 1]
    cell = tile @ [1, grid]
    assert set(cell) == CHIPS[name]
    assert (cell[indices] == cell[indices[:, :1]]).all()
    if grid == 4:
        lit = p[cell == LENS]
        assert (color[cell == LENS] == 1).all()
        assert ((lit[:, 1] > 9.003) & (lit[:, 1] < 9.035)).all()
        # The two tiers have matching banks of four warm panels.
        for x in (-0.092, 0.092):
            for z in (-2.17, -2.35, -2.53, -2.71):
                offset = lit[:, [0, 2]] - [x, z]
                panel = offset[np.linalg.norm(offset, axis=1) < 0.09]
                assert len(panel) >= 4 and np.allclose(panel.mean(0), 0, atol=0.002)
    if name == "stop_sign":
        legend = np.isclose(p[:, 0], -0.181)
        assert legend.sum() > 20 and (n[legend, 0] < -0.99).all()
    if name == "traffic_signal":
        for chip, y in [(24, 4.174), (15, 3.815), (21, 3.456)]:
            lens = (cell == chip) & (p[:, 0] < -0.31)
            assert np.isclose(p[lens, 1].mean(), y) and (n[lens, 0] < -0.94).all()
    assert path.read_bytes() == build(path), (name, "rebuild differs")
    print(f"{name} passed, {len(indices)} triangles, one surface")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path, default=PROPS)
    directory = parser.parse_args().directory
    for name in ASSETS:
        check(directory / (name + ".glb"))
