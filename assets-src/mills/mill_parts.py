"""Procedural Greenville textile-mill architectural kit (Godot court_square shader).

Builds original, reference-verified multi-story brick mill buildings, Romanesque
and utilitarian stair/bell towers, adaptive-reuse entrance pavilions, elevated
hemispherical-bottom steel water towers, and tapered brick smokestacks.

Every mill is authored in a clean facade-aligned local frame `(u, y, v)`:
  - `u`: left-to-right across the primary street-facing facade (meters)
  - `y`: elevation relative to the landmark origin's terrain height (meters)
  - `v`: outward normal toward the primary street (meters)

`MillBuilder` transforms every vertex, normal, and `-colonly` collision prism
into the exact `landmarks.json` GLB frame (`lm.x, lm.z, heading_deg`), so every
building aligns 1:1 with `buildings.bin` and `heightmap_4m.bin` while preserving
the landmark origin and orientation.
"""

from __future__ import annotations

import json
import math
import struct
import sys
import zlib
from pathlib import Path

import numpy as np
from shapely.geometry import Polygon, box as sbox
from shapely.geometry.polygon import orient
import shapely

ROOT = Path(__file__).resolve().parents[2]
for p in (
    ROOT / "assets-src/december24/landmarks",
    ROOT / "assets-src/downtown",
    ROOT / "assets-src/downtown/december",
):
    if str(p) not in sys.path:
        sys.path.insert(0, str(p))

import kit  # noqa: E402
from kit import (  # noqa: E402
    BRICK,
    FAN,
    FLUTE,
    FRET,
    LAMP,
    METAL,
    OFFICE,
    PAINT,
    SHOP,
    STONE,
    WINDOW,
    Hole,
    Model,
    arc,
    hexa,
    mix,
    rod,
    seed_of,
    tone,
    window,
)

# ---------------------------------------------------------------------------
# Terrain & coordinate utilities (read-only against game/data/)
# ---------------------------------------------------------------------------

class Heightmap:
    def __init__(self):
        meta = json.loads((ROOT / "game/data/heightmap_4m.json").read_text())
        raw = zlib.decompress((ROOT / "game/data/heightmap_4m.bin").read_bytes())
        self.meta = meta
        self.grid = np.frombuffer(raw, "<f2").reshape(meta["rows"], meta["cols"]).astype(np.float32)

    def height(self, wx: float, wz: float) -> float:
        m = self.meta
        col = (wx - m["top_left_x_m"]) / m["px_m"] - 0.5
        row = (wz - m["top_left_z_m"]) / m["px_m"] - 0.5
        c0 = int(np.clip(math.floor(col), 0, m["cols"] - 2))
        r0 = int(np.clip(math.floor(row), 0, m["rows"] - 2))
        fc = float(np.clip(col - c0, 0.0, 1.0))
        fr = float(np.clip(row - r0, 0.0, 1.0))
        g = self.grid
        return float(
            (g[r0, c0] * (1.0 - fc) + g[r0, c0 + 1] * fc) * (1.0 - fr)
            + (g[r0 + 1, c0] * (1.0 - fc) + g[r0 + 1, c0 + 1] * fc) * fr
        )


