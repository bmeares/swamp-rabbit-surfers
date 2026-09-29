#!/usr/bin/env python3
"""Author lightweight facade skins for matched downtown hero massings.

The City's massing GLBs stay as collision/roof geometry. These original,
vertex-coloured skins cover their blank walls at the near LOD; no reference
photograph or external image is packaged. Run from any directory with
`python3 assets-src/downtown/v3_hero_facades.py`.
"""

import json
import math
from pathlib import Path

import numpy as np
from shapely.geometry import Point, Polygon
from shapely.geometry.polygon import orient
from pyproj import Transformer

import glb


ROOT = Path(__file__).resolve().parents[2]
CATALOG = ROOT / "game/assets/v2/downtown/downtown_catalog.json"
OUT = ROOT / "game/assets/v3/heroes"
MANIFEST = ROOT / "game/data/v3_hero_facades.json"
OSM_CACHE = ROOT / "tools/osm/cache/overpass.json"
FRAME = ROOT / "data/geo/frame.json"

# Matches use a named local address or an already verified landmark anchor,
# together with the City's massing centroid. Keep the visual reference explicit.
# More heroes join this table only after the same location check.
HEROES = [
    ("falls_tower", "dt_p0051_m0087", "glass", "refs-falls/W05", [52.1, -86.5]),
    ("landmark_building", "dt_p0283_m1028", "marble_fins", "refs-downtown/B09", [286.3, -1030.3]),
    ("westin_poinsett", "dt_p0088_m0416", "hotel", "refs-downtown/B01", [78.4, -393.4]),
    ("main_st_block", "dt_p0088_m0416", "office", "refs-heroes2/westin_poinsett_seam/aerial_z20_osm.png", [80.6, -422.6]),
    ("ubs_mcbee", "dt_p0072_m0447", "office", "refs-heroes2/westin_poinsett_seam/aerial_z20_osm.png", [71.9, -447.2]),
    ("city_hall", "dt_p0056_m0320", "brown_brick", "refs-heroes/city_hall", [54.7, -324.2]),
    ("one_insignia", "dt_p0467_m0934", "glass", "refs-heroes/HEROES.md", [470.9, -931.0]),
]

STYLES = {
    "glass": ("#4A6573", "#8AAEBA", "#334C5A", 3.8, 2.9),
    "marble_fins": ("#C9C7BB", "#A9C1C9", "#ECE9DB", 3.7, 2.7),
    "sandstone": ("#B99F84", "#596E76", "#D9C2A4", 3.9, 3.2),
    "hotel": ("#613C38", "#3E4D53", "#D6C6A9", 3.8, 3.0),
    "office": ("#AFA99B", "#566F7A", "#D6CCB8", 3.2, 3.2),
    "brown_brick": ("#785443", "#52636A", "#AA8263", 4.0, 3.2),
}


def color(value):
    return [int(value[i:i + 2], 16) / 255.0 for i in (1, 3, 5)] + [1.0]


class Mesh:
    def __init__(self):
        self.pos = []
        self.nrm = []
        self.col = []
        self.uv = []
        self.uv2 = []
        self.idx = []

    def quad(self, a, b, c, d, normal, tint):
        start = len(self.pos)
        self.pos.extend((a, b, c, d))
        self.nrm.extend((normal,) * 4)
        self.col.extend((tint,) * 4)
        self.uv.extend(((0, 0), (1, 0), (1, 1), (0, 1)))
        self.uv2.extend(((0, 0),) * 4)
        # CCW footprint rings have their exterior to the right of each edge.
        self.idx.extend((start, start + 2, start + 1, start, start + 3, start + 2))

    def glb_mesh(self, name):
        return {"name": name, "pos": np.array(self.pos, np.float32),
                "nrm": np.array(self.nrm, np.float32), "col": np.array(self.col, np.float32),
                "uv": np.array(self.uv, np.float32), "uv2": np.array(self.uv2, np.float32),
                "idx": np.array(self.idx, np.uint32)}


