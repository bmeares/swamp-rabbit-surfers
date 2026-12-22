"""What stands at one City building today, read for the frontage kit.

    site = Site("dt_p0204_m0730")
    site.cells    roofs: polygons of the footprint, each with its own height or slope
    site.walls    every outside wall, seen from the street, with its road, ground and neighbours
    site.ground   the pavement a person really stands on (from the running game, 1 m grid)

World frame: x east, z south, y up, metres. A model's own frame starts at the
catalogue's `position`. Heights here are local to the model unless they say so.
"""
import json
import math
import struct
import zlib
from functools import lru_cache
from pathlib import Path

import numpy as np
import shapely
from scipy import ndimage
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import polygonize, unary_union

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
GAME = ROOT / "game"
CATALOG = GAME / "assets/v2/downtown/downtown_catalog.json"
WIDTHS = {"trunk": 12., "primary": 10., "secondary": 9., "tertiary": 8., "pedestrian": 4.}
NEAR_ROAD = 30.


@lru_cache(maxsize=1)
def catalogue():
    return {b["slug"]: b for b in json.load(open(CATALOG))["buildings"]}


def ground_rings(building):
    """The outline as clean polygons. The catalogue also lists some two-point crumbs."""
    parts = []
    for ring in building["footprint"]:
        if len(ring) > 3:
            p = Polygon(ring).buffer(0)
            parts += [q for q in getattr(p, "geoms", [p]) if q.area > 1.]
    return unary_union(parts)


@lru_cache(maxsize=1)
def footprints():
    out = [(s, ground_rings(b), b) for s, b in sorted(catalogue().items())]
    return [(s, p, b) for s, p, b in out if not p.is_empty]


@lru_cache(maxsize=1)
def footprint_tree():
    return shapely.STRtree([p for _, p, _ in footprints()])


@lru_cache(maxsize=1)
def roads():
    out = []
    for r in json.load(open(GAME / "data/world.json"))["roads"]:
        pts = r["pts"]
        if len(pts) < 2 or r["class"] in ("footway", "path", "steps", "cycleway", "track", "service"):
            continue
        out.append((LineString(pts), r.get("name") or r["class"], r["class"]))
    return out


@lru_cache(maxsize=1)
def road_tree():
    return shapely.STRtree([r[0] for r in roads()])


# --- the City block's own triangles ------------------------------------------

def read_glb(path):
    data = open(path, "rb").read()
    n = struct.unpack("<I", data[12:16])[0]
    doc, blob = json.loads(data[20:20 + n]), data[20 + n + 8:]
    kinds = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}
    sizes = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

    def values(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        c = sizes[a["type"]]
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(blob, kinds[a["componentType"]], a["count"] * c, at).reshape(-1, c)

    out = []
    for node in doc["nodes"]:
        if "mesh" not in node or "colonly" in node["name"]:
            continue
        for p in doc["meshes"][node["mesh"]]["primitives"]:
            pos = values(p["attributes"]["POSITION"]).astype(float) + np.array(node.get("translation") or [0, 0, 0])
            idx = values(p["indices"]).ravel() if "indices" in p else np.arange(len(pos))
            out.append(pos[idx.reshape(-1, 3)])
    return np.concatenate(out)


@lru_cache(maxsize=64)
def city_triangles(slug):
    return read_glb(GAME / catalogue()[slug]["path"].replace("res://", ""))


def top_heights(tris, x0, z0, nx, nz, cell, which=False):
    """Highest surface over each cell centre (x, z columns), -99 where there is none."""
    top = np.full((nz, nx), -99.)
    owner = np.full((nz, nx), -1)
    for k, (a, b, c) in enumerate(tris):
        den = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2])
        if abs(den) < 1e-9:
            continue
        i0 = max(0, math.ceil((min(a[0], b[0], c[0]) - x0) / cell - .5))
        i1 = min(nx - 1, math.floor((max(a[0], b[0], c[0]) - x0) / cell - .5))
        j0 = max(0, math.ceil((min(a[2], b[2], c[2]) - z0) / cell - .5))
        j1 = min(nz - 1, math.floor((max(a[2], b[2], c[2]) - z0) / cell - .5))
        if i1 < i0 or j1 < j0:
            continue
        xs = x0 + (np.arange(i0, i1 + 1) + .5) * cell
        zs = (z0 + (np.arange(j0, j1 + 1) + .5) * cell)[:, None]
        u = ((b[2] - c[2]) * (xs - c[0]) + (c[0] - b[0]) * (zs - c[2])) / den
        v = ((c[2] - a[2]) * (xs - c[0]) + (a[0] - c[0]) * (zs - c[2])) / den
        w = 1 - u - v
        y = u * a[1] + v * b[1] + w * c[1]
        part = top[j0:j1 + 1, i0:i1 + 1]
        hit = (u >= -1e-6) & (v >= -1e-6) & (w >= -1e-6) & (y > part)
        part[hit] = y[hit]
        owner[j0:j1 + 1, i0:i1 + 1][hit] = k
    return (top, owner) if which else top


