#!/usr/bin/env python3
"""More parcels for the neighbors' errands: Cameron's welcome pack, Mary's rolled trail map, a basket of biscuits and a crate of
ballpark peanuts.   python3 assets-src/gigs/orders.py        writes game/content/gigs/orders.glb
Same paint, units and front as build.py beside it."""
import sys
from pathlib import Path
import numpy as np
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "assets-src" / "room_to_grow"))
from shapes import GLOSS, ball, grounded, hose, join, lathe, move, rbox, rot, tint, write_glb  # noqa: E402

OUT = ROOT / "game/content/gigs/orders.glb"
WOOD, SLAT, CREAM, GOLD = "#b98350", "#d6a469", "#f6e9c8", "#e2ab45"
TEAL, RED = "#3f8f88", "#c8553d"
rs = np.random.default_rng(5)


def bow(at, s, col):
    at = np.asarray(at, float)
    p = [ball(at, (.022 * s, .02 * s, .018 * s), tint(col, -.08), 10, 7)]
    for x in (-1, 1):
        loop = [at, at + (x * .035 * s, .03 * s, -.006), at + (x * .075 * s, .022 * s, -.008), at + (x * .07 * s, -.012 * s, -.006), at + (x * .03 * s, -.01 * s, -.002), at]
        p.append(hose(loop, .0095 * s, col, 7, flat=1.7))
        p.append(hose([at, at + (x * .025 * s, -.04 * s, -.008), at + (x * .045 * s, -.085 * s, -.004)], [.011 * s, .011 * s, .013 * s], tint(col, -.05), 6, flat=1.6))
    return p


def pack():
    """a stuffed canvas day pack with a flap, a front pocket and a bow: hello, new neighbor"""
    p = [rbox((.32, .34, .19), (0, .175, .01), TEAL, .08, n=3), rbox((.235, .15, .07), (0, .115, -.095), tint(TEAL, .16), .034, n=3)]
    p.append(rbox((.335, .11, .215), (0, .315, .004), CREAM, .05, n=3))                        # the flap, over the front
    p.append(rbox((.25, .12, .028), (0, .262, -.098), CREAM, .013, n=2))
    for x in (-.075, .075):
        p.append(rbox((.03, .12, .012), (x, .225, -.117), "#a9683c", .005)); p.append(rbox((.042, .03, .014), (x, .185, -.133), GOLD, .005, finish=GLOSS))
    p.append(hose([(-.06, .36, .03), (-.045, .42, .03), (.045, .42, .03), (.06, .36, .03)], .012, "#a9683c", 8))      # to lift it by
    for x in (-.09, .09): p.append(hose([(x, .33, .10), (x * 1.1, .25, .15), (x * 1.15, .12, .145), (x, .05, .10)], .017, "#a9683c", 8, flat=.5))
    p += bow((0, .345, -.108), 1.05, RED)
    # a rolled leaflet and a small flag look out at the side
    p.append(lathe([(0, 0), (.02, 0), (.021, .16), (.012, .163), (0, .155)], CREAM, (.115, .27, .055), 12, turn=rot((0, 0, 1), -.28)))
    return grounded(join(p), .2)


def trail_map():
    """a trail map, rolled up and tied; lies on its side, across"""
    t = rot((0, 0, 1), np.pi / 2)
    p = [lathe([(0, -.19), (.018, -.19), (.022, -.205), (.041, -.21), (.044, -.2), (.043, 0), (.044, .2), (.041, .21), (.022, .205), (.018, .19), (0, .19)], CREAM, (0, .045, 0), 20, turn=t)]
    for x in (-.15, .15): p.append(lathe([(.0445, -.012), (.0462, -.01), (.0462, .01), (.0445, .012)], TEAL, (x, .045, 0), 20, turn=t))
    for s in (-1, 1):                                                                                     # the edge of the paper, wound in
        ring = [(s * .207, .045 + np.sin(a) * r, np.cos(a) * r) for a, r in ((k * .7, .012 + k * .0019) for k in range(16))]
        p.append(hose(ring, .0026, "#cdb382", 5))
    p.append(rbox((.40, .006, .012), (0, .081, -.026), tint(CREAM, -.12), .002))
    p.append(lathe([(.045, -.011), (.049, -.008), (.049, .008), (.045, .011)], RED, (0, .045, 0), 20, turn=t))
    p += bow((0, .096, -.004), .72, RED)
    return grounded(join(p), .1, .1)


