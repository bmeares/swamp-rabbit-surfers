"""Build 5 reference-verified Greenville textile-mill landmark GLBs (LOD0 + LOD1).

Mills authored (original procedural game art using court_square.gdshader):
  1. woodside_mill           — The Lofts at Woodside Mill (1 East Main St)
  2. mills_mill              — The Lofts at Mills Mill (400 Mills Ave)
  3. monaghan_mill           — The Lofts of Greenville / Monaghan Mill (201 Smythe St, 215m from SRT)
  4. brandon_mill            — West Village Lofts at Brandon Mill (25 Draper St)
  5. american_spinning_mill  — American Spinning Co. Mill No. 2 (300 Hammett St)

Outputs to `game/assets/v3/mills/<id>.glb`, `<id>_lod1.glb`, and `mills_manifest.json`.
Preserves exact `landmarks.json` origins/headings and aligns 1:1 with `buildings.bin`
footprints and `heightmap_4m.bin` slopes.

Run:
    python3 assets-src/mills/build_mills.py
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

from shapely.geometry import Polygon, box as sbox

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

from mill_parts import (  # noqa: E402
    BRICK,
    FAN,
    FLUTE,
    FRET,
    LAMP,
    METAL,
    OFFICE,
    PAINT,
    ROOT,
    SHOP,
    STONE,
    WINDOW,
    Heightmap,
    Hole,
    MillFrame,
    Model,
    add_box_collider,
    arc,
    brick_smokestack,
    low_gable_roof,
    mill_elevation,
    mix,
    rod,
    water_tower,
    window,
    write_mill_glb,
)

OUT_DIR = ROOT / "game/assets/v3/mills"


def _load_landmarks() -> dict[str, dict]:
    lms = json.loads((ROOT / "game/data/landmarks.json").read_text())
    return {lm["id"]: lm for lm in lms}


# ===========================================================================
# 1. WOODSIDE MILL ("The Lofts at Woodside Mill", 1 East Main St)
# ===========================================================================
# Public references:
#   - Crossgate Partners completed adaptive reuse photos
#     (https://www.crossgatepartners.com/woodside-mill-completed)
#   - SCDAH National Register of Historic Places (S10817723036)
#   - Greenville County aerial + buildings.bin poly 515 (235.5m x 42.24m)
# Distinctive features:
#   - Massive 4-story + sloped ground/basement warm terracotta brick rectangle
#   - Bright WHITE multi-pane segmental-arch windows (restored adaptive reuse)
#   - Crisp WHITE bracketed wood eaves cornice under shallow low-pitched gable roof
#   - Flat-topped projecting square brick stair/elevator towers (no invented clock/spire)
#   - 1-story adaptive-reuse entrance pavilion on East Main St with corrugated silver
#     wraparound flat metal canopy, perforated brick screen, corner glass leasing office,
#     and 3D white letters "THE LOFTS AT WOODSIDE MILL" + ground-floor glass arcade bays
#   - Surviving tall silver/white steel hemispherical-bottom water tower ("W") + 150-ft
#     tapered brick smokestack in rear yard

def build_woodside(frame: MillFrame, low: bool) -> Model:
    m = Model("woodside_mill", low=low)
    u0, u1 = -117.74, 117.74
    v0, v1 = -21.12, 21.12
    g_min, g_max = frame.rel_ground_box(u0, u1, v0, v1)
    # Main floor 1 sits cleanly just above the highest uphill corner (+0.79m)
    base_y = g_max + 0.15
    floor_h = 4.35
    floors = 4
    eave_y = base_y + floors * floor_h
    skirt_y0 = g_min - 2.0

    brick = "a65038"
    brick_alt = "92432e"
    arch_brick = "843825"
    sash = "f6ecd8"  # signature bright white restored Woodside sashes!

    # Main 4-story rectangular mill body (front, right, back, left)
    front_f, right_f, back_f, left_f = m.box(u0, u1, v0, v1, key="ws_main", ground=skirt_y0)

    # Front (SW, East Main St): 40 window bays; right of pavilion has modern glass arcade bays
    # Pavilion sits around u in [+14, +44] -> x on front_f = u - u0 in [131.7, 161.7] -> bays 22..27
    # Arcade glass storefront bays right of pavilion: bays 28..35 (visible in Crossgate photo!)
    mill_elevation(
        m,
        front_f,
        base_y=base_y,
        floor_h=floor_h,
        floors=floors,
        n_bays=40,
        brick=brick,
        brick_alt=brick_alt,
        sash=sash,
        sill="stone",
        arch_brick=arch_brick,
        arch_rise=0.36,
        win_w_frac=0.60,
        win_h_frac=0.68,
        panes_x=4,
        panes_y=4,
        pilaster_every=0,
        plinth_y0=skirt_y0,
        basement_y0=g_min,
        basement_col=mix(brick, "umber", 0.18),
        basement_windows=True,
        cornice="wood_brackets",
        cornice_col="white",
        parapet_h=0.0,
        skip_ground_bays={22, 23, 24, 25, 26, 27},
        arcade_ground_bays={28, 29, 30, 31, 32, 33, 34},
        tie_plates=True,
        lit=0.42,
    )
    mill_elevation(
        m,
        back_f,
        base_y=base_y,
        floor_h=floor_h,
        floors=floors,
        n_bays=40,
        brick=brick,
        brick_alt=brick_alt,
        sash=sash,
        sill="stone",
        arch_brick=arch_brick,
        arch_rise=0.36,
        win_w_frac=0.60,
        win_h_frac=0.68,
        panes_x=4,
        panes_y=4,
        plinth_y0=skirt_y0,
        basement_y0=g_min,
        basement_col=mix(brick, "umber", 0.22),
        basement_windows=True,
        cornice="wood_brackets",
        cornice_col="white",
        parapet_h=0.0,
        lit=0.34,
    )
    for ef in (right_f, left_f):
        mill_elevation(
            m,
            ef,
            base_y=base_y,
            floor_h=floor_h,
            floors=floors,
            n_bays=7,
            brick=brick,
            brick_alt=brick_alt,
            sash=sash,
            sill="stone",
            arch_brick=arch_brick,
            arch_rise=0.36,
            win_w_frac=0.58,
            win_h_frac=0.68,
            panes_x=4,
            panes_y=4,
            plinth_y0=skirt_y0,
            basement_y0=g_min,
            basement_col=mix(brick, "umber", 0.20),
            basement_windows=True,
            cornice="wood_brackets",
            cornice_col="white",
            parapet_h=0.0,
            lit=0.35,
        )

    # Low-pitched gable roof with white rake fascia
    low_gable_roof(
        m,
        u0,
        u1,
        v0,
        v1,
        eave_y=eave_y + 0.14,
        ridge_h=2.5,
        roof_col="roof_warm",
        gable_brick=brick,
        eave_trim="white",
        overhang=0.65,
        monitor=False,
    )

    # Modern slender white steel canopies over the right-side ground-floor glass arcade (Crossgate photo!)
    if not low:
        af = m.at(0.0, v1, 0.0, base=base_y)
        pitch = (u1 - u0) / 40.0
        au0 = u0 + 28 * pitch - 0.5
        au1 = u0 + 35 * pitch + 0.5
        cy = base_y + floor_h - 0.48
        af.block(au0, au1, cy, cy + 0.22, 0.0, 2.35, "white", METAL)
        for k in range(8):
            px = au0 + (au1 - au0) * k / 7.0
            af.block(px - 0.06, px + 0.06, base_y - 0.5, cy, 2.10, 2.22, "white", METAL)

    # Projecting flat-topped square red-brick stair/elevator towers (authentic Woodside silhouette!)
    stair_specs = [
        (-45.0, v1, 1, "ws_tw_fw"),   # front west stair tower (prominent in Crossgate photo!)
        (10.0, v1, 1, "ws_tw_fc"),    # front center stair tower just left of leasing pavilion!
        (-28.0, v0, -1, "ws_tw_bw"),  # rear west utility/stair tower
        (46.0, v0, -1, "ws_tw_be"),   # rear east utility/stair tower
    ]
    for tu, tv, sign_v, tkey in stair_specs:
        tw, td = 5.6, 3.6
        ta0, ta1 = tu - tw / 2, tu + tw / 2
        tb0, tb1 = (tv - 0.2, tv + td) if sign_v > 0 else (tv - td, tv + 0.2)
        t_top = eave_y + 4.8
        tg_min, _ = frame.rel_ground_box(ta0, ta1, tb0, tb1, steps=2)
        for si, tf in enumerate(m.box(ta0, ta1, tb0, tb1, key=tkey, ground=tg_min - 2.0)):
            tf.wall(tg_min - 2.0, t_top, [], brick_alt, BRICK)
            # Small recessed brick panels + top square louver/window (matches Crossgate photo!)
            if not low and si != (2 if sign_v > 0 else 0):
                cx = tf.width * 0.5
                for fl in range(floors + 1):
                    py = base_y + fl * floor_h + 1.4
                    if py + 1.3 < t_top - 0.7:
                        tf.block(cx - 0.52, cx + 0.52, py, py + 1.15, -0.04, 0.08, arch_brick, BRICK)
                        if fl == floors:
                            tf.sheet(cx - 0.42, cx + 0.42, py + 0.10, py + 1.05, 0.09, "black", WINDOW, 0.2)
            # Clean brick parapet coping (flat-topped, NO spire!)
            tf.moulding(
                0.0,
                tf.width,
                [(0.0, t_top - 0.42), (0.14, t_top - 0.36), (0.14, t_top), (0.0, t_top)],
                arch_brick,
                crease=20.0,
            )
            tf.coping(0.0, tf.width, t_top, "stone", thick=0.42, over=0.14, h=0.14)
        m.flat(ta0, ta1, tb0, tb1, t_top - 0.12, "roof")
        add_box_collider(m, f"{tkey}_col", ta0, ta1, tb0, tb1, tg_min - 1.5, t_top)

    # 1-Story Adaptive Reuse Entrance Pavilion ("THE LOFTS AT WOODSIDE MILL" — Crossgate photo!)
    pu0, pu1 = 13.5, 44.5
    pv0, pv1 = v1 - 0.3, v1 + 5.6
    pg_min, pg_max = frame.rel_ground_box(pu0, pu1, pv0, pv1, steps=3)
    py0 = pg_min - 1.8
    py_floor = max(base_y - 0.15, pg_max - 0.1)
    py_top = py_floor + 4.95
    pf_front, pf_right, _, pf_left = m.box(pu0, pu1, pv0, pv1, key="ws_pav", ground=py0)

    # Front of entrance pavilion: brick left wall, recessed covered porch, glazed corner leasing office
    pw = pf_front.width  # 31.0m
    porch_holes = [
        Hole(1.6, 4.4, py_floor + 1.0, py_floor + 3.0, deep=False),
        Hole(7.5, 19.2, py_floor + 0.02, py_floor + 3.45, deep=True),   # covered entrance loggia
        Hole(19.8, 29.4, py_floor + 0.55, py_floor + 3.45, deep=True),  # wraparound glass leasing office
    ]
    pf_front.wall(py0, py_top, [] if low else porch_holes, brick, BRICK)
    if low:
        pf_front.sheet(7.5, 29.4, py_floor + 0.2, py_floor + 3.4, 0.06, "dusk", SHOP, 0.55)
    else:
        window(pf_front, porch_holes[0], depth=0.22, across=3, up=2, frame="white", kind=WINDOW, sill="stone", lit=0.6)
        window(pf_front, porch_holes[1], depth=1.6, across=5, up=2, frame="white", kind=SHOP, bars=0.08, border=0.10, lit=0.85)
        window(pf_front, porch_holes[2], depth=0.35, across=4, up=2, frame="white", kind=SHOP, bars=0.06, border=0.09, lit=0.85)
        # Decorative perforated brick screen wall beside covered entry (Crossgate photo!)
        for row_i in range(6):
            for col_i in range(4):
                sx = 5.15 + col_i * 0.44
                sy = py_floor + 0.75 + row_i * 0.44
                pf_front.block(sx - 0.11, sx + 0.11, sy - 0.13, sy + 0.13, -0.02, 0.08, "black")
        # Decorative corbel brick band near top of pavilion
        pf_front.moulding(0.0, pw, [(0.0, py_top - 0.45), (0.10, py_top - 0.35), (0.10, py_top), (0.0, py_top)], arch_brick)
    pf_front.coping(0.0, pw, py_top, "steel", thick=0.36, over=0.10, h=0.12)

    # Corrugated silver-grey wraparound flat metal canopy + slender white posts + 3D dimensional letters!
    can_y = py_floor + 3.52
    pf_front.block(6.2, pw + 1.15, can_y, can_y + 0.46, 0.0, 2.25, "tin", FLUTE if not low else METAL)
    if not low:
        for cx in (8.0, 14.0, 19.6, 25.0, pw + 0.9):
            pf_front.block(cx - 0.07, cx + 0.07, py_floor - 0.6, can_y, 1.95, 2.10, "white", METAL)
        # Warm under-canopy entrance lights
        for lx in (11.0, 16.8, 22.5):
            pf_front.block(lx - 0.22, lx + 0.22, can_y - 0.06, can_y, 1.0, 1.35, "lamp", LAMP)
    # Iconic 3D raised white sign mounted on top of the canopy: "THE LOFTS AT WOODSIDE MILL"
    m.words(pf_front, "THE LOFTS AT", 12.6, can_y + 0.48, 1.95, 0.46, "white", deep=0.08)
    m.words(pf_front, "WOODSIDE MILL", 21.8, can_y + 0.46, 1.95, 0.96, "white", deep=0.14)

    # Right & left ends of pavilion
    for side_idx, sf in enumerate((pf_right, pf_left)):
        rh = [Hole(0.8, sf.width - 1.2, py_floor + 0.55, py_floor + 3.45, deep=True)] if (side_idx == 0 and not low) else []
        sf.wall(py0, py_top, rh, brick, BRICK)
        if rh:
            window(sf, rh[0], depth=0.30, across=3, up=2, frame="white", kind=SHOP, bars=0.06, border=0.09, lit=0.8)
        sf.coping(0.0, sf.width, py_top, "steel", thick=0.36, over=0.10, h=0.12)
    m.flat(pu0, pu1, pv0, pv1, py_top - 0.08, "roof")
    add_box_collider(m, "ws_pav_col", pu0, pu1, pv0, pv1, py0, py_top)

    # Main mill solid collision hull (cleanly matches exact 235.5m x 42.24m footprint)
    add_box_collider(m, "ws_main_col", u0, u1, v0, v1, skirt_y0, eave_y + 2.5)

    # Surviving tall silver/white steel WATER TOWER in rear yard (peeks over roof in Crossgate photo!)
    wt_u, wt_v = 52.0, -32.0
    wt_y = frame.rel_ground_pt(wt_u, wt_v)
    water_tower(
        m,
        wt_u,
        wt_v,
        wt_y,
        leg_h=30.0,
        tank_h=7.2,
        tank_r=3.65,
        spread_bot=4.8,
        spread_top=2.75,
        tank_col="dde2e4",
        roof_col="8f9da4",
        leg_col="667278",
        catwalk_col="4e585e",
        label="W",
        collider_name="ws_water_tower_col",
    )

    # Surviving 150-ft tapered brick SMOKESTACK in rear yard (44m tall West Greenville skyline marker!)
    st_u, st_v = -55.0, -34.0
    st_y = frame.rel_ground_pt(st_u, st_v)
    brick_smokestack(
        m,
        st_u,
        st_v,
        st_y,
        total_h=43.5,
        ped_w=4.6,
        ped_h=5.2,
        r_bot=2.10,
        r_top=1.22,
        brick="944533",
        crown_col="783526",
        collider_name="ws_stack_col",
    )

    return m


# ===========================================================================
# 2. MILLS MILL ("The Lofts at Mills Mill", 400 Mills Ave)
# ===========================================================================
# Public references:
#   - SCDAH National Register of Historic Places (S10817723027: Facade, Tower,
#     Left Oblique, Left Elevation, Rear Elevation, Smokestack)
#   - buildings.bin poly 9051 (L-shaped main mill) + 9050 (tower) + 9236 (chimney)
# Distinctive features:
#   - Exact L-shaped 3-story over raised brick basement (4 window tiers)
#   - Warm orange-red brick, tall segmental-arch windows with dark charcoal-green sashes
#   - ICONIC 5-STORY ROMANESQUE REVIVAL SQUARE BELL TOWER projecting from Mills Ave center:
#       * Granite steps + deep arched front entry + curved dark bronze metal canopy
#       * Recessed brick panels with paired segmental-arch windows (Floors 2-3)
#       * Tall paired FULL ROUND-ARCH Romanesque windows (Floor 4)
#       * Corbelled machicolation brick belt course below Floor 5
#       * TRIPLE ROUND-ARCH OPEN BELFRY ARCADE on all 4 faces (Floor 5)
#       * Deep corbelled dentil brick cornice & flat dark metal coping (no spire!)
#   - Surviving brick smokestack at its EXACT surveyed OSM chimney coordinate (idx=9236)

def build_mills_mill(frame: MillFrame, low: bool) -> Model:
    m = Model("mills_mill", low=low)
    # Exact L-shape from buildings.bin poly 9051:
    # Main bar: u in [-38.76, +54.24] (93.0m), v in [-8.64, +24.04] (32.68m)
    # South return wing: u in [-38.76, -20.32] (18.44m), v in [-39.43, -8.64] (30.79m)
    u0, u1 = -38.76, 54.24
    v_back, v_front = -8.64, 24.04
    w_u1, w_v0 = -20.32, -39.43

    g_min, g_max = frame.rel_ground_box(u0, u1, w_v0, v_front)
    # Main floor 1 sits just above the Mills Ave grade (+3.65m rel to lm_y=-0.28m);
    # exposed raised basement shows cleanly around the sloped perimeter!
    base_y = g_max + 0.25
    floor_h = 4.45
    floors = 3
    eave_y = base_y + floors * floor_h
    parapet_h = 0.65
    skirt_y0 = g_min - 2.2

    brick = "a6533b"
    brick_alt = "924530"
    arch_brick = "823a27"
    sash = "2d3d38"  # dark charcoal-green sashes (SCDAH photo)

    # L-shaped exterior perimeter walls (8 edges matching poly 9051 exactly)
    # Order CCW from above so Front normals face outward!
    # In kit coords: front(x0, d0, x1, d1) faces left-hand side of vector (x0,d0)->(x1,d1)?
    # Check kit.box: front = (x0,d1)->(x1,d1) faces +d; right = (x1,d1)->(x1,d0) faces +x;
    # back = (x1,d0)->(x0,d0) faces -d; left = (x0,d0)->(x0,d1) faces -x!
    # So going CLOCKWISE in (u, v) has outward normal on the LEFT of travel!
    # Let's trace Mills Mill L-perimeter clockwise in (u, v):
    # 1. Front (Mills Ave, +v): (u0, v_front) -> (u1, v_front)  [len 93.0m]
    # 2. North end (+u):        (u1, v_front) -> (u1, v_back)   [len 32.68m]
    # 3. Inner courtyard (-v):  (u1, v_back)  -> (w_u1, v_back) [len 74.56m]
    # 4. Wing inner (+u):       (w_u1, v_back)-> (w_u1, w_v0)   [len 30.79m]
    # 5. Wing south end (-v):   (w_u1, w_v0)  -> (u0, w_v0)     [len 18.44m]
    # 6. Long west rear (-u):   (u0, w_v0)    -> (u0, v_front)  [len 63.47m]
    wall_defs = [
        ("mm_front", (u0, v_front, u1, v_front), 21, {9, 10}),  # bays 9..10 sit behind the 5-story tower
        ("mm_north", (u1, v_front, u1, v_back), 7, set()),
        ("mm_court", (u1, v_back, w_u1, v_back), 16, set()),
        ("mm_wing_e", (w_u1, v_back, w_u1, w_v0), 6, set()),
        ("mm_wing_s", (w_u1, w_v0, u0, w_v0), 4, set()),
        ("mm_west", (u0, w_v0, u0, v_front), 14, set()),
    ]
    for wkey, (xa, da, xb, db), nbays, skip_bays in wall_defs:
        wf = m.front(xa, da, xb, db, key=wkey, mitre=(1.0, 1.0), ground=skirt_y0)
        mill_elevation(
            m,
            wf,
            base_y=base_y,
            floor_h=floor_h,
            floors=floors,
            n_bays=nbays,
            brick=brick,
            brick_alt=brick_alt,
            sash=sash,
            sill="stone",
            arch_brick=arch_brick,
            arch_rise=0.34,
            win_w_frac=0.56,
            win_h_frac=0.70,
            panes_x=3,
            panes_y=5,
            plinth_y0=skirt_y0,
            basement_y0=base_y - 3.6,
            basement_col=mix(brick, "umber", 0.14),
            basement_windows=True,
            cornice="corbel",
            parapet_h=parapet_h,
            coping_col="black",
            skip_ground_bays=skip_bays,
            tie_plates=True,
            lit=0.44,
        )

    # Flat L-shaped roof + subtle adaptive-reuse rooftop deck & units
    roof_y = eave_y + 0.12
    m.deck(u0 + 0.3, u1 - 0.3, v_back + 0.3, v_front - 0.3, roof_y, "roof_warm", cell=6.0)
    m.deck(u0 + 0.3, w_u1 - 0.3, w_v0 + 0.3, v_back + 0.3, roof_y, "roof_warm", cell=6.0)
    if not low:
        # Rooftop resident deck pavilion & low HVAC units (Lofts at Mills Mill feature)
        m.unit(-12.0, 8.0, 7.0, 5.0, roof_y, 2.2, "stair")
        m.unit(26.0, 8.0, 4.2, 3.0, roof_y, 1.4, "air")

    # -----------------------------------------------------------------------
    # ICONIC 5-STORY ROMANESQUE REVIVAL SQUARE BELL TOWER (exact idx=9050!)
    # -----------------------------------------------------------------------
    # Matches v02 (u=1.19) .. v03 (u=8.48), projecting 6.8m out onto Mills Ave
    tu0, tu1 = 1.15, 8.50
    tv0, tv1 = v_front - 0.4, v_front + 6.85
    tw_w = tu1 - tu0  # 7.35m
    tg_y = frame.rel_ground_pt(0.5 * (tu0 + tu1), tv1)
    # 5 stories: base_y + 3*4.45 (main roof = +13.35) + Story 4 (4.9m) + Story 5 belfry (5.1m)
    y_f4_bot = eave_y + 0.15
    y_f4_top = y_f4_bot + 4.95
    y_belt = y_f4_top + 0.85
    y_f5_top = y_belt + 4.45
    y_cornice_top = y_f5_top + 1.45

    t_faces = m.box(tu0, tu1, tv0, tv1, key="mm_romanesque_tower", ground=skirt_y0)
    for fi, tf in enumerate(t_faces):
        fw = tf.width
        cx = fw * 0.5
        is_front = (fi == 0)
        is_back = (fi == 2)

        # Lower shaft (Floors 1-3) + Floor 4 (tall Romanesque round arches)
        holes = []
        round_holes = []
        if is_front:
            # Deep round-arched front entrance doorway at Floor 1!
            ent = Hole(cx - 1.35, cx + 1.35, base_y + 0.05, base_y + 3.85, rise=1.35, deep=True)
            holes.append(ent)
            round_holes.append((ent, True))
        # Paired segmental-arch windows on Floors 2 & 3 (front & side faces)
        if not is_back:
            for fl in (1, 2):
                fy = base_y + fl * floor_h
                for sx in (-1, 1):
                    wx = cx + sx * (fw * 0.21)
                    holes.append(Hole(wx - 0.72, wx + 0.72, fy + 0.75, fy + 3.65, rise=0.28))

        # Floor 4 (above main roof on ALL 4 faces!): Paired TALL full round-arch Romanesque windows!
        for sx in (-1, 1):
            wx = cx + sx * (fw * 0.21)
            rh = Hole(wx - 0.72, wx + 0.72, y_f4_bot + 0.45, y_f4_top - 0.45, rise=0.72)
            holes.append(rh)
            round_holes.append((rh, False))

        # Floor 5 (belfry): TRIPLE ROUND-ARCH ROMANESQUE ARCADE on ALL 4 FACES!
        belfry_holes = []
        for idx_a in (-1, 0, 1):
            ax = cx + idx_a * (fw * 0.265)
            bh = Hole(ax - 0.62, ax + 0.62, y_belt + 0.55, y_f5_top - 0.55, rise=0.62)
            belfry_holes.append(bh)

        if low:
            tf.wall(skirt_y0, y_cornice_top, [], brick, BRICK)
            # Crisp dark arched openings visible from 150-1500m skyline!
            for h in holes + belfry_holes:
                tf.sheet(h.a, h.b, h.y, h.h, 0.08, "black", WINDOW, 0.35)
        else:
            tf.wall(skirt_y0, y_f4_top, holes, brick, BRICK)
            # Recessed vertical brick pilaster frame (corner piers projecting cleanly!)
            for px in (0.48, fw - 0.48):
                tf.post(px, 0.96, skirt_y0, y_f4_top, 0.0, 0.26, brick_alt, BRICK)
            # Horizontal brick belt ledges between tower tiers
            for ly in (base_y + floor_h, base_y + 2 * floor_h, y_f4_bot):
                tf.ledge(0.0, fw, ly - 0.12, ly + 0.08, 0.22, arch_brick)
            # Fill windows & arched doorway
            ent_ids = {id(h) for h, is_e in round_holes if is_e}
            rnd_ids = {id(h) for h, is_e in round_holes if not is_e}
            for h in holes:
                if id(h) in ent_ids:
                    tf.reveal(h, 0.65, "recess", sill=False)
                    tf.door(h.x, 1.9, h.y, 2.75, -0.58, "bronze", key="mm_entry_door", leaves=2)
                    tf.sheet(h.a + 0.15, h.b - 0.15, h.y + 2.75, h.h - 0.05, -0.54, "dusk", FAN, 0.8)
                elif id(h) in rnd_ids:
                    window(tf, h, depth=0.30, across=2, up=4, frame=sash, kind=WINDOW, sill="stone", bars=0.05, border=0.08, lit=0.55)
                else:
                    window(tf, h, depth=0.26, across=2, up=3, frame=sash, kind=WINDOW, sill="stone", bars=0.045, border=0.075, lit=0.45)

            # Flared corbelled machicolated brick belt course below Floor 5 (SCDAH tower photo!)
            tf.moulding(
                0.0,
                fw,
                [
                    (0.0, y_f4_top),
                    (0.14, y_f4_top + 0.22),
                    (0.14, y_f4_top + 0.48),
                    (0.32, y_f4_top + 0.65),
                    (0.32, y_belt),
                    (0.18, y_belt),
                ],
                arch_brick,
                crease=20.0,
            )
            n_corb = 9
            for k in range(n_corb):
                kx = (k + 0.5) * fw / n_corb
                tf.block(kx - 0.16, kx + 0.16, y_f4_top + 0.08, y_f4_top + 0.55, 0.08, 0.34, brick_alt, BRICK)

            # Floor 5 belfry wall + TRIPLE ROUND-ARCH ARCADE
            tf.wall(y_belt, y_f5_top, belfry_holes, brick, BRICK)
            for bh in belfry_holes:
                window(tf, bh, depth=0.36, across=2, up=3, frame=sash, kind=WINDOW, sill="stone", bars=0.05, border=0.08, lit=0.65)
                # Raised brick round-arch voussoir ring
                p_in = arc(bh.a - 0.04, bh.b + 0.04, bh.spring, bh.rise, 8)
                p_out = arc(bh.a - 0.20, bh.b + 0.20, bh.spring + 0.02, bh.rise + 0.18, 8)
                for k in range(8):
                    tf.poly(
                        [(p_in[k][0], p_in[k][1], 0.07), (p_in[k + 1][0], p_in[k + 1][1], 0.07),
                         (p_out[k + 1][0], p_out[k + 1][1], 0.07), (p_out[k][0], p_out[k][1], 0.07)],
                        arch_brick,
                        BRICK,
                    )

            # Rich corbelled dentil brick top cornice + flat dark metal coping!
            tf.moulding(
                0.0,
                fw,
                [
                    (0.0, y_f5_top),
                    (0.18, y_f5_top + 0.22),
                    (0.18, y_f5_top + 0.55),
                    (0.36, y_f5_top + 0.72),
                    (0.36, y_f5_top + 1.08),
                    (0.50, y_f5_top + 1.24),
                    (0.50, y_cornice_top),
                    (0.0, y_cornice_top),
                ],
                arch_brick,
                crease=20.0,
            )
            for k in range(14):
                kx = (k + 0.5) * fw / 14.0
                tf.block(kx - 0.11, kx + 0.11, y_f5_top + 0.30, y_f5_top + 0.92, 0.16, 0.40, brick, BRICK)
            tf.coping(0.0, fw, y_cornice_top, "black", thick=0.55, over=0.14, h=0.15)

        # Curved dark-bronze arched entrance canopy + granite front steps (front face!)
        if is_front:
            can_pts = arc(cx - 2.35, cx + 2.35, base_y + 3.65, 0.72, 6 if low else 12)
            for k in range(len(can_pts) - 1):
                a0, a1 = can_pts[k], can_pts[k + 1]
                # Curved canopy roof slab projecting 1.85m out
                tf.poly([(a0[0], a0[1], 0.0), (a1[0], a1[1], 0.0), (a1[0], a1[1], 1.85), (a0[0], a0[1], 1.85)], "bronze", METAL)
                tf.poly([(a0[0], a0[1] - 0.14, 1.85), (a1[0], a1[1] - 0.14, 1.85), (a1[0], a1[1], 1.85), (a0[0], a0[1], 1.85)], "black", METAL)
            if not low:
                # Diagonal steel tie-rods suspending canopy
                rod(tf, (cx - 2.1, base_y + 5.1, 0.0), (cx - 2.1, base_y + 3.72, 1.65), 0.04, "black", 4, METAL)
                rod(tf, (cx + 2.1, base_y + 5.1, 0.0), (cx + 2.1, base_y + 3.72, 1.65), 0.04, "black", 4, METAL)
                # Warm entrance sconce globe under canopy
                tf.block(cx - 0.22, cx + 0.22, base_y + 3.92, base_y + 4.18, 0.75, 1.15, "lamp", LAMP)

    # Flat tower roof cap
    m.flat(tu0 - 0.35, tu1 + 0.35, tv0 - 0.35, tv1 + 0.35, y_cornice_top - 0.06, "slate")

    # Granite front entry steps & brick cheek walls leading up to the tower doorway
    step_drop = max(0.6, base_y - tg_y)
    if step_drop > 0.2:
        t_cx = 0.5 * (tu0 + tu1)
        m.steps(t_cx - 1.85, t_cx + 1.85, tv1, base_y, 2.4, max(3, int(round(step_drop / 0.18))), "stone", "trim")
        m.cheek(t_cx - 2.08, 0.46, tv1, base_y, 2.4, brick, "stone")
        m.cheek(t_cx + 2.08, 0.46, tv1, base_y, 2.4, brick, "stone")

    # Brick perimeter fence piers along Mills Avenue (signature street-edge rhythm from SCDAH photos!)
    for pu in range(-36, 54, 9):
        if tu0 - 2.5 <= pu <= tu1 + 2.5:
            continue
        pv = v_front + 5.0
        py = frame.rel_ground_pt(float(pu), pv)
        pf = m.at(float(pu), pv, 0.0, base=py)
        pf.block(-0.34, 0.34, py - 1.0, py + 1.75, -0.34, 0.34, brick, BRICK)
        if not low:
            pf.block(-0.42, 0.42, py + 1.75, py + 1.92, -0.42, 0.42, "stone", STONE)

    # Exact L-shape + Tower collision hulls (entry stairs kept completely walkable!)
    add_box_collider(m, "mm_main_col", u0, u1, v_back, v_front, skirt_y0, eave_y + 1.0)
    add_box_collider(m, "mm_wing_col", u0, w_u1, w_v0, v_back, skirt_y0, eave_y + 1.0)
    add_box_collider(m, "mm_tower_col", tu0, tu1, tv0, tv1, skirt_y0, y_cornice_top)

    # Surviving brick SMOKESTACK at its EXACT surveyed OSM chimney coordinate (buildings.bin idx=9236)!
    st_u, st_v = frame.world_to_uv(-877.49, 1969.50)
    st_y = frame.rel_ground_pt(st_u, st_v)
    brick_smokestack(
        m,
        st_u,
        st_v,
        st_y,
        total_h=38.0,
        ped_w=3.8,
        ped_h=4.4,
        r_bot=1.75,
        r_top=1.08,
        brick="944834",
        crown_col="783526",
        collider_name="mm_stack_col",
    )

    return m


# ===========================================================================
# 3. MONAGHAN MILL ("The Lofts of Greenville", 201 Smythe St — 215m from SRT!)
# ===========================================================================
# Public references:
#   - Wikimedia Commons File:Monaghan Mill in Greenville, SC (front facade).JPG
#   - SCDAH National Register of Historic Places (S10817723059: Facade, Rear
#     Elevation, Rear Tower, Smokestack and Watertower)
#   - buildings.bin poly 529 (164.4m x 85.9m main) + poly 528 (west wing)
# Distinctive features:
#   - 4-story + raised basement rich red brick main block facing North onto Smythe St
#   - Dense unbroken rows of tall segmental-arch windows with DARK CHARCOAL/BLACK sashes
#   - SIGNATURE 4-STORY PROJECTING FLAT-ROOFED PILASTERED BRICK CENTER BLOCK on Smythe St
#     with bold vertical brick pilasters, narrow vertical rectangular windows, stepped
#     parapet rising above main eaves, and 1-story brick entrance vestibule!
#   - Secondary 4-story projecting brick block to the east on Smythe St
#   - Rear (South) 4-story stair/bathroom tower with paired arched windows and deep WHITE
#     bracketed overhanging eaves (from SCDAH rear tower photo!)
#   - Rear 2-story boiler/picker wing + West 3-story wing (poly 528)
#   - Surviving tall cream/white hemispherical-bottom steel WATER TOWER with rust-red
#     conical cap off the east end (visible from Swamp Rabbit Trail!) + brick smokestack!

def build_monaghan(frame: MillFrame, low: bool) -> Model:
    m = Model("monaghan_mill", low=low)
    # Exact main block from buildings.bin poly 529:
    # Main 4-story E-W bar: u in [-110.95, +53.45] (164.4m), v in [-13.4, +28.4] (41.8m)
    # Note: +v = North (facing Smythe St), +u = West, -u = East (toward SRT!)
    u0, u1 = -110.95, 53.45
    v0, v1 = -13.40, 28.40

    g_min, g_max = frame.rel_ground_box(u0, 96.0, -48.9, 37.1)
    base_y = g_max - 0.15  # ~+3.85m above south lm_y so north Smythe St grade sits right at Floor 1!
    floor_h = 4.25
    floors = 4
    eave_y = base_y + floors * floor_h
    skirt_y0 = g_min - 2.2

    brick = "944333"
    brick_alt = "81382a"
    arch_brick = "743124"
    sash = "272a2e"  # crisp dark charcoal-black sashes (Wikimedia current photo!)

    # Main 4-story E-W block
    front_f, right_f, back_f, left_f = m.box(u0, u1, v0, v1, key="mn_main", ground=skirt_y0)
    # North front (Smythe St): 34 bays; bays covered by the two projecting blocks (u in [-57.6,-38.9] & [20.6,40.5])
    # x along front_f = u - u0 -> [-57.6,-38.9] = [53.35, 72.05] (bays 11..14), [20.6,40.5] = [131.55, 151.45] (bays 27..31)
    mill_elevation(
        m,
        front_f,
        base_y=base_y,
        floor_h=floor_h,
        floors=floors,
        n_bays=34,
        brick=brick,
        brick_alt=brick_alt,
        sash=sash,
        sill="stone",
        arch_brick=arch_brick,
        arch_rise=0.34,
        win_w_frac=0.60,
        win_h_frac=0.72,
        panes_x=3,
        panes_y=5,
        plinth_y0=skirt_y0,
        basement_y0=base_y - 3.2,
        basement_col=mix(brick, "umber", 0.25),
        basement_windows=False,
        cornice="flat",
        parapet_h=0.45,
        coping_col="black",
        skip_ground_bays={11, 12, 13, 14, 27, 28, 29, 30, 31},
        tie_plates=True,
        lit=0.42,
    )
    mill_elevation(
        m,
        back_f,
        base_y=base_y,
        floor_h=floor_h,
        floors=floors,
        n_bays=34,
        brick=brick,
        brick_alt=brick_alt,
        sash=sash,
        sill="stone",
        arch_brick=arch_brick,
        arch_rise=0.34,
        win_w_frac=0.60,
        win_h_frac=0.72,
        panes_x=3,
        panes_y=5,
        plinth_y0=skirt_y0,
        basement_y0=base_y - 3.2,
        basement_col=mix(brick, "umber", 0.25),
        basement_windows=True,
        cornice="flat",
        parapet_h=0.45,
        coping_col="black",
        lit=0.36,
    )
    for ef in (right_f, left_f):
        mill_elevation(
            m,
            ef,
            base_y=base_y,
            floor_h=floor_h,
            floors=floors,
            n_bays=8,
            brick=brick,
            brick_alt=brick_alt,
            sash=sash,
            sill="stone",
            arch_brick=arch_brick,
            arch_rise=0.34,
            win_w_frac=0.58,
            win_h_frac=0.72,
            panes_x=3,
            panes_y=5,
            plinth_y0=skirt_y0,
            basement_y0=base_y - 3.2,
            basement_col=mix(brick, "umber", 0.25),
            cornice="flat",
            parapet_h=0.45,
            coping_col="black",
            lit=0.38,
        )
    m.deck(u0 + 0.3, u1 - 0.3, v0 + 0.3, v1 - 0.3, eave_y + 0.08, "roof_warm", cell=7.0)
    add_box_collider(m, "mn_main_col", u0, u1, v0, v1, skirt_y0, eave_y + 0.5)

    # SIGNATURE FRONT-NORTH PILASTERED PROJECTING BRICK BLOCKS (from Wikimedia front photo!)
    # Primary central-west block (u in [20.6, 40.5], v in [28.4, 37.1]) + east block (u in [-57.6, -38.9], v in [28.4, 36.25])
    for blk_key, bu0, bu1, bv1, rise_above, has_vestibule in (
        ("mn_front_hero", 20.6, 40.5, 37.1, 2.35, True),
        ("mn_front_east", -57.6, -38.9, 36.25, 1.45, False),
    ):
        bv0 = v1 - 0.5
        b_top = eave_y + rise_above
        bf_list = m.box(bu0, bu1, bv0, bv1, key=blk_key, ground=skirt_y0)
        for si, bf in enumerate(bf_list):
            if si == 2:
                continue  # buried in main wall
            nb = 6 if si == 0 else 2
            mill_elevation(
                m,
                bf,
                base_y=base_y,
                floor_h=floor_h,
                floors=floors,
                n_bays=nb,
                brick=mix(brick, "rust", 0.25),
                brick_alt=brick_alt,
                sash=sash,
                sill="stone",
                arch_brick=arch_brick,
                arch_rise=0.0,  # clean vertical rectangular openings between pilasters!
                win_w_frac=0.38,
                win_h_frac=0.66,
                panes_x=2,
                panes_y=4,
                pilaster_every=1,  # bold vertical pilaster between EVERY narrow vertical window!
                pilaster_w=0.78,
                pilaster_d=0.34,
                plinth_y0=skirt_y0,
                basement_y0=base_y - 3.2,
                basement_col=mix(brick, "umber", 0.22),
                cornice="flat",
                parapet_h=rise_above,
                coping_col="stone",
                tie_plates=False,
                lit=0.45,
            )
            # Subtle stepped brick parapet crown on front face
            if si == 0 and not low:
                bf.block(bf.width * 0.22, bf.width * 0.78, b_top, b_top + 0.55, -0.25, 0.14, brick_alt, BRICK)
                bf.coping(bf.width * 0.22, bf.width * 0.78, b_top + 0.55, "stone", thick=0.42, over=0.10, h=0.12)
        m.flat(bu0, bu1, bv0, bv1, b_top - 0.10, "roof")
        add_box_collider(m, f"{blk_key}_col", bu0, bu1, bv0, bv1, skirt_y0, b_top)

        # 1-story flat-roofed brick entry vestibule projecting from the primary central block (Wikimedia photo!)
        if has_vestibule:
            vu0, vu1 = bu0 + 1.5, bu1 - 1.5
            vv0, vv1 = bv1 - 0.2, bv1 + 3.4
            vy_top = base_y + 4.35
            for vsi, vf in enumerate(m.box(vu0, vu1, vv0, vv1, key="mn_vestibule", ground=skirt_y0)):
                if vsi == 2:
                    continue
                v_holes = []
                if vsi == 0 and not low:
                    vcx = vf.width * 0.5
                    v_holes = [
                        Hole(vcx - 5.2, vcx - 3.6, base_y + 0.85, base_y + 3.05, deep=False),
                        Hole(vcx - 1.5, vcx + 1.5, base_y + 0.05, base_y + 3.15, deep=True),
                        Hole(vcx + 3.6, vcx + 5.2, base_y + 0.85, base_y + 3.05, deep=False),
                    ]
                vf.wall(skirt_y0, vy_top, v_holes, brick, BRICK)
                if v_holes:
                    window(vf, v_holes[0], depth=0.22, across=2, up=3, frame=sash, kind=WINDOW, sill="stone", lit=0.6)
                    window(vf, v_holes[1], depth=0.35, across=3, up=2, frame=sash, kind=SHOP, bars=0.06, border=0.08, lit=0.8)
                    window(vf, v_holes[2], depth=0.22, across=2, up=3, frame=sash, kind=WINDOW, sill="stone", lit=0.6)
                    vf.ledge(v_holes[1].a - 0.25, v_holes[1].b + 0.25, v_holes[1].h, v_holes[1].h + 0.24, 0.26, "stone")
                    vf.block(v_holes[1].a - 0.4, v_holes[1].b + 0.4, v_holes[1].h + 0.24, v_holes[1].h + 0.40, 0.0, 1.25, "black", METAL)
                vf.coping(0.0, vf.width, vy_top, "stone", thick=0.38, over=0.10, h=0.12)
            m.flat(vu0, vu1, vv0, vv1, vy_top - 0.08, "roof")
            add_box_collider(m, "mn_vestibule_col", vu0, vu1, vv0, vv1, skirt_y0, vy_top)

    # Rear (South) 4-story projecting stair/bathroom tower with DEEP WHITE BRACKETED EAVES (SCDAH photo!)
    rt_u0, rt_u1 = -12.4, -3.7
    rt_v0, rt_v1 = -21.5, v0 + 0.4
    rt_top = eave_y + 3.4
    for si, rf in enumerate(m.box(rt_u0, rt_u1, rt_v0, rt_v1, key="mn_rear_tower", ground=skirt_y0)):
        if si == 0:
            continue
        mill_elevation(
            m,
            rf,
            base_y=base_y,
            floor_h=floor_h,
            floors=floors + 1,
            n_bays=2,
            brick=brick,
            brick_alt=brick_alt,
            sash="white",
            sill="stone",
            arch_brick=arch_brick,
            arch_rise=0.28,
            win_w_frac=0.56,
            win_h_frac=0.54,
            panes_x=3,
            panes_y=3,
            plinth_y0=skirt_y0,
            cornice="wood_brackets",
            cornice_col="white",
            parapet_h=0.0,
            tie_plates=False,
            lit=0.35,
        )
    m.flat(rt_u0 - 0.7, rt_u1 + 0.7, rt_v0 - 0.7, rt_v1 + 0.3, base_y + (floors + 1) * floor_h + 0.14, "roof")
    add_box_collider(m, "mn_rear_tower_col", rt_u0, rt_u1, rt_v0, rt_v1, skirt_y0, rt_top)

    # Rear (South) 2-story boiler/picker wing matching poly 529 south arm (u in [-13.0, +32.1], v in [-48.9, -13.4])
    rw_u0, rw_u1 = -13.0, 32.1
    rw_v0, rw_v1 = -48.9, v0 + 0.4
    rw_top = base_y + 2 * 4.2
    for si, rwf in enumerate(m.box(rw_u0, rw_u1, rw_v0, rw_v1, key="mn_rear_wing", ground=skirt_y0)):
        if si == 0:
            continue
        mill_elevation(
            m,
            rwf,
            base_y=base_y - 1.2,
            floor_h=4.2,
            floors=2,
            n_bays=max(4, round(rwf.width / 5.2)),
            brick=brick_alt,
            brick_alt=arch_brick,
            sash=sash,
            sill="stone",
            arch_brick=arch_brick,
            arch_rise=0.28,
            plinth_y0=skirt_y0,
            cornice="corbel",
            parapet_h=0.45,
            coping_col="black",
            lit=0.30,
        )
    m.deck(rw_u0 + 0.3, rw_u1 - 0.3, rw_v0 + 0.3, rw_v1 - 0.3, base_y - 1.2 + 8.4 + 0.08, "roof", cell=6.0)
    add_box_collider(m, "mn_rear_wing_col", rw_u0, rw_u1, rw_v0, rw_v1, skirt_y0, rw_top)

    # West 3-story wing matching poly 528 (u in [53.45, 96.0], v in [-19.4, +27.0])
    ww_u0, ww_u1 = 53.1, 96.0
    ww_v0, ww_v1 = -19.4, 27.0
    ww_top = base_y + 3 * floor_h
    for si, wwf in enumerate(m.box(ww_u0, ww_u1, ww_v0, ww_v1, key="mn_west_wing", ground=skirt_y0)):
        if si == 3:
            continue
        mill_elevation(
            m,
            wwf,
            base_y=base_y - 0.5,
            floor_h=floor_h,
            floors=3,
            n_bays=max(6, round(wwf.width / 5.0)),
            brick=brick,
            brick_alt=brick_alt,
            sash=sash,
            sill="stone",
            arch_brick=arch_brick,
            arch_rise=0.30,
            plinth_y0=skirt_y0,
            cornice="flat",
            parapet_h=0.45,
            coping_col="black",
            lit=0.35,
        )
    m.deck(ww_u0 + 0.3, ww_u1 - 0.3, ww_v0 + 0.3, ww_v1 - 0.3, base_y - 0.5 + 3 * floor_h + 0.08, "roof_warm", cell=6.0)
    add_box_collider(m, "mn_west_wing_col", ww_u0, ww_u1, ww_v0, ww_v1, skirt_y0, ww_top)

    # Surviving tall cream/white steel WATER TOWER with rust-red conical cap off EAST end (visible from SRT!)
    wt_u, wt_v = -121.0, 2.0
    wt_y = frame.rel_ground_pt(wt_u, wt_v)
    water_tower(
        m,
        wt_u,
        wt_v,
        wt_y,
        leg_h=27.5,
        tank_h=6.8,
        tank_r=3.55,
        spread_bot=4.6,
        spread_top=2.65,
        tank_col="e6decb",
        roof_col="8f4634",  # signature reddish-rust conical cap from Wikimedia photo!
        leg_col="5b6360",
        catwalk_col="414947",
        collider_name="mn_water_tower_col",
    )

    # Surviving tapered brick SMOKESTACK on south side
    st_u, st_v = -30.0, -34.0
    st_y = frame.rel_ground_pt(st_u, st_v)
    brick_smokestack(
        m,
        st_u,
        st_v,
        st_y,
        total_h=39.5,
        ped_w=4.2,
        ped_h=4.6,
        r_bot=1.90,
        r_top=1.15,
        brick="904232",
        crown_col="753325",
        collider_name="mn_stack_col",
    )

    return m


# ===========================================================================
# 4. BRANDON MILL ("West Village Lofts at Brandon Mill", 25 Draper St)
# ===========================================================================
# Public references:
#   - Wikimedia Commons File:BrandonMill.jpg (West Village Lofts adaptive reuse)
#   - NRHP documentation (Lockwood, Greene & Co., 1900-1901)
#   - buildings.bin poly 530 (199.2m x 39.5m) + poly 1160 (rear west L-wing)
# Distinctive features:
#   - 5 visible tiers (4 tall upper stories + full exposed ground/basement level)
#   - UNMISTAKABLE STEPPED/TAPERED VERTICAL BRICK PILASTERS EVERY 2 WINDOW BAYS
#     (paired-window rhythm with dark steel roof-drain conductor heads & downspouts!)
#   - DARK HUNTER-GREEN multi-pane segmental-arch windows (3x5 lights)
#   - Clean flat metal-coped parapet, rear west 2-story wing, surviving water tower!

def build_brandon(frame: MillFrame, low: bool) -> Model:
    m = Model("brandon_mill", low=low)
    u0, u1 = -47.80, 151.40
    v0, v1 = -13.30, 26.16
    g_min, g_max = frame.rel_ground_box(u0, u1, -49.0, v1)

    # 4 upper stories above base_y (~+1.35m) + full exposed ground/basement level (5 tiers total!)
    base_y = g_max + 0.15
    floor_h = 4.20
    floors = 4
    eave_y = base_y + floors * floor_h
    skirt_y0 = g_min - 2.2

    brick = "a45038"
    brick_alt = "8f422d"
    arch_brick = "7f3724"
    sash = "274239"  # signature dark hunter-green sashes (Wikimedia photo!)

    front_f, right_f, back_f, left_f = m.box(u0, u1, v0, v1, key="br_main", ground=skirt_y0)
    # 36 windows along 199.2m front & back -> pilaster every 2 bays = 18 paired bays!
    for sf in (front_f, back_f):
        mill_elevation(
            m,
            sf,
            base_y=base_y,
            floor_h=floor_h,
            floors=floors,
            n_bays=36,
            brick=brick,
            brick_alt=brick_alt,
            sash=sash,
            sill="stone",
            arch_brick=arch_brick,
            arch_rise=0.34,
            win_w_frac=0.58,
            win_h_frac=0.69,
            panes_x=3,
            panes_y=5,
            pilaster_every=2,       # iconic Brandon Mill paired-window stepped pilasters!
            pilaster_stepped=True,
            pilaster_w=0.72,
            pilaster_d=0.28,
            plinth_y0=skirt_y0,
            basement_y0=base_y - 3.9,
            basement_col=brick,
            basement_windows=True,
            cornice="flat",
            parapet_h=0.55,
            coping_col="steel",
            downspouts_every=4,
            tie_plates=True,
            lit=0.40,
        )
    for ef in (right_f, left_f):
        mill_elevation(
            m,
            ef,
            base_y=base_y,
            floor_h=floor_h,
            floors=floors,
            n_bays=6,
            brick=brick,
            brick_alt=brick_alt,
            sash=sash,
            sill="stone",
            arch_brick=arch_brick,
            arch_rise=0.34,
            win_w_frac=0.56,
            win_h_frac=0.69,
            panes_x=3,
            panes_y=5,
            pilaster_every=2,
            pilaster_stepped=True,
            pilaster_w=0.72,
            pilaster_d=0.26,
            plinth_y0=skirt_y0,
            basement_y0=base_y - 3.9,
            basement_col=brick,
            basement_windows=True,
            cornice="flat",
            parapet_h=0.55,
            coping_col="steel",
            lit=0.36,
        )
    m.deck(u0 + 0.3, u1 - 0.3, v0 + 0.3, v1 - 0.3, eave_y + 0.10, "roof_warm", cell=7.0)
    add_box_collider(m, "br_main_col", u0, u1, v0, v1, skirt_y0, eave_y + 0.6)

    # South end projecting stair/utility bay (matching poly 530 v06..v11!)
    su0, su1 = -54.2, u0 + 0.4
    sv0, sv1 = -10.5, 10.8
    s_top = eave_y + 2.4
    for si, sbf in enumerate(m.box(su0, su1, sv0, sv1, key="br_south_bay", ground=skirt_y0)):
        if si == 1:
            continue
        mill_elevation(
            m,
            sbf,
            base_y=base_y,
            floor_h=floor_h,
            floors=floors,
            n_bays=max(2, round(sbf.width / 5.5)),
            brick=brick_alt,
            brick_alt=arch_brick,
            sash=sash,
            sill="stone",
            arch_brick=arch_brick,
            arch_rise=0.26,
            plinth_y0=skirt_y0,
            cornice="flat",
            parapet_h=2.4,
            coping_col="steel",
            tie_plates=False,
            lit=0.32,
        )
    m.flat(su0, su1, sv0, sv1, s_top - 0.08, "roof")
    add_box_collider(m, "br_south_bay_col", su0, su1, sv0, sv1, skirt_y0, s_top)

    # Rear West 2-story wing matching poly 1160 (u in [22.0, 78.0], v in [-49.0, -13.3])
    wu0, wu1 = 22.0, 78.0
    wv0, wv1 = -49.0, v0 + 0.4
    w_top = base_y + 2 * 4.2
    for si, wf in enumerate(m.box(wu0, wu1, wv0, wv1, key="br_west_wing", ground=skirt_y0)):
        if si == 0:
            continue
        mill_elevation(
            m,
            wf,
            base_y=base_y - 0.8,
            floor_h=4.2,
            floors=2,
            n_bays=max(6, round(wf.width / 5.4)),
            brick=brick,
            brick_alt=brick_alt,
            sash=sash,
            sill="stone",
            arch_brick=arch_brick,
            arch_rise=0.30,
            pilaster_every=2,
            plinth_y0=skirt_y0,
            cornice="corbel",
            parapet_h=0.45,
            coping_col="steel",
            lit=0.32,
        )
    m.deck(wu0 + 0.3, wu1 - 0.3, wv0 + 0.3, wv1 - 0.3, base_y - 0.8 + 8.4 + 0.08, "roof", cell=6.0)
    add_box_collider(m, "br_west_wing_col", wu0, wu1, wv0, wv1, skirt_y0, w_top)

    # Surviving tall steel WATER TOWER + brick SMOKESTACK in the SW yard
    wt_u, wt_v = -20.0, -30.0
    wt_y = frame.rel_ground_pt(wt_u, wt_v)
    water_tower(
        m,
        wt_u,
        wt_v,
        wt_y,
        leg_h=28.0,
        tank_h=6.8,
        tank_r=3.55,
        spread_bot=4.7,
        spread_top=2.7,
        tank_col="cfd4d2",
        roof_col="5c696d",
        leg_col="4a5358",
        catwalk_col="394044",
        collider_name="br_water_tower_col",
    )
    st_u, st_v = -38.0, -28.0
    st_y = frame.rel_ground_pt(st_u, st_v)
    brick_smokestack(
        m,
        st_u,
        st_v,
        st_y,
        total_h=39.0,
        ped_w=4.2,
        ped_h=4.6,
        r_bot=1.90,
        r_top=1.15,
        brick="944634",
        crown_col="783526",
        collider_name="br_stack_col",
    )

    return m


# ===========================================================================
# 5. AMERICAN SPINNING MILL NO. 2 (300 Hammett St)
# ===========================================================================
# The National Register application site plan (county PDF p. 38) puts the
# spinning room beside Hammett, on the southwest end. The weave sheds and
# storage building run northeast along the railway. The 2026 city aerial
# still shows both towers and the pair of light wells in the pale roof.
# Coordinates below are metres along / across OSM way 304078596. Its
# arithmetic vertex mean is the same point used by the extrusion filter.

def build_american_spinning(frame: MillFrame, low: bool) -> Model:
    m = Model("american_spinning_mill", low=low)
    u0, u1 = -115.5, 30.3
    v0, v1 = 3.2, 36.1
    g_min, g_max = frame.rel_ground_box(u0, 175.0, -36.5, 37.9)

    # The pale basement is partly buried on the railway side.
    base_y = g_max + 0.55
    floor_h = 4.25
    floors = 4
    eave_y = base_y + floors * floor_h
    skirt_y0 = g_min - 3.2

    brick = "914e38"
    brick_alt = "824430"
    arch_brick = "733022"
    sash = "2e353b"  # restored dark industrial multi-pane steel sashes

    front_f, right_f, back_f, left_f = m.box(u0, u1, v0, v1, key="as_main", ground=skirt_y0)
    for sf in (front_f, back_f):
        mill_elevation(
            m,
            sf,
            base_y=base_y,
            floor_h=floor_h,
            floors=floors,
            n_bays=41,
            brick=brick,
            brick_alt=brick_alt,
            sash=sash,
            sill="stone",
            arch_brick=arch_brick,
            arch_rise=0.34,
            win_w_frac=0.58,
            win_h_frac=0.69,
            panes_x=3,
            panes_y=5,
            pilaster_every=4,
            pilaster_w=0.64,
            pilaster_d=0.20,
            plinth_y0=skirt_y0,
            basement_y0=base_y - 3.6,
            basement_col="e8dfd0",
            basement_windows=True,
            cornice="overhang_dark",
            parapet_h=0.0,
            tie_plates=True,
            lit=0.40,
        )
    for ef in (right_f, left_f):
        # Six window openings across the gable in the Hammett Street photograph.
        mill_elevation(
            m,
            ef,
            base_y=base_y,
            floor_h=floor_h,
            floors=floors,
            n_bays=6,
            brick=brick,
            brick_alt=brick_alt,
            sash=sash,
            sill="stone",
            arch_brick=arch_brick,
            arch_rise=0.34,
            win_w_frac=0.56,
            win_h_frac=0.69,
            panes_x=3,
            panes_y=5,
            plinth_y0=skirt_y0,
            basement_y0=base_y - 3.6,
            basement_col="e8dfd0",
            basement_windows=True,
            cornice="overhang_dark",
            parapet_h=0.0,
            lit=0.36,
        )

    # The historic roof has a slight pitch. The conspicuous white cap
    # in the Hammett Street view belongs at the end of the ridge.
    low_gable_roof(
        m, u0, u1, v0, v1, eave_y=eave_y + .06, ridge_h=.72,
        roof_col="d6d6ce", gable_brick=brick, eave_trim="black", overhang=.62,
    )
    add_box_collider(m, "as_main_col", u0, u1, v0, v1, skirt_y0, eave_y + .78)
    mid_v = (v0 + v1) * .5
    roof = m.at()
    roof.block(u0 + 2.1, u0 + 7.6, eave_y + .38, eave_y + 3.15,
               mid_v - 2.4, mid_v + 2.4, "e1ddd1")
    roof.block(u0 + 1.86, u0 + 7.84, eave_y + 3.15, eave_y + 3.35,
               mid_v - 2.65, mid_v + 2.65, "steel")
    # The lower office wraps around the railway corner. It projects
    # beyond the tall south facade and carries a narrow awning at grade.
    office_y = base_y + 2.3
    office = m.box(u0 - 5.45, u0 + .12, 2.95, 36.34, key="as_office", ground=skirt_y0)
    for i, f in enumerate(office):
        if i == 1: continue
        f.wall(skirt_y0, office_y, [], "9e5338", BRICK)
        f.block(0., f.width, office_y, office_y + .22, -.18, .17, "c1bfb2")
    m.flat(u0 - 5.45, u0 + .12, 2.95, 36.34, office_y + .08, "c8c6b7")
    add_box_collider(m, "as_office_col", u0 - 5.45, u0, 2.95, 36.34, skirt_y0, office_y + .22)
    if not low:
        f = office[3]
        for j in range(6):
            cx = 5.4 + j * 4.35
            f.sheet(cx - .43, cx + .43, office_y - 2.5, office_y - .57, .07, "stone")
            f.sheet(cx - .35, cx + .35, office_y - 2.4, office_y - .66, .1, "dusk", WINDOW, .16)
        f.sheet(28.5, 31.4, -1.6, 2.35, .09, "44716e", SHOP, .25)
        f.block(27.88, 31.85, 2.38, 2.67, -.03, 1.42, "335453", METAL)
        for j in (28.05, 31.68):
            f.block(j - .06, j + .06, -2.7, 2.38, 1.19, 1.32, "steel", METAL)
        # Pale name tablet between the two middle bays.
        cx = left_f.width * .5
        left_f.block(cx - 1.05, cx + 1.05, eave_y - 3.68, eave_y - 2.34, -.02, .09, "e3d9c2", STONE)
        m.words(left_f, "AMERICAN", cx, eave_y - 2.89, .12, .28, "423732", width=1.87)
        m.words(left_f, "SPINNING", cx, eave_y - 3.31, .12, .28, "423732", width=1.87)

    # Sixteen tapered concrete buttresses along the railway, spaced in
    # pairs of window bays (county survey, section 7 p. 7). Each base
    # extends 17 ft. Match collision to the full width at rider level.
    for j in range(16):
        x = (j * 2 + 5) * (u1 - u0) / 41.
        ground = frame.rel_ground_pt(u0 + x, v1 + 4.)
        toe = ground + .91
        high = base_y + floor_h + .6
        if low:
            front_f.block(x - .45, x + .45, ground - 1., high, -.1, 1.28, "b3b0a5")
        else:
            front_f.moulding(x - .45, x + .45,
                [(-.1, skirt_y0), (5.18, skirt_y0), (5.18, toe),
                 (.9, high - .91), (.9, high), (-.1, high)], "b3b0a5", STONE, crease=22.)
        add_box_collider(m, f"as_brace_{j}_col", u0 + x - .45, u0 + x + .45,
                         v1, v1 + 5.18, min(ground - 1., skirt_y0), toe + .2)

    def annex(name, u_min, u_max, v_min, v_max, floor, height, levels, roof, hidden=()):
        # Omit only faces entirely inside the adjoining building.
        wall_top = floor + levels * height
        for i, face in enumerate(m.box(u_min, u_max, v_min, v_max, key=name, ground=skirt_y0)):
            if i in hidden:
                continue
            mill_elevation(
                m, face, base_y=floor, floor_h=height, floors=levels,
                n_bays=max(1, round(face.width / (4.7 if levels > 1 else 7.4))),
                brick=brick_alt if levels > 1 else "a35d44", sash=sash,
                sill="stone", arch_brick=arch_brick, arch_rise=0.15,
                win_w_frac=0.44 if levels > 1 else 0.6, win_h_frac=0.56,
                plinth_y0=skirt_y0, cornice="flat", parapet_h=0.38,
                coping_col="steel", tie_plates=False, lit=0.3,
            )
        m.deck(u_min, u_max, v_min, v_max, wall_top + .06, roof, cell=7.)
        add_box_collider(m, name + "_col", u_min, u_max, v_min, v_max, skirt_y0, wall_top + .38)
        return wall_top

    light_roof = "cacac5"
    # Masonry stair tower, engine room and boiler house on the courtyard.
    annex("as_tower", -53.5, -45.0, -5.6, 3.45, base_y - .65, 4.2, 4, "roof", (0,))
    annex("as_engine", -36.3, -23.0, -13.2, 3.45, -.65, 4.3, 2, light_roof, (0,))
    annex("as_boiler", -36.6, -16.5, -29.3, -13.05, -.85, 5.05, 2, light_roof)
    # The narrow link is one floor below the main roof. The yard widens
    # beside the large storage building at the far end of the pond.
    annex("as_link", 30., 41., 4.3, 36., 1.2, 4.4, 3, light_roof, (3,))
    weave = annex("as_weave", 40.7, 131.1, -6., 37.65, .8, 4.1, 2, light_roof)
    annex("as_storage", 130.9, 174.9, -36.6, 38., 1.8, 5.6, 1, "roof")
    if not low:
        for sx in (72., 109.):
            m.flat(sx - 6.7, sx + 6.7, 6., 19.5, weave + .13, "555451")
            for offset in (-7., 7.):
                m.unit(sx + offset, 13., .55, 14., weave + .08, .36, "light")
        for sx in (61., 85., 99., 123.):
            m.unit(sx, .5, 4., 2.2, weave + .08, .75, "air")

    # Both freestanding structures are on the west side of the main mill,
    # between the projecting service buildings, well south of the pond.
    wt_u, wt_v = -71.2, -7.1
    wt_y = frame.rel_ground_pt(wt_u, wt_v)
    water_tower(
        m,
        wt_u,
        wt_v,
        wt_y,
        leg_h=28.5,
        tank_h=6.8,
        tank_r=3.6,
        spread_bot=5.9,
        spread_top=2.7,
        tank_col="a58c71",
        roof_col="664938",
        leg_col="5b5e5c",
        catwalk_col="3f4345",
        collider_name="as_water_tower_col",
    )
    st_u, st_v = -13.5, -6.2
    st_y = frame.rel_ground_pt(st_u, st_v)
    brick_smokestack(
        m,
        st_u,
        st_v,
        st_y,
        total_h=41.5,
        ped_w=4.4,
        ped_h=5.0,
        r_bot=2.00,
        r_top=1.18,
        brick="8f4130",
        crown_col="723022",
        collider_name="as_stack_col",
    )

    return m


# ===========================================================================
# Registry & Build Driver
# ===========================================================================

MILL_SPECS = [
    dict(
        id="woodside_mill",
        name="Woodside Mill",
        adaptive_reuse="The Lofts at Woodside Mill (Crossgate Partners, completed 2021)",
        cx=-2466.10,
        cz=-814.10,
        v_ang_deg=124.35,
        builder=build_woodside,
        suppress_centroids=[[-2466.10, -814.10]],
        sources=[
            "https://www.crossgatepartners.com/woodside-mill-completed",
            "http://www.nationalregister.sc.gov/greenville/S10817723036/index.htm",
        ],
    ),
    dict(
        id="mills_mill",
        name="Mills Mill",
        adaptive_reuse="The Lofts at Mills Mill (400 Mills Ave)",
        cx=-839.41,
        cz=1976.69,
        v_ang_deg=-25.40,
        builder=build_mills_mill,
        suppress_centroids=[[-839.41, 1976.69], [-816.30, 1960.40], [-877.49, 1969.50]],
        sources=[
            "http://www.nationalregister.sc.gov/greenville/S10817723027/index.htm",
        ],
    ),
    dict(
        id="monaghan_mill",
        name="Monaghan Mill",
        adaptive_reuse="The Lofts of Greenville (201 Smythe St, 215m from SRT)",
        cx=-2105.79,
        cz=-2416.20,
        v_ang_deg=-90.00,
        builder=build_monaghan,
        suppress_centroids=[[-2105.79, -2416.20], [-2174.11, -2398.39]],
        sources=[
            "https://commons.wikimedia.org/wiki/File:Monaghan_Mill_in_Greenville,_SC_(front_facade).JPG",
            "http://www.nationalregister.sc.gov/greenville/S10817723059/index.htm",
        ],
    ),
    dict(
        id="brandon_mill",
        name="Brandon Mill",
        adaptive_reuse="West Village Lofts at Brandon Mill (25 Draper St)",
        cx=-2770.10,
        cz=168.31,
        v_ang_deg=-25.70,
        builder=build_brandon,
        suppress_centroids=[[-2770.10, 168.31], [-2824.70, 124.00]],
        sources=[
            "https://commons.wikimedia.org/wiki/File:BrandonMill.jpg",
        ],
    ),
    dict(
        id="american_spinning_mill",
        name="American Spinning Mill No. 2",
        adaptive_reuse="American Spinning Mill adaptive reuse (300 Hammett St)",
        cx=-946.96,
        cz=-3204.29,
        v_ang_deg=37.70,
        builder=build_american_spinning,
        suppress_centroids=[[-946.96, -3204.29]],
        sources=[
            "https://commons.wikimedia.org/wiki/File:American_Spinning_Mill_No._2.jpg",
            "https://darrohnengineering.com/project/american-spinning-mill/",
            "https://www.greenvillecounty.org/Council/_Agenda/Meetings%20of%202022/County%20Council%20Regular%20Meetings/2022.04.05/American%20Spinning%20Mill%20attachments.pdf#page=38",
            "https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer/export?bbox=-9174197.22%2C4146597.30%2C-9173710.24%2C4147086.59&bboxSR=3857&imageSR=3857&size=960%2C960&format=jpg&f=image",
        ],
    ),
]


def main():
    lms = _load_landmarks()
    hm = Heightmap()
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    manifest = dict(generator="assets-src/mills/build_mills.py", shader="res://world/court_square.gdshader", mills=[])

    for spec in MILL_SPECS:
        mid = spec["id"]
        lm = lms[mid]
        frame = MillFrame(lm, spec["cx"], spec["cz"], spec["v_ang_deg"], hm)

        m_near = spec["builder"](frame, low=False)
        near_path = OUT_DIR / f"{mid}.glb"
        near_stats = write_mill_glb(near_path, m_near, frame, include_colliders=True)

        m_far = spec["builder"](frame, low=True)
        far_path = OUT_DIR / f"{mid}_lod1.glb"
        far_stats = write_mill_glb(far_path, m_far, frame, include_colliders=False)

        keep_rings = near_stats.pop("keep_rings", [])
        far_stats.pop("keep_rings", None)
        lo, hi = near_stats["bounds_min"], near_stats["bounds_max"]
        entry = dict(
            id=mid,
            name=spec["name"],
            adaptive_reuse=spec["adaptive_reuse"],
            model=f"res://assets/v3/mills/{mid}.glb",
            lod1=f"res://assets/v3/mills/{mid}_lod1.glb",
            origin_world=[lm["x"], round(frame.lm_y, 3), lm["z"]],
            heading_deg=lm["heading_deg"],
            footprint_center=[spec["cx"], spec["cz"]],
            front_outward_deg=spec["v_ang_deg"],
            suppress_centroids=spec["suppress_centroids"],
            keep_rings=keep_rings,
            landmark_bounds_xz=[
                round(lo[0], 3),
                round(lo[2], 3),
                round(hi[0] - lo[0], 3),
                round(hi[2] - lo[2], 3),
            ],
            lod0=near_stats,
            lod1_stats=far_stats,
            sources=spec["sources"],
        )
        manifest["mills"].append(entry)
        print(
            f"[OK] {mid:24s} LOD0={near_stats['triangles']:6d} tris ({near_stats['bytes']//1024:4d} KB, col={near_stats['collider_triangles']:3d} tris) "
            f"| LOD1={far_stats['triangles']:5d} tris ({far_stats['bytes']//1024:4d} KB) "
            f"| Y=[{lo[1]:.1f}, {hi[1]:.1f}]m"
        )

    man_path = OUT_DIR / "mills_manifest.json"
    man_path.write_text(json.dumps(manifest, indent=2) + "\n")
    print(f"\nWrote manifest: {man_path}")


if __name__ == "__main__":
    main()
