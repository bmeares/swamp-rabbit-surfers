#!/usr/bin/env python3
"""Author lightweight facade skins for matched downtown hero massings.

The City's massing GLBs stay as collision/roof geometry. These original,
vertex-coloured skins cover their blank walls at the near LOD; no reference
photograph or external image is packaged. Run from any directory with
`python3 assets-src/downtown/v3_hero_facades.py`. Add --historic to update
only the measured Court Square facades (shapely>=2.1, GEOS>=3.10, fontTools).
"""

import argparse
import json
import math
import sys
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
    ("east_court", "dt_p0154_m0374", "mercantile", "refs-downtown/B04, B05, 121–123 S Main (OSM 45207684)", [135.8, -375.1]),
    ("chamber_commerce", "dt_p0132_m0339", "chamber", "refs-heroes2/chamber_court_square/00, 135 S Main (OSM 45207665)", [132.282,-338.814]),
    ("courthouse_tower", "dt_p0053_m0368", "neoclassical", "refs-downtown/B03, 130 S Main (OSM 45207632)", [53.333,-368.193]),
    ("m_judson", "dt_p0072_m0361", "neoclassical", "refs-downtown/B01, B03 and B06, 130 S Main", [72.385,-361.156]),
    ("westin_poinsett", "dt_p0088_m0416", "hotel", "refs-downtown/B01", [78.4, -393.4]),
    ("main_st_block", "dt_p0088_m0416", "office", "refs-heroes2/westin_poinsett_seam/aerial_z20_osm.png", [80.6, -422.6]),
    ("poinsett_plaza", "dt_p0072_m0447", "plaza_tower", "https://www.brittpeters.com/britt-peters-projects/poinsett-plaza", [71.9, -447.2]),
    ("city_hall", "dt_p0056_m0320", "brown_brick", "refs-heroes2/city_hall/00, OSM 45207651", [54.7, -324.2]),
]