def biscuits():
    """a wicker basket, a checked cloth, and biscuits still warm"""
    p = [lathe([(0, .004), (.15, .004), (.158, .012), (.185, .15), (.176, .156), (.165, .13), (0, .12)], "#c08a4e", n=28)]
    for k in range(7):                                                                                    # woven: every row bulges in turn
        y = .02 + k * .0195; r = .159 + .0265 * (y / .15)
        path = [(np.cos(a) * (r + .0045 * (1 if (i + k) % 2 else -1)), y, np.sin(a) * (r + .0045 * (1 if (i + k) % 2 else -1))) for i, a in enumerate(np.linspace(0, 2 * np.pi, 29))]
        p.append(hose(path, .0098, tint("#cf9a5c", .1 if k % 2 else -.06), 6))
    p.append(hose([(np.cos(a) * .187, .155, np.sin(a) * .187) for a in np.linspace(0, 2 * np.pi, 33)], .0145, "#b27a42", 8))
    p.append(hose([(np.cos(a) * .186, .15 + np.sin(a) * .215, .0) for a in np.linspace(0, np.pi, 17)], .0125, "#b27a42", 8))
    # the cloth hangs over the rim in soft points
    n, P, C, I = 48, [], [], []
    for j, (r, y) in enumerate(((.12, .150), (.17, .168), (.199, .166), (.213, .140), (.222, .098))):
        for i in range(n):
            a = 2 * np.pi * i / n; w = np.cos(4 * a); k = 0 if j < 3 else (j - 2) * .5
            P.append((np.cos(a) * (r + .006 * k * np.sin(9 * a)), y + .028 * k * -w + .004 * np.sin(7 * a) * (j > 0), np.sin(a) * (r + .006 * k * np.sin(9 * a))))
            check = (i // 3 + j) % 2
            C.append((i // 3 % 2, j % 2))
    from shapes import rgb, both, sheet
    col = np.array([rgb({0: CREAM, 1: "#e39a86", 2: RED}[a + b]) for a, b in C])
    for j in range(4):
        for i in range(n):
            a, b = j * n + i, j * n + (i + 1) % n
            I += [(a, a + n, b), (b, a + n, b + n)]
    p.append(both(sheet({"pos": np.array(P), "idx": np.array(I), "col": col})))
    # biscuits: tall, with a golden top and a pale waist
    spots = [(0, .150, 0)] + [(np.cos(a) * .088, .142, np.sin(a) * .088) for a in np.linspace(0, 2 * np.pi, 7)[:-1]] + [(.03, .196, -.035), (-.045, .192, .02), (.035, .19, .05)]
    for x, y, z in spots:
        r = .043 + rs.uniform(-.002, .003); t = rot((1, 0, 0), rs.uniform(-.2, .2)) @ rot((0, 0, 1), rs.uniform(-.2, .2))
        p.append(lathe([(0, 0), (r * .9, .002), (r, .010), (r * .95, .018), (r * 1.01, .026), (r * .97, .036), (r * .72, .046), (0, .050)],
            ["#d99a4a", "#e0a656", "#f0cf92", "#f3d9a4", "#f0cf92", "#dda04c", "#d08c3a", "#d6953f"], (x, y, z), 16, turn=t))
    return grounded(join(p), .15)


def peanut(at, t, s=1.0):
    return lathe([(0, -.030 * s), (.011 * s, -.027 * s), (.0165 * s, -.016 * s), (.0145 * s, -.004 * s), (.012 * s, .002 * s), (.0145 * s, .010 * s), (.0155 * s, .019 * s), (.010 * s, .028 * s), (0, .031 * s)],
        tint("#cf9750", rs.uniform(-.1, .12)), at, 8, turn=t)


def peanuts():
    """a slatted crate with striped ballpark bags, full to the top"""
    W, H, D = .50, .20, .34
    p = [rbox((W - .03, .022, D - .03), (0, .022, 0), WOOD)]
    for x in (-1, 1):
        for z in (-1, 1): p.append(rbox((.04, H + .02, .04), (x * (W / 2 - .035), H / 2 + .01, z * (D / 2 - .035)), WOOD, .008))
    for k, y in enumerate((.055, .118, .181)):
        c = tint(SLAT, (.08, -.06, .05)[k])
        for z in (-1, 1): p.append(rbox((W, .052, .018), (0, y, z * D / 2), c, .007))
        for x in (-1, 1): p.append(rbox((.018, .052, D), (x * W / 2, y, 0), tint(c, -.05), .007))
    for i, x in enumerate((-.152, -.05, .052, .154)):
        for j, z in enumerate((-.072, .075)):
            h = .235 + .018 * ((i + j) % 2); c = np.array([x + rs.uniform(-.004, .004), 0, z])
            lean = rot((0, 0, 1), rs.uniform(-.05, .05)) @ rot((1, 0, 0), rs.uniform(-.05, .05))
            bag = [rbox((.084, h, .088), (0, h / 2 + .03, 0), CREAM, .016, n=2)]
            for s in (-.027, 0, .027): bag.append(rbox((.0135, h - .02, .0925), (s, h / 2 + .03, 0), RED, .003))
            for s in (-.029, 0, .029): bag.append(rbox((.0885, h - .02, .0135), (0, h / 2 + .03, s), RED, .003))
            top = h + .03
            bag.append(rbox((.07, .012, .074), (0, top - .001, 0), "#8a5a34", .004))
            for k in range(5):
                a = k * 1.35 + i; r = 0 if k == 4 else .021
                bag.append(peanut((np.cos(a) * r, top + (.030 if k == 4 else .014), np.sin(a) * r), rot((0, 1, 0), a * 1.7 + j) @ rot((1, 0, 0), np.pi / 2 + rs.uniform(-.25, .25)), 1.45))
            p.append(move(join(bag), c, lean))
    return grounded(join(p), .2)


print(write_glb(OUT, {"pack": pack(), "map": trail_map(), "biscuits": biscuits(), "peanuts": peanuts()}))
if len(sys.argv) > 1:      # a folder: every model in a file of its own, to look at
    for name, part in (("pack", pack()), ("map", trail_map()), ("biscuits", biscuits()), ("peanuts", peanuts())): write_glb(Path(sys.argv[1]) / f"{name}.glb", {name: part})
