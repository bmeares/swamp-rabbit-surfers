"""Greenville downtown heritage trolley (Opus, 2026-09-25). Navy lower body, red upper body and roof.

OCIO=assets-src/preview.ocio blender -b -P assets-src/vehicles/build_trolley.py -- lod0|lod1
Blender: +Y front, Z up, origin at ground centre. Export +Y up so the front faces Godot -Z.
Nodes: trolley_body, wheel_fl/fr/rl/rr (origin at hub, spin about local X), door_front (hinge at the
front jamb, rotate about local up; positive opens outward), bell (pivot at the yoke). Empties: driver,
seat_1..seat_6, headlight_l/r, taillight_l/r, board_point, front_reference.
"""
from pathlib import Path
import sys, math, json, struct, tempfile, hashlib
import bpy
from mathutils import Vector
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import trolley_layout as L
from opus_mesh import Acc, sw, by_normal, box, cyl, sphere, loft, lathe, tube

ROOT = HERE.parents[1]
OUT = ROOT / 'game/assets/v2/vehicles'
LOD = 1 if 'lod1' in sys.argv else 0
D = LOD == 0                       # full detail
SEG = 20 if D else 8               # round parts
BEV = .012 if D else 0.0

W = 1.25                           # half width of the body skin
WI = 1.21                          # inner skin
Y0, Y1 = L.BODY_Y
ZB, ZBELT = .55, 1.53              # skirt bottom, belt rail bottom
ZWIN, ZBAND0, ZBAND1 = 1.61, 2.40, 2.74
ZEAVE = 2.80
FLOOR = .86
POSTS = [-4.14 + 1.08 * k for k in range(8)]    # window posts; last one is the door's rear jamb (3.42)
BAYS = [(a + b) / 2 for a, b in zip(POSTS, POSTS[1:])]
AX = 1.02                          # wheel track half width
OV_F, OV_R = .30, .20               # roof bonnet overhang, front and rear


def roof_z(x, scale=1.0):
    return ZEAVE + .19 * scale * math.sqrt(max(0, 1 - abs(x / 1.28) ** 2.2))


def mat():
    m = bpy.data.materials.new('trolley'); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    def tex(suffix, data):
        n = nt.nodes.new('ShaderNodeTexImage'); n.label = suffix
        n.image = bpy.data.images.load(str(OUT / f'trolley_{suffix}.png'), check_existing=True)
        if data: n.image.colorspace_settings.name = 'Non-Color'
        return n
    a = tex('albedo', False); nt.links.new(a.outputs['Color'], b.inputs['Base Color'])
    o = tex('orm', True); sep = nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(o.outputs['Color'], sep.inputs[0])
    nt.links.new(sep.outputs[1], b.inputs['Roughness']); nt.links.new(sep.outputs[2], b.inputs['Metallic'])
    nm = tex('normal', True); nmap = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(nm.outputs['Color'], nmap.inputs['Color'])
    nt.links.new(nmap.outputs[0], b.inputs['Normal'])
    e = tex('emissive', False); nt.links.new(e.outputs['Color'], b.inputs['Emission Color'])
    b.inputs['Emission Strength'].default_value = 0.0
    return m


def arch_bottom(y):
    h = ZB
    for ax in L.AXLES.values():
        d = abs(y - ax)
        if d < L.ARCH_R:
            h = max(h, L.WHEEL_R + math.sqrt(L.ARCH_R ** 2 - d * d))
    return h


def glass(acc, center, size):
    """Glazing box: its two large faces sample the painted glass panel (sky gradient + highlight streaks)."""
    c = Vector(center); sz = Vector(size)
    ax = min(range(3), key=lambda i: sz[i])            # thin axis = pane normal
    u_ax, v_ax = [i for i in range(3) if i != ax][0], 2
    if u_ax == 2: u_ax = [i for i in range(3) if i not in (ax, 2)][0]
    def fn(co):
        return ((co[u_ax] - c[u_ax]) / sz[u_ax] + .5, (co[v_ax] - c[v_ax]) / sz[v_ax] + .5)
    def rule(n, cc):
        if abs(n[ax]) > .9:
            return ('pl', L.PANELS['glass_pane'], fn)
        return ('sw', 'black')
    acc.add(box(center, size), rule, smooth=False)


def fillet(acc, plane, a0, a1, corner_u, corner_z, du, r, swn='red'):
    """Arched window corner: a quarter-round fillet filling the top corner of an opening.
    plane 'yz' (side windows, extruded along x from a0..a1) or 'xz' (end windows, along y)."""
    n = 5 if D else 2
    cu, cz = corner_u + du * r, corner_z - r
    pts = [(corner_u, corner_z)] + [(cu - du * r * math.sin(t), cz + r * math.cos(t))
                                     for t in [math.pi / 2 * i / n for i in range(n + 1)]]
    def P(u, z, a):
        return (a, u, z) if plane == 'yz' else (u, a, z)
    acc.add(loft([[P(u, z, a0) for u, z in pts], [P(u, z, a1) for u, z in pts]]), sw(swn), smooth=False)


