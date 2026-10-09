#!/usr/bin/env python3
"""Author lightweight facade skins for matched downtown hero massings.

The City's massing GLBs stay as collision/roof geometry. These original,
vertex-coloured skins cover their blank walls at the near LOD; no reference
photograph or external image is packaged. Run from any directory with
`python3 assets-src/downtown/v3_hero_facades.py`.
"""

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
    ("chamber_commerce", "dt_p0053_m0368", "chamber", "https://npgallery.nps.gov/GetAsset/0c3c9f56-4371-40b5-b0e0-3008382b78c6/", [53.333,-368.193]),
    ("m_judson", "dt_p0072_m0361", "neoclassical", "https://mjudsonbooks.com/about-us/", [72.385,-361.156]),
    ("falls_tower", "dt_p0051_m0087", "curtain", "refs-falls/W05", [52.1, -86.5]),
    ("landmark_building", "dt_p0283_m1028", "marble_fins", "refs-downtown/B09", [286.3, -1030.3]),
    ("westin_poinsett", "dt_p0088_m0416", "hotel", "refs-downtown/B01", [78.4, -393.4]),
    ("main_st_block", "dt_p0088_m0416", "office", "refs-heroes2/westin_poinsett_seam/aerial_z20_osm.png", [80.6, -422.6]),
    ("poinsett_plaza", "dt_p0072_m0447", "plaza_tower", "https://www.brittpeters.com/britt-peters-projects/poinsett-plaza", [71.9, -447.2]),
    ("wells_fargo_center", "dt_p0240_m0501", "wells_grid", "https://frinv.com/investments/wells-fargo-center", [232.883, -504.073]),
    ("wells_fargo_place", "dt_p0214_m0525", "brown_brick", "OSM 43592271, Wells Fargo Place, street courtyard", [232.59, -543.91]),
    ("city_hall", "dt_p0056_m0320", "brown_brick", "refs-heroes/city_hall", [54.7, -324.2]),
    ("one_insignia", "dt_p0467_m0934", "glass", "refs-heroes/HEROES.md", [470.9, -931.0]),
]

