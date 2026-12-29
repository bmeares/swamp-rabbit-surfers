"""Procedural 3D asset builder for the Cleveland Park Zoo Entry Playground
(October 2026 $3.3M renovation, next to Greenville Zoo & Swamp Rabbit Trail).

Generates original, efficient, texture-free glTF 2.0 binary assets and site plan:
  game/assets/v3/cleveland_play/cleveland_play_grounds.glb   (park_grounds.gdshader)
  game/assets/v3/cleveland_play/cleveland_play_equip.glb     (4-material PBR + LODs)
  game/assets/v3/cleveland_play/cleveland_play_shelter.glb   (30'x45' shelter + LODs)
  game/assets/v3/cleveland_play/cleveland_play_plan.json     (transforms, keep rings, colliders, anchors)

Run:
  PYTHONDONTWRITEBYTECODE=1 python3 assets-src/landmarks/cleveland_play_build.py
"""

from __future__ import annotations

import json
import math
import random
import struct
import sys
from pathlib import Path

import numpy as np
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union
from shapely import constrained_delaunay_triangles

sys.path.insert(0, str(Path(__file__).resolve().parent))
import cleveland_play_geo as GEO

# park_grounds.gdshader surface kinds (UV2.x)
K_PAINT, K_MULCH, K_CONCRETE, K_BRICK, K_PLANT, K_LAMP, K_STONE, K_WOOD = range(8)

# Site vertical anchor (SW Play Lobe finished grade)
BASE_Y = GEO.PAD_Y["play_sw"]  # -18.92 m

# Verified palette from Oct 2026 renovation public references (hex sRGB)
COL = {
    "turf_a": "4d7b27",
    "turf_b": "58892d",
    "turf_dark": "3f661f",
    "mulch": "b48556",
    "concrete": "dbd5c8",
    "curb": "ebe8df",
    "stone_a": "9f8d77",
    "stone_b": "8a7863",
    "stone_cap": "c4b59f",
    "cedar": "a67d53",
    "cedar_dark": "89643f",
    "boulder_a": "8f877d",
    "boulder_b": "777068",
    "grass_a": "64853b",
    "grass_b": "88984c",
    "flower_purp": "8d6ea3",
    "lamp_post": "26292c",
    "lamp_globe": "fff1cc",
    # Hero equipment colors
    "orange": "cc6328",
    "orange_hi": "de7436",
    "orange_dark": "a64b1c",
    "bronze_dark": "3b312b",
    "bronze_mid": "6e4e3a",
    "bronze_mesh": "8c6449",
    "bronze_hood": "a67858",
    "bronze_letter": "d2a37a",
    "cream": "e2d9c6",
    "cream_dark": "c6bca6",
    "teal": "1b8da2",
    "teal_light": "33a5b8",
    "sage_slide": "8ba6ab",
    "navy_shade": "263b57",
    "navy_dark": "1c2d44",
    "white_shade": "eceee8",
    "yellow_umb": "eab026",
    "yellow_play": "e5a422",
    "charcoal": "2a2d31",
    "slate_panel": "4c545b",
    "grey_panel": "c8cdd1",
    "silver": "b8c0c4",
    "steel": "8c9499",
    "gator": "55614a",
    "gator_ridge": "3c4534",
    "roof_metal": "41464b",
    "roof_seam": "555b61",
    "roof_soffit": "bd8650",
    "picnic_wood": "b37846",
    "bin_green": "385647",
}


def hex_srgb(h: str, mult: float = 1.0, alpha: float = 1.0) -> tuple[float, float, float, float]:
    r = min(1.0, int(h[0:2], 16) / 255.0 * mult)
    g = min(1.0, int(h[2:4], 16) / 255.0 * mult)
    b = min(1.0, int(h[4:6], 16) / 255.0 * mult)
    return (r, g, b, alpha)


def srgb_to_linear_c(v: float) -> float:
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def hex_linear(h: str, mult: float = 1.0, alpha: float = 1.0) -> tuple[float, float, float, float]:
    r, g, b, a = hex_srgb(h, mult, alpha)
    return (srgb_to_linear_c(r), srgb_to_linear_c(g), srgb_to_linear_c(b), a)


class MeshBuilder:
    """Fast procedural triangle mesh builder supporting both sRGB shader meshes and linear PBR meshes."""

    def __init__(self, name: str, material_idx: int = 0, linear_color: bool = False):
        self.name = name
        self.material_idx = material_idx
        self.linear_color = linear_color
        self.pos: list[tuple[float, float, float]] = []
        self.nrm: list[tuple[float, float, float]] = []
        self.col: list[tuple[float, float, float, float]] = []
        self.uv: list[tuple[float, float]] = []
        self.uv2: list[tuple[float, float]] = []
        self.idx: list[int] = []

    def _c(self, colour: str, mult: float = 1.0, alpha: float = 1.0) -> tuple[float, float, float, float]:
        return hex_linear(colour, mult, alpha) if self.linear_color else hex_srgb(colour, mult, alpha)

    def v(
        self,
        p: tuple[float, float, float],
        n: tuple[float, float, float],
        c: tuple[float, float, float, float],
        uv: tuple[float, float] = (0.0, 0.0),
        kind: int = K_PAINT,
        extra: float = 0.0,
    ) -> int:
        self.pos.append((float(p[0]), float(p[1]), float(p[2])))
        self.nrm.append((float(n[0]), float(n[1]), float(n[2])))
        self.col.append(c)
        self.uv.append((float(uv[0]), float(uv[1])))
        self.uv2.append((float(kind), float(extra)))
        return len(self.pos) - 1

    def tri(self, a, b, c, colour: str, mult: float = 1.0, kind: int = K_PAINT, uvs=None, alpha: float = 1.0):
        pa, pb, pc = np.array(a, float), np.array(b, float), np.array(c, float)
        n = np.cross(pb - pa, pc - pa)
        ln = float(np.linalg.norm(n))
        if ln < 1e-9:
            return
        n = tuple(n / ln)
        col = self._c(colour, mult, alpha)
        u0, u1, u2 = uvs if uvs else ((0.0, 0.0), (1.0, 0.0), (0.0, 1.0))
        i0 = self.v(pa, n, col, u0, kind)
        i1 = self.v(pb, n, col, u1, kind)
        i2 = self.v(pc, n, col, u2, kind)
        self.idx.extend((i0, i1, i2))

    def quad(self, a, b, c, d, colour: str, mult: float = 1.0, kind: int = K_PAINT, uvs=None, alpha: float = 1.0):
        pa, pb, pc, pd = np.array(a, float), np.array(b, float), np.array(c, float), np.array(d, float)
        n = np.cross(pc - pa, pd - pb)
        ln = float(np.linalg.norm(n))
        if ln < 1e-9:
            return
        n = tuple(n / ln)
        col = self._c(colour, mult, alpha)
        u0, u1, u2, u3 = uvs if uvs else ((0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0))
        i0 = self.v(pa, n, col, u0, kind)
        i1 = self.v(pb, n, col, u1, kind)
        i2 = self.v(pc, n, col, u2, kind)
        i3 = self.v(pd, n, col, u3, kind)
        self.idx.extend((i0, i1, i2, i0, i2, i3))

    def box(
        self,
        center: tuple[float, float, float],
        size: tuple[float, float, float],
        colour: str,
        yaw: float = 0.0,
        pitch: float = 0.0,
        roll: float = 0.0,
        kind: int = K_PAINT,
        mult: float = 1.0,
        uv_scale: float = 1.0,
    ):
        cx, cy, cz = center
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        cyw, syw = math.cos(yaw), math.sin(yaw)
        cp, sp = math.cos(pitch), math.sin(pitch)
        cr, sr = math.cos(roll), math.sin(roll)
        # Rotation matrix R = Ry(yaw) @ Rx(pitch) @ Rz(roll)
        Ry = np.array([[cyw, 0, syw], [0, 1, 0], [-syw, 0, cyw]], float)
        Rx = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]], float)
        Rz = np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]], float)
        R = Ry @ Rx @ Rz
        C = np.array([cx, cy, cz], float)

        def xf(pt):
            return tuple(C + R @ np.array(pt, float))

        # 6 faces with outward CCW winding
        faces = [
            # +Y top
            ([(-hx, hy, -hz), (hx, hy, -hz), (hx, hy, hz), (-hx, hy, hz)], 1.04, size[0], size[2]),
            # -Y bottom
            ([(-hx, -hy, hz), (hx, -hy, hz), (hx, -hy, -hz), (-hx, -hy, -hz)], 0.80, size[0], size[2]),
            # +X right
            ([(hx, -hy, hz), (hx, hy, hz), (hx, hy, -hz), (hx, -hy, -hz)], 0.96, size[2], size[1]),
            # -X left
            ([(-hx, -hy, -hz), (-hx, hy, -hz), (-hx, hy, hz), (-hx, -hy, hz)], 0.92, size[2], size[1]),
            # +Z front
            ([(-hx, -hy, hz), (-hx, hy, hz), (hx, hy, hz), (hx, -hy, hz)], 0.98, size[0], size[1]),
            # -Z back
            ([(hx, -hy, -hz), (hx, hy, -hz), (-hx, hy, -hz), (-hx, -hy, -hz)], 0.90, size[0], size[1]),
        ]
        for pts, shade, su, sv in faces:
            uvs = ((0.0, 0.0), (su * uv_scale, 0.0), (su * uv_scale, sv * uv_scale), (0.0, sv * uv_scale))
            self.quad(xf(pts[0]), xf(pts[1]), xf(pts[2]), xf(pts[3]), colour, mult * shade, kind, uvs)

    def cylinder(
        self,
        p0: tuple[float, float, float],
        p1: tuple[float, float, float],
        r0: float,
        r1: float | None = None,
        colour: str = "cccccc",
        sides: int = 10,
        kind: int = K_PAINT,
        mult: float = 1.0,
        cap0: bool = True,
        cap1: bool = True,
    ):
        if r1 is None:
            r1 = r0
        a = np.array(p0, float)
        b = np.array(p1, float)
        d = b - a
        L = float(np.linalg.norm(d))
        if L < 1e-6:
            return
        t = d / L
        ref = np.array([1.0, 0.0, 0.0]) if abs(t[1]) > 0.92 else np.array([0.0, 1.0, 0.0])
        u = np.cross(t, ref)
        u /= np.linalg.norm(u)
        w = np.cross(t, u)
        col = self._c(colour, mult)
        base = len(self.pos)
        for k in range(sides):
            ang = k * math.tau / sides
            ca, sa = math.cos(ang), math.sin(ang)
            n = u * ca + w * sa
            self.v(a + n * r0, n, col, (k / sides, 0.0), kind)
            self.v(b + n * r1, n, col, (k / sides, L), kind)
        for k in range(sides):
            k2 = (k + 1) % sides
            i0, i1 = base + 2 * k, base + 2 * k + 1
            j0, j1 = base + 2 * k2, base + 2 * k2 + 1
            self.idx.extend((i0, j0, j1, i0, j1, i1))
        if cap0 and r0 > 1e-5:
            c0 = self.v(a, -t, self._c(colour, mult * 0.88), (0.0, 0.0), kind)
            ring0 = [self.v(a + (u * math.cos(k * math.tau / sides) + w * math.sin(k * math.tau / sides)) * r0, -t, self._c(colour, mult * 0.88), (0.0, 0.0), kind) for k in range(sides)]
            for k in range(sides):
                self.idx.extend((c0, ring0[(k + 1) % sides], ring0[k]))
        if cap1 and r1 > 1e-5:
            c1 = self.v(b, t, self._c(colour, mult * 1.05), (0.0, 0.0), kind)
            ring1 = [self.v(b + (u * math.cos(k * math.tau / sides) + w * math.sin(k * math.tau / sides)) * r1, t, self._c(colour, mult * 1.05), (0.0, 0.0), kind) for k in range(sides)]
            for k in range(sides):
                self.idx.extend((c1, ring1[k], ring1[(k + 1) % sides]))

    def tube(
        self,
        pts: list[tuple[float, float, float]],
        radius: float | list[float],
        colour: str,
        sides: int = 12,
        kind: int = K_PAINT,
        mult: float = 1.0,
        alpha: float = 1.0,
        open_ends: bool = False,
        collar_every: int = 0,
        collar_colour: str | None = None,
    ):
        P = [np.array(p, float) for p in pts]
        npts = len(P)
        if npts < 2:
            return
        # Parallel-transport Frenet frames to prevent twisting on helical slides!
        t0 = P[1] - P[0]
        t0 /= max(1e-9, float(np.linalg.norm(t0)))
        ref = np.array([1.0, 0.0, 0.0]) if abs(t0[1]) > 0.9 else np.array([0.0, 1.0, 0.0])
        u = np.cross(t0, ref)
        u /= np.linalg.norm(u)
        w = np.cross(t0, u)
        frames = [(t0, u, w)]
        for i in range(1, npts):
            if i < npts - 1:
                ti = P[i + 1] - P[i - 1]
            else:
                ti = P[i] - P[i - 1]
            ti /= max(1e-9, float(np.linalg.norm(ti)))
            t_prev, u_prev, _ = frames[-1]
            axis = np.cross(t_prev, ti)
            sin_a = float(np.linalg.norm(axis))
            cos_a = float(np.clip(np.dot(t_prev, ti), -1.0, 1.0))
            if sin_a > 1e-6:
                axis /= sin_a
                ang = math.atan2(sin_a, cos_a)
                # Rodrigues rotation of u_prev around axis by ang
                ui = (
                    u_prev * math.cos(ang)
                    + np.cross(axis, u_prev) * math.sin(ang)
                    + axis * np.dot(axis, u_prev) * (1.0 - math.cos(ang))
                )
            else:
                ui = u_prev
            ui = ui - ti * np.dot(ui, ti)
            ui /= max(1e-9, float(np.linalg.norm(ui)))
            wi = np.cross(ti, ui)
            frames.append((ti, ui, wi))

        base = len(self.pos)
        col = self._c(colour, mult, alpha)
        for i, p in enumerate(P):
            ti, ui, wi = frames[i]
            rr = radius[i] if isinstance(radius, (list, tuple)) else radius
            for k in range(sides):
                ang = k * math.tau / sides
                n = ui * math.cos(ang) + wi * math.sin(ang)
                self.v(p + n * rr, n, col, (k / sides, i / max(1, npts - 1)), kind)
        for i in range(npts - 1):
            for k in range(sides):
                k2 = (k + 1) % sides
                a = base + i * sides + k
                b = base + i * sides + k2
                c = base + (i + 1) * sides + k2
                d = base + (i + 1) * sides + k
                self.idx.extend((a, b, c, a, c, d))

        if collar_every > 0:
            cc = collar_colour or colour
            for i in range(collar_every, npts - 1, collar_every):
                ti, ui, wi = frames[i]
                rr = (radius[i] if isinstance(radius, (list, tuple)) else radius)
                self.cylinder(
                    tuple(P[i] - ti * 0.045),
                    tuple(P[i] + ti * 0.045),
                    rr + 0.045,
                    rr + 0.045,
                    cc,
                    sides=sides,
                    kind=kind,
                    mult=mult * 0.92,
                )

    def sphere(
        self,
        center: tuple[float, float, float],
        rx: float,
        ry: float | None = None,
        rz: float | None = None,
        colour: str = "ffffff",
        segs: int = 10,
        rings: int = 6,
        kind: int = K_PAINT,
        mult: float = 1.0,
        uv_glow: float = 0.0,
    ):
        if ry is None:
            ry = rx
        if rz is None:
            rz = rx
        cx, cy, cz = center
        col = self._c(colour, mult)
        base = len(self.pos)
        for j in range(rings + 1):
            phi = -math.pi * 0.5 + math.pi * j / rings
            cp, sp = math.cos(phi), math.sin(phi)
            for i in range(segs):
                th = i * math.tau / segs
                nx, ny, nz = cp * math.cos(th), sp, cp * math.sin(th)
                self.v((cx + nx * rx, cy + ny * ry, cz + nz * rz), (nx, ny, nz), col, (uv_glow, 0.0), kind)
        for j in range(rings):
            for i in range(segs):
                i2 = (i + 1) % segs
                a = base + j * segs + i
                b = base + j * segs + i2
                c = base + (j + 1) * segs + i2
                d = base + (j + 1) * segs + i
                self.idx.extend((a, c, b, a, d, c))

    def pyramid_canopy(
        self,
        center: tuple[float, float, float],
        w: float,
        d: float,
        eave_y: float,
        peak_y: float,
        colour: str,
        yaw: float = 0.0,
        scallop: float = 0.14,
        segs: int = 4,
    ):
        """Tensioned square/rectangular hip shade sail with realistic subtle upward curve & scalloped edges."""
        cx, cy, cz = center
        hw, hd = w * 0.5, d * 0.5
        cyw, syw = math.cos(yaw), math.sin(yaw)

        def xf(lx, ly, lz):
            return (cx + lx * cyw + lz * syw, cy + ly, cz - lx * syw + lz * cyw)

        peak = xf(0.0, peak_y, 0.0)
        corners = [(-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)]
        for side in range(4):
            a = corners[side]
            b = corners[(side + 1) % 4]
            # inward normal for scallop catenary
            ex, ez = b[0] - a[0], b[1] - a[1]
            elen = math.hypot(ex, ez)
            ix, iz = -ez / elen, ex / elen
            # ensure points inward toward (0,0)
            mx, mz = (a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5
            if ix * (-mx) + iz * (-mz) < 0:
                ix, iz = -ix, -iz
            edge_pts = []
            for k in range(segs + 1):
                t = k / segs
                s = 4.0 * t * (1.0 - t)
                px = a[0] + ex * t + ix * scallop * s
                pz = a[1] + ez * t + iz * scallop * s
                py = eave_y + 0.06 * s
                edge_pts.append(xf(px, py, pz))
            shade = (1.03, 0.96, 0.90, 0.98)[side]
            for k in range(segs):
                self.tri(peak, edge_pts[k + 1], edge_pts[k], colour, mult=shade)

    def flat_poly(
        self,
        poly: Polygon,
        y_fn,
        colour: str,
        kind: int = K_PAINT,
        skirt_depth: float = 0.85,
        skirt_colour: str | None = None,
        uv_scale: float = 1.0,
        stripe: bool = False,
    ):
        """Triangulate any Shapely Polygon (with optional holes) and extrude a clean grounding skirt."""
        if poly.is_empty or poly.area < 0.05:
            return
        tris = constrained_delaunay_triangles(poly)
        geoms = getattr(tris, "geoms", [tris])
        for g in geoms:
            if not isinstance(g, Polygon) or g.area < 1e-5:
                continue
            coords = list(g.exterior.coords)[:-1]
            if len(coords) != 3:
                continue
            pts3 = [(x, y_fn(x, z), z) for x, z in coords]
            # Ensure upward normal (+Y)
            p0, p1, p2 = np.array(pts3[0]), np.array(pts3[1]), np.array(pts3[2])
            if np.cross(p1 - p0, p2 - p0)[1] < 0:
                pts3 = [pts3[0], pts3[2], pts3[1]]
            c_use = colour
            mult = 1.0
            if stripe:
                mx = (pts3[0][0] + pts3[1][0] + pts3[2][0]) / 3.0
                c_use = COL["turf_a"] if (int(math.floor(mx / 2.2)) % 2 == 0) else COL["turf_b"]
            uvs = tuple((p[0] * uv_scale, p[2] * uv_scale) for p in pts3)
            self.tri(pts3[0], pts3[1], pts3[2], c_use, mult=mult, kind=kind, uvs=uvs)
        if skirt_depth > 0.0:
            sc = skirt_colour or colour
            ring = list(poly.exterior.coords)
            # Ensure CCW in (x, z) so outward wall faces outward
            if poly.exterior.is_ccw:
                ring = list(reversed(ring))
            for i in range(len(ring) - 1):
                x0, z0 = ring[i]
                x1, z1 = ring[i + 1]
                y0 = y_fn(x0, z0)
                y1 = y_fn(x1, z1)
                self.quad(
                    (x0, y0, z0),
                    (x1, y1, z1),
                    (x1, y1 - skirt_depth, z1),
                    (x0, y0 - skirt_depth, z0),
                    sc,
                    mult=0.84,
                    kind=K_CONCRETE if sc == COL["curb"] else kind,
                )

    def to_glb_entry(self) -> dict:
        return {
            "name": self.name,
            "material": self.material_idx,
            "pos": np.array(self.pos, dtype=np.float32),
            "nrm": np.array(self.nrm, dtype=np.float32),
            "col": np.array(self.col, dtype=np.float32),
            "uv": np.array(self.uv, dtype=np.float32),
            "uv2": np.array(self.uv2, dtype=np.float32),
            "idx": np.array(self.idx, dtype=np.uint32),
        }


def write_glb(path: Path, entries: list[dict], materials: list[dict]) -> int:
    """Write a clean, valid multi-material glTF 2.0 binary (.glb)."""
    bin_ = bytearray()
    views, accs, gmeshes, nodes = [], [], [], []

    def _pad(b: bytes, c: bytes = b"\0") -> bytes:
        return b + c * ((4 - len(b) % 4) % 4)

    def add(arr: np.ndarray, target: int, comp: int, typ: str, minmax: bool = False) -> int:
        a = np.ascontiguousarray(arr)
        off = len(bin_)
        bin_.extend(_pad(a.tobytes()))
        views.append({"buffer": 0, "byteOffset": off, "byteLength": a.nbytes, "target": target})
        acc = {"bufferView": len(views) - 1, "componentType": comp, "count": int(a.shape[0]), "type": typ}
        if minmax:
            acc["min"] = a.min(0).astype(float).tolist()
            acc["max"] = a.max(0).astype(float).tolist()
        accs.append(acc)
        return len(accs) - 1

    for e in entries:
        if len(e["idx"]) == 0:
            continue
        attrs = {
            "POSITION": add(e["pos"], 34962, 5126, "VEC3", True),
            "NORMAL": add(e["nrm"], 34962, 5126, "VEC3"),
            "COLOR_0": add(e["col"], 34962, 5126, "VEC4"),
            "TEXCOORD_0": add(e["uv"], 34962, 5126, "VEC2"),
            "TEXCOORD_1": add(e["uv2"], 34962, 5126, "VEC2"),
        }
        prim = {
            "attributes": attrs,
            "indices": add(e["idx"], 34963, 5125, "SCALAR"),
            "mode": 4,
            "material": int(e.get("material", 0)),
        }
        gmeshes.append({"name": e["name"], "primitives": [prim]})
        nodes.append({"name": e["name"], "mesh": len(gmeshes) - 1})

    doc = {
        "asset": {"version": "2.0", "generator": "swamp-rabbit-surfers cleveland_play_build.py"},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": gmeshes,
        "materials": materials,
        "accessors": accs,
        "bufferViews": views,
        "buffers": [{"byteLength": len(bin_)}],
    }
    js = _pad(json.dumps(doc, separators=(",", ":")).encode("utf-8"), b" ")
    bb = bytes(bin_)
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(bb))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(bb), 0x004E4942) + bb
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(out)
    return len(out)


