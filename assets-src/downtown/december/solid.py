"""Solid walls that stand where you see them.

The City's blocks come with an invisible hull: the outline of the whole building, straight up. The
redrawn buildings have arcades, set-back ground floors, porches and planters, so at street level the
hull is wrong: at One Greenville riders stopped three metres in front of the shop windows.

`walls(...)` looks at the model the way a rider does: what is in the way between knee and head
height, and where can somebody 70 cm wide get to from the street? The edge of that is the wall, up
to HEAD above the pavement. Above it the block's own hull goes on, for gliders and jetpacks.
"""
import numpy as np
import numba as nb
from contourpy import FillType, contour_generator
from PIL import Image, ImageDraw
from scipy.ndimage import binary_dilation, distance_transform_edt, generate_binary_structure, label, map_coordinates
from shapely import constrained_delaunay_triangles
from shapely.geometry import MultiPolygon, Polygon
from shapely.ops import unary_union

CELL = .08
RIDER = .35       # radius of the rider's capsule, game/player/player.gd
LOW, HIGH = .35, 1.9
HEAD = 3.
SHORT = 3.        # shorter bits of hull with nothing drawn behind them always go
BEHIND = 4.       # a wall this close behind the hull is the one meant
WIDE = 1.         # what a gap must let through before it counts as a way in, not as a hole in the drawing
CROSS = generate_binary_structure(2, 2)
DEEP = 4.         # narrower places are open for this many metres of walking from where the wide one gets to


