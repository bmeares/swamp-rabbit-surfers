#!/usr/bin/env python3
"""Summarize and draw the 8 m old/runtime versus corrected focus raster."""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.spatial import cKDTree
from shapely.geometry import MultiPolygon, Point, Polygon
from shapely.ops import nearest_points

ROOT = Path(__file__).resolve().parent.parent


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("prefix", type=Path)
    parser.add_argument("--cue-edge", nargs=2, type=float)
    parser.add_argument("--cue-camera", nargs=2, type=float)
    args = parser.parse_args()
    prefix = args.prefix
    meta = json.loads(prefix.with_suffix(".json").read_text())
    width, height = int(meta["width"]), int(meta["height"])
    cell = float(meta["cell_m"])
    x0, z0 = meta["origin"]
    raster = np.fromfile(prefix.with_suffix(".bin"), dtype=np.uint8).reshape(height, width)
    assert np.all(raster <= 3)
    palette = np.array([[25, 32, 39], [235, 143, 58], [58, 166, 222], [214, 220, 218]], dtype=np.uint8)
    # World Z increases southward, so raster row zero (minimum Z) is north.
    img = Image.fromarray(palette[raster])
    draw = ImageDraw.Draw(img)
    payload = json.loads((ROOT / "game" / "data" / "focus.json").read_text())
    geom = MultiPolygon([Polygon(p["outer"], p["holes"]) for p in payload["polygons"]])

    def pixel(x: float, z: float) -> tuple[int, int]:
        return round((x - x0) / cell), round((z - z0) / cell)

    for poly in payload["polygons"]:
        for ring in [poly["outer"], *poly["holes"]]:
            draw.line([pixel(x, z) for x, z in ring], fill=(92, 183, 143), width=1)

    # Enlarge flip samples for legibility at full-map scale. Cell-equivalent
    # areas and region counts below always use the untouched 8 m raster.
    for value, color in ((1, (255, 138, 37)), (2, (36, 170, 255))):
        zs, xs = np.nonzero(raster == value)
        for x, z in zip(xs, zs):
            draw.rectangle((x - 2, z - 2, x + 1, z + 1), fill=color)

    # Cameras and targets from tools/render_stills.gd; cue comes from
    # tools/render_v3_controls.gd's furman_lake - (2000, 2000) nearest() setup.
    views = {
        "ring32_west_city": [(-2958, -342), (-3125, -320)],
        "ring32_west_mcdowell": [(-2952, -680), (-3140, -658)],
        "ring32_north_tr": [(-5200, -15370), (-5230, -15480)],
        "ring32_south": [(-1028, 3814), (-1028, 3974)],
    }
    cue_far = Point(-5602.7, -11125.4)
    cue_edge = Point(*args.cue_edge) if args.cue_edge else nearest_points(cue_far, geom.boundary)[1]
    cue_points = [(cue_edge.x, cue_edge.y)]
    if args.cue_camera:
        cue_points.append(tuple(args.cue_camera))
    views["cue32_edge_and_camera"] = cue_points
    for name, points in views.items():
        for x, z in points:
            px, py = pixel(x, z)
            draw.ellipse((px - 5, py - 5, px + 5, py + 5), fill=(109, 246, 126), outline=(0, 0, 0), width=2)
        px, py = pixel(*points[0])
        draw.text((px + 8, py - 12), name, fill=(109, 246, 126))
    draw.rectangle((700, 18, 1332, 114), fill=(14, 20, 26), outline=(150, 160, 165), width=2)
    draw.text((712, 28), "Focus lookup changes (8 m sample grid)", fill=(255, 255, 255))
    draw.text((712, 51), "Orange: old runtime admitted outside authored focus", fill=(255, 138, 37))
    draw.text((712, 72), "Blue: old runtime hid inside authored focus", fill=(36, 170, 255))
    draw.text((712, 93), "Green: accepted view positions / focus outline", fill=(109, 246, 126))
    draw.line((width - 50, 90, width - 50, 28), fill=(255, 255, 255), width=4)
    draw.polygon([(width - 50, 18), (width - 60, 39), (width - 40, 39)], fill=(255, 255, 255))
    draw.text((width - 55, 98), "N", fill=(255, 255, 255))

    regions = []
    distances = {}
    for value, side in ((1, "old_only"), (2, "new_only")):
        mask = raster == value
        labels, count = ndimage.label(mask, structure=np.ones((3, 3), dtype=np.uint8))
        sizes = np.bincount(labels.ravel())[1:]
        boxes = ndimage.find_objects(labels)
        for rank in np.argsort(sizes)[::-1][:20]:
            sl = boxes[rank]
            if sl is None or sizes[rank] == 0:
                continue
            zr, xr = sl
            regions.append({"side": side, "cells": int(sizes[rank]), "area_km2": round(float(sizes[rank]) * cell * cell / 1e6, 5),
                            "bounds_xz_m": [x0 + xr.start * cell, z0 + zr.start * cell,
                                            x0 + xr.stop * cell, z0 + zr.stop * cell]})
        zs, xs = np.nonzero(mask)
        if len(xs):
            tree = cKDTree(np.column_stack((x0 + (xs + 0.5) * cell, z0 + (zs + 0.5) * cell)))
            distances[side] = {name: round(float(min(tree.query(p)[0] for p in points)), 1)
                               for name, points in views.items()}
        else:
            distances[side] = {name: None for name in views}
        distances[side]["region_count"] = int(count)
    regions.sort(key=lambda r: -r["cells"])

    def class_at(x: float, z: float) -> int:
        ix, iz = int((x - x0) // cell), int((z - z0) // cell)
        return int(raster[iz, ix]) if 0 <= ix < width and 0 <= iz < height else 0

    world = json.loads((ROOT / "game" / "data" / "world.json").read_text())
    inventory = {side: {} for side in ("old_only", "new_only")}
    for key in ("roads", "sidewalks", "trail"):
        counts = {1: 0, 2: 0}
        for line in world.get(key, []):
            pts = line.get("pts", []) if isinstance(line, dict) else line
            seen = set()
            for a, b in zip(pts, pts[1:]):
                dx, dz = b[0] - a[0], b[1] - a[1]
                steps = max(1, int((dx * dx + dz * dz) ** 0.5 / cell))
                for i in range(steps + 1):
                    t = i / steps
                    seen.add(class_at(a[0] + dx * t, a[1] + dz * t))
            for value in counts:
                counts[value] += value in seen
        for value, side in ((1, "old_only"), (2, "new_only")):
            inventory[side][key + "_lines_touching_flip"] = counts[value]
    for key in ("lamps", "signals"):
        counts = {1: 0, 2: 0}
        for x, z, *_ in world.get(key, []):
            value = class_at(x, z)
            if value in counts:
                counts[value] += 1
        for value, side in ((1, "old_only"), (2, "new_only")):
            inventory[side][key + "_points"] = counts[value]
    counts = {1: 0, 2: 0}
    for line in (ROOT / "game" / "data" / "buildings.json").open():
        pts = json.loads(line).get("pts", [])
        if pts:
            x = sum(p[0] for p in pts) / len(pts)
            z = sum(p[1] for p in pts) / len(pts)
            value = class_at(x, z)
            if value in counts:
                counts[value] += 1
    for value, side in ((1, "old_only"), (2, "new_only")):
        inventory[side]["building_centroids"] = counts[value]

    summary = {"schema": 1, "cell_m": cell, "old_only_km2": round(float((raster == 1).sum()) * cell * cell / 1e6, 5),
               "new_only_km2": round(float((raster == 2).sum()) * cell * cell / 1e6, 5),
               "old_only_meaning": "old runtime admitted content outside authored focus",
               "new_only_meaning": "old runtime hid content inside authored focus",
               "nearest_flip_m_by_accepted_view": distances,
               "exported_data_in_flip_regions": inventory,
               "cue32_edge_xz": [round(cue_edge.x, 3), round(cue_edge.y, 3)],
               "cue32_camera_xz": args.cue_camera,
               "largest_regions": regions[:30]}
    output_png = prefix.with_name(prefix.name + "-map.png")
    output_json = prefix.with_name(prefix.name + "-summary.json")
    img.save(output_png)
    output_json.write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps({"png": str(output_png), "summary": str(output_json), **{k: summary[k] for k in ("old_only_km2", "new_only_km2")}}))


if __name__ == "__main__":
    main()
