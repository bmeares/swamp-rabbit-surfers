"""Verify the three Sunday KGMU exports, optionally against original GLBs.

python3 assets-src/check_sunday_airport.py [landmarks_directory] [--before directory]
"""

import argparse
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np
from build_sunday_airport import LANDMARKS, build
from validate_assets import accessor, read_glb, validate

NAMES = ("kgmu_terminal", "kgmu_hangar", "kgmu_hangar_large")


def geometry(doc, blob, prim):
    points = np.array(accessor(doc, blob, prim["attributes"]["POSITION"]))
    indices = np.array(accessor(doc, blob, prim["indices"])).reshape(-1, 3)
    return points[indices]


def assert_unchanged(old, doc, blob):
    before, data = read_glb(old)
    for field in ("nodes", "scenes", "scene", "materials", "textures", "images", "samplers", "animations"):
        assert doc.get(field) == before.get(field), (old, field)
    for mesh, prior in zip(doc["meshes"], before["meshes"], strict=True):
        assert mesh["name"] == prior["name"]
        (prim,) = mesh["primitives"]
        (orig,) = prior["primitives"]
        assert prim.get("material") == orig.get("material")
        if mesh["name"].endswith("-colonly"):
            for key, index in dict(prim["attributes"], indices=prim["indices"]).items():
                prev = orig["indices"] if key == "indices" else orig["attributes"][key]
                assert accessor(doc, blob, index) == accessor(before, data, prev), (mesh["name"], key)
        else:
            for bound in ("min", "max"):
                assert (
                    doc["accessors"][prim["attributes"]["POSITION"]][bound]
                    == before["accessors"][orig["attributes"]["POSITION"]][bound]
                )


def clear(tris, low, high):
    # A conservative swept AABB, touching the floor is allowed.
    hit = ((tris.max(axis=1) > np.array(low) + 1e-5) & (tris.min(axis=1) < np.array(high) - 1e-5)).all(
        axis=1
    )
    assert not hit.any(), ("obstruction", tris[hit][:2])


def check(path, before):
    report = validate(path)
    doc, blob = read_glb(path)
    if before:
        assert_unchanged(before / path.name, doc, blob)
    (mesh,) = [m for m in doc["meshes"] if not m["name"].endswith("-colonly")]
    (prim,) = mesh["primitives"]
    assert mesh["name"] == path.stem and prim["material"] == 0
    assert "COLOR_0" in prim["attributes"]
    tris = geometry(doc, blob, prim)
    normals = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    assert np.linalg.norm(normals, axis=1).min() > 0
    if path.stem != "kgmu_terminal":
        large = path.stem.endswith("_large")
        radius, ceiling, approach = (16, 7.645, 23) if large else (10, 5.85, 14)
        # Include the full door opening and the parked trainer's tail.
        # The painted floor guides sit up to 24 mm above the slab.
        plane, data = read_glb(path.parent.parent / "vehicles/airplane.glb")
        points = np.concatenate(
            [geometry(plane, data, p) for m in plane["meshes"] for p in m["primitives"]]
        )
        low = points.min(axis=(0, 1)) + [0, 0.15, -approach]
        high = points.max(axis=(0, 1)) + [0, 0.15, 0]
        assert max(abs(low[0]), high[0]) < radius and high[1] < ceiling
        clear(tris, [-radius, 0.175, -approach], [radius, ceiling, high[2]])
        for m in doc["meshes"]:
            if m["name"].endswith("-colonly"):
                clear(geometry(doc, blob, m["primitives"][0]), low, high)
    print(
        path.stem,
        report["triangles"],
        "triangles, one surface,",
        report["colliders"],
        "colliders,",
        report["bounds_m"],
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=LANDMARKS)
    parser.add_argument("--before", type=Path)
    args = parser.parse_args()
    paths = [args.directory.resolve() / (name + ".glb") for name in NAMES]
    for path in paths:
        check(path, args.before)
    with TemporaryDirectory() as temp:
        tmp = Path(temp)
        for path in paths:
            (tmp / path.name).write_bytes(((args.before / path.name) if args.before else path).read_bytes())
        for _ in range(2):
            build(tmp)
            for path in paths:
                assert (tmp / path.name).read_bytes() == path.read_bytes(), path
    print("PASS KGMU geometry, clearance and deterministic round trip")


if __name__ == "__main__":
    main()
