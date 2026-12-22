"""Check both lookout variants and their reproducibility. Accepts a landmark directory."""

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from build_sunday_lookout import BUILD, LANDMARKS, NAME, outputs
from PIL import Image
from validate_assets import accessor, read_glb, validate

# Captured on the Blender exports from build_paris_ruin.py.
LEGACY = (
    "4402da5a1cedef68cc7f4f26f20ea43dec0d6b02820702caa6b43ecf7a5b8b6b",
    "64d8404b9264d8b0571b2e5c760898cde08df5596e05f175dd39dee746a570c1",
)


def contract(path):
    """Hash the scene graph, materials, all exact per-mesh extrema and collider streams."""
    doc, buf = read_glb(path)
    digest = hashlib.sha256()

    def add(value):
        digest.update(json.dumps(value, sort_keys=True, separators=(",", ":")).encode())

    add({k: doc[k] for k in ("scene", "scenes", "nodes", "materials", "textures", "samplers", "images")})
    for mesh in doc["meshes"]:
        (p,) = mesh["primitives"]
        add([mesh["name"], p["material"], p.get("mode", 4)])
        pos = p["attributes"]["POSITION"]
        xyz = np.asarray(accessor(doc, buf, pos))
        bounds = [xyz.min(0).tolist(), xyz.max(0).tolist()]
        spec = doc["accessors"][pos]
        assert bounds == [spec["min"], spec["max"]], mesh["name"]
        add(bounds)
        if mesh["name"].endswith("-colonly"):
            for key, index in sorted(dict(indices=p["indices"], **p["attributes"]).items()):
                a = doc["accessors"][index]
                view = doc["bufferViews"][a["bufferView"]]
                start = view.get("byteOffset", 0)
                add([key, {k: v for k, v in a.items() if k != "bufferView"}, view.get("byteStride")])
                digest.update(buf[start : start + view["byteLength"]])
    return digest.hexdigest()


def check(directory):
    # The unmodified bench, fallen lattice and sign frame still use these cells.
    with Image.open(directory / (NAME + "_albedo.png")) as atlas:
        assert atlas.size == (2048, 2048)
        original = hashlib.sha256(atlas.crop((0, 0, 2048, 768)).tobytes()).hexdigest()
        assert original == "804eb653d9c526ad1dd3a38f3b2eb8ac6b2b301fd0cb851010e6dd352b0bbb2b"
    for far in (False, True):
        path = directory / (NAME + ("_lod1" if far else "") + ".glb")
        assert contract(path) == LEGACY[far], f"{path.name} no longer matches v2"
        result = validate(path.resolve())
        assert result["triangles"] <= (2000 if far else 15000)
        doc, buf = read_glb(path)
        for mesh in doc["meshes"]:
            if mesh["name"] not in BUILD:
                continue
            (p,) = mesh["primitives"]
            a = {k: np.asarray(accessor(doc, buf, i)) for k, i in p["attributes"].items()}
            xyz = a["POSITION"]
            assert all(len(v) == len(xyz) and np.isfinite(v).all() for v in a.values())
            assert np.allclose(np.linalg.norm(a["NORMAL"], axis=1), 1)
            assert np.allclose(np.linalg.norm(a["TANGENT"][:, :3], axis=1), 1)
            assert np.max(abs((a["NORMAL"] * a["TANGENT"][:, :3]).sum(1))) < 1e-5
            assert a["COLOR_0"][:, 3].min() == 1
            assert 0 < a["TEXCOORD_0"].min() and a["TEXCOORD_0"].max() < 1
            ids = np.asarray(accessor(doc, buf, p["indices"])).reshape(-1, 3)
            assert len(np.unique(ids)) == len(xyz)
            x, y, z = xyz[ids].transpose(1, 0, 2)
            assert np.linalg.norm(np.cross(y - x, z - x), axis=1).min() > 1e-9
        print(path.name, result["triangles"], "triangles, scene, bounds and collision OK")
    for path, data in outputs(directory):
        assert path.read_bytes() == data, f"Rebuild differs at {path.name}"
        print(path.name, "byte-identical rebuild")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=LANDMARKS)
    check(parser.parse_args().directory)
