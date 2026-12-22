"""Verify the skinned club trainer and reconstruct it without touching game files.

python3 assets-src/check_sunday_airplane.py [airplane.glb] [--before original.glb]
"""

import argparse
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np
from build_sunday_airplane import ROOT, build
from validate_assets import accessor, read_glb


def check(path, before):
    doc, data = read_glb(path)
    source, old = read_glb(before)
    for key in ("nodes", "scene", "scenes", "materials", "textures", "images", "samplers", "animations"):
        assert doc.get(key) == source.get(key), key
    for image in doc["images"]:
        png = path.parent / image["uri"]
        assert png.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
        # Texture deduplication routes ORM and normal to the landmark atlas.
        original = image.get("extras", {}).get("srs_uri")
        if original:
            assert png.read_bytes() == (path.parent / original).read_bytes()
    (skin,) = doc["skins"]
    (original_skin,) = source["skins"]
    assert skin["name"] == original_skin["name"] == "airplane_rig"
    assert skin["joints"] == original_skin["joints"]
    assert accessor(doc, data, skin["inverseBindMatrices"]) == accessor(
        source, old, original_skin["inverseBindMatrices"]
    )
    (mesh,) = doc["meshes"]
    (surface,) = mesh["primitives"]
    assert mesh["name"] == "airplane" and surface["material"] == 0
    attrs = {k: np.array(accessor(doc, data, v)) for k, v in surface["attributes"].items()}
    pos = attrs["POSITION"]
    for values in attrs.values():
        assert len(values) == len(pos) and np.isfinite(values).all()
    assert np.allclose(np.linalg.norm(attrs["NORMAL"], axis=1), 1)
    assert np.allclose((attrs["NORMAL"] * attrs["TANGENT"][:, :3]).sum(axis=1), 0, atol=2e-6)
    ids = np.array(accessor(doc, data, surface["indices"])).reshape(-1, 3)
    assert 20000 <= len(ids) <= 41422 and ids.min() == 0 and ids.max() < len(pos)
    a, b, c = pos[ids].transpose(1, 0, 2)
    assert np.linalg.norm(np.cross(b - a, c - a), axis=1).min() > 0
    prev = source["meshes"][0]["primitives"][0]["attributes"]["POSITION"]
    for key, bound in (("min", pos.min(0)), ("max", pos.max(0))):
        assert np.array_equal(bound, source["accessors"][prev][key])
        assert np.array_equal(bound, doc["accessors"][surface["attributes"]["POSITION"]][key])
    assert (attrs["WEIGHTS_0"] == [1, 0, 0, 0]).all()
    joint = attrs["JOINTS_0"][:, 0]
    assert set(joint) == set(range(len(skin["joints"])))
    assert (joint[ids] == joint[ids[:, :1]]).all()
    for j, node in enumerate(skin["joints"]):
        bone = doc["nodes"][node]
        points = pos[joint == j]
        name = bone["name"]
        if name.startswith("gear_"):
            assert points[:, 1].min() == 0, name
        if name.startswith(("flap_", "aileron_", "elevator")):
            z = points[:, 2] - bone["translation"][2]
            assert abs(z.min()) < 0.05 and z.max() > 0.32, name
    with TemporaryDirectory() as directory:
        model = Path(directory) / path.name
        model.write_bytes(before.read_bytes())
        for _ in range(2):
            build(model)
            assert model.read_bytes() == path.read_bytes()
    print("PASS trainer rig, materials, bounds, surfaces, contacts and deterministic rebuild")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "path", type=Path, nargs="?", default=ROOT / "game/assets/v2/vehicles/airplane.glb"
    )
    parser.add_argument("--before", type=Path)
    args = parser.parse_args()
    check(args.path, args.before or args.path)