def samples(a, b, step):
    n = max(1, round((b - a) / step))
    return [a + (b - a) * i / n for i in range(n + 1)]


def ys_with_arches(a, b):
    ys = set(samples(a, b, .5 if D else 1.0))
    for ax in L.AXLES.values():
        lo, hi = max(a, ax - L.ARCH_R), min(b, ax + L.ARCH_R)
        if lo < hi:
            ys.update(samples(lo, hi, (2 * L.ARCH_R) / (16 if D else 6)))
    return sorted(ys)


def side_slab(acc, side, a, b, zbot, ztop, panel_key, inner, planar_z, xo=W, xi=WI):
    """Thin skin panel on one side between y a..b; outer face planar-mapped into the painted panel."""
    s = 1 if side == 'R' else -1
    ys = ys_with_arches(a, b) if zbot is None else samples(a, b, 1.0)
    zb = arch_bottom if zbot is None else (lambda y: zbot)
    rings = [[(s * xo, y, zb(y)), (s * xo, y, ztop), (s * xi, y, ztop), (s * xi, y, zb(y))] for y in ys]
    rect = L.PANELS[panel_key]
    pa, pb = L.PANEL_Y
    za, zz = planar_z
    def fn(co):
        t = (co.y - pa) / (pb - pa)
        return (t if side == 'R' or panel_key == 'side_band' else 1 - t) if side == 'R' else (1 - t), (co.z - za) / (zz - za)
    def rule(n, c):
        if n.x * s > .9:
            return ('pl', rect, fn)
        if n.x * s < -.9:
            return ('sw', inner)
        return ('sw', 'navy' if panel_key.startswith('side_lower') else 'red')
    acc.add(loft(rings), rule, smooth=False)


def end_slab(acc, yface, sign, panel_key, x0, x1, z0, z1, depth, base, inner, flip_u):
    """A flat panel across an end; its outward face (normal sign*Y) is planar-mapped."""
    yc = yface - sign * depth / 2
    rect = L.PANELS[panel_key] if panel_key else None
    def fn(co):
        t = (co.x - x0) / (x1 - x0)
        return (1 - t if flip_u else t), (co.z - z0) / (z1 - z0)
    def rule(n, c):
        if rect and n.y * sign > .9:
            return ('pl', rect, fn)
        if n.y * sign < -.9:
            return ('sw', inner)
        return ('sw', base)
    acc.add(box(((x0 + x1) / 2, yc, (z0 + z1) / 2), (x1 - x0, depth, z1 - z0)), rule, smooth=False)


def roof_profile(scale=1.0):
    """Closed roof cross-section (x, z), eaves to crown; scale squashes the rise for the rounded ends."""
    pts = []
    n = 14 if D else 6
    for i in range(n + 1):
        x = -1.28 + 2.56 * i / n
        z = ZEAVE + .19 * scale * math.sqrt(max(0, 1 - abs(x / 1.28) ** 2.2))
        pts.append((x, z))
    return [(1.28, ZEAVE - .04), (-1.28, ZEAVE - .04)] + pts


def monitor_profile(h=1.0):
    n = 8 if D else 3
    pts = [(-.70, 2.93), (-.70, 2.95 + .13 * h)]
    for i in range(1, n):
        x = -.70 + 1.40 * i / n
        pts.append((x, 2.95 + .13 * h + .06 * h * math.sqrt(max(0, 1 - (x / .70) ** 2))))
    pts += [(.70, 2.95 + .13 * h), (.70, 2.93)]
    return pts