# ---------------------------------------------------------------------------
# 3D Block Vector Font (for crisp embossed "GVL" & "CLEVELAND PARK" tower signage)
# Each glyph is a list of (x0, y0, x1, y1) strokes in unit box [0..1] x [0..1].
# ---------------------------------------------------------------------------
GLYPHS: dict[str, list[tuple[float, float, float, float]]] = {
    "G": [
        (0.15, 0.0, 0.85, 0.0), (0.15, 1.0, 0.85, 1.0),
        (0.15, 0.0, 0.15, 1.0), (0.85, 0.0, 0.85, 0.48),
        (0.50, 0.48, 0.85, 0.48),
    ],
    "V": [(0.08, 1.0, 0.50, 0.0), (0.50, 0.0, 0.92, 1.0)],
    "L": [(0.15, 0.0, 0.15, 1.0), (0.15, 0.0, 0.88, 0.0)],
    "C": [(0.15, 0.0, 0.85, 0.0), (0.15, 1.0, 0.85, 1.0), (0.15, 0.0, 0.15, 1.0)],
    "E": [(0.15, 0.0, 0.15, 1.0), (0.15, 1.0, 0.85, 1.0), (0.15, 0.52, 0.72, 0.52), (0.15, 0.0, 0.85, 0.0)],
    "A": [(0.10, 0.0, 0.50, 1.0), (0.50, 1.0, 0.90, 0.0), (0.26, 0.36, 0.74, 0.36)],
    "N": [(0.15, 0.0, 0.15, 1.0), (0.15, 1.0, 0.85, 0.0), (0.85, 0.0, 0.85, 1.0)],
    "D": [(0.15, 0.0, 0.15, 1.0), (0.15, 1.0, 0.68, 1.0), (0.68, 1.0, 0.88, 0.75), (0.88, 0.75, 0.88, 0.25), (0.88, 0.25, 0.68, 0.0), (0.68, 0.0, 0.15, 0.0)],
    "P": [(0.15, 0.0, 0.15, 1.0), (0.15, 1.0, 0.80, 1.0), (0.80, 1.0, 0.85, 0.55), (0.85, 0.55, 0.15, 0.55)],
    "R": [(0.15, 0.0, 0.15, 1.0), (0.15, 1.0, 0.80, 1.0), (0.80, 1.0, 0.85, 0.55), (0.85, 0.55, 0.15, 0.55), (0.52, 0.55, 0.86, 0.0)],
    "K": [(0.15, 0.0, 0.15, 1.0), (0.85, 1.0, 0.18, 0.48), (0.35, 0.60, 0.86, 0.0)],
    " ": [],
}


def add_sign_text(
    mb: MeshBuilder,
    text: str,
    origin: tuple[float, float, float],
    right: tuple[float, float, float],
    normal: tuple[float, float, float],
    width: float,
    height: float,
    stroke: float,
    depth: float,
    colour: str,
):
    """Add crisp 3D embossed lettering centered at `origin` along `right` and +Y, extruded along `normal`."""
    O = np.array(origin, float)
    R = np.array(right, float)
    R /= np.linalg.norm(R)
    N = np.array(normal, float)
    N /= np.linalg.norm(N)
    U = np.array([0.0, 1.0, 0.0], float)

    nchars = len(text)
    if nchars == 0:
        return
    step = width / nchars
    cw = step * 0.78
    for idx, ch in enumerate(text):
        strokes = GLYPHS.get(ch.upper(), [])
        x_base = -width * 0.5 + (idx + 0.5) * step - cw * 0.5
        for x0, y0, x1, y1 in strokes:
            p0 = O + R * (x_base + x0 * cw) + U * ((y0 - 0.5) * height) + N * (depth * 0.5)
            p1 = O + R * (x_base + x1 * cw) + U * ((y1 - 0.5) * height) + N * (depth * 0.5)
            d = p1 - p0
            L = float(np.linalg.norm(d))
            if L < 1e-4:
                continue
            t = d / L
            s = np.cross(N, t)
            s /= max(1e-9, float(np.linalg.norm(s)))
            hs = stroke * 0.5
            hd = depth * 0.5
            # Extend stroke ends slightly for tight corners
            q0 = p0 - t * hs * 0.65
            q1 = p1 + t * hs * 0.65
            # Front face (+N)
            f0, f1 = q0 - s * hs + N * hd, q1 - s * hs + N * hd
            f2, f3 = q1 + s * hs + N * hd, q0 + s * hs + N * hd
            b0, b1 = q0 - s * hs - N * hd, q1 - s * hs - N * hd
            b2, b3 = q1 + s * hs - N * hd, q0 + s * hs - N * hd
            mb.quad(f0, f1, f2, f3, colour, mult=1.06)
            mb.quad(b0, f0, f1, b1, colour, mult=0.88)
            mb.quad(b2, f2, f3, b3, colour, mult=0.88)
            mb.quad(b0, b3, f3, f0, colour, mult=0.92)
            mb.quad(f1, f2, b2, b1, colour, mult=0.92)