# --- the ground --------------------------------------------------------------

@lru_cache(maxsize=1)
def heightmap():
    m = json.load(open(GAME / "data/heightmap_4m.json"))
    raw = zlib.decompress(open(GAME / "data/heightmap_4m.bin", "rb").read())
    h = np.frombuffer(raw, "<f2").reshape(m["rows"], m["cols"]).astype(float).copy()
    for i, j, v in json.load(open(GAME / "data/path_grade.json"))["edits"]:
        h[j, i] = v
    return h, m["top_left_x_m"], m["top_left_z_m"], m["px_m"]


def terrain(x, z):
    h, ox, oz, px = heightmap()
    u, v = (x - ox) / px, (z - oz) / px
    i, j = int(math.floor(u)), int(math.floor(v))
    fu, fv = u - i, v - j
    nw, ne, sw, se = h[j, i], h[j, i + 1], h[j + 1, i], h[j + 1, i + 1]
    if fu >= fv:
        return nw * (1 - fu) + ne * (fu - fv) + se * fv
    return nw * (1 - fv) + sw * (fv - fu) + se * fu


@lru_cache(maxsize=1)
def baked_ground():
    path = HERE / "frontage_ground.npz"
    return np.load(path) if path.exists() else {}


class Ground:
    """Pavement height in world metres. Inside the game this is world.ground_y."""

    def __init__(self, slug):
        baked = baked_ground()
        self.grid = None
        if slug in baked:
            a = baked[slug]
            self.x0, self.z0 = int(a[0]) , int(a[1])
            nx = int(a[2])
            self.grid = a[3:].reshape(-1, nx).astype(float) / 100.

    def __call__(self, x, z):
        if self.grid is not None:
            u, v = x - self.x0, z - self.z0
            nz, nx = self.grid.shape
            if 0 <= u < nx - 1 and 0 <= v < nz - 1:
                i, j = int(u), int(v)
                fu, fv = u - i, v - j
                g = self.grid
                return ((g[j, i] * (1 - fu) + g[j, i + 1] * fu) * (1 - fv)
                        + (g[j + 1, i] * (1 - fu) + g[j + 1, i + 1] * fu) * fv)
        return terrain(x, z) + .1


# --- roofs ---------------------------------------------------------------------

class Cell:
    """One roof: a polygon in world metres and a plane y = a*x + b*z + c (local y, world x and z)."""

    def __init__(self, poly, plane):
        self.poly = orient(poly, 1.)
        self.plane = plane

    def height(self, x, z):
        a, b, c = self.plane
        return a * x + b * z + c

    @property
    def flat(self):
        return abs(self.plane[0]) + abs(self.plane[1]) < 1e-9

    @property
    def level(self):
        p = self.poly.representative_point()
        return self.height(p.x, p.y)


def main_angle(poly):
    """The direction most of the outline follows, 0 to 90 degrees."""
    vectors = []
    for ring in [poly.exterior] if poly.geom_type == "Polygon" else [p.exterior for p in poly.geoms]:
        pts = np.array(ring.coords)
        d = np.diff(pts, axis=0)
        vectors.append(d)
    d = np.concatenate(vectors)
    length = np.hypot(d[:, 0], d[:, 1])
    angle = np.arctan2(d[:, 1], d[:, 0])
    s = (length ** 2 * np.exp(4j * angle)).sum()
    return float(np.angle(s) / 4.)