class MillFrame:
    """Maps facade-aligned mill coords `(u, y, v)` <-> world XZ <-> landmark GLB space.

    In world XZ (Godot: +X east, +Z south):
      - `v_ang_deg` is the outward normal angle of the primary front (`atan2(vz, vx)`).
      - `+v = (cos(v_ang), sin(v_ang))` points out toward the street.
      - `+u = (vz, -vx)` runs left-to-right across the facade when viewed from the street.
    In landmark GLB space (`world_builder._lm_xf(lm)`):
      - `theta = -radians(lm["heading_deg"])`
      - world offset from `(lm.x, lm.z)`:
            wx = lm.x + lx * cos(theta) + lz * sin(theta)
            wz = lm.z - lx * sin(theta) + lz * cos(theta)
    And `kit.Model` writes `(kx, ky, kd)` as GLB `(-kx, ky, -kd)`.
    Therefore we can author directly in `kit.Model` `(u, y, v)` and apply one exact
    2D rigid transform `(u, v) -> (kx, kd)` at GLB export time!
    """

    def __init__(self, lm: dict, cx: float, cz: float, v_ang_deg: float, hm: Heightmap):
        self.lm = lm
        self.cx = cx
        self.cz = cz
        self.v_ang_deg = v_ang_deg
        self.hm = hm
        self.lm_y = hm.height(lm["x"], lm["z"])

        rad = math.radians(v_ang_deg)
        self.vx, self.vz = math.cos(rad), math.sin(rad)
        self.ux, self.uz = self.vz, -self.vx

        th = -math.radians(lm["heading_deg"])
        self.ct, self.st = math.cos(th), math.sin(th)

    def uv_to_world(self, u: float, v: float) -> tuple[float, float]:
        return (self.cx + u * self.ux + v * self.vx, self.cz + u * self.uz + v * self.vz)

    def world_to_uv(self, wx: float, wz: float) -> tuple[float, float]:
        dx, dz = wx - self.cx, wz - self.cz
        return (dx * self.ux + dz * self.uz, dx * self.vx + dz * self.vz)

    def world_to_glb(self, wx: float, wz: float) -> tuple[float, float]:
        dx, dz = wx - self.lm["x"], wz - self.lm["z"]
        lx = dx * self.ct - dz * self.st
        lz = dx * self.st + dz * self.ct
        return (lx, lz)

    def uv_to_glb(self, u: float, v: float) -> tuple[float, float]:
        wx, wz = self.uv_to_world(u, v)
        return self.world_to_glb(wx, wz)

    def kit_to_glb_pos(self, pos_arr: np.ndarray) -> np.ndarray:
        """Transform `kit.Model` positions (which are `(-u, y, -v)`) into landmark GLB `(lx, y, lz)`."""
        u = -pos_arr[:, 0]
        y = pos_arr[:, 1]
        v = -pos_arr[:, 2]
        wx = self.cx + u * self.ux + v * self.vx
        wz = self.cz + u * self.uz + v * self.vz
        dx = wx - self.lm["x"]
        dz = wz - self.lm["z"]
        lx = dx * self.ct - dz * self.st
        lz = dx * self.st + dz * self.ct
        return np.column_stack([lx, y, lz]).astype("<f4")

    def kit_to_glb_nrm(self, nrm_arr: np.ndarray) -> np.ndarray:
        """Transform `kit.Model` normals (which are `(-nu, ny, -nv)`) into landmark GLB `(nlx, ny, nlz)`."""
        nu = -nrm_arr[:, 0]
        ny = nrm_arr[:, 1]
        nv = -nrm_arr[:, 2]
        nwx = nu * self.ux + nv * self.vx
        nwz = nu * self.uz + nv * self.vz
        nlx = nwx * self.ct - nwz * self.st
        nlz = nwx * self.st + nwz * self.ct
        out = np.column_stack([nlx, ny, nlz]).astype("<f4")
        lens = np.linalg.norm(out, axis=1, keepdims=True)
        return np.divide(out, np.maximum(lens, 1e-8))

    def rel_ground_box(self, u0: float, u1: float, v0: float, v1: float, steps: int = 5) -> tuple[float, float]:
        """Return (min_rel_y, max_rel_y) of terrain across a `(u0..u1, v0..v1)` box relative to `lm_y`."""
        ys = []
        for i in range(steps):
            u = u0 + (u1 - u0) * i / max(1, steps - 1)
            for j in range(steps):
                v = v0 + (v1 - v0) * j / max(1, steps - 1)
                wx, wz = self.uv_to_world(u, v)
                ys.append(self.hm.height(wx, wz) - self.lm_y)
        return (min(ys), max(ys))

    def rel_ground_pt(self, u: float, v: float) -> float:
        wx, wz = self.uv_to_world(u, v)
        return self.hm.height(wx, wz) - self.lm_y


# ---------------------------------------------------------------------------
# Standalone GLB writer (supports colliders without needing an `old` GLB!)
# ---------------------------------------------------------------------------

