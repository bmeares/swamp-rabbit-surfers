"""Automated geometry, bounds, material, terrain-skirt, collision, and clearance verification
for the 5 Greenville textile-mill GLB pairs in `game/assets/v3/mills/`.

Run:
    python3 assets-src/mills/check_mills.py
"""

from __future__ import annotations

import json
import math
import struct
import sys
from pathlib import Path

import numpy as np
from shapely.geometry import LineString, MultiPoint, Point, Polygon

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
if str(ROOT / "assets-src") not in sys.path:
    sys.path.insert(0, str(ROOT / "assets-src"))

from mill_parts import Heightmap, MillFrame  # noqa: E402
from validate_assets import accessor, read_glb  # noqa: E402

MILLS_DIR = ROOT / "game/assets/v3/mills"
MAX_LOD0_TRIS = 55000
MAX_LOD1_TRIS = 5000


def _load_roads():
    world = json.loads((ROOT / "game/data/world.json").read_text())
    return [LineString(r["pts"]) for r in world.get("roads", []) if len(r.get("pts", [])) >= 2]


def _load_buildings_bin():
    raw = (ROOT / "game/data/buildings.bin").read_bytes()
    assert raw[:4] == b"SRB1"
    off = 4
    n, np_cnt, ns = struct.unpack_from("<III", raw, off)
    off += 12
    for _ in range(ns):
        l = struct.unpack_from("<H", raw, off)[0]
        off += 2 + l
    offs = np.frombuffer(raw, "<i4", n + 1, off)
    off += 4 * (n + 1)
    xy = np.frombuffer(raw, "<f8", 2 * np_cnt, off + 2 * n + 2 * n + n + 4 * n + 4 * n + 4 * n).reshape(np_cnt, 2)
    return n, offs, xy


def verify_glb(path: Path, is_lod1: bool, max_tris: int):
    assert path.is_file(), f"Missing GLB: {path}"
    doc, data = read_glb(path)
    assert len(doc["materials"]) == 1, f"{path.name}: expected 1 material"
    assert doc["materials"][0]["name"] == "court_square", f"{path.name}: material must be 'court_square'"
    assert not doc.get("images"), f"{path.name}: should have zero embedded/external images"

    vis_tris = 0
    col_tris = 0
    vis_lo = np.array([np.inf, np.inf, np.inf])
    vis_hi = np.array([-np.inf, -np.inf, -np.inf])
    col_boxes = []

    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        mesh = doc["meshes"][node["mesh"]]
        name = node["name"]
        (prim,) = mesh["primitives"]
        pos = np.array(accessor(doc, data, prim["attributes"]["POSITION"]), dtype=np.float64)
        ids = np.array(accessor(doc, data, prim["indices"]), dtype=np.int64).reshape(-1, 3)
        assert np.isfinite(pos).all(), f"{path.name}/{name}: non-finite positions"
        assert 0 <= ids.min() and ids.max() < len(pos), f"{path.name}/{name}: index out of range"

        if name.endswith("-colonly"):
            assert not is_lod1, f"{path.name}: LOD1 must not include -colonly nodes"
            col_tris += len(ids)
            col_boxes.append((name, pos.copy()))
        else:
            assert prim["material"] == 0, f"{path.name}/{name}: wrong material index"
            req_attrs = {"POSITION", "NORMAL", "COLOR_0", "TEXCOORD_0", "TEXCOORD_1"}
            assert req_attrs <= set(prim["attributes"]), f"{path.name}/{name}: missing attrs"
            nrm = np.array(accessor(doc, data, prim["attributes"]["NORMAL"]), dtype=np.float64)
            assert np.isfinite(nrm).all(), f"{path.name}/{name}: non-finite normals"
            uv2 = np.array(accessor(doc, data, prim["attributes"]["TEXCOORD_1"]), dtype=np.float64)
            assert np.isfinite(uv2).all(), f"{path.name}/{name}: non-finite UV2"
            tris = pos[ids]
            a, b, c = tris[:, 0], tris[:, 1], tris[:, 2]
            cross = np.cross(b - a, c - a)
            areas = np.linalg.norm(cross, axis=1)
            assert (areas > 1e-9).all(), f"{path.name}/{name}: degenerate triangle(s)"
            dots = (cross * nrm[ids[:, 0]]).sum(axis=1)
            assert (dots > 0).all(), f"{path.name}/{name}: inverted winding on {(dots <= 0).sum()} tris"
            vis_tris += len(ids)
            vis_lo = np.minimum(vis_lo, pos.min(0))
            vis_hi = np.maximum(vis_hi, pos.max(0))

    assert 100 <= vis_tris <= max_tris, f"{path.name}: visual tris {vis_tris} out of [100, {max_tris}]"
    if not is_lod1:
        assert col_tris >= 12, f"{path.name}: missing -colonly collision hulls"
    return dict(vis_tris=vis_tris, col_tris=col_tris, lo=vis_lo, hi=vis_hi, col_boxes=col_boxes)