def _roof_planes(tris):
    """Which triangles lie in one plane. City roofs are drawn, not scanned, so planes are exact."""
    n = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    size = np.linalg.norm(n, axis=1)
    planes, member = [], np.full(len(tris), -1)
    for k in np.argsort(-size, kind="stable"):
        if size[k] < 1e-6 or abs(n[k, 1]) < .45 * size[k]:
            continue
        a, b = -n[k, 0] / n[k, 1], -n[k, 2] / n[k, 1]
        if math.hypot(a, b) < .012:
            a = b = 0.
        m = tris[k].mean(0)
        for q, (pa, pb, pc) in enumerate(planes):
            if abs(a - pa) + abs(b - pb) < .025 and np.abs(pa * tris[k, :, 0] + pb * tris[k, :, 2] + pc - tris[k, :, 1]).max() < .09:
                member[k] = q
                break
        else:
            planes.append((a, b, m[1] - a * m[0] - b * m[2]))
            member[k] = len(planes) - 1
    return planes, member


def _straighten(line, reach):
    """A roof step as few straight runs, square to the building where it nearly is."""
    q = np.array(line.simplify(reach).coords)
    closed = np.allclose(q[0], q[-1])
    for i in range(len(q) - 1):
        d = np.abs(q[i + 1] - q[i])
        if d[0] < min(.2 * d[1], .55) or d[0] < .3:
            k = 0
        elif d[1] < min(.2 * d[0], .55) or d[1] < .3:
            k = 1
        else:
            continue
        mid = (q[i, k] + q[i + 1, k]) / 2.
        q[i, k] = q[i + 1, k] = mid
        if closed:
            if i == 0:
                q[-1, k] = mid
            if i == len(q) - 2:
                q[0, k] = mid
    keep = [0] + [i for i in range(1, len(q)) if math.dist(q[i], q[i - 1]) > .02]
    return q[keep]


def smooth_outline(foot, reach):
    """Close the notches and take off the teeth (balconies, fins) of an outline, square corners stay."""
    kw = dict(join_style="mitre", mitre_limit=3.)
    p = foot.buffer(reach, **kw).buffer(-2 * reach, **kw).buffer(reach, **kw)
    return max(getattr(p, "geoms", [p]), key=lambda g: g.area).simplify(.2)


