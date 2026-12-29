"""Shared geo-frame, terrain sampling, grading model, and verified footprints for
the Cleveland Park Zoo Entry Playground (October 2026 renovation).

All coordinates use the game's Transverse Mercator frame:
  origin = (34.84545 N, -82.40113 W) [Liberty Bridge]
  +X east, +Y up, +Z south, metres.

Local site frame:
  ORIGIN_XZ = (1375.3, -150.4) — midpoint of the corridor between SW Shelter #2
  (old Shelter #30) and NE Shelter #1 (old Shelter #29), sandwiched between
  Cleveland Park Drive (NW, -Z_local) and Prisma Health Swamp Rabbit Trail (SE, +Z_local).
  YAW = 0.740240 rad (+42.41 deg CCW around +Y):
    +X_local = ( cos(YAW), -sin(YAW)) = SW -> NE along the playground corridor
    +Z_local = ( sin(YAW),  cos(YAW)) = NW (Cleveland Park Dr) -> SE (Swamp Rabbit Trail)
"""

from __future__ import annotations

import json
import math
import zlib
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
DATA_DIR = ROOT / "game" / "data"
OUT_DIR = ROOT / "game" / "assets" / "v3" / "cleveland_play"

# Corridor frame (exact match to game/world/cleveland_play.gd)
ORIGIN_X = 1375.3
ORIGIN_Z = -150.4
YAW = 0.740240  # atan2(89.8, 98.3) -> +42.41 deg
COS_Y = math.cos(YAW)
SIN_Y = math.sin(YAW)

# Verified centroids of the two replaced OSM picnic shelters (buildings.bin/json)
REPLACED_SHELTERS = [
    {"name": "Shelter_2_SW_old_30", "world_xz": [1325.2, -105.2], "radius_m": 12.0},
    {"name": "Shelter_1_NE_old_29", "world_xz": [1423.0, -195.4], "radius_m": 12.0},
]

# Five smoothly graded level pads (local frame lx, lz, half-extents hx, hz, target y, blend margin)
# Elevations match the real heightmap_4m.bin local means so cut/fill stays < ~0.4 m and
# Cleveland Park Drive (lz <= -20) and Swamp Rabbit Trail (lz >= +21.4) remain untouched.
GRADE_PADS = [
    # SW Picnic Shelter (#2 / old #30)
    {"id": "shelter_sw", "cx": -66.4, "cz": 0.6, "hx": 6.2, "hz": 8.4, "y": -18.84, "blend": 5.5},
    # SW Big-Kid (5-12) & Ninja Lobe
    {"id": "play_sw", "cx": -26.0, "cz": 0.0, "hx": 24.0, "hz": 12.6, "y": -18.92, "blend": 5.5},
    # Center Gathering Plaza
    {"id": "plaza_center", "cx": 5.8, "cz": -10.5, "hx": 6.4, "hz": 4.2, "y": -18.62, "blend": 4.5},
    # NE Toddlers & Babies (2-5) Lobe
    {"id": "play_ne", "cx": 35.5, "cz": -4.2, "hx": 21.5, "hz": 10.6, "y": -18.54, "blend": 5.5},
    # NE Picnic Shelter (#1 / old #29)
    {"id": "shelter_ne", "cx": 66.6, "cz": 0.2, "hx": 6.2, "hz": 8.4, "y": -18.40, "blend": 5.5},
]

# Exact finished floor elevations for each zone (pad surface top above graded terrain)
PAD_Y = {p["id"]: p["y"] for p in GRADE_PADS}

# Shelters (local center lx, lz, local yaw, finished floor y)
# Long axis (13.72 m / 45 ft) runs perpendicular to corridor (along Z_local, NW-SE),
# matching OSM ways 65698541 & 65698556 and the MKSK master plan.
SHELTERS = [
    {
        "id": "shelter_sw",
        "label": "Cleveland Park Shelter 2 (SW)",
        "lx": -66.4,
        "lz": 0.6,
        "lyaw": 0.0,
        "y": PAD_Y["shelter_sw"],
    },
    {
        "id": "shelter_ne",
        "label": "Cleveland Park Shelter 1 (NE)",
        "lx": 66.6,
        "lz": 0.2,
        "lyaw": 0.0,
        "y": PAD_Y["shelter_ne"],
    },
]


def to_world_xz(lx: float, lz: float) -> tuple[float, float]:
    """Convert local (lx, lz) to game world (x, z)."""
    return (
        ORIGIN_X + lx * COS_Y + lz * SIN_Y,
        ORIGIN_Z - lx * SIN_Y + lz * COS_Y,
    )


def to_local_xz(wx: float, wz: float) -> tuple[float, float]:
    """Convert game world (x, z) to local (lx, lz)."""
    dx = wx - ORIGIN_X
    dz = wz - ORIGIN_Z
    return (
        dx * COS_Y - dz * SIN_Y,
        dx * SIN_Y + dz * COS_Y,
    )


