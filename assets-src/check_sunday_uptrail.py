"""Check the original v2 gameplay and appearance contracts for both distances.

Run python assets-src/check_sunday_uptrail.py [landmarks directory].
The fingerprints cover the original nodes, scene, single material graph,
mesh names, measured position bounds (millimetres) and binary collision attribute/index data.
They intentionally exclude generated visual geometry and buffer offsets.
"""

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np

from build_sunday_uptrail import LIMITS, NAMES, data, read

BASE = {
    "furman_bell_tower": "debeac6ac2b479a463cd2824cb38555077e0ba81829e142571ce2e305bb5d1ac",
    "furman_bell_tower_lod1": "6dce2f72738778a906ee823b67e5f41441ea3a3c911f2993817bcd0085972d80",
    "hampton_station": "5103f1726cea89582c3fcf6038919c0b5bfc49a5f2ab6fe14cd2e3db51bc66a1",
    "hampton_station_lod1": "e5b99bd30f355916705a974b97564f9b0c919a978b4114b7aced768832da9282",
    "travelers_rest_depot": "013d548555a259aa7dec3190edd7b52af0da91c27c8b6e8569ee7cfed56b7b3f",
    "travelers_rest_depot_lod1": "0597d527e81f1002b87dcba7e8223ac40d83bb2929d11d6b7b5a57e20e1cb87b",
}


def contract(doc, b):
    h = hashlib.sha256()

    def digest(obj):
        h.update(json.dumps(obj, sort_keys=True, separators=(",", ":")).encode())

    digest(
        {k: doc.get(k) for k in ("scene", "scenes", "nodes", "materials", "textures", "samplers", "images")}
    )
    for n in doc["nodes"]:
        if "mesh" not in n:
            continue
        mesh = doc["meshes"][n["mesh"]]
        (p,) = mesh["primitives"]
        pos = data(doc, b, p["attributes"]["POSITION"])
        digest([mesh["name"], p.get("material"), p.get("mode", 4)])
        for v in (pos.min(0), pos.max(0)):
            digest(np.rint(v * 1000).astype(int).tolist())
        if n["name"].endswith("-colonly"):
            for key, i in sorted(dict(indices=p["indices"], **p["attributes"]).items()):
                a = data(doc, b, i)
                digest([key, a.dtype.str, a.shape])
                h.update(a.tobytes())
    return h.hexdigest()


def check(directory):
    for name in NAMES:
        counts = []
        for low in [False, True]:
            stem = name + ("_lod1" if low else "")
            doc, b = read(directory / (stem + ".glb"))
            actual = contract(doc, b)
            assert actual == BASE[stem], (stem, actual, "collision, bounds, hierarchy or material changed")
            assert len(doc["materials"]) == 1
            for im in doc["images"]:
                assert (directory / im["uri"]).is_file()
            total = 0
            for node in doc["nodes"]:
                if "mesh" not in node or node["name"].endswith("-colonly"):
                    continue
                mesh = doc["meshes"][node["mesh"]]
                (p,) = mesh["primitives"]
                attrs = {k: data(doc, b, i) for k, i in p["attributes"].items()}
                xyz = attrs["POSITION"]
                for k, a in attrs.items():
                    assert len(a) == len(xyz) and np.isfinite(a).all(), (stem, k)
                assert np.allclose(np.linalg.norm(attrs["NORMAL"], axis=1), 1, atol=0.002), node["name"]
                assert attrs["COLOR_0"][:, 3].min() == 255
                assert attrs["TEXCOORD_0"].min() >= 0 and attrs["TEXCOORD_0"].max() <= 1
                idx = data(doc, b, p["indices"]).reshape(-1, 3)
                a, c, d = xyz[idx].transpose(1, 0, 2)
                assert np.linalg.norm(np.cross(c - a, d - a), axis=1).min() > 1e-10
                total += len(idx)
            assert total <= LIMITS[name][low]
            counts.append(total)
            print(stem, total, "triangles, gameplay contract OK")
        assert counts[1] < counts[0] * 0.35


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "directory",
        type=Path,
        nargs="?",
        default=Path(__file__).resolve().parents[1] / "game/assets/v2/landmarks",
    )
    check(parser.parse_args().directory)