def massing(slug, foot, step=.2, least=18.):
    """The roofs of a City block as a clean set of polygons that share their edges.

    The surveyed outline stays exactly as it is. Inside it the roofs meet along
    the City's own roof steps, straightened. Returns cells, main angle and the
    share of the roof area that lies within 0.3 m of the City's roof."""
    pos = catalogue()[slug]["position"]
    turn = main_angle(foot)
    c, s = math.cos(-turn), math.sin(-turn)

    def rotate(xz):
        xz = np.asarray(xz, float)
        return np.column_stack([xz[..., 0] * c - xz[..., 1] * s, xz[..., 0] * s + xz[..., 1] * c])

    def back(xz):
        xz = np.asarray(xz, float)
        return np.column_stack([xz[..., 0] * c + xz[..., 1] * s, -xz[..., 0] * s + xz[..., 1] * c])

    outline = shapely.transform(foot, rotate).simplify(.12)
    tris = city_triangles(slug).copy()
    flat = rotate(tris.reshape(-1, 3)[:, [0, 2]] + [pos[0], pos[2]]).reshape(-1, 3, 2)
    tris[:, :, 0], tris[:, :, 2] = flat[:, :, 0], flat[:, :, 1]
    lo = np.array(outline.bounds[:2]) - 1.
    hi = np.array(outline.bounds[2:]) + 1.
    nx, nz = (np.ceil((hi - lo) / step)).astype(int)
    top, owner = top_heights(tris, lo[0], lo[1], nx, nz, step, which=True)
    xs = lo[0] + (np.arange(nx) + .5) * step
    zs = lo[1] + (np.arange(nz) + .5) * step
    X, Z = np.meshgrid(xs, zs)
    inside = shapely.contains_xy(outline, X, Z)
    known = inside & (top > -50.)
    if not known.any():
        return [], turn, 0., []
    where = ndimage.distance_transform_edt(~known, return_distances=False, return_indices=True)
    height = top[tuple(where)]
    size = int(round(1.4 / step)) | 1
    calm = ndimage.grey_closing(ndimage.grey_opening(height, size=(size, size)), size=(size, size))
    found, member = _roof_planes(tris)
    ids = np.where(known, member[owner], -1)
    # Parapets are narrow and high: only wide parts of a plane count as a roof. Big ones first.
    label = np.zeros(height.shape, int)
    planes, crumbs = [None], []
    wide_ = np.ones((7, 7))
    parts = []
    for q in np.unique(ids[ids >= 0]):
        lab, n = ndimage.label(ndimage.binary_opening(ndimage.binary_closing(ids == q, np.ones((3, 3))), wide_))
        for k, area in enumerate(ndimage.sum(lab > 0, lab, range(1, n + 1)) * step * step if n else [], 1):
            parts.append((float(area), int(q), lab == k))
    parts.sort(key=lambda p: (-p[0], p[1]))
    for area, q, m in parts:
        a, b, e = found[q]
        if area < (least if a == b == 0. else 1.2 * least):
            crumbs.append((area, q, m))
            continue
        same = next((k for k in range(1, len(planes)) if a == b == 0. and planes[k][0] == planes[k][1] == 0. and abs(planes[k][2] - e) < .2), None)
        if same is None:
            planes.append((a, b, e))
            same = len(planes) - 1
        label[m] = same
    if len(planes) == 1:
        planes.append((0., 0., float(np.median(calm[inside]))))
        label[inside] = 1
    # Small high things are lift rooms, stairs and machines.
    units = []
    for area, q, m in crumbs:
        ring = ndimage.binary_dilation(m, iterations=5) & ~m & (label > 0)
        a, b, e = found[q]
        j, i = np.nonzero(m)
        if ring.sum() > 12 and area > 1.8:
            up = float(np.median((a * X + b * Z + e)[m])) - float(np.median(calm[ring]))
            if up > .6:
                units.append((xs[i].mean(), zs[j].mean(), np.ptp(xs[i]) + step, np.ptp(zs[j]) + step, up))
    # Everything else joins the roof that fits it best nearby.
    rest = inside & (label == 0)
    if rest.any():
        cost = np.full((len(planes) - 1,) + height.shape, np.inf)
        for q in range(1, len(planes)):
            d = ndimage.distance_transform_edt(label != q) * step
            a, b, e = planes[q]
            cost[q - 1] = np.abs(a * X + b * Z + e - calm) + .55 * d
        label[rest] = cost.argmin(0)[rest] + 1
    label[~inside] = 0
    for _ in range(4):
        votes = np.stack([ndimage.uniform_filter((label == q).astype(float), 7) for q in range(1, len(planes))])
        label = np.where(inside, votes.argmax(0) + 1, 0)
    for _ in range(2):
        for q in range(1, len(planes)):
            lab, n = ndimage.label(label == q)
            for k in range(1, n + 1):
                m = lab == k
                if m.sum() * step * step < least:
                    ring = ndimage.binary_dilation(m, iterations=2) & ~m & inside
                    if ring.any():
                        ids, count = np.unique(label[ring], return_counts=True)
                        label[m] = ids[count.argmax()]
    # Outside the outline the nearest roof goes on, so that every step line reaches the outline.
    where = ndimage.distance_transform_edt(~inside, return_distances=False, return_indices=True)
    wide = label[tuple(where)]
    lines = []
    for j in range(nz):
        for k, axis in ((np.flatnonzero(wide[j, 1:] != wide[j, :-1]), 0),):
            lines += [((lo[0] + (i + 1) * step, lo[1] + j * step), (lo[0] + (i + 1) * step, lo[1] + (j + 1) * step)) for i in k]
    for j in np.flatnonzero((wide[1:] != wide[:-1]).any(1)):
        for i in np.flatnonzero(wide[j + 1] != wide[j]):
            lines.append(((lo[0] + i * step, lo[1] + (j + 1) * step), (lo[0] + (i + 1) * step, lo[1] + (j + 1) * step)))
    cuts = []
    if lines:
        near = outline.buffer(.7)
        merged = shapely.line_merge(shapely.MultiLineString(lines).intersection(near))
        for part in getattr(merged, "geoms", [merged]):
            q = _straighten(part, .55 if part.length > 2.5 else .3)
            if len(q) > 1:
                cuts.append(q)
        # Runs of different steps on nearly the same line share it.
        for k in (0, 1):
            runs = [(q[i, k], abs(q[i + 1, 1 - k] - q[i, 1 - k]), n, i) for n, q in enumerate(cuts) for i in range(len(q) - 1)
                    if abs(q[i, k] - q[i + 1, k]) < 1e-6]
            corners = [(v[k], 1e3, None, None) for g in getattr(outline, "geoms", [outline]) for v in g.exterior.coords]
            runs.sort(key=lambda r: -r[1])
            fixed = [v for v, *_ in corners]
            for v, _, n, i in runs:
                near_ = [f for f in fixed if abs(f - v) < .5]
                if near_:
                    f = min(near_, key=lambda f: abs(f - v))
                    cuts[n][i, k] = cuts[n][i + 1, k] = f
                else:
                    fixed.append(v)
    edge = unary_union([g.exterior for g in getattr(outline, "geoms", [outline])])
    ends = []
    for q in cuts:
        q = q.copy()
        for tip, inner in ((0, 1), (-1, -2)):
            d = q[tip] - q[inner]
            n = np.hypot(*d)
            if n > 0:
                q[tip] = q[tip] + d / n * 1.6
        ends.append(LineString(q))
    faces = [f for f in polygonize(unary_union([edge, *ends])) if outline.contains(f.representative_point())]
    marked = []
    for f in faces:
        hit = shapely.contains_xy(f, X, Z) & inside
        if hit.sum() < 4:
            hit = shapely.contains_xy(f.buffer(step), X, Z) & inside
        ids, count = np.unique(label[hit], return_counts=True) if hit.any() else (np.array([1]), np.array([1]))
        marked.append([f, int(ids[count.argmax()])])
    while True:
        small = [m for m in marked if m[0].area < 7. or m[0].area / m[0].length < .55]
        if not small or len(marked) == 1:
            break
        m = min(small, key=lambda m: m[0].area)
        others = [o for o in marked if o is not m]
        o = max(others, key=lambda o: (round(o[0].boundary.intersection(m[0].boundary).length, 3), o[0].area))
        o[0] = unary_union([o[0].buffer(1e-6), m[0]]).buffer(0) if not unary_union([o[0], m[0]]).geom_type == "Polygon" else unary_union([o[0], m[0]])
        marked.remove(m)
    cells = []
    for q in range(1, len(planes)):
        same = unary_union([f for f, k in marked if k == q])
        for g in getattr(same, "geoms", [same]):
            if g.is_empty:
                continue
            g = shapely.set_precision(g.simplify(.02), .001)
            a, b, e = planes[q]
            cells.append(Cell(shapely.transform(g, back), (a * c + b * s, -a * s + b * c, e)))
    fit = np.full(height.shape, 9.)
    for q in range(1, len(planes)):
        a, b, e = planes[q]
        for f, k in marked:
            if k == q:
                m = shapely.contains_xy(f, X, Z)
                fit[m] = np.abs(a * X + b * Z + e - calm)[m]
    good = float((fit[inside] < .3).mean())
    out = []
    for x, z, w, d, h in units:
        (wx, wz), = back(np.array([[x, z]]))
        out.append((wx, wz, w, d, h))
    return cells, turn, good, out


