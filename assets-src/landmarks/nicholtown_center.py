#!/usr/bin/env python3
"""Procedural architectural generator for the renovated Nicholtown Community Center
(112 Rebecca Street, Greenville, SC 29607) in the Swamp Rabbit Surfers metre frame.

Produces:
  - game/assets/v3/nicholtown/nicholtown_center.glb   (near/far LODs, night_glow, -colonly colliders)
  - game/assets/v3/nicholtown/nicholtown_center.json  (pivot, pads, floor grid, keep rings, exclusions, lights)

Coordinate convention (world-aligned, yaw = 0):
  Pivot (world):  X = 2042.6 m (East), Y = 13.85 m (Main Center finished floor), Z = 531.4 m (South)
  Local axes:     +X = East (toward Rebecca St at x = +31.9), +Y = Up, +Z = South (toward parking & gym)

Public references (visual reference only; zero photographic pixels shipped):
  - City of Greenville Nicholtown Community Center Renovation (reopened April 2026)
  - Greenville County & City GIS building footprints near 34.84066, -82.3788
  - Game 4 m elevation heightmap (game/data/heightmap_4m.{bin,json})

Usage:
  python3 assets-src/landmarks/nicholtown_center.py
"""
from __future__ import annotations

import json
import math
import random
import struct
import tempfile
import zlib
from contextlib import contextmanager
from pathlib import Path

import numpy as np
from shapely import affinity, constrained_delaunay_triangles
from shapely.geometry import LineString, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "game/assets/v3/nicholtown"
GLB_PATH = OUT_DIR / "nicholtown_center.glb"
JSON_PATH = OUT_DIR / "nicholtown_center.json"
FONT_SANS = ROOT / "game/ui/fonts/sourcesans3/SourceSans3.ttf"

# World pivot (map pin X=2042.6, Z=531.4; finished main floor Y=13.85 m above game ground_m=275.5)
PIVOT_X = 2042.6
PIVOT_Y = 13.85
PIVOT_Z = 531.4

# Surface material kind IDs encoded in TEXCOORD_1.x (matched by game/world/nicholtown_center.gdshader)
K_PAINT = 0         # Smooth architectural metal trim, dark fascia, handrails, sign frame
K_MULCH = 1         # Dark shredded bark mulch beds
K_CONCRETE = 2      # Brushed concrete plaza, ADA ramp, walks, masonry base
K_SIDING = 3        # Horizontal light warm-gray fiber-cement lap siding
K_PLANT = 4         # Ornamental lilies, shrubs, perennials with subtle wind sway
K_LAMP = 5          # Warm glowing lanterns, soffit downlights, night interior glow
K_BRICK = 6         # Warm multi-tone civic brick wainscot (gym wing)
K_WOOD = 7          # Warm vertical cedar wood-slat cladding & Douglas-fir rafters/soffit
K_GLASS = 8         # Dark low-E storefront & clerestory glazing with Fresnel reflection
K_GREEN_SCREEN = 9  # Signature chartreuse/lime perforated architectural feature panel
K_METAL_PANEL = 10  # Vertical ribbed architectural metal wall & standing-seam roof panels
K_SIGN_FACE = 11    # Semi-gloss civic monument sign graphics

# Palette (sRGB hex, converted to linear RGB in vertex COLOR_0 for glTF 2.0 spec compliance)
C_CHARCOAL = "24282d"
C_DARK_FRAME = "1e2227"
C_STEEL = "2d3136"
C_LAP_SIDING = "d8d7d1"
C_LAP_SHADE = "c5c4bd"
C_CONCRETE = "dfd9cc"
C_CONCRETE_DARK = "bcb6a8"
C_BASE_MASONRY = "b7b3aa"
C_CEDAR = "c98448"
C_CEDAR_DARK = "a36532"
C_RAFTER = "8f572b"
C_SOFFIT = "d4975a"
C_GREEN_PANEL = "92c83e"
C_GREEN_FRAME = "2a2e33"
C_GLASS = "18242e"
C_GLASS_TINT = "223544"
C_INTERIOR_WARM = "f5c98a"
C_ROOF_MEMBRANE = "6b6d6e"
C_ROOF_METAL = "515860"
C_GYM_BRICK = "8e533e"
C_GYM_METAL = "c7c5be"
C_TACTILE_RED = "9e3f35"
C_MULCH = "4a3425"
C_SIGN_PURPLE = "2a1d5e"
C_SIGN_GREEN = "2c7c4a"
C_SIGN_LIME = "88c53f"
C_SIGN_BLUE = "2e9ad6"
C_WHITE = "f7f5ef"
C_CREAM = "f0eadb"
C_WARM_GLOW = "ffd798"


def srgb_to_linear(v: float) -> float:
    v = max(0.0, min(1.0, v))
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def rgb(hex_col: str, light: float = 1.0) -> tuple[float, float, float, float]:
    r = srgb_to_linear(min(1.0, int(hex_col[0:2], 16) / 255.0 * light))
    g = srgb_to_linear(min(1.0, int(hex_col[2:4], 16) / 255.0 * light))
    b = srgb_to_linear(min(1.0, int(hex_col[4:6], 16) / 255.0 * light))
    return (r, g, b, 1.0)


def mix_hex(a: str, b: str, t: float) -> str:
    pa = [int(a[i:i + 2], 16) for i in (0, 2, 4)]
    pb = [int(b[i:i + 2], 16) for i in (0, 2, 4)]
    return "".join(f"{max(0, min(255, round(pa[i] + (pb[i] - pa[i]) * t))):02x}" for i in range(3))


# ---------------------------------------------------------------------------
# Terrain sampler (exact 4 m game heightmap + our site pad grading)
# ---------------------------------------------------------------------------
class TerrainSampler:
    def __init__(self):
        meta = json.loads((ROOT / "game/data/heightmap_4m.json").read_text())
        raw = zlib.decompress((ROOT / "game/data/heightmap_4m.bin").read_bytes())
        self.cols = int(meta["cols"])
        self.rows = int(meta["rows"])
        self.ox = float(meta["top_left_x_m"])
        self.oz = float(meta["top_left_z_m"])
        self.px = float(meta["px_m"])
        self.arr = np.frombuffer(raw, dtype=np.float16).reshape((self.rows, self.cols)).astype(np.float32)

    def raw_world(self, wx: float, wz: float) -> float:
        fx = (wx - self.ox) / self.px - 0.5
        fz = (wz - self.oz) / self.px - 0.5
        ix = max(0, min(self.cols - 2, int(math.floor(fx))))
        iz = max(0, min(self.rows - 2, int(math.floor(fz))))
        tx = max(0.0, min(1.0, fx - ix))
        tz = max(0.0, min(1.0, fz - iz))
        y00 = float(self.arr[iz, ix])
        y10 = float(self.arr[iz, ix + 1])
        y01 = float(self.arr[iz + 1, ix])
        y11 = float(self.arr[iz + 1, ix + 1])
        return (y00 * (1.0 - tx) + y10 * tx) * (1.0 - tz) + (y01 * (1.0 - tx) + y11 * tx) * tz

    def graded_local(self, lx: float, lz: float) -> float:
        """Height in local metres (relative to PIVOT_Y) matching nicholtown_center.gd::grade()."""
        wy = self.raw_world(PIVOT_X + lx, PIVOT_Z + lz)
        y = wy - PIVOT_Y
        y = _apply_pad_blend(lx, lz, y)
        return y


def _smoothstep(edge0: float, edge1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - edge0) / max(1e-6, edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def _rect_sdf(x: float, z: float, x0: float, z0: float, x1: float, z1: float) -> float:
    dx = max(x0 - x, 0.0, x - x1)
    dz = max(z0 - z, 0.0, z - z1)
    return math.hypot(dx, dz)


# Grading pads in local coordinates: (x0, z0, x1, z1, target_y_local, inner_blend, outer_blend)
GRADE_PADS = [
    # Main renovated community center + entry plaza + covered porch (y_local = 0.0 -> world 13.85 m)
    (-16.2, -16.2, 16.0, 14.0, 0.0, 0.5, 6.0),
    # South Gym / Recreation Wing pad (y_local = -0.85 -> world 13.00 m)
    (-23.5, 17.5, -0.2, 53.0, -0.85, 0.5, 6.0),
    # North park picnic shelter pad (y_local = +0.95 -> world 14.80 m)
    (-12.8, -32.4, -4.6, -25.4, 0.95, 0.4, 4.5),
]


def _apply_pad_blend(lx: float, lz: float, y: float) -> float:
    # Protect Rebecca Street & its west sidewalk (x_local >= 24.0) from any grading drift
    street_protect = 1.0 - _smoothstep(19.5, 24.0, lx)
    if street_protect <= 0.0:
        return y
    best_w = 0.0
    best_y = y
    for x0, z0, x1, z1, ty, r_in, r_out in GRADE_PADS:
        d = _rect_sdf(lx, lz, x0, z0, x1, z1)
        if d >= r_out:
            continue
        w = (1.0 - _smoothstep(r_in, r_out, d)) * street_protect
        if w > best_w:
            best_w = w
            best_y = ty
    return y + (best_y - y) * best_w


# ---------------------------------------------------------------------------
# Minimal Geometry & glTF 2.0 Binary Writer
# ---------------------------------------------------------------------------
class MeshBuilder:
    def __init__(self, name: str, collision_only: bool = False):
        self.name = name
        self.collision_only = collision_only
        self.pos: list[tuple[float, float, float]] = []
        self.nrm: list[tuple[float, float, float]] = []
        self.col: list[tuple[float, float, float, float]] = []
        self.uv: list[tuple[float, float]] = []
        self.uv2: list[tuple[float, float]] = []
        self.idx: list[int] = []

    @property
    def tris(self) -> int:
        return len(self.idx) // 3

    def v(self, p, n, c, uv=(0.0, 0.0), kind=K_PAINT, extra=0.0) -> int:
        self.pos.append((float(p[0]), float(p[1]), float(p[2])))
        if not self.collision_only:
            self.nrm.append((float(n[0]), float(n[1]), float(n[2])))
            self.col.append(c)
            self.uv.append((float(uv[0]), float(uv[1])))
            self.uv2.append((float(kind), float(extra)))
        return len(self.pos) - 1

    def fan(self, pts, colour: str = C_WHITE, kind: int = K_PAINT, light=1.0,
            uv=None, extra: float = 0.0, normals=None):
        p = [np.asarray(q, dtype=float) for q in pts]
        if len(p) < 3:
            return
        n = np.zeros(3)
        for a, b in zip(p, p[1:] + p[:1]):
            n += np.cross(a, b)
        ln = float(np.linalg.norm(n))
        if ln < 1e-9:
            return
        n /= ln
        lights = light if isinstance(light, (list, tuple)) else [light] * len(p)
        ids = []
        for i, q in enumerate(p):
            ni = normals[i] if normals else n
            uvi = uv[i] if uv else (0.0, 0.0)
            ids.append(self.v(q, ni, rgb(colour, lights[i]), uvi, kind, extra))
        for i in range(1, len(ids) - 1):
            self.idx.extend((ids[0], ids[i], ids[i + 1]))

    def quad(self, p0, p1, p2, p3, colour: str = C_WHITE, kind: int = K_PAINT,
             light=1.0, uv=None, extra: float = 0.0):
        self.fan([p0, p1, p2, p3], colour, kind, light, uv, extra)

    def box_part(self, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float,
                 colour: str = C_WHITE, kind: int = K_PAINT, light: float = 1.0,
                 extra: float = 0.0, skip: set[str] | None = None,
                 top_colour: str | None = None, top_kind: int | None = None,
                 uv_scale: float = 1.0):
        """Axis-aligned box with outward-facing CCW faces and metre-scaled UVs."""
        if x1 <= x0 or y1 <= y0 or z1 <= z0:
            return
        sk = skip or set()
        w, h, d = (x1 - x0) * uv_scale, (y1 - y0) * uv_scale, (z1 - z0) * uv_scale
        tc = top_colour or colour
        tk = kind if top_kind is None else top_kind
        # +Y top
        if "top" not in sk:
            self.quad((x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1),
                      tc, tk, light * 1.04, [(0, 0), (w, 0), (w, d), (0, d)], extra)
        # -Y bottom
        if "bottom" not in sk:
            self.quad((x0, y0, z1), (x1, y0, z1), (x1, y0, z0), (x0, y0, z0),
                      colour, kind, light * 0.72, [(0, 0), (w, 0), (w, d), (0, d)], extra)
        # +X east
        if "east" not in sk:
            self.quad((x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1),
                      colour, kind, light * 1.00, [(0, 0), (d, 0), (d, h), (0, h)], extra)
        # -X west
        if "west" not in sk:
            self.quad((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0),
                      colour, kind, light * 0.92, [(0, 0), (d, 0), (d, h), (0, h)], extra)
        # +Z south
        if "south" not in sk:
            self.quad((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1),
                      colour, kind, light * 0.98, [(0, 0), (w, 0), (w, h), (0, h)], extra)
        # -Z north
        if "north" not in sk:
            self.quad((x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0),
                      colour, kind, light * 0.88, [(0, 0), (w, 0), (w, h), (0, h)], extra)

    def prism_quad(self, p0, p1, p2, p3, y_bot0, y_bot1, y_bot2, y_bot3,
                   colour: str, kind: int = K_CONCRETE, top_colour: str | None = None,
                   top_kind: int | None = None, extra: float = 0.0):
        """Sloped 3D quad slab with top face at p0..p3 (CCW from above: (x,y,z)) and skirt down to y_bot."""
        tc = top_colour or colour
        tk = kind if top_kind is None else top_kind
        # Compute metre UVs along top
        p = [np.asarray(q, float) for q in (p0, p1, p2, p3)]
        u_len = float(np.linalg.norm(p[1] - p[0]))
        v_len = float(np.linalg.norm(p[3] - p[0]))
        # Ensure upward normal
        n_test = np.cross(p[1] - p[0], p[2] - p[0])
        if n_test[1] < 0:
            p = p[::-1]
            yb = [y_bot3, y_bot2, y_bot1, y_bot0]
        else:
            yb = [y_bot0, y_bot1, y_bot2, y_bot3]
        self.quad(p[0], p[1], p[2], p[3], tc, tk, 1.02, [(0, 0), (u_len, 0), (u_len, v_len), (0, v_len)], extra)
        # Side skirts
        for i in range(4):
            j = (i + 1) % 4
            a_top, b_top = p[i], p[j]
            a_bot = (a_top[0], yb[i], a_top[2])
            b_bot = (b_top[0], yb[j], b_top[2])
            elen = float(math.hypot(b_top[0] - a_top[0], b_top[2] - a_top[2]))
            eh = max(abs(a_top[1] - yb[i]), abs(b_top[1] - yb[j]))
            self.quad(b_top, a_top, a_bot, b_bot, colour, kind, 0.88,
                      [(0, eh), (elen, eh), (elen, 0), (0, 0)], extra)

    def grid(self, rows, colour, kind: int = K_PAINT, light=None, closed: bool = False,
             uv=None, extra: float = 0.0):
        P = np.asarray(rows, dtype=float)
        r, c = P.shape[:2]
        n = np.zeros_like(P)
        for i in range(r - 1):
            for j in range(c if closed else c - 1):
                a, b, d, e = P[i, j], P[i, (j + 1) % c], P[i + 1, (j + 1) % c], P[i + 1, j]
                f = np.cross(d - a, e - b)
                for q in ((i, j), (i, (j + 1) % c), (i + 1, (j + 1) % c), (i + 1, j)):
                    n[q] += f
        n /= np.maximum(1e-9, np.linalg.norm(n, axis=2, keepdims=True))
        base = len(self.pos)
        for i in range(r):
            for j in range(c):
                lv = light(i, j) if callable(light) else (light if light is not None else 1.0)
                col = colour(i, j) if callable(colour) else colour
                uvi = uv(i, j) if callable(uv) else (0.0, 0.0)
                self.v(P[i, j], n[i, j], rgb(col, lv), uvi, kind, extra)
        for i in range(r - 1):
            for j in range(c if closed else c - 1):
                a = base + i * c + j
                b = base + i * c + (j + 1) % c
                d = base + (i + 1) * c + (j + 1) % c
                e = base + (i + 1) * c + j
                self.idx.extend((a, b, d, a, d, e))

    def tube(self, pts, radius: float, colour: str, sides: int = 8, kind: int = K_PAINT,
             cap: bool = False, extra: float = 0.0):
        P = [np.asarray(p, float) for p in pts]
        rows = []
        for i, p in enumerate(P):
            t = P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]
            ln = float(np.linalg.norm(t))
            if ln < 1e-9:
                t = np.array((0.0, 1.0, 0.0))
            else:
                t /= ln
            ref = (0.0, 1.0, 0.0) if abs(t[1]) < 0.9 else (1.0, 0.0, 0.0)
            u = np.cross(t, ref)
            u /= max(1e-9, float(np.linalg.norm(u)))
            w = np.cross(t, u)
            rows.append([p + radius * (math.cos(a) * u + math.sin(a) * w)
                         for a in np.arange(sides) * math.tau / sides])
        self.grid(rows, colour, kind, closed=True, extra=extra)
        if cap:
            self.fan(rows[0][::-1], colour, kind, 0.9, extra=extra)
            self.fan(rows[-1], colour, kind, 1.0, extra=extra)

    def cylinder(self, p0, p1, radius: float, colour: str, sides: int = 8, kind: int = K_PAINT, cap: bool = True):
        self.tube([p0, p1], radius, colour, sides, kind, cap=cap)

    def extrude_poly_2d(self, shape: Polygon, z0: float, z1: float, colour: str,
                        side_colour: str | None = None, kind: int = K_SIGN_FACE,
                        light: float = 1.0, extra: float = 0.0):
        """Extrude a 2D shapely Polygon (x, y) along +Z from z0 to z1."""
        sc = side_colour or mix_hex(colour, "181818", 0.30)
        geoms = [g for g in getattr(shape, "geoms", [shape]) if isinstance(g, Polygon) and g.area > 1e-7]
        for g in geoms:
            g = orient(g, 1.0)
            seen: dict[tuple[float, float], int] = {}
            for tri in constrained_delaunay_triangles(g).geoms:
                k = []
                for x, y in list(orient(tri, 1.0).exterior.coords)[:3]:
                    key = (round(x, 5), round(y, 5))
                    if key not in seen:
                        seen[key] = self.v((x, y, z1), (0.0, 0.0, 1.0), rgb(colour, light), (x, y), kind, extra)
                    k.append(seen[key])
                self.idx.extend(k)
            if z1 - z0 > 1e-4:
                for ring in [g.exterior] + list(g.interiors):
                    pts = list(ring.coords)
                    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
                        self.quad((ax, ay, z0), (bx, by, z0), (bx, by, z1), (ax, ay, z1),
                                  sc, kind, light * 0.85, extra=extra)

    def to_dict(self) -> dict:
        out = {
            "name": self.name,
            "pos": np.asarray(self.pos, dtype=np.float32),
            "idx": np.asarray(self.idx, dtype=np.uint32),
            "collision_only": self.collision_only,
        }
        if not self.collision_only:
            out["nrm"] = np.asarray(self.nrm, dtype=np.float32)
            out["col"] = np.asarray(self.col, dtype=np.float32)
            out["uv"] = np.asarray(self.uv, dtype=np.float32)
            out["uv2"] = np.asarray(self.uv2, dtype=np.float32)
        return out