def build_body():
    acc = Acc('trolley_body')
    # --- lower navy skin with true wheel-arch openings (right side broken by the front door)
    side_slab(acc, 'R', Y0, L.DOOR_Y[0], None, ZBELT, 'side_lower_R', 'wood_int', L.PANEL_Z)
    side_slab(acc, 'L', Y0, Y1, None, ZBELT, 'side_lower_L', 'wood_int', L.PANEL_Z)
    # --- red letterboard band above the windows, both sides full length
    for s in 'RL':
        side_slab(acc, s, Y0, Y1, ZBAND0, ZBAND1, 'side_band', 'ceiling', L.BAND_Z)
    # --- cream belt rail and eave trim
    for s in (-1, 1):
        ya = L.DOOR_Y[0] if s > 0 else Y1 + .02
        acc.add(box((s * (W + .005), (Y0 - .02 + ya) / 2, (ZBELT + ZWIN) / 2), (.07, ya - Y0 + .02, ZWIN - ZBELT), BEV), sw('cream'), smooth=False)
        acc.add(box((s * (W + .01), (Y0 - OV_R + Y1 + OV_F) / 2, ZBAND1 + .03), (.08, Y1 - Y0 + OV_F + OV_R - .02, .06), BEV), sw('cream'), smooth=False)
        if D:  # thin gold beading under the eave
            acc.add(box((s * (W + .012), (Y0 + Y1) / 2, ZBAND1 - .005), (.03, Y1 - Y0, .012)), sw('gold'), smooth=False)
    acc.add(box((0, Y1 + .02, (ZBELT + ZWIN) / 2), (2 * W + .06, .07, ZWIN - ZBELT), BEV), sw('cream'), smooth=False)
    acc.add(box((0, Y0 - .02, (ZBELT + ZWIN) / 2), (2 * W + .06, .07, ZWIN - ZBELT), BEV), sw('cream'), smooth=False)
    for y in (Y1 + .04, Y0 - .04):
        acc.add(box((0, y, ZBAND1 + .03), (2 * W + .1, .08, .06), BEV), sw('cream'), smooth=False)
    for y, sc in ((Y1 + OV_F - .015, .30), (Y0 - OV_R + .015, .30)):   # cream lip along the bonnet edge
        pts = [(x, y, roof_z(x, sc) - .035) for x in samples(-1.26, 1.26, .21 if D else .63)]
        acc.add(tube(pts, .03, 8 if D else 4), sw('cream'))
    if D:  # bonnet brackets under the overhang
        for s in (-1, 1):
            for y, dy in ((Y1, 1), (Y0, -1)):
                acc.add(loft([[(s * (W - .04), y, ZBAND1 + .06), (s * (W - .04), y + dy * .2, ZBAND1 + .06), (s * (W - .04), y, ZBAND1 - .10)],
                              [(s * (W - .09), y, ZBAND1 + .06), (s * (W - .09), y + dy * .2, ZBAND1 + .06), (s * (W - .09), y, ZBAND1 - .10)]]), sw('cream'), smooth=False)
    # --- wheel arch trim and liners
    for ax in L.AXLES.values():
        for s in (-1, 1):
            pts = [(s * (W + .012), ax + L.ARCH_R * math.cos(a), L.WHEEL_R + L.ARCH_R * math.sin(a))
                   for a in [math.pi * i / (16 if D else 10) for i in range((16 if D else 10) + 1)]]
            if s > 0 or True:
                pts = [p for p in pts if p[2] >= ZB - .01]
            acc.add(tube(pts, .022, 8 if D else 4), sw('cream'))
            rings = []
            for i in range((14 if D else 8) + 1):
                a = math.pi * i / (14 if D else 8)
                c, sn = math.cos(a), math.sin(a)
                ri, ro = L.ARCH_R - .005, L.ARCH_R + .02
                rings.append([(s * .78, ax + ri * c, L.WHEEL_R + ri * sn), (s * WI, ax + ri * c, L.WHEEL_R + ri * sn),
                              (s * WI, ax + ro * c, L.WHEEL_R + ro * sn), (s * .78, ax + ro * c, L.WHEEL_R + ro * sn)])
            acc.add(loft(rings), sw('under'), smooth=False)
            acc.add(box((s * .78, ax, .85), (.02, 2 * L.ARCH_R, .7)), sw('under'), smooth=False)
    # --- window posts, canvas blinds rolled up, brass guard bars
    for s in (-1, 1):
        posts = POSTS + [Y1 - .04] + ([] if s > 0 else [])
        for y in posts:
            acc.add(box((s * (W - .03), y, (ZWIN + ZBAND0) / 2), (.07, .09, ZBAND0 - ZWIN), BEV), sw('red'), smooth=False)
        bays = list(zip(POSTS, POSTS[1:])) + ([] if s > 0 else [(POSTS[-1], Y1 - .04)])
        for a, b in bays:
            ya, yb = a + .05, b - .05
            if s < 0 and a == POSTS[-1]:   # driver's side window: a glazed sash
                glass(acc, (s * (W - .035), (ya + yb) / 2, (ZWIN + ZBAND0) / 2), (.02, yb - ya, ZBAND0 - ZWIN - .04))
                continue
            acc.add(cyl((s * (W - .045), ya, ZBAND0 - .055), (s * (W - .045), yb, ZBAND0 - .055), .048, SEG), sw('canvas'))
            for cu, du in ((a + .045, 1), (b - .045, -1)):
                fillet(acc, 'yz', s * (W - .06), s * (W + .004), cu, ZBAND0, du, .19)
            if D:
                for t in (.22, .78):
                    y = ya + (yb - ya) * t
                    acc.add(box((s * (W - .045), y, ZBAND0 - .075), (.11, .035, .13)), sw('strap'), smooth=False)
                acc.add(cyl((s * (W - .02), ya, 1.86), (s * (W - .02), yb, 1.86), .014, 8), sw('brass'))
            # inner window sill cap (varnished wood) seen from inside and outside
            acc.add(box((s * (W - .09), (ya + yb) / 2, ZWIN - .015), (.12, yb - ya + .1, .03)), sw('wood'), smooth=False)
    # --- right-side door surround: rail stops at the jamb, step well, brass grab rails
    acc.add(box((W - .02, 4.26, (ZB + ZBAND0) / 2), (.08, .08, ZBAND0 - ZB), BEV), sw('red'), smooth=False)
    acc.add(box((W - .02, L.DOOR_Y[0], (ZB + ZWIN) / 2), (.07, .07, ZWIN - ZB), BEV), sw('navy'), smooth=False)
    acc.add(box((1.08, 3.86, .43), (.34, .80, .06), BEV), by_normal('floor', pz='floor'), smooth=False)
    acc.add(box((1.02, 3.86, .64), (.26, .80, .05), BEV), sw('floor'), smooth=False)
    acc.add(box((1.00, 3.86, .52), (.02, .80, .20)), sw('navy'), smooth=False)
    acc.add(box((.93, 3.86, .75), (.02, .80, .22)), sw('navy'), smooth=False)
    if D:
        for z, x in ((.465, 1.24), (.67, 1.14)):
            acc.add(cyl((x, 3.47, z), (x, 4.25, z), .012, 8), sw('brass'))
        for y in (3.49, 4.20):
            acc.add(cyl((1.16, y, .70), (1.16, y, 2.30), .017, 10), sw('brass'))
    # --- front end
    end_slab(acc, Y1 + .01, 1, 'front_lower', -W, W, ZB, ZBELT, .05, 'navy', 'wood_int', True)
    for x in (-W + .04, 0.0, W - .04):
        acc.add(box((x, Y1 - .015, (ZWIN + ZBAND0) / 2), (.08 if x else .06, .07, ZBAND0 - ZWIN), BEV), sw('red'), smooth=False)
    for xa, xb in ((-W + .08, -.03), (.03, W - .08)):
        glass(acc, ((xa + xb) / 2, Y1 - .02, (ZWIN + ZBAND0) / 2), (xb - xa, .02, ZBAND0 - ZWIN - .02))
        for cx_, du in ((xa, 1), (xb, -1)):
            fillet(acc, 'xz', Y1 - .05, Y1 + .005, cx_, ZBAND0, du, .17)
    end_slab(acc, Y1 + .01, 1, None, -W, W, ZBAND0, ZBAND1, .05, 'red', 'ceiling', False)
    end_slab(acc, Y1 + .04, 1, 'dest_front', -.72, .72, 2.445, 2.695, .04, 'black', 'black', True)
    if D:
        for x in (-.62, .62):  # wipers parked at the bottom of each pane
            acc.add(cyl((x - .30, Y1 + .01, 1.66), (x + .22, Y1 + .01, 1.70), .01, 6), sw('black'))
    for s in (-1, 1):   # headlamps: chrome bucket, lens, cream visor; amber turn lamps above
        c = Vector((s * .86, Y1 + .03, 1.02))
        acc.add(cyl(c, c + Vector((0, .12, 0)), .14, SEG, r2=.13), sw('chrome'))
        acc.add(cyl(c + Vector((0, .12, 0)), c + Vector((0, .135, 0)), .112, SEG), sw('headlight'))
        acc.add(cyl((s * .86, Y1 + .02, 1.32), (s * .86, Y1 + .07, 1.32), .045, 10), sw('marker'))
    if D:
        for k in range(5):
            acc.add(cyl((-.34, Y1 + .045, .74 + k * .045), (.34, Y1 + .045, .74 + k * .045), .012, 8), sw('chrome'))
        acc.add(box((0, Y1 + .03, .83), (.76, .02, .28), .01), sw('black'), smooth=False)
    # bumper, brackets, valance
    acc.add(box((0, Y1 + .15, .56), (2.36, .12, .15), .04 if D else 0, 3), sw('chrome'), smooth=True)
    for s in (-1, 1):
        acc.add(box((s * .75, Y1 + .06, .56), (.10, .12, .08)), sw('black'), smooth=False)
    # --- rear end
    end_slab(acc, Y0 - .01, -1, 'rear_lower', -W, W, ZB, ZBELT, .05, 'navy', 'wood_int', False)
    for x in (-W + .04, -.42, .42, W - .04):
        acc.add(box((x, Y0 + .015, (ZWIN + ZBAND0) / 2), (.08, .07, ZBAND0 - ZWIN), BEV), sw('red'), smooth=False)
    for xa, xb in ((-W + .08, -.46), (-.38, .38), (.46, W - .08)):
        glass(acc, ((xa + xb) / 2, Y0 + .02, (ZWIN + ZBAND0) / 2), (xb - xa, .02, ZBAND0 - ZWIN - .02))
        for cx_, du in ((xa, 1), (xb, -1)):
            fillet(acc, 'xz', Y0 - .005, Y0 + .05, cx_, ZBAND0, du, .11)
    end_slab(acc, Y0 - .01, -1, None, -W, W, ZBAND0, ZBAND1, .05, 'red', 'ceiling', False)
    end_slab(acc, Y0 - .04, -1, 'dest_rear', -.72, .72, 2.445, 2.695, .04, 'black', 'black', False)
    for s in (-1, 1):
        c = Vector((s * .90, Y0 - .03, 1.00))
        acc.add(cyl(c, c - Vector((0, .09, 0)), .11, SEG), sw('chrome'))
        acc.add(cyl(c - Vector((0, .09, 0)), c - Vector((0, .105, 0)), .088, SEG), sw('taillight'))
        acc.add(cyl((s * .90, Y0 - .02, 1.26), (s * .90, Y0 - .07, 1.26), .045, 10), sw('marker'))
        if D:
            acc.add(cyl((s * (W + .03), Y0 + .05, 1.00), (s * (W + .03), Y0 + .05, 2.30), .016, 10), sw('brass'))
    acc.add(box((0, Y0 - .15, .56), (2.36, .12, .15), .04 if D else 0, 3), sw('chrome'), smooth=True)
    # --- roof: arched red roof with rounded ends, clerestory monitor with amber lights, marker lamps
    prof = roof_profile()
    ends = [(Y0 - OV_R, .30), (Y0 - OV_R + .05, .62), (Y0 - OV_R + .12, .86), (Y0 + .02, 1.0), (Y1 - .02, 1.0),
            (Y1 + OV_F - .14, .86), (Y1 + OV_F - .06, .62), (Y1 + OV_F, .30)] if D else \
           [(Y0 - OV_R, .35), (Y0 + .02, 1.0), (Y1 - .02, 1.0), (Y1 + OV_F, .35)]
    rings = []
    for y, sc in ends:
        p = roof_profile(sc)
        rings.append([(x * (1 - (1 - sc) * .04), y, z) for x, z in p])
    acc.add(loft(rings), by_normal('roof', nz='ceiling'), smooth=True)
    mrings = []
    for y, h in [(-3.75, .05), (-3.45, 1.0), (3.45, 1.0), (3.80, .05)]:
        mrings.append([(x, y, z) for x, z in monitor_profile(h)])
    acc.add(loft(mrings), by_normal('roof', px='glass_clere', nx='glass_clere'), smooth=True)
    for y in samples(-3.3, 3.3, .55 if D else 1.1):   # monitor window mullions
        for s in (-1, 1):
            acc.add(box((s * .705, y, 3.015), (.02, .04 if D else .06, .13)), sw('red'), smooth=False)
    if D:
        for s in (-1, 1):                   # monitor eaves
            acc.add(box((s * .72, 0, 3.085), (.05, 6.9, .025)), sw('cream'), smooth=False)
    for s in (-1, 1):   # roof marker lamps: amber at the front, red at the rear
        for y, swn in ((Y1 + OV_F - .12, 'marker'), (Y0 - OV_R + .10, 'taillight')):
            z = roof_z(.95, .8)
            acc.add(sphere((s * .95, y, z + .045), (.05, .05, .045), 10 if D else 6, 5 if D else 3), sw(swn))
            acc.add(cyl((s * .95, y, z - .01), (s * .95, y, z + .03), .04, 10 if D else 6), sw('chrome'))
    acc.add(sphere((0, 3.72, 3.06), (.05, .05, .045), 10 if D else 6, 5 if D else 3), sw('marker'))
    # --- chassis and running gear hidden in shadow
    acc.add(box((0, 0.2, .45), (2 * AX - .30, 7.6, .22)), sw('under'), smooth=False)
    for ax in L.AXLES.values():
        acc.add(cyl((-AX + .12, ax, L.WHEEL_R), (AX - .12, ax, L.WHEEL_R), .06, 8), sw('under'))
    acc.add(box((0, 0, ZB + .02), (2 * WI, Y1 - Y0 - .02, .06)), sw('under'), smooth=False)
    # --- interior: floor, benches, driver, stanchions, lamps
    acc.add(box((0, (Y0 + L.DOOR_Y[0]) / 2, FLOOR - .03), (2 * WI, L.DOOR_Y[0] - Y0, .06)), sw('floor'), smooth=False)
    acc.add(box((-.145, (L.DOOR_Y[0] + Y1) / 2, FLOOR - .03), (2 * WI - .29, Y1 - L.DOOR_Y[0], .06)), sw('floor'), smooth=False)
    if D:
        acc.add(box((0, (Y0 + 3.4) / 2, FLOOR + .002), (.50, 3.4 - Y0 - .1, .006)), sw('strap'), smooth=False)
    for i, yc in enumerate(BAYS):
        for s in (-1, 1):
            if s > 0 and yc > 3.2:
                continue
            bench(acc, s, yc)
    driver(acc)
    if D:
        for y in BAYS[1::2]:
            for s in (-1, 1):
                acc.add(cyl((s * .30, y + .38, FLOOR), (s * .30, y + .38, ZEAVE - .04), .018, 10), sw('brass'))
        for s in (-1, 1):
            acc.add(cyl((s * .42, Y0 + .2, 2.60), (s * .42, 3.35, 2.60), .016, 8), sw('brass'))
            for y in samples(Y0 + .3, 3.2, 1.5):
                acc.add(cyl((s * .42, y, 2.60), (s * .42, y, ZEAVE - .04), .01, 6), sw('brass'))
    for y in BAYS:
        acc.add(sphere((0, y, ZEAVE - .05), (.09, .09, .045), 10 if D else 6, 4 if D else 3), sw('lamp'))
        if D:
            acc.add(cyl((0, y, ZEAVE - .05), (0, y, ZEAVE - .03), .10, 12), sw('brass'))
    # --- mirrors
    if D:
        for s in (-1, 1):
            acc.add(cyl((s * (W - .02), Y1 - .05, 2.20), (s * (W + .18), Y1 + .06, 2.28), .014, 8), sw('black'))
            acc.add(box((s * (W + .20), Y1 + .06, 2.16), (.03, .14, .24), .02), by_normal('black', py='chrome', ny='chrome'))
    return acc


