"""Validate the Sunday zoo and rabbit against their original placement contracts.

python -B assets-src/check_sunday_zoo.py [path/to/landmarks]
Use --before PATH to compare all untouched buffer payloads directly, too.
"""

import argparse
import json
from hashlib import sha256
from pathlib import Path

import numpy as np
from sunday_zoo_mesh import GLB, LANDMARKS, RUSTY, ZOO
from validate_assets import validate

CONTRACT = {
    "greenville_zoo_gate": "828d13f45d00eb5b08a025d0ed3bcbeb55b78814e2a019b1a225024bff46c9d7",
    "greenville_zoo_gate_lod1": "7fc767e78df9837a048c24334c02d82d9fd74dc20b37f0566fb0df1696704f2f",
    "rusty_the_rabbit": "2252f2105791a3c2e4d969e3c57a134c3b015ce28c9292d1542f9f7b3d367199",
}


def contract(scene):
    # Include every node (including all non-mesh anchors and their rotations),
    # full material bindings, the aggregate visible AABB and collider bytes.
    d = scene.doc
    contract = {
        k: d[k]
        for k in ["scene", "scenes", "nodes", "materials", "textures", "images", "samplers", "meshes"]
    }
    bounds = []
    payload = {}
    for name, p in scene.parts.items():
        if name.endswith("-colonly"):
            for i in [*p["attributes"].values(), p["indices"]]:
                payload[i] = sha256(scene.data[i]).hexdigest()
        else:
            pos = scene.arrays(name)[0]["POSITION"]
            bounds.append([pos.min(axis=0), pos.max(axis=0)])
    contract["collision"] = payload
    box = np.array(bounds)
    contract["aabb"] = [box[:, 0].min(axis=0).tolist(), box[:, 1].max(axis=0).tolist()]
    return sha256(json.dumps(contract, sort_keys=True).encode()).hexdigest()


def check(directory, baseline):
    result = {}
    for name, limit in [(ZOO, 22500), (ZOO + "_lod1", 2200), (RUSTY, 60000)]:
        path = directory / (name + ".glb")
        entry = validate(path)
        scene = GLB(path)
        entry["contract"] = contract(scene)
        assert entry["contract"] == CONTRACT[name], (name, "anchor, material, collider or bounds drift")
        assert entry["triangles"] <= limit, (name, entry["triangles"])
        if baseline:
            old = GLB(baseline / path.name)
            assert contract(old) == entry["contract"]
            for part, p in old.parts.items():
                if part not in [RUSTY, "gate", "ticket_building", "furnishings"]:
                    for i in [*p["attributes"].values(), p["indices"]]:
                        assert old.data[i] == scene.data[i], (part, i)
        for part in scene.parts:
            if part.endswith("-colonly"):
                continue
            a, i = scene.arrays(part)
            v = a["POSITION"][i]
            area = np.linalg.norm(np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0]), axis=1)
            assert np.min(area) > 1e-10, (name, part, "collapsed triangle")
            n = a["NORMAL"]
            t = a["TANGENT"][:, :3]
            for x in [n, t]:
                assert np.allclose(np.linalg.norm(x, axis=1), 1, atol=0.001), (part, "non-unit basis")
            assert np.abs((n * t).sum(1)).max() < 0.001, (part, "non-orthogonal tangent")
            assert (np.abs(a["TANGENT"][:, 3]) == 1).all()
            uv = a["TEXCOORD_0"]
            assert uv.min() >= 0 and uv.max() <= 1, part
        result[name] = entry
    assert result[ZOO]["textures"] == result[ZOO + "_lod1"]["textures"]
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=LANDMARKS)
    parser.add_argument("--before", type=Path)
    args = parser.parse_args()
    print(json.dumps(check(args.directory.resolve(), args.before), indent=2))