@contextmanager
def placed(m: MeshBuilder, at=(0.0, 0.0, 0.0), yaw: float = 0.0):
    """Transform vertices added inside this block by yaw around +Y then translation `at`."""
    k = len(m.pos)
    yield
    if len(m.pos) > k:
        cy, sy = math.cos(yaw), math.sin(yaw)
        R = np.array(((cy, 0.0, sy), (0.0, 1.0, 0.0), (-sy, 0.0, cy)), dtype=float)
        P = np.asarray(m.pos[k:], dtype=float) @ R.T + np.asarray(at, dtype=float)
        m.pos[k:] = [tuple(p) for p in P]
        if not m.collision_only:
            N = np.asarray(m.nrm[k:], dtype=float) @ R.T
            m.nrm[k:] = [tuple(n) for n in N]


def write_glb(path: Path, meshes: list[dict], material_name: str = "nicholtown_center") -> int:
    def _pad(b: bytes, c: bytes = b"\0") -> bytes:
        return b + c * ((4 - len(b) % 4) % 4)

    bin_ = bytearray()
    views, accs, gmeshes, nodes = [], [], [], []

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

    for m in meshes:
        if len(m["pos"]) == 0 or len(m["idx"]) == 0:
            continue
        attrs = {"POSITION": add(m["pos"].astype(np.float32), 34962, 5126, "VEC3", True)}
        if not m.get("collision_only"):
            attrs["NORMAL"] = add(m["nrm"].astype(np.float32), 34962, 5126, "VEC3")
            attrs["COLOR_0"] = add(m["col"].astype(np.float32), 34962, 5126, "VEC4")
            attrs["TEXCOORD_0"] = add(m["uv"].astype(np.float32), 34962, 5126, "VEC2")
            attrs["TEXCOORD_1"] = add(m["uv2"].astype(np.float32), 34962, 5126, "VEC2")
        prim = {"attributes": attrs, "indices": add(m["idx"].astype(np.uint32), 34963, 5125, "SCALAR"), "mode": 4}
        if not m.get("collision_only"):
            prim["material"] = 0
        gmeshes.append({"name": m["name"], "primitives": [prim]})
        nodes.append({"name": m["name"], "mesh": len(gmeshes) - 1})

    doc = {
        "asset": {"version": "2.0", "generator": "swamp-rabbit-surfers assets-src/landmarks/nicholtown_center.py"},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": gmeshes,
        "materials": [{
            "name": material_name,
            "doubleSided": True,
            "pbrMetallicRoughness": {
                "baseColorFactor": [1.0, 1.0, 1.0, 1.0],
                "metallicFactor": 0.05,
                "roughnessFactor": 0.82,
            },
        }],
        "accessors": accs,
        "bufferViews": views,
        "buffers": [{"byteLength": len(bin_)}],
    }
    js = _pad(json.dumps(doc, separators=(",", ":")).encode(), b" ")
    bb = bytes(bin_)
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(bb))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(bb), 0x004E4942) + bb
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_bytes(out)
    tmp.replace(path)
    return len(out)


# ---------------------------------------------------------------------------
# Crisp 3D Vector Typography (SourceSans3 Bold)
# ---------------------------------------------------------------------------
_FONT_PROP = None


def _get_font():
    global _FONT_PROP
    if _FONT_PROP is None:
        from fontTools.ttLib import TTFont
        from fontTools.varLib.instancer import instantiateVariableFont
        from matplotlib.font_manager import FontProperties

        f = TTFont(FONT_SANS)
        have = {a.axisTag: a for a in f["fvar"].axes}
        spec = {t: (780 if t == "wght" else a.defaultValue) for t, a in have.items()}
        p = Path(tempfile.mkdtemp()) / "nicholtown_sans_bold.ttf"
        instantiateVariableFont(f, spec).save(p)
        _FONT_PROP = FontProperties(fname=str(p))
    return _FONT_PROP


def make_text_poly(text: str, height: float, spread: float = 0.09, stout: float = 0.75,
                   simplify_tol: float = 0.0022) -> tuple[Polygon, float]:
    from matplotlib.textpath import TextPath

    fp = _get_font()
    cap_h = TextPath((0, 0), "H", size=100, prop=fp).get_extents().height
    k = height / cap_h
    x = 0.0
    glyphs = []
    for ch in text:
        if ch == " ":
            x += height * 0.38
            continue
        rings = [Polygon(p).buffer(0) for p in TextPath((0, 0), ch, size=100, prop=fp).to_polygons() if len(p) > 3]
        if not rings:
            x += height * 0.25
            continue
        rings.sort(key=lambda r: -r.area)
        g = Polygon()
        for r in rings:
            g = g.difference(r) if (not g.is_empty and g.contains(r.representative_point())) else g.union(r)
        g = g.buffer(stout)
        if g.is_empty:
            continue
        x0, _, x1, _ = g.bounds
        glyphs.append(affinity.translate(affinity.scale(g, k, k, origin=(0, 0)), x - x0 * k, 0.0).simplify(simplify_tol))
        x += (x1 - x0) * k + height * spread
    w = max(0.01, x - height * spread)
    merged = unary_union([affinity.translate(g, -w / 2.0, -height / 2.0) for g in glyphs])
    return merged, w


def add_words(m: MeshBuilder, text: str, at: tuple[float, float], height: float, colour: str,
              z_face: float, depth: float = 0.022, max_width: float | None = None,
              align: str = "center", kind: int = K_SIGN_FACE, stout: float = 0.75,
              simplify_tol: float = 0.0022):
    g, w = make_text_poly(text, height, stout=stout, simplify_tol=simplify_tol)
    s = min(1.0, max_width / w) if max_width else 1.0
    g = affinity.scale(g, s, s, origin=(0, 0))
    actual_w = w * s
    dx = 0.0
    if align == "right":
        dx = -actual_w / 2.0
    elif align == "left":
        dx = actual_w / 2.0
    g = affinity.translate(g, at[0] + dx, at[1])
    m.extrude_poly_2d(g, z_face - depth, z_face, colour, mix_hex(colour, "202020", 0.25), kind)


def disc_2d(x: float, y: float, r: float, n: int = 20) -> Polygon:
    return Polygon([(x + r * math.cos(a), y + r * math.sin(a)) for a in np.arange(n) * math.tau / n])


# ---------------------------------------------------------------------------
# Architectural Helpers
# ---------------------------------------------------------------------------
def add_window_bay(m: MeshBuilder, night: MeshBuilder, face: str, coord: float,
                   u0: float, u1: float, y0: float, y1: float,
                   cols: int = 2, rows: int = 2, frame_t: float = 0.075,
                   recess: float = 0.08, near: bool = True, glow_strength: float = 0.55):
    """Add a proud-framed dark-aluminum window bay on an axis-aligned wall face.
    Glass sits cleanly just outside the solid wall plane (+0.022 m) inside a projecting
    dark aluminum surround (0.00..+0.095 m) so solid walls never bleed through the glazing."""
    # face in ('east', 'west', 'south', 'north'); coord = fixed x or z; u = along wall
    def box_uv(ua, ub, ya, yb, d0, d1, col, kind=K_PAINT, extra=0.0):
        # d > 0 projects outward from wall plane `coord`
        if face == "east":
            m.box_part(coord + d0, ya, ua, coord + d1, yb, ub, col, kind, extra=extra)
        elif face == "west":
            m.box_part(coord - d1, ya, ua, coord - d0, yb, ub, col, kind, extra=extra)
        elif face == "south":
            m.box_part(ua, ya, coord + d0, ub, yb, coord + d1, col, kind, extra=extra)
        elif face == "north":
            m.box_part(ua, ya, coord - d1, ub, yb, coord - d0, col, kind, extra=extra)

    # Outer projecting surround frame (creates crisp architectural shadow reveal around glass)
    box_uv(u0, u1, y0, y0 + frame_t, -0.02, recess + 0.02, C_DARK_FRAME)
    box_uv(u0, u1, y1 - frame_t, y1, -0.02, recess + 0.02, C_DARK_FRAME)
    box_uv(u0, u0 + frame_t, y0, y1, -0.02, recess + 0.02, C_DARK_FRAME)
    box_uv(u1 - frame_t, u1, y0, y1, -0.02, recess + 0.02, C_DARK_FRAME)
    # Subtle concrete/metal sill
    box_uv(u0 - 0.04, u1 + 0.04, y0 - 0.06, y0, -0.02, recess + 0.05, C_CONCRETE_DARK, K_CONCRETE)

    # Glass pane (cleanly in front of solid wall plane at +0.022 m; night_glow at +0.032 m behind mullions)
    gl_u0, gl_u1 = u0 + frame_t * 0.85, u1 - frame_t * 0.85
    gl_y0, gl_y1 = y0 + frame_t * 0.85, y1 - frame_t * 0.85
    g_off = 0.022
    n_off = 0.032
    if face == "east":
        m.quad((coord + g_off, gl_y0, gl_u1), (coord + g_off, gl_y0, gl_u0),
               (coord + g_off, gl_y1, gl_u0), (coord + g_off, gl_y1, gl_u1),
               C_GLASS, K_GLASS, 1.0, [(0, 0), (gl_u1 - gl_u0, 0), (gl_u1 - gl_u0, gl_y1 - gl_y0), (0, gl_y1 - gl_y0)],
               extra=glow_strength)
        if near:
            night.quad((coord + n_off, gl_y0 + 0.02, gl_u1 - 0.02),
                       (coord + n_off, gl_y0 + 0.02, gl_u0 + 0.02),
                       (coord + n_off, gl_y1 - 0.02, gl_u0 + 0.02),
                       (coord + n_off, gl_y1 - 0.02, gl_u1 - 0.02),
                       C_INTERIOR_WARM, K_LAMP, 1.0, [(glow_strength, 0.0)] * 4)
    elif face == "west":
        m.quad((coord - g_off, gl_y0, gl_u0), (coord - g_off, gl_y0, gl_u1),
               (coord - g_off, gl_y1, gl_u1), (coord - g_off, gl_y1, gl_u0),
               C_GLASS, K_GLASS, 1.0, [(0, 0), (gl_u1 - gl_u0, 0), (gl_u1 - gl_u0, gl_y1 - gl_y0), (0, gl_y1 - gl_y0)],
               extra=glow_strength)
        if near:
            night.quad((coord - n_off, gl_y0 + 0.02, gl_u0 + 0.02),
                       (coord - n_off, gl_y0 + 0.02, gl_u1 - 0.02),
                       (coord - n_off, gl_y1 - 0.02, gl_u1 - 0.02),
                       (coord - n_off, gl_y1 - 0.02, gl_u0 + 0.02),
                       C_INTERIOR_WARM, K_LAMP, 1.0, [(glow_strength, 0.0)] * 4)
    elif face == "south":
        m.quad((gl_u0, gl_y0, coord + g_off), (gl_u1, gl_y0, coord + g_off),
               (gl_u1, gl_y1, coord + g_off), (gl_u0, gl_y1, coord + g_off),
               C_GLASS, K_GLASS, 1.0, [(0, 0), (gl_u1 - gl_u0, 0), (gl_u1 - gl_u0, gl_y1 - gl_y0), (0, gl_y1 - gl_y0)],
               extra=glow_strength)
        if near:
            night.quad((gl_u0 + 0.02, gl_y0 + 0.02, coord + n_off),
                       (gl_u1 - 0.02, gl_y0 + 0.02, coord + n_off),
                       (gl_u1 - 0.02, gl_y1 - 0.02, coord + n_off),
                       (gl_u0 + 0.02, gl_y1 - 0.02, coord + n_off),
                       C_INTERIOR_WARM, K_LAMP, 1.0, [(glow_strength, 0.0)] * 4)
    elif face == "north":
        m.quad((gl_u1, gl_y0, coord - g_off), (gl_u0, gl_y0, coord - g_off),
               (gl_u0, gl_y1, coord - g_off), (gl_u1, gl_y1, coord - g_off),
               C_GLASS, K_GLASS, 1.0, [(0, 0), (gl_u1 - gl_u0, 0), (gl_u1 - gl_u0, gl_y1 - gl_y0), (0, gl_y1 - gl_y0)],
               extra=glow_strength)
        if near:
            night.quad((gl_u1 - 0.02, gl_y0 + 0.02, coord - n_off),
                       (gl_u0 + 0.02, gl_y0 + 0.02, coord - n_off),
                       (gl_u0 + 0.02, gl_y1 - 0.02, coord - n_off),
                       (gl_u1 - 0.02, gl_y1 - 0.02, coord - n_off),
                       C_INTERIOR_WARM, K_LAMP, 1.0, [(glow_strength, 0.0)] * 4)

    if near:
        for i in range(1, cols):
            u = gl_u0 + (gl_u1 - gl_u0) * i / cols
            box_uv(u - 0.032, u + 0.032, gl_y0, gl_y1, 0.015, recess + 0.01, C_DARK_FRAME)
        for j in range(1, rows):
            y = gl_y0 + (gl_y1 - gl_y0) * j / rows
            box_uv(gl_u0, gl_u1, y - 0.032, y + 0.032, 0.015, recess + 0.01, C_DARK_FRAME)


