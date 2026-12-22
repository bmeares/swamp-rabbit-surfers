"""Verify both distances against the original v2 gameplay and material contracts.

Run python assets-src/check_sunday_crossings.py [landmarks directory].
Also regenerate each in memory to check for drift from the authored models.
"""

import argparse
import json
from hashlib import sha256
from pathlib import Path

import numpy as np
from build_sunday_crossings import LIMITS, TUNNEL, generate, raw
from validate_assets import accessor, read_glb, validate

BASE = {
    "springer_street_tunnel": "5673ae15b3b5d9f5ae9c267eaafadcddac1de0da3a97a8bd742bac23e9226da8",
    "springer_street_tunnel_lod1": "d9b72bc5feb24a652d1f85f3c33847653cfc2c5bbc0b09b1987563e838a8eca8",
    "srt_truss_bridge_30m": "5225d675d22fc7e796db57945295186f44e2000f76eec15b6bf2d40392f24339",
    "srt_truss_bridge_30m_lod1": "644bb348122b70ba9124ce27045413719db5b58e180e1e5673126e7db83d9f98",
    "srt_truss_bridge_60m": "3a5b192113ce6d2fd7a23eeb63964d6eabeb494e1a311b017bce9562321ce68f",
    "srt_truss_bridge_60m_lod1": "137b0e74aedb63e44b9ab7124b5c9226b697f42773e4d96c27fab03c0f5e8166",
}


def contract(doc, buf, name):
    # Match the float32 bounds themselves, not rounded metadata. Include all
    # non-replaced data down to the original index, normal and UV buffers.
    digest = sha256()

    def record(item):
        digest.update(json.dumps(item, sort_keys=True, separators=(",", ":")).encode())

    record(
        {
            k: doc[k]
            for k in doc.keys()
            - {"buffers", "bufferViews", "accessors", "meshes", "asset"}
        }
    )
    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        mesh = doc["meshes"][node["mesh"]]
        (p,) = mesh["primitives"]
        record([mesh["name"], p.get("material"), p.get("mode", 4)])
        points = np.array(accessor(doc, buf, p["attributes"]["POSITION"]), dtype="<f4")
        digest.update(points.min(0).tobytes() + points.max(0).tobytes())
        if node["name"] != name:
            record(mesh)
            for i in sorted([p["indices"], *p["attributes"].values()]):
                record(doc["accessors"][i])
                digest.update(raw(doc, buf, i))
    return digest.hexdigest()


def check(directory):
    for name, limits in LIMITS.items():
        for low, limit in enumerate(limits):
            stem = name + ("_lod1" if low else "")
            path = directory / (stem + ".glb")
            doc, buf = read_glb(path)
            assert contract(doc, buf, name) == BASE[stem], (
                stem,
                "gameplay, bounds, material or collider mismatch",
            )
            report = validate(path)
            assert report["triangles"] <= limit
            node = next(n for n in doc["nodes"] if n["name"] == name)
            (surface,) = doc["meshes"][node["mesh"]]["primitives"]
            attrs = {
                k: np.array(accessor(doc, buf, i))
                for k, i in surface["attributes"].items()
            }
            xyz = attrs["POSITION"]
            assert all(
                len(v) == len(xyz) and np.isfinite(v).all() for v in attrs.values()
            )
            assert np.all(attrs["COLOR_0"][:, 3] == 1)
            assert np.allclose(np.linalg.norm(attrs["NORMAL"], axis=1), 1)
            tris = np.array(accessor(doc, buf, surface["indices"])).reshape(-1, 3)
            a, b, c = xyz[tris].transpose(1, 0, 2)
            cross = np.cross(b - a, c - a)
            assert np.all(np.sum(cross * attrs["NORMAL"][tris[:, 0]], axis=1) > 1e-9), (
                stem
            )
            uv = attrs["TEXCOORD_0"]
            assert np.all((uv >= 0) & (uv <= 1))
            cells = np.floor(uv * 4).astype(int)
            assert (cells[tris] == cells[tris[:, 0:1]]).all()
            lamp = (cells == [2, 2]).all(1)
            if name == TUNNEL:
                assert np.all(xyz[lamp, 1] > 3.25)
                assert len(np.unique(np.round((xyz[lamp, 2] - 2) / 4))) == 10
                along, side, y, half = 2, 0, 0.16, 20
            else:
                assert not lamp.any()
                along, side, y, half = 0, 2, 0.2, int(name.split("_")[-1][:-1]) / 2
            # Include the 6 mm board bevels but exclude the subfloor and
            # fasteners. A doubled or skipped plank changes projected area.
            heights = xyz[tris, 1]
            deck = ((heights >= y - 0.0061) & (heights <= y + 0.0001)).all(1)
            area = cross[deck & (cross[:, 1] > 0), 1].sum() / 2
            width = 6 if name == TUNNEL else 4.2
            assert abs(area - 2 * half * width) < 0.0001, (stem, "floor coverage", area)
            # End contacts and rider corridor at both levels of detail.
            for sign in (-1, 1):
                edge = xyz[
                    np.isclose(xyz[:, along], sign * half) & np.isclose(xyz[:, 1], y)
                ]
                assert np.allclose(
                    [edge[:, side].min(), edge[:, side].max()], [-width / 2, width / 2]
                )
            lane = xyz[
                (np.abs(xyz[:, side]) < 1.8) & (np.abs(xyz[:, along]) < half - 0.25)
            ]
            assert not ((lane[:, 1] > y + 0.002) & (lane[:, 1] < y + 2.6)).any()
            assert generate(path, name, low) == path.read_bytes(), (
                stem,
                "rebuild differs",
            )
            print(
                stem,
                report["triangles"],
                "triangles, bounds, collision, markers, material and rebuild OK",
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