# --- walls -----------------------------------------------------------------------

COMPASS = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]


class Wall:
    """An outside wall of one roof cell. x runs left to right as seen from the street."""

    def __init__(self, site, cell, a, b):
        self.site, self.cell = site, cell
        self.a, self.b = a, b                      # world corners, right and left seen from outside
        self.width = math.dist(a, b)
        self.dx = (a[0] - b[0]) / self.width
        self.dz = (a[1] - b[1]) / self.width
        self.nx, self.nz = -self.dz, self.dx        # outward
        self.name = ""
        self.road = self.road_class = None
        self.road_distance = 99.
        self.behind = []                            # neighbours: (x0, x1, height)
        self.turn_left = self.turn_right = 0.       # corner turns, radians, convex positive
        self.left = self.right = None               # walls round the corners

    def at(self, x, out=0.):
        return self.b[0] + self.dx * x + self.nx * out, self.b[1] + self.dz * x + self.nz * out

    def pavement(self, x, out=.75):
        """Local height of what a person stands on in front of the wall."""
        px, pz = self.at(x, out)
        return self.site.ground(px, pz) - self.site.pos[1]

    def lowest(self, x0, x1):
        """Local height of the lowest ground against the wall, for the foot of the plinth."""
        n = max(2, int((x1 - x0) / 1.) + 1)
        return min(min(self.pavement(x0 + (x1 - x0) * i / (n - 1), o) for i in range(n)) for o in (.1, .75))

    def highest(self, x0, x1):
        n = max(2, int((x1 - x0) / 1.) + 1)
        return max(self.pavement(x0 + (x1 - x0) * i / (n - 1), .6) for i in range(n))

    def roof(self, x):
        return self.cell.height(*self.at(x))

    @property
    def compass(self):
        return COMPASS[int(round(math.degrees(math.atan2(self.nx, -self.nz)) / 45.)) % 8]

    @property
    def street(self):
        return self.road is not None

    @property
    def main(self):
        return self.road is not None and "Main Street" in self.road and "East" not in self.road

    def covered(self, x):
        """Height of the neighbour that touches the wall here, or None."""
        tops = [h for x0, x1, h in self.behind if x0 - .05 <= x <= x1 + .05]
        return max(tops) if tops else None