# ---------------------------------------------------------------------------
# 1. GROUNDS BUILDER (cleveland_play_grounds.glb — park_grounds.gdshader)
# ---------------------------------------------------------------------------
def build_grounds(terrain: GEO.TerrainSampler, plan_out: dict) -> tuple[list[dict], list[dict]]:
    near = MeshBuilder("cp_grounds", 0, linear_color=False)
    far = MeshBuilder("cp_grounds_far", 0, linear_color=False)
    rng = random.Random(20261022)

    def gy(lx: float, lz: float) -> float:
        return terrain.height_local(lx, lz) - BASE_Y

    y_sw = GEO.PAD_Y["play_sw"] - BASE_Y          # 0.00
    y_plaza = GEO.PAD_Y["plaza_center"] - BASE_Y  # +0.30
    y_ne = GEO.PAD_Y["play_ne"] - BASE_Y          # +0.38

    sw_outer = Polygon(GEO.sw_lobe_poly())
    sw_turf = Polygon(GEO.sw_turf_poly()).intersection(sw_outer.buffer(-0.28))
    sw_mulch = sw_outer.buffer(-0.26).difference(sw_turf)
    ne_outer = Polygon(GEO.ne_lobe_poly())
    ne_turf = ne_outer.buffer(-0.26)
    plaza_poly = Polygon(GEO.center_plaza_poly())

    # Curvilinear white concrete border curbs around both play lobes
    def add_curb(mb: MeshBuilder, outer: Polygon, base_y: float, step_skip: int = 1):
        ring = list(outer.exterior.coords)[::step_skip]
        if ring[-1] != ring[0]:
            ring.append(ring[0])
        inner_ring = list(outer.buffer(-0.26).exterior.coords)
        # Build ribbon along outer boundary
        if outer.exterior.is_ccw:
            ring = list(reversed(ring))
        for i in range(len(ring) - 1):
            x0, z0 = ring[i]
            x1, z1 = ring[i + 1]
            dx, dz = x1 - x0, z1 - z0
            L = math.hypot(dx, dz)
            if L < 0.05:
                continue
            # inward normal
            ix, iz = -dz / L, dx / L
            # verify inward using centroid
            c = outer.centroid
            if ix * (c.x - x0) + iz * (c.y - z0) < 0:
                ix, iz = -ix, -iz
            w = 0.28
            top = base_y + 0.075
            bot = base_y - 0.85
            p0o, p1o = (x0, top, z0), (x1, top, z1)
            p0i, p1i = (x0 + ix * w, top, z0 + iz * w), (x1 + ix * w, top, z1 + iz * w)
            mb.quad(p0o, p1o, p1i, p0i, COL["curb"], mult=1.02, kind=K_CONCRETE)
            mb.quad(p0o, (x0, bot, z0), (x1, bot, z1), p1o, COL["curb"], mult=0.84, kind=K_CONCRETE)
            mb.quad(p1i, (x1 + ix * w, base_y - 0.1, z1 + iz * w), (x0 + ix * w, base_y - 0.1, z0 + iz * w), p0i, COL["curb"], mult=0.88, kind=K_CONCRETE)

    for mb, sk in ((near, 1), (far, 2)):
        # SW Big-Kid Turf & Ninja Wood-Fiber Mulch
        mb.flat_poly(sw_turf, lambda x, z: y_sw + 0.045, COL["turf_a"], K_PAINT, skirt_depth=0.0, stripe=True)
        for part in (sw_mulch.geoms if hasattr(sw_mulch, "geoms") else [sw_mulch]):
            if isinstance(part, Polygon) and part.area > 0.2:
                mb.flat_poly(part, lambda x, z: y_sw + 0.035, COL["mulch"], K_MULCH, skirt_depth=0.0)
        add_curb(mb, sw_outer, y_sw, sk)
        # Curving divider curb between turf and mulch inside SW lobe
        # NE Ages 2-5 Turf
        mb.flat_poly(ne_turf, lambda x, z: y_ne + 0.045, COL["turf_a"], K_PAINT, skirt_depth=0.0, stripe=True)
        add_curb(mb, ne_outer, y_ne, sk)
        # Center Gathering Plaza concrete pad
        mb.flat_poly(plaza_poly, lambda x, z: y_plaza + 0.055, COL["concrete"], K_CONCRETE, skirt_depth=0.80, skirt_colour=COL["curb"], uv_scale=1.0)

    # Low stacked-stone retaining / seat walls along the NW side of both play lobes (verified in photos!)
    def add_stone_wall(mb: MeshBuilder, pts: list[tuple[float, float]], base_y: float, height: float = 0.56, thick: float = 0.48, record_col: bool = False):
        for i in range(len(pts) - 1):
            x0, z0 = pts[i]
            x1, z1 = pts[i + 1]
            L = math.hypot(x1 - x0, z1 - z0)
            if L < 0.2:
                continue
            yaw = math.atan2(-(z1 - z0), x1 - x0)
            cx, cz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
            # Stacked stone body (extends 0.35 m below pad for solid grounding)
            mb.box((cx, base_y + (height - 0.35) * 0.5, cz), (L + 0.08, height + 0.35, thick), COL["stone_a"], yaw=yaw, kind=K_STONE)
            # Chamfered limestone coping cap (seat top!)
            mb.box((cx, base_y + height + 0.04, cz), (L + 0.14, 0.09, thick + 0.08), COL["stone_cap"], yaw=yaw, kind=K_STONE, mult=1.04)
            if record_col:
                plan_out["colliders"].append({
                    "kind": "box",
                    "name": f"stone_wall_{len(plan_out['colliders'])}",
                    "pos": [round(cx, 3), round(base_y + height * 0.5, 3), round(cz, 3)],
                    "size": [round(L + 0.1, 3), round(height + 0.08, 3), round(thick + 0.08, 3)],
                    "yaw": round(yaw, 5),
                })

    sw_wall_pts = [(-44.0, -11.4), (-34.5, -12.3), (-20.0, -12.2), (-4.0, -12.1)]
    ne_wall_pts = [(15.2, -12.7), (30.0, -12.7), (45.0, -12.7), (54.2, -12.6)]
    add_stone_wall(near, sw_wall_pts, y_sw, 0.56, 0.48, record_col=True)
    add_stone_wall(near, ne_wall_pts, y_ne, 0.52, 0.48, record_col=True)
    add_stone_wall(far, sw_wall_pts, y_sw, 0.56, 0.48, record_col=False)
    add_stone_wall(far, ne_wall_pts, y_ne, 0.52, 0.48, record_col=False)

    # Center Plaza circular stone planter bed (with mulch & native ornamental grasses)
    pl_cx, pl_cz = 5.8, -10.5
    planter_r = 1.75
    sides_p = 18
    for i in range(sides_p):
        a0 = i * math.tau / sides_p
        a1 = (i + 1) * math.tau / sides_p
        p0 = (pl_cx + planter_r * math.cos(a0), pl_cz + planter_r * math.sin(a0))
        p1 = (pl_cx + planter_r * math.cos(a1), pl_cz + planter_r * math.sin(a1))
        add_stone_wall(near, [p0, p1], y_plaza + 0.04, 0.46, 0.34, record_col=False)
    plan_out["colliders"].append({
        "kind": "cylinder",
        "name": "center_plaza_planter",
        "pos": [pl_cx, round(y_plaza + 0.28, 3), pl_cz],
        "radius": round(planter_r + 0.2, 3),
        "height": 0.56,
    })
    near.flat_poly(Point(pl_cx, pl_cz).buffer(planter_r - 0.14, 16), lambda x, z: y_plaza + 0.40, COL["mulch"], K_MULCH, skirt_depth=0.0)

    # Concrete walkways: NW main promenade + SW & NE Swamp Rabbit Trail connectors + Bike parking pad
    def add_walk_ribbon(mb: MeshBuilder, pts: list[tuple[float, float]], width: float, lift: float = 0.055):
        line = LineString(pts)
        # Subdivide every ~2.5 m so it follows terrain smoothly
        L = line.length
        nseg = max(2, int(math.ceil(L / 2.5)))
        sp = [line.interpolate(L * i / nseg) for i in range(nseg + 1)]
        hw = width * 0.5
        left_pts, right_pts = [], []
        for i, p in enumerate(sp):
            p_prev = sp[max(0, i - 1)]
            p_next = sp[min(nseg, i + 1)]
            tx, tz = p_next.x - p_prev.x, p_next.y - p_prev.y
            tl = math.hypot(tx, tz) or 1.0
            nx, nz = -tz / tl, tx / tl
            left_pts.append((p.x + nx * hw, p.y + nz * hw))
            right_pts.append((p.x - nx * hw, p.y - nz * hw))
        dist = 0.0
        for i in range(nseg):
            lx0, lz0 = left_pts[i]
            rx0, rz0 = right_pts[i]
            lx1, lz1 = left_pts[i + 1]
            rx1, rz1 = right_pts[i + 1]
            seg_l = math.hypot(sp[i + 1].x - sp[i].x, sp[i + 1].y - sp[i].y)
            y_l0, y_r0 = gy(lx0, lz0) + lift, gy(rx0, rz0) + lift
            y_l1, y_r1 = gy(lx1, lz1) + lift, gy(rx1, rz1) + lift
            uvs = ((dist, 0.0), (dist + seg_l, 0.0), (dist + seg_l, width), (dist, width))
            mb.quad((lx0, y_l0, lz0), (lx1, y_l1, lz1), (rx1, y_r1, rz1), (rx0, y_r0, rz0), COL["concrete"], kind=K_CONCRETE, uvs=uvs)
            # Thin downward side lips so edges never float on ungraded terrain
            mb.quad((lx1, y_l1, lz1), (lx0, y_l0, lz0), (lx0, y_l0 - 0.35, lz0), (lx1, y_l1 - 0.35, lz1), COL["curb"], mult=0.82, kind=K_CONCRETE)
            mb.quad((rx0, y_r0, rz0), (rx1, y_r1, rz1), (rx1, y_r1 - 0.35, rz1), (rx0, y_r0 - 0.35, rz0), COL["curb"], mult=0.82, kind=K_CONCRETE)
            dist += seg_l

    nw_walk = [(-63.5, -8.5), (-58.0, -12.6), (-45.0, -14.0), (-20.0, -14.0), (5.8, -14.0), (35.0, -14.2), (58.0, -14.0), (65.0, -8.2)]
    sw_conn = [(-60.2, 2.5), (-54.0, 2.5), (-50.0, 1.5)]
    sw_trail_conn = [(-63.0, 8.8), (-61.0, 15.0), (-58.5, 22.0), (-56.5, 26.8)]
    ne_conn = [(56.5, -2.0), (60.5, 0.5), (62.5, 1.3)]
    ne_trail_conn = [(64.5, 8.6), (60.5, 14.5), (54.0, 19.5), (46.0, 22.5)]
    for path, w in (
        (nw_walk, 2.5),
        (sw_conn, 2.4),
        (sw_trail_conn, 2.8),
        (ne_conn, 2.4),
        (ne_trail_conn, 2.8),
    ):
        add_walk_ribbon(near, path, w)
        add_walk_ribbon(far, path, w)

    # Bike parking concrete apron near NE trail connector
    bike_pad = Polygon([(53.5, 11.2), (61.5, 11.2), (61.5, 15.4), (53.5, 15.4)])
    near.flat_poly(bike_pad, lambda x, z: gy(x, z) + 0.055, COL["concrete"], K_CONCRETE, skirt_depth=0.45, skirt_colour=COL["curb"])

    # Wooden Post-and-Rail Fence along NW promenade (verified in Vimeo poster, shade_canopy, ninja_climb!)
    # Runs at lz = -15.45 (cleanly between NW walk and Cleveland Park Dr + red maples), with openings at Center Plaza & shelter entries.
    fence_runs = [
        [(-56.5, -14.6), (-45.0, -15.4), (-22.0, -15.4), (-2.2, -15.3)],
        [(13.8, -15.3), (34.0, -15.5), (56.5, -15.3)],
    ]
    for run in fence_runs:
        line = LineString(run)
        L = line.length
        nposts = max(2, int(round(L / 2.6)))
        pts_f = [line.interpolate(L * i / nposts) for i in range(nposts + 1)]
        for i, p in enumerate(pts_f):
            py = gy(p.x, p.y)
            near.box((p.x, py + 0.52, p.y), (0.14, 1.18, 0.14), COL["cedar_dark"], kind=K_WOOD)
            if i < nposts:
                q = pts_f[i + 1]
                qy = gy(q.x, q.y)
                sl = math.hypot(q.x - p.x, q.y - p.y)
                yaw = math.atan2(-(q.y - p.y), q.x - p.x)
                mx, my, mz = (p.x + q.x) * 0.5, (py + qy) * 0.5, (p.y + q.y) * 0.5
                for ry in (0.48, 0.90):
                    near.box((mx, my + ry, mz), (sl + 0.06, 0.11, 0.055), COL["cedar"], yaw=yaw, kind=K_WOOD)
                    far.box((mx, my + ry, mz), (sl + 0.06, 0.11, 0.055), COL["cedar"], yaw=yaw, kind=K_WOOD)
        # Compact fence run colliders
        for i in range(len(run) - 1):
            x0, z0 = run[i]
            x1, z1 = run[i + 1]
            Lseg = math.hypot(x1 - x0, z1 - z0)
            yaw = math.atan2(-(z1 - z0), x1 - x0)
            mx, mz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
            plan_out["colliders"].append({
                "kind": "box",
                "name": f"fence_{len(plan_out['colliders'])}",
                "pos": [round(mx, 3), round(gy(mx, mz) + 0.55, 3), round(mz, 3)],
                "size": [round(Lseg, 3), 1.10, 0.22],
                "yaw": round(yaw, 5),
            })

    # Native landscaping beds, accent granite boulders, and wind-swaying native grass/flower tufts ("C", "D" in MKSK plan)
    def add_boulder(mb: MeshBuilder, lx: float, lz: float, rx: float, ry: float, rz: float, yaw: float, seed: int, collide: bool = True):
        by = gy(lx, lz) - 0.12
        r = random.Random(seed)
        c_hex = COL["boulder_a"] if seed % 2 == 0 else COL["boulder_b"]
        # Perturbed icosphere/dodecahedron look using low-seg faceted ellipsoid
        segs, rings = 7, 4
        base = len(mb.pos)
        cyw, syw = math.cos(yaw), math.sin(yaw)
        pts_grid = []
        for j in range(rings + 1):
            phi = -math.pi * 0.5 + math.pi * j / rings
            row = []
            for i in range(segs):
                th = i * math.tau / segs
                jitter = 1.0 + (r.uniform(-0.14, 0.16) if 0 < j < rings else 0.0)
                vx = math.cos(phi) * math.cos(th) * rx * jitter
                vy = math.sin(phi) * ry * (0.72 if phi < 0 else jitter)
                vz = math.cos(phi) * math.sin(th) * rz * jitter
                wx = lx + vx * cyw + vz * syw
                wz = lz - vx * syw + vz * cyw
                row.append((wx, by + ry * 0.48 + vy, wz))
            pts_grid.append(row)
        for j in range(rings):
            for i in range(segs):
                i2 = (i + 1) % segs
                a, b = pts_grid[j][i], pts_grid[j][i2]
                c, d = pts_grid[j + 1][i2], pts_grid[j + 1][i]
                shade = 0.85 + 0.25 * (j / rings)
                mb.tri(a, c, b, c_hex, mult=shade, kind=K_STONE)
                mb.tri(a, d, c, c_hex, mult=shade, kind=K_STONE)
        if collide and max(rx, rz) >= 0.55:
            plan_out["colliders"].append({
                "kind": "cylinder",
                "name": f"boulder_{seed}",
                "pos": [round(lx, 3), round(by + ry * 0.55, 3), round(lz, 3)],
                "radius": round(max(rx, rz) * 0.88, 3),
                "height": round(ry * 1.0, 3),
            })

    boulder_spots = [
        # SW mulch & boulders pocket ("C" left)
        (-54.5, -5.5, 0.95, 0.62, 0.78, 0.4),
        (-53.0, -4.4, 0.62, 0.45, 0.55, 1.2),
        (-54.8, 7.2, 0.88, 0.58, 0.70, 2.1),
        (-52.5, 9.6, 0.72, 0.48, 0.62, 0.9),
        # SE native beds between play lobes and trail swale ("D")
        (-40.5, 13.4, 0.85, 0.55, 0.68, 0.6),
        (-24.0, 14.2, 0.92, 0.60, 0.74, 1.7),
        (-6.0, 12.2, 0.78, 0.50, 0.65, 2.5),
        (22.5, 7.2, 0.82, 0.52, 0.68, 0.3),
        (46.0, 7.0, 0.90, 0.58, 0.75, 1.5),
        # NE mulch & boulders pocket ("C" right)
        (59.5, -7.8, 0.92, 0.60, 0.75, 0.8),
        (58.4, -6.4, 0.58, 0.42, 0.52, 2.2),
        (60.2, 5.2, 0.84, 0.54, 0.68, 1.1),
    ]
    for idx, (bx, bz, rx, ry, rz, yaw) in enumerate(boulder_spots):
        add_boulder(near, bx, bz, rx, ry, rz, yaw, 300 + idx, collide=True)

    # Native ornamental grass & perennial tufts (radiating arched tapered blades, kind=K_PLANT)
    def add_tuft(mb: MeshBuilder, lx: float, lz: float, h: float, w: float, colour: str, y_override: float | None = None):
        ty = y_override if y_override is not None else gy(lx, lz)
        nblades = 7
        for k in range(nblades):
            a = k * math.tau / nblades + rng.uniform(-0.22, 0.22)
            dx, dz = math.cos(a), math.sin(a)
            sx, sz = -dz, dx
            bh = h * rng.uniform(0.72, 1.12)
            reach = w * rng.uniform(0.38, 0.68)
            bw = 0.065 * rng.uniform(0.8, 1.2)
            m = rng.uniform(0.88, 1.10)
            p0l = (lx + sx * bw, ty - 0.02, lz + sz * bw)
            p0r = (lx - sx * bw, ty - 0.02, lz - sz * bw)
            p1l = (lx + dx * reach * 0.45 + sx * bw * 0.65, ty + bh * 0.58, lz + dz * reach * 0.45 + sz * bw * 0.65)
            p1r = (lx + dx * reach * 0.45 - sx * bw * 0.65, ty + bh * 0.58, lz + dz * reach * 0.45 - sz * bw * 0.65)
            tip = (lx + dx * reach, ty + bh * 0.88, lz + dz * reach)
            mb.quad(p0l, p0r, p1r, p1l, colour, mult=m * 0.88, kind=K_PLANT, uvs=((0.0, 0.0), (0.0, 1.0), (0.55, 1.0), (0.55, 0.0)))
            mb.tri(p1l, p1r, tip, colour, mult=m * 1.06, kind=K_PLANT, uvs=((0.55, 0.0), (0.55, 1.0), (1.0, 0.5)))

    # Center planter native grasses & purple blooms (seen in detail_render.jpg!)
    for i in range(18):
        ang = i * 2.39996
        rad = 0.35 + 1.05 * math.sqrt((i + 0.5) / 18.0)
        tx = pl_cx + rad * math.cos(ang)
        tz = pl_cz + rad * math.sin(ang)
        col = COL["flower_purp"] if i % 4 == 0 else (COL["grass_a"] if i % 2 == 0 else COL["grass_b"])
        add_tuft(near, tx, tz, rng.uniform(0.45, 0.85), rng.uniform(0.45, 0.72), col, y_override=y_plaza + 0.40)

    # Perimeter native planting beds along NW fence & SE swale
    plant_anchors = [
        (-54.0, -7.0), (-53.5, 6.0), (-42.0, 13.0), (-32.0, 13.8), (-22.0, 13.8),
        (-10.0, 12.6), (18.0, 6.4), (28.0, 7.2), (43.0, 6.8), (52.0, 5.8),
        (59.5, -9.2), (59.2, 4.4),
        # NW planted buffer strip ("I" in MKSK plan, along fence)
        (-48.0, -15.9), (-36.0, -15.9), (-24.0, -15.9), (-12.0, -15.9),
        (16.0, -15.9), (28.0, -15.9), (40.0, -15.9), (52.0, -15.9),
    ]
    for px, pz in plant_anchors:
        for _ in range(5):
            qx = px + rng.uniform(-2.6, 2.6)
            qz = pz + rng.uniform(-0.85, 0.85)
            col = COL["flower_purp"] if rng.random() < 0.25 else (COL["grass_a"] if rng.random() < 0.55 else COL["grass_b"])
            add_tuft(near, qx, qz, rng.uniform(0.42, 0.78), rng.uniform(0.45, 0.75), col)

    # Classic Black Park Globe Lampposts (verified in Vimeo poster & shade_canopy.jpg!)
    lamp_spots_local = [
        (-57.5, -13.2), (-44.0, -13.6), (-30.0, -13.6), (-16.0, -13.6),
        (-2.5, -13.6), (13.2, -13.6), (26.0, -13.8), (40.0, -13.8),
        (54.0, -13.6), (60.5, -12.2),
        # Trail-side accent lamps near connectors
        (-57.0, 14.0), (54.0, 15.8),
    ]
    for idx, (lx, lz) in enumerate(lamp_spots_local):
        ly = gy(lx, lz)
        # Fluted cast-iron base + tapered shaft + acorn globe (glows at night via kind=K_LAMP!)
        near.cylinder((lx, ly - 0.15, lz), (lx, ly + 0.55, lz), 0.14, 0.09, COL["lamp_post"], sides=8, kind=K_PAINT)
        near.cylinder((lx, ly + 0.55, lz), (lx, ly + 3.55, lz), 0.068, 0.048, COL["lamp_post"], sides=8, kind=K_PAINT)
        near.cylinder((lx, ly + 3.55, lz), (lx, ly + 3.68, lz), 0.13, 0.09, COL["lamp_post"], sides=8, kind=K_PAINT)
        near.sphere((lx, ly + 3.92, lz), 0.20, 0.24, 0.20, COL["lamp_globe"], segs=10, rings=6, kind=K_LAMP, uv_glow=1.0)
        # Far LOD simplified pole + globe
        far.cylinder((lx, ly - 0.1, lz), (lx, ly + 3.6, lz), 0.07, 0.05, COL["lamp_post"], sides=5, kind=K_PAINT)
        far.sphere((lx, ly + 3.92, lz), 0.21, 0.24, 0.21, COL["lamp_globe"], segs=6, rings=4, kind=K_LAMP, uv_glow=1.0)
        wx, wz = GEO.to_world_xz(lx, lz)
        plan_out["lamps"].append([round(wx, 2), round(BASE_Y + ly + 3.92, 2), round(wz, 2)])
        plan_out["colliders"].append({
            "kind": "cylinder",
            "name": f"lamp_{idx}",
            "pos": [round(lx, 3), round(ly + 1.9, 3), round(lz, 3)],
            "radius": 0.14,
            "height": 3.8,
        })

    mats = [{
        "name": "cp_grounds",
        "doubleSided": True,
        "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0, "roughnessFactor": 0.90},
    }]
    return [near.to_glb_entry(), far.to_glb_entry()], mats


