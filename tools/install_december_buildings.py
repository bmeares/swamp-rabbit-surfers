#!/usr/bin/env python3
"""Puts the finished December downtown buildings into the game.

    tools/install_december_buildings.py            all of them
    tools/install_december_buildings.py --check    say what is missing or out of date, write nothing

Each building replaces one block of the City's downtown model. The near model gets the block's
invisible hull (riders and gliders meet the same walls and roofs as before) unless it brings its
own, and a hull for the planters, tables and benches on the pavement. Where arcades, porches or
courtyards make the hull wrong at street level, the walls come from what you see (SEEN, solid.py).
The game reads game/data/december_buildings.json: world_builder.gd `dt_whole`.

Built by assets-src/downtown/december/*.py into build/round-2026-12-21/models/.
"""
import argparse
import json
import math
import os
import struct
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
MODELS = ROOT / "build/round-2026-12-21/models"
CITY = ROOT / "game/assets/v2/downtown"
OUT = ROOT / "game/assets/v3/december"
LIST = ROOT / "game/data/december_buildings.json"
sys.path[:0] = [str(ROOT / "assets-src/downtown/december"), str(ROOT / "assets-src/downtown")]

# slug of the City's block: (model, whether the block's own hull stays)
BIG = {
    "dt_p0051_m0087": ("falls_tower", False),
    "dt_p0283_m1028": ("landmark_building", True),
    "dt_p0240_m0501": ("wells_fargo_center", True),
    "dt_p0214_m0525": ("wells_fargo_place", False),
    "dt_p0467_m0934": ("one_insignia", False),
    "dt_p0530_m0427": ("davenport", True),
    "dt_m0571_p0485": ("408_jackson", True),
    "dt_m0510_p0151": ("custom_house", True),
    "dt_m0488_p0145": ("custom_house_wing", True),
    "dt_p0167_m0649": ("one_greenville", True),
}

# At street level these are solid where you see a wall, not at the edge of the block: slug -> half the
# width of the narrowest way in, in metres (solid.py WIDE)
SEEN = {
    "dt_p0167_m0649": 1.,
    "dt_p0214_m0525": 1.,
    "dt_p0530_m0427": 1.,
    "dt_p0467_m0934": .5,
    "dt_p0283_m1028": .7,
    "dt_m0571_p0485": 1.,
    "dt_p0240_m0501": 1.,
    "dt_m0510_p0151": 1.,
    "dt_m0725_p0214": 1.,
}


def fronts():
    import frontage
    return [p.stem for p in sorted((MODELS / "frontage").glob("dt_*.json")) if p.stem not in frontage.NOT_SHOPS]


# --- GLB -----------------------------------------------------------------------------------------------

def read(path):
    b = Path(path).read_bytes()
    n = struct.unpack_from("<I", b, 12)[0]
    doc = json.loads(b[20:20 + n])
    m = struct.unpack_from("<I", b, 20 + n)[0]
    return doc, bytearray(b[28 + n:28 + n + m])


def write(path, doc, data):
    data = bytes(data) + b"\0" * (-len(data) % 4)
    doc["buffers"] = [{"byteLength": len(data)}]
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out = struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(data)) + struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(data), 0x004E4942) + data
    path = Path(path)
    if path.exists() and path.read_bytes() == out:
        return False
    tmp = path.with_suffix(".tmp")          # never through a hard link: write beside it, then swap
    tmp.write_bytes(out)
    os.replace(tmp, path)
    return True


def values(doc, data, i):
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    kind = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}[a["componentType"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    assert v.get("byteStride", 0) in (0, n * np.dtype(kind).itemsize)
    return np.frombuffer(bytes(data[at:at + a["count"] * n * np.dtype(kind).itemsize]), kind).reshape(-1, n)


def add_solid(doc, data, name, pos, idx):
    """An invisible body: Godot makes a collision shape from every node called ...-colonly."""
    def view(arr, target, kind, comp, minmax=False):
        data.extend(b"\0" * (-len(data) % 4))
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(data), "byteLength": arr.nbytes, "target": target})
        data.extend(arr.tobytes())
        a = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": comp, "count": len(arr), "type": kind}
        if minmax:
            a.update(min=arr.min(0).astype(float).tolist(), max=arr.max(0).astype(float).tolist())
        doc["accessors"].append(a)
        return len(doc["accessors"]) - 1
    prim = {"attributes": {"POSITION": view(np.asarray(pos, np.float32), 34962, "VEC3", 5126, True)},
            "indices": view(np.asarray(idx, np.uint32).reshape(-1), 34963, "SCALAR", 5125), "mode": 4}
    doc["meshes"].append({"name": name, "primitives": [prim]})
    doc["nodes"].append({"name": name, "mesh": len(doc["meshes"]) - 1})
    doc["scenes"][0]["nodes"].append(len(doc["nodes"]) - 1)


def city_hull(slug):
    doc, data = read(CITY / f"{slug}.glb")
    for node in doc["nodes"]:
        if node["name"].endswith("-colonly"):
            p = doc["meshes"][node["mesh"]]["primitives"][0]
            pos = values(doc, data, p["attributes"]["POSITION"]) + np.float32(node.get("translation", (0, 0, 0)))
            return pos, values(doc, data, p["indices"]).ravel()
    raise SystemExit(f"{slug}: the City block has no hull")