def build_skin(building, style, footprint=None, height_override=None):
    base, glazing, trim, floor_h, bay = STYLES[style]
    mesh = Mesh()
    rings = building["footprint"]
    poly = footprint if footprint is not None else max((Polygon(r).buffer(0) for r in rings if len(r) >= 4), key=lambda p: p.area)
    poly = orient(poly.simplify(0.35, preserve_topology=True), sign=1.0)
    x0, _, z0 = building["position"]
    height = float(height_override if height_override is not None else building["height_m"])
    floors = max(1, int(height / floor_h))
    coords = list(poly.exterior.coords)
    for (ax, az), (bx, bz) in zip(coords, coords[1:]):
        dx, dz = bx - ax, bz - az
        length = math.hypot(dx, dz)
        if length < 1.5:
            continue
        ux, uz = dx / length, dz / length
        nx, nz = uz, -ux
        def point(t, y, offset=0.0):
            return (ax + ux * t - x0 + nx * offset, y, az + uz * t - z0 + nz * offset)
        normal = (nx, 0.0, nz)
        def relief(t0, t1, y0, y1, front, back, tint):
            """A shallow solid pier/band, so its edge casts a real street-level shadow."""
            mesh.quad(point(t0, y0, front), point(t1, y0, front),
                      point(t1, y1, front), point(t0, y1, front), normal, tint)
            mesh.quad(point(t0, y0, back), point(t0, y0, front),
                      point(t0, y1, front), point(t0, y1, back), (-ux, 0, -uz), tint)
            mesh.quad(point(t1, y0, front), point(t1, y0, back),
                      point(t1, y1, back), point(t1, y1, front), (ux, 0, uz), tint)
            mesh.quad(point(t0, y1, front), point(t1, y1, front),
                      point(t1, y1, back), point(t0, y1, back), (0, 1, 0), tint)
        mesh.quad(point(0, 0, 0.05), point(length, 0, 0.05),
                  point(length, height, 0.05), point(0, height, 0.05), normal, color(base))
        if style == "hotel":
            # Westin Poinsett's lower two to three storeys are cream stone;
            # its shaft is dark red-brown brick. The source massing merges it
            # with Poinsett Plaza, so this face belongs only to the south cut.
            mesh.quad(point(0, 0, 0.08), point(length, 0, 0.08),
                      point(length, min(height, 9.0), 0.08),
                      point(0, min(height, 9.0), 0.08), normal, color(trim))
        # Repeated bays add visible depth and rhythm without texture maps.
        bays = max(1, int(length / bay))
        spacing = length / bays
        for floor in range(1, floors):
            bottom = floor * floor_h + 0.55
            top = min(height - 0.5, bottom + floor_h * 0.62)
            if top <= bottom:
                continue
            for column in range(bays):
                center = (column + 0.5) * spacing
                width = min(spacing * 0.62, 2.15)
                lo, hi = center - width / 2, center + width / 2
                mesh.quad(point(lo, bottom, 0.12), point(hi, bottom, 0.12),
                          point(hi, top, 0.12), point(lo, top, 0.12), normal, color(glazing))
            if style in ("hotel", "sandstone", "brown_brick") and floor % 2 == 0:
                y = min(height - 0.2, floor * floor_h)
                relief(0, length, y, y + 0.22, 0.25, 0.06, color(trim))
        if style == "marble_fins":
            # The Landmark Building's marble piers read from a block away;
            # draw actual projecting solids rather than a bright line texture.
            for column in range(bays + 1):
                t = column * spacing
                relief(max(0.0, t - 0.13), min(length, t + 0.13),
                       0.4, height - 0.3, 0.42, 0.06, color(trim))
        elif style == "hotel":
            for column in range(bays + 1):
                t = column * spacing
                relief(max(0.0, t - 0.10), min(length, t + 0.10),
                       floor_h, height - 0.65, 0.28, 0.06, color(trim))
            relief(0, length, height - 1.0, height - 0.55, 0.4, 0.06, color(trim))
        elif style == "glass":
            for floor in range(1, floors):
                y = floor * floor_h
                relief(0, length, y, min(y + 0.12, height - 0.4), 0.2, 0.07, color(trim))
        # Cornice gives the near silhouette a clean, authored top edge.
        relief(0, length, height - 0.45, height, 0.30, 0.05, color(trim))
    return mesh, round(poly.area, 1)