# ---------------------------------------------------------------------------
# 1. Main Renovated Community Center + Entrance Pavilion + Covered Porch
# ---------------------------------------------------------------------------
def build_main_center(m: MeshBuilder, night: MeshBuilder, col_bldg: MeshBuilder,
                      col_walk: MeshBuilder, near: bool = True):
    """Build the 2026 renovated Nicholtown Community Center (112 Rebecca St)."""
    # --- A. Main building shell (county 2029.0..2054.4, 515.6..542.0 -> local x=-13.6..10.8, z=-15.8..10.6) ---
    # Deep masonry/concrete foundation skirt down to y = -2.2 so terrain never gaps
    m.box_part(-13.65, -2.20, -15.85, 10.85, 0.72, 10.65, C_BASE_MASONRY, K_CONCRETE, skip={"top", "bottom"})
    # Precast concrete water-table sill band
    m.box_part(-13.70, 0.70, -15.90, 10.90, 0.80, 10.70, C_CONCRETE, K_CONCRETE)
    # Main horizontal fiber-cement lap siding body (y = 0.80 .. 4.65 m -> 15.3 ft)
    m.box_part(-13.60, 0.80, -15.80, 10.80, 4.65, 10.60, C_LAP_SIDING, K_SIDING,
               top_colour=C_ROOF_MEMBRANE, top_kind=K_CONCRETE)
    # Dark charcoal parapet coping around main roof perimeter
    m.box_part(-13.72, 4.58, -15.92, 10.92, 4.82, 10.72, C_CHARCOAL, K_PAINT,
               top_colour=C_ROOF_MEMBRANE, top_kind=K_CONCRETE)
    # Subtle horizontal architectural reveal trim at top of main wall
    if near:
        m.box_part(-13.66, 4.46, -15.86, 10.86, 4.58, 10.66, C_DARK_FRAME, K_PAINT)
        # Corner vertical trim boards
        for cx in (-13.62, 10.82):
            for cz in (-15.82, 10.62):
                m.box_part(cx - 0.08, 0.80, cz - 0.08, cx + 0.08, 4.58, cz + 0.08, C_CHARCOAL, K_PAINT)
        # Recessed rooftop HVAC screen box (set back well from roof edge)
        m.box_part(-7.5, 4.82, -10.0, -0.5, 5.75, -3.5, C_LAP_SHADE, K_METAL_PANEL, top_colour=C_ROOF_METAL)
        m.box_part(-7.58, 5.70, -10.08, -0.42, 5.82, -3.42, C_CHARCOAL, K_PAINT)

    # Windows on Main Wing (East north of pavilion, North, West park-facing, South)
    # East wall north of entrance pavilion (matches center2.jpg: dark-framed window just right of green panel!)
    for za, zb in ((-14.2, -11.2), (-9.6, -6.6), (-4.9, -2.0)):
        add_window_bay(m, night, "east", 10.80, za, zb, 1.05, 3.35, cols=3, rows=2, near=near, glow_strength=0.60)
    # North wall (facing north parking lot & picnic shelter)
    for xa, xb in ((-11.2, -7.8), (-5.6, -2.2), (0.2, 3.6), (5.8, 8.8)):
        add_window_bay(m, night, "north", -15.80, xa, xb, 1.25, 3.35, cols=3, rows=2, near=near, glow_strength=0.45)
    # West park-facing wall (multipurpose room & teen lounge overlooking park)
    for za, zb in ((-12.8, -8.8), (-6.8, -2.8), (-0.8, 3.6), (5.2, 8.6)):
        add_window_bay(m, night, "west", -13.60, za, zb, 0.95, 3.40, cols=3, rows=2, near=near, glow_strength=0.65)
    # South wall west of entrance pavilion (opening onto covered porch)
    for xa, xb in ((-11.6, -7.6), (-5.6, -1.6), (0.4, 3.8)):
        add_window_bay(m, night, "south", 10.60, xa, xb, 0.90, 3.15, cols=3, rows=2, near=near, glow_strength=0.65)

    # --- B. Renovated Hero Entrance Pavilion (East-Southeast Corner — matches center1.jpg & center2.jpg!) ---
    # Pavilion core sits at x = +5.2 .. +12.4, z = -1.2 .. +9.4
    # Concrete base plinth under pavilion
    m.box_part(5.20, -2.20, -1.20, 12.45, 0.02, 9.45, C_CONCRETE_DARK, K_CONCRETE, skip={"bottom"})

    # Roof height function: dramatic upswept shed roof tilting UP toward South (+Z, parking side)
    # matching the unmistakable center2.jpg silhouette and exposed timber rafters!
    # At South-East corner (x=14.65, z=11.2): soffit = 6.10 m, top = 6.78 m
    # At North-East corner (x=14.65, z=-2.4): soffit = 4.65 m, top = 5.33 m
    def pav_soffit_y(x: float, z: float) -> float:
        tz = (z - (-2.4)) / (11.2 - (-2.4))
        tx = (x - 4.6) / (14.65 - 4.6)
        return 4.38 + 1.45 * tz + 0.27 * tx

    # Solid pavilion rear/north enclosure behind the glazing & green panel
    # Upper vertical warm cedar wood-slat volume (y = 3.62 up to roof soffit)
    px0, px1 = 5.20, 12.40
    pz0, pz1 = -1.20, 9.40
    # Four sloped-top upper cedar walls
    y_ne = pav_soffit_y(px1, pz0) + 0.08
    y_se = pav_soffit_y(px1, pz1) + 0.08
    y_nw = pav_soffit_y(px0, pz0) + 0.08
    y_sw = pav_soffit_y(px0, pz1) + 0.08
    y_clerestory_top = 3.64
    # East upper cedar face
    m.quad((px1, y_clerestory_top, pz1), (px1, y_clerestory_top, pz0), (px1, y_ne, pz0), (px1, y_se, pz1),
           C_CEDAR, K_WOOD, 1.02, [(0, 0), (pz1 - pz0, 0), (pz1 - pz0, y_ne - y_clerestory_top), (0, y_se - y_clerestory_top)])
    # South upper cedar face
    m.quad((px0, y_clerestory_top, pz1), (px1, y_clerestory_top, pz1), (px1, y_se, pz1), (px0, y_sw, pz1),
           C_CEDAR, K_WOOD, 0.98, [(0, 0), (px1 - px0, 0), (px1 - px0, y_se - y_clerestory_top), (0, y_sw - y_clerestory_top)])
    # North upper cedar face
    m.quad((px1, y_clerestory_top, pz0), (px0, y_clerestory_top, pz0), (px0, y_nw, pz0), (px1, y_ne, pz0),
           C_CEDAR_DARK, K_WOOD, 0.88, [(0, 0), (px1 - px0, 0), (px1 - px0, y_nw - y_clerestory_top), (0, y_ne - y_clerestory_top)])
    # West closure above main roof
    m.quad((px0, 4.55, pz0), (px0, 4.55, pz1), (px0, y_sw, pz1), (px0, y_nw, pz0),
           C_CEDAR_DARK, K_WOOD, 0.84, [(0, 0), (pz1 - pz0, 0), (pz1 - pz0, 1.2), (0, 1.2)])

    # Sculpted vertical cedar wood batten slats on East & South clerestory (near LOD — catches golden hour sun!)
    if near:
        for z in np.arange(1.30, 9.35, 0.24):
            yt = pav_soffit_y(px1, float(z)) + 0.04
            col_s = C_CEDAR if int(round(z * 10)) % 2 == 0 else mix_hex(C_CEDAR, C_CEDAR_DARK, 0.22)
            m.box_part(px1, y_clerestory_top, float(z) - 0.05, px1 + 0.045, yt, float(z) + 0.05,
                       col_s, K_WOOD, skip={"west", "top", "bottom"})
        for x in np.arange(5.35, 12.35, 0.24):
            yt = pav_soffit_y(float(x), pz1) + 0.04
            col_s = C_CEDAR if int(round(x * 10)) % 2 == 0 else mix_hex(C_CEDAR, C_CEDAR_DARK, 0.22)
            m.box_part(float(x) - 0.05, y_clerestory_top, pz1, float(x) + 0.05, yt, pz1 + 0.045,
                       col_s, K_WOOD, skip={"north", "top", "bottom"})

    # Dark anodized horizontal header band between clerestory glass and wood cladding
    m.box_part(px0 - 0.04, 3.52, pz0 - 0.04, px1 + 0.06, 3.68, pz1 + 0.06, C_DARK_FRAME, K_PAINT)

    # Lower interior backing core behind vestibule glass (gives realistic indoor depth!)
    m.box_part(px0, 0.0, pz0, px1 - 0.90, 3.54, pz1 - 0.90, C_CONCRETE, K_CONCRETE, light=0.72)
    # Recessed lobby warm interior walls (visible softly behind glass)
    m.box_part(px1 - 0.90, 0.0, 1.25, px1 - 0.82, 3.50, 8.50, C_INTERIOR_WARM, K_PAINT, light=0.65)
    m.box_part(6.00, 0.0, pz1 - 0.90, px1 - 0.85, 3.50, pz1 - 0.82, C_INTERIOR_WARM, K_PAINT, light=0.65)

    # East Storefront Glazing & Double Entrance Doors (z = +1.25 .. +9.40, y = 0.0 .. 3.54)
    # Continuous glass plane on East storefront
    m.quad((px1 - 0.06, 0.04, 9.34), (px1 - 0.06, 0.04, 1.28),
           (px1 - 0.06, 3.52, 1.28), (px1 - 0.06, 3.52, 9.34),
           C_GLASS, K_GLASS, 1.0, [(0, 0), (8.06, 0), (8.06, 3.48), (0, 3.48)], extra=0.85)
    # South Storefront Glazing wrapping corner (x = +6.00 .. +12.34, y = 0.0 .. 3.54)
    m.quad((6.02, 0.04, pz1 - 0.06), (12.34, 0.04, pz1 - 0.06),
           (12.34, 3.52, pz1 - 0.06), (6.02, 3.52, pz1 - 0.06),
           C_GLASS, K_GLASS, 1.0, [(0, 0), (6.32, 0), (6.32, 3.48), (0, 3.48)], extra=0.85)

    # Night-only warm lobby glow behind storefront glass
    if near:
        night.quad((px1 - 0.14, 0.12, 9.25), (px1 - 0.14, 0.12, 1.38),
                   (px1 - 0.14, 3.44, 1.38), (px1 - 0.14, 3.44, 9.25),
                   C_INTERIOR_WARM, K_LAMP, 1.0, [(0.75, 0.0)] * 4)
        night.quad((6.10, 0.12, pz1 - 0.14), (12.25, 0.12, pz1 - 0.14),
                   (12.25, 3.44, pz1 - 0.14), (6.10, 3.44, pz1 - 0.14),
                   C_INTERIOR_WARM, K_LAMP, 1.0, [(0.75, 0.0)] * 4)

    # Storefront dark charcoal aluminum mullions & doors (East face)
    east_mullions_z = [1.25, 2.70, 4.15, 5.30, 6.45, 7.90, 9.35]
    for mz in east_mullions_z:
        hw = 0.09 if mz in (1.25, 9.35) else (0.065 if mz in (4.15, 6.45) else 0.048)
        m.box_part(px1 - 0.14, 0.0, mz - hw, px1 + 0.06, 3.56, mz + hw, C_DARK_FRAME, K_PAINT)
    # East horizontal rails: base kickplate, door push-bar, canopy transom bar
    m.box_part(px1 - 0.14, 0.0, 1.25, px1 + 0.06, 0.22, 9.40, C_DARK_FRAME, K_PAINT)
    m.box_part(px1 - 0.14, 2.58, 1.25, px1 + 0.06, 2.74, 9.40, C_DARK_FRAME, K_PAINT)
    if near:
        # Door center stiles & silver metallic pull handles on double doors (z = 4.15..6.45)
        m.box_part(px1 - 0.10, 0.0, 5.24, px1 + 0.04, 2.60, 5.36, C_DARK_FRAME, K_PAINT)
        for hz in (5.10, 5.50):
            m.cylinder((px1 + 0.12, 0.92, hz), (px1 + 0.12, 1.48, hz), 0.020, "d2d6dc", 6)
            for hy in (0.98, 1.42):
                m.cylinder((px1 + 0.02, hy, hz), (px1 + 0.12, hy, hz), 0.015, "b8bec6", 6)
        # Mid-height horizontal push bars across sidelights
        m.box_part(px1 - 0.09, 1.12, 1.28, px1 + 0.02, 1.20, 4.12, C_DARK_FRAME, K_PAINT)
        m.box_part(px1 - 0.09, 1.12, 6.48, px1 + 0.02, 1.20, 9.32, C_DARK_FRAME, K_PAINT)
        # Crisp 3D "112" address numerals centered on East transom glass above entrance doors!
        m.box_part(px1 + 0.01, 2.94, 4.90, px1 + 0.04, 3.38, 5.70, C_DARK_FRAME, K_PAINT)
        with placed(m, (px1 + 0.055, 3.16, 5.30), math.pi / 2.0):
            add_words(m, "112", (0.0, 0.0), 0.28, C_WHITE, 0.025, depth=0.02, kind=K_PAINT, stout=0.95, simplify_tol=0.003)

    # South face mullions (x = +6.0 .. +12.4)
    for mx in (6.00, 7.60, 9.20, 10.80, 12.34):
        hw = 0.09 if mx in (6.00, 12.34) else 0.055
        m.box_part(mx - hw, 0.0, pz1 - 0.14, mx + hw, 3.56, pz1 + 0.06, C_DARK_FRAME, K_PAINT)
    m.box_part(6.00, 0.0, pz1 - 0.14, 12.40, 0.22, pz1 + 0.06, C_DARK_FRAME, K_PAINT)
    m.box_part(6.00, 2.58, pz1 - 0.14, 12.40, 2.74, pz1 + 0.06, C_DARK_FRAME, K_PAINT)
    if near:
        m.box_part(6.00, 1.12, pz1 - 0.09, 12.34, 1.20, pz1 + 0.02, C_DARK_FRAME, K_PAINT)

    # Thin cantilevered dark charcoal metal entry awning/canopy (projects 1.15 m on East & South!)
    m.box_part(px1 - 0.02, 2.60, 1.20, px1 + 1.18, 2.73, 10.55, C_CHARCOAL, K_PAINT)
    m.box_part(5.90, 2.60, pz1 - 0.02, px1 + 1.18, 2.73, pz1 + 1.15, C_CHARCOAL, K_PAINT)
    if near:
        # Subtle recessed canopy downlight lenses under East awning
        for lz in (3.0, 5.3, 7.6):
            m.box_part(px1 + 0.50, 2.585, lz - 0.09, px1 + 0.68, 2.605, lz + 0.09, C_WARM_GLOW, K_LAMP, extra=0.8)
            night.box_part(px1 + 0.48, 2.58, lz - 0.10, px1 + 0.70, 2.60, lz + 0.10, C_WARM_GLOW, K_LAMP)

    # --- Signature Chartreuse / Lime-Green Textured Architectural Feature Panel (center2.jpg!) ---
    # Mounted vertically on East face north of vestibule: z = -1.08 .. +1.12, y = 0.92 .. 4.78
    gp_z0, gp_z1 = -1.08, 1.12
    gp_y0, gp_y1 = 0.92, 4.78
    # Dark charcoal reveal frame & backing wall behind green panel
    m.box_part(10.80, 0.0, -1.25, px1 + 0.02, 4.86, 1.28, C_CHARCOAL, K_PAINT)
    # Dark steel perimeter trim framing the green screen
    m.box_part(px1, gp_y0 - 0.12, gp_z0 - 0.12, px1 + 0.18, gp_y1 + 0.12, gp_z1 + 0.12, C_GREEN_FRAME, K_PAINT)
    # Vibrant chartreuse perforated/textured architectural screen face
    m.box_part(px1 + 0.14, gp_y0, gp_z0, px1 + 0.24, gp_y1, gp_z1, C_GREEN_PANEL, K_GREEN_SCREEN,
               skip={"west"}, uv_scale=1.0)
    if near:
        # Subtle vertical & horizontal architectural panel seams on the green feature screen
        for gz in np.linspace(gp_z0 + 0.36, gp_z1 - 0.36, 5):
            m.box_part(px1 + 0.23, gp_y0, float(gz) - 0.014, px1 + 0.26, gp_y1, float(gz) + 0.014,
                       mix_hex(C_GREEN_PANEL, C_CHARCOAL, 0.28), K_PAINT, skip={"west"})
        for gy in np.linspace(gp_y0 + 0.48, gp_y1 - 0.48, 7):
            m.box_part(px1 + 0.23, float(gy) - 0.014, gp_z0, px1 + 0.26, float(gy) + 0.014, gp_z1,
                       mix_hex(C_GREEN_PANEL, C_CHARCOAL, 0.28), K_PAINT, skip={"west"})
        # Two cast-concrete low pedestals/bollards flanking the bike rack directly under the green panel (center2.jpg!)
        for bz in (-0.84, 0.88):
            m.box_part(px1 + 0.10, 0.0, bz - 0.28, px1 + 0.66, 0.68, bz + 0.28, C_CONCRETE_DARK, K_CONCRETE)
            m.box_part(px1 + 0.07, 0.66, bz - 0.31, px1 + 0.69, 0.74, bz + 0.31, C_CONCRETE, K_CONCRETE)
        # Three black steel inverted-U bike rack loops between pedestals
        for rz in (-0.36, 0.02, 0.40):
            pts = [(px1 + 0.48, 0.0, rz - 0.12), (px1 + 0.48, 0.72, rz - 0.12),
                   (px1 + 0.48, 0.80, rz - 0.06), (px1 + 0.48, 0.80, rz + 0.06),
                   (px1 + 0.48, 0.72, rz + 0.12), (px1 + 0.48, 0.0, rz + 0.12)]
            m.tube(pts, 0.022, C_STEEL, 6)

    # --- Iconic Overhanging Sloped Shed Roof with Deep Dark Fascia & Exposed Warm Wood Rafters ---
    rx0, rx1 = 4.60, 14.65
    rz0, rz1 = -2.40, 11.20
    thick = 0.68  # Bold 0.68 m charcoal fascia matching center2.jpg silhouette!
    c_nw = (rx0, pav_soffit_y(rx0, rz0), rz0)
    c_ne = (rx1, pav_soffit_y(rx1, rz0), rz0)
    c_se = (rx1, pav_soffit_y(rx1, rz1), rz1)
    c_sw = (rx0, pav_soffit_y(rx0, rz1), rz1)
    t_nw = (rx0, c_nw[1] + thick, rz0)
    t_ne = (rx1, c_ne[1] + thick, rz0)
    t_se = (rx1, c_se[1] + thick, rz1)
    t_sw = (rx0, c_sw[1] + thick, rz1)
    # Warm wood tongue-and-groove soffit underside (facing down)
    m.quad(c_sw, c_se, c_ne, c_nw, C_SOFFIT, K_WOOD, 0.92,
           [(0, 0), (rx1 - rx0, 0), (rx1 - rx0, rz1 - rz0), (0, rz1 - rz0)])
    # Standing-seam roof deck top (facing up)
    m.quad(t_nw, t_ne, t_se, t_sw, C_ROOF_METAL, K_METAL_PANEL, 1.02,
           [(0, 0), (rx1 - rx0, 0), (rx1 - rx0, rz1 - rz0), (0, rz1 - rz0)])
    # Four deep dark charcoal fascia faces
    m.quad(c_se, c_ne, t_ne, t_se, C_CHARCOAL, K_PAINT, 1.00)  # East front fascia
    m.quad(c_sw, c_se, t_se, t_sw, C_CHARCOAL, K_PAINT, 0.96)  # South fascia
    m.quad(c_ne, c_nw, t_nw, t_ne, C_CHARCOAL, K_PAINT, 0.88)  # North fascia
    m.quad(c_nw, c_sw, t_sw, t_nw, C_CHARCOAL, K_PAINT, 0.84)  # West fascia
    # Exposed warm glulam timber rafters under the overhanging soffit (clearly seen in center1.jpg & center2.jpg!)
    if near:
        for rz in np.linspace(rz0 + 0.55, rz1 - 0.55, 10):
            y0 = pav_soffit_y(rx0 + 0.4, float(rz))
            y1 = pav_soffit_y(rx1 - 0.15, float(rz))
            rafter_h = 0.28
            rw = 0.08
            # Tapered rafter tail sticking out under soffit
            p0 = (rx0 + 0.4, y0, float(rz))
            p1 = (rx1 - 0.15, y1, float(rz))
            # Build beam sides & bottom
            for sgn in (-1.0, 1.0):
                z_s = float(rz) + sgn * rw
                a = (p0[0], p0[1], z_s)
                b = (p1[0], p1[1], z_s)
                c = (p1[0], p1[1] - rafter_h * 0.72, z_s)
                d = (p0[0], p0[1] - rafter_h, z_s)
                m.quad(*( [a, b, c, d] if sgn > 0 else [b, a, d, c] ), C_RAFTER, K_WOOD, 0.90)
            m.quad((p0[0], p0[1] - rafter_h, float(rz) - rw), (p1[0], p1[1] - rafter_h * 0.72, float(rz) - rw),
                   (p1[0], p1[1] - rafter_h * 0.72, float(rz) + rw), (p0[0], p0[1] - rafter_h, float(rz) + rw),
                   C_RAFTER, K_WOOD, 0.76)
        # Subtle warm LED downlights in front overhang soffit
        for lz in (0.2, 3.6, 7.0, 9.8):
            ly = pav_soffit_y(13.55, lz) - 0.02
            m.box_part(13.45, ly - 0.02, lz - 0.10, 13.65, ly + 0.02, lz + 0.10, C_WARM_GLOW, K_LAMP)
            night.box_part(13.43, ly - 0.03, lz - 0.11, 13.67, ly + 0.01, lz + 0.11, C_WARM_GLOW, K_LAMP)
        # Dark metal coping cap accent strip along upper edge of East & South fascia
        m.quad((rx1 + 0.03, t_se[1] - 0.09, rz1 + 0.03), (rx1 + 0.03, t_ne[1] - 0.09, rz0 - 0.03),
               (rx1 + 0.03, t_ne[1] + 0.04, rz0 - 0.03), (rx1 + 0.03, t_se[1] + 0.04, rz1 + 0.03),
               C_STEEL, K_PAINT, 1.08)

    # --- C. Community Covered Porch (South & West park-facing side — tied to catering kitchen & park!) ---
    # South covered porch: x = -13.6 .. +5.2, z = +10.6 .. +14.2 (18.8 m x 3.6 m, deck at y = 0.0)
    m.box_part(-13.80, -2.20, 10.55, 5.30, 0.00, 14.25, C_CONCRETE, K_CONCRETE, skip={"bottom"})
    # West park terrace porch: x = -16.4 .. -13.6, z = -4.2 .. +14.2 (2.8 m x 18.4 m, deck at y = 0.0)
    m.box_part(-16.45, -2.20, -4.20, -13.55, 0.00, 14.25, C_CONCRETE, K_CONCRETE, skip={"bottom"})
    # Covered porch roof over South & West porch (echoes main pavilion: dark fascia + warm wood soffit!)
    m.box_part(-16.75, 3.28, 10.55, 5.35, 3.64, 14.55, C_CHARCOAL, K_PAINT,
               top_colour=C_ROOF_METAL, top_kind=K_METAL_PANEL)
    m.quad((-16.75, 3.27, 10.55), (5.35, 3.27, 10.55), (5.35, 3.27, 14.55), (-16.75, 3.27, 14.55),
           C_SOFFIT, K_WOOD, 0.88)
    m.box_part(-16.75, 3.28, -4.50, -13.55, 3.64, 10.60, C_CHARCOAL, K_PAINT,
               top_colour=C_ROOF_METAL, top_kind=K_METAL_PANEL)
    m.quad((-16.75, 3.27, -4.50), (-13.55, 3.27, -4.50), (-13.55, 3.27, 10.60), (-16.75, 3.27, 10.60),
           C_SOFFIT, K_WOOD, 0.88)
    # Square charcoal steel porch columns + concrete pedestals
    porch_cols = [
        (-16.10, -3.80), (-16.10, 1.00), (-16.10, 5.80), (-16.10, 10.60), (-16.10, 13.95),
        (-11.40, 13.95), (-6.70, 13.95), (-2.00, 13.95), (2.80, 13.95),
    ]
    for cx, cz in porch_cols:
        m.box_part(cx - 0.11, 0.0, cz - 0.11, cx + 0.11, 3.30, cz + 0.11, C_CHARCOAL, K_PAINT)
        if near:
            m.box_part(cx - 0.20, 0.0, cz - 0.20, cx + 0.20, 0.36, cz + 0.20, C_CONCRETE_DARK, K_CONCRETE)
    if near:
        # Black steel porch guardrails along West edge and South edge (leaving wide openings for entry/breezeway!)
        # West edge railing (z = -3.8 .. +13.95)
        for ry in (0.48, 0.96):
            m.cylinder((-16.10, ry, -3.80), (-16.10, ry, 13.95), 0.025, C_STEEL, 6)
        for bz in np.arange(-3.2, 13.6, 1.5):
            m.cylinder((-16.10, 0.0, float(bz)), (-16.10, 0.96, float(bz)), 0.018, C_STEEL, 6)
        # South edge railing west of breezeway opening (x = -16.10 .. -6.70)
        for ry in (0.48, 0.96):
            m.cylinder((-16.10, ry, 13.95), (-6.70, ry, 13.95), 0.025, C_STEEL, 6)
        for bx in np.arange(-15.5, -6.9, 1.45):
            m.cylinder((float(bx), 0.0, 13.95), (float(bx), 0.96, 13.95), 0.018, C_STEEL, 6)
        # Warm cedar-and-steel porch benches under the South covered porch
        for bx in (-13.0, -9.2, 0.4):
            m.box_part(bx - 0.85, 0.42, 11.15, bx + 0.85, 0.49, 11.65, C_CEDAR, K_WOOD)
            m.box_part(bx - 0.85, 0.56, 11.02, bx + 0.85, 0.86, 11.12, C_CEDAR, K_WOOD)
            for lx in (bx - 0.72, bx + 0.72):
                m.box_part(lx - 0.04, 0.0, 11.08, lx + 0.04, 0.44, 11.62, C_STEEL, K_PAINT)
        # Porch soffit downlights
        for px_l, pz_l in ((-15.0, 2.0), (-15.0, 8.5), (-9.0, 12.4), (-2.0, 12.4)):
            m.box_part(px_l - 0.09, 3.25, pz_l - 0.09, px_l + 0.09, 3.28, pz_l + 0.09, C_WARM_GLOW, K_LAMP)
            night.box_part(px_l - 0.10, 3.24, pz_l - 0.10, px_l + 0.10, 3.27, pz_l + 0.10, C_WARM_GLOW, K_LAMP)
        # Discreet Resiliency Hub standby generator enclosure on NW utility pad (x = -16.2..-13.8, z = -14.0..-9.8)
        m.box_part(-16.30, -2.0, -14.20, -13.60, 0.00, -9.60, C_CONCRETE_DARK, K_CONCRETE, skip={"bottom"})
        # Slatted acoustic screen enclosure
        m.box_part(-16.15, 0.0, -14.05, -13.75, 2.05, -13.90, C_STEEL, K_METAL_PANEL)
        m.box_part(-16.15, 0.0, -9.85, -13.75, 2.05, -9.70, C_STEEL, K_METAL_PANEL)
        m.box_part(-16.15, 0.0, -14.05, -16.00, 2.05, -9.70, C_STEEL, K_METAL_PANEL)
        # Standby generator cabinet inside enclosure
        m.box_part(-15.70, 0.05, -13.40, -14.15, 1.68, -10.40, "5b655a", K_METAL_PANEL)

    # --- Collision solids (only built on near pass) ---
    if near:
        # Main building solid body
        col_bldg.box_part(-13.65, -2.0, -15.85, 10.85, 4.85, 10.65)
        # Entrance pavilion glazed vestibule solid body
        col_bldg.box_part(5.20, -2.0, -1.25, 12.50, 6.35, 9.45)
        # Generator enclosure
        col_bldg.box_part(-16.25, -2.0, -14.15, -13.65, 2.10, -9.65)
        # Walkable covered porch deck surfaces
        col_walk.box_part(-16.45, -0.30, 10.55, 5.30, 0.00, 14.25)
        col_walk.box_part(-16.45, -0.30, -4.20, -13.55, 0.00, 10.60)
        # Porch guardrails
        col_bldg.box_part(-16.22, 0.0, -3.90, -15.98, 1.00, 14.05)
        col_bldg.box_part(-16.15, 0.0, 13.85, -6.65, 1.00, 14.08)