def bench(acc, s, yc):
    xa, xb = .30, 1.17                  # aisle edge .. wall
    x0, x1 = s * xa, s * xb
    cx, wx = (x0 + x1) / 2, abs(x1 - x0)
    ztop = FLOOR + .42
    if D:
        for k in range(3):
            y = yc - .14 + k * .135
            acc.add(box((cx, y, ztop - .02), (wx, .12, .035), .008), sw('wood_int'))
        for k, z in enumerate((ztop + .14, ztop + .28, ztop + .42, ztop + .56)):
            acc.add(box((cx, yc - .235 - k * .025, z), (wx, .03, .11), .008), sw('wood_int'))
        acc.add(cyl((x0, yc - .34, ztop + .63), (x1 - s * .04, yc - .34, ztop + .63), .014, 8), sw('brass'))
        acc.add(sphere((x0, yc - .34, ztop + .63), (.025, .025, .025), 8, 4), sw('brass'))
        xa_ = s * (xa + .02)
        acc.add(box((xa_, yc, (FLOOR + ztop) / 2 - .02), (.04, .34, ztop - FLOOR - .04)), sw('black'), smooth=False)
        acc.add(tube([(xa_, yc - .33, ztop + .62), (xa_, yc - .27, ztop + .20), (xa_, yc + .10, ztop + .20), (xa_, yc + .17, ztop)], .016, 6), sw('black'))
        acc.add(box((s * (xb - .02), yc - .05, ztop - .08), (.04, .30, .10)), sw('black'), smooth=False)
    else:
        acc.add(box((cx, yc, ztop - .03), (wx, .42, .06)), sw('wood_int'), smooth=False)
        acc.add(box((cx, yc - .28, ztop + .32), (wx, .05, .62)), sw('wood_int'), smooth=False)
        acc.add(box((s * (xa + .02), yc, (FLOOR + ztop) / 2), (.04, .3, ztop - FLOOR)), sw('black'), smooth=False)


