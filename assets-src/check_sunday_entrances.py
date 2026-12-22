"""Check Sunday Rides entrances against the original exports and Greenville data.

python -B assets-src/check_sunday_entrances.py [path/to/assets/v2/props]
Then run tools/check_park_signs.gd against an imported game.
"""

import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops

from build_sunday_entrances import (
    BREAKS,
    COUNTY,
    LIMITS,
    NEIGHBORHOODS,
    PARKS,
    PRINTS,
    PROPS,
    VIGNETTES,
    atlas,
    build,
)
from check_sunday_wayfinding import contract
from validate_assets import accessor, read_glb

# The shared wayfinding digest includes all node transforms and markers, PBR
# bindings, bounds, and the exact collider and selectable mesh buffers.
ORIGINAL = {
    "park_sign": "e50bedac64ed111025de003c7c9fec8455afc9a10e794a15ef1c256c9406733c",
    "park_sign_county": "3345e6824e79128731bdfd26dd6c521e2461314383292deee1ea78ebbaa98b18",
    "neighborhood_sign": "e2394ea056b29b1831c9559e1598ce8cc8fb85e1fae0d87bb0eb39414934ad3c",
}


def model(directory, name):
    path = directory / (name + ".glb")
    d, b = read_glb(path)
    assert contract(d, b, name) == ORIGINAL[name], (name, "contract changed")
    for image in d["images"]:
        assert (directory / image["uri"]).is_file(), image
    shell, _, sign = d["meshes"]
    (pr,) = shell["primitives"]
    attrs = {k: np.array(accessor(d, b, v)) for k, v in pr["attributes"].items()}
    p, n, uv, t, c = (attrs[k] for k in ("POSITION", "NORMAL", "TEXCOORD_0", "TANGENT", "COLOR_0"))
    for a in attrs.values():
        assert len(a) == len(p) and np.isfinite(a).all()
    bounds = d["accessors"][pr["attributes"]["POSITION"]]
    assert np.array_equal([p.min(0), p.max(0)], [bounds["min"], bounds["max"]])
    assert np.allclose(np.linalg.norm(n, axis=1), 1)
    assert np.allclose(np.linalg.norm(t[:, :3], axis=1), 1) and np.all(abs(t[:, 3]) == 1)
    assert np.max(abs((n * t[:, :3]).sum(1))) < 1e-5
    assert np.all(c[:, 3] == 1) and np.ptp(c[:, :3]) > 0.5
    expected = {(3, 1), (1, 0)} if name == "neighborhood_sign" else {(3, 1)}
    assert set(map(tuple, (uv * 4).astype(int))) == expected
    idx = np.array(accessor(d, b, pr["indices"])).reshape(-1, 3)
    assert 0 < len(idx) <= LIMITS[name] and idx.min() == 0 and idx.max() < len(p)
    tris = p[idx]
    a, v, w = tris.transpose(1, 0, 2)
    assert ((np.cross(v - a, w - a) * n[idx].mean(1)).sum(1) > 1e-10).all()
    a, v, w = uv[idx].transpose(1, 0, 2)
    assert np.abs(np.linalg.det(np.stack([v - a, w - a], 1))).min() > 1e-12

    # No lip, nail or post may intrude into the street-facing rectangle.
    (quad,) = sign["primitives"]
    pos, tex = (np.array(accessor(d, b, quad["attributes"][a])) for a in ("POSITION", "TEXCOORD_0"))
    low, high = pos.min(0), pos.max(0)
    near = tris[tris.min(1)[:, 2] <= low[2]]
    assert np.all(((near.max(1)[:, :2] < low[:2]) | (near.min(1)[:, :2] > high[:2])).any(1)), name
    # Check the same center independently of the embedded default cell.
    binding = d["extras"]["neighborhood_selectable"]["sign"]
    catalog = json.loads((directory / binding["catalog"]).read_text())
    step = np.array(catalog["cell_uv_size"])
    origin = np.floor(tex.mean(0) / step) * step
    assert np.array_equal(origin, catalog["cells"][binding["default_cell"]]["uv_offset"])
    assert np.array_equal(tex.min(0) - origin, [2 / 4096] * 2)
    assert np.array_equal(origin + step - tex.max(0), [2 / 4096] * 2)
    for cell in catalog["cells"]:
        moved = tex - origin + cell["uv_offset"]
        assert np.all(moved > cell["uv_offset"]) and np.all(moved < cell["uv_offset"] + step)
    assert path.read_bytes() == build(path), (name, "differs from rebuild")
    print(
        name,
        len(idx) + 2,
        "visible triangles, 2 surfaces, unchanged name plate, bounds, markers, materials and collision",
    )


def names(directory, stem):
    root = PROPS.parents[3]
    catalog = PARKS if stem == COUNTY else stem
    spec = json.loads((directory / (catalog + ".json")).read_text())
    source = json.loads((root / spec["source"]).read_text())
    active = json.loads((root / "game/data/places.json").read_text())
    cells = spec["cells"]
    neighborhood = stem == NEIGHBORHOODS
    if neighborhood:
        keys = {
            k: v["display_name"] for k, v in source.items() if k not in spec["excluded_profiles"]
        }
        assert {c["profile_key"]: c["label"] for c in cells} == keys
        assert {n["key"] for n in active["neighborhoods"]} <= keys.keys()
        assert all(spec["profile_key_to_cell"][c["profile_key"]] == c["id"] for c in cells)
        assert set().union(*VIGNETTES.values()) <= keys.keys()
    else:
        parks = [f["properties"] for f in source["features"]]
        assert [(p["name"], p["owner"]) for p in parks] == [(c["label"], c["owner"]) for c in cells]
        assert {p["name"] for p in active["parks"]} <= spec["name_to_cell"].keys()
        assert all(spec["name_to_cell"][c["label"]] == c["id"] for c in cells)
        assert set(BREAKS) <= spec["name_to_cell"].keys()
    assert len(cells) == (49 if neighborhood else 85)
    cols = 4 if neighborhood else 8
    assert spec["grid"] == [cols, 16]
    with Image.open(directory / (stem + ".png")) as im:
        assert im.size == (4096, 4096) and im.mode == "RGB"
        assert ImageChops.difference(im, atlas(directory, stem)).getbbox() is None, (
            stem,
            "print differs from source",
        )
        # Godot caps all three textures at 1024. Check for missing or clipped
        # names inside the text area independent of the gold lines and scenes.
        proof = im.resize((1024, 1024), Image.Resampling.BOX)
        for i, cell in enumerate(cells):
            assert i == cell["id"] and cell["uv_offset"] == [i % cols / cols, i // cols / 16]
            assert cell["uv_scale"] == [1 / cols, 1 / 16]
            x, y = i % cols * (1024 // cols), i // cols * 64
            tile = np.asarray(proof.crop((x, y, x + 1024 // cols, y + 64)))
            title = tile[8:56, 56:] if neighborhood else tile[12:49]
            ink = np.all(title > [190, 180, 155], axis=2)
            assert ink.sum() > (800 if neighborhood else 350), cell["label"]
            assert not ink[:, :1].any() and not ink[:, -3:].any(), cell["label"]
    print(
        stem, len(cells), "labels, exact source names, cell layout, lettering and regeneration OK"
    )


def check(directory):
    for name in ORIGINAL:
        model(directory, name)
    for stem in PRINTS:
        names(directory, stem)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path, default=PROPS)
    check(parser.parse_args().directory)