def osm_footprint(way_id, transform):
    way = next(e for e in json.loads(OSM_CACHE.read_text())["elements"]
               if e.get("type") == "way" and e.get("id") == way_id)
    return Polygon([(transform.transform(point["lon"], point["lat"])[0],
                     -transform.transform(point["lon"], point["lat"])[1])
                    for point in way["geometry"]]).buffer(0)


def main():
    source = json.loads(CATALOG.read_text())
    by_slug = {b["slug"]: b for b in source["buildings"]}
    frame = json.loads(FRAME.read_text())
    transform = Transformer.from_crs("EPSG:4326", frame["projection"], always_xy=True)
    ways = {"westin_poinsett": 45207679, "main_st_block": 45091922,
            "ubs_mcbee": 45091921}
    OUT.mkdir(parents=True, exist_ok=True)
    entries = []
    for ident, slug, style, reference, anchor in HEROES:
        b = by_slug[slug]
        distance = math.dist(anchor, [b["position"][0], b["position"][2]])
        footprints = [Polygon(r).buffer(0) for r in b["footprint"] if len(r) >= 4]
        if not any(poly.covers(Point(anchor)) for poly in footprints):
            raise ValueError(f"{ident}: verified address/landmark anchor falls outside {slug}")
        skin_footprint = None
        if ident in ways:
            # OSM has three separate ways with shared vertices. Westin and
            # the unnamed Main St block share the City's combined massing;
            # UBS maps to its own separate City massing.
            merged = max((Polygon(r).buffer(0) for r in b["footprint"] if len(r) >= 4), key=lambda p: p.area)
            skin_footprint = merged.intersection(osm_footprint(ways[ident], transform))
            if skin_footprint.geom_type != "Polygon" or not skin_footprint.covers(Point(anchor)):
                raise ValueError(f"{ident}: OSM/City intersection misses verified anchor")
        height_override = 13.0 if ident == "main_st_block" else None
        mesh, area = build_skin(b, style, skin_footprint, height_override)
        path = OUT / f"{ident}.glb"
        size = glb.write(path, [mesh.glb_mesh(ident)], material_name="v3_hero_original_vertex_colour")
        entry = {"id": ident, "massing_slug": slug, "model": "res://assets/v3/heroes/" + path.name,
                 "style": style, "reference": reference, "anchor_xz": anchor,
                 "position": b["position"], "height_m": height_override if height_override is not None else b["height_m"],
                 "area_m2": area, "anchor_in_footprint": True,
                 "anchor_to_centroid_m": round(distance, 2),
                 "triangles": len(mesh.idx) // 3, "bytes": size}
        if ident in ways:
            entry["osm_way_id"] = ways[ident]
            entry["split_status"] = "OSM building way clipped to City massing; shared way vertices"
        if ident == "main_st_block":
            entry["height_status"] = "City GLB source north half is about 13-18 m; skin uses 13 m to match flat low roof"
        entries.append(entry)
        print(f"{ident}: {slug}, anchor inside footprint ({distance:.1f} m to model centroid), {len(mesh.idx)//3} tris, {size} bytes")
    MANIFEST.write_text(json.dumps({"version": 1, "source": "authored geometry over City downtown massing",
                                    "entries": entries}, indent=2) + "\n")
    print("manifest:", MANIFEST)


if __name__ == "__main__":
    main()