def boxes(solids):
    """Street furniture as one body: an open-bottomed box each."""
    pos, idx = [], []
    for s in solids:
        c, (w, h, d), t = s["at"], s["size"], math.radians(s["turn"])
        at = len(pos)
        for y in (-h / 2., h / 2.):
            for x, z in ((-w / 2., -d / 2.), (w / 2., -d / 2.), (w / 2., d / 2.), (-w / 2., d / 2.)):
                pos.append((c[0] + x * math.cos(t) + z * math.sin(t), c[1] + y, c[2] - x * math.sin(t) + z * math.cos(t)))
        for i in range(4):
            j = (i + 1) % 4
            idx += [at + i, at + 4 + i, at + 4 + j, at + i, at + 4 + j, at + j]
        idx += [at + 4, at + 7, at + 6, at + 4, at + 6, at + 5]
    return np.float32(pos), np.uint32(idx)


def triangles(doc, data, solid):
    """What you see of a model, or the bodies it brings along: triangles in its own frame."""
    out = []
    for i in doc["scenes"][0]["nodes"]:
        node = doc["nodes"][i]
        if "mesh" not in node or node["name"].endswith("colonly") != solid:
            continue
        assert not {"rotation", "scale", "matrix", "children"} & set(node), node["name"]
        for p in doc["meshes"][node["mesh"]]["primitives"]:
            pos = values(doc, data, p["attributes"]["POSITION"]) + np.float32(node.get("translation", (0, 0, 0)))
            if node["name"].endswith("-convcolonly"):       # Godot wraps these points
                from scipy.spatial import ConvexHull
                wrap = ConvexHull(pos)
                t = pos[wrap.simplices]
                inward = (np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]) * wrap.equations[:, :3]).sum(1) < 0
                t[inward] = t[inward][:, [0, 2, 1]]
                out.append(t)
                continue
            out.append(pos[values(doc, data, p["indices"]).ravel()].reshape(-1, 3, 3))
    return np.concatenate(out).astype(float)


def seen_walls(slug, doc, data, hull):
    import frontage_site
    import solid
    ground, at = frontage_site.Ground(slug), frontage_site.catalogue()[slug]["position"]
    pos, idx, _ = solid.walls(triangles(doc, data, False), hull, lambda x, z: ground(x + at[0], z + at[2]) - at[1], SEEN[slug])
    return pos, idx


# --- one building --------------------------------------------------------------------------------------

def colour_of(doc, data):
    """The wall colour seen from far away: area-weighted mean of the upright faces, sRGB as in the models."""
    p = doc["meshes"][doc["nodes"][0]["mesh"]]["primitives"][0]
    pos, col = values(doc, data, p["attributes"]["POSITION"]), values(doc, data, p["attributes"]["COLOR_0"])[:, :3]
    tri = values(doc, data, p["indices"]).reshape(-1, 3)
    n = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    area = np.linalg.norm(n, axis=1)
    up = np.abs(n[:, 1]) < .3 * area
    c = (col[tri[up]].mean(1) * area[up, None]).sum(0) / area[up].sum()
    return "#%02x%02x%02x" % tuple(int(round(255 * min(1., max(0., v)))) for v in c)


def install(slug, dry=False):
    if slug in BIG:
        name, hull = BIG[slug]
        near, far, info = MODELS / name / f"{name}.glb", MODELS / name / f"{name}_lod1.glb", {}
    else:
        name, hull = slug, True
        near, far = MODELS / "frontage" / f"{slug}.glb", MODELS / "frontage" / f"{slug}_lod1.glb"
        info = json.loads((MODELS / "frontage" / f"{slug}.json").read_text())
    doc, data = read(near)
    far_doc, far_data = read(far)
    colour = colour_of(far_doc, far_data)
    if slug in SEEN and not dry:
        if hull:
            pos, idx = city_hull(slug)
            body = pos[idx].reshape(-1, 3, 3).astype(float)
        else:
            body = triangles(doc, data, True)
        made = seen_walls(slug, doc, data, body)
        doc["scenes"][0]["nodes"] = [i for i in doc["scenes"][0]["nodes"] if not doc["nodes"][i]["name"].endswith("colonly")]
        add_solid(doc, data, name + "_seen-colonly", *made)
    elif not dry:
        if hull:
            add_solid(doc, data, name + "_hull-colonly", *city_hull(slug))
        if info.get("solids"):
            add_solid(doc, data, name + "_street-colonly", *boxes(info["solids"]))
    row = dict(id=name, near=f"res://assets/v3/december/{name}.glb", far=f"res://assets/v3/december/{name}_lod1.glb", colour=colour)
    if dry:
        return slug, row, (OUT / f"{name}.glb").exists() and (OUT / f"{name}_lod1.glb").exists()
    changed = write(OUT / f"{name}.glb", doc, data) | write(OUT / f"{name}_lod1.glb", far_doc, far_data)
    return slug, row, changed


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--check", action="store_true")
    a = ap.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    slugs = sorted([*BIG, *fronts()])
    if a.check:
        done = [install(s, True) for s in slugs]
    else:
        with ProcessPoolExecutor(10) as pool:       # the slow ones first
            jobs = {s: pool.submit(install, s) for s in sorted(slugs, key=lambda s: s not in SEEN)}
            done = [jobs[s].result() for s in slugs]
    text = json.dumps({"version": 1, "source": "tools/install_december_buildings.py", "buildings": {s: r for s, r, _ in done}}, indent=1) + "\n"
    if a.check:
        missing = [s for s, _, ok in done if not ok]
        stale = not LIST.exists() or LIST.read_text() != text
        print(f"{len(done)} buildings, {len(missing)} without an installed model{', the list is out of date' if stale else ''}", *missing)
        sys.exit(bool(missing or stale))
    LIST.write_text(text)
    keep = {Path(r[k]).name for _, r, _ in done for k in ("near", "far")}
    for p in OUT.glob("*.glb"):
        if p.name not in keep:
            print("not in the list any more:", p.relative_to(ROOT))
    print(f"{len(done)} buildings installed, {sum(c for _, _, c in done)} changed, {sum(p.stat().st_size for p in OUT.glob('*.glb')) / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