# ---------------------------------------------------------------------------
# 2. HERO PLAYGROUND EQUIPMENT BUILDER (cleveland_play_equip.glb)
# ---------------------------------------------------------------------------
def build_equipment(terrain: GEO.TerrainSampler, plan_out: dict) -> tuple[list[dict], list[dict]]:
    # 4 PBR material buckets (near + far LODs)
    M_GLOSS, M_METAL, M_CANOPY, M_SKYLIGHT = 0, 1, 2, 3
    gloss = MeshBuilder("cp_equip_gloss", M_GLOSS, linear_color=True)
    metal = MeshBuilder("cp_equip_metal", M_METAL, linear_color=True)
    canopy = MeshBuilder("cp_equip_canopy", M_CANOPY, linear_color=True)
    sky = MeshBuilder("cp_equip_skylight", M_SKYLIGHT, linear_color=True)

    gloss_far = MeshBuilder("cp_equip_gloss_far", M_GLOSS, linear_color=True)
    canopy_far = MeshBuilder("cp_equip_canopy_far", M_CANOPY, linear_color=True)

    y_sw = GEO.PAD_Y["play_sw"] - BASE_Y + 0.045         # turf top in SW lobe (0.045)
    y_sw_m = GEO.PAD_Y["play_sw"] - BASE_Y + 0.035       # mulch top in SW lobe (0.035)
    y_plaza = GEO.PAD_Y["plaza_center"] - BASE_Y + 0.055 # center plaza top (+0.355)
    y_ne = GEO.PAD_Y["play_ne"] - BASE_Y + 0.045         # turf top in NE lobe (+0.425)

    def gy(lx: float, lz: float) -> float:
        return terrain.height_local(lx, lz) - BASE_Y

    def add_box_col(name: str, pos, size, yaw: float = 0.0):
        plan_out["colliders"].append({
            "kind": "box",
            "name": name,
            "pos": [round(float(pos[0]), 3), round(float(pos[1]), 3), round(float(pos[2]), 3)],
            "size": [round(float(size[0]), 3), round(float(size[1]), 3), round(float(size[2]), 3)],
            "yaw": round(float(yaw), 5),
        })

    def add_cyl_col(name: str, pos, radius: float, height: float):
        plan_out["colliders"].append({
            "kind": "cylinder",
            "name": name,
            "pos": [round(float(pos[0]), 3), round(float(pos[1]), 3), round(float(pos[2]), 3)],
            "radius": round(float(radius), 3),
            "height": round(float(height), 3),
        })

    def add_seat(lx: float, ly: float, lz: float, local_yaw: float):
        wx, wz = GEO.to_world_xz(lx, lz)
        plan_out["seats"].append([round(wx, 2), round(BASE_Y + ly, 2), round(wz, 2), round(GEO.YAW + local_yaw, 4)])

    # =========================================================================
    # A. THE 27-FOOT (8.23 m) ACCESSIBLE PLAY TOWER (SW Big-Kid Centerpiece)
    # =========================================================================
    tx, tz = -26.8, -3.6
    ty = y_sw
    TH = 8.23  # 27.0 feet!
    tw = 3.30  # 3.3 m x 3.3 m structural footprint
    htw = tw * 0.5

    # 4 Main structural corner columns (dark espresso bronze, 0 -> 8.23 m)
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            px, pz = tx + sx * htw, tz + sz * htw
            gloss.cylinder((px, ty - 0.15, pz), (px, ty + TH, pz), 0.115, 0.115, COL["bronze_dark"], sides=10)
            gloss_far.cylinder((px, ty - 0.1, pz), (px, ty + TH, pz), 0.13, 0.13, COL["bronze_dark"], sides=6)

    # Internal decks (lower transfer 1.65m, mid 3.25m, signage 4.65m, upper slide launch 6.05m, roof cap 8.23m)
    for dy, thick, c_hex in (
        (1.65, 0.14, COL["charcoal"]),
        (3.22, 0.14, COL["bronze_dark"]),
        (4.62, 0.12, COL["bronze_dark"]),
        (5.95, 0.14, COL["bronze_dark"]),
        (TH - 0.08, 0.16, COL["bronze_dark"]),
    ):
        gloss.box((tx, ty + dy, tz), (tw + 0.16, thick, tw + 0.16), c_hex)
    # Cream accent horizontal trim rails framing the signature signage zone (3.22m & 5.95m — verified in tower.jpg!)
    for dy in (3.24, 5.92):
        for sz in (-1.0, 1.0):
            gloss.cylinder((tx - htw - 0.06, ty + dy, tz + sz * (htw + 0.05)), (tx + htw + 0.06, ty + dy, tz + sz * (htw + 0.05)), 0.065, 0.065, COL["cream"], sides=8)
        for sx in (-1.0, 1.0):
            gloss.cylinder((tx + sx * (htw + 0.05), ty + dy, tz - htw - 0.06), (tx + sx * (htw + 0.05), ty + dy, tz + htw + 0.06), 0.065, 0.065, COL["cream"], sides=8)

    # Middle tier (y = 3.28 .. 5.88 m): Warm bronze perforated mesh enclosure + bold 3D GVL & CLEVELAND PARK signage!
    mid_y = ty + 4.58
    mid_h = 2.52
    for face_dir, axis_r, label_lines in (
        ((0, 0, 1), (1, 0, 0), [("GVL", 0.0, 2.55, 1.48, 0.28)]),                           # +Z (SE, facing Swamp Rabbit Trail!)
        ((1, 0, 0), (0, 0, -1), [("GVL", 0.0, 2.55, 1.48, 0.28)]),                          # +X (NE, facing swings & NE cyclists!)
        ((-1, 0, 0), (0, 0, 1), [("CLEVELAND", 0.44, 3.02, 0.62, 0.095), ("PARK", -0.44, 1.78, 0.70, 0.135)]),  # -X (SW, facing Zoo!)
        ((0, 0, -1), (-1, 0, 0), [("CLEVELAND", 0.44, 3.02, 0.62, 0.095), ("PARK", -0.44, 1.78, 0.70, 0.135)]), # -Z (NW, facing Cleveland Park Dr!)
    ):
        nx, _, nz = face_dir
        px = tx + nx * (htw + 0.02)
        pz = tz + nz * (htw + 0.02)
        panel_w = tw - 0.14
        # Bronze mesh panel (both near & far)
        if abs(nz) > 0.5:
            gloss.box((px, mid_y, pz), (panel_w, mid_h, 0.06), COL["bronze_mesh"])
            gloss_far.box((px, mid_y, pz), (panel_w, mid_h, 0.08), COL["bronze_mesh"])
        else:
            gloss.box((px, mid_y, pz), (0.06, mid_h, panel_w), COL["bronze_mesh"])
            gloss_far.box((px, mid_y, pz), (0.08, mid_h, panel_w), COL["bronze_mesh"])
        # Bold 3D raised lettering!
        for txt, y_off, w_txt, h_txt, strk in label_lines:
            orig = (px + nx * 0.035, mid_y + y_off, pz + nz * 0.035)
            add_sign_text(gloss, txt, orig, axis_r, face_dir, w_txt, h_txt, strk, 0.08, COL["bronze_letter"])
            if txt == "GVL":
                add_sign_text(gloss_far, txt, orig, axis_r, face_dir, w_txt, h_txt, strk * 1.05, 0.10, COL["bronze_letter"])

    # Upper tier (y = 5.95 .. 8.23 m — 27 ft crown!): Dark bronze/charcoal vertical slatted louver cage!
    crown_bot, crown_top = ty + 5.98, ty + TH - 0.06
    crown_h = crown_top - crown_bot
    crown_cy = (crown_bot + crown_top) * 0.5
    n_slats = 17
    for i in range(n_slats):
        u = -htw + 0.16 + (tw - 0.32) * i / (n_slats - 1)
        for sz in (-1.0, 1.0):
            gloss.box((tx + u, crown_cy, tz + sz * (htw + 0.03)), (0.065, crown_h, 0.055), COL["bronze_dark"])
        for sx in (-1.0, 1.0):
            gloss.box((tx + sx * (htw + 0.03), crown_cy, tz + u), (0.055, crown_h, 0.065), COL["bronze_dark"])
    # Far LOD solid dark crown box (unmistakable 27-ft silhouette!)
    gloss_far.box((tx, crown_cy, tz), (tw + 0.08, crown_h, tw + 0.08), COL["bronze_dark"])

    # Internal spiral climbing belts, net rungs & orange stepping discs visible inside lower tower (tower.jpg!)
    for step_i in range(11):
        ang = step_i * 0.72
        sy = ty + 0.55 + step_i * 0.52
        rad = 0.85
        dx, dz = math.cos(ang) * rad, math.sin(ang) * rad
        gloss.cylinder((tx + dx, sy - 0.05, tz + dz), (tx + dx, sy + 0.05, tz + dz), 0.34, 0.34, COL["orange"] if step_i % 2 == 0 else COL["charcoal"], sides=10)
    # Central climbing net mast + diagonal rope cables
    metal.cylinder((tx, ty, tz), (tx, ty + 5.9, tz), 0.075, 0.075, COL["charcoal"], sides=8)
    for k in range(8):
        a = k * math.tau / 8.0
        metal.cylinder((tx + math.cos(a) * 1.4, ty + 0.1, tz + math.sin(a) * 1.4), (tx, ty + 3.2, tz), 0.022, 0.022, COL["charcoal"], sides=5)

    # Lower adventure surround: Teal arched steel climb frames + hanging orange stepping pods + perforated climb walls (tower.jpg, tower_slides.jpg!)
    # Teal arched frame on SE (+Z) & SW (-X) flanks
    def add_teal_arch(p0, p1, h_peak: float):
        pts = []
        for k in range(13):
            t = k / 12.0
            px = p0[0] + (p1[0] - p0[0]) * t
            pz = p0[1] + (p1[1] - p0[1]) * t
            py = ty + h_peak * math.sin(t * math.pi) ** 0.55
            pts.append((px, py, pz))
        gloss.tube(pts, 0.075, COL["teal"], sides=8)
        gloss_far.tube(pts[::2], 0.085, COL["teal"], sides=5)
        # Vertical climbing cables & orange stepping pods hanging beneath the teal arch
        for k in (2, 4, 6, 8, 10):
            ax, ay, az = pts[k]
            metal.cylinder((ax, ty + 0.35, az), (ax, ay, az), 0.018, 0.018, COL["charcoal"], sides=5)
            gloss.cylinder((ax, ty + 0.32 + (k % 3) * 0.22, az), (ax, ty + 0.44 + (k % 3) * 0.22, az), 0.22, 0.22, COL["orange"], sides=10)

    add_teal_arch((tx - 2.35, tz + 2.35), (tx + 2.45, tz + 2.15), 2.85)
    add_teal_arch((tx - 2.65, tz - 1.95), (tx - 2.55, tz + 2.15), 2.75)
    add_teal_arch((tx + 2.35, tz - 1.65), (tx + 2.45, tz + 2.05), 2.65)

    # Dark slate perforated geometric rock/climb panels flanking lower deck
    gloss.box((tx + 2.1, ty + 1.45, tz + 0.3), (0.12, 2.7, 1.55), COL["slate_panel"], yaw=0.25)
    gloss.box((tx - 2.1, ty + 1.35, tz - 0.6), (0.12, 2.5, 1.45), COL["slate_panel"], yaw=-0.22)

    # Accessible entry stairs on NE/NW corner climbing to lower deck (y = 1.65 m)
    for st in range(7):
        sy = ty + (st + 1) * (1.65 / 7.0)
        sx_pos = tx + htw + 0.35 + (6 - st) * 0.32
        gloss.box((sx_pos, sy - 0.04, tz - 0.7), (0.34, 0.08, 1.20), COL["charcoal"])
    gloss.cylinder((tx + htw + 2.45, ty + 0.95, tz - 1.32), (tx + htw + 0.15, ty + 2.55, tz - 1.32), 0.045, 0.045, COL["teal"], sides=7)
    gloss.cylinder((tx + htw + 2.45, ty + 0.95, tz - 0.08), (tx + htw + 0.15, ty + 2.55, tz - 0.08), 0.045, 0.045, COL["teal"], sides=7)

    # TWO pale-sage / seafoam-grey open slides (verified in tower_slides.jpg!)
    def add_open_slide(pts: list[tuple[float, float, float]], width: float = 1.05):
        P = [np.array(p, float) for p in pts]
        hw = width * 0.5
        prev = None
        for i, p in enumerate(P):
            t = P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]
            t[1] = 0.0
            t /= max(1e-6, float(np.linalg.norm(t)))
            side = np.array([-t[2], 0.0, t[0]])
            # U-shaped chute cross section: 5 points (left rim, left bed, center bed, right bed, right rim)
            row = [
                p - side * (hw + 0.08) + np.array([0, 0.32, 0]),
                p - side * hw + np.array([0, 0.02, 0]),
                p + np.array([0, 0.0, 0]),
                p + side * hw + np.array([0, 0.02, 0]),
                p + side * (hw + 0.08) + np.array([0, 0.32, 0]),
            ]
            if prev is not None:
                for k in range(4):
                    gloss.quad(prev[k], prev[k + 1], row[k + 1], row[k], COL["sage_slide"], mult=(0.94, 1.04, 1.04, 0.94)[k])
            prev = row
        # Support post near exit
        gloss.cylinder((P[-2][0], ty - 0.1, P[-2][2]), (P[-2][0], P[-2][1], P[-2][2]), 0.055, 0.055, COL["bronze_dark"], sides=7)

    # Open slide 1: Double-wide straight wave slide toward NW/W
    os1 = [
        (tx - htw, ty + 1.65, tz - 0.85),
        (tx - htw - 0.9, ty + 1.48, tz - 1.45),
        (tx - htw - 2.1, ty + 0.96, tz - 2.25),
        (tx - htw - 3.3, ty + 0.56, tz - 3.05),
        (tx - htw - 4.2, ty + 0.38, tz - 3.65),
    ]
    add_open_slide(os1, width=1.18)
    # Open slide 2: Curved seafoam slide toward NE/SE
    os2 = [
        (tx + htw, ty + 2.05, tz + 0.55),
        (tx + htw + 1.0, ty + 1.75, tz + 1.15),
        (tx + htw + 2.1, ty + 1.15, tz + 2.05),
        (tx + htw + 2.8, ty + 0.62, tz + 3.05),
        (tx + htw + 3.2, ty + 0.36, tz + 3.95),
    ]
    add_open_slide(os2, width=0.82)

    # THREE GIANT TERRACOTTA-ORANGE ENCLOSED TUBE SLIDES with flange collars, clear skylights & faceted bronze sun-hoods!
    def add_tube_slide(
        name: str,
        pts: list[tuple[float, float, float]],
        radius: float = 0.45,
        skylight_range: tuple[int, int] | None = None,
        hood_idx: int | None = None,
    ):
        P = [np.array(p, float) for p in pts]
        # Main tube split around skylight if requested (keeping solid orange bottom chute + end collars across skylight!)
        if skylight_range is not None:
            s0, s1 = skylight_range
            gloss.tube(pts[: s0 + 1], radius, COL["orange"], sides=16, collar_every=3, collar_colour=COL["orange_dark"])
            sky.tube(pts[s0 : s1 + 1], radius * 0.99, "d0e8f5", sides=14, alpha=0.45)
            # Solid orange lower half-trough + framing end flanges so slide reads seamlessly with skylight dome above
            for i in range(s0, s1):
                p_a, p_b = P[i], P[i + 1]
                t_dir = p_b - p_a
                t_dir /= max(1e-6, float(np.linalg.norm(t_dir)))
                side = np.cross(np.array([0.0, 1.0, 0.0]), t_dir)
                side /= max(1e-6, float(np.linalg.norm(side)))
                up = np.cross(t_dir, side)
                arc_a = [p_a + (side * math.cos(a) - up * math.sin(a)) * (radius * 1.01) for a in np.linspace(0.0, math.pi, 7)]
                arc_b = [p_b + (side * math.cos(a) - up * math.sin(a)) * (radius * 1.01) for a in np.linspace(0.0, math.pi, 7)]
                for k in range(6):
                    gloss.quad(arc_a[k], arc_a[k + 1], arc_b[k + 1], arc_b[k], COL["orange"], mult=0.96)
            for end_i in (s0, s1):
                t_dir = P[min(end_i + 1, len(P) - 1)] - P[max(end_i - 1, 0)]
                t_dir /= max(1e-6, float(np.linalg.norm(t_dir)))
                gloss.cylinder(tuple(P[end_i] - t_dir * 0.05), tuple(P[end_i] + t_dir * 0.05), radius + 0.05, radius + 0.05, COL["orange_dark"], sides=16)
            gloss.tube(pts[s1:], radius, COL["orange"], sides=16, collar_every=3, collar_colour=COL["orange_dark"])
        else:
            gloss.tube(pts, radius, COL["orange"], sides=16, collar_every=3, collar_colour=COL["orange_dark"])
        # Far LOD tube (unmistakable bright orange arcs from 350 m away!)
        gloss_far.tube(pts[::2] + [pts[-1]], radius * 1.04, COL["orange"], sides=7)

        # Support stanchions down to turf
        for idx_s in (len(pts) // 3, (2 * len(pts)) // 3, len(pts) - 2):
            sx, sy, sz = pts[idx_s]
            if sy - ty > 0.6:
                gloss.cylinder((sx, ty - 0.1, sz), (sx, sy - radius * 0.75, sz), 0.06, 0.06, COL["bronze_dark"], sides=7)

        # Signature faceted perforated-bronze geometric sun-hood over the upper slide knuckle (tower.jpg, spiral_slide.jpg!)
        if hood_idx is not None and 2 <= hood_idx < len(P) - 2:
            c = P[hood_idx]
            t = P[hood_idx + 1] - P[hood_idx - 1]
            t /= max(1e-6, float(np.linalg.norm(t)))
            side = np.cross(np.array([0.0, 1.0, 0.0]), t)
            side /= max(1e-6, float(np.linalg.norm(side)))
            up = np.cross(t, side)
            # Flared hexagonal polygonal shroud hovering above the curve
            w1, w2 = 0.65, 1.38
            h1, h2 = 0.35, 1.15
            l_half = 0.95
            a0 = c - t * l_half + up * h1 - side * w1
            a1 = c - t * l_half + up * h1 + side * w1
            b0 = c + t * l_half + up * h1 - side * w1
            b1 = c + t * l_half + up * h1 + side * w1
            t0 = c - t * (l_half * 1.25) + up * h2 - side * w2
            t1 = c - t * (l_half * 1.25) + up * h2 + side * w2
            u0 = c + t * (l_half * 1.25) + up * h2 - side * w2
            u1 = c + t * (l_half * 1.25) + up * h2 + side * w2
            for mb_h in (gloss, gloss_far):
                mb_h.quad(t0, t1, u1, u0, COL["bronze_hood"], mult=1.06)
                mb_h.quad(a0, b0, u0, t0, COL["bronze_hood"], mult=0.92)
                mb_h.quad(a1, t1, u1, b1, COL["bronze_hood"], mult=0.96)
                mb_h.quad(a0, t0, t1, a1, COL["bronze_hood"], mult=0.88)
                mb_h.quad(b0, b1, u1, u0, COL["bronze_hood"], mult=0.88)

        # Record slide top/bottom world coords in plan
        w_top = GEO.to_world_vec(pts[0][0], BASE_Y + pts[0][1], pts[0][2])
        w_bot = GEO.to_world_vec(pts[-1][0], BASE_Y + pts[-1][1], pts[-1][2])
        plan_out["slides"].append({
            "name": name,
            "top_world": [round(v, 2) for v in w_top],
            "bottom_world": [round(v, 2) for v in w_bot],
        })

    # Slide 1: Giant 27-ft upper spiral orange tube slide (exits upper crown NW/SW high above lettering, spirals down to SW/S turf!)
    s1_pts = []
    for k in range(25):
        u = k / 24.0
        ang = math.radians(175.0 + 165.0 * u)
        rad = 2.05 + 2.85 * (u ** 0.72) + (1.7 * max(0.0, u - 0.72) / 0.28)
        px = tx + rad * math.cos(ang)
        pz = tz + rad * math.sin(ang)
        py = ty + 6.65 * ((1.0 - u) ** 1.15) + 0.48
        if k == 0:
            px, pz, py = tx - htw - 0.05, tz - 0.2, ty + 6.72
        elif k == 1:
            px, pz, py = tx - htw - 0.95, tz - 0.35, ty + 6.62
        s1_pts.append((px, py, pz))
    add_tube_slide("tower_giant_spiral_slide", s1_pts, radius=0.46, skylight_range=(15, 18), hood_idx=12)

    # Slide 2: Dramatic SE trail-facing sweeping orange tube slide (foreground right in tower.jpg & spiral_slide.jpg!)
    s2_pts = []
    for k in range(22):
        u = k / 21.0
        # Sweep out toward +X/+Z then curl slightly toward +Z (trail)
        px = tx + htw * 0.8 + 5.6 * u + 0.9 * math.sin(u * math.pi)
        pz = tz + 0.9 + 5.8 * (u ** 1.15) - 0.7 * math.sin(u * math.pi)
        py = ty + 4.75 * ((1.0 - u) ** 1.12) + 0.46
        s2_pts.append((px, py, pz))
    add_tube_slide("tower_trail_sweep_slide", s2_pts, radius=0.45, skylight_range=(14, 17), hood_idx=11)

    # Slide 3: NW sweeping orange tube slide (curves down toward NW turf)
    s3_pts = []
    for k in range(19):
        u = k / 18.0
        px = tx - 0.5 - 4.9 * u - 0.6 * math.sin(u * math.pi)
        pz = tz - htw * 0.85 - 4.6 * (u ** 1.1)
        py = ty + 4.55 * ((1.0 - u) ** 1.15) + 0.46
        s3_pts.append((px, py, pz))
    add_tube_slide("tower_nw_sweep_slide", s3_pts, radius=0.44, skylight_range=(11, 14), hood_idx=9)

    # Tower colliders (core + lower adventure wings + slide runouts)
    add_box_col("tower_core", (tx, ty + TH * 0.5, tz), (tw + 0.4, TH, tw + 0.4))
    add_box_col("tower_lower_frame", (tx, ty + 1.4, tz + 0.3), (5.2, 2.8, 4.8))
    for s_pts, sn in ((s1_pts, "slide1_end"), (s2_pts, "slide2_end"), (s3_pts, "slide3_end")):
        ex, ey, ez = s_pts[-2]
        add_cyl_col(sn, (ex, ty + 0.6, ez), 0.72, 1.2)

    # =========================================================================
    # B. THE 5-BAY (10-SWING) SHADED SWING STRUCTURE (shade_canopy.jpg!)
    # =========================================================================
    sw_cx, sw_cz = -12.0, -7.8
    sw_len = 18.0
    sw_w = 4.6
    n_bays = 5
    bay_w = sw_len / n_bays
    col_h = 3.65
    peak_h = 4.55
    beam_h = 2.75

    # 6 pairs of cream square steel columns + gable rafters + ridge purlin
    for i in range(n_bays + 1):
        cx = sw_cx - sw_len * 0.5 + i * bay_w
        for sz in (-1.0, 1.0):
            cz = sw_cz + sz * (sw_w * 0.5)
            gloss.box((cx, ty + col_h * 0.5 - 0.08, cz), (0.16, col_h + 0.16, 0.16), COL["cream"])
            gloss_far.box((cx, ty + col_h * 0.5, cz), (0.18, col_h, 0.18), COL["cream"])
            # Rafter from column top up to central ridge
            gloss.cylinder((cx, ty + col_h, cz), (cx, ty + peak_h - 0.06, sw_cz), 0.065, 0.065, COL["cream"], sides=6)
            add_box_col(f"swing_col_{i}_{int(sz)}", (cx, ty + col_h * 0.5, cz), (0.22, col_h, 0.22))
        # Cross tie beam supporting central swing bar
        gloss.cylinder((cx, ty + beam_h, sw_cz - sw_w * 0.5), (cx, ty + beam_h, sw_cz + sw_w * 0.5), 0.06, 0.06, COL["cream"], sides=6)

    # Central cream tubular swing crossbar + ridge beam
    gloss.cylinder((sw_cx - sw_len * 0.5 - 0.2, ty + beam_h, sw_cz), (sw_cx + sw_len * 0.5 + 0.2, ty + beam_h, sw_cz), 0.09, 0.09, COL["cream"], sides=10)
    gloss.cylinder((sw_cx - sw_len * 0.5, ty + peak_h - 0.06, sw_cz), (sw_cx + sw_len * 0.5, ty + peak_h - 0.06, sw_cz), 0.075, 0.075, COL["cream"], sides=8)

    # Taut navy-blue SkyWays®-style gabled fabric shade canopy spanning all 5 bays (with subtle scalloped eaves)
    for i in range(n_bays):
        bx0 = sw_cx - sw_len * 0.5 + i * bay_w
        bx1 = bx0 + bay_w
        bmx = (bx0 + bx1) * 0.5
        for sz in (-1.0, 1.0):
            z_eave = sw_cz + sz * (sw_w * 0.5 + 0.35)
            z_mid = sw_cz + sz * (sw_w * 0.5 + 0.18)  # subtle inward scallop
            p_r0 = (bx0, ty + peak_h, sw_cz)
            p_r1 = (bx1, ty + peak_h, sw_cz)
            p_e0 = (bx0, ty + col_h, z_eave)
            p_em = (bmx, ty + col_h + 0.08, z_mid)
            p_e1 = (bx1, ty + col_h, z_eave)
            shade = 1.04 if sz > 0 else 0.92
            canopy.tri(p_r0, p_e0, p_em, COL["navy_shade"], mult=shade)
            canopy.tri(p_r0, p_em, p_r1, COL["navy_shade"], mult=shade * 0.98)
            canopy.tri(p_r1, p_em, p_e1, COL["navy_shade"], mult=shade)
    # Far LOD simplified navy canopy prism
    for sz in (-1.0, 1.0):
        z_eave = sw_cz + sz * (sw_w * 0.5 + 0.30)
        canopy_far.quad(
            (sw_cx - sw_len * 0.5, ty + peak_h, sw_cz),
            (sw_cx + sw_len * 0.5, ty + peak_h, sw_cz),
            (sw_cx + sw_len * 0.5, ty + col_h, z_eave),
            (sw_cx - sw_len * 0.5, ty + col_h, z_eave),
            COL["navy_shade"],
            mult=1.02 if sz > 0 else 0.90,
        )

    # 10 Swings hanging along the 5 bays (2 per bay): 4 orange inclusive molded pods, 2 black tot buckets, 4 black belt seats!
    for bay in range(n_bays):
        for slot in (0, 1):
            idx_sw = bay * 2 + slot
            sx = sw_cx - sw_len * 0.5 + bay * bay_w + (1.15 if slot == 0 else bay_w - 1.15)
            seat_y = ty + 0.64
            sw_half = 0.28 if idx_sw < 4 else 0.22
            # Dual steel chains
            for sgn in (-1.0, 1.0):
                metal.cylinder((sx + sgn * sw_half, seat_y + 0.10, sw_cz), (sx + sgn * sw_half, ty + beam_h - 0.06, sw_cz), 0.013, 0.013, COL["steel"], sides=5)
            if idx_sw < 4:
                # Terracotta-orange molded inclusive pod / high-back swing seat (verified in shade_canopy.jpg!)
                gloss.box((sx, seat_y, sw_cz), (0.58, 0.12, 0.52), COL["orange"])
                gloss.box((sx, seat_y + 0.32, sw_cz - 0.24), (0.56, 0.58, 0.10), COL["orange"], pitch=0.18)
                for sgn in (-1.0, 1.0):
                    gloss.box((sx + sgn * 0.26, seat_y + 0.18, sw_cz - 0.02), (0.08, 0.28, 0.44), COL["orange_dark"])
            elif idx_sw < 6:
                # Charcoal tot bucket swing (verified in shade_canopy.jpg foreground!)
                gloss.cylinder((sx, seat_y - 0.05, sw_cz), (sx, seat_y + 0.30, sw_cz), 0.22, 0.24, COL["charcoal"], sides=10)
            else:
                # Classic belt swing
                gloss.box((sx, seat_y, sw_cz), (0.48, 0.06, 0.20), COL["charcoal"])

    # =========================================================================
    # C. TWEEN/TEEN NINJA-STYLE OBSTACLE COURSE (SW & SE Wood-Fiber Mulch Zone)
    # =========================================================================
    def add_ninja_post(px: float, pz: float, h: float, step_pods: list[float] | None = None):
        """Cream steel ninja post with iconic angled terracotta-orange fin cap (ninja_course.jpg, ninja_climb.jpg!)."""
        gloss.cylinder((px, y_sw_m - 0.12, pz), (px, y_sw_m + h, pz), 0.075, 0.075, COL["cream"], sides=8)
        gloss_far.cylinder((px, y_sw_m - 0.05, pz), (px, y_sw_m + h, pz), 0.085, 0.085, COL["cream"], sides=5)
        # Angled orange top fin cap
        gloss.cylinder((px, y_sw_m + h, pz), (px, y_sw_m + h + 0.28, pz), 0.082, 0.045, COL["orange"], sides=8)
        if step_pods:
            for sy in step_pods:
                gloss.cylinder((px, y_sw_m + sy - 0.05, pz), (px, y_sw_m + sy + 0.06, pz), 0.20, 0.22, COL["orange"], sides=10)

    # C1. 3-Ring Overhead Wheel Traverse (ninja_climb.jpg!) at (-43.5, -5.0)
    w_p0, w_p1 = (-46.5, -6.2), (-40.5, -3.8)
    add_ninja_post(w_p0[0], w_p0[1], 3.35, step_pods=[0.42, 0.95])
    add_ninja_post(w_p1[0], w_p1[1], 3.35, step_pods=[0.78])
    gloss.cylinder((w_p0[0], y_sw_m + 2.80, w_p0[1]), (w_p1[0], y_sw_m + 2.80, w_p1[1]), 0.065, 0.065, COL["bronze_mid"], sides=8)
    gloss_far.cylinder((w_p0[0], y_sw_m + 2.80, w_p0[1]), (w_p1[0], y_sw_m + 2.80, w_p1[1]), 0.075, 0.075, COL["bronze_mid"], sides=5)
    # 3 spoked hanging rings along crossbar
    for k in range(3):
        t = 0.24 + k * 0.26
        rx = w_p0[0] + (w_p1[0] - w_p0[0]) * t
        rz = w_p0[1] + (w_p1[1] - w_p0[1]) * t
        ry = y_sw_m + 2.62
        yaw_w = math.atan2(-(w_p1[1] - w_p0[1]), w_p1[0] - w_p0[0])
        c_w, s_w = math.cos(yaw_w), math.sin(yaw_w)
        ring_pts = []
        r_wheel = 0.48
        for j in range(13):
            a = j * math.tau / 12.0
            dx_l = math.cos(a) * r_wheel
            dy_l = math.sin(a) * r_wheel
            ring_pts.append((rx + dx_l * c_w, ry + dy_l, rz - dx_l * s_w))
        metal.tube(ring_pts, 0.028, COL["steel"], sides=6)
        # 3 spokes inside each hanging wheel
        for sp in range(3):
            a = sp * math.tau / 3.0
            metal.cylinder((rx, ry, rz), (rx + math.cos(a) * r_wheel * c_w, ry + math.sin(a) * r_wheel, rz - math.cos(a) * r_wheel * s_w), 0.020, 0.020, COL["steel"], sides=5)
    add_box_col("ninja_wheel_traverse", (-43.5, y_sw_m + 1.65, -5.0), (6.5, 3.3, 0.6), yaw=math.atan2(-2.4, 6.0))

    # C2. Braced Grey Traverse Pegboard / Warped Wall (ninja_course.jpg left!) at (-41.5, +1.5)
    wall_p0, wall_p1 = (-45.0, 0.8), (-38.2, 2.2)
    wall_yaw = math.atan2(-(wall_p1[1] - wall_p0[1]), wall_p1[0] - wall_p0[0])
    wc, ws = math.cos(wall_yaw), math.sin(wall_yaw)
    # Normal pointing SE (+Z side)
    wnx, wnz = ws, wc
    for k in range(4):
        t = k / 3.0
        px = wall_p0[0] + (wall_p1[0] - wall_p0[0]) * t
        pz = wall_p0[1] + (wall_p1[1] - wall_p0[1]) * t
        add_ninja_post(px, pz, 3.05, step_pods=[0.55] if k in (0, 3) else None)
        # Diagonal cream rear brace strut (exact match to ninja_course.jpg!)
        gloss.cylinder((px, y_sw_m + 1.25, pz), (px + wnx * 1.15, y_sw_m, pz + wnz * 1.15), 0.045, 0.045, COL["cream"], sides=6)
    # Pale-grey vertical traverse panels between the 4 posts
    wmx, wmz = (wall_p0[0] + wall_p1[0]) * 0.5, (wall_p0[1] + wall_p1[1]) * 0.5
    wlen = math.hypot(wall_p1[0] - wall_p0[0], wall_p1[1] - wall_p0[1])
    gloss.box((wmx, y_sw_m + 2.02, wmz), (wlen - 0.16, 1.48, 0.10), COL["grey_panel"], yaw=wall_yaw)
    gloss_far.box((wmx, y_sw_m + 2.02, wmz), (wlen - 0.16, 1.48, 0.12), COL["grey_panel"], yaw=wall_yaw)
    add_box_col("ninja_peg_wall", (wmx, y_sw_m + 1.5, wmz), (wlen + 0.3, 3.0, 0.9), yaw=wall_yaw)

    # C3. 5 Alternating Angled Charcoal Ninja Running Steps (Quintet Steps — ninja_course.jpg right!)
    for i in range(5):
        sx = -38.8 + i * 2.15
        sz = 6.9 + (0.75 if i % 2 == 0 else -0.75)
        tilt = 0.58 if i % 2 == 0 else -0.58
        # Charcoal tilted running ramp deck
        gloss.box((sx, y_sw_m + 0.52, sz), (0.98, 0.08, 1.12), COL["charcoal"], pitch=tilt)
        # Cream A-frame support legs
        for lx_s in (-0.42, 0.42):
            gloss.cylinder((sx + lx_s, y_sw_m - 0.05, sz + (0.42 if tilt > 0 else -0.42)), (sx + lx_s, y_sw_m + 0.82, sz + (0.42 if tilt > 0 else -0.42)), 0.038, 0.038, COL["cream"], sides=6)
            gloss.cylinder((sx + lx_s, y_sw_m - 0.05, sz - (0.42 if tilt > 0 else -0.42)), (sx + lx_s, y_sw_m + 0.22, sz - (0.42 if tilt > 0 else -0.42)), 0.038, 0.038, COL["cream"], sides=6)
        add_box_col(f"ninja_step_{i}", (sx, y_sw_m + 0.45, sz), (1.05, 0.90, 1.15))

    # C4. Overhead Monkey/Cargo Portal Frame + Balance Beams (SE ninja mulch arc)
    m_p0, m_p1 = (-25.5, 7.6), (-17.5, 7.8)
    for mx, mz in (m_p0, m_p1):
        add_ninja_post(mx, mz - 0.65, 2.95, step_pods=[0.55])
        add_ninja_post(mx, mz + 0.65, 2.95, step_pods=[0.55])
        gloss.cylinder((mx, y_sw_m + 2.65, mz - 0.65), (mx, y_sw_m + 2.65, mz + 0.65), 0.06, 0.06, COL["bronze_mid"], sides=6)
    for sz_b in (-0.52, 0.52):
        gloss.cylinder((m_p0[0], y_sw_m + 2.65, m_p0[1] + sz_b), (m_p1[0], y_sw_m + 2.65, m_p1[1] + sz_b), 0.055, 0.055, COL["bronze_mid"], sides=6)
    for rung in range(11):
        t = (rung + 0.5) / 11.0
        rx = m_p0[0] + (m_p1[0] - m_p0[0]) * t
        rz = m_p0[1] + (m_p1[1] - m_p0[1]) * t
        metal.cylinder((rx, y_sw_m + 2.65, rz - 0.52), (rx, y_sw_m + 2.65, rz + 0.52), 0.025, 0.025, COL["steel"], sides=6)
    add_box_col("ninja_overhead_bars", (-21.5, y_sw_m + 1.45, 7.7), (8.4, 2.9, 1.5))

    # Low zig-zag ninja balance beams & stepping pods
    for i, (bx0, bz0, bx1, bz1) in enumerate(((-28.0, 9.6, -24.5, 9.9), (-24.5, 9.9, -20.8, 9.4), (-16.2, 8.8, -12.6, 8.2))):
        gloss.cylinder((bx0, y_sw_m + 0.36, bz0), (bx1, y_sw_m + 0.36, bz1), 0.065, 0.065, COL["orange"] if i % 2 == 0 else COL["bronze_mid"], sides=8)
        for px, pz in ((bx0, bz0), (bx1, bz1)):
            gloss.cylinder((px, y_sw_m - 0.05, pz), (px, y_sw_m + 0.36, pz), 0.055, 0.055, COL["cream"], sides=6)

    # =========================================================================
    # HELPER: CANTILEVERED NAVY SHADE UMBRELLA + PARK BENCH (vimeo_cleveland_poster.jpg!)
    # =========================================================================
    def add_shade_umbrella(ux: float, uz: float, base_y: float, size: float = 3.7, post_offset_z: float = -1.55, with_bench: bool = True, bench_yaw: float = 0.0, tag: str = "umb"):
        px, pz = ux, uz + post_offset_z
        h_eave = 2.65
        h_peak = 3.42
        # Cantilevered white/cream column + angled arm
        gloss.cylinder((px, base_y - 0.1, pz), (px, base_y + h_eave + 0.22, pz), 0.09, 0.09, COL["cream"], sides=8)
        gloss.cylinder((px, base_y + h_eave - 0.35, pz), (ux, base_y + h_peak - 0.10, uz), 0.075, 0.065, COL["cream"], sides=7)
        canopy.pyramid_canopy((ux, base_y, uz), size, size, h_eave, h_peak, COL["navy_shade"], scallop=0.14, segs=4)
        canopy_far.pyramid_canopy((ux, base_y, uz), size, size, h_eave, h_peak, COL["navy_shade"], scallop=0.0, segs=1)
        add_cyl_col(f"{tag}_post", (px, base_y + 1.4, pz), 0.13, 2.8)
        if with_bench:
            add_park_bench(ux, uz + (0.25 if post_offset_z < 0 else -0.25), base_y, bench_yaw, tag=f"{tag}_bench")

    def add_park_bench(bx: float, bz: float, base_y: float, yaw: float = 0.0, tag: str = "bench"):
        cyw, syw = math.cos(yaw), math.sin(yaw)
        def bw(dx, dy, dz):
            return (bx + dx * cyw + dz * syw, base_y + dy, bz - dx * syw + dz * cyw)
        # Yellow/orange-accented steel frame + timber/grey slats (matches vimeo_cleveland_poster.jpg!)
        for sx in (-0.75, 0.75):
            gloss.box(bw(sx, 0.22, 0.0), (0.08, 0.44, 0.46), COL["yellow_play"], yaw=yaw)
            gloss.box(bw(sx, 0.62, -0.22), (0.08, 0.44, 0.08), COL["yellow_play"], yaw=yaw)
        for sz in (-0.14, 0.0, 0.14):
            gloss.box(bw(0.0, 0.45, sz), (1.85, 0.045, 0.11), COL["grey_panel"], yaw=yaw)
        for sy in (0.64, 0.78):
            gloss.box(bw(0.0, sy, -0.22), (1.85, 0.10, 0.045), COL["grey_panel"], yaw=yaw)
        add_box_col(tag, (bx, base_y + 0.42, bz), (1.92, 0.85, 0.62), yaw=yaw)
        add_seat(bx, base_y + 0.48, bz, yaw)

    # Trail-edge cantilevered shade umbrella at SW ninja lobe
    add_shade_umbrella(-10.2, 7.6, y_sw_m, size=3.5, post_offset_z=1.55, with_bench=True, bench_yaw=math.pi, tag="sw_ninja_umb")

    # =========================================================================
    # D. CENTER GATHERING PLAZA — 4 YELLOW-UMBRELLA CAFÉ TABLES (overview_render.jpg, detail_render.jpg!)
    # =========================================================================
    cafe_spots = [(2.1, -11.8), (2.4, -8.3), (9.5, -11.8), (9.2, -8.3)]
    for idx, (cx, cz) in enumerate(cafe_spots):
        # Round café table + 4 yellow/steel stools + golden-yellow octagonal market umbrella!
        metal.cylinder((cx, y_plaza, cz), (cx, y_plaza + 0.74, cz), 0.055, 0.055, COL["steel"], sides=8)
        gloss.cylinder((cx, y_plaza + 0.72, cz), (cx, y_plaza + 0.78, cz), 0.62, 0.62, COL["cream"], sides=14)
        metal.cylinder((cx, y_plaza + 0.76, cz), (cx, y_plaza + 2.48, cz), 0.032, 0.032, COL["steel"], sides=6)
        # Octagonal bright golden-yellow market umbrella canopy
        u_r, u_eave, u_peak = 1.38, y_plaza + 2.12, y_plaza + 2.58
        for k in range(8):
            a0, a1 = k * math.tau / 8.0, (k + 1) * math.tau / 8.0
            p0 = (cx + u_r * math.cos(a0), u_eave, cz + u_r * math.sin(a0))
            p1 = (cx + u_r * math.cos(a1), u_eave, cz + u_r * math.sin(a1))
            pk = (cx, u_peak, cz)
            shade = 0.94 + 0.10 * (k % 2)
            canopy.tri(pk, p1, p0, COL["yellow_umb"], mult=shade)
            if k % 2 == 0:
                a2 = (k + 2) * math.tau / 8.0
                canopy_far.tri(pk, (cx + u_r * math.cos(a2), u_eave, cz + u_r * math.sin(a2)), p0, COL["yellow_umb"], mult=shade)
        for s in range(4):
            a = s * math.tau / 4.0 + math.pi * 0.25
            sx, sz = cx + 0.84 * math.cos(a), cz + 0.84 * math.sin(a)
            gloss.cylinder((sx, y_plaza, sz), (sx, y_plaza + 0.44, sz), 0.035, 0.035, COL["yellow_play"], sides=6)
            gloss.cylinder((sx, y_plaza + 0.44, sz), (sx, y_plaza + 0.49, sz), 0.20, 0.20, COL["yellow_play"], sides=10)
        add_cyl_col(f"plaza_table_{idx}", (cx, y_plaza + 0.45, cz), 0.85, 0.90)
        add_seat(cx + 0.84, y_plaza + 0.48, cz, math.pi * 0.5)

    # =========================================================================
    # E. NE TODDLERS & BABIES (AGES 2-5) PLAY LOBE (vimeo_cleveland_poster.jpg, toddler_climber.jpg!)
    # =========================================================================

    # E1. Four cantilevered navy-blue shade umbrellas with benches (exact layout from vimeo_cleveland_poster.jpg!)
    add_shade_umbrella(18.6, -10.0, y_ne, size=3.7, post_offset_z=-1.55, with_bench=True, bench_yaw=0.0, tag="ne_umb_1")
    add_shade_umbrella(22.8, -1.6, y_ne, size=3.7, post_offset_z=1.55, with_bench=True, bench_yaw=math.pi, tag="ne_umb_2")
    add_shade_umbrella(30.8, -10.2, y_ne, size=3.7, post_offset_z=-1.55, with_bench=True, bench_yaw=0.0, tag="ne_umb_3")
    add_shade_umbrella(35.8, -1.2, y_ne, size=3.7, post_offset_z=1.55, with_bench=True, bench_yaw=math.pi, tag="ne_umb_4")

    # E2. Sculpted Zoo Alligator on the turf (vimeo_cleveland_poster.jpg left — Greenville Zoo seek-and-find!)
    gx, gz = 16.8, -6.4
    gy_base = y_ne
    # Sculpted olive-green concrete/resin alligator lying low on turf (2.8 m long)
    gator_segs = [
        (-1.25, 0.0, 0.06, 0.05), (-0.95, 0.08, 0.11, 0.08), (-0.60, 0.14, 0.18, 0.12),
        (-0.20, 0.06, 0.28, 0.17), (0.20, -0.02, 0.30, 0.19), (0.60, -0.06, 0.24, 0.16),
        (0.95, -0.04, 0.21, 0.15), (1.30, 0.0, 0.15, 0.11), (1.55, 0.02, 0.08, 0.07),
    ]
    for k in range(len(gator_segs) - 1):
        x0, z0, w0, h0 = gator_segs[k]
        x1, z1, w1, h1 = gator_segs[k + 1]
        gloss.cylinder((gx + x0, gy_base + h0 * 0.72, gz + z0), (gx + x1, gy_base + h1 * 0.72, gz + z1), max(w0, h0) * 0.78, max(w1, h1) * 0.78, COL["gator"], sides=8)
        # Dorsal ridge scales
        gloss.box((gx + (x0 + x1) * 0.5, gy_base + (h0 + h1) * 0.75 + 0.05, gz + (z0 + z1) * 0.5), (0.18, 0.09, 0.10), COL["gator_ridge"])
    # 4 splayed legs + eye ridges
    for lx_g, lz_g in ((-0.15, -0.30), (-0.15, 0.36), (0.48, -0.30), (0.48, 0.24)):
        gloss.box((gx + lx_g, gy_base + 0.08, gz + lz_g), (0.22, 0.14, 0.24), COL["gator_ridge"])
    add_box_col("zoo_alligator", (gx + 0.1, gy_base + 0.18, gz), (2.8, 0.36, 0.72))

    # E3. Inclusive Orange & White Rocker / See-Saw (vimeo_cleveland_poster.jpg!) at (21.8, -5.6)
    rx, rz = 21.8, -5.6
    gloss.cylinder((rx, y_ne, rz), (rx, y_ne + 0.36, rz), 0.18, 0.14, COL["steel"], sides=8)
    gloss.box((rx, y_ne + 0.42, rz), (2.85, 0.12, 0.72), COL["white_shade"], yaw=0.18)
    for end in (-1.25, 1.25):
        gloss.box((rx + end * math.cos(0.18), y_ne + 0.60, rz - end * math.sin(0.18)), (0.68, 0.32, 0.66), COL["yellow_play"], yaw=0.18)
    add_box_col("toddler_rocker", (rx, y_ne + 0.42, rz), (2.9, 0.85, 0.80), yaw=0.18)

    # E4. Teal-Blue Single-Bay Saucer + Baby Bucket Swing Frame (vimeo_cleveland_poster.jpg, baby_swing.jpg!)
    ts_x, ts_z = 27.6, -7.2
    ts_w = 5.2
    ts_h = 2.65
    for sx in (-ts_w * 0.5, ts_w * 0.5):
        gloss.cylinder((ts_x + sx, y_ne - 0.1, ts_z - 1.15), (ts_x + sx, y_ne + ts_h, ts_z), 0.075, 0.075, COL["teal"], sides=8)
        gloss.cylinder((ts_x + sx, y_ne - 0.1, ts_z + 1.15), (ts_x + sx, y_ne + ts_h, ts_z), 0.075, 0.075, COL["teal"], sides=8)
    gloss.cylinder((ts_x - ts_w * 0.5 - 0.4, y_ne + ts_h, ts_z), (ts_x + ts_w * 0.5 + 0.4, y_ne + ts_h, ts_z), 0.085, 0.085, COL["teal"], sides=8)
    gloss_far.cylinder((ts_x - ts_w * 0.5, y_ne + ts_h, ts_z), (ts_x + ts_w * 0.5, y_ne + ts_h, ts_z), 0.095, 0.095, COL["teal"], sides=5)
    # Left: Terracotta-orange circular saucer disc swing (baby_swing.jpg background!)
    sc_x = ts_x - 1.15
    for a in (0, 1, 2, 3):
        ang = a * math.tau / 4.0 + math.pi * 0.25
        metal.cylinder((sc_x + 0.48 * math.cos(ang), y_ne + 0.58, ts_z + 0.48 * math.sin(ang)), (sc_x + (0.25 if math.cos(ang) > 0 else -0.25), y_ne + ts_h - 0.05, ts_z), 0.012, 0.012, COL["steel"], sides=5)
    gloss.cylinder((sc_x, y_ne + 0.48, ts_z), (sc_x, y_ne + 0.62, ts_z), 0.58, 0.64, COL["orange"], sides=14)
    # Right: Black baby bucket swing
    bk_x = ts_x + 1.15
    for sgn in (-0.22, 0.22):
        metal.cylinder((bk_x + sgn, y_ne + 0.72, ts_z), (bk_x + sgn, y_ne + ts_h - 0.05, ts_z), 0.012, 0.012, COL["steel"], sides=5)
    gloss.cylinder((bk_x, y_ne + 0.55, ts_z), (bk_x, y_ne + 0.90, ts_z), 0.22, 0.25, COL["charcoal"], sides=10)
    add_box_col("toddler_swing_frame", (ts_x, y_ne + ts_h * 0.5, ts_z), (ts_w + 0.4, ts_h, 2.4))

    # E5. Teal-Blue Curved Arch Climbing Bridge (vimeo_cleveland_poster.jpg bottom-center!) at (29.2, -2.5)
    ab_x, ab_z = 29.2, -2.5
    for side_z in (-0.68, 0.68):
        arch_pts = [(ab_x - 1.75 + 3.5 * k / 12.0, y_ne + 1.48 * math.sin(k * math.pi / 12.0), ab_z + side_z) for k in range(13)]
        gloss.tube(arch_pts, 0.055, COL["teal"], sides=7)
    # Curved black belt deck & stepping slats
    for k in range(1, 12):
        t = k / 12.0
        px = ab_x - 1.65 + 3.3 * t
        py = y_ne + 0.62 * math.sin(t * math.pi) + 0.14
        gloss.box((px, py, ab_z), (0.22, 0.05, 1.24), COL["charcoal"])
        if k % 2 == 0:
            metal.cylinder((px, py, ab_z - 0.66), (px, y_ne + 1.44 * math.sin(t * math.pi), ab_z - 0.68), 0.016, 0.016, COL["steel"], sides=5)
            metal.cylinder((px, py, ab_z + 0.66), (px, y_ne + 1.44 * math.sin(t * math.pi), ab_z + 0.68), 0.016, 0.016, COL["steel"], sides=5)
    add_box_col("teal_arch_bridge", (ab_x, y_ne + 0.72, ab_z), (3.6, 1.45, 1.5))

    # E6. Landscape Structures Hedra® Hexagonal Geometric Toddler Climber (toddler_climber.jpg!) at (39.2, -6.5)
    hx, hz = 39.2, -6.5
    def add_hedra_pod(cx: float, cy: float, cz: float, r: float, depth: float, yaw: float, panel_front: str, panel_side: str):
        cyw, syw = math.cos(yaw), math.sin(yaw)
        def hp(lx, ly, lz):
            return (cx + lx * cyw + lz * syw, cy + ly, cz - lx * syw + lz * cyw)
        # Front & back hexagonal silver tube frames + connecting struts
        front_ring = [hp(r * math.cos(k * math.tau / 6.0 + math.pi / 6.0), r * math.sin(k * math.tau / 6.0 + math.pi / 6.0), depth * 0.5) for k in range(7)]
        back_ring = [hp(r * math.cos(k * math.tau / 6.0 + math.pi / 6.0), r * math.sin(k * math.tau / 6.0 + math.pi / 6.0), -depth * 0.5) for k in range(7)]
        metal.tube(front_ring, 0.068, COL["silver"], sides=7)
        metal.tube(back_ring, 0.068, COL["silver"], sides=7)
        for k in range(6):
            metal.cylinder(front_ring[k], back_ring[k], 0.062, 0.062, COL["silver"], sides=7)
            # Side enclosure panels (alternating teal/orange/silver)
            if k in (0, 1, 2):
                gloss.quad(front_ring[k], front_ring[k + 1], back_ring[k + 1], back_ring[k], panel_side, mult=0.98)
        # Signature hexagonal colored front accent panel (bright terracotta orange or teal — toddler_climber.jpg!)
        fc = hp(0.0, 0.0, depth * 0.5 - 0.02)
        for k in range(6):
            gloss.tri(fc, front_ring[k], front_ring[k + 1], panel_front, mult=1.02)
            gloss_far.tri(fc, front_ring[k], front_ring[k + 1], panel_front, mult=1.02)
        # Support legs to turf
        for sx in (-r * 0.72, r * 0.72):
            for sz in (-depth * 0.45, depth * 0.45):
                p_top = hp(sx, -r * 0.72, sz)
                metal.cylinder((p_top[0], y_ne - 0.08, p_top[2]), p_top, 0.062, 0.062, COL["silver"], sides=7)

    # Lower teal hexagonal pod + Upper orange hexagonal pod
    add_hedra_pod(hx - 1.55, y_ne + 1.15, hz + 0.35, 0.95, 1.18, 0.25, COL["teal"], COL["silver"])
    add_hedra_pod(hx + 0.65, y_ne + 1.85, hz - 0.35, 1.18, 1.38, -0.18, COL["orange"], COL["teal"])
    # Orange-railed black belt bridge descending from upper pod (toddler_climber.jpg right!)
    br_p0, br_p1 = (hx + 1.55, y_ne + 1.35, hz - 0.1), (hx + 3.75, y_ne + 0.25, hz + 0.85)
    for sz_b in (-0.42, 0.42):
        gloss.cylinder((br_p0[0], br_p0[1] + 0.55, br_p0[2] + sz_b), (br_p1[0], br_p1[1] + 0.55, br_p1[2] + sz_b), 0.045, 0.045, COL["orange"], sides=7)
        gloss.cylinder((br_p0[0], br_p0[1], br_p0[2] + sz_b), (br_p1[0], br_p1[1], br_p1[2] + sz_b), 0.042, 0.042, COL["orange"], sides=7)
    for k in range(6):
        t = (k + 0.5) / 6.0
        gloss.box((br_p0[0] + (br_p1[0] - br_p0[0]) * t, br_p0[1] + (br_p1[1] - br_p0[1]) * t, br_p0[2] + (br_p1[2] - br_p0[2]) * t), (0.30, 0.05, 0.80), COL["charcoal"], yaw=-0.38)
    # Golden-yellow toddler double slide exiting from the Hedra climber toward NW/SW
    add_open_slide([
        (hx - 2.1, y_ne + 1.12, hz - 0.25),
        (hx - 3.0, y_ne + 0.82, hz - 0.75),
        (hx - 3.9, y_ne + 0.40, hz - 1.25),
        (hx - 4.4, y_ne + 0.22, hz - 1.55),
    ], width=0.92)
    # Note: paint yellow toddler slide accent rails
    gloss.cylinder((hx - 2.1, y_ne + 1.35, hz - 0.75), (hx - 4.3, y_ne + 0.42, hz - 2.05), 0.055, 0.055, COL["yellow_play"], sides=7)
    gloss.cylinder((hx - 2.1, y_ne + 1.35, hz + 0.22), (hx - 4.3, y_ne + 0.42, hz - 1.05), 0.055, 0.055, COL["yellow_play"], sides=7)
    add_box_col("hedra_toddler_climber", (hx + 0.3, y_ne + 1.45, hz), (5.8, 2.9, 2.8))

    # E7. Large White Hipped Shade Canopy + Baby/Young Toddler Play Village (vimeo_cleveland_poster.jpg top-right!)
    wc_x, wc_z = 49.8, -6.5
    wc_sz = 7.4
    wc_eave, wc_peak = 3.15, 4.55
    for sx in (-wc_sz * 0.48, wc_sz * 0.48):
        for sz in (-wc_sz * 0.48, wc_sz * 0.48):
            gloss.cylinder((wc_x + sx, y_ne - 0.1, wc_z + sz), (wc_x + sx, y_ne + wc_eave, wc_z + sz), 0.10, 0.10, COL["white_shade"], sides=8)
            gloss_far.cylinder((wc_x + sx, y_ne - 0.1, wc_z + sz), (wc_x + sx, y_ne + wc_eave, wc_z + sz), 0.11, 0.11, COL["white_shade"], sides=5)
            add_cyl_col(f"white_canopy_col_{int(sx)}_{int(sz)}", (wc_x + sx, y_ne + wc_eave * 0.5, wc_z + sz), 0.15, wc_eave)
    canopy.pyramid_canopy((wc_x, y_ne, wc_z), wc_sz, wc_sz, wc_eave, wc_peak, COL["white_shade"], scallop=0.16, segs=4)
    canopy_far.pyramid_canopy((wc_x, y_ne, wc_z), wc_sz, wc_sz, wc_eave, wc_peak, COL["white_shade"], scallop=0.0, segs=1)

    # Under the large white canopy:
    # (1) Yellow/Teal Baby Play Dome Climber (vimeo_cleveland_poster.jpg top-right!)
    bd_x, bd_z = wc_x - 1.0, wc_z - 1.1
    for a_deg in (0, 60, 120):
        a = math.radians(a_deg)
        arch = [(bd_x + 1.35 * math.cos(k * math.pi / 10.0) * math.cos(a), y_ne + 1.55 * math.sin(k * math.pi / 10.0), bd_z + 1.35 * math.cos(k * math.pi / 10.0) * math.sin(a)) for k in range(11)]
        gloss.tube(arch, 0.055, COL["yellow_play"], sides=6)
    gloss.box((bd_x, y_ne + 0.52, bd_z), (1.35, 0.08, 1.35), COL["teal"])
    add_cyl_col("baby_dome_climber", (bd_x, y_ne + 0.78, bd_z), 1.38, 1.55)

    # (2) Mini Teal Baby Swing Frame (2 tot buckets under white canopy)
    ms_x, ms_z = wc_x + 1.85, wc_z + 0.85
    for sz_s in (-1.35, 1.35):
        gloss.cylinder((ms_x - 0.65, y_ne - 0.05, ms_z + sz_s), (ms_x, y_ne + 2.15, ms_z + sz_s), 0.055, 0.055, COL["teal"], sides=7)
        gloss.cylinder((ms_x + 0.65, y_ne - 0.05, ms_z + sz_s), (ms_x, y_ne + 2.15, ms_z + sz_s), 0.055, 0.055, COL["teal"], sides=7)
    gloss.cylinder((ms_x, y_ne + 2.15, ms_z - 1.45), (ms_x, y_ne + 2.15, ms_z + 1.45), 0.062, 0.062, COL["teal"], sides=7)
    for dz_s in (-0.58, 0.58):
        for sgn in (-0.18, 0.18):
            metal.cylinder((ms_x, y_ne + 0.62, ms_z + dz_s + sgn), (ms_x, y_ne + 2.12, ms_z + dz_s + sgn), 0.010, 0.010, COL["steel"], sides=5)
        gloss.cylinder((ms_x, y_ne + 0.48, ms_z + dz_s), (ms_x, y_ne + 0.78, ms_z + dz_s), 0.20, 0.22, COL["yellow_play"], sides=9)
    add_box_col("mini_baby_swings", (ms_x, y_ne + 1.05, ms_z), (1.4, 2.15, 2.9))

    # (3) Zoo Animal Seek-and-Find & Educational Panels (white frame, colorful graphic accent tiles)
    for idx_p, (px, pz, pyaw) in enumerate(((wc_x - 1.6, wc_z + 1.85, 0.2), (25.0, -8.5, -0.35))):
        gloss.cylinder((px - 0.65 * math.cos(pyaw), y_ne - 0.05, pz + 0.65 * math.sin(pyaw)), (px - 0.65 * math.cos(pyaw), y_ne + 1.38, pz + 0.65 * math.sin(pyaw)), 0.045, 0.045, COL["teal"], sides=6)
        gloss.cylinder((px + 0.65 * math.cos(pyaw), y_ne - 0.05, pz - 0.65 * math.sin(pyaw)), (px + 0.65 * math.cos(pyaw), y_ne + 1.38, pz - 0.65 * math.sin(pyaw)), 0.045, 0.045, COL["teal"], sides=6)
        gloss.box((px, y_ne + 0.92, pz), (1.28, 0.82, 0.09), COL["white_shade"], yaw=pyaw)
        gloss.box((px, y_ne + 0.92, pz), (1.06, 0.62, 0.11), COL["teal_light"] if idx_p == 0 else COL["yellow_play"], yaw=pyaw)
        add_box_col(f"zoo_panel_{idx_p}", (px, y_ne + 0.72, pz), (1.35, 1.42, 0.25), yaw=pyaw)

    # E8. Teal/Yellow Spring Balance Rider (vimeo_cleveland_poster.jpg bottom-right!)
    sr_x, sr_z = 44.5, -1.8
    gloss.cylinder((sr_x, y_ne, sr_z), (sr_x, y_ne + 0.32, sr_z), 0.10, 0.10, COL["charcoal"], sides=8)
    gloss.box((sr_x, y_ne + 0.42, sr_z), (2.2, 0.14, 0.26), COL["teal"], yaw=-0.22)
    for end in (-0.95, 0.95):
        gloss.box((sr_x + end * math.cos(-0.22), y_ne + 0.56, sr_z - end * math.sin(-0.22)), (0.36, 0.12, 0.34), COL["yellow_play"], yaw=-0.22)

    # =========================================================================
    # F. VERIFIED PARK AMENITIES: BIKE RACKS & ADA WATER FOUNTAINS ("K" in MKSK plan)
    # =========================================================================
    # 6 inverted-U brushed-steel bike racks on NE concrete bike parking pad
    for i in range(6):
        rx = 54.4 + i * 1.15
        rz = 13.3
        ry = gy(rx, rz) + 0.055
        u_pts = [
            (rx, ry - 0.05, rz - 0.35), (rx, ry + 0.62, rz - 0.35),
            (rx, ry + 0.80, rz - 0.18), (rx, ry + 0.80, rz + 0.18),
            (rx, ry + 0.62, rz + 0.35), (rx, ry - 0.05, rz + 0.35),
        ]
        metal.tube(u_pts, 0.028, COL["steel"], sides=7)
    add_box_col("bike_parking_racks", (57.3, gy(57.3, 13.3) + 0.45, 13.3), (6.4, 0.90, 0.85))

    # 2 Dual-height ADA drinking water fountains + bottle fillers ("K" near each shelter)
    for idx_f, (fx, fz) in enumerate(((-57.0, -10.8), (60.2, -10.8))):
        fy = gy(fx, fz)
        gloss.cylinder((fx, fy - 0.08, fz), (fx, fy + 1.12, fz), 0.15, 0.14, COL["bronze_dark"], sides=10)
        gloss.cylinder((fx + 0.36, fy + 0.72, fz), (fx + 0.36, fy + 0.86, fz), 0.22, 0.20, COL["bronze_dark"], sides=10)
        gloss.box((fx + 0.18, fy + 0.78, fz), (0.36, 0.10, 0.16), COL["bronze_dark"])
        metal.cylinder((fx, fy + 1.12, fz), (fx, fy + 1.18, fz), 0.14, 0.13, COL["silver"], sides=10)
        metal.cylinder((fx + 0.36, fy + 0.86, fz), (fx + 0.36, fy + 0.91, fz), 0.19, 0.18, COL["silver"], sides=10)
        add_cyl_col(f"water_fountain_{idx_f}", (fx + 0.12, fy + 0.60, fz), 0.42, 1.20)

    mats = [
        {"name": "cp_gloss", "doubleSided": True, "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.06, "roughnessFactor": 0.32}},
        {"name": "cp_metal", "doubleSided": True, "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.72, "roughnessFactor": 0.34}},
        {"name": "cp_canopy", "doubleSided": True, "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0, "roughnessFactor": 0.86}},
        {"name": "cp_skylight", "doubleSided": True, "alphaMode": "BLEND", "pbrMetallicRoughness": {"baseColorFactor": [0.85, 0.94, 1.0, 0.38], "metallicFactor": 0.05, "roughnessFactor": 0.12}},
    ]
    entries = [
        gloss.to_glb_entry(),
        metal.to_glb_entry(),
        canopy.to_glb_entry(),
        sky.to_glb_entry(),
        gloss_far.to_glb_entry(),
        canopy_far.to_glb_entry(),
    ]
    return entries, mats


# ---------------------------------------------------------------------------
# 3. REUSABLE 30'x45' PICNIC SHELTER (cleveland_play_shelter.glb)
# Verified from MKSK plan ("New shelter (30x45) and concrete pad") & spiral_slide.jpg background!
# ---------------------------------------------------------------------------
def build_shelter() -> tuple[list[dict], list[dict], list[dict]]:
    # Material 0: park_grounds.gdshader (sRGB) for concrete pad, stone piers, timber soffit, tables, warm lights
    # Material 1: PBR metallic dark-charcoal standing-seam hipped roof (linear)
    grounds = MeshBuilder("shelter_grounds", 0, linear_color=False)
    roof = MeshBuilder("shelter_roof", 1, linear_color=True)
    grounds_far = MeshBuilder("shelter_grounds_far", 0, linear_color=False)
    roof_far = MeshBuilder("shelter_roof_far", 1, linear_color=True)

    # 30 ft x 45 ft (9.14 m x 13.72 m) roof footprint + concrete pad (10.6 m x 15.2 m)
    pad_w, pad_l = 10.6, 15.2
    col_x, col_z = 3.85, 5.70  # 8 steel columns with stone piers (2 rows x 4 columns)
    roof_w, roof_l = 9.8, 14.4
    eave_y, ridge_y = 3.10, 4.95
    ridge_half_l = (roof_l - roof_w) * 0.5  # classic 45-deg hipped roof ridge!

    # Concrete pad (top at y = +0.08, skirt down to y = -0.85)
    pad_poly = Polygon(GEO.shelter_pad_poly(0.0, 0.0, pad_w * 0.5, pad_l * 0.5))
    grounds.flat_poly(pad_poly, lambda x, z: 0.08, COL["concrete"], K_CONCRETE, skirt_depth=0.92, skirt_colour=COL["curb"], uv_scale=1.0)
    grounds_far.flat_poly(pad_poly, lambda x, z: 0.08, COL["concrete"], K_CONCRETE, skirt_depth=0.92, skirt_colour=COL["curb"], uv_scale=1.0)

    # 8 Columns: stacked-stone lower pier (0.08 -> 1.05 m) + dark-bronze steel post (1.05 -> 3.05 m) + knee braces
    col_zs = [-col_z, -col_z / 3.0, col_z / 3.0, col_z]
    for sx in (-col_x, col_x):
        for cz in col_zs:
            # Stone pier + limestone cap
            grounds.box((sx, 0.56, cz), (0.52, 0.98, 0.52), COL["stone_a"], kind=K_STONE)
            grounds.box((sx, 1.08, cz), (0.58, 0.09, 0.58), COL["stone_cap"], kind=K_STONE, mult=1.04)
            # Steel column
            grounds.box((sx, 2.06, cz), (0.20, 1.96, 0.20), COL["bronze_dark"], kind=K_PAINT)
            grounds_far.box((sx, 1.56, cz), (0.30, 3.04, 0.30), COL["bronze_dark"], kind=K_PAINT)
            # Steel knee braces
            for dz_b in (-0.85, 0.85):
                if abs(cz + dz_b) <= col_z + 0.1:
                    grounds.cylinder((sx, 2.38, cz), (sx, 2.98, cz + dz_b), 0.045, 0.045, COL["bronze_dark"], sides=6)
        # Longitudinal perimeter steel ring beams
        grounds.box((sx, 3.02, 0.0), (0.22, 0.24, col_z * 2.0 + 0.3), COL["bronze_dark"], kind=K_PAINT)
    # Cross tie beams
    for cz in col_zs:
        grounds.box((0.0, 2.98, cz), (col_x * 2.0 + 0.2, 0.20, 0.18), COL["bronze_dark"], kind=K_PAINT)

    # Hipped Standing-Seam Dark Metal Roof + Warm Timber Soffit Underneath
    hw, hl = roof_w * 0.5, roof_l * 0.5
    c0, c1, c2, c3 = (-hw, eave_y, -hl), (hw, eave_y, -hl), (hw, eave_y, hl), (-hw, eave_y, hl)
    r0, r1 = (0.0, ridge_y, -ridge_half_l), (0.0, ridge_y, ridge_half_l)

    for mb_r, seams in ((roof, True), (roof_far, False)):
        # 4 hipped roof planes (top surface)
        mb_r.quad(c0, r0, r1, c3, COL["roof_metal"], mult=1.02)
        mb_r.quad(r0, c1, c2, r1, COL["roof_metal"], mult=0.96)
        mb_r.tri(c0, c1, r0, COL["roof_metal"], mult=0.92)
        mb_r.tri(c2, c3, r1, COL["roof_metal"], mult=1.06)
        # Fascia rim band around all 4 eaves
        for a, b in ((c0, c1), (c1, c2), (c2, c3), (c3, c0)):
            mb_r.quad(a, b, (b[0], b[1] - 0.18, b[2]), (a[0], a[1] - 0.18, a[2]), COL["bronze_dark"], mult=0.90)
        if seams:
            # Raised standing seams + hip/ridge caps
            mb_r.cylinder(r0, r1, 0.06, 0.06, COL["roof_seam"], sides=6)
            for corner, rpt in ((c0, r0), (c1, r0), (c2, r1), (c3, r1)):
                mb_r.cylinder(corner, rpt, 0.048, 0.048, COL["roof_seam"], sides=6)
            for k in range(1, 13):
                zz = -hl + roof_l * k / 13.0
                for sx in (-1.0, 1.0):
                    # Intersect roof plane along z=zz
                    if abs(zz) <= ridge_half_l:
                        p_hi = (0.0, ridge_y + 0.02, zz)
                    else:
                        t_hip = (hl - abs(zz)) / (hl - ridge_half_l)
                        p_hi = (sx * hw * (1.0 - t_hip), eave_y + (ridge_y - eave_y) * t_hip + 0.02, zz)
                    p_lo = (sx * hw, eave_y + 0.02, zz)
                    mb_r.cylinder(p_lo, p_hi, 0.022, 0.022, COL["roof_seam"], sides=4)

    # Warm wood tongue-and-groove underside ceiling
    drop = np.array([0.0, -0.14, 0.0])
    grounds.quad(np.array(c3) + drop, np.array(r1) + drop, np.array(r0) + drop, np.array(c0) + drop, COL["roof_soffit"], mult=0.94, kind=K_WOOD)
    grounds.quad(np.array(r1) + drop, np.array(c2) + drop, np.array(c1) + drop, np.array(r0) + drop, COL["roof_soffit"], mult=0.90, kind=K_WOOD)
    grounds.tri(np.array(r0) + drop, np.array(c1) + drop, np.array(c0) + drop, COL["roof_soffit"], mult=0.88, kind=K_WOOD)
    grounds.tri(np.array(r1) + drop, np.array(c3) + drop, np.array(c2) + drop, COL["roof_soffit"], mult=0.96, kind=K_WOOD)

    # 6 Heavy Park Picnic Tables inside shelter (2 columns x 3 rows)
    table_spots = []
    for tx_t in (-1.75, 1.75):
        for tz_t in (-3.8, 0.0, 3.8):
            table_spots.append((tx_t, tz_t))
            # Tabletop + 2 benches + dark steel A-frames
            grounds.box((tx_t, 0.80, tz_t), (0.86, 0.065, 2.35), COL["picnic_wood"], kind=K_WOOD)
            for sgn in (-0.74, 0.74):
                grounds.box((tx_t + sgn, 0.50, tz_t), (0.30, 0.055, 2.35), COL["picnic_wood"], kind=K_WOOD)
            for ez in (-0.82, 0.82):
                grounds.cylinder((tx_t - 0.65, 0.08, tz_t + ez), (tx_t - 0.22, 0.77, tz_t + ez), 0.036, 0.036, COL["bronze_dark"], sides=6)
                grounds.cylinder((tx_t + 0.65, 0.08, tz_t + ez), (tx_t + 0.22, 0.77, tz_t + ez), 0.036, 0.036, COL["bronze_dark"], sides=6)
                grounds.box((tx_t, 0.45, tz_t + ez), (1.68, 0.05, 0.05), COL["bronze_dark"])
            grounds_far.box((tx_t, 0.78, tz_t), (0.90, 0.10, 2.35), COL["picnic_wood"], kind=K_WOOD)

    # 2 Park Trash/Recycling Bins + 4 Warm Ceiling Pendant Lights
    for bz in (-6.1, 6.1):
        grounds.cylinder((2.85, 0.08, bz), (2.85, 1.02, bz), 0.28, 0.31, COL["bin_green"], sides=10)
        grounds.cylinder((2.85, 1.02, bz), (2.85, 1.12, bz), 0.33, 0.22, COL["bronze_dark"], sides=10)
    for pz in (-3.6, 0.0, 3.6):
        grounds.cylinder((0.0, 3.05, pz), (0.0, 4.75, pz), 0.022, 0.022, COL["bronze_dark"], sides=5)
        grounds.sphere((0.0, 2.98, pz), 0.16, 0.11, 0.16, COL["lamp_globe"], segs=8, rings=5, kind=K_LAMP, uv_glow=1.0)

    # Shelter local colliders (columns + roof canopy + 6 tables)
    shelter_cols = [
        {"kind": "box", "name": "roof", "pos": [0.0, 3.65, 0.0], "size": [roof_w, 1.10, roof_l], "yaw": 0.0},
    ]
    for sx in (-col_x, col_x):
        for cz in col_zs:
            shelter_cols.append({"kind": "box", "name": "col", "pos": [round(sx, 3), 1.56, round(cz, 3)], "size": [0.56, 3.0, 0.56], "yaw": 0.0})
    for tx_t, tz_t in table_spots:
        shelter_cols.append({"kind": "box", "name": "table", "pos": [round(tx_t, 3), 0.46, round(tz_t, 3)], "size": [1.80, 0.80, 2.38], "yaw": 0.0})

    mats = [
        {"name": "shelter_grounds", "doubleSided": True, "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0, "roughnessFactor": 0.88}},
        {"name": "shelter_roof", "doubleSided": True, "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.55, "roughnessFactor": 0.42}},
    ]
    return [grounds.to_glb_entry(), roof.to_glb_entry(), grounds_far.to_glb_entry(), roof_far.to_glb_entry()], mats, shelter_cols


def build_all() -> dict:
    terrain = GEO.TerrainSampler(apply_grade=True)
    plan: dict = {
        "name": "Cleveland Park Zoo Entry Playground (2026 Renovation)",
        "origin_world": [GEO.ORIGIN_X, BASE_Y, GEO.ORIGIN_Z],
        "yaw_rad": round(GEO.YAW, 6),
        "grade_pads": GEO.GRADE_PADS,
        "keep_rings": GEO.keep_rings_world(),
        "replaced_buildings": GEO.REPLACED_SHELTERS,
        "shelters": [],
        "lamps": [],
        "seats": [],
        "slides": [],
        "colliders": [],
        "shelter_colliders_local": [],
        "stats": {},
    }

    grounds_entries, grounds_mats = build_grounds(terrain, plan)
    equip_entries, equip_mats = build_equipment(terrain, plan)
    shelter_entries, shelter_mats, shelter_cols = build_shelter()
    plan["shelter_colliders_local"] = shelter_cols

    for sh in GEO.SHELTERS:
        wx, wz = GEO.to_world_xz(sh["lx"], sh["lz"])
        plan["shelters"].append({
            "id": sh["id"],
            "label": sh["label"],
            "world": [round(wx, 2), round(sh["y"], 3), round(wz, 2)],
            "local": [sh["lx"], round(sh["y"] - BASE_Y, 3), sh["lz"]],
            "yaw_world": round(GEO.YAW + sh["lyaw"], 6),
        })
        # Also register 4 shelter picnic seats & 2 ceiling light pool points
        for tx_t in (-1.75, 1.75):
            for tz_t in (-3.8, 3.8):
                sx_w, sz_w = GEO.to_world_xz(sh["lx"] + tx_t + 0.74, sh["lz"] + tz_t)
                plan["seats"].append([round(sx_w, 2), round(sh["y"] + 0.54, 2), round(sz_w, 2), round(GEO.YAW + math.pi * 0.5, 4)])
        for lz_l in (-3.6, 3.6):
            lx_w, lz_w = GEO.to_world_xz(sh["lx"], sh["lz"] + lz_l)
            plan["lamps"].append([round(lx_w, 2), round(sh["y"] + 2.95, 2), round(lz_w, 2)])

    OUT_DIR = GEO.OUT_DIR
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    b_g = write_glb(OUT_DIR / "cleveland_play_grounds.glb", grounds_entries, grounds_mats)
    b_e = write_glb(OUT_DIR / "cleveland_play_equip.glb", equip_entries, equip_mats)
    b_s = write_glb(OUT_DIR / "cleveland_play_shelter.glb", shelter_entries, shelter_mats)

    def count_tris(entries):
        return {e["name"]: int(len(e["idx"]) // 3) for e in entries}

    plan["stats"] = {
        "grounds_bytes": b_g,
        "equip_bytes": b_e,
        "shelter_bytes": b_s,
        "grounds_tris": count_tris(grounds_entries),
        "equip_tris": count_tris(equip_entries),
        "shelter_tris": count_tris(shelter_entries),
        "collider_count": len(plan["colliders"]) + 2 * len(shelter_cols),
        "lamp_count": len(plan["lamps"]),
        "seat_count": len(plan["seats"]),
    }

    (OUT_DIR / "cleveland_play_plan.json").write_text(json.dumps(plan, indent=2) + "\n")
    return plan


if __name__ == "__main__":
    p = build_all()
    print("Built Cleveland Park Zoo Entry Playground assets:")
    print(json.dumps(p["stats"], indent=2))