def to_world_vec(lx: float, ly: float, lz: float) -> tuple[float, float, float]:
    wx, wz = to_world_xz(lx, lz)
    return (wx, ly, wz)


def smoothstep(a: float, b: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def pad_blend_at(lx: float, lz: float) -> tuple[float, float]:
    """Exact same blending math as game/world/cleveland_play.gd grade(terrain).

    Returns (weight in [0, 1], target_y).
    Preserves Cleveland Park Drive (lz <= -17.5) and Swamp Rabbit Trail (lz >= +18.5).
    """
    best_w = 0.0
    num = 0.0
    den = 0.0
    for p in GRADE_PADS:
        dx = max(0.0, abs(lx - p["cx"]) - p["hx"])
        dz = max(0.0, abs(lz - p["cz"]) - p["hz"])
        dist = math.hypot(dx, dz)
        if dist >= p["blend"]:
            continue
        w = 1.0 - smoothstep(0.0, p["blend"], dist)
        if w > 0.0:
            best_w = max(best_w, w)
            num += w * p["y"]
            den += w
    if best_w <= 0.0:
        return 0.0, 0.0
    # Taper out cleanly before road (lz <= -17.5) and SRT (lz >= +18.5)
    road_guard = smoothstep(-19.2, -15.2, lz)
    trail_guard = 1.0 - smoothstep(15.5, 19.8, lz)
    w_eff = best_w * road_guard * trail_guard
    return w_eff, num / den


class TerrainSampler:
    """Samples game/data/heightmap_4m.bin with optional Cleveland Park pad grading."""

    def __init__(self, apply_grade: bool = True):
        meta = json.loads((DATA_DIR / "heightmap_4m.json").read_text())
        raw = zlib.decompress((DATA_DIR / "heightmap_4m.bin").read_bytes())
        self.hm = np.frombuffer(raw, dtype="<f2").reshape(meta["rows"], meta["cols"]).astype(np.float64)
        self.tx0 = float(meta["top_left_x_m"])
        self.tz0 = float(meta["top_left_z_m"])
        self.px = float(meta["px_m"])
        self.apply_grade = apply_grade

    def raw_world(self, wx: float, wz: float) -> float:
        u = (wx - self.tx0) / self.px - 0.5
        v = (wz - self.tz0) / self.px - 0.5
        i = max(0, min(self.hm.shape[1] - 2, int(math.floor(u))))
        j = max(0, min(self.hm.shape[0] - 2, int(math.floor(v))))
        f = max(0.0, min(1.0, u - i))
        g = max(0.0, min(1.0, v - j))
        return float(
            (self.hm[j, i] * (1.0 - f) + self.hm[j, i + 1] * f) * (1.0 - g)
            + (self.hm[j + 1, i] * (1.0 - f) + self.hm[j + 1, i + 1] * f) * g
        )

    def raw_local(self, lx: float, lz: float) -> float:
        wx, wz = to_world_xz(lx, lz)
        return self.raw_world(wx, wz)

    def height_local(self, lx: float, lz: float) -> float:
        y = self.raw_local(lx, lz)
        if not self.apply_grade:
            return y
        w, ty = pad_blend_at(lx, lz)
        return y * (1.0 - w) + ty * w

    def height_world(self, wx: float, wz: float) -> float:
        lx, lz = to_local_xz(wx, wz)
        return self.height_local(lx, lz)


def rounded_poly(pts_local: list[tuple[float, float]], corner_r: float = 1.6, steps: int = 5) -> list[tuple[float, float]]:
    """Smooth corners of a closed 2D polygon via quadratic Chaikin/arc filleting."""
    n = len(pts_local)
    out: list[tuple[float, float]] = []
    for i in range(n):
        p0 = np.array(pts_local[(i - 1) % n], float)
        p1 = np.array(pts_local[i], float)
        p2 = np.array(pts_local[(i + 1) % n], float)
        v1 = p0 - p1
        v2 = p2 - p1
        l1 = float(np.linalg.norm(v1))
        l2 = float(np.linalg.norm(v2))
        r = min(corner_r, l1 * 0.42, l2 * 0.42)
        if r < 1e-4:
            out.append((float(p1[0]), float(p1[1])))
            continue
        a = p1 + v1 / l1 * r
        b = p1 + v2 / l2 * r
        for k in range(steps):
            t = k / max(1, steps - 1)
            q = (1.0 - t) ** 2 * a + 2.0 * (1.0 - t) * t * p1 + t ** 2 * b
            out.append((float(q[0]), float(q[1])))
    return out


# Organic curvilinear play-lobe outlines in local (lx, lz), closely matching
# MKSK's CLEVELAND PARK - ZOO ENTRY PLAYGROUND master plan and OSM ways 65698564 & 65698499.
# Every vertex stays well clear of Cleveland Park Drive (lz <= -20), the red-maple avenue
# (lz <= -16.4), the preserved willow oaks ((+6.3, -0.2), (-14.5, +14.2), (+38.0, +14.3)),
# and the Prisma Health Swamp Rabbit Trail (lz >= +21.4).

SW_LOBE_CTRL = [
    (-49.2, -9.8),
    (-35.0, -12.0),
    (-1.8, -11.8),
    (-1.4, -3.5),
    (-4.5, 4.5),
    (-11.5, 10.6),
    (-26.5, 11.6),
    (-43.5, 10.4),
    (-49.6, 3.8),
]

SW_TURF_CTRL = [
    (-34.2, -11.6),
    (-2.0, -11.5),
    (-1.8, -3.4),
    (-5.0, 3.2),
    (-13.8, 3.8),
    (-20.2, 4.8),
    (-29.8, 4.6),
    (-35.2, 0.2),
    (-35.2, -6.4),
]

NE_LOBE_CTRL = [
    (13.2, -12.4),
    (55.4, -12.4),
    (57.2, -7.2),
    (55.8, 2.0),
    (47.2, 4.6),
    (36.0, 4.0),
    (26.5, 4.8),
    (17.5, 2.2),
    (13.0, -4.6),
]

CENTER_PLAZA_CTRL = [
    (-0.8, -14.0),
    (12.4, -14.0),
    (12.4, -8.8),
    (9.6, -6.2),
    (2.2, -6.2),
    (-0.8, -8.8),
]


def sw_lobe_poly() -> list[tuple[float, float]]:
    return rounded_poly(SW_LOBE_CTRL, corner_r=3.6, steps=6)


def sw_turf_poly() -> list[tuple[float, float]]:
    return rounded_poly(SW_TURF_CTRL, corner_r=3.2, steps=6)


def ne_lobe_poly() -> list[tuple[float, float]]:
    return rounded_poly(NE_LOBE_CTRL, corner_r=3.4, steps=6)


def center_plaza_poly() -> list[tuple[float, float]]:
    return rounded_poly(CENTER_PLAZA_CTRL, corner_r=2.2, steps=5)


def shelter_pad_poly(cx: float, cz: float, hx: float = 5.4, hz: float = 7.7) -> list[tuple[float, float]]:
    return rounded_poly(
        [(cx - hx, cz - hz), (cx + hx, cz - hz), (cx + hx, cz + hz), (cx - hx, cz + hz)],
        corner_r=0.65,
        steps=4,
    )


def keep_rings_local() -> list[list[tuple[float, float]]]:
    """Tight keep polygons in local (lx, lz) for clearing trees/scatter/Duke lamps.

    Preserves the real red-maple avenue along Cleveland Park Drive (lz <= -16.4),
    the mature willow oak at (+6.3, -0.2), and the SE willow oaks at (-14.5, +14.2)
    and (+38.0, +14.3).
    """
    return [
        # SW Shelter #2 pad + 1.4m clearance
        shelter_pad_poly(-66.4, 0.6, 6.6, 9.0),
        # SW Play Lobe + NW walkway strip (stopping at lz = -15.4 to preserve red maples)
        rounded_poly(
            [
                (-51.2, -15.2),
                (-0.4, -15.2),
                (-0.4, -2.5),
                (-4.0, 5.5),
                (-11.0, 11.8),
                (-26.5, 12.8),
                (-44.8, 11.6),
                (-51.2, 4.4),
            ],
            corner_r=2.2,
            steps=4,
        ),
        # Center Plaza (stopping at lz = -5.0 so mature willow oak at (+6.3, -0.2) is kept)
        rounded_poly(
            [(-1.2, -15.2), (13.0, -15.2), (13.0, -7.8), (9.8, -5.2), (2.0, -5.2), (-1.2, -7.8)],
            corner_r=1.5,
            steps=4,
        ),
        # NE Play Lobe + NW walkway strip
        rounded_poly(
            [
                (12.2, -15.2),
                (58.4, -15.2),
                (58.8, -6.8),
                (57.2, 3.2),
                (47.6, 6.0),
                (35.8, 5.4),
                (26.2, 6.2),
                (16.6, 3.2),
                (12.2, -4.2),
            ],
            corner_r=2.2,
            steps=4,
        ),
        # NE Shelter #1 pad + 1.4m clearance
        shelter_pad_poly(66.6, 0.2, 6.6, 9.0),
    ]


def keep_rings_world() -> list[list[list[float]]]:
    return [
        [[round(wx, 2), round(wz, 2)] for lx, lz in ring for wx, wz in [to_world_xz(lx, lz)]]
        for ring in keep_rings_local()
    ]