DRIVER = (-.62, 3.72, FLOOR + .47)


def driver(acc):
    x, y, z = DRIVER
    acc.add(box((x, y, z - .03), (.50, .46, .08), .02 if D else 0), sw('cushion'))
    acc.add(box((x, y - .25, z + .30), (.50, .08, .56), .02 if D else 0), sw('cushion'))
    acc.add(cyl((x, y, FLOOR), (x, y, z - .07), .06, 8), sw('black'))
    # dash across the front below the windshield, wood top with glowing gauges
    acc.add(box((0, Y1 - .12, 1.30), (2 * WI - .06, .20, .50)), by_normal('wood_dark', pz='wood'), smooth=False)
    col_a, col_b = Vector((x, Y1 - .20, 1.35)), Vector((x, y + .42, 1.62))
    acc.add(cyl(col_a, col_b, .03, 8), sw('black'))
    if D:
        n = 28
        c = col_b
        pts = []
        for i in range(n + 1):
            a = i * math.tau / n
            pts.append(c + Vector((.20 * math.cos(a), .07 * math.sin(a), .20 * math.sin(a) * .95)))
        acc.add(tube(pts, .016, 6, caps=False), sw('black'))
        for gx in (-.80, -.62, -.44):
            acc.add(cyl((gx, Y1 - .205, 1.46), (gx, Y1 - .215, 1.46), .04, 12), sw('gauge'))
    else:
        acc.add(cyl(col_b - Vector((0, .02, 0)), col_b + Vector((0, .02, 0)), .2, 8), sw('black'))


