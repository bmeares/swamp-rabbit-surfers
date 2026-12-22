"""Check the neighborhood GLBs, including sha256 of the original scene contracts.

python3 assets-src/check_sunday_steeples.py [buildings_directory] [--original directory]
"""

import argparse
import json
from hashlib import sha256
from pathlib import Path

import numpy as np
from build_sunday_steeples import BUILDINGS, GAZEBO, GOTHIC, SCHOOL, STONE, WHITE, paths
from validate_assets import accessor, read_glb

# Original scene, marker, material and collision data including binary payloads.
CONTRACTS = {
    "church_brick_gothic": "d899bcc654924fa46a27cd2d083c02f9c895fbcf0a1047dc8dfe5a5f971eba9d",
    "church_brick_gothic_lod1": "7b7809006cf2da15907381c46ad8cc6c06ad612e5127fdef14c481709732c738",
    "church_stone": "1971b3d97460a8c96a01153b06aff1634216783d967f73ea0c0b886d6506e79e",
    "church_stone_lod1": "081a692fefb2b78b188595d063c5dc041b9bba9da9a352ca26ce6b4b21086e36",
    "church_white_clapboard": "b8efe2c0a11e6d91a812c82a5160d25bbd03d85363d07d015a096d11d6064611",
    "church_white_clapboard_lod1": "bbe99ac7394ff9df4a45b4d536929a0481322a71cbd19a0b3cfbc58fbbbeb06a",
    "school_1920s": "f2a42a3dc3e92847d70b3848cdd8e456726371087927d4162da3ba7004207b22",
    "school_1920s_lod1": "16106ac6ac6b9deb45079c015296b4b2477f42187beece8b483b9cbc6a427f1a",
    "rectangular_gazebo": "41a8710ea313b9d65bcc43417da60298e2719e371ecf89b71e10de8247681413",
}
BUDGET = {GOTHIC: 10368, STONE: 12905, WHITE: 11574, SCHOOL: 26046, GAZEBO: 700}


def unpack(path):
    doc, buf = read_glb(path)
    stamp = sha256()

    def record(x):
        stamp.update(json.dumps(x, sort_keys=True, separators=(",", ":")).encode())

    record({k: doc.get(k) for k in ("scene", "scenes", "nodes", "materials", "images", "textures", "samplers")})
    visual = None
    for m in doc["meshes"]:
        (p,) = m["primitives"]
        record([m["name"], p.get("material"), p.get("mode", 4)])
        refs = {**p["attributes"], "indices": p["indices"]}
        if m["name"].endswith("-colonly"):
            for key, i in sorted(refs.items()):
                a = doc["accessors"][i].copy()
                view = doc["bufferViews"][a.pop("bufferView")]
                off = view.get("byteOffset", 0)
                record([key, a])
                stamp.update(buf[off : off + view["byteLength"]])
        else:
            assert visual is None and p["material"] == 0
            visual = {k: np.asarray(accessor(doc, buf, i)) for k, i in refs.items()}
            a = doc["accessors"][refs["POSITION"]]
            record([a["min"], a["max"]])
            xyz = visual["POSITION"]
            assert np.array_equal([xyz.min(0), xyz.max(0)], [a["min"], a["max"]]), path
    assert visual is not None
    return stamp.hexdigest(), visual


def check(directory, original):
    for path in paths(directory):
        stamp, v = unpack(path)
        assert stamp == CONTRACTS[path.stem], (path, "scene or bounds changed", stamp)
        if original:
            assert stamp == unpack(original / path.name)[0], path
        name = path.stem.removesuffix("_lod1")
        far = path.stem.endswith("_lod1")
        pos = v["POSITION"]
        ids = v["indices"].reshape(-1, 3)
        assert 0 <= ids.min() and ids.max() < len(pos) < 65536, path
        assert len(np.unique(ids)) == len(pos), path
        assert len(np.unique(np.sort(ids, axis=1), axis=0)) == len(ids), path
        assert len(ids) <= (3000 if far else BUDGET[name]), path
        if not far and name != GAZEBO:
            assert 5000 <= len(ids), path
        for key, a in v.items():
            assert np.all(np.isfinite(a)) and (key == "indices" or len(a) == len(pos)), path
        a, b, c = pos[ids].transpose(1, 0, 2)
        cross = np.cross(b - a, c - a)
        assert np.linalg.norm(cross, axis=1).min() > 1e-9, path
        assert np.allclose(np.linalg.norm(v["NORMAL"], axis=1), 1, atol=1.0e-5)
        assert (np.einsum("ij,ij->i", cross, v["NORMAL"][ids[:, 0]]) > 0).all(), path
        for key in ["COLOR_0", "TEXCOORD_0"]:
            assert v[key].min() >= 0 and v[key].max() <= 1, path
        if name == GAZEBO:
            assert "TEXCOORD_1" in v
            roof = v["COLOR_0"][:, 2] > v["COLOR_0"][:, 0]
            assert roof.any() and pos[roof, 1].min() > 2.6
            # At the streamed McHan lot even a flat 24 cm deck intersected
            # the grass. Check the uphill corner and the low front lip.
            for x, z, lo, hi in [(-2, 3, 0.42, 0.48), (2, -3, 0.02, 0.08)]:
                corner = np.isclose(pos[:, (0, 2)], [x, z], atol=1e-6).all(axis=1)
                assert corner.any() and lo < pos[corner, 1].max() < hi, path
            for x in (-1.85, 1.85):
                for z in (-2.85, 0, 2.85):
                    for h in (0.05, 2.85):
                        assert np.isclose(pos, [x + 0.09, h, z + 0.09], atol=1e-6).all(axis=1).any()
        else:
            assert np.allclose((v["NORMAL"] * v["TANGENT"][:, :3]).sum(1), 0, atol=1e-6)
            assert np.allclose(np.linalg.norm(v["TANGENT"][:, :3], axis=1), 1, atol=1e-6)
            u, t = np.floor(v["TEXCOORD_0"] * 4).T
            glass = (u + 4 * t) == 11
            assert glass.any() and pos[glass, 1].min() > 0.45
        print(path.name, len(ids), "triangles, 1 draw, contract OK")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=BUILDINGS)
    parser.add_argument("--original", type=Path)
    args = parser.parse_args()
    check(args.directory, args.original)
