"""Verify the Unity Park render meshes against their original GLB contracts.

Run python assets-src/check_sunday_unity_bridges.py DIR on a copy of the
v2 landmarks directory. Reads the GLB and texture files, then rebuilds
both spans in memory. No editor import is needed.
"""

import argparse
from pathlib import Path

import numpy as np
from build_sunday_unity_bridges import AURO, LIMIT, SPAN, SPINKS, generate
from check_sunday_crossings import contract
from validate_assets import accessor, read_glb, validate

# Captured from the pre-Sunday GLBs. The trail kit's contract includes the
# actual float32 bounds, node graph, all anchors, texture and material bindings,
# and every original accessor and indexed byte of collision AND light fixtures.
ORIGINAL = {
    AURO: "cb8f08bd4cdd735040f43a66dff91735920b403f248e4d0557455607a14c2012",
    SPINKS: "8a3a68b02b4f966176d46b7ea131bdf07084aead4ebdc1a698c7782cf7f9d75e",
}


def riding_surface(name, xyz, triangles, cross):
    half = SPAN[name] / 2
    x, y, z = xyz.T
    dy = y + 0.35 * (x / half) ** 2
    # Count only the top faces of the planks, including their 2.5 mm chamfers.
    # Each full-width board goes from one recessed seam to the next. Check
    # projected area per board so a missing or doubled face can't hide in a sum.
    deck = ((dy >= -0.00251) & (dy <= 1e-6) & (abs(z) <= 2))[triangles].all(1)
    top = triangles[deck]
    assert (cross[deck, 1] > 0).all(), (name, "underside in board layer")
    board = np.floor((x[top].mean(1) + half) * 5).astype(int)
    area = np.bincount(board, weights=cross[deck, 1] * 0.5)
    assert len(area) == SPAN[name] * 5 and np.allclose(area, 0.8, atol=1e-5), (
        name,
        "deck coverage",
    )
    seam = xyz[np.unique(top)]
    seam = seam[np.isclose(abs(seam[:, 2]), 2)]
    for s in [-1, 1]:
        edge = seam[seam[:, 2] == 2 * s]
        for i in range(int(10 * half) + 1):
            row = edge[np.abs(edge[:, 0] - (i * 0.2 - half)) < 1e-5]
            assert len(row) and np.allclose(
                row[:, 1], -0.35 * (row[:, 0] / half) ** 2 - 0.0025, atol=1e-6
            ), (name, "grade", s, i)
    # Allow the recessed fasteners and wear strip. The game adds rail
    # collision at z=±2.08 and omits it at the two Spinks side junctions.
    rail = (dy > 0.004) & (dy < 2.65)
    assert np.all(abs(z[rail]) > 1.92), (name, "rider clearance")
    # Both edges of the rolled cap must follow the deck grade. Check
    # each side independently, including its end stations.
    stations = (
        np.linspace(-14, 14, 29) if name == SPINKS else np.linspace(-half, half, 35)
    )
    for side in (-1, 1):
        for offset in (2.024, 2.136):
            cap = np.isclose(dy, 1.345, atol=1e-6) & np.isclose(z, offset * side)
            assert np.array_equal(np.unique(x[cap]), stations), (
                name,
                "handrail grade",
                side,
            )
    if name == SPINKS:
        assert np.all(abs(x[rail]) <= 14), "Spinks turning mouth obstructed"
        assert all(np.isclose(x[rail], s * 14).any() for s in [-1, 1])
    else:
        # Match the four in-world poured footings and the original suspension
        # cable's highest and lowest stations, on both sides of the river.
        for s in [-1, 1]:
            feet = xyz[(y < -2.24) & (z * s > 2.1)]
            for end in [-1, 1]:
                pts = feet[feet[:, 0] * end > 0]
                center = (pts.min(0) + pts.max(0)) / 2
                assert np.allclose(center, [16 * end, -2.245, 2.6 * s])
            for px in (-16, 0, 16):
                height = 2.05 + 7.6 * (px / 16) ** 2
                assert (
                    (abs(x - px) < 1e-5)
                    & (abs(y - height) < 1e-5)
                    & (abs(z - s * 2.644) < 1e-5)
                ).any(), ("suspension", s, px)


def check(path):
    name = path.stem
    doc, buf = read_glb(path)
    assert contract(doc, buf, name) == ORIGINAL[name], (
        name,
        "bounds, materials, anchors, lighting or collision changed",
    )
    report = validate(path)
    assert report["triangles"] <= LIMIT[name], (name, "visible triangle budget")
    (p,) = next(mesh["primitives"] for mesh in doc["meshes"] if mesh["name"] == name)
    attrs = {k: np.asarray(accessor(doc, buf, i)) for k, i in p["attributes"].items()}
    xyz = attrs["POSITION"]
    assert all(len(a) == len(xyz) and np.isfinite(a).all() for a in attrs.values())
    assert (attrs["COLOR_0"][:, 3] == 1).all()
    n = attrs["NORMAL"]
    assert np.allclose(np.linalg.norm(n, axis=1), 1)
    triangles = np.asarray(accessor(doc, buf, p["indices"])).reshape(-1, 3)
    a, b, c = xyz[triangles].transpose(1, 0, 2)
    cross = np.cross(b - a, c - a)
    assert ((cross[:, None] * n[triangles]).sum(2) > 1e-9).all(), (
        name,
        "triangle winding",
    )
    if name == SPINKS:
        assert (
            len(xyz) < 65536 and doc["accessors"][p["indices"]]["componentType"] == 5123
        ), (name, "16-bit index budget")
    # Only the unchanged fixture mesh can sample the emissive swatch.
    uv = attrs["TEXCOORD_0"]
    assert np.all((uv >= 0) & (uv <= 1))
    # Every face must yield a valid, consistently handed tangent at import.
    t0, t1, t2 = uv[triangles].transpose(1, 0, 2)
    u, v = t1 - t0, t2 - t0
    assert (u[:, 0] * v[:, 1] - u[:, 1] * v[:, 0] > 1e-10).all(), (
        name,
        "UV orientation",
    )
    cells = np.floor(uv * 4).astype(int)
    assert np.isin(cells[:, 0] + 4 * cells[:, 1], [7, 14]).all()
    assert ((uv * 4 - cells >= 0.15) & (uv * 4 - cells <= 0.85)).all()
    assert (cells[triangles] == cells[triangles[:, :1]]).all()
    riding_surface(name, xyz, triangles, cross)
    assert generate(path) == path.read_bytes(), (name, "rebuild differs")
    print(
        name,
        report["triangles"],
        "visible triangles. Geometry, gameplay contract and rebuild OK.",
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    directory = parser.parse_args().directory.resolve()
    for name in SPAN:
        check(directory / (name + ".glb"))