# ---------------------------------------------------------------------------
# 2. South Gym / Multipurpose Recreation Wing (2019.5..2042.0, 549.4..584.1)
# ---------------------------------------------------------------------------
def build_gym_wing(m: MeshBuilder, night: MeshBuilder, col_bldg: MeshBuilder, near: bool = True):
    """Build the tall South Gym / Recreation Wing harmonized with the renovated 2026 campus.
    County GIS: 2019.5..2042.0 x 549.4..584.1 (22.5 x 34.7 m), height 35.3 ft (10.76 m).
    City GIS: 'NICHOLTOWN COMMUNITY CENTER'.
    Local footprint: x = -23.1 .. -0.6, z = +18.0 .. +52.7; floor y_local = -0.85 (world 13.00 m).
    """
    gx0, gx1 = -23.10, -0.60
    gz0, gz1 = 18.00, 52.70
    g_floor = -0.85
    y_skirt = -3.80
    y_brick_top = g_floor + 3.45     # +2.60 m
    y_eave = g_floor + 8.35          # +7.50 m
    y_ridge = g_floor + 10.55        # +9.70 m (matches county 35.3 ft = 10.76 m!)
    gx_mid = 0.5 * (gx0 + gx1)       # -11.85 m

    # Deep foundation concrete base skirt
    m.box_part(gx0 - 0.06, y_skirt, gz0 - 0.06, gx1 + 0.06, g_floor + 0.45, gz1 + 0.06,
               C_BASE_MASONRY, K_CONCRETE, skip={"top", "bottom"})
    # Lower civic brick wainscot (0.45 .. 3.45 m above gym floor)
    m.box_part(gx0, g_floor + 0.45, gz0, gx1, y_brick_top, gz1, C_GYM_BRICK, K_BRICK, skip={"top", "bottom"})
    # Precast stone belt course sill capping the brick wainscot
    m.box_part(gx0 - 0.08, y_brick_top - 0.02, gz0 - 0.08, gx1 + 0.08, y_brick_top + 0.14, gz1 + 0.08,
               C_CONCRETE, K_CONCRETE)
    # Upper architectural ribbed metal panels (3.55 .. 8.35 m above gym floor)
    m.box_part(gx0 + 0.02, y_brick_top + 0.14, gz0 + 0.02, gx1 - 0.02, y_eave, gz1 - 0.02,
               C_GYM_METAL, K_METAL_PANEL, skip={"top", "bottom"})

    # Gable end triangles (North z=gz0 and South z=gz1)
    m.fan([(gx1, y_eave, gz0), (gx0, y_eave, gz0), (gx_mid, y_ridge, gz0)], C_GYM_METAL, K_METAL_PANEL, 0.90)
    m.fan([(gx0, y_eave, gz1), (gx1, y_eave, gz1), (gx_mid, y_ridge, gz1)], C_GYM_METAL, K_METAL_PANEL, 0.98)

    # Low-pitch gabled standing-seam charcoal metal roof with overhanging eaves
    ov_x, ov_z = 0.55, 0.50
    rt = 0.24
    # Slope factor for overhang drop
    slope = (y_ridge - y_eave) / (gx_mid - gx0)
    y_eave_ov = y_eave - slope * ov_x
    # East roof plane
    m.quad((gx_mid, y_ridge + rt, gz0 - ov_z), (gx1 + ov_x, y_eave_ov + rt, gz0 - ov_z),
           (gx1 + ov_x, y_eave_ov + rt, gz1 + ov_z), (gx_mid, y_ridge + rt, gz1 + ov_z),
           C_ROOF_METAL, K_METAL_PANEL, 1.04, [(0, 0), (12, 0), (12, 35), (0, 35)])
    # West roof plane
    m.quad((gx0 - ov_x, y_eave_ov + rt, gz0 - ov_z), (gx_mid, y_ridge + rt, gz0 - ov_z),
           (gx_mid, y_ridge + rt, gz1 + ov_z), (gx0 - ov_x, y_eave_ov + rt, gz1 + ov_z),
           C_ROOF_METAL, K_METAL_PANEL, 0.96, [(0, 0), (12, 0), (12, 35), (0, 35)])
    # Roof soffit undersides & dark charcoal eaves fascia
    m.quad((gx1 + ov_x, y_eave_ov, gz1 + ov_z), (gx1 + ov_x, y_eave_ov, gz0 - ov_z),
           (gx1 + ov_x, y_eave_ov + rt, gz0 - ov_z), (gx1 + ov_x, y_eave_ov + rt, gz1 + ov_z), C_CHARCOAL, K_PAINT)
    m.quad((gx0 - ov_x, y_eave_ov, gz0 - ov_z), (gx0 - ov_x, y_eave_ov, gz1 + ov_z),
           (gx0 - ov_x, y_eave_ov + rt, gz1 + ov_z), (gx0 - ov_x, y_eave_ov + rt, gz0 - ov_z), C_CHARCOAL, K_PAINT)
    # Gable rakes (North & South roof edge fascia)
    for gz_e, flip in ((gz0 - ov_z, True), (gz1 + ov_z, False)):
        q1 = [(gx0 - ov_x, y_eave_ov, gz_e), (gx_mid, y_ridge, gz_e),
              (gx_mid, y_ridge + rt, gz_e), (gx0 - ov_x, y_eave_ov + rt, gz_e)]
        q2 = [(gx_mid, y_ridge, gz_e), (gx1 + ov_x, y_eave_ov, gz_e),
              (gx1 + ov_x, y_eave_ov + rt, gz_e), (gx_mid, y_ridge + rt, gz_e)]
        m.quad(*(q1[::-1] if flip else q1), C_CHARCOAL, K_PAINT)
        m.quad(*(q2[::-1] if flip else q2), C_CHARCOAL, K_PAINT)
    # Ridge cap
    m.box_part(gx_mid - 0.16, y_ridge + rt - 0.02, gz0 - ov_z, gx_mid + 0.16, y_ridge + rt + 0.12, gz1 + ov_z,
               C_CHARCOAL, K_PAINT)

    # Structural brick/charcoal pilasters dividing the 34.7 m East & West walls into 6 crisp rhythmic bays
    bay_zs = np.linspace(gz0 + 0.25, gz1 - 0.25, 7)
    if near:
        for bz in bay_zs:
            for side_x, dx0, dx1 in ((gx1, -0.02, 0.22), (gx0, -0.22, 0.02)):
                m.box_part(side_x + dx0, g_floor + 0.45, float(bz) - 0.28,
                           side_x + dx1, y_brick_top + 0.14, float(bz) + 0.28, C_GYM_BRICK, K_BRICK)
                m.box_part(side_x + dx0 * 0.7, y_brick_top + 0.14, float(bz) - 0.18,
                           side_x + dx1 * 0.7, y_eave, float(bz) + 0.18, C_CHARCOAL, K_PAINT)

    # High Clerestory Gym Daylight Windows along East & West bays (glows warm amber during evening games!)
    for i in range(6):
        za, zb = float(bay_zs[i]) + 0.55, float(bay_zs[i + 1]) - 0.55
        add_window_bay(m, night, "east", gx1 - 0.02, za, zb, y_eave - 2.15, y_eave - 0.55,
                       cols=3, rows=1, near=near, glow_strength=0.52)
        add_window_bay(m, night, "west", gx0 + 0.02, za, zb, y_eave - 2.15, y_eave - 0.55,
                       cols=3, rows=1, near=near, glow_strength=0.48)

    # East Parking-Lot Entry Canopy & Double Doors (connects directly to South Parking Lot at x=+2.2!)
    ez0, ez1 = 24.50, 30.80
    # Dark charcoal metal canopy with warm wood soffit + signature chartreuse accent header band!
    m.box_part(gx1 - 0.05, g_floor + 3.10, ez0, gx1 + 1.85, g_floor + 3.55, ez1, C_CHARCOAL, K_PAINT)
    m.quad((gx1, g_floor + 3.09, ez0), (gx1 + 1.85, g_floor + 3.09, ez0),
           (gx1 + 1.85, g_floor + 3.09, ez1), (gx1, g_floor + 3.09, ez1), C_SOFFIT, K_WOOD, 0.90)
    # Green architectural tie-in accent band beside gym entry
    m.box_part(gx1 - 0.02, g_floor + 0.65, ez0 + 0.10, gx1 + 0.14, g_floor + 3.05, ez0 + 1.05,
               C_GREEN_PANEL, K_GREEN_SCREEN, skip={"west"})
    # Recessed dark storefront doors
    add_window_bay(m, night, "east", gx1, ez0 + 1.35, ez1 - 0.45, g_floor + 0.04, g_floor + 2.85,
                   cols=4, rows=2, near=near, glow_strength=0.65)
    # Canopy steel support columns & concrete entry apron
    m.box_part(gx1, g_floor - 1.50, ez0 - 0.40, gx1 + 2.50, g_floor + 0.02, ez1 + 0.40,
               C_CONCRETE, K_CONCRETE, skip={"bottom"})
    for cz in (ez0 + 0.25, ez1 - 0.25):
        m.box_part(gx1 + 1.55, g_floor, cz - 0.09, gx1 + 1.75, g_floor + 3.12, cz + 0.09, C_CHARCOAL, K_PAINT)
    if near:
        # North gable accent clerestory strip facing main center
        add_window_bay(m, night, "north", gz0 + 0.02, gx_mid - 5.5, gx_mid + 5.5, y_eave - 1.9, y_eave - 0.5,
                       cols=6, rows=1, near=near, glow_strength=0.45)
        # Canopy downlights
        for lz in (ez0 + 1.8, ez0 + 3.6, ez0 + 5.2):
            m.box_part(gx1 + 0.85, g_floor + 3.07, lz - 0.09, gx1 + 1.05, g_floor + 3.10, lz + 0.09, C_WARM_GLOW, K_LAMP)
            night.box_part(gx1 + 0.83, g_floor + 3.06, lz - 0.10, gx1 + 1.07, g_floor + 3.09, lz + 0.10, C_WARM_GLOW, K_LAMP)

    # Collision hull
    if near:
        col_bldg.box_part(gx0 - 0.08, y_skirt, gz0 - 0.08, gx1 + 0.08, y_ridge + 0.2, gz1 + 0.08)