def build_wheel(name, x, y):
    acc = Acc(name)
    s = 1 if x > 0 else -1
    c = (x, y, L.WHEEL_R)
    n = 36 if D else 12
    tire = [(.34, -.125), (.44, -.135), (.485, -.12), (.50, -.07), (.50, .07), (.485, .12), (.44, .135), (.34, .125)] if D else \
           [(.34, -.13), (.49, -.13), (.50, 0), (.49, .13), (.34, .13)]
    acc.add(lathe(tire, c, 'X', n, s), sw('rubber'))
    disc = [(.0, -.09), (.345, -.10), (.345, .10), (.30, .11), (.17, .085), (.13, .13), (.0, .13)] if D else \
           [(.0, -.09), (.345, -.10), (.345, .10), (.15, .12), (.0, .12)]
    acc.add(lathe(disc, c, 'X', n, s), by_normal('steel'))
    cap = [(.0, .12), (.095, .12), (.09, .165), (.05, .19), (.0, .195)] if D else [(.0, .12), (.09, .12), (.0, .18)]
    acc.add(lathe(cap, c, 'X', 20 if D else 8, s), sw('chrome'))
    if D:
        for k in range(8):
            a = k * math.tau / 8
            p = Vector(c) + Vector((s * .135, .115 * math.cos(a), .115 * math.sin(a)))
            acc.add(cyl(p, p + Vector((s * .03, 0, 0)), .014, 6), sw('chrome'))
        for k in range(8):   # painted red ring on the disc face
            a = (k + .5) * math.tau / 8
            p = Vector(c) + Vector((s * .10, .245 * math.cos(a), .245 * math.sin(a)))
            acc.add(cyl(p, p + Vector((s * .012, 0, 0)), .038, 10), sw('under'))
    return acc


