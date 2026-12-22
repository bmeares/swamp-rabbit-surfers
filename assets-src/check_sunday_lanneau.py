"""Check the Lanneau house LODs and reproduce both exports off-tree.

python3 assets-src/check_sunday_lanneau.py [landmarks_directory]
"""

from argparse import ArgumentParser
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np
from build_sunday_lanneau import LANDMARKS, NAME, ORIGINAL, build
from check_sunday_civic import contract, surfaces, walkable
from validate_assets import read_glb, validate


def check(path, suffix):
    stats = validate(path)
    doc, data = read_glb(path)
    assert contract(doc, data) == ORIGINAL[suffix], path
    (_, attrs, ids, spec), (_, collider, indices, _) = surfaces(doc, data)
    points = attrs["POSITION"]
    assert np.array_equal([points.min(0), points.max(0)], [spec["min"], spec["max"]])
    assert len(points) < 65536
    assert len(ids) <= (18000 if suffix else 50000)
    for values in attrs.values():
        assert np.isfinite(values).all() and len(values) == len(points)
    normals, tangents = attrs["NORMAL"], attrs["TANGENT"][:, :3]
    for directions in (normals, tangents):
        assert np.allclose(np.linalg.norm(directions, axis=1), 1, atol=1e-5)
    assert np.max(abs((normals * tangents).sum(1))) < 1e-5
    uv = attrs["TEXCOORD_0"]
    assert np.all((uv > 0) & (uv < 1))
    triangles = points[ids]
    a, b, c = triangles.transpose(1, 0, 2)
    face = np.cross(b - a, c - a)
    assert np.min(np.linalg.norm(face, axis=1)) > 1e-10
    assert np.all((face * normals[ids].mean(axis=1)).sum(1) > 0)

    # Check the full tread width and the landing up to the porch anchor.
    # The accepted porch marker is 2 cm above the underlying collision hull.
    visible = walkable(triangles)
    physical = walkable(collider["POSITION"][indices])
    for j in range(7):
        for x in np.linspace(-2.65, 2.65, 17):
            for dz in (-0.09, 0, 0.09):
                for surface in (physical, visible):
                    surface(x, 0.15 * (j + 1), -9.70 + 0.24 * j + dz, 0.001)
    for x in np.linspace(-1.6, 1.6, 11):
        for z in np.linspace(-8.14, -6.1, 9):
            physical(x, 1.03, z, 0.001)
            visible(x, 1.05, z, 0.001)
    print(path.name, stats["sha256"], "validated", len(ids), "triangles,", len(points), "vertices")


def main(directory):
    with TemporaryDirectory() as tmp:
        paths = []
        for suffix in ORIGINAL:
            path = directory / (NAME + suffix + ".glb")
            check(path, suffix)
            (Path(tmp) / path.name).write_bytes(path.read_bytes())
            paths.append(path)
        build(Path(tmp))
        for path in paths:
            assert path.read_bytes() == (Path(tmp) / path.name).read_bytes(), path
        print("Both LODs regenerate byte-for-byte.")


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=LANDMARKS)
    main(parser.parse_args().directory.resolve())