# ---------------------------------------------------------------------------
# 3. Accessible Entry Plaza, Graded 3-Run ADA Ramp, Breezeway & North Shelter
# ---------------------------------------------------------------------------
# Ramp waypoints: (x_local, z_local, y_local, label)
# Meets Rebecca St sidewalk at x=+25.0 (world 2067.6, y_world=15.63 -> y_local=+1.78)
# Descends cleanly at <= 7.8% (1:12.8 ADA compliant!) behind the monument sign to Entry Plaza (y_local=0.0)
RAMP_WAYPOINTS = [
    (24.90, -14.20, 1.76, "sidewalk_junction"),
    (22.20, -14.00, 1.74, "upper_landing_end"),
    (20.10, -5.20,  1.06, "mid_landing_1_start"),   # len 9.05 m, drop 0.68 m -> 7.51%
    (19.70, -3.20,  1.06, "mid_landing_1_end"),     # flat 2.04 m ADA rest landing
    (17.90,  4.80,  0.44, "mid_landing_2_start"),   # len 8.20 m, drop 0.62 m -> 7.56%
    (17.50,  6.60,  0.44, "mid_landing_2_end"),     # flat 1.84 m ADA rest landing
    (16.00, 12.20,  0.00, "lower_plaza_merge"),     # len 5.80 m, drop 0.44 m -> 7.59%
]
RAMP_HALF_W = 0.95  # 1.90 m wide accessible ramp