def build_door():
    acc = Acc('door_front')
    x = W - .02
    ya, yb = L.DOOR_Y[0] + .04, 4.22
    acc.add(box((x, (ya + yb) / 2, 1.0), (.04, yb - ya, 1.10), BEV), by_normal('navy', px='navy', nx='wood'), smooth=False)
    acc.add(box((x, (ya + yb) / 2, 2.34), (.04, yb - ya, .08), BEV), sw('red'), smooth=False)
    for y in (ya + .03, yb - .03):
        acc.add(box((x, y, 1.95), (.045, .06, .80)), sw('red'), smooth=False)
    acc.add(box((x, (ya + yb) / 2, 1.575), (.05, yb - ya, .05), BEV), sw('cream'), smooth=False)
    glass(acc, (x, (ya + yb) / 2, 1.95), (.015, yb - ya - .08, .72))
    if D:
        acc.add(box((x + .025, (ya + yb) / 2, 1.0), (.008, yb - ya - .14, .85)), sw('gold'), smooth=False)
        acc.add(box((x + .03, (ya + yb) / 2, 1.0), (.009, yb - ya - .18, .81)), sw('navy'), smooth=False)
        acc.add(cyl((x + .05, ya + .10, 1.30), (x + .05, ya + .10, 1.62), .014, 8), sw('brass'))
    return acc, (x, yb + .02, .45)


def build_bell():
    acc = Acc('bell')
    c = Vector((-.34, 4.02, 3.20))
    prof = [(.0, -.155), (.075, -.155), (.09, -.145), (.075, -.12), (.058, -.07), (.05, -.02), (.035, .0), (.0, .0)] if D else \
           [(.0, -.155), (.085, -.15), (.055, -.05), (.03, .0), (.0, .0)]
    acc.add(lathe(prof, c, 'Z', 20 if D else 8), sw('brass'))
    acc.add(cyl(c + Vector((-.13, 0, -.245)), c + Vector((-.13, 0, .01)), .012, 6), sw('black'))
    acc.add(cyl(c + Vector((.13, 0, -.245)), c + Vector((.13, 0, .01)), .012, 6), sw('black'))
    acc.add(cyl(c + Vector((-.13, 0, .01)), c + Vector((.13, 0, .01)), .014, 6), sw('black'))
    acc.add(box(c + Vector((0, 0, -.25)), (.34, .10, .03)), sw('black'), smooth=False)
    return acc, c


def empty(name, loc, parent=None):
    o = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.empty_display_size = .15
    return o