STYLES = {
    "sandstone": ("#B99F84", "#596E76", "#D9C2A4", 3.9, 3.2),
    "plaza_tower": ("#C6C2B3", "#355363", "#E3E0D4", 4.1, 4.5),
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
            if style in ("sandstone", "brown_brick") and floor % 2 == 0:
                y = min(height - 0.2, floor * floor_h)
                relief(0, length, y, y + 0.22, 0.25, 0.06, color(trim))
        if style == "plaza_tower":
            # Poinsett Plaza's pale postmodern piers, tall paired dark windows,
            # projected horizontal courses and raised central crown.
            for column in range(bays+1):
                t=column*spacing
                relief(max(0,t-.20),min(length,t+.20),.3,height,.42,.06,color(trim))
            for floor in range(1,floors):
                y=floor*floor_h
                relief(0,length,y,y+.22,.26,.06,color(trim))
            if length > 15:
                relief(length*.35,length*.65,height-.4,height+3.0,.28,.06,color(base))
                relief(length*.35,length*.65,height+2.7,height+3.0,.55,.06,color(trim))
        # Cornice gives the near silhouette a clean, authored top edge.
        relief(0, length, height - 0.45, height, 0.30, 0.05, color(trim))
    return mesh, round(poly.area, 1)


def osm_footprint(way_id, transform):
    way = next(e for e in json.loads(OSM_CACHE.read_text())["elements"]
               if e.get("type") == "way" and e.get("id") == way_id)
    return Polygon([(transform.transform(point["lon"], point["lat"])[0],
                     -transform.transform(point["lon"], point["lat"])[1])
                    for point in way["geometry"]]).buffer(0)


COURT_SQUARE = {"east_court", "westin_poinsett", "m_judson", "chamber_commerce", "main_st_block", "poinsett_plaza", "city_hall", "courthouse_tower"}


def main(historic_only=False, only=None):
    source = json.loads(CATALOG.read_text())
    by_slug = {b["slug"]: b for b in source["buildings"]}
    frame = json.loads(FRAME.read_text())
    transform = Transformer.from_crs("EPSG:4326", frame["projection"], always_xy=True)
    ways = {"westin_poinsett": 45207679, "main_st_block": 45091922,
            "poinsett_plaza": 45091921, "wells_fargo_place": 43592271}
    OUT.mkdir(parents=True, exist_ok=True)
    entries = []
    for ident, slug, style, reference, anchor in HEROES:
        if only and ident != only:
            continue
        if historic_only and ident not in COURT_SQUARE:
            continue
        b = by_slug[slug]
        distance = math.dist(anchor, [b["position"][0], b["position"][2]])
        footprints = [Polygon(r).buffer(0) for r in b["footprint"] if len(r) >= 4]
        if not any(poly.covers(Point(anchor)) for poly in footprints):
            raise ValueError(f"{ident}: verified address/landmark anchor falls outside {slug}")
        skin_footprint = None
        if ident in ways:
            # OSM has three separate ways with shared vertices. Westin and
            # the unnamed Main St block share the City's combined massing;
            # the Poinsett Plaza offices have their own City massing.
            merged = max((Polygon(r).buffer(0) for r in b["footprint"] if len(r) >= 4), key=lambda p: p.area)
            skin_footprint = merged.intersection(osm_footprint(ways[ident], transform))
            if skin_footprint.geom_type != "Polygon" or not skin_footprint.covers(Point(anchor)):
                raise ValueError(f"{ident}: OSM/City intersection misses verified anchor")
        # Catalog max-min includes the 3 m underground skirt and tiny rooftop
        # elements. Skin the actual outer roof, retaining source setbacks/core.
        body_roofs = {"east_court":12.47,"main_st_block":13.0, "westin_poinsett":45.86,
                      "wells_fargo_center":36.14, "chamber_commerce":40.11,
                      "city_hall":45.11, "courthouse_tower":30.32}
        height_override = body_roofs.get(ident)
        if ident in COURT_SQUARE:
            from historic import court_block
            ring = skin_footprint if skin_footprint is not None else max(footprints, key=lambda p:p.area)
            parts, area = court_block(Mesh, b, ident, ring)
        else:
            mesh, area = build_skin(b, style, skin_footprint, height_override)
            parts = [mesh.glb_mesh(ident)]
        count = sum(len(m["idx"])//3 for m in parts)
        path = OUT / f"{ident}.glb"
        tmp = path.with_suffix(".glb.tmp")
        size = glb.write(tmp, parts, material_name="v3_hero_original_vertex_colour")
        tmp.replace(path)
        entry = {"id": ident, "massing_slug": slug, "model": "res://assets/v3/heroes/" + path.name,
                 "style": style, "reference": reference, "anchor_xz": anchor,
                 "position": b["position"], "height_m": height_override if height_override is not None else b["height_m"],
                 "area_m2": area, "anchor_in_footprint": True,
                 "anchor_to_centroid_m": round(distance, 2),
                 "triangles": count, "bytes": size}
        if ident in COURT_SQUARE:
            entry["court_square"] = True
        if ident in ways:
            entry["osm_way_id"] = ways[ident]
            entry["split_status"] = "OSM building way clipped to City massing; shared way vertices"
        if ident == "westin_poinsett":
            entry["roof_sign_height_m"] = 55.89
            entry["height_status"] = "Measured from City mesh dt_p0088_m0416. Main wing 45.86 m, rear wing 39.83 m, low annex 18.42 m, elevator core 55.89 m."
        if ident == "east_court":
            entry["height_status"] = "City roof at the plaza 12.47 m, east return 6.65 m and rear wing 11.1 m."
        if ident == "main_st_block":
            entry["height_status"] = "City GLB source north half is about 13-18 m; skin uses 13 m to match flat low roof"
        if ident == "chamber_commerce":
            entry["height_status"] = "Former Chamber, now Liberty Building. City roof 40.11 m, top of mechanical equipment 43.05 m."
        if ident == "courthouse_tower":
            entry["height_status"] = "West half of 130 S Main. Tower eaves 30.32 m, plant 33.02 m."
        if ident == "poinsett_plaza":
            from poinsett_tower import EAVE, RIDGE, MAST
            entry.update(height_m=EAVE, ridge_height_m=RIDGE, mast_height_m=MAST,
                         height_status="104 S Main. Stepped limestone crown over City ridge at 60.07 m. Mast height estimated from photographs.")
        entries.append(entry)
        print(f"{ident}: {slug}, anchor inside footprint ({distance:.1f} m to model centroid), {count} tris, {size} bytes")
    if MANIFEST.exists():
        prev = json.loads(MANIFEST.read_text()).get("entries", [])
        if historic_only or only:
            # Keep independently authored models and their manifest order.
            replacements = {e["id"]:e for e in entries}
            entries = [replacements.pop(e["id"], e) for e in prev]
            entries.extend(replacements.values())
        else:
            ours = {e["id"] for e in entries}
            entries.extend(e for e in prev if e.get("builder") and e["id"] not in ours)
    tmp = MANIFEST.with_suffix(".json.tmp")
    tmp.write_text(json.dumps({"version": 1, "source": "authored geometry over City downtown massing",
                               "entries": entries}, indent=2, ensure_ascii=False) + "\n")
    tmp.replace(MANIFEST)
    print("manifest:", MANIFEST)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--historic", action="store_true", help="Only build the Court Square group")
    parser.add_argument("--only", choices=sorted(COURT_SQUARE), help="Rebuild one measured facade and its catalog row")
    args = parser.parse_args()
    main(args.historic, args.only)