def build_site_grounds(m: MeshBuilder, night: MeshBuilder, col_bldg: MeshBuilder,
                       col_walk: MeshBuilder, terrain: TerrainSampler, near: bool = True):
    """Build concrete entry plaza, ADA accessible ramp with black handrails, breezeway,
    north picnic shelter, and landscaped mulch/flower beds."""
    # --- A. Broad Level Concrete Entry Plaza (y_local = 0.0 -> world 13.85 m) ---
    # Wraps front & south side of entrance pavilion, connects smoothly to South Parking Lot at z=+13.6!
    # Main east apron in front of doors (x = 12.2..16.2, z = 1.2..14.4)
    m.box_part(12.20, -1.80, 1.15, 16.50, 0.00, 14.40, C_CONCRETE, K_CONCRETE, skip={"bottom"})
    # South plaza wing extending from porch across front of pavilion to parking lot edge (x = 4.6..16.5, z = 9.3..14.4)
    m.box_part(4.60, -1.80, 9.30, 16.50, 0.00, 14.40, C_CONCRETE, K_CONCRETE, skip={"bottom"})
    # Narrow paved walk along the bike rack & green panel base (x = 12.2..14.5, z = -1.6..1.2)
    m.box_part(12.20, -1.80, -1.60, 14.50, 0.00, 1.20, C_CONCRETE, K_CONCRETE, skip={"bottom"})
    # Parking lot flush curb apron + red terracotta ADA detectable warning pad (left side of center2.jpg!)
    p_drop = terrain.graded_local(10.5, 15.2)
    p_drop = min(-0.08, max(-0.45, p_drop))
    m.prism_quad(
        (5.0, 0.00, 14.35), (16.4, 0.00, 14.35),
        (16.4, p_drop, 15.65), (5.0, p_drop, 15.65),
        -1.6, -1.6, -1.6, -1.6, C_CONCRETE_DARK, K_CONCRETE, C_CONCRETE, K_CONCRETE
    )
    # Red tactile ADA curb pad right at the parking-to-plaza crossing (center2.jpg detail!)
    m.box_part(11.40, -0.02, 13.65, 13.40, 0.018, 14.32, C_TACTILE_RED, K_CONCRETE, skip={"bottom"})
    if near:
        col_walk.box_part(12.20, -0.40, -1.60, 16.50, 0.00, 14.40)
        col_walk.box_part(4.60, -0.40, 9.30, 12.25, 0.00, 14.40)
        col_walk.prism_quad(
            (5.0, 0.00, 14.35), (16.4, 0.00, 14.35),
            (16.4, p_drop, 15.65), (5.0, p_drop, 15.65),
            -0.5, -0.5, -0.5, -0.5, C_CONCRETE, K_CONCRETE
        )

    # --- B. Accessible 3-Run Concrete Ramp + Black Tubular Steel Double Handrails (center2.jpg!) ---
    # Compute smooth mitered left/right edges at every waypoint
    left_pts, right_pts = [], []
    n_wp = len(RAMP_WAYPOINTS)
    for i, (wx, wz, wy, _) in enumerate(RAMP_WAYPOINTS):
        if i == 0:
            dx, dz = RAMP_WAYPOINTS[1][0] - wx, RAMP_WAYPOINTS[1][1] - wz
        elif i == n_wp - 1:
            dx, dz = wx - RAMP_WAYPOINTS[i - 1][0], wz - RAMP_WAYPOINTS[i - 1][1]
        else:
            d1x, d1z = wx - RAMP_WAYPOINTS[i - 1][0], wz - RAMP_WAYPOINTS[i - 1][1]
            d2x, d2z = RAMP_WAYPOINTS[i + 1][0] - wx, RAMP_WAYPOINTS[i + 1][1] - wz
            l1 = max(1e-6, math.hypot(d1x, d1z))
            l2 = max(1e-6, math.hypot(d2x, d2z))
            dx, dz = d1x / l1 + d2x / l2, d1z / l1 + d2z / l2
        ln = max(1e-6, math.hypot(dx, dz))
        # Outward right normal (toward East/Rebecca St) and left normal (toward building/West)
        nx, nz = -dz / ln, dx / ln
        left_pts.append((wx - nx * RAMP_HALF_W, wy, wz - nz * RAMP_HALF_W))
        right_pts.append((wx + nx * RAMP_HALF_W, wy, wz + nz * RAMP_HALF_W))

    for i in range(n_wp - 1):
        l0, l1 = left_pts[i], left_pts[i + 1]
        r0, r1 = right_pts[i], right_pts[i + 1]
        yb_l0 = terrain.graded_local(l0[0], l0[2]) - 0.85
        yb_l1 = terrain.graded_local(l1[0], l1[2]) - 0.85
        yb_r0 = terrain.graded_local(r0[0], r0[2]) - 0.85
        yb_r1 = terrain.graded_local(r1[0], r1[2]) - 0.85
        # Main brushed-concrete ramp deck + concrete retaining skirt down into sloped lawn
        m.prism_quad(l0, r0, r1, l1, yb_l0, yb_r0, yb_r1, yb_l1,
                     C_CONCRETE_DARK, K_CONCRETE, C_CONCRETE, K_CONCRETE)
        if near:
            col_walk.prism_quad(l0, r0, r1, l1, l0[1] - 0.35, r0[1] - 0.35, r1[1] - 0.35, l1[1] - 0.35,
                                C_CONCRETE, K_CONCRETE)

        # Low safety curb edges (0.10 m tall) + black tubular steel double handrails on BOTH sides!
        if near and i >= 1:
            for side_pts, side_sgn in ((left_pts, -1.0), (right_pts, 1.0)):
                a = np.asarray(side_pts[i], float)
                b = np.asarray(side_pts[i + 1], float)
                seg_len = float(np.linalg.norm(b - a))
                # Pull rail slightly inward from outer concrete edge (0.08 m)
                o0 = np.asarray(right_pts[i], float) - np.asarray(left_pts[i], float)
                o0 /= max(1e-6, float(np.linalg.norm(o0)))
                o1 = np.asarray(right_pts[i + 1], float) - np.asarray(left_pts[i + 1], float)
                o1 /= max(1e-6, float(np.linalg.norm(o1)))
                pa = a - side_sgn * 0.08 * o0
                pb = b - side_sgn * 0.08 * o1
                # Concrete safety wheel curb
                m.tube([pa + (0, 0.05, 0), pb + (0, 0.05, 0)], 0.055, C_CONCRETE_DARK, 4, K_CONCRETE, cap=True)
                # Double black steel handrails (top 0.92 m, mid 0.50 m — iconic black railings of center2.jpg!)
                for rh in (0.50, 0.92):
                    m.cylinder(pa + (0, rh, 0), pb + (0, rh, 0), 0.022, C_STEEL, 6, cap=True)
                # Vertical balusters/posts every ~1.7 m
                n_posts = max(2, int(round(seg_len / 1.75)) + 1)
                for k in range(n_posts):
                    t = k / max(1, n_posts - 1)
                    pp = pa * (1.0 - t) + pb * t
                    m.cylinder(pp, pp + (0, 0.94, 0), 0.022, C_STEEL, 6, cap=True)
                # Slender rail edge collider so players/bikes stay safely on the ramp
                mid = 0.5 * (pa + pb)
                # (kept subtle; actual ramp surface collider handles smooth traversal)
                if seg_len > 1.0:
                    c0 = pa + (0, 0.0, 0)
                    c1 = pb + (0, 0.0, 0)
                    c2 = pb + (0, 0.95, 0)
                    c3 = pa + (0, 0.95, 0)
                    col_bldg.quad(c0, c1, c2, c3)
                    col_bldg.quad(c1, c0, c3, c2)

    # Smooth concrete transition flare at bottom of ramp into entry plaza
    m.box_part(14.80, -1.60, 11.40, 17.20, 0.00, 14.35, C_CONCRETE, K_CONCRETE, skip={"bottom"})
    if near:
        col_walk.box_part(14.80, -0.40, 11.40, 17.20, 0.00, 14.35)

    # --- C. Connecting Accessible Breezeway Walk (Main Center Porch -> Gym Wing Entry & Parking) ---
    # Gently slopes down from porch (x = -4.2..-1.2, z = 14.2, y = 0.0) to gym north-east entry (x = -0.6..+2.0, z = 24.5, y = -0.85)
    # Run 1: South from porch along z = 14.1 .. 24.8 (length 10.7 m, drop 0.85 m -> 7.94% ADA compliant!)
    bw_a = (-3.6, 0.00, 14.15)
    bw_b = (-0.6, 0.00, 14.15)
    bw_c = (1.8, -0.85, 24.85)
    bw_d = (-0.8, -0.85, 24.85)
    m.prism_quad(bw_a, bw_b, bw_c, bw_d, -2.0, -2.0, -2.4, -2.4,
                 C_CONCRETE_DARK, K_CONCRETE, C_CONCRETE, K_CONCRETE)
    if near:
        col_walk.prism_quad(bw_a, bw_b, bw_c, bw_d, -0.5, -0.5, -1.3, -1.3, C_CONCRETE, K_CONCRETE)

    # --- D. North Park Picnic Shelter (county feat_code 815: 2030.1..2037.7, 499.4..505.6) ---
    # Local x = -12.5 .. -4.9 (7.6 m), z = -32.0 .. -25.8 (6.2 m), floor y_local = +0.95 (world 14.80 m)
    sx0, sx1 = -12.50, -4.90
    sz0, sz1 = -32.00, -25.80
    sy = 0.95
    # Concrete shelter slab with skirt down to terrain
    m.box_part(sx0, sy - 1.80, sz0, sx1, sy, sz1, C_CONCRETE, K_CONCRETE, skip={"bottom"})
    if near:
        col_walk.box_part(sx0, sy - 0.40, sz0, sx1, sy, sz1)
    # 6 dark charcoal steel posts
    for px_s in (sx0 + 0.55, 0.5 * (sx0 + sx1), sx1 - 0.55):
        for pz_s in (sz0 + 0.55, sz1 - 0.55):
            m.box_part(px_s - 0.09, sy, pz_s - 0.09, px_s + 0.09, sy + 2.85, pz_s + 0.09, C_CHARCOAL, K_PAINT)
            if near:
                col_bldg.box_part(px_s - 0.14, sy, pz_s - 0.14, px_s + 0.14, sy + 2.90, pz_s + 0.14)
    # Low-pitched gabled shelter roof (charcoal metal top, warm cedar wood underside)
    scz = 0.5 * (sz0 + sz1)
    sh_eave = sy + 2.82
    sh_ridge = sy + 3.95
    m.quad((sx0 - 0.45, sh_eave, sz0 - 0.45), (sx1 + 0.45, sh_eave, sz0 - 0.45),
           (sx1 + 0.45, sh_ridge, scz), (sx0 - 0.45, sh_ridge, scz), C_ROOF_METAL, K_METAL_PANEL, 1.02)
    m.quad((sx0 - 0.45, sh_ridge, scz), (sx1 + 0.45, sh_ridge, scz),
           (sx1 + 0.45, sh_eave, sz1 + 0.45), (sx0 - 0.45, sh_eave, sz1 + 0.45), C_ROOF_METAL, K_METAL_PANEL, 0.96)
    # Wood soffit undersides
    m.quad((sx0 - 0.45, sh_ridge - 0.16, scz), (sx1 + 0.45, sh_ridge - 0.16, scz),
           (sx1 + 0.45, sh_eave - 0.16, sz0 - 0.45), (sx0 - 0.45, sh_eave - 0.16, sz0 - 0.45), C_SOFFIT, K_WOOD, 0.86)
    m.quad((sx0 - 0.45, sh_eave - 0.16, sz1 + 0.45), (sx1 + 0.45, sh_eave - 0.16, sz1 + 0.45),
           (sx1 + 0.45, sh_ridge - 0.16, scz), (sx0 - 0.45, sh_ridge - 0.16, scz), C_SOFFIT, K_WOOD, 0.86)
    # Gable triangles & eaves beams
    m.fan([(sx0 - 0.40, sh_eave - 0.16, sz0 - 0.40), (sx0 - 0.40, sh_eave - 0.16, sz1 + 0.40),
           (sx0 - 0.40, sh_ridge, scz)], C_CHARCOAL, K_PAINT, 0.90)
    m.fan([(sx1 + 0.40, sh_eave - 0.16, sz1 + 0.40), (sx1 + 0.40, sh_eave - 0.16, sz0 - 0.40),
           (sx1 + 0.40, sh_ridge, scz)], C_CHARCOAL, K_PAINT, 0.95)
    m.box_part(sx0 - 0.45, sh_eave - 0.18, sz0 - 0.45, sx1 + 0.45, sh_eave + 0.04, sz0 - 0.30, C_CHARCOAL, K_PAINT)
    m.box_part(sx0 - 0.45, sh_eave - 0.18, sz1 + 0.30, sx1 + 0.45, sh_eave + 0.04, sz1 + 0.45, C_CHARCOAL, K_PAINT)
    if near:
        # Two cedar picnic tables under the north shelter
        for tx in (sx0 + 2.1, sx1 - 2.1):
            m.box_part(tx - 0.42, sy + 0.72, scz - 1.05, tx + 0.42, sy + 0.79, scz + 1.05, C_CEDAR, K_WOOD)
            for bx in (tx - 0.72, tx + 0.72):
                m.box_part(bx - 0.16, sy + 0.43, scz - 1.05, bx + 0.16, sy + 0.49, scz + 1.05, C_CEDAR, K_WOOD)
            for tz in (scz - 0.70, scz + 0.70):
                m.cylinder((tx - 0.70, sy, tz), (tx - 0.25, sy + 0.72, tz), 0.032, C_STEEL, 6)
                m.cylinder((tx + 0.70, sy, tz), (tx + 0.25, sy + 0.72, tz), 0.032, C_STEEL, 6)

    # --- E. Landscaped Shredded-Bark Mulch Beds & Flowering Plantings (foreground of center2.jpg!) ---
    rnd = random.Random(20260423)  # April 23, 2026 reopening date seed!
    # Foreground mulch bed around Monument Sign (x = 19.6..24.4, z = -10.8..-3.2)
    _add_mulch_mound(m, terrain, cx=21.9, cz=-7.0, rx=2.5, rz=4.0, lift=0.07, near=near)
    # Foundation planting mulch strips north of entrance pavilion (x = 10.9..12.8, z = -14.8..-2.2)
    _add_mulch_mound(m, terrain, cx=11.9, cz=-8.5, rx=1.1, rz=6.2, lift=0.05, near=near)

    # Plant colorful lilies (pink/rose & golden yellow), chartreuse foliage shrubs, and purple salvia in sign bed!
    # Matches the unmistakable bright foreground planting bed in center2.jpg!
    sign_plants = [
        # (lx, lz, kind, radius, height, foliage_hex, bloom_hex)
        (22.9, -4.4, "shrub", 0.58, 0.52, "b5cc45", None),         # bright chartreuse shrub (left foreground)
        (22.5, -5.4, "lily",  0.48, 0.78, "3f6b2e", "d94a6e"),     # pink/crimson lilies
        (22.7, -6.4, "salvia", 0.42, 0.62, "4a6938", "7a5ba8"),    # purple salvia
        (22.4, -7.5, "shrub", 0.46, 0.46, "466d34", None),         # compact green shrub
        (22.9, -8.3, "lily",  0.55, 0.88, "3b662b", "e25272"),     # lush pink/yellow lily cluster (right foreground)
        (22.6, -9.1, "lily",  0.52, 0.82, "3d682c", "f0c73c"),     # golden yellow daylilies
        (21.4, -9.5, "shrub", 0.55, 0.54, "527b38", None),
        (21.1, -4.7, "shrub", 0.48, 0.44, "93b83e", None),
    ]
    # Foundation shrubs along the north-east siding wall
    for fz in (-13.5, -11.4, -9.0, -6.8, -4.5, -2.8):
        sign_plants.append((11.95, fz, "shrub", 0.55, 0.62, "4a7236", None))

    for lx, lz, pkind, pr, ph, fcol, bcol in sign_plants:
        py = terrain.graded_local(lx, lz) + 0.04
        if not near:
            _add_plant_blob(m, (lx, py, lz), pr, ph, bcol or fcol)
        elif pkind == "shrub":
            _add_shrub_tuft(m, (lx, py, lz), pr, ph, fcol, rnd)
        elif pkind == "lily":
            _add_lily_clump(m, (lx, py, lz), pr, ph, fcol, bcol or "e25272", rnd)
        elif pkind == "salvia":
            _add_lily_clump(m, (lx, py, lz), pr, ph, fcol, bcol or "7a5ba8", rnd, spikes=True)


def _add_mulch_mound(m: MeshBuilder, terrain: TerrainSampler, cx: float, cz: float,
                     rx: float, rz: float, lift: float = 0.06, near: bool = True):
    n_seg = 18 if near else 10
    center_y = terrain.graded_local(cx, cz) + lift + 0.06
    c_idx = m.v((cx, center_y, cz), (0, 1, 0), rgb(C_MULCH, 1.05), (cx, cz), K_MULCH)
    ring_inner = []
    ring_outer = []
    for i in range(n_seg):
        a = i * math.tau / n_seg
        ux, uz = cx + rx * 0.78 * math.cos(a), cz + rz * 0.78 * math.sin(a)
        ox, oz = cx + rx * math.cos(a), cz + rz * math.sin(a)
        uy = terrain.graded_local(ux, uz) + lift
        oy = terrain.graded_local(ox, oz) - 0.06
        ring_inner.append(m.v((ux, uy, uz), (0, 1, 0), rgb(C_MULCH, 0.98), (ux, uz), K_MULCH))
        ring_outer.append(m.v((ox, oy, oz), (0, 1, 0), rgb(C_MULCH, 0.82), (ox, oz), K_MULCH))
    for i in range(n_seg):
        j = (i + 1) % n_seg
        m.idx.extend((c_idx, ring_inner[j], ring_inner[i]))
        m.idx.extend((ring_inner[i], ring_inner[j], ring_outer[j],
                      ring_inner[i], ring_outer[j], ring_outer[i]))


