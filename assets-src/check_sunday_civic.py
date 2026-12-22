"""Regression check for the five Sunday Rides Heritage Green GLBs. Needs NumPy."""

import argparse
import json
from hashlib import sha256
from pathlib import Path

import numpy as np
from validate_assets import accessor, read_glb

LANDMARKS = Path(__file__).resolve().parents[1] / "game/assets/v2/landmarks"


def contract(doc, buf):
    """Hash original node hierarchy, placements, PBR bindings, bounds and
    byte-exact collider streams, ignoring their location in the GLB."""
    digest = sha256()

    def add(value):
        digest.update(json.dumps(value, sort_keys=True, separators=(",", ":")).encode())

    add({k: doc[k] for k in ("scene", "scenes", "nodes", "materials", "textures", "images", "samplers")})
    for mesh in doc["meshes"]:
        add(mesh["name"])
        (p,) = mesh["primitives"]
        if mesh["name"].endswith("-colonly"):
            for key, i in sorted(dict(p["attributes"], indices=p["indices"]).items()):
                a = doc["accessors"][i].copy()
                v = doc["bufferViews"][a.pop("bufferView")]
                add([key, a, v.get("byteStride")])
                start = v.get("byteOffset", 0)
                digest.update(buf[start : start + v["byteLength"]])
        else:
            pos = doc["accessors"][p["attributes"]["POSITION"]]
            add([p["material"], pos["min"], pos["max"]])
    return digest.hexdigest()


# Computed from the five original v2 exports.
GOLDEN = {
    "childrens_museum_upstate": "320a98c07bc18c227ab54205d6ebe9342cdf2f90d71bfd02a7728db8f2b3702d",
    "greenville_county_museum_of_art": "0dc3be006179ca48b87a99fcd466aaf8e076d55af1e97842a014065e235115b3",
    "hughes_main_library": "a2b19a7d12a577240827a43aeaf10c59b933f335aeed073474527c64d5a48de2",
    "sigal_music_museum": "9860450651bdcf07ecac7d58a3e25f1b802e93cbe413eb6d8904cfc001b8e237",
    "upcountry_history_museum": "df6354e7d3e16204da7a1afec3d025d26cbcfdf34bead83287462308f6f1a63a",
}


def surfaces(doc, buf):
    for mesh in doc["meshes"]:
        (prim,) = mesh["primitives"]
        attrs = {k: np.array(accessor(doc, buf, v)) for k, v in prim["attributes"].items()}
        ids = np.array(accessor(doc, buf, prim["indices"])).reshape(-1, 3)
        yield mesh["name"], attrs, ids, doc["accessors"][prim["attributes"]["POSITION"]]


def walkable(tri):
    # Upward triangles only. Ignore handrails when checking foot support.
    a, b, c = tri.transpose(1, 0, 2)
    keep = np.cross(b - a, c - a)[:, 1] > 1.0e-8
    a = tri[keep, 0]
    b, c = tri[keep, 1] - a, tri[keep, 2] - a
    denom = b[:, 0] * c[:, 2] - b[:, 2] * c[:, 0]

    def check(x, h, z, tolerance):
        dx, dz = x - a[:, 0], z - a[:, 2]
        u = (dx * c[:, 2] - dz * c[:, 0]) / denom
        v = (dz * b[:, 0] - dx * b[:, 2]) / denom
        inside = (u >= -1e-5) & (v >= -1e-5) & (u + v <= 1.00001)
        heights = (a[:, 1] + b[:, 1] * u + c[:, 1] * v)[inside]
        assert np.any(abs(heights - h) <= tolerance), (x, h, z, heights)

    return check


def check(path):
    doc, buf = read_glb(path)
    assert contract(doc, buf) == GOLDEN[path.stem], path
    floor = []
    treads = []
    visual = None
    for name, a, ids, spec in surfaces(doc, buf):
        p = a["POSITION"]
        assert np.min(ids) >= 0 and np.max(ids) < len(p)
        if name in ("plaza-colonly", "entry-colonly"):
            floor.append(p[ids])
        if name == "entry-colonly":
            # The two halves of each stair tread, landing and ramp must be
            # surfaced at the same level as the collider along their width.
            treads.extend(p[ids].mean(1))
        if name.endswith("-colonly"):
            continue
        assert name == path.stem and visual is None
        assert np.array_equal([p.min(0), p.max(0)], [spec["min"], spec["max"]])
        assert 50000 <= len(ids) <= 60000 and len(p) <= 80000
        assert all(np.isfinite(arr).all() and len(arr) == len(p) for arr in a.values())
        normal = a["NORMAL"]
        tan = a["TANGENT"]
        assert np.allclose(np.linalg.norm(normal, axis=1), 1, atol=1.0e-5)
        assert np.allclose(np.linalg.norm(tan[:, :3], axis=1), 1, atol=1.0e-5)
        assert np.max(abs((normal * tan[:, :3]).sum(1))) < 1.0e-5
        assert np.all(a["COLOR_0"][:, 3] == 1)
        uv = a["TEXCOORD_0"] * 4
        assert np.all((uv % 1 > 0.06) & (uv % 1 < 0.94))
        cells = np.floor(uv) @ [1, 4]
        assert {7, 10, 11} <= set(cells) <= {1, 7, 10, 11}
        assert np.all(np.ptp(cells[ids], axis=1) == 0)
        visual = p[ids]
        face = np.cross(visual[:, 1] - visual[:, 0], visual[:, 2] - visual[:, 0])
        assert np.all(np.linalg.norm(face, axis=1) > 1.0e-10)
        assert np.all((normal[ids].mean(1) * face).sum(1) > 0)
    assert visual is not None
    physical = walkable(np.concatenate(floor))
    visible = walkable(visual)
    samples = [
        n["translation"]
        for n in doc["nodes"]
        if n.get("name") in ("entrance", "book_return", "plaza", "ramp_entry")
    ]
    for t in np.linspace(0, 1, 61):
        if path.stem.startswith("sigal"):
            samples.append((2.2 + t * 4.8, 0.45 * (1 - t), -7.1))
        if path.stem.startswith("childrens"):
            samples.append((23.2, 1.5 * (1 - t), -16 - 6 * t))
        if path.stem.startswith("greenville"):
            samples.append((-19 + 18.5 * t, 2 * t, -15.2))
    samples.extend(treads)
    for sample in samples:
        physical(*sample, 1.0e-5)
        visible(*sample, 0.02)
    print(path.stem, len(visual), "triangles,", len(samples), "support checks passed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, nargs="?", default=LANDMARKS)
    options = parser.parse_args()
    for name in GOLDEN:
        check(options.directory / (name + ".glb"))