STYLES = {
    "chamber": ("#704336", "#58717A", "#E8E4D6", 3.3, 3.3),
    "neoclassical": ("#E6E4DA", "#455259", "#F4F0E5", 4.2, 3.0),
    "glass": ("#4A6573", "#8AAEBA", "#334C5A", 3.8, 2.9),
    "marble_fins": ("#C9C7BB", "#A9C1C9", "#ECE9DB", 3.7, 2.7),
    "curtain": ("#5B7F8C", "#8AAEBA", "#EDEDE8", 3.9, 3.0),  # world/hero_glass.gdshader draws the facade (COLOR.r = section, UV = metres)
    "sandstone": ("#B99F84", "#596E76", "#D9C2A4", 3.9, 3.2),
    "hotel": ("#713E35", "#4B6772", "#EEE8DC", 3.3, 3.0),
    "wells_grid": ("#DCD7C7", "#314857", "#EEEADB", 4.2, 1.85),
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
        if style == "curtain":
            curtain_wall(mesh, (ax - x0, az - z0), (ux, uz), (nx, nz), length, height, coords.index((ax, az)))
            continue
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
                if style in ("hotel", "chamber", "neoclassical"):
                    # Separate sills, jambs and lintels cast shadows. Dark panes have
                    # crossed sash bars, rather than a blank coloured rectangle.
                    relief(lo - .10, hi + .10, bottom - .13, bottom, .27, .08, color(trim))
                    relief(lo - .10, lo, bottom, top + .10, .21, .08, color(trim))
                    relief(hi, hi + .10, bottom, top + .10, .21, .08, color(trim))
                    relief(lo, hi, top, top + .10, .23, .08, color(trim))
                    relief(center - .025, center + .025, bottom, top, .17, .13, color(trim))
                    relief(lo, hi, (bottom + top)*.5, (bottom + top)*.5+.04, .17, .13, color(trim))
            if style in ("hotel", "sandstone", "brown_brick") and floor % 2 == 0:
                y = min(height - 0.2, floor * floor_h)
                relief(0, length, y, y + 0.22, 0.25, 0.06, color(trim))
        if style in ("marble_fins", "neoclassical"):
            # The Landmark Building's marble piers read from a block away;
            # draw actual projecting solids rather than a bright line texture.
            for column in range(bays + 1):
                t = column * spacing
                relief(max(0.0, t - 0.13), min(length, t + 0.13),
                       0.4, height - 0.3, 0.42, 0.06, color(trim))
        elif style == "hotel":
            # Brick fields between independently trimmed windows; the hotel
            # does not have modern continuous white curtain-wall piers.
            for t in [0.0,length]:
                relief(max(0.0,t-.22),min(length,t+.22),9.0,height-.7,.30,.06,color(trim))
            for y,h,off in [(height-1.0,.25,.40),(height-.75,.35,.65),(height-.40,.30,.78)]:
                relief(0,length,y,y+h,off,.06,color(trim))
            for column in range(bays):
                center=(column+.5)*spacing
                radius=min(.9,spacing*.29)
                cy=4.3
                mesh.quad(point(center-radius,.55,.15),point(center+radius,.55,.15),
                          point(center+radius,cy,.15),point(center-radius,cy,.15),normal,color(glazing))
                for side in [-1,1]:
                    t=center+side*radius
                    relief(t-.10,t+.10,.45,cy,.34,.06,color(trim))
                for i in range(12):
                    a,b=math.pi*i/12,math.pi*(i+1)/12
                    mesh.quad(point(center+radius*math.cos(a),cy+radius*math.sin(a),.18),
                              point(center+radius*math.cos(b),cy+radius*math.sin(b),.18),
                              point(center,cy,.18),point(center,cy,.18),normal,color(glazing))
                    mesh.quad(point(center+radius*math.cos(a),cy+radius*math.sin(a),.34),
                              point(center+radius*math.cos(b),cy+radius*math.sin(b),.34),
                              point(center+(radius+.18)*math.cos(b),cy+(radius+.18)*math.sin(b),.34),
                              point(center+(radius+.18)*math.cos(a),cy+(radius+.18)*math.sin(a),.34),normal,color(trim))
        elif style == "chamber":
            # Court Square's 1925 tower: rusticated lower corners, restrained
            # shaft, arched attic storey and deep green copper cornice.
            for y in np.arange(.2, min(height, 7.0), .65):
                for t0, t1 in ((0, .65), (length-.65, length)):
                    relief(t0, t1, float(y), float(y)+.40, .32, .06, color(trim))
            for y in [3.7, 7.2, height-5.0, height-.9]:
                relief(0, length, y, y+.25, .38, .06, color(trim))
            for column in range(bays):
                center = (column+.5)*spacing
                radius = min(1.05, spacing*.31)
                cy = height-2.5
                for i in range(12):
                    a,b = math.pi*i/12,math.pi*(i+1)/12
                    mesh.quad(point(center+radius*math.cos(a),cy+radius*math.sin(a),.24),
                              point(center+radius*math.cos(b),cy+radius*math.sin(b),.24),
                              point(center+(radius+.15)*math.cos(b),cy+(radius+.15)*math.sin(b),.24),
                              point(center+(radius+.15)*math.cos(a),cy+(radius+.15)*math.sin(a),.24),normal,color(trim))
            relief(0,length,height-.4,height+.2,.62,.06,color("#35554C"))
        elif style == "wells_grid":
            # Owner reference: closely spaced tall slot windows in cream piers,
            # and a broad continuous glass spine through the middle bays.
            for column in range(bays+1):
                t=column*spacing
                relief(max(0,t-.13),min(length,t+.13),.3,height,.35,.06,color(trim))
            for floor in range(1,floors):
                y=floor*floor_h
                relief(0,length,y,y+.30,.38,.06,color(trim))
            if length>20:
                lo,hi=length*.43,length*.57
                mesh.quad(point(lo,.5,.40),point(hi,.5,.40),point(hi,height-.4,.40),point(lo,height-.4,.40),normal,color(glazing))
                for floor in range(1,floors):
                    y=floor*floor_h
                    relief(lo,hi,y,y+.06,.46,.40,color(trim))
                for t in [lo,(lo+hi)*.5,hi]:
                    relief(t-.035,t+.035,.5,height-.4,.46,.40,color(trim))
        elif style == "plaza_tower":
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
        elif style == "glass":
            for floor in range(1, floors):
                y = floor * floor_h
                relief(0, length, y, min(y + 0.12, height - 0.4), 0.2, 0.07, color(trim))
        if style == "neoclassical" and nx > .65 and length > 8:
            center = length*.5
            width = min(16.0,length*.78)
            left,right = center-width*.5,center+width*.5
            for step in range(9):
                # Broad real stair treads extending into Court Square.
                relief(left,right,step*.18,(step+1)*.18,4.4-step*.38,.08,color(trim))
            for column in range(6):
                t = left+.8+(width-1.6)*column/5
                # Faceted round columns with stepped bases and capitals.
                for face in range(12):
                    a,b = face*math.tau/12,(face+1)*math.tau/12
                    r=.37
                    pa=lambda ang,y:point(t+r*math.cos(ang),y,2.2+r*math.sin(ang))
                    mesh.quad(pa(a,1.62),pa(b,1.62),pa(b,12.8),pa(a,12.8),
                              (nx*math.sin(a)+ux*math.cos(a),0,nz*math.sin(a)+uz*math.cos(a)),color(trim))
                relief(t-.53,t+.53,1.62,1.92,2.8,1.6,color(trim))
                relief(t-.55,t+.55,12.65,13.0,2.8,1.6,color(trim))
            for y,thickness,off in [(12.95,.45,2.85),(13.4,.8,2.65),(14.2,.28,3.0)]:
                relief(left-.4,right+.4,y,y+thickness,off,.06,color(trim))
            # The courthouse has a FLAT dentilled entablature, not a temple
            # pediment. The tall rear courtroom tower remains the City massing.
            for i in range(int(width/.48)):
                t=left+i*.48
                relief(t,t+.22,14.25,14.55,3.05,2.7,color(trim))
            relief(left-.4,right+.4,14.55,15.5,2.8,.06,color(trim))
        # Cornice gives the near silhouette a clean, authored top edge.
        relief(0, length, height - 0.45, height, 0.30, 0.05, color(trim))
    if style == "curtain":
        crown(mesh, poly, x0, z0, height)
    return mesh, round(poly.area, 1)


# Falls Tower (Bank of America tower, Camperdown; Bennett's photo refs-falls/W05): a brick-and-precast podium of five
# floors, a blue-green curtain-wall shaft with white mullions, a light mechanical/precast band, a lighter upper glass
# block banded every second floor, and a crown parapet with a set-back mechanical screen. The glass, mullions, brick and
# night windows are procedural (world/hero_glass.gdshader): quad COLOR.r picks the section, UV = (metres along the wall,
# metres up from the base), COLOR.g = a per-wall seed. Geometry adds only the projecting corner piers, podium bands,
# and the crown, so the whole tower stays ~250 triangles.
PODIUM_H = 19.5
BAND = (47.0, 50.5)


def curtain_wall(mesh, a, u, n, length, height, wall_id):
    seed = (wall_id * 0.2371) % 1.0
    sections = [(0.0, PODIUM_H, 0.0), (PODIUM_H, BAND[0], 0.25), (BAND[0], BAND[1], 0.5), (BAND[1], height, 0.75)]
    def pt(t, y, off):
        return (a[0] + u[0] * t + n[0] * off, y, a[1] + u[1] * t + n[1] * off)
    normal = (n[0], 0.0, n[1])
    for y0, y1, sec in sections:
        y1 = min(y1, height)
        if y1 <= y0:
            continue
        off = 0.25 if sec == 0.0 else 0.30
        i0 = len(mesh.pos)
        mesh.quad(pt(0, y0, off), pt(length, y0, off), pt(length, y1, off), pt(0, y1, off), normal, [sec, seed, 0.0, 1.0])
        mesh.uv[i0:i0 + 4] = [(0.0, y0), (length, y0), (length, y1), (0.0, y1)]
    white = [0.93, 0.93, 0.90, 1.0]
    def relief(t0, t1, y0, y1, front, back, tint, mark=1.0):
        i0 = len(mesh.pos)
        mesh.quad(pt(t0, y0, front), pt(t1, y0, front), pt(t1, y1, front), pt(t0, y1, front), normal, [mark, seed, 1.0, 1.0])
        mesh.uv[i0:i0 + 4] = [(0, 0)] * 4
        for (ta, tb, nrm) in ((t0, t0, (-u[0], 0, -u[1])), (t1, t1, (u[0], 0, u[1]))):
            j = len(mesh.pos)
            mesh.quad(pt(ta, y0, back), pt(ta, y0, front), pt(ta, y1, front), pt(ta, y1, back), nrm, [mark, seed, 1.0, 1.0])
            mesh.uv[j:j + 4] = [(0, 0)] * 4
        j = len(mesh.pos)
        mesh.quad(pt(t0, y1, front), pt(t1, y1, front), pt(t1, y1, back), pt(t0, y1, back), (0, 1, 0), [mark, seed, 1.0, 1.0])
        mesh.uv[j:j + 4] = [(0, 0)] * 4
    # precast bands: podium floor lines, the top of the podium, the mechanical band edges, the parapet cornice
    for y in (4.6, 9.4, 14.3, PODIUM_H - 0.5):
        relief(0, length, y, y + 0.45, 0.45, 0.10, white)
    relief(0, length, PODIUM_H, PODIUM_H + 0.6, 0.62, 0.10, white)
    relief(0, length, BAND[0], BAND[0] + 0.5, 0.55, 0.10, white)
    relief(0, length, BAND[1] - 0.5, BAND[1], 0.55, 0.10, white)
    relief(0, length, height - 1.1, height, 0.60, 0.10, white)
    # projecting corner piers of precast, full height
    for t0, t1 in ((0.0, 1.1), (length - 1.1, length)):
        relief(t0, t1, 0.0, height, 0.62, 0.10, white)
    # a wide mullion fin every 12 m up the shaft (vertical rhythm as on the real tower)
    for k in range(1, int(length // 12.0) + 1):
        t = k * 12.0
        if t < length - 2.0:
            relief(t - 0.22, t + 0.22, PODIUM_H, height - 1.1, 0.50, 0.10, white)


def crown(mesh, poly, x0, z0, height):
    """Set-back mechanical enclosure above the roof: a louvered screen box with a precast cap (one box, 4 m tall)."""
    inner = poly.buffer(-7.5)
    if inner.is_empty or inner.geom_type != "Polygon":
        return
    inner = orient(inner.simplify(0.5), sign=1.0)
    ring = list(inner.exterior.coords)
    top = height + 4.2
    for (ax, az), (bx, bz) in zip(ring, ring[1:]):
        dx, dz = bx - ax, bz - az
        length = math.hypot(dx, dz)
        if length < 1.0:
            continue
        nx, nz = dz / length, -dx / length
        i0 = len(mesh.pos)
        p = lambda t, y: (ax + dx / length * t - x0, y, az + dz / length * t - z0)
        mesh.quad(p(0, height), p(length, height), p(length, top), p(0, top), (nx, 0, nz), [0.9, 0.3, 0.0, 1.0])
        mesh.uv[i0:i0 + 4] = [(0, height), (length, height), (length, top), (0, top)]
        j = len(mesh.pos)
        mesh.quad(p(0, top), p(length, top), p(length, top + 0.3), p(0, top + 0.3), (nx, 0, nz), [1.0, 0.3, 1.0, 1.0])
        mesh.uv[j:j + 4] = [(0, 0)] * 4
    # the roof of the enclosure
    pts = [(x - x0, top + 0.3, z - z0) for x, z in ring[:-1]]
    k = len(mesh.pos)
    mesh.pos.extend(pts)
    mesh.nrm.extend([(0, 1, 0)] * len(pts))
    mesh.col.extend([[1.0, 0.3, 1.0, 1.0]] * len(pts))
    mesh.uv.extend([(0, 0)] * len(pts))
    mesh.uv2.extend([(0, 0)] * len(pts))
    for i in range(1, len(pts) - 1):
        mesh.idx.extend((k, k + i, k + i + 1))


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
            "poinsett_plaza": 45091921, "wells_fargo_place": 43592271}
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
        # Catalog max-min includes the 3 m underground skirt and tiny rooftop
        # elements. Skin the actual outer roof, retaining source setbacks/core.
        body_roofs = {"main_st_block":13.0, "westin_poinsett":39.8,
                      "poinsett_plaza":46.47, "wells_fargo_center":36.14, "chamber_commerce":30.32}
        height_override = body_roofs.get(ident)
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
        if ident == "westin_poinsett":
            entry["roof_sign_height_m"] = 55.89
            entry["height_status"] = "City vertices: main roof 39.23–39.80 m, 8 m rooftop tower reaches 55.89 m; facade follows main roof, not the tower maximum"
        if ident == "main_st_block":
            entry["height_status"] = "City GLB source north half is about 13-18 m; skin uses 13 m to match flat low roof"
        if ident == "chamber_commerce": entry["height_status"] = "Source main roof 30.32 m; small rooftop elements extend to 33.02 m and remain original source geometry"
        if ident == "poinsett_plaza": entry["height_status"] = "Source outer roof 46.47 m; raised core and tiny rooftop elements retained from original source"
        if ident == "wells_fargo_center":
            entry["roof_sign_height_m"] = 42.41
            entry["height_status"] = "Source outer roof 36.14 m; raised mechanical roof 42.41 m retained from original source"
        entries.append(entry)
        print(f"{ident}: {slug}, anchor inside footprint ({distance:.1f} m to model centroid), {len(mesh.idx)//3} tris, {size} bytes")
    if MANIFEST.exists():  # skins authored by their own builders (e.g. assets-src/build_perry_ave_14.py) are kept
        ours = {e["id"] for e in entries}
        entries += [e for e in json.loads(MANIFEST.read_text()).get("entries", []) if e.get("builder") and e["id"] not in ours]
    MANIFEST.write_text(json.dumps({"version": 1, "source": "authored geometry over City downtown massing",
                                    "entries": entries}, indent=2) + "\n")
    print("manifest:", MANIFEST)


if __name__ == "__main__":
    main()
    import subprocess
    subprocess.check_call([sys.executable, str(Path(__file__).with_name("build_falls_tower.py"))])