def _add_plant_blob(m: MeshBuilder, at, r: float, h: float, colour: str):
    x, y, z = at
    top = m.v((x, y + h, z), (0, 1, 0), rgb(colour, 1.02), (0.3, 0.0), K_PLANT)
    ring = [m.v((x + r * math.cos(a), y + h * 0.14, z + r * math.sin(a)),
                (math.cos(a) * 0.7, 0.7, math.sin(a) * 0.7), rgb(colour, 0.78), (0.0, 0.0), K_PLANT)
            for a in np.arange(6) * math.tau / 6]
    for i in range(6):
        m.idx.extend((top, ring[(i + 1) % 6], ring[i]))


def _add_shrub_tuft(m: MeshBuilder, at, r: float, h: float, colour: str, rnd: random.Random):
    """Multi-lobed organic shrub cluster (3-4 irregular foliage puffs) so shrubs read naturally."""
    x, y, z = at
    lobes = [(0.0, 0.0, 0.82, 1.00)]
    for k in range(3):
        a = k * math.tau / 3.0 + rnd.uniform(-0.35, 0.35)
        lobes.append((math.cos(a) * r * 0.42, math.sin(a) * r * 0.42, rnd.uniform(0.55, 0.72), rnd.uniform(0.68, 0.86)))
    for dx, dz, rs, hs in lobes:
        rings, sides = 3, 7
        rows = []
        ph = rnd.random() * math.tau
        lr, lh = r * rs, h * hs
        for i in range(rings + 1):
            t = i / rings * math.pi * 0.5
            rad = lr * math.cos(t)
            yy = y + lh * math.sin(t)
            row = []
            for j in range(sides):
                a = -j * math.tau / sides + ph + i * 0.4
                wob = 1.0 + 0.18 * math.sin(3 * a + i) + 0.10 * math.cos(5 * a)
                row.append((x + dx + rad * wob * math.cos(a), yy, z + dz + rad * wob * math.sin(a)))
            rows.append(row)
        m.grid(rows, lambda i, j: mix_hex(colour, "dce36c", 0.20 * (i / rings)), K_PLANT,
               light=lambda i, j: 0.68 + 0.38 * (i / rings), closed=True,
               uv=lambda i, j: (0.28 * i / rings, 0.0))


def _add_lily_clump(m: MeshBuilder, at, r: float, h: float, foliage: str, bloom: str,
                    rnd: random.Random, spikes: bool = False):
    x, y, z = at
    # Arching sword-shaped green leaves
    for i in range(10):
        a = i * math.tau / 10 + rnd.uniform(-0.2, 0.2)
        c, s = math.cos(a), math.sin(a)
        rr = r * rnd.uniform(0.65, 1.15)
        hh = h * rnd.uniform(0.55, 0.80)
        w = 0.055
        p0 = (x - s * w, y, z + c * w)
        p1 = (x + s * w, y, z - c * w)
        p2 = (x + c * rr * 0.6 + s * w * 0.7, y + hh * 0.75, z + s * rr * 0.6 - c * w * 0.7)
        p3 = (x + c * rr * 0.6 - s * w * 0.7, y + hh * 0.75, z + s * rr * 0.6 + c * w * 0.7)
        tip = (x + c * rr * 1.15, y + hh * 0.55, z + s * rr * 1.15)
        n = (c * 0.4, 0.9, s * 0.4)
        k0 = m.v(p0, n, rgb(foliage, 0.72), (0.0, 0.0), K_PLANT)
        k1 = m.v(p1, n, rgb(foliage, 0.72), (0.0, 0.0), K_PLANT)
        k2 = m.v(p2, n, rgb(foliage, 0.96), (0.65, 0.0), K_PLANT)
        k3 = m.v(p3, n, rgb(foliage, 0.96), (0.65, 0.0), K_PLANT)
        kt = m.v(tip, n, rgb(foliage, 1.05), (1.0, 0.0), K_PLANT)
        m.idx.extend((k0, k1, k2, k0, k2, k3, k3, k2, kt))
    # Colorful lily blossoms or salvia spires
    n_blooms = 6 if not spikes else 7
    for i in range(n_blooms):
        a = i * math.tau / n_blooms + rnd.uniform(0, 0.4)
        rr = r * rnd.uniform(0.18, 0.58)
        bx, bz = x + rr * math.cos(a), z + rr * math.sin(a)
        by = y + h * rnd.uniform(0.75, 1.05)
        if spikes:
            _add_plant_blob(m, (bx, by - 0.16, bz), 0.055, 0.24, bloom)
        else:
            # 6-petal star lily bloom facing up-outward
            br = rnd.uniform(0.085, 0.125)
            center = m.v((bx, by + 0.01, bz), (0, 1, 0), rgb("f2c94c", 1.1), (0.85, 0.0), K_PLANT)
            petals = []
            for j in range(12):
                pa = j * math.tau / 12 + a
                pr2 = br if j % 2 == 0 else br * 0.42
                py2 = by + (0.04 if j % 2 == 0 else 0.005)
                petals.append(m.v((bx + pr2 * math.cos(pa), py2, bz + pr2 * math.sin(pa)),
                                  (0, 1, 0), rgb(bloom, 1.08 if j % 2 == 0 else 0.85), (0.9, 0.0), K_PLANT))
            for j in range(12):
                m.idx.extend((center, petals[(j + 1) % 12], petals[j]))


# ---------------------------------------------------------------------------
# 4. Iconic Roadside Monument Sign & Classic Black Lantern Lamp Post (center2.jpg!)
# ---------------------------------------------------------------------------
SIGN_POS_XZ = (21.65, -6.95)    # World (2064.25, 524.45) — prime street bank position matching center2.jpg!
SIGN_YAW = math.radians(66.0)   # Faces East-Northeast (+X, -Z) directly toward Rebecca St & CAM:center!
LAMP_POS_XZ = (20.85, -7.75)    # Classic black lantern post rising right behind the arched sign crest!


def build_monument_sign(m: MeshBuilder, night: MeshBuilder, col_bldg: MeshBuilder,
                        terrain: TerrainSampler, near: bool = True):
    """Build the double-sided arched-top 'Nicholtown Community Center' monument sign
    and classic black lantern park lamp post behind it."""
    sx, sz = SIGN_POS_XZ
    sy = terrain.graded_local(sx, sz) + 0.04

    W = 3.20    # total sign cabinet width (metres)
    H_edge = 1.38
    H_arch = 0.28
    T = 0.14    # cabinet thickness
    Y_bot = 0.88  # bottom of sign board above mulched ground

    # Arched-top sign board 2D outline (in local sign X-Y plane, centered at X=0, bottom at Y=0)
    top_arc = [(-W / 2.0 + W * t, H_edge + H_arch * math.sin(t * math.pi)) for t in np.linspace(0, 1, 21)]
    board_poly = Polygon([(-W / 2.0, 0.0), (W / 2.0, 0.0)] + top_arc[::-1])

    with placed(m, (sx, sy, sz), SIGN_YAW):
        # Two sturdy black square steel posts embedded deeply into the mulched bank
        for px in (-1.12, 1.12):
            m.box_part(px - 0.075, -0.75, -0.075, px + 0.075, Y_bot + 0.12, 0.075, C_DARK_FRAME, K_PAINT)
            if near:
                m.box_part(px - 0.10, -0.10, -0.10, px + 0.10, 0.12, 0.10, C_CONCRETE_DARK, K_CONCRETE)

        # Sign cabinet body (dark charcoal steel edge frame)
        shifted_board = affinity.translate(board_poly, 0.0, Y_bot)
        m.extrude_poly_2d(shifted_board, -T / 2.0, T / 2.0, C_DARK_FRAME, C_DARK_FRAME, K_PAINT)

        # Render full crisp civic graphic face on BOTH front (+Z) and back (-Z)
        for side_yaw in (0.0, math.pi):
            with placed(m, (0.0, Y_bot, 0.0), side_yaw):
                z0 = T / 2.0
                # Base purple/indigo field
                inner = board_poly.buffer(-0.03)
                m.extrude_poly_2d(inner, z0, z0 + 0.012, C_SIGN_PURPLE, C_SIGN_PURPLE, K_SIGN_FACE)

                # Curved Greenville emerald-green side borders (left wide diagonal sweep + right accent strip)
                left_green = inner.intersection(Polygon([(-W, -1), (-0.96, -1), (-1.38, 2.2), (-W, 2.2)]))
                right_green = inner.intersection(Polygon([(1.36, -1), (W, -1), (W, 2.2), (1.44, 2.2)]))
                m.extrude_poly_2d(left_green, z0 + 0.012, z0 + 0.020, C_SIGN_GREEN, C_SIGN_GREEN, K_SIGN_FACE)
                m.extrude_poly_2d(right_green, z0 + 0.012, z0 + 0.020, C_SIGN_GREEN, C_SIGN_GREEN, K_SIGN_FACE)

                # Bottom-left Greenville civic "g" circular badge (original crisp vector geometry!)
                gx, gy = -1.24, 0.34
                m.extrude_poly_2d(disc_2d(gx, gy, 0.29, 16), z0 + 0.020, z0 + 0.032, C_SIGN_LIME, C_SIGN_GREEN, K_SIGN_FACE)
                m.extrude_poly_2d(disc_2d(gx, gy, 0.245, 16), z0 + 0.032, z0 + 0.038, C_SIGN_GREEN, C_SIGN_GREEN, K_SIGN_FACE)
                if near:
                    # Stylized swirl "g" ring in bright sky-blue & white inside badge
                    ring_g = disc_2d(gx, gy + 0.03, 0.14, 14).difference(disc_2d(gx, gy + 0.03, 0.082, 12))
                    tail_g = disc_2d(gx, gy - 0.085, 0.12, 12).difference(disc_2d(gx, gy - 0.085, 0.070, 10))
                    m.extrude_poly_2d(ring_g.union(tail_g), z0 + 0.038, z0 + 0.048, C_SIGN_BLUE, C_SIGN_BLUE, K_SIGN_FACE)

                if near:
                    # Crisp 3D bold white lettering: "Nicholtown" / "Community Center"
                    add_words(m, "Nicholtown", (1.26, 1.24), 0.255, C_WHITE, z0 + 0.044,
                              depth=0.022, max_width=2.05, align="right", kind=K_SIGN_FACE, stout=0.95, simplify_tol=0.0038)
                    add_words(m, "Community Center", (1.26, 0.90), 0.228, C_WHITE, z0 + 0.044,
                              depth=0.022, max_width=2.24, align="right", kind=K_SIGN_FACE, stout=0.90, simplify_tol=0.0038)
                    # Bottom address & department line
                    add_words(m, "112 Rebecca Street | City of Greenville Parks & Rec", (0.20, 0.16),
                              0.080, C_CREAM, z0 + 0.034, depth=0.012, max_width=2.10,
                              align="center", kind=K_SIGN_FACE, stout=0.65, simplify_tol=0.0050)

                    # Five circular civic amenity icon badges below title (matching center2.jpg!)
                    icon_xs = [-0.28, 0.08, 0.44, 0.80, 1.16]
                    icon_y = 0.50
                    for idx_i, ix in enumerate(icon_xs):
                        m.extrude_poly_2d(disc_2d(ix, icon_y, 0.145, 14), z0 + 0.018, z0 + 0.028,
                                          C_SIGN_LIME, C_SIGN_GREEN, K_SIGN_FACE)
                        m.extrude_poly_2d(disc_2d(ix, icon_y, 0.125, 14), z0 + 0.028, z0 + 0.035,
                                          C_CREAM, C_CREAM, K_SIGN_FACE)
                        # Simple crisp silhouette glyph inside each circle
                        glyph = _amenity_glyph(idx_i, ix, icon_y)
                        m.extrude_poly_2d(glyph, z0 + 0.035, z0 + 0.042, C_SIGN_PURPLE, C_SIGN_PURPLE, K_SIGN_FACE)

    # Collision box for monument sign
    if near:
        with placed(col_bldg, (sx, sy, sz), SIGN_YAW):
            col_bldg.box_part(-W / 2.0, -0.4, -0.20, W / 2.0, Y_bot + H_edge + H_arch, 0.20)

    # --- Classic Black Lantern Park Lamp Post right behind the Monument Sign (center2.jpg!) ---
    lx, lz = LAMP_POS_XZ
    ly = terrain.graded_local(lx, lz)
    pole_h = 3.75
    m.cylinder((lx, ly - 0.40, lz), (lx, ly + pole_h, lz), 0.055, C_DARK_FRAME, 8 if near else 5, cap=True)
    if near:
        # Fluted cast base pedestal
        m.cylinder((lx, ly - 0.30, lz), (lx, ly + 0.55, lz), 0.12, C_DARK_FRAME, 8, cap=True)
        m.cylinder((lx, ly + 0.55, lz), (lx, ly + 0.82, lz), 0.085, C_DARK_FRAME, 8, cap=True)
    # Tapered black carriage lantern head with warm glowing glass panes
    lh_y = ly + pole_h
    m.box_part(lx - 0.16, lh_y - 0.04, lz - 0.16, lx + 0.16, lh_y + 0.04, lz + 0.16, C_DARK_FRAME, K_PAINT)
    m.box_part(lx - 0.15, lh_y + 0.04, lz - 0.15, lx + 0.15, lh_y + 0.46, lz + 0.15, C_WARM_GLOW, K_LAMP)
    if near:
        night.box_part(lx - 0.17, lh_y + 0.03, lz - 0.17, lx + 0.17, lh_y + 0.47, lz + 0.17, C_WARM_GLOW, K_LAMP)
        # Corner lantern mullions
        for dx in (-0.16, 0.16):
            for dz in (-0.16, 0.16):
                m.box_part(lx + dx - 0.02, lh_y, lz + dz - 0.02, lx + dx + 0.02, lh_y + 0.48, lz + dz + 0.02,
                           C_DARK_FRAME, K_PAINT)
    # Pagoda lantern cap & finial
    m.box_part(lx - 0.24, lh_y + 0.46, lz - 0.24, lx + 0.24, lh_y + 0.54, lz + 0.24, C_DARK_FRAME, K_PAINT)
    m.box_part(lx - 0.14, lh_y + 0.54, lz - 0.14, lx + 0.14, lh_y + 0.64, lz + 0.14, C_DARK_FRAME, K_PAINT)
    m.cylinder((lx, lh_y + 0.64, lz), (lx, lh_y + 0.78, lz), 0.022, C_DARK_FRAME, 6, cap=True)
    if near:
        col_bldg.box_part(lx - 0.14, ly - 0.3, lz - 0.14, lx + 0.14, ly + pole_h + 0.5, lz + 0.14)