SEATS = [(s * .92, y, FLOOR + .42) for y in (BAYS[1], BAYS[3], BAYS[5]) for s in (1, -1)]


def export(name, meta):
    OUT.mkdir(parents=True, exist_ok=True)
    src = HERE / f'{name}.blend'
    bpy.context.preferences.filepaths.save_version = 0   # no .blend1 (ASSET_SPEC)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.wm.save_as_mainfile(filepath=str(src))
    path = OUT / f'{name}.glb'
    stem = 'trolley'
    with tempfile.TemporaryDirectory(prefix='gltf-', dir=str(HERE)) as tmp:
        inter = Path(tmp) / f'{name}.gltf'
        bpy.ops.export_scene.gltf(filepath=str(inter), export_format='GLTF_SEPARATE', use_selection=True,
            export_yup=True, export_apply=True, export_tangents=True, export_extras=True, export_animations=False,
            export_cameras=False, export_lights=False, export_vertex_color='NONE', export_image_format='NONE')
        doc = json.loads(inter.read_text())
        binary = (Path(tmp) / doc['buffers'][0]['uri']).read_bytes(); doc['buffers'][0].pop('uri')
        sfx = ['albedo', 'normal', 'orm', 'emissive']
        doc['images'] = [{'uri': f'{stem}_{s}.png'} for s in sfx]
        doc['samplers'] = [{'magFilter': 9729, 'minFilter': 9987, 'wrapS': 33071, 'wrapT': 33071}]
        doc['textures'] = [{'source': i, 'sampler': 0} for i in range(4)]
        doc['materials'] = [{'name': stem, 'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicRoughnessTexture': {'index': 2},
            'metallicFactor': 1, 'roughnessFactor': 1}, 'normalTexture': {'index': 1}, 'occlusionTexture': {'index': 2},
            'emissiveTexture': {'index': 3}, 'emissiveFactor': [1, 1, 1], 'doubleSided': True,
            'extensions': {'KHR_materials_emissive_strength': {'emissiveStrength': 2.0}}}]
        doc['extensionsUsed'] = ['KHR_materials_emissive_strength']
        doc.pop('extensionsRequired', None)
        for m in doc['meshes']:
            for p in m['primitives']:
                p['material'] = 0
        doc.setdefault('extras', {})['opus_asset'] = meta
        enc = json.dumps(doc, separators=(',', ':')).encode(); enc += b' ' * ((-len(enc)) % 4)
        binary += b'\0' * ((-len(binary)) % 4)
        total = 12 + 8 + len(enc) + 8 + len(binary)
        path.write_bytes(struct.pack('<4sII', b'glTF', 2, total) + struct.pack('<I4s', len(enc), b'JSON') + enc
                         + struct.pack('<I4s', len(binary), b'BIN\0') + binary)
    tris = sum(len(o.data.polygons) for o in bpy.context.scene.objects if o.type == 'MESH')
    print('EXPORT', name, 'tris', tris, path)
    return tris


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = mat()
    body = build_body()
    counts = {'trolley_body': body.tris()}
    ob = body.build(m)
    for nm, x, y in (('wheel_fl', -AX, L.AXLES['front']), ('wheel_fr', AX, L.AXLES['front']),
                     ('wheel_rl', -AX, L.AXLES['rear']), ('wheel_rr', AX, L.AXLES['rear'])):
        w = build_wheel(nm, x, y); counts[nm] = w.tris(); w.build(m, (x, y, L.WHEEL_R))
    d, hinge = build_door(); counts['door_front'] = d.tris(); d.build(m, hinge)
    b, pivot = build_bell(); counts['bell'] = b.tris(); b.build(m, pivot)
    empty('driver', DRIVER)
    for i, p in enumerate(SEATS):
        empty(f'seat_{i + 1}', p)
    for s, sfx in ((-1, 'l'), (1, 'r')):
        empty(f'headlight_{sfx}', (s * .86, Y1 + .165, 1.02))
        empty(f'taillight_{sfx}', (s * .90, Y0 - .135, 1.00))
    empty('board_point', (W + .55, 3.86, 0))
    pts = [o.matrix_world @ v.co for o in bpy.context.scene.objects if o.type == 'MESH' for v in o.data.vertices]
    fr = empty('front_reference', (0, max(p.y for p in pts), 0)); fr['meaning'] = 'Blender +Y / Godot -Z visual extent'
    lo = [min(p[i] for p in pts) for i in range(3)]; hi = [max(p[i] for p in pts) for i in range(3)]
    name = 'trolley' if LOD == 0 else 'trolley_lod1'
    meta = {'lod': LOD, 'node_triangles': counts, 'bounds_blender_m': [lo, hi]}
    print('COUNTS', json.dumps(counts), 'total', sum(counts.values()), 'bounds', lo, hi)
    export(name, meta)


if __name__ == '__main__':
    main()
