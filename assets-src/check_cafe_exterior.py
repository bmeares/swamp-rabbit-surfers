"""Check the v2 cafe gameplay contract and the walk-up spaces from the GLB."""

import hashlib
import json
from pathlib import Path

import numpy as np
from validate_assets import accessor, read_glb, validate


def check():
    model = Path(__file__).resolve().parents[1] / "game/assets/v2/landmarks/swamp_rabbit_cafe.glb"
    doc, data = read_glb(model)
    report = validate(model)
    # Original glTF nodes (including furniture extras), collision views and
    # bytes, and external PBR wiring. No dependency on a separate old GLB.
    invariants = {k: doc[k] for k in ("nodes", "scenes", "images", "materials", "textures", "samplers")}
    invariants["meshes"] = doc["meshes"][:2]
    for k in ("accessors", "bufferViews"):
        invariants[k] = doc[k][:8]
    original = hashlib.sha256(json.dumps(invariants, sort_keys=True).encode() + data[:1332]).hexdigest()
    assert original == "01a4e622abe29e33febfc648bec53cc77f0cf4eb9e4de44d509b812178c62038", (
        "Changed cafe gameplay nodes, collision or PBR paths"
    )
    assert report["bounds_m"] == [[-12.5, 0, -12], [12.5, 7.729000091552734, 12.21500015258789]]
    assert len(doc["meshes"]) == 3 and len(doc["materials"]) == 1
    (surface,) = doc["meshes"][2]["primitives"]
    pts = np.array(accessor(doc, data, surface["attributes"]["POSITION"]))
    idx = np.array(accessor(doc, data, surface["indices"])).reshape(-1, 3)
    tri = pts[idx]
    a, b, c = tri.transpose(1, 0, 2)
    assert np.all(np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-12)
    normals = np.array(accessor(doc, data, surface["attributes"]["NORMAL"]))
    assert np.allclose(np.linalg.norm(normals, axis=1), 1)

    # Check knee to rider height along the delivery approach and pickup
    # lane, including triangles with no vertices inside the test volume.
    def clear(lo, hi):
        occupied = (tri.max(1) > lo).all(1) & (tri.min(1) < hi).all(1)
        assert not occupied.any(), (lo, hi, tri[occupied][0])

    clear((0.82, 0.13, -9.8), (1.82, 2.25, -2.26))
    clear((-3.92, 0.13, -10.45), (-2.58, 2.25, -3.23))
    clear((-4.19, 0.13, -9.79), (4.19, 2.25, -8.88))
    print(
        "Cafe exterior passed",
        report["triangles"],
        "triangles, original bounds, two colliders, all markers and furniture, service lanes clear.",
    )


if __name__ == "__main__":
    check()