def _amenity_glyph(idx: int, cx: float, cy: float) -> Polygon:
    """Clean original geometric icon silhouettes for the 5 circular amenity badges."""
    if idx == 0:  # Community building / hall
        return unary_union([
            box(cx - 0.075, cy - 0.055, cx + 0.075, cy + 0.025),
            Polygon([(cx - 0.088, cy + 0.022), (cx + 0.088, cy + 0.022), (cx, cy + 0.078)]),
        ])
    if idx == 1:  # Family / playground
        return unary_union([
            disc_2d(cx - 0.035, cy + 0.042, 0.024, 10),
            box(cx - 0.055, cy - 0.052, cx - 0.015, cy + 0.016),
            disc_2d(cx + 0.038, cy + 0.024, 0.020, 10),
            box(cx + 0.020, cy - 0.052, cx + 0.056, cy + 0.002),
        ])
    if idx == 2:  # Picnic shelter / park table
        return unary_union([
            Polygon([(cx - 0.085, cy + 0.030), (cx + 0.085, cy + 0.030), (cx, cy + 0.078)]),
            box(cx - 0.065, cy - 0.015, cx + 0.065, cy + 0.005),
            box(cx - 0.075, cy - 0.055, cx - 0.055, cy + 0.032),
            box(cx + 0.055, cy - 0.055, cx + 0.075, cy + 0.032),
        ])
    if idx == 3:  # Basketball
        ring = disc_2d(cx, cy, 0.082, 16).difference(disc_2d(cx, cy, 0.062, 14))
        cross = unary_union([
            box(cx - 0.075, cy - 0.010, cx + 0.075, cy + 0.010),
            box(cx - 0.010, cy - 0.075, cx + 0.010, cy + 0.075),
        ])
        return unary_union([ring, cross])
    # idx == 4: Fitness dumbbell
    return unary_union([
        box(cx - 0.075, cy - 0.014, cx + 0.075, cy + 0.014),
        box(cx - 0.082, cy - 0.052, cx - 0.052, cy + 0.052),
        box(cx + 0.052, cy - 0.052, cx + 0.082, cy + 0.052),
    ])


# ---------------------------------------------------------------------------
# 5. Floor Height Grid & Handoff Metadata JSON
# ---------------------------------------------------------------------------
def build_floor_grid(terrain: TerrainSampler) -> dict:
    """Bake a 0.5 m walkable/rideable surface height grid (in world cm, 0 = not paved)
    matching honor_plaza.gd::floor_y() conventions."""
    step = 0.5
    # Local bounding box covering all paved/walkable areas
    lx0, lz0 = -17.0, -33.0
    lx1, lz1 = 26.0, 26.0
    wide = int(round((lx1 - lx0) / step)) + 1
    deep = int(round((lz1 - lz0) / step)) + 1
    cm = [0] * (wide * deep)

    # Precompute ramp segment polygons & linear elevations
    ramp_segs = []
    for i in range(len(RAMP_WAYPOINTS) - 1):
        ax, az, ay, _ = RAMP_WAYPOINTS[i]
        bx, bz, by, _ = RAMP_WAYPOINTS[i + 1]
        dx, dz = bx - ax, bz - az
        ln = max(1e-6, math.hypot(dx, dz))
        nx, nz = -dz / ln, dx / ln
        hw = RAMP_HALF_W + 0.15
        poly = Polygon([
            (ax - nx * hw, az - nz * hw),
            (ax + nx * hw, az + nz * hw),
            (bx + nx * hw, bz + nz * hw),
            (bx - nx * hw, bz - nz * hw),
        ])
        ramp_segs.append((poly, ax, az, ay, dx, dz, ln, by - ay))

    breezeway_poly = Polygon([(-3.7, 14.1), (-0.5, 14.1), (1.9, 24.9), (-0.9, 24.9)])

    for j in range(deep):
        lz = lz0 + j * step
        for i in range(wide):
            lx = lx0 + i * step
            y_loc: float | None = None
            # Entry plaza & covered porch (y_local = 0.0)
            if (12.1 <= lx <= 16.6 and -1.7 <= lz <= 14.4) or (4.5 <= lx <= 16.6 and 9.2 <= lz <= 14.4):
                y_loc = 0.0
            elif (-16.5 <= lx <= 5.4 and 10.5 <= lz <= 14.3) or (-16.5 <= lx <= -13.5 and -4.3 <= lz <= 10.6):
                y_loc = 0.0
            elif 4.9 <= lx <= 16.5 and 14.3 < lz <= 15.7:
                t = (lz - 14.35) / 1.30
                p_drop = min(-0.08, max(-0.45, terrain.graded_local(10.5, 15.2)))
                y_loc = p_drop * max(0.0, min(1.0, t))
            elif -12.6 <= lx <= -4.8 and -32.1 <= lz <= -25.7:
                y_loc = 0.95
            else:
                from shapely.geometry import Point
                pt = Point(lx, lz)
                for poly, ax, az, ay, dx, dz, ln, dy in ramp_segs:
                    if poly.contains(pt):
                        t = max(0.0, min(1.0, ((lx - ax) * dx + (lz - az) * dz) / (ln * ln)))
                        y_loc = ay + dy * t
                        break
                if y_loc is None and breezeway_poly.contains(pt):
                    t = max(0.0, min(1.0, (lz - 14.15) / (24.85 - 14.15)))
                    y_loc = -0.85 * t
            if y_loc is not None:
                cm[j * wide + i] = int(round((PIVOT_Y + y_loc) * 100.0))

    return {
        "x": round(PIVOT_X + lx0, 2),
        "z": round(PIVOT_Z + lz0, 2),
        "step": step,
        "wide": wide,
        "deep": deep,
        "cm": cm,
    }


def _world_ring(local_pts: list[tuple[float, float]]) -> list[list[float]]:
    return [[round(PIVOT_X + x, 2), round(PIVOT_Z + z, 2)] for x, z in local_pts]


def build_metadata(terrain: TerrainSampler, meshes: list[dict]) -> dict:
    # Compute exact local & world bounds across all visual meshes
    vis_pos = np.vstack([m["pos"] for m in meshes if not m.get("collision_only") and len(m["pos"])])
    bmin = vis_pos.min(0).astype(float).tolist()
    bmax = vis_pos.max(0).astype(float).tolist()

    # Ramp verification report
    ramp_segs_info = []
    max_slope = 0.0
    for i in range(len(RAMP_WAYPOINTS) - 1):
        a, b = RAMP_WAYPOINTS[i], RAMP_WAYPOINTS[i + 1]
        horiz = math.hypot(b[0] - a[0], b[1] - a[1])
        dy = abs(b[2] - a[2])
        slope_pct = (dy / horiz * 100.0) if horiz > 1e-6 else 0.0
        max_slope = max(max_slope, slope_pct)
        ramp_segs_info.append({
            "from": a[3], "to": b[3],
            "horiz_m": round(horiz, 2), "rise_m": round(dy, 2),
            "slope_pct": round(slope_pct, 2), "ada_ok": slope_pct <= 8.34,
        })

    # World-space keep rings (for world_builder.lm_keep — prevents trees, shrubs, lamps, generic props)
    keep_rings = [
        # Main renovated community center + entrance plaza + covered porch + accessible ramp + sign bed
        _world_ring([
            (-17.5, -17.0), (15.5, -17.0), (25.2, -16.0), (25.2, -2.0),
            (18.0, 15.2), (-17.5, 15.2),
        ]),
        # South Gym / Recreation Wing + east entry apron + breezeway
        _world_ring([
            (-24.2, 16.5), (2.2, 16.5), (2.2, 53.8), (-24.2, 53.8),
        ]),
        # North Park Picnic Shelter
        _world_ring([
            (-13.8, -33.2), (-3.8, -33.2), (-3.8, -24.8), (-13.8, -24.8),
        ]),
    ]

    # World-space pooled night light positions
    lamp_y = terrain.graded_local(*LAMP_POS_XZ) + 3.95
    lights_local = [
        ("entrance_canopy", 13.6, 4.95, 5.3),
        ("entrance_porch_south", 9.0, 4.95, 10.6),
        ("covered_porch_south", -4.5, 3.15, 12.6),
        ("covered_porch_west", -15.0, 3.15, 4.5),
        ("monument_sign_lantern", LAMP_POS_XZ[0], lamp_y, LAMP_POS_XZ[1]),
        ("gym_east_entry", 0.9, 2.25, 27.6),
        ("north_shelter", -8.7, 3.70, -28.9),
    ]
    lights_world = [
        {"name": n, "world": [round(PIVOT_X + x, 2), round(PIVOT_Y + y, 2), round(PIVOT_Z + z, 2)],
         "local": [round(x, 2), round(y, 2), round(z, 2)]}
        for n, x, y, z in lights_local
    ]

    # Semantic markers for gameplay / camera / verification
    markers_local = {
        "entrance": [13.2, 0.0, 5.3],
        "ramp_top": [24.9, 1.76, -14.2],
        "ramp_bottom": [16.0, 0.0, 12.2],
        "parking_curb_ramp": [12.4, 0.0, 14.0],
        "monument_sign": [SIGN_POS_XZ[0], terrain.graded_local(*SIGN_POS_XZ) + 1.6, SIGN_POS_XZ[1]],
        "covered_porch": [-4.5, 0.0, 12.4],
        "gym_entry": [1.0, -0.85, 27.6],
        "north_shelter": [-8.7, 0.95, -28.9],
    }
    markers = {
        k: {
            "local": [round(v[0], 2), round(v[1], 2), round(v[2], 2)],
            "world": [round(PIVOT_X + v[0], 2), round(PIVOT_Y + v[1], 2), round(PIVOT_Z + v[2], 2)],
        }
        for k, v in markers_local.items()
    }

    return {
        "id": "nicholtown_community_center",
        "name": "Nicholtown Community Center",
        "address": "112 Rebecca Street, Greenville, SC 29607",
        "glb": "res://assets/v3/nicholtown/nicholtown_center.glb",
        "pivot": [PIVOT_X, PIVOT_Y, PIVOT_Z],
        "yaw_rad": 0.0,
        "bounds_local": {"min": [round(v, 3) for v in bmin], "max": [round(v, 3) for v in bmax]},
        "bounds_world": {
            "min": [round(PIVOT_X + bmin[0], 3), round(PIVOT_Y + bmin[1], 3), round(PIVOT_Z + bmin[2], 3)],
            "max": [round(PIVOT_X + bmax[0], 3), round(PIVOT_Y + bmax[1], 3), round(PIVOT_Z + bmax[2], 3)],
        },
        "footprint_m": {
            "width_ew": round(bmax[0] - bmin[0], 2),
            "depth_ns": round(bmax[2] - bmin[2], 2),
            "main_roof_height_m": 6.78,
            "gym_ridge_height_m": 10.55,
            "main_floor_world_y": PIVOT_Y,
            "gym_floor_world_y": round(PIVOT_Y - 0.85, 2),
        },
        "grade_pads_local": [
            {"x0": p[0], "z0": p[1], "x1": p[2], "z1": p[3], "y_local": p[4],
             "y_world": round(PIVOT_Y + p[4], 2), "r_in": p[5], "r_out": p[6]}
            for p in GRADE_PADS
        ],
        "keep_rings": keep_rings,
        # Suppress generic park picnic shelters, swingsets, tables, and interior Duke poles inside this Rect2
        "park_exclude_rect": [round(PIVOT_X - 25.0, 1), round(PIVOT_Z - 34.0, 1), 51.0, 90.0],
        # Reference-only exclusion boxes if Three.js ever suppresses generic GIS extrusions
        "gis_exclude_boxes_world": [
            {"name": "main_center_county_810", "min": [2028.0, 514.5], "max": [2055.5, 543.0]},
            {"name": "gym_wing_city_county", "min": [2018.5, 548.5], "max": [2043.0, 585.0]},
            {"name": "north_shelter_county_815", "min": [2029.5, 498.8], "max": [2038.5, 506.2]},
        ],
        "ramp_verification": {
            "clear_width_m": round(RAMP_HALF_W * 2.0, 2),
            "max_slope_pct": round(max_slope, 2),
            "ada_compliant": max_slope <= 8.34,
            "segments": ramp_segs_info,
        },
        "floor": build_floor_grid(terrain),
        "lights": lights_world,
        "markers": markers,
        "mesh_stats": {m["name"]: {"verts": int(len(m["pos"])), "tris": int(len(m["idx"]) // 3),
                                   "collision_only": bool(m.get("collision_only", False))}
                       for m in meshes},
        "sources": [
            "City of Greenville Nicholtown Community Center Renovation (reopened April 23, 2026; LMG Architects / Cely Construction): https://www.greenvillesc.gov/nicholtown-community-center-renovation",
            "Greenville County & City GIS building footprints in data/geo/buildings.geojson near 34.84066, -82.3788",
            "Greenville County parking & sidewalk outlines in data/geo/parking.geojson, data/geo/sidewalks.geojson",
            "Public street-level visual references (reference only, zero shipped pixels): build/greenville-reference-study/lookup/center1.jpg, center2.jpg",
        ],
    }


def main():
    terrain = TerrainSampler()

    main_near = MeshBuilder("main_center")
    main_far = MeshBuilder("main_center_far")
    gym_near = MeshBuilder("gym_wing")
    gym_far = MeshBuilder("gym_wing_far")
    grounds_near = MeshBuilder("site_grounds")
    grounds_far = MeshBuilder("site_grounds_far")
    sign_near = MeshBuilder("monument_sign")
    sign_far = MeshBuilder("monument_sign_far")
    night_glow = MeshBuilder("night_glow")
    col_walk = MeshBuilder("walk_surface-colonly", collision_only=True)
    col_bldg = MeshBuilder("buildings-colonly", collision_only=True)

    dummy_night = MeshBuilder("_dummy")
    dummy_col = MeshBuilder("_dummy_col", collision_only=True)

    build_main_center(main_near, night_glow, col_bldg, col_walk, near=True)
    build_main_center(main_far, dummy_night, dummy_col, dummy_col, near=False)

    build_gym_wing(gym_near, night_glow, col_bldg, near=True)
    build_gym_wing(gym_far, dummy_night, dummy_col, near=False)

    build_site_grounds(grounds_near, night_glow, col_bldg, col_walk, terrain, near=True)
    build_site_grounds(grounds_far, dummy_night, dummy_col, dummy_col, terrain, near=False)

    build_monument_sign(sign_near, night_glow, col_bldg, terrain, near=True)
    build_monument_sign(sign_far, dummy_night, dummy_col, terrain, near=False)

    builders = [
        main_near, main_far,
        gym_near, gym_far,
        grounds_near, grounds_far,
        sign_near, sign_far,
        night_glow,
        col_walk, col_bldg,
    ]
    meshes = [b.to_dict() for b in builders]

    glb_bytes = write_glb(GLB_PATH, meshes)
    meta = build_metadata(terrain, meshes)
    JSON_PATH.write_text(json.dumps(meta, separators=(",", ":")))

    total_near = sum(b.tris for b in (main_near, gym_near, grounds_near, sign_near))
    total_far = sum(b.tris for b in (main_far, gym_far, grounds_far, sign_far))
    print(f"Wrote {GLB_PATH} ({glb_bytes:,} bytes)")
    print(f"Wrote {JSON_PATH} ({JSON_PATH.stat().st_size:,} bytes)")
    print(f"Triangles: near={total_near:,}, far={total_far:,}, night={night_glow.tris:,}, "
          f"col_walk={col_walk.tris:,}, col_bldg={col_bldg.tris:,}")
    print(f"ADA ramp max slope: {meta['ramp_verification']['max_slope_pct']}% "
          f"(compliant={meta['ramp_verification']['ada_compliant']})")
    for b in builders:
        print(f"  {b.name:24s} verts={len(b.pos):6d}  tris={b.tris:6d}")


if __name__ == "__main__":
    main()