def write_mill_glb(path: Path, model: Model, frame: MillFrame, include_colliders: bool = True) -> dict:
    """Write a self-contained court_square GLB transformed into the landmark's exact frame."""
    model.finish()
    doc = dict(
        asset=dict(version="2.0", generator="assets-src/mills/build_mills.py"),
        scene=0,
        scenes=[dict(nodes=[])],
        nodes=[],
        meshes=[],
        materials=[
            dict(
                name="court_square",
                doubleSided=True,
                pbrMetallicRoughness=dict(metallicFactor=0.0, roughnessFactor=0.85),
            )
        ],
        accessors=[],
        bufferViews=[],
        buffers=[],
    )
    data = bytearray()

    def add(a, kind, **kw):
        a = np.ascontiguousarray(a.astype(kind))
        comp = {"<f4": 5126, "u1": 5121, "<u2": 5123, "<u4": 5125}[kind]
        doc["bufferViews"].append(
            dict(
                buffer=0,
                byteOffset=len(data),
                byteLength=a.nbytes,
                target=34963 if a.ndim == 1 else 34962,
            )
        )
        data.extend(a.tobytes())
        data.extend(bytes(-len(data) % 4))
        doc["accessors"].append(
            dict(
                bufferView=len(doc["bufferViews"]) - 1,
                componentType=comp,
                count=len(a),
                type="SCALAR" if a.ndim == 1 else f"VEC{a.shape[1]}",
                **kw,
            )
        )
        return len(doc["accessors"]) - 1

    def add_node(name: str, mesh_dict: dict):
        doc["meshes"].append(mesh_dict)
        idx = len(doc["nodes"])
        doc["nodes"].append(dict(name=name, mesh=len(doc["meshes"]) - 1))
        doc["scenes"][0]["nodes"].append(idx)

    visual_stats = []

    def emit_visual(name: str, m):
        if not m.idx:
            return
        pos_raw = np.array(m.pos, "<f4")
        nrm_raw = np.array(m.nrm, "<f4")
        pos = frame.kit_to_glb_pos(pos_raw)
        nrm = frame.kit_to_glb_nrm(nrm_raw)
        col = np.rint(np.clip(np.array(m.col), 0.0, 1.0) * 255.0).astype("u1")
        uv = np.array(m.uv, "<f4")
        uv2 = np.array(m.uv2, "<f4")
        key = np.c_[
            (pos * 10000.0).round(),
            (nrm * 1000.0).round(),
            col,
            (uv * 10000.0).round(),
            (uv2 * 10000.0).round(),
        ].astype(np.int64)
        _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        order = np.argsort(first)
        rank = np.argsort(order)
        ids = rank[inv.ravel()[np.array(m.idx)]]
        s = first[order]
        pos = pos[s]
        nrm = nrm[s]
        col = col[s]
        uv = uv[s]
        uv2 = uv2[s]

        # Verify triangle winding matches normals (keep outward)
        tri_ids = ids.reshape(-1, 3)
        valid = (tri_ids[:, 0] != tri_ids[:, 1]) & (tri_ids[:, 1] != tri_ids[:, 2]) & (tri_ids[:, 0] != tri_ids[:, 2])
        tri_ids = tri_ids[valid]
        a, b, c = pos[tri_ids[:, 0]], pos[tri_ids[:, 1]], pos[tri_ids[:, 2]]
        cross = np.cross(b - a, c - a)
        area2 = np.linalg.norm(cross, axis=1)
        keep = area2 > 1e-8
        tri_ids = tri_ids[keep]
        cross = cross[keep]
        dot = (cross * nrm[tri_ids[:, 0]]).sum(axis=1)
        flip = dot < 0.0
        if np.any(flip):
            tri_ids[flip] = tri_ids[flip][:, [0, 2, 1]]
        ids = tri_ids.ravel()

        visual_stats.append((len(tri_ids), len(pos), pos.min(0).astype(float), pos.max(0).astype(float)))
        prim = dict(
            attributes=dict(
                POSITION=add(pos, "<f4", min=pos.min(0).astype(float).tolist(), max=pos.max(0).astype(float).tolist()),
                NORMAL=add(nrm, "<f4"),
                COLOR_0=add(col, "u1", normalized=True),
                TEXCOORD_0=add(uv, "<f4"),
                TEXCOORD_1=add(uv2, "<f4"),
            ),
            indices=add(ids, "<u2" if len(pos) < 65536 else "<u4"),
            material=0,
        )
        add_node(name, dict(name=name, primitives=[prim]))

    emit_visual(model.name, model.mesh)
    for part_name, part_mesh in model.parts.items():
        emit_visual(part_name, part_mesh)

    collider_tris = 0
    keep_rings: list[list[list[float]]] = []
    if include_colliders:
        for col_name, tris in model.colliders.items():
            if not tris:
                continue
            raw_pts = np.array([[(-x, y, -d) for x, y, d in t] for t in tris], dtype="<f4").reshape(-1, 3)
            glb_pts = frame.kit_to_glb_pos(raw_pts).round(4)
            u, inv = np.unique(glb_pts, axis=0, return_inverse=True)
            tri = inv.ravel().reshape(-1, 3)
            tri = tri[(tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])]
            if len(tri) == 0:
                continue
            collider_tris += len(tri)
            # Compute exact world-space 2D footprint ring (up to 0.75 m tree clearance) for world_builder.lm_keep
            wx_all = frame.lm["x"] + u[:, 0] * frame.ct + u[:, 2] * frame.st
            wz_all = frame.lm["z"] - u[:, 0] * frame.st + u[:, 2] * frame.ct
            hull2d = shapely.MultiPoint(np.column_stack([wx_all, wz_all])).convex_hull
            if hull2d.geom_type == "Polygon" and hull2d.area > 1.0:
                # Avoid reserving a row of multi-metre voids alongside narrow piers.
                margin = min(0.75, 0.8 * hull2d.area / hull2d.length)
                grown = hull2d.buffer(margin, join_style=2)
                ring_coords = list(orient(grown, 1.0).exterior.coords)[:-1]
                keep_rings.append([[round(float(x), 2), round(float(z), 2)] for x, z in ring_coords])
            cname = col_name if col_name.endswith("-colonly") else f"{col_name}-colonly"
            add_node(
                cname,
                dict(
                    name=cname,
                    primitives=[
                        dict(
                            attributes=dict(
                                POSITION=add(
                                    u,
                                    "<f4",
                                    min=u.min(0).astype(float).tolist(),
                                    max=u.max(0).astype(float).tolist(),
                                )
                            ),
                            indices=add(tri.ravel(), "<u4"),
                        )
                    ],
                ),
            )

    doc["buffers"] = [dict(byteLength=len(data))]
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out = (
        struct.pack("<4sIIII", b"glTF", 2, 28 + len(js) + len(data), len(js), 0x4E4F534A)
        + js
        + struct.pack("<II", len(data), 0x004E4942)
        + bytes(data)
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(out)

    lo = np.min([s[2] for s in visual_stats], axis=0).tolist()
    hi = np.max([s[3] for s in visual_stats], axis=0).tolist()
    rel_res = path.relative_to(ROOT / "game").as_posix() if path.is_relative_to(ROOT / "game") else path.name
    return dict(
        path=f"res://{rel_res}",
        triangles=sum(s[0] for s in visual_stats),
        vertices=sum(s[1] for s in visual_stats),
        collider_triangles=collider_tris,
        bytes=len(out),
        bounds_min=[round(v, 3) for v in lo],
        bounds_max=[round(v, 3) for v in hi],
        keep_rings=keep_rings,
    )


# ---------------------------------------------------------------------------
# Reusable Textile-Mill Architectural Components
# ---------------------------------------------------------------------------

def add_box_collider(m: Model, name: str, u0: float, u1: float, v0: float, v1: float, y0: float, y1: float):
    """Add a clean `-colonly` solid box prism in `(u, v)` mill space."""
    m.solid(name, sbox(u0, v0, u1, v1), y0, y1)


def mill_elevation(
    m: Model,
    f,
    *,
    base_y: float,
    floor_h: float,
    floors: int,
    n_bays: int,
    brick: str = "9a4c38",
    brick_alt: str = "8b4130",
    sash: str = "f6ecd8",
    sill: str = "d9c2a0",
    arch_brick: str = "7d3728",
    arch_rise: float = 0.34,
    win_w_frac: float = 0.58,
    win_h_frac: float = 0.68,
    win_sill_off: float = 0.72,
    panes_x: int = 3,
    panes_y: int = 4,
    pilaster_every: int = 0,
    pilaster_stepped: bool = False,
    pilaster_w: float = 0.68,
    pilaster_d: float = 0.22,
    plinth_y0: float = -5.5,
    plinth_h: float = 0.65,
    plinth_col: str = "stone",
    basement_y0: float | None = None,
    basement_col: str | None = None,
    basement_windows: bool = False,
    cornice: str = "corbel",
    cornice_col: str = "white",
    parapet_h: float = 0.55,
    coping_col: str = "steel",
    skip_ground_bays: set[int] | None = None,
    arcade_ground_bays: set[int] | None = None,
    tie_plates: bool = True,
    downspouts_every: int = 0,
    lit: float = 0.36,
):
    """Draw a rhythmic multi-story brick mill elevation along a `Front` `f`."""
    w = f.width
    top_y = base_y + floors * floor_h
    pitch = w / max(1, n_bays)
    skip_g = skip_ground_bays or set()
    arcade_g = arcade_ground_bays or set()

    # Soft shadow under eaves/cornice
    f.shades.append((top_y, 1.35, 0.26))

    # Foundation skirt & optional basement level
    if basement_y0 is not None and basement_y0 < base_y - 0.5:
        b_col = basement_col or mix(brick, "umber", 0.32)
        b_kind = PAINT if basement_col in ("white", "cream", "oat", "e8dfd0", "d8cfc0") else BRICK
        b_holes = []
        if basement_windows:
            bw = min(pitch * win_w_frac, pitch - 0.9)
            bh = min(2.4, (base_y - basement_y0) * 0.58)
            by = base_y - bh - 0.55
            for i in range(n_bays):
                if i in skip_g:
                    continue
                cx = (i + 0.5) * pitch
                b_holes.append(Hole(cx - bw / 2, cx + bw / 2, by, by + bh, rise=min(0.24, arch_rise * 0.7)))
        f.wall(plinth_y0, base_y, b_holes, b_col, b_kind)
        for h in b_holes:
            window(
                f,
                h,
                depth=0.22,
                across=max(2, panes_x),
                up=2,
                frame=sash,
                kind=WINDOW,
                sill=sill,
                bars=0.045,
                border=0.075,
                lit=lit * 0.7,
            )
        # Water-table belt course between basement and main brick wall
        f.moulding(0.0, w, [(0.0, base_y - 0.14), (0.12, base_y - 0.10), (0.12, base_y + 0.08), (0.0, base_y + 0.14)], plinth_col)
    else:
        f.wall(plinth_y0, base_y + plinth_h, [], mix(brick, "umber", 0.35), BRICK)
        f.moulding(
            0.0,
            w,
            [(0.0, base_y + plinth_h - 0.12), (0.10, base_y + plinth_h - 0.06), (0.10, base_y + plinth_h + 0.06), (0.0, base_y + plinth_h + 0.12)],
            plinth_col,
        )

    # Build window openings per bay & floor
    holes = []
    arcade_holes = []
    win_w = min(pitch * win_w_frac, pitch - (pilaster_w + 0.55 if pilaster_every == 1 else 0.75))
    win_w = max(1.1, win_w)
    win_h = floor_h * win_h_frac

    for fl in range(floors):
        fy = base_y + fl * floor_h
        for i in range(n_bays):
            if fl == 0 and i in skip_g:
                continue
            cx = (i + 0.5) * pitch
            if fl == 0 and i in arcade_g:
                ah = Hole(cx - win_w * 0.56, cx + win_w * 0.56, fy + 0.04, fy + floor_h - 0.55, rise=arch_rise, deep=True)
                arcade_holes.append(ah)
                holes.append(ah)
            else:
                wy0 = fy + win_sill_off
                wy1 = min(fy + floor_h - 0.42, wy0 + win_h)
                holes.append(Hole(cx - win_w / 2, cx + win_w / 2, wy0, wy1, rise=arch_rise))

    # Main brick facade wall (with subtle vertical variation per section)
    wall_y0 = base_y if (basement_y0 is not None and basement_y0 < base_y - 0.5) else base_y + plinth_h
    if m.low:
        # In LOD1, draw solid brick wall + grouped window strips (fast & sharp from 150-1500m!)
        f.wall(wall_y0, top_y, [], brick, BRICK)
        for fl in range(floors):
            fy = base_y + fl * floor_h
            wy0 = fy + win_sill_off
            wy1 = min(fy + floor_h - 0.42, wy0 + win_h)
            for i in range(n_bays):
                if fl == 0 and i in skip_g:
                    continue
                cx = (i + 0.5) * pitch
                ww = win_w * (1.12 if (fl == 0 and i in arcade_g) else 1.0)
                y_bot = fy + 0.04 if (fl == 0 and i in arcade_g) else wy0
                y_top = fy + floor_h - 0.55 if (fl == 0 and i in arcade_g) else wy1
                rm = f.room("mw", fl, i, lit=lit)
                f.sheet(cx - ww / 2, cx + ww / 2, y_bot, y_top, 0.06, "glaze", SHOP if (fl == 0 and i in arcade_g) else WINDOW, rm)
                # Crisp sash frame outline visible at medium distance
                f.sheet(cx - ww / 2 - 0.06, cx + ww / 2 + 0.06, y_bot - 0.11, y_bot, 0.08, sill)
                if sash in ("white", "f6ecd8", "cream", "trim"):
                    f.sheet(cx - ww / 2, cx + ww / 2, y_top - 0.08, y_top, 0.08, sash)
    else:
        f.wall(wall_y0, top_y, holes, brick, BRICK)
        arcade_set = set(id(h) for h in arcade_holes)
        for h in holes:
            if id(h) in arcade_set:
                window(
                    f,
                    h,
                    depth=0.38,
                    across=3,
                    up=2,
                    frame=sash,
                    kind=SHOP,
                    sill=None,
                    bars=0.065,
                    border=0.10,
                    lit=0.75,
                )
            else:
                window(
                    f,
                    h,
                    depth=0.24,
                    across=panes_x,
                    up=panes_y,
                    frame=sash,
                    kind=WINDOW,
                    sill=sill,
                    bars=0.045,
                    border=0.075,
                    lit=lit,
                )
            # Raised brick segmental-arch header hood above each window
            if arch_rise > 0.05:
                pts_in = arc(h.a - 0.05, h.b + 0.05, h.spring, h.rise, 6)
                pts_out = arc(h.a - 0.17, h.b + 0.17, h.spring + 0.04, h.rise + 0.16, 6)
                for k in range(6):
                    a0, a1 = pts_in[k], pts_in[k + 1]
                    b0, b1 = pts_out[k], pts_out[k + 1]
                    f.poly(
                        [(a0[0], a0[1], 0.055), (a1[0], a1[1], 0.055), (b1[0], b1[1], 0.055), (b0[0], b0[1], 0.055)],
                        arch_brick,
                        BRICK,
                    )

    # Vertical brick pilasters (e.g. Brandon's famous stepped pilasters every 2 bays, or corner piers)
    if pilaster_every > 0:
        for i in range(0, n_bays + 1, pilaster_every):
            px = i * pitch
            if i == 0:
                px = pilaster_w * 0.5
            elif i == n_bays:
                px = w - pilaster_w * 0.5
            if m.low:
                f.post(px, pilaster_w, wall_y0, top_y, 0.0, pilaster_d * 0.8, brick_alt, BRICK)
            elif pilaster_stepped and floors >= 3:
                # Tapered/stepped brick pilaster (wider & deeper at lower stories, stepping cleanly!)
                mid1 = base_y + 2 * floor_h
                mid2 = base_y + (floors - 1) * floor_h
                f.post(px, pilaster_w * 1.15, plinth_y0, mid1, 0.0, pilaster_d * 1.15, brick_alt, BRICK)
                f.ledge(px - pilaster_w * 0.62, px + pilaster_w * 0.62, mid1, mid1 + 0.14, pilaster_d * 1.22, sill)
                f.post(px, pilaster_w * 0.96, mid1 + 0.14, mid2, 0.0, pilaster_d * 0.86, brick_alt, BRICK)
                f.ledge(px - pilaster_w * 0.52, px + pilaster_w * 0.52, mid2, mid2 + 0.12, pilaster_d * 0.92, sill)
                f.post(px, pilaster_w * 0.80, mid2 + 0.12, top_y, 0.0, pilaster_d * 0.60, brick_alt, BRICK)
            else:
                f.post(px, pilaster_w, plinth_y0, top_y, 0.0, pilaster_d, brick_alt, BRICK)

    # Cast-iron floor-beam tie plates between floors (LOD0)
    if tie_plates and not m.low and w >= 16.0:
        step = max(2, pilaster_every if pilaster_every > 0 else 2)
        for fl in range(1, floors):
            ty = base_y + fl * floor_h - 0.12
            for i in range(step, n_bays, step):
                tx = i * pitch
                f.block(tx - 0.13, tx + 0.13, ty - 0.13, ty + 0.13, 0.0, 0.06, "black", METAL)

    # Downspouts & roof conductor heads (LOD0, signature detail on Brandon & Monaghan)
    if downspouts_every > 0 and not m.low:
        for i in range(downspouts_every, n_bays, downspouts_every):
            dx = i * pitch
            f.block(dx - 0.18, dx + 0.18, top_y - 0.42, top_y + 0.05, 0.02, 0.24, "steel", METAL)
            f.block(dx - 0.06, dx + 0.06, base_y, top_y - 0.42, 0.02, 0.14, "steel", METAL)

    # Roofline cornice & parapet
    if cornice == "wood_brackets":
        # Crisp white-painted overhanging wooden eaves with corbel brackets (Woodside, Monaghan rear tower)
        f.moulding(
            0.0,
            w,
            [
                (0.0, top_y - 0.55),
                (0.14, top_y - 0.48),
                (0.14, top_y - 0.28),
                (0.72, top_y - 0.22),
                (0.76, top_y + 0.12),
                (0.0, top_y + 0.18),
            ],
            cornice_col,
            crease=25.0,
        )
        if not m.low:
            n_br = max(4, round(w / 1.45))
            for k in range(n_br + 1):
                bx = w * k / n_br
                f.block(bx - 0.07, bx + 0.07, top_y - 0.62, top_y - 0.22, 0.0, 0.58, cornice_col)
    elif cornice == "corbel":
        # Classic corbelled brick cornice + parapet + coping (Mills Mill, Monaghan, Brandon)
        f.moulding(
            0.0,
            w,
            [
                (0.0, top_y - 0.58),
                (0.11, top_y - 0.52),
                (0.11, top_y - 0.34),
                (0.22, top_y - 0.28),
                (0.22, top_y - 0.08),
                (0.32, top_y),
                (0.0, top_y),
            ],
            mix(brick, arch_brick, 0.5),
            crease=20.0,
        )
        if not m.low:
            n_d = max(4, round(w / 0.85))
            for k in range(n_d):
                dx = (k + 0.5) * w / n_d
                f.block(dx - 0.12, dx + 0.12, top_y - 0.46, top_y - 0.26, 0.11, 0.24, arch_brick)
        if parapet_h > 0.05:
            f.wall(top_y, top_y + parapet_h, [], mix(brick, brick_alt, 0.4), BRICK)
            f.coping(0.0, w, top_y + parapet_h, coping_col, thick=0.45, over=0.14, h=0.14)
    elif cornice == "overhang_dark":
        # Overhanging industrial gable eave (American Spinning)
        f.moulding(
            0.0,
            w,
            [
                (0.0, top_y - 0.36),
                (0.14, top_y - 0.32),
                (0.62, top_y - 0.16),
                (0.66, top_y + 0.10),
                (0.0, top_y + 0.12),
            ],
            "black",
            METAL,
            crease=25.0,
        )
    else:
        # Clean flat metal-coped parapet (Brandon)
        f.moulding(
            0.0,
            w,
            [(0.0, top_y - 0.32), (0.14, top_y - 0.26), (0.14, top_y), (0.0, top_y)],
            arch_brick,
            crease=20.0,
        )
        if parapet_h > 0.05:
            f.wall(top_y, top_y + parapet_h, [], brick, BRICK)
        f.coping(0.0, w, top_y + parapet_h, coping_col, thick=0.44, over=0.16, h=0.16)


def low_gable_roof(
    m: Model,
    u0: float,
    u1: float,
    v0: float,
    v1: float,
    eave_y: float,
    ridge_h: float,
    roof_col: str = "slate",
    gable_brick: str = "9a4c38",
    eave_trim: str | None = None,
    overhang: float = 0.55,
    monitor: bool = False,
):
    """Low-pitched gable roof running along `u` with brick gable end triangles and optional clerestory monitor."""
    vm = 0.5 * (v0 + v1)
    ry = eave_y + ridge_h
    a0, a1 = u0 - overhang, u1 + overhang
    b0, b1 = v0 - overhang, v1 + overhang
    # Two sloped roof planes
    m.tri(((a0, eave_y, b1), (a1, eave_y, b1), (a1, ry, vm)), roof_col, METAL if roof_col in ("tin", "slate") else PAINT, light=0.96)
    m.tri(((a0, eave_y, b1), (a1, ry, vm), (a0, ry, vm)), roof_col, METAL if roof_col in ("tin", "slate") else PAINT, light=0.96)
    m.tri(((a1, eave_y, b0), (a0, eave_y, b0), (a0, ry, vm)), roof_col, METAL if roof_col in ("tin", "slate") else PAINT, light=0.84)
    m.tri(((a1, eave_y, b0), (a0, ry, vm), (a1, ry, vm)), roof_col, METAL if roof_col in ("tin", "slate") else PAINT, light=0.84)
    # Brick gable triangles closing both ends
    m.tri(((u0, eave_y, v0), (u0, eave_y, v1), (u0, ry, vm)), gable_brick, BRICK, up=None)
    m.tri(((u1, eave_y, v1), (u1, eave_y, v0), (u1, ry, vm)), gable_brick, BRICK, up=None)
    # Eave fascia trim on gable rakes
    if eave_trim and not m.low:
        for ux in (a0, a1):
            f = m.at(ux, vm, 0.0)
            rod(f, (0.0, eave_y, b1 - vm), (0.0, ry, 0.0), 0.14, eave_trim, 4)
            rod(f, (0.0, eave_y, b0 - vm), (0.0, ry, 0.0), 0.14, eave_trim, 4)
    # Optional narrow ridge clerestory monitor
    if monitor:
        mw = (u1 - u0) * 0.72
        mc = 0.5 * (u0 + u1)
        mu0, mu1 = mc - mw * 0.5, mc + mw * 0.5
        mv0, mv1 = vm - 2.4, vm + 2.4
        my0, my1 = ry - 0.35, ry + 1.45
        for side_idx, gf in enumerate(m.box(mu0, mu1, mv0, mv1, key=f"mon_{u0:.0f}", ground=my0)):
            if side_idx in (0, 2):
                gf.wall(my0, my1, [], "black", METAL)
                gf.sheet(0.4, gf.width - 0.4, my0 + 0.32, my1 - 0.20, 0.04, "glaze", OFFICE, 0.35)
            else:
                gf.wall(my0, my1, [], "black", METAL)
        m.flat(mu0 - 0.3, mu1 + 0.3, mv0 - 0.3, mv1 + 0.3, my1, roof_col, light=1.04)


def water_tower(
    m: Model,
    u: float,
    v: float,
    base_y: float,
    *,
    leg_h: float = 25.0,
    tank_h: float = 6.8,
    tank_r: float = 3.55,
    spread_bot: float = 4.6,
    spread_top: float = 2.65,
    tank_col: str = "e6e3da",
    roof_col: str = "7b8b94",
    leg_col: str = "4a545b",
    catwalk_col: str = "3a4248",
    finial_h: float = 1.6,
    label: str = "",
    collider_name: str | None = None,
):
    """Authentic early-20th-century Greenville textile-mill elevated steel water tower.

    Four battered steel lattice legs with horizontal struts & X-bracing, central riser pipe,
    hemispherical bottom bowl, cylindrical riveted tank, wraparound catwalk railing, conical
    roof cap with finial. Matches Woodside, Monaghan, Brandon, and American Spinning!
    """
    f = m.at(u, v, 0.0, base=base_y)
    # Four concrete piers + battered lattice legs
    n_tiers = 3 if not m.low else 2
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]

    def leg_pt(sx: int, sz: int, t: float) -> tuple[float, float, float]:
        sp = spread_bot + (spread_top - spread_bot) * t
        return (sx * sp, base_y + leg_h * t, sz * sp)

    for sx, sz in corners:
        p0 = leg_pt(sx, sz, 0.0)
        p1 = leg_pt(sx, sz, 1.0)
        # Concrete footing pier (deep skirt for steep mill-yard slopes)
        f.block(p0[0] - 0.62, p0[0] + 0.62, base_y - 3.5, base_y + 0.75, p0[2] - 0.62, p0[2] + 0.62, "stone", STONE)
        # Main leg column
        rod(f, (p0[0], base_y + 0.65, p0[2]), p1, 0.22 if not m.low else 0.26, leg_col, 6 if not m.low else 4, METAL)

    # Horizontal struts + X-bracing between legs
    for ti in range(n_tiers):
        t0 = ti / n_tiers
        t1 = (ti + 1) / n_tiers
        for ci in range(4):
            a0 = leg_pt(*corners[ci], t0)
            b0 = leg_pt(*corners[(ci + 1) % 4], t0)
            a1 = leg_pt(*corners[ci], t1)
            b1 = leg_pt(*corners[(ci + 1) % 4], t1)
            # Top horizontal strut of tier
            if ti < n_tiers - 1:
                rod(f, a1, b1, 0.14 if not m.low else 0.17, leg_col, 4, METAL)
            # X-diagonals
            if not m.low or ti >= n_tiers - 2:
                rod(f, a0, b1, 0.09 if not m.low else 0.12, leg_col, 4, METAL)
                rod(f, b0, a1, 0.09 if not m.low else 0.12, leg_col, 4, METAL)

    # Central vertical steel riser pipe
    m.lathe(
        u,
        v,
        [(0.52, base_y - 1.5), (0.52, base_y + leg_h - 1.8), (0.65, base_y + leg_h - 1.5)],
        mix(leg_col, tank_col, 0.35),
        n=12,
        kind=METAL,
    )

    # Hemispherical bottom bowl + cylindrical steel tank + catwalk balcony + conical roof + finial
    bowl_y0 = base_y + leg_h - 2.2
    cyl_y0 = base_y + leg_h + 0.4
    cyl_y1 = cyl_y0 + tank_h
    cone_y = cyl_y1 + tank_r * 0.72

    # Smooth hemispherical bottom + cylinder
    bowl_prof = []
    for k in range(7):
        ang = -math.pi * 0.5 + (math.pi * 0.5) * k / 6.0
        rr = max(0.50, tank_r * math.cos(ang))
        yy = cyl_y0 + (cyl_y0 - bowl_y0) * math.sin(ang)
        bowl_prof.append((rr, yy))
    bowl_prof.append((tank_r, cyl_y1))
    m.lathe(u, v, bowl_prof, tank_col, n=24, kind=METAL)

    # Catwalk ring & handrail at cylinder base
    cw_r = tank_r + 0.72
    m.lathe(
        u,
        v,
        [
            (tank_r, cyl_y0 - 0.12),
            (cw_r, cyl_y0 - 0.12),
            (cw_r, cyl_y0 + 0.12),
            (tank_r, cyl_y0 + 0.12),
        ],
        catwalk_col,
        n=20,
        kind=METAL,
    )
    if not m.low:
        m.lathe(
            u,
            v,
            [(cw_r - 0.05, cyl_y0 + 1.02), (cw_r, cyl_y0 + 1.02), (cw_r, cyl_y0 + 1.10), (cw_r - 0.05, cyl_y0 + 1.10)],
            catwalk_col,
            n=20,
            kind=METAL,
        )
        for k in range(12):
            ang = math.tau * k / 12
            rx, rz = cw_r * math.sin(ang), cw_r * math.cos(ang)
            rod(f, (rx, cyl_y0 + 0.10, rz), (rx, cyl_y0 + 1.06, rz), 0.045, catwalk_col, 4, METAL)

    # Conical roof + overhanging eave + finial
    m.lathe(
        u,
        v,
        [
            (tank_r, cyl_y1 - 0.05),
            (tank_r + 0.42, cyl_y1),
            (tank_r + 0.42, cyl_y1 + 0.18),
            (0.24, cone_y),
            (0.10, cone_y + finial_h * 0.45),
            (0.20, cone_y + finial_h * 0.58),
            (0.04, cone_y + finial_h),
            (0.0, cone_y + finial_h + 0.05),
        ],
        roof_col,
        n=24,
        kind=METAL,
    )

    if label and not m.low:
        # Subtle painted lettering around the front & back of the steel tank
        for turn in (0.0, math.pi):
            lf = m.at(u, v, turn, base=cyl_y0)
            m.words(lf, label, 0.0, cyl_y0 + tank_h * 0.36, 0.04, 1.35, "black", curve=tank_r, deep=0.02)

    if collider_name:
        add_box_collider(
            m,
            collider_name,
            u - spread_bot - 0.6,
            u + spread_bot + 0.6,
            v - spread_bot - 0.6,
            v + spread_bot + 0.6,
            base_y - 2.0,
            cone_y,
        )