def main():
    man_text = (MILLS_DIR / "mills_manifest.json").read_text()
    assert "/home/" not in man_text and "/mnt/" not in man_text, "Absolute path leaked into mills_manifest.json"
    manifest = json.loads(man_text)
    lms = {lm["id"]: lm for lm in json.loads((ROOT / "game/data/landmarks.json").read_text())}
    hm = Heightmap()
    roads = _load_roads()
    n_blds, b_offs, b_xy = _load_buildings_bin()

    assert len(manifest["mills"]) == 5, "Expected 5 authored mills in manifest"
    report = []

    for entry in manifest["mills"]:
        mid = entry["id"]
        lm = lms[mid]
        assert abs(entry["origin_world"][0] - lm["x"]) < 1e-4, f"{mid}: origin X mismatch"
        assert abs(entry["origin_world"][2] - lm["z"]) < 1e-4, f"{mid}: origin Z mismatch"
        assert abs(entry["heading_deg"] - lm["heading_deg"]) < 1e-4, f"{mid}: heading mismatch"

        near_res = verify_glb(MILLS_DIR / f"{mid}.glb", is_lod1=False, max_tris=MAX_LOD0_TRIS)
        far_res = verify_glb(MILLS_DIR / f"{mid}_lod1.glb", is_lod1=True, max_tris=MAX_LOD1_TRIS)

        # Check LOD0 vs LOD1 bounds stay closely aligned (within 1.5m on every axis)
        diff_lo = np.abs(near_res["lo"] - far_res["lo"]).max()
        diff_hi = np.abs(near_res["hi"] - far_res["hi"]).max()
        assert diff_lo < 1.5 and diff_hi < 1.5, f"{mid}: LOD0/LOD1 bounds drift ({diff_lo:.2f}, {diff_hi:.2f})"

        # Verify every collider box stays clear of every road centerline and extends below local terrain
        th = -math.radians(lm["heading_deg"])
        ct, st = math.cos(th), math.sin(th)
        lm_y = hm.height(lm["x"], lm["z"])

        def glb_to_world(lx, lz):
            return (lm["x"] + lx * ct + lz * st, lm["z"] - lx * st + lz * ct)

        min_road_clear = 999.0
        min_skirt_margin = 999.0
        for cname, cpos in near_res["col_boxes"]:
            pts_w = [glb_to_world(float(p[0]), float(p[2])) for p in cpos]
            poly_w = MultiPoint(pts_w).convex_hull
            bx0, bz0, bx1, bz1 = poly_w.bounds
            for r in roads:
                rb = r.bounds
                if rb[2] < bx0 - 30 or rb[0] > bx1 + 30 or rb[3] < bz0 - 30 or rb[1] > bz1 + 30:
                    continue
                min_road_clear = min(min_road_clear, poly_w.distance(r))
            c_bot_y = float(cpos[:, 1].min())
            for wx, wz in list(poly_w.exterior.coords):
                rel_g = hm.height(wx, wz) - lm_y
                margin = rel_g - c_bot_y  # positive = foundation buried below ground
                min_skirt_margin = min(min_skirt_margin, margin)

        assert min_skirt_margin > 0.25, f"{mid}: foundation skirt too shallow ({min_skirt_margin:.2f}m)"
        assert min_road_clear > 1.5, f"{mid}: collider too close to road centerline ({min_road_clear:.2f}m)"

        # Verify suppress_centroids match actual buildings.bin polygons
        for sc in entry["suppress_centroids"]:
            matched = False
            for i in range(n_blds):
                pts = b_xy[int(b_offs[i]) : int(b_offs[i + 1])]
                cx, cz = float(pts[:, 0].mean()), float(pts[:, 1].mean())
                if math.hypot(cx - sc[0], cz - sc[1]) < 1.0:
                    matched = True
                    break
            assert matched, f"{mid}: suppress centroid {sc} not found in buildings.bin"

        # Verify exact world-space keep_rings match the model colliders and stay clear of roads
        keep_rings = entry.get("keep_rings", [])
        assert len(keep_rings) == len(near_res["col_boxes"]), f"{mid}: keep_rings count mismatch"
        ring_area_total = 0.0
        min_ring_road_clear = 999.0
        for (cname, cpos), ring_pts in zip(near_res["col_boxes"], keep_rings):
            assert len(ring_pts) >= 4, f"{mid}/{cname}: invalid keep_ring"
            rpoly = Polygon(ring_pts)
            assert rpoly.is_valid and rpoly.area > 1.0, f"{mid}/{cname}: invalid keep_ring polygon"
            cpoly = MultiPoint([glb_to_world(float(p[0]), float(p[2])) for p in cpos]).convex_hull
            # Ring must contain the collider footprint cleanly without excess inflation
            overlap = rpoly.intersection(cpoly).area / max(cpoly.area, 1e-6)
            assert overlap > 0.99, f"{mid}/{cname}: keep_ring does not cover collider ({overlap:.3f})"
            assert rpoly.area < cpoly.area * 2.2, f"{mid}/{cname}: keep_ring over-inflated ({rpoly.area:.1f} vs {cpoly.area:.1f})"
            ring_area_total += rpoly.area
            bx0, bz0, bx1, bz1 = rpoly.bounds
            for r in roads:
                rb = r.bounds
                if rb[2] < bx0 - 30 or rb[0] > bx1 + 30 or rb[3] < bz0 - 30 or rb[1] > bz1 + 30:
                    continue
                min_ring_road_clear = min(min_ring_road_clear, rpoly.distance(r))
        assert min_ring_road_clear > 2.0, f"{mid}: keep_ring encroaches on road ({min_ring_road_clear:.2f}m)"

        row = dict(
            id=mid,
            lod0_tris=near_res["vis_tris"],
            lod1_tris=far_res["vis_tris"],
            col_tris=near_res["col_tris"],
            col_count=len(near_res["col_boxes"]),
            keep_rings=len(keep_rings),
            keep_area_m2=round(ring_area_total, 1),
            keep_road_clearance_min_m=round(min_ring_road_clear, 2),
            skirt_burial_min_m=round(min_skirt_margin, 2),
            road_clearance_min_m=round(min_road_clear, 2),
            height_max_m=round(float(near_res["hi"][1]), 2),
            lod_bounds_drift_m=round(float(max(diff_lo, diff_hi)), 3),
        )
        report.append(row)
        print(
            f"[PASS] {mid:24s} LOD0={row['lod0_tris']:5d} LOD1={row['lod1_tris']:4d} "
            f"col={row['col_count']:2d}({row['col_tris']:3d}t) "
            f"keep={row['keep_rings']:2d}({row['keep_area_m2']:7.1f}m2, road>={row['keep_road_clearance_min_m']:.2f}m) "
            f"skirt>={row['skirt_burial_min_m']:.2f}m H={row['height_max_m']:.1f}m drift={row['lod_bounds_drift_m']:.3f}m"
        )

    out_path = ROOT / "build/mills/verify_report.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(report, indent=2) + "\n")
    print(f"\nALL 5 MILLS PASSED VERIFICATION -> {out_path}")


if __name__ == "__main__":
    main()