class Facade:
    """A straight run of outside wall, left to right as seen from the street. It may cross several roofs."""

    def __init__(self, site, walls):
        self.site, self.walls = site, walls
        self.b, self.a = walls[0].b, walls[-1].a
        self.width = math.dist(self.a, self.b)
        self.dx, self.dz = (self.a[0] - self.b[0]) / self.width, (self.a[1] - self.b[1]) / self.width
        self.nx, self.nz = -self.dz, self.dx
        self.joints, x = [0.], 0.
        for w in walls:
            x += w.width
            self.joints.append(x)
        k = self.width / x
        self.joints = [j * k for j in self.joints]
        long = max(walls, key=lambda w: w.width)
        seen = [w for w in walls if w.street]
        best = max(seen, key=lambda w: w.width) if seen else long
        self.road, self.road_class, self.road_distance = best.road, best.road_class, best.road_distance
        self.compass = long.compass
        self.name = ""
        self.behind = [(self.joints[i] + a, self.joints[i] + b, h) for i, w in enumerate(walls) for a, b, h in w.behind]
        self.turn_left, self.turn_right = walls[0].turn_left, walls[-1].turn_right
        self.left = self.right = None

    at = Wall.at
    pavement, lowest, highest, covered = Wall.pavement, Wall.lowest, Wall.highest, Wall.covered
    street, main = Wall.street, Wall.main

    def roof(self, x):
        """Height of the roof just behind the wall. At a step the higher one counts."""
        x = min(max(x, 0.), self.width)
        return max(w.roof(min(max(x - j, 0.), w.width)) for w, j, k in zip(self.walls, self.joints, self.joints[1:])
                   if j - .02 <= x <= k + .02)

    def cell(self, x):
        x = min(max(x, 0.), self.width)
        return next((w.cell for w, k in zip(self.walls, self.joints[1:]) if x <= k + .001), self.walls[-1].cell)

    def steps(self, least=.5):
        """Where the roof line jumps. In these blocks that is where one real shop ends and the next begins."""
        out = []
        for i in range(1, len(self.walls)):
            a, b = self.walls[i - 1], self.walls[i]
            if abs(a.roof(a.width) - b.roof(0.)) > least:
                out.append(self.joints[i])
        return out


