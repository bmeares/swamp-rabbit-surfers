"""Verify the Unity Park pair against the v2 gameplay and rendering contracts.

Run python assets-src/check_sunday_unity_play.py [landmarks directory].
Requires NumPy. No editor import or disk modifications.
"""

import argparse
from pathlib import Path

import numpy as np
from build_sunday_unity_play import PAD, PLAY, generate, height
from check_sunday_crossings import contract
from validate_assets import accessor, read_glb, validate

# Original v2 graph and exact float32 bounds, including every buffer outside
# the two equipment primitives. Lighting, static spray and colliders count.
STOCK = {
    PLAY: ("3d1f1517411b31c62e72c5551d1f2dfebbe7505d1726789dbfb129eb1f92093a", 101266),
    PAD: ("363f613e3e2b2757deb5200f2dce1b45dc92a007e7ebb9fb9cd38392edb9ecbb", 27548),
}


def primitive(doc, name):
    node = next(n for n in doc["nodes"] if n["name"] == name)
    (p,) = doc["meshes"][node["mesh"]]["primitives"]
    return p


def heights(triangles):
    """Vertical probes of actual triangles, independent of profile sampling."""
    a, b, c = triangles.transpose(1, 0, 2)
    lo = triangles.min(1) - 0.000001
    hi = triangles.max(1) + 0.000001
    b, c = b - a, c - a

    def probe(x, z):
        nearby = (lo[:, 0] <= x) & (x <= hi[:, 0]) & (lo[:, 2] <= z) & (z <= hi[:, 2])
        ax, ay, az = a[nearby].T
        bx, by, bz = b[nearby].T
        cx, cy, cz = c[nearby].T
        den = bx * cz - bz * cx
        u = ((x - ax) * cz - (z - az) * cx) / den
        v = ((z - az) * bx - (x - ax) * bz) / den
        inside = (u >= -0.00001) & (v >= -0.00001) & (u + v <= 1.00001)
        return (ay + u * by + v * cy)[inside]

    return probe


def slides(doc, buf, xyz, faces, tiles):
    # Reproduce unity_play.gdshader's turf lift even where a poorly sampled
    # chute would be mistaken for turf. Test against the original collider,
    # never the generating function's own points.
    p = xyz.copy()
    turf = np.array([height(x, z) for x, _, z in p])
    p[np.abs(p[:, 1] - turf) < 0.018, 1] += 0.039
    a, b, c = p[faces].transpose(1, 0, 2)
    up = np.cross(b - a, c - a)[:, 1] > 1e-8
    bed = heights(p[faces[up & (tiles[faces[:, 0]] == 9)]])
    grass = heights(p[faces[up & (tiles[faces[:, 0]] == 8)]])
    for i in range(3):
        source = primitive(doc, f"slide_{i}-colonly")
        points = np.unique(accessor(doc, buf, source["attributes"]["POSITION"]), axis=0)
        rows = points[np.lexsort((points[:, 0], points[:, 2]))].reshape(-1, 13, 3)
        for x, y, z in rows[:, 3:10].reshape(-1, 3):
            assert np.min(abs(bed(x, z) - y), initial=1) < 0.005, (i, "chute", x, y, z)
            assert np.max(grass(x, z), initial=0) < y - 0.002, (i, "turf", x, y, z)


def jets(doc, xyz, tiles):
    # A dark 88 mm nozzle mouth is centred on every spray anchor.
    caps = xyz[(tiles == 2) & (np.abs(xyz[:, 1] - 0.135) < 1e-6)]
    assert len(caps) == 42 * 16
    for n in doc["nodes"]:
        if not n["name"].startswith("jet_"):
            continue
        p = np.array(n["translation"])
        offset = caps - p
        rim = offset[np.linalg.norm(offset, axis=1) < 0.05]
        assert len(rim) == 16 and np.linalg.norm(rim.mean(0)) < 0.000001, n["name"]
        assert np.allclose(np.linalg.norm(rim, axis=1), 0.044, atol=1e-6), n["name"]


def check(directory):
    for name, (signature, budget) in STOCK.items():
        path = directory / (name + ".glb")
        doc, buf = read_glb(path)
        assert contract(doc, buf, name) == signature, (
            name,
            "gameplay, bounds or material changed",
        )
        report = validate(path)
        surface = primitive(doc, name)
        attr = {
            key: np.array(accessor(doc, buf, index))
            for key, index in surface["attributes"].items()
        }
        assert set(attr) == {"POSITION", "NORMAL", "TANGENT", "TEXCOORD_0"}
        xyz = attr["POSITION"]
        assert all(len(xyz) == len(a) and np.isfinite(a).all() for a in attr.values())
        info = doc["accessors"][surface["attributes"]["POSITION"]]
        assert np.array_equal(xyz.min(0), info["min"]) and np.array_equal(
            xyz.max(0), info["max"]
        )
        normal = attr["NORMAL"]
        tangent = attr["TANGENT"][:, :3]
        for v in (normal, tangent):
            assert np.allclose(np.linalg.norm(v, axis=1), 1)
        assert np.abs(np.sum(normal * tangent, axis=1)).max() < 1e-6
        assert (attr["TANGENT"][:, 3] == 1).all()
        faces = np.array(accessor(doc, buf, surface["indices"])).reshape(-1, 3)
        assert len(faces) < budget and len(np.unique(faces)) == len(xyz)
        a, b, c = xyz[faces].transpose(1, 0, 2)
        cross = np.cross(b - a, c - a)
        assert (np.sum(cross[:, None, :] * normal[faces], axis=2) > 1e-9).all(), (
            name,
            "winding",
        )
        uv = attr["TEXCOORD_0"]
        assert np.all((uv >= 0) & (uv <= 1))
        cells = np.floor(uv * 4).astype(int)
        assert np.max(abs(uv * 4 - cells - 0.5)) <= 0.4
        tiles = cells[:, 0] + 4 * cells[:, 1]
        assert (tiles[faces] == tiles[faces[:, 0:1]]).all()
        if name == PLAY:
            slides(doc, buf, xyz, faces, tiles)
        else:
            jets(doc, xyz, tiles)
        assert generate(path) == path.read_bytes(), (name, "rebuild differs")
        print(
            f"{name}  {len(faces):,} equipment triangles, {report['triangles']:,} including "
            "fixtures and fallback. Gameplay, bounds, surface and rebuild OK."
        )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "directory",
        type=Path,
        nargs="?",
        default=Path(__file__).resolve().parents[1] / "game/assets/v2/landmarks",
    )
    check(parser.parse_args().directory.resolve())