def brick_smokestack(
    m: Model,
    u: float,
    v: float,
    base_y: float,
    *,
    total_h: float = 38.0,
    ped_w: float = 4.2,
    ped_h: float = 4.6,
    r_bot: float = 1.95,
    r_top: float = 1.18,
    brick: str = "924634",
    band_col: str = "2f292b",
    crown_col: str = "7b3728",
    collider_name: str | None = None,
):
    """Authentic tapered red-brick textile-mill smokestack with square pedestal, iron bands, and corbelled crown."""
    # Square brick pedestal base extending below terrain
    for gf in m.box(u - ped_w / 2, u + ped_w / 2, v - ped_w / 2, v + ped_w / 2, key=f"stk_{u:.0f}_{v:.0f}", ground=base_y):
        gf.wall(base_y - 3.5, base_y + ped_h, [], brick, BRICK)
        gf.moulding(
            0.0,
            gf.width,
            [(0.0, base_y + ped_h - 0.35), (0.16, base_y + ped_h - 0.25), (0.16, base_y + ped_h), (0.0, base_y + ped_h)],
            "stone",
        )
    m.flat(u - ped_w / 2, u + ped_w / 2, v - ped_w / 2, v + ped_w / 2, base_y + ped_h, "stone")

    # Tapered circular brick shaft + decorative corbelled brick crown
    y0 = base_y + ped_h
    y_crown = base_y + total_h - 2.6
    y_top = base_y + total_h

    m.lathe(
        u,
        v,
        [
            (r_bot, y0 - 0.1),
            (r_top, y_crown),
        ],
        brick,
        n=20,
        kind=BRICK,
    )
    # Flared corbelled crown + dark soot-ring cap
    m.lathe(
        u,
        v,
        [
            (r_top, y_crown),
            (r_top + 0.16, y_crown + 0.45),
            (r_top + 0.16, y_crown + 1.15),
            (r_top + 0.34, y_crown + 1.65),
            (r_top + 0.34, y_top - 0.30),
            (r_top + 0.18, y_top),
            (r_top - 0.22, y_top),
            (r_top - 0.26, y_top - 1.2),
        ],
        crown_col,
        n=20,
        kind=BRICK,
    )
    # Dark interior flue disk
    m.lathe(u, v, [(0.0, y_top - 1.0), (r_top - 0.24, y_top - 1.0)], "black", n=12, kind=PAINT)

    # Iron reinforcement bands around the tapered shaft
    if not m.low:
        n_bands = max(4, int((y_crown - y0) / 5.2))
        for k in range(1, n_bands + 1):
            t = k / (n_bands + 0.5)
            yb = y0 + (y_crown - y0) * t
            rb = r_bot + (r_top - r_bot) * t
            m.lathe(
                u,
                v,
                [(rb - 0.02, yb - 0.12), (rb + 0.07, yb - 0.10), (rb + 0.07, yb + 0.10), (rb - 0.02, yb + 0.12)],
                band_col,
                n=20,
                kind=METAL,
            )

    if collider_name:
        add_box_collider(
            m,
            collider_name,
            u - ped_w * 0.52,
            u + ped_w * 0.52,
            v - ped_w * 0.52,
            v + ped_w * 0.52,
            base_y - 3.0,
            y_top,
        )