class Site:
    def __init__(self, slug, cells=None, smooth=None, least=18.):
        self.slug = slug
        self.record = catalogue()[slug]
        self.pos = self.record["position"]
        foot = ground_rings(self.record)
        if smooth is None:
            count = sum(len(g.exterior.coords) for g in getattr(foot, "geoms", [foot]))
            smooth = 1.1 if count > 60 else .25
        self.foot = smooth_outline(foot, smooth)
        self.ground = Ground(slug)
        self.fit = 1.
        if cells:
            self.cells = [Cell(Polygon(c["poly"]), tuple(c["plane"]) if "plane" in c else (0., 0., c["roof"])) for c in cells]
            self.turn, self.units = main_angle(self.foot), []
        else:
            self.cells, self.turn, self.fit, self.units = massing(slug, self.foot, least=least)
        self.cells = [c for c in self.cells if not c.poly.is_empty]
        self.cells.sort(key=lambda c: (round(c.poly.centroid.x, 1), round(c.poly.centroid.y, 1)))
        self._make_walls()

    # neighbours --------------------------------------------------------------
    @lru_cache(maxsize=None)
    def neighbours(self):
        tree, all_ = footprint_tree(), footprints()
        out = []
        for i in sorted(tree.query(self.foot.buffer(1.2))):
            s, p, b = all_[i]
            if s != self.slug and p.distance(self.foot) < 1.2 and p.intersection(self.foot).area < .5 * min(p.area, self.foot.area):
                out.append((s, p, b))
        return out

    def _neighbour_height(self, slug, poly, x, z):
        """Roof height of the neighbour a little behind the shared wall, local to this building."""
        tris = city_triangles(slug)
        p = catalogue()[slug]["position"]
        lx, lz = x - p[0], z - p[2]
        best = -99.
        box_ = (tris[:, :, 0].min(1) <= lx) & (tris[:, :, 0].max(1) >= lx) & (tris[:, :, 2].min(1) <= lz) & (tris[:, :, 2].max(1) >= lz)
        sub = tris[box_]
        if len(sub):
            best = top_heights(sub, lx - .05, lz - .05, 1, 1, .1)[0, 0]
        return best + p[1] - self.pos[1] if best > -50. else None

    def _make_walls(self):
        # Points of all cells on each edge, so walls end where a neighbour cell begins.
        self.walls, self.steps = [], []
        nodes = sorted({(round(x, 3), round(z, 3)) for c in self.cells for r in [c.poly.exterior, *c.poly.interiors] for x, z in r.coords})
        nodes = np.array(nodes)
        cover = shapely.STRtree([c.poly for c in self.cells])
        whole = unary_union([c.poly.buffer(.02) for c in self.cells])
        self.whole = whole
        loops = []
        for cell in self.cells:
            for ring in [cell.poly.exterior, *cell.poly.interiors]:
                pts = [(float(x), float(z)) for x, z in ring.coords]
                for a, b in zip(pts, pts[1:]):
                    length = math.dist(a, b)
                    if length < .02:
                        continue
                    d = np.array([b[0] - a[0], b[1] - a[1]]) / length
                    rel = nodes - a
                    along, off = rel @ d, np.abs(rel @ np.array([-d[1], d[0]]))
                    cuts = sorted({0., length, *[float(t) for t in along[(off < .03) & (along > .05) & (along < length - .05)]]})
                    for s, t in zip(cuts, cuts[1:]):
                        p = (a[0] + d[0] * s, a[1] + d[1] * s)
                        q = (a[0] + d[0] * t, a[1] + d[1] * t)
                        w = Wall(self, cell, p, q)
                        x, z = w.at(w.width / 2, .06)
                        other = [self.cells[i] for i in cover.query(Point(x, z)) if self.cells[i] is not cell and self.cells[i].poly.contains(Point(x, z))]
                        if other:
                            w.lower = other[0]
                            self.steps.append(w)
                        elif not cell.poly.contains(Point(x, z)):
                            self.walls.append(w)
        # Order the outside walls round the building and link them.
        starts = {}
        for w in self.walls:
            starts.setdefault((round(w.a[0], 1), round(w.a[1], 1)), []).append(w)
        for w in self.walls:
            # w runs a to b in ring order; seen from outside b is left. The next wall in the ring starts at b.
            options = [v for key in [(round(w.b[0] + i * .1, 1), round(w.b[1] + j * .1, 1)) for i in (-1, 0, 1) for j in (-1, 0, 1)] for v in starts.get(key, [])
                       if v is not w and math.dist(v.a, w.b) < .12]
            if options:
                v = min(options, key=lambda v: math.dist(v.a, w.b))
                w.left, v.right = v, w
        for w in self.walls:
            if w.left:
                v = w.left
                # Direction of travel in the ring: a to b. Convex corners of a ring with sign 1 turn one way.
                d0 = (w.b[0] - w.a[0], w.b[1] - w.a[1])
                d1 = (v.b[0] - v.a[0], v.b[1] - v.a[1])
                cross = d0[0] * d1[1] - d0[1] * d1[0]
                dot = d0[0] * d1[0] + d0[1] * d1[1]
                w.turn_left = v.turn_right = math.atan2(cross, dot)
        self._name_walls()
        self._find_streets()
        self._find_neighbours()
        self._make_facades()

    def _name_walls(self):
        """Names stay the same for the same massing: ring order from the north-east corner."""
        left = [w for w in self.walls]
        order = []
        while left:
            w = min(left, key=lambda w: (round(w.a[1] - w.a[0], 1), round(w.a[0], 1)))
            while w is not None and w in left:
                left.remove(w)
                order.append(w)
                w = w.left
        count = {}
        for w in order:
            k = w.compass
            count[k] = count.get(k, 0) + 1
            w.name = f"{k}{count[k]}"
        self.walls = order

    def _make_facades(self):
        """Walls in one line are one facade."""
        def straight(w):
            v = w.left
            return v is not None and v is not w and abs(w.turn_left) < math.radians(2.) and w.width > .3 and v.width > .3
        runs, used = [], set()
        firsts = [w for w in self.walls if not (w.right is not None and straight(w.right))] + self.walls
        for w in firsts:
            if id(w) in used:
                continue
            run = []
            while w is not None and id(w) not in used:
                used.add(id(w))
                run.append(w)
                w = w.left if straight(w) else None
            runs.append(run[::-1])
        order = {id(w): i for i, w in enumerate(self.walls)}
        runs.sort(key=lambda r: min(order[id(w)] for w in r))
        self.facades = [Facade(self, r) for r in runs]
        of = {id(w): f for f in self.facades for w in f.walls}
        count = {}
        for f in self.facades:
            count[f.compass] = count.get(f.compass, 0) + 1
            f.name = f"{f.compass}{count[f.compass]}"
            if f.walls[0].left is not None:
                f.left = of[id(f.walls[0].left)]
            if f.walls[-1].right is not None:
                f.right = of[id(f.walls[-1].right)]

    def _find_streets(self):
        tree, all_ = road_tree(), roads()
        fp, ft = footprints(), footprint_tree()
        for w in self.walls:
            if w.width < .3:
                continue
            seen = {}
            for t in (.15, .5, .85):
                p, q = w.at(w.width * t, .3), w.at(w.width * t, NEAR_ROAD + 3.)
                ray = LineString([p, q])
                block = NEAR_ROAD + 3.
                for i in ft.query(ray):
                    s, poly, _ = fp[i]
                    if s != self.slug and poly.intersects(ray):
                        block = min(block, Point(p).distance(poly.intersection(ray)))
                own = self.whole.intersection(LineString([w.at(w.width * t, .5), q]))
                if not own.is_empty:
                    block = min(block, Point(p).distance(own))
                for i in tree.query(ray):
                    line, name, cls = all_[i]
                    hit = line.intersection(ray)
                    if hit.is_empty:
                        continue
                    d = Point(p).distance(hit) + .3
                    if d < block and d <= NEAR_ROAD:
                        seen.setdefault((name, cls), []).append(d)
            if seen:
                (name, cls), d = min(seen.items(), key=lambda kv: (-len(kv[1]), min(kv[1])))
                w.road, w.road_class, w.road_distance = name, cls, float(np.mean(d))

    def _find_neighbours(self):
        near = self.neighbours()
        for w in self.walls:
            if w.width < .3:
                continue
            for s, p, b in near:
                n = max(1, int(round(w.width / 1.5)))
                run = None
                for i in range(n + 1):
                    hit = None
                    if i < n:
                        x = (i + .5) * w.width / n
                        q = Point(w.at(x, .9))
                        if p.contains(q):
                            hit = self._neighbour_height(s, p, q.x, q.y)
                            if hit is None:
                                hit = self._neighbour_height(s, p, *w.at(x, 1.6))
                    if hit is not None:
                        if run is None:
                            run = [i * w.width / n, 0., []]
                        run[1] = (i + 1) * w.width / n
                        run[2].append(hit)
                    elif run is not None:
                        w.behind.append((run[0], run[1], float(np.median(run[2]))))
                        run = None


def bake_ground(dump, boxes, out=HERE / "frontage_ground.npz"):
    """Pack the game's own ground heights (see the kit's notes) next to the generator, in centimetres."""
    data = np.fromfile(dump, "<f4").reshape(-1, 2)[:, 1]
    pack, at = {}, 0
    for slug, x0, z0, x1, z1 in json.load(open(boxes)):
        nx, nz = x1 - x0 + 1, z1 - z0 + 1
        g = data[at:at + nx * nz]
        at += nx * nz
        pack[slug] = np.concatenate([[x0, z0, nx], np.round(g * 100.)]).astype(np.int16)
    np.savez_compressed(out, **pack)
