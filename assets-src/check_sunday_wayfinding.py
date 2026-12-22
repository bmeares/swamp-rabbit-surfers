"""Check the Sunday Rides trail furniture and its game-facing contracts.

python -B assets-src/check_sunday_wayfinding.py [path/to/assets/v2/props]
"""

import argparse
import json
from hashlib import sha256
from pathlib import Path

import numpy as np
from build_sunday_wayfinding import ASSETS, PROPS, build
from validate_assets import accessor, read_glb

# Digests of the original exports, including the selectable kiosk map.
CONTRACT = {
    "trailhead_kiosk": "e3edb38848388ed98d11a4d6889d08f7e79d3d428c2c837eb72fe11a92a53131",
    "trail_sign": "c70e438f71553823fdc6340660975d058e47816aa7976896d532a4173f07bc47",
    "mile_marker": "1b6dbb67ef6c3357293141fe4f8521c8660ed23035c8a612bcd499482553ee1e",
}


def contract(doc, data, key):
    base = {
        k: doc.get(k)
        for k in ("scene", "scenes", "nodes", "images", "textures", "samplers", "materials", "extras")
    }
    base["meshes"] = [m["name"] for m in doc["meshes"]]
    digest = sha256(json.dumps(base, sort_keys=True).encode())
    for mesh in doc["meshes"]:
        (pr,) = mesh["primitives"]
        if mesh["name"] == key:
            pos = doc["accessors"][pr["attributes"]["POSITION"]]
            digest.update(
                json.dumps(
                    [pr["material"], np.array([pos["min"], pos["max"]], float).tolist()]
                ).encode()
            )
            continue
        digest.update(json.dumps(mesh, sort_keys=True).encode())
        for i in [*pr["attributes"].values(), pr["indices"]]:
            a = doc["accessors"][i]
            digest.update(json.dumps(a, sort_keys=True).encode())
            view = doc["bufferViews"][a["bufferView"]]
            start = view.get("byteOffset", 0)
            digest.update(data[start : start + view["byteLength"]])
    return digest.hexdigest()


def check(directory):
    for key, (_, limit) in ASSETS.items():
        path = directory / (key + ".glb")
        doc, data = read_glb(path)
        assert contract(doc, data, key) == CONTRACT[key], key
        for image in doc["images"]:
            assert (directory / image["uri"]).is_file(), image
        (pr,) = next(m["primitives"] for m in doc["meshes"] if m["name"] == key)
        attrs = {k: np.array(accessor(doc, data, i)) for k, i in pr["attributes"].items()}
        pos, n, uv, t, col = [
            attrs[k] for k in ("POSITION", "NORMAL", "TEXCOORD_0", "TANGENT", "COLOR_0")
        ]
        for v in attrs.values():
            assert len(v) == len(pos) and np.isfinite(v).all()
        spec = doc["accessors"][pr["attributes"]["POSITION"]]
        assert np.array_equal([pos.min(0), pos.max(0)], [spec["min"], spec["max"]])
        assert np.all(col[:, 3] == 1) and np.ptp(col[:, :3]) > 0.5
        assert np.allclose(np.linalg.norm(n, axis=1), 1)
        assert np.allclose(np.linalg.norm(t[:, :3], axis=1), 1)
        assert np.max(abs((n * t[:, :3]).sum(1))) < 1e-5 and np.all(abs(t[:, 3]) == 1)
        assert np.all((uv * 4).astype(int) == [3, 1]), "outside shared ivory swatch"
        idx = np.array(accessor(doc, data, pr["indices"])).reshape(-1, 3)
        assert 1000 <= len(idx) < limit and idx.min() >= 0 and idx.max() < len(pos)
        a, b, c = pos[idx].transpose(1, 0, 2)
        assert np.min((np.cross(b - a, c - a) * n[idx].mean(1)).sum(1)) > 1e-10
        a, b, c = uv[idx].transpose(1, 0, 2)
        assert np.min(np.abs(np.linalg.det(np.stack([b - a, c - a], 1)))) > 1e-12
        if key == "mile_marker":
            # The live two-digit label needs a clear face, its marker is at z=-.119.
            assert pos[(pos[:, 1] < 1.04) & (pos[:, 1] > 0.79), 2].min() > -0.119
        if key == "trailhead_kiosk":
            # The kiosk is instanced from its largest mesh. Its ink must sit
            # behind the selectable atlas when the full scene is loaded.
            printed = pos[
                (abs(pos[:, 0]) < 0.5) & (pos[:, 1] > 0.82) & (pos[:, 1] < 2.32) & (pos[:, 2] < -0.06)
            ]
            assert len(printed) > 300 and printed[:, 2].min() > -0.083
        assert path.read_bytes() == build(path), f"{key} differs from fresh build"
        print(
            key,
            len(idx),
            "triangles, placement, markers, collision, map, materials, UVs and rebuild OK",
        )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path, default=PROPS)
    check(parser.parse_args().directory)
