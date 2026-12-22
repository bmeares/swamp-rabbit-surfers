"""Check the two Sunday cycles against the original rig and runtime contacts.

python assets-src/check_sunday_trishaws.py [vehicles directory]
"""

import argparse
import json
from hashlib import sha256
from pathlib import Path

import numpy as np
from build_sunday_trishaws import LIMITS, VEHICLES, array, build, read

# SHA-256 of each original scene contract and raw inverse bind matrices.
# Excludes vertex buffers, accessor counts and the generator string.
CONTRACT = {
    "trishaw": "e93ea650b89d9bb5d06fe9348deaa6653b1c927a14c185c9ff5b0a07e9cce12c",
    "pedicab": "106e2adca91700a12037a8cbe3de39b3f85c54a60751f20bdc6926e2ac4ad96a",
}
BOUNDS = {
    "trishaw": [[-0.706, 0, -1.42], [0.692, 1.138, 1.02125168]],
    "pedicab": [[-0.68, 0, -1.01], [0.68, 1.65, 1.61]],
}


def check(path, before=None):
    k = path.stem
    doc, raw = read(path)
    (skin,) = doc["skins"]
    (mesh,) = doc["meshes"]
    (prim,) = mesh["primitives"]
    assert mesh["name"] == k and prim["material"] == 0 and prim.get("mode", 4) == 4
    locked = {
        key: doc.get(key)
        for key in [
            "scene",
            "scenes",
            "nodes",
            "materials",
            "skins",
            "textures",
            "images",
            "samplers",
            "animations",
            "extras",
        ]
    }
    assert (
        sha256(
            json.dumps(locked, sort_keys=True).encode()
            + array(doc, raw, skin["inverseBindMatrices"]).tobytes()
        ).hexdigest()
        == CONTRACT[k]
    )
    for tex in doc["images"]:
        png = path.parent / tex["uri"]
        assert png.read_bytes().startswith(b"\x89PNG\r\n\x1a\n"), tex
        canonical = tex.get("extras", {}).get("srs_uri")
        if canonical:
            assert png.read_bytes() == (path.parent / canonical).read_bytes()
    attrs = {key: array(doc, raw, val) for key, val in prim["attributes"].items()}
    points = attrs["POSITION"]
    assert all(len(a) == len(points) and np.isfinite(a).all() for a in attrs.values())
    triangles = array(doc, raw, prim["indices"]).reshape(-1, 3)
    assert 0 < len(triangles) <= LIMITS[k] and triangles.max() < len(points)
    a, b, c = points[triangles].transpose(1, 0, 2)
    assert np.linalg.norm(np.cross(b - a, c - a), axis=1).min() > 1e-9
    norms = attrs["NORMAL"]
    tan = attrs["TANGENT"]
    assert np.allclose(np.linalg.norm(norms, axis=1), 1)
    assert np.allclose(np.linalg.norm(tan[:, :3], axis=1), 1) and (abs(tan[:, 3]) == 1).all()
    assert np.abs((norms * tan[:, :3]).sum(axis=1)).max() < 1e-5
    assert (abs(attrs["TEXCOORD_0"] - [0.875, 0.375]) < 0.117).all()
    assert ((attrs["COLOR_0"] >= 0) & (attrs["COLOR_0"] <= 1)).all()
    assert np.allclose([points.min(0), points.max(0)], BOUNDS[k], atol=1e-6, rtol=0)
    reference = read(before)[0] if before else None
    for key, bound in [("min", points.min(0)), ("max", points.max(0))]:
        assert np.array_equal(doc["accessors"][prim["attributes"]["POSITION"]][key], bound)
        if reference:
            assert np.array_equal(reference["accessors"][0][key], bound)
    if before:
        assert build(before) == path.read_bytes(), "original rig rebuild differs"
    joints = attrs["JOINTS_0"][:, 0]
    assert np.all(attrs["WEIGHTS_0"] == [1, 0, 0, 0])
    assert np.all(joints[triangles] == joints[triangles[:, 0], None])
    names = [doc["nodes"][i]["name"] for i in skin["joints"]]
    assert set(joints) == set(range(len(names)))

    def part(name):
        return points[joints == names.index(name)]

    taxi = k == "pedicab"
    for name in names:
        if name.startswith("wheel_"):
            node = doc["nodes"][skin["joints"][names.index(name)]]
            hub = np.array(node["translation"]) + [0.03, 0, 0]
            if name == "wheel_front":
                hub += doc["nodes"][skin["joints"][names.index("handlebar")]]["translation"]
            pts = part(name)
            assert np.allclose(pts[pts[:, 1].argmin()], hub * [1, 0, 1], atol=1e-6)
            assert np.isclose(np.linalg.norm(pts[:, 1:] - hub[1:], axis=1).max(), hub[1])
    # player/ride_contact.gd uses these fixed grip and pedal offsets.
    z = 0 if taxi else 0.22
    for side in [-1, 1]:
        for name, center, half in [
            ("handlebar", [side * 0.2485, 1.12, z - 0.46], [0.0585, 0.018, 0.018]),
            ("crank", [side * 0.145, 0.36 + 0.165 * side, z - 0.02], [0.055, 0.01, 0.0425]),
        ]:
            p = part(name)
            if name == "handlebar":
                radius = np.linalg.norm(p[:, 1:] - center[1:], axis=1)
                p = p[(abs(p[:, 0]) > 0.189) & np.isclose(radius, 0.018, atol=1e-6)]
            else:
                p = p[abs(p[:, 0]) > 0.089]
            p = p[(p[:, 0] * side > 0) & (abs(p[:, 1] - center[1]) < 0.025)]
            assert np.allclose((p.min(0) + p.max(0)) * 0.5, center, atol=1e-6)
            assert np.allclose((p.max(0) - p.min(0)) * 0.5, half, atol=1e-6)
    assert build(path) == path.read_bytes(), "non-reproducible GLB"
    print(
        f"{k}: {len(triangles)} triangles, {len(points)} vertices, one surface, six joints, contacts and deterministic rebuild OK"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path, default=VEHICLES)
    parser.add_argument(
        "--before", type=Path, help="Original GLB directory for exact bounds and rebuild comparison"
    )
    args = parser.parse_args()
    for key in LIMITS:
        check(args.directory / (key + ".glb"), args.before / (key + ".glb") if args.before else None)