@nb.njit(cache=True)
def _mark(tri, ground, x0, z0, cell, low, high, head, occ, top):
    nz, nx = ground.shape
    for t in range(len(tri)):
        a, b, c = tri[t, 0], tri[t, 1], tri[t, 2]
        e = 0.
        for p, q in ((a, b), (b, c), (c, a)):
            e = max(e, (p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 + (p[2] - q[2]) ** 2)
        n = int(np.ceil(np.sqrt(e) / (cell * .7))) + 1
        for i in range(n + 1):
            for j in range(n + 1 - i):
                u, v = i / n, j / n
                w = 1. - u - v
                x = a[0] * u + b[0] * v + c[0] * w
                z = a[2] * u + b[2] * v + c[2] * w
                k, m = int((z - z0) / cell), int((x - x0) / cell)
                if k < 0 or m < 0 or k >= nz or m >= nx:
                    continue
                y = a[1] * u + b[1] * v + c[1] * w - ground[k, m]
                if low <= y <= high:
                    occ[k, m] = True
                if low <= y <= head and y > top[k, m]:
                    top[k, m] = y


def _slice(tri, h):
    """Where the triangles cross the surface h (its height at each corner is given): pieces of line."""
    d = tri[:, :, 1] - h
    m = (d.min(1) < 0) & (d.max(1) >= 0)
    out = []
    for t, e in zip(tri[m], d[m]):
        q = []
        for i in range(3):
            j = (i + 1) % 3
            if (e[i] < 0) != (e[j] < 0):
                s = e[i] / (e[i] - e[j])
                q.append(t[i, [0, 2]] + s * (t[j, [0, 2]] - t[i, [0, 2]]))
        if len(q) == 2 and np.hypot(*(q[1] - q[0])) > 1e-4:
            n = np.cross(t[1] - t[0], t[2] - t[0])[[0, 2]]
            out.append((q[0], q[1], n / max(1e-9, np.hypot(*n))))
    return out


def walls(tri, hull, ground, wide_gap=WIDE, note=None):
    """(positions, indices) of the walls at street level, and the hull lifted off the street.

    tri: triangles you see (n, 3, 3) · hull: triangles of the block's own hull · ground(x, z): height
    of the pavement; all in the building's own frame. wide_gap: WIDE for this building."""
    near = tri[(tri[:, :, 1].min(1) < 12.)]
    pts = np.concatenate([near.reshape(-1, 3), hull.reshape(-1, 3)])
    lo = np.floor(pts[:, [0, 2]].min(0) - 1.5)
    hi = np.ceil(pts[:, [0, 2]].max(0) + 1.5)
    gx, gz = np.arange(lo[0], hi[0] + 1.), np.arange(lo[1], hi[1] + 1.)
    coarse = np.array([[ground(x, z) for x in gx] for z in gz])

    def height(x, z):
        return map_coordinates(coarse, [np.asarray(z, float) - lo[1], np.asarray(x, float) - lo[0]], order=1, mode="nearest")

    nx, nz = ((hi - lo) / CELL).astype(int)
    zz, xx = np.mgrid[0:nz, 0:nx]
    floor = height(lo[0] + (xx + .5) * CELL, lo[1] + (zz + .5) * CELL)
    occ = np.zeros((nz, nx), bool)
    top = np.zeros((nz, nx))
    span = near[(near[:, :, 1].max(1) > floor.min() + LOW) & (near[:, :, 1].min(1) < floor.max() + HEAD)]
    _mark(span.astype(float), floor, lo[0], lo[1], CELL, LOW, HIGH, HEAD, occ, top)

    def flood(blocked, radius=RIDER, within=None):
        free = distance_transform_edt(~blocked) * CELL > radius
        if within is not None:
            free &= within
        part, _ = label(free)
        edge = np.unique(np.concatenate([part[0], part[-1], part[:, 0], part[:, -1]]))
        return np.isin(part, edge[edge > 0])

    def walk(start, blocked):
        free = distance_transform_edt(~blocked) * CELL > RIDER
        return binary_dilation(start, CROSS, int(DEEP / CELL / 1.2), mask=free | start)     # 1.2: steps go askew too

    # Walls to a neighbour, or of a yard behind a gate, are not drawn. There the hull stays, or riders
    # would get inside. At the corner of an arcade nothing is drawn behind the hull either, but there
    # you can walk around behind it: those pieces go.
    lone, back = [], []
    for a, b, n in _slice(hull, height(hull[:, :, 0], hull[:, :, 2]) + 1.):
        m = max(1, int(np.hypot(*(b - a)) / .06))
        for i in range(m):
            p = a + (b - a) * (i + .5) / m
            for s in np.arange(-.6, BEHIND, CELL * .5):
                k, j = ((p - n * s - lo)[::-1] / CELL).astype(int)
                if 0 <= k < nz and 0 <= j < nx and occ[k, j]:
                    break
            else:
                lone.append(p)
                back.append(p - n * .8)
    blocked = occ
    if lone:
        def cells(q):
            return tuple(np.clip(((np.array(q) - lo)[:, ::-1] / CELL).astype(int), 0, [nz - 1, nx - 1]).T)
        spot = np.zeros_like(occ)
        spot[cells(lone)] = True
        wide = distance_transform_edt(~spot) * CELL < CELL * 1.5
        street = flood(occ | wide, wide_gap)
        reach = flood(occ | wide, within=walk(street, occ | wide))
        part, count = label(wide, np.ones((3, 3)))
        of, seen = part[cells(lone)], reach[cells(back)]
        around = np.bincount(of, seen, count + 1) / np.maximum(1, np.bincount(of, minlength=count + 1))
        size = np.bincount(of, minlength=count + 1) * .06
        stay = (around < .5) & (size > SHORT)
        blocked = occ | stay[part]
        if note is not None:
            note += [f"hull {'stays' if stay[i] else 'goes'}: {size[i]:.1f} m" for i in range(1, count + 1) if size[i] > 1.5]
    else:
        street = flood(occ, wide_gap)
    reach = flood(blocked, within=walk(street, blocked))
    gap = distance_transform_edt(~reach) * CELL
    gap[0] = gap[-1] = 0.
    gap[:, 0] = gap[:, -1] = 0.
    polys = []
    pts, offs = contour_generator(z=gap, fill_type=FillType.OuterOffset).filled(RIDER, 1e6)
    for p, o in zip(pts, offs):
        rings = [p[o[i]:o[i + 1]] * CELL + lo + CELL * .5 for i in range(len(o) - 1)]
        poly = Polygon(rings[0], [r for r in rings[1:] if len(r) > 3]).buffer(0).simplify(.055)
        polys += [q for q in (poly.geoms if isinstance(poly, MultiPolygon) else [poly]) if q.area > .012]
    pos, idx = [], []
    for poly in polys:
        rings = [poly.exterior, *poly.interiors]
        tall = HEAD + .05
        x0, z0, x1, z1 = poly.bounds
        if poly.area < 12.:
            i0, i1 = int((x0 - lo[0]) / CELL), int((x1 - lo[0]) / CELL) + 1
            k0, k1 = int((z0 - lo[1]) / CELL), int((z1 - lo[1]) / CELL) + 1
            tall = float(top[max(0, k0):k1, max(0, i0):i1].max(initial=LOW))
            tall = HEAD + .05 if tall > 2.2 else tall
        for k, ring in enumerate(rings):        # outside round one way, courtyards the other: faces look outwards
            q = np.array(ring.coords)[:-1]
            if ring.is_ccw != (k == 0):
                q = q[::-1]
            at, n = len(pos), len(q)
            y = height(q[:, 0], q[:, 1])
            pos += [(p[0], h - 1., p[1]) for p, h in zip(q, y)] + [(p[0], h + tall, p[1]) for p, h in zip(q, y)]
            for i in range(n):
                j = (i + 1) % n
                idx += [at + i, at + n + i, at + n + j, at + i, at + n + j, at + j]
        if tall < HEAD:
            for t in constrained_delaunay_triangles(poly).geoms:
                q = np.array(t.exterior.coords)[:3]
                if not t.exterior.is_ccw:
                    q = q[::-1]
                y = height(q[:, 0], q[:, 1])
                idx += [len(pos), len(pos) + 2, len(pos) + 1]
                pos += [(p[0], h + tall, p[1]) for p, h in zip(q, y)]
    # The hull keeps what is above people's heads.
    up = hull.copy()
    head = height(hull[:, :, 0], hull[:, :, 2]) + HEAD
    up[:, :, 1] = np.maximum(hull[:, :, 1], head)
    up = up[(hull[:, :, 1] > head).any(1)]
    at = len(pos)
    pos += [tuple(p) for p in up.reshape(-1, 3)]
    idx += list(range(at, len(pos)))
    if note is not None:
        rim = [Polygon(t[:, [0, 2]]) for t in hull]
        rim = [r for r in rim if r.area > .5]
        note.append(f"{len(polys)} pieces, {len(idx) // 3} triangles, inside the hull and open: "
                    f"{_open_inside(reach, rim, lo):.0f} m2")
    return np.float32(pos), np.uint32(idx), polys


def _open_inside(reach, rim, lo):
    if not rim:
        return 0.
    foot = unary_union([r.buffer(.01) for r in rim])
    im = Image.new("L", reach.shape[::-1], 0)
    d = ImageDraw.Draw(im)
    for g in (foot.geoms if foot.geom_type == "MultiPolygon" else [foot]):
        d.polygon([tuple((np.array(p) - lo) / CELL) for p in g.exterior.coords], fill=1)
        for h in g.interiors:
            d.polygon([tuple((np.array(p) - lo) / CELL) for p in h.coords], fill=0)
    return float((reach & (np.array(im) > 0)).sum() * CELL * CELL)
