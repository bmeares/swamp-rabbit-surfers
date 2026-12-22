#!/usr/bin/env python3
""".408 Jackson, 366 Field Street, next to the ballpark.

Three red-brick towers and a slate corner on Field Street, two cream courts
with deep balconies between them, a long brick front with little porches on
Vardry Street, and the parking garage behind. The whole City block
dt_m0571_p0485 (86 corners) is one model, so walls are built sparingly: full
height piers cross full width bands, and the openings between them are real.

    python3 assets-src/downtown/december/408_jackson.py
"""
import math
import random

from shapely.geometry import LineString, Polygon

from west_end_kit import (BRICK, CREAM, GILT, LAMP, LEAF, LEAF_DARK, METAL, NEON, OFFICE, PAINT, SHOP, WINDOW, WOOD,
                          Hole, Model, Rooms, Wall, mix, shade)

NAME = "408_jackson"
WORLD = (-571.404, 21.515, 484.638)
# The City's outline. Seen from outside, wall i runs from corner i+1 (left) to corner i (right).
RING = [(-610.56, 507.38), (-649.17, 484.20), (-653.34, 469.69), (-652.44, 469.43), (-654.80, 459.47), (-646.00, 457.38), (-646.30, 456.10),
        (-633.62, 453.09), (-631.29, 462.89), (-632.50, 463.09), (-630.02, 474.09), (-625.97, 476.56), (-624.91, 474.83), (-621.67, 476.80),
        (-620.86, 475.89), (-617.29, 478.34), (-617.74, 479.25), (-614.83, 481.07), (-615.86, 482.72), (-611.48, 485.45), (-606.77, 484.39),
        (-607.41, 482.32), (-603.22, 481.32), (-602.77, 483.19), (-596.94, 481.79), (-598.44, 475.53), (-600.49, 476.14), (-602.68, 468.70),
        (-600.39, 467.66), (-606.63, 445.59), (-581.66, 439.73), (-579.47, 449.01), (-581.15, 449.49), (-580.46, 451.91), (-577.95, 451.18),
        (-576.74, 455.36), (-578.43, 455.84), (-577.80, 457.74), (-578.64, 458.02), (-577.95, 460.92), (-574.87, 460.18), (-575.14, 459.46),
        (-573.41, 458.94), (-574.14, 457.18), (-554.35, 452.36), (-553.59, 455.05), (-549.36, 453.85), (-551.04, 448.67), (-554.11, 449.49),
        (-554.98, 446.20), (-551.91, 445.23), (-555.67, 433.28), (-542.57, 430.07), (-542.14, 431.41), (-533.65, 429.29), (-531.20, 439.10),
        (-529.56, 438.79), (-524.24, 460.71), (-535.09, 463.34), (-534.49, 465.83), (-529.34, 464.58), (-520.29, 501.85), (-523.94, 502.74),
        (-517.32, 535.44), (-522.19, 536.64), (-521.43, 539.74), (-528.24, 541.42), (-527.96, 542.56), (-537.26, 544.85), (-539.97, 533.84),
        (-541.33, 534.25), (-543.98, 519.98), (-571.34, 526.58), (-572.24, 522.85), (-577.30, 524.07), (-584.55, 519.95), (-586.13, 520.20),
        (-587.91, 513.34), (-590.76, 514.08), (-591.86, 509.87), (-590.27, 509.53), (-591.52, 503.68), (-597.35, 504.93), (-596.68, 506.85),
        (-600.95, 508.34), (-601.69, 505.25)]
RING = [(x - WORLD[0], z - WORLD[2]) for x, z in RING]
GARAGE = [(42.18, -19.57), (-12.53, -6.29), (-3.60, 30.49), (51.11, 17.21)]
# The game's ground in the two courts, metres from the block's zero: first x, first z, then rows every four metres.
POOL_GROUND = (-64, -40, ((4.23, 4.10, 4.10, 4.05, 3.79, 3.51, 3.10, 2.91, 2.88, 2.66, 2.44), (4.06, 3.94, 3.94, 3.96, 3.95, 3.56, 3.17, 2.91, 2.90, 2.78, 2.57),
                          (4.00, 3.84, 3.70, 3.70, 3.73, 3.51, 3.13, 2.91, 2.91, 2.89, 2.69), (3.95, 3.80, 3.64, 3.49, 3.48, 3.45, 3.09, 2.91, 2.91, 2.90, 2.81),
                          (3.91, 3.75, 3.61, 3.45, 3.29, 3.24, 3.05, 2.91, 2.91, 2.91, 2.90), (3.88, 3.72, 3.56, 3.41, 3.25, 3.10, 3.01, 2.91, 2.91, 2.91, 2.91),
                          (3.83, 3.67, 3.52, 3.36, 3.22, 3.07, 2.96, 2.91, 2.91, 2.91, 2.91), (3.78, 3.63, 3.49, 3.34, 3.24, 3.14, 3.02, 2.91, 2.91, 2.91, 2.91),
                          (3.76, 3.62, 3.49, 3.41, 3.34, 3.23, 3.10, 2.96, 2.91, 2.91, 2.91), (3.76, 3.68, 3.60, 3.52, 3.43, 3.30, 3.16, 3.01, 2.91, 2.91, 2.91),
                          (3.87, 3.79, 3.71, 3.62, 3.50, 3.36, 3.21, 3.06, 2.94, 2.91, 2.91)))
LAWN_GROUND = (-12, -60, ((1.77, 1.67, 1.56, 1.47, 1.37, 1.30, 1.18, .98, .78, .67), (1.84, 1.75, 1.65, 1.56, 1.36, 1.23, 1.02, .83, .63, .48),
                          (1.77, 1.64, 1.56, 1.50, 1.42, 1.27, 1.06, .87, .66, .45), (1.82, 1.75, 1.67, 1.60, 1.50, 1.31, 1.15, 1.02, .83, .48),
                          (1.95, 1.86, 1.80, 1.73, 1.65, 1.53, 1.42, 1.21, .91, .51), (2.09, 2.00, 1.95, 1.87, 1.82, 1.73, 1.59, 1.39, .95, .53),
                          (2.22, 2.17, 2.08, 2.01, 1.93, 1.81, 1.68, 1.43, .99, .56), (2.38, 2.30, 2.21, 2.15, 2.03, 1.90, 1.77, 1.58, 1.03, .61),
                          (2.52, 2.43, 2.34, 2.23, 2.10, 1.95, 1.78, 1.52, 1.13, .63), (2.65, 2.56, 2.44, 2.30, 2.14, 1.92, 1.58, 1.25, .93, .61)))

DECK, TOP = 21.9, 22.3
FLOORS = (9.0, 12.2, 15.4, 18.6)
ROWS = [(9.7, 11.5), (12.9, 14.7), (16.1, 17.9)]       # three middle floors
LOW_ROW = (6.4, 8.2)                                   # one more floor where the ground is low
CROWN = (19.05, 21.25)                                 # taller windows at the top
BELT = 18.42                                           # brick string course under them
COURT_FLOORS = (5.8,) + FLOORS
COURT_ROWS = [(f + .65, f + 2.45) for f in COURT_FLOORS]
PARAPET = 9.5                                          # terraces over porches, arcades and shops

FIELD, BALLPARK, VARDRY, AUGUSTA = "8f5147", "7d463e", "8a4c42", "9b5f4e"      # one tone of brick for each part
BALLPARK_WEST = "864b42"
DARK_BRICK = "66393a"
OLD_BRICKS = ("6b3c3b", "a5665a", "74433f", "b07560")
SLATE, SLATE_JOINT = "5c5a62", "47454f"
CREAMY, CREAMY_SHADE = "f0e5d2", "ddcfb9"
TAN = "b39272"
NAVY, RECESS = "464d5b", "5a5e69"
BAR = "4b3d3c"
BRONZE_FRAME = "5a4b45"
RAIL = "544845"
PALE = "efe2c8"
SAND = "ddcaa6"
SHOP_TINT = "5e5248"
BLOSSOMS = ("ee8f86", "f4b2a3", "f3c456", "f7ecd8")
PANE = (.22, .48, .05, .45)                            # the part of the sash drawing without frame and curtain, for the far view


# Walls of the courts: b balconies, s dark upright slots, p plain. And how deep each side goes.
COURT = dict(zip(range(10, 28), "bpspbpspbbpspbspbp")) | dict(zip(range(32, 49), "pbbpspsbpspbsbbps")) | dict(zip(range(72, 85), "pbbpssbpsspsp"))
FOOT = {**{i: 2. for i in range(9, 29)}, **{i: .9 for i in range(31, 43)}, 43: .4, **{i: -.2 for i in range(44, 50)}, **{i: 1.9 for i in range(72, 85)}}
VARDRY_BAYS = {0: "bwwbwwbwwbwwb", 1: "wbww"}         # balcony stacks over a porch, windows
VARDRY_FIRST = (5.25, 7.35)


def ground(table, x, z):
    x0, z0, rows = table
    u, v = min(max((x - x0) / 4, 0), len(rows[0]) - 1.001), min(max((z - z0) / 4, 0), len(rows) - 1.001)
    i, j = int(u), int(v)
    u, v = u - i, v - j
    return (rows[j][i]*(1-u) + rows[j][i+1]*u) * (1-v) + (rows[j+1][i]*(1-u) + rows[j+1][i+1]*u) * v


# ---------------------------------------------------------------- walls
WIDTH = {"n": 1.0, "w": 1.95, "t": 2.9, "s": 2.3}


def spots(kinds, centres):
    return [(c - WIDTH[k] / 2, c + WIDTH[k] / 2, k) for k, c in zip(kinds, centres)]


def even(kind, count, a, b):
    step = (b - a) / count
    return spots(kind * count, [a + step * (i + .5) for i in range(count)])


def tower_pairs(a, b):
    """The narrow windows left and right of the balconies of a tower between a and b."""
    middle, half = (a + b) / 2, 1.75
    span = middle - half - a
    return spots("nn", (a + span * .29, a + span * .73)), spots("nn", (middle + half + span * .27, middle + half + span * .71))


def side_columns(a, b):
    return spots("wnw", [a + (b - a) * k for k in (.2, .5, .8)])


def court_columns(kind, width, count=None):
    """Openings of a court wall."""
    if kind == "p":
        return []
    if kind == "s":
        n = count or max(1, round(width / 3.3))
        step = width / n
        half = min(.95, step / 2 - .35)
        return [(step*(k+.5) - half, step*(k+.5) + half) for k in range(n)]
    n = count or max(1, round(width / 4.6))
    step = (width - .42) / n
    return [(step*k + .42, step*(k+1)) for k in range(n)]


def blinds(seed):
    """Room number for the ribbon glass (finish 13): there the high numbers are lit and have a blind."""
    return round(.97 - (seed - .06) * .42 if seed < .6 else .15 + (seed - .83) * 2.2, 4)


def grid(w, a, b, y, h, columns, rows, colour, rooms, kind=BRICK, back=-.2, frame=BAR, rail=.52, door=None):
    """Windows with real reveals: piers and bands share one plane and hide each other's joints.

    The lowest window of column `door` is a white glazed door that reaches down to the terrace."""
    stops = [a] + [v for c in columns for v in c[:2]] + [b]
    levels = [y] + [v for r in rows for v in r] + [h]
    for i in range(len(columns) + 1):
        left, right = stops[2*i], stops[2*i + 1]
        w.rect(left, right, y, h, 0., colour, kind)
        if i:
            w.cheek(left, y, h, back, 0., frame, -1, .85)
        if i < len(columns):
            w.cheek(right, y, h, back, 0., frame, 1, .85)
    first, last = columns[0][0], columns[-1][1]
    for j in range(len(rows) + 1):
        low, high = levels[2*j], levels[2*j + 1]
        if j == 0 and door is not None:
            w.rect(a, columns[door][0], low, high, 0., colour, kind)
            w.rect(columns[door][1], b, low, high, 0., colour, kind)
        else:
            w.rect(a, b, low, high, 0., colour, kind)
        if j:
            w.level(first, last, low, back, 0., frame, False, .7)
        if j < len(rows):
            w.level(first, last, high, back, 0., PALE if kind == BRICK else colour, True, 1.)
    for k, (left, right, shape) in enumerate(columns):
        middle = (left + right) / 2
        bars = {"n": (), "w": (middle,), "t": (left + .72, middle, right - .72), "s": (left + .52, right - .52)}[shape]
        for x in bars:
            half = .07 if shape == "s" else .05
            w.rect(x - half, x + half, y, h, back + .06, frame)
        for j, (low, high) in enumerate(rows):
            if j == 0 and k == door:
                w.glass(left, right, y + .1, high, back + .07, rooms(.7), (0, 1, 0, 1))
            elif shape == "s":
                w.glass(left, right, low, high, back, blinds(rooms(.5)), (0, 1, *rooms.rng.choice(((0, 1), (.12, 1), (0, .75), (.05, .85)))), OFFICE)
            else:
                w.glass(left, right, low, high, back, rooms(), (*((.53, .93) if shape == "n" else (.07, .93)), .05, .945))
    for low, high in rows:
        middle = low + (high - low) * rail
        w.rect(first, last, middle - .045, middle + .045, back + .05, frame)


def light_rail(w, points, y, height=1.05, spacing=.42, colour=RAIL):
    """An iron railing for the price of a few strips. Runs along the wall own the corner posts."""
    for p, q in zip(points, points[1:]):
        length = math.dist(p, q)
        ux, uz = (q[0] - p[0]) / length, (q[1] - p[1]) / length
        side = abs(ux) < abs(uz)
        facing = (1 if p[0] > 0 else -1, 0, 0) if side else (0, 0, 1)

        def strip(s0, s1, low, high, light=1.):
            a, b = (p[0] + ux*s0, p[1] + uz*s0), (p[0] + ux*s1, p[1] + uz*s1)
            w.shape(((a[0], low, a[1]), (b[0], low, b[1]), (b[0], high, b[1]), (a[0], high, a[1])), colour, METAL, light=light, facing=facing)
        strip(0, length, y + height - .085, y + height, 1.2)
        strip(0, length, y + .08, y + .135)
        count = max(1, round(length / spacing))
        for k in range(1, count) if side else range(count + 1):
            half = .04 if k in (0, count) else .023
            s = min(max(length * k / count, half), length - half)
            strip(s - half, s + half, y + (.0 if k in (0, count) else .1), y + height - .05)


def stack(w, a, b, y, h, rooms, rail=False, depth=1.45, reach=1.25):
    """A slot in the brick: a terrace at the foot, balconies above it, a glazed double door on every floor."""
    dark = mix(RECESS, NAVY, .5)
    w.rect(a, b, y, h, -depth, RECESS)
    w.cheek(a, y, h, -depth, 0., dark, 1, .82)
    w.cheek(b, y, h, -depth, 0., dark, -1, .82)
    w.level(a, b, h, -depth, 0., "a59179", False, .8)
    w.level(a, b, FLOORS[0], -depth, 0., "b3a48c")
    for i, floor in enumerate(FLOORS[:3]):
        x = (a + b) / 2 + (.25 if i % 2 else -.25)
        w.glass(x - .98, x + .98, floor + .04, floor + 2.5, -depth + .03, rooms(.45), (0, 1, 0, 1))
        if not i:
            if rail:
                w.rect(a, b, y, floor, 0., NAVY)
                light_rail(w, [(a, -.05), (b, -.05)], floor)
            continue
        w.rect(a - .06, b + .06, floor - .26, floor, reach, NAVY, light=1.08)
        w.level(a - .06, b + .06, floor - .26, -depth, reach, "a59179", False, .86)
        w.level(a - .06, b + .06, floor, -depth, reach, "a3947e")
        for side, x_ in ((-1, a - .06), (1, b + .06)):
            w.cheek(x_, floor - .26, floor, 0., reach, NAVY, side, .95)
        edge = reach - .06
        light_rail(w, [(a - .02, 0.), (a - .02, edge), (b + .02, edge), (b + .02, 0.)], floor)


def loggias(w, a, b, y, h, columns, floors, colour, rooms, depth=1.2, rails=0., high=2.72, plain=False):
    """Cream frames with deep balconies behind them. `rails` > 0 is the distance between bars; 0 gives three plain rails.

    `plain` is for the backs of the block: one wide window for each home."""
    stops = [a] + [v for c in columns for v in c] + [b]
    rows = [(f, f + high) for f in floors]
    levels = [y] + [v for r in rows for v in r] + [h]
    first, last = columns[0][0], columns[-1][1]
    for i in range(len(columns) + 1):
        left, right = stops[2*i], stops[2*i + 1]
        w.rect(left, right, y, h, 0., colour)
        if i:
            w.cheek(left, rows[0][0], h, -depth, 0., CREAMY_SHADE, -1, .92)
        if i < len(columns):
            w.cheek(right, rows[0][0], h, -depth, 0., CREAMY_SHADE, 1, .92)
    w.level(first, last, rows[0][0], -depth, 0., "c9b698", True, .95)      # above it, the ceilings are the floors
    for j in range(len(rows) + 1):
        w.rect(a, b, levels[2*j], levels[2*j + 1], 0., colour)
        if j:
            w.level(first, last, levels[2*j], -depth, 0., CREAMY_SHADE, False, .8)
    w.rect(first, last, rows[0][0], h, -depth, CREAMY_SHADE, light=.9)
    for left, right in columns:
        for k, (low, _) in enumerate(rows):
            if plain:
                x, half = (left + right) / 2, min(1.5, (right - left) / 2 - .5)
                w.glass(x - half, x + half, low + .03, low + 2.3, -depth + .03, rooms(), (0, 1, 0, 1))
            elif right - left > 3.2:
                side = -1 if k % 2 else 1
                x = (left + right) / 2 + side * (right - left) * .27
                w.glass(x - .5, x + .5, low + .03, low + 2.3, -depth + .03, rooms(), (.06, .5, .0, 1.))
                x = (left + right) / 2 - side * (right - left) * .16
                w.glass(x - .95, x + .95, low + .35, low + 2.3, -depth + .03, rooms(), (.0, 1., .0, 1.), colour="35424d")
            else:
                x = (left + right) / 2
                w.glass(x - .85, x + .85, low + .03, low + 2.35, -depth + .03, rooms(), (0, 1, 0, 1))
    for low, _ in rows:
        w.rect(first, last, low + .98, low + 1.06, -.07, RAIL, METAL, 1.15)
        w.rect(first, last, low + .1, low + .15, -.07, RAIL, METAL)
        if plain:
            continue
        if not rails:
            w.rect(first, last, low + .52, low + .57, -.07, RAIL, METAL)
            continue
        for left, right in columns:
            count = max(2, round((right - left) / rails))
            for k in range(count):
                x = left + (right - left) * (k + .5) / count
                w.rect(x - .024, x + .024, low + .1, low + 1., -.07, RAIL, METAL)


def slots(w, a, b, y, h, columns, rows, colour, rooms, panel=NAVY, back=-.22):
    """Upright dark panels with windows, let into a cream wall."""
    stops = [a] + [v for c in columns for v in c] + [b]
    top = rows[-1][1] + .25
    for i in range(len(columns) + 1):
        w.rect(stops[2*i], stops[2*i + 1], y, h, 0., colour)
    for left, right in columns:
        w.rect(left, right, top, h, 0., colour)
        w.level(left, right, top, back, 0., colour, False, .7)
        w.cheek(left, y, top, back, 0., colour, 1, .8)
        w.cheek(right, y, top, back, 0., colour, -1, .8)
        w.rect(left, right, y, top, back, panel)
        for low, high in rows:
            w.glass(left + .1, right - .1, low, high, back + .03, rooms(), (.52, .93, .04, .96) if right - left < 1.5 else (0, 1, 0, 1))


def pendant(w, x, y, z, drop=.7):
    """A cone-shaped lamp on a cord."""
    px, pz = w.plan(x, z)
    w.rect(x - .015, x + .015, y - drop, y, z, BAR)
    w.mesh.lathe(px, pz, [(.21, y - drop - .3, 1.), (.08, y - drop, 1.)], "ffdf9a", 5, smooth=False, kind=LAMP)


def arcade(w, a, b, y, h, openings, colour, rooms, floor, crown=6.6, out=0., over=(0., 0.), depth=2., lamps=True):
    """Brick piers with a walk behind them, glazed rooms and lamps inside. `out` > 0 gives it a terrace with a parapet."""
    pier = (b - a) / (openings * 3.3 + 1)
    step = (b - a - pier) / openings
    stops = [(a + step*i + pier, a + step*(i+1)) for i in range(openings)]
    edges = [a - over[0]] + [v for s in stops for v in s] + [b + over[1]]
    for i in range(openings + 1):
        left, right = edges[2*i], edges[2*i + 1]
        w.rect(left, right, y, crown, out, colour, BRICK)
        if i: w.cheek(left, y, crown, -.6 if i < openings else -depth, out, colour, -1, .8, BRICK)
        if i < openings: w.cheek(right, y, crown, -.6 if i else -depth, out, colour, 1, .8, BRICK)
    w.rect(edges[0], edges[-1], crown, h, out, colour, BRICK)
    left, right = edges[1], edges[-2]
    w.level(left, right, crown, -depth, out, "b8895c", False, .95)
    w.level(left, right, floor, -depth, out, "cdb797", True, .9)
    w.rect(left, right, floor, crown, -depth, mix(colour, "3b2f30", .35), BRICK, .9)
    for p, q in stops:
        w.glass(p - .1, q + .1, floor + .1, crown - .55, -depth + .04, rooms(1.), (.25, .75, .0, 1.), SHOP, SHOP_TINT)
        if lamps:
            pendant(w, (p + q) / 2, crown, -.75, .35)
    if out:
        w.cheek(edges[0], y, h, 0., out, colour, -1, .88, BRICK)
        w.cheek(edges[-1], y, h, 0., out, colour, 1, .88, BRICK)
        w.slab(edges[0] - .06, edges[-1] + .06, h, h + .16, -.05, out + .08, BAR, METAL, "ftblr")
    else:
        w.slab(a, b, h - .62, h - .4, 0., .06, DARK_BRICK, BRICK, "fb")


def canopy(w, a, b, y, reach=1.5, start=0., rods=2, thick=.2, spacing=.8):
    """A flat metal canopy with a ribbed pale top, hung on rods."""
    w.slab(a, b, y - thick, y, start, start + reach, BAR, METAL, "fblr", 1.05)
    w.level(a + .06, b - .06, y + .005, start, start + reach - .05, "d8cfbd", True, 1.05)
    ribs = max(2, round((b - a) / spacing))
    for i in range(ribs):
        x = a + (b - a) * (i + .5) / ribs
        w.level(x - .06, x + .06, y + .03, start, start + reach - .06, CREAM)
    for i in range(rods):
        x = a + (b - a) * (i + .5) / rods
        w.shape(((x - .028, y, start + reach - .25), (x + .028, y, start + reach - .25), (x + .028, y + 1.1, start), (x - .028, y + 1.1, start)),
                "c9bba4", METAL, facing=(0, 1, 1))


def string(w, a, b, y, tone=DARK_BRICK, h=.17, out=.055, faces="fb"):
    w.slab(a, b, y, y + h, 0., out, tone, BRICK, faces)


# ---------------------------------------------------------------- parts of the block
class Block:
    def __init__(self, low=False):
        self.m = Model(low)
        self.rooms = Rooms(408)
        self.rng = random.Random(1911)

    def wall(self, i):
        return Wall(self.m, RING[(i + 1) % 86], RING[i % 86])

    def plain(self, i, foot, colour, kind=PAINT, light=1.):
        w = self.wall(i)
        w.rect(0, w.width, foot, 22.1, 0., colour, kind, light)

    def tower(self, w, a, b, tone, base=9., rail=False):
        """Street front: narrow pairs left and right of a balcony stack, tall windows on top."""
        rooms, middle, half = self.rooms, (a + b) / 2, 1.75
        pairs = tower_pairs(a, b)
        for left, right, pair in ((a, middle - half, pairs[0]), (middle + half, b, pairs[1])):
            grid(w, left, right, base, 11.75, spots("w", ((left + right) / 2,)), ROWS[:1], tone, rooms)
            grid(w, left, right, 11.75, BELT, pair, ROWS[1:], tone, rooms)
            string(w, left, right, 11.68, h=.12, faces="f")
        stack(w, middle - half, middle + half, base, BELT - .35, rooms, rail)
        w.rect(middle - half, middle + half, BELT - .35, BELT, 0., tone, BRICK)
        grid(w, a, b, BELT, 22.1, pairs[0] + spots("t", (middle,)) + pairs[1], [CROWN], tone, rooms)
        string(w, a, b, BELT - .02, faces="f")

    def homely(self, w, a, b, floor, what, tone=0, reach=1.19):
        """What people keep on a balcony: a tall plant, a flower box on the rail, a blanket airing over it."""
        if what == "plant":
            x, z = w.plan(a + .45, reach - .5)
            self.m.bush(x, floor, z, .4, 1.65, (LEAF, "7d9450", LEAF_DARK)[tone % 3], 5, phase=tone)
        elif what == "box":
            w.window_box(b - 1.75, b - .25, floor + .98, reach, self.rng, BLOSSOMS[tone % 2:])
        else:
            cloth, stripe = (("d98b70", "f3e3c1"), ("6d9a98", "f3e3c1"), ("e2b565", "8a5a48"))[tone % 3]
            x = b - 1.3 if tone % 2 else a + .4
            w.rect(x, x + .9, floor + .28, floor + 1.09, reach + .05, cloth, light=(.95, 1.08))
            w.level(x, x + .9, floor + 1.09, reach - .06, reach + .05, cloth)
            for k in (0, 1):
                w.rect(x, x + .9, floor + .38 + k * .2, floor + .47 + k * .2, reach + .065, stripe)

    def side(self, w, a, b, tone, base=8.9, terrace=True):
        """Side of a tower: wide, narrow, wide; five tall windows on top. A door with a canopy opens on the terrace."""
        rooms, span = self.rooms, b - a
        grid(w, a, b, base, BELT, side_columns(a, b), ROWS if terrace else [LOW_ROW] + ROWS, tone, rooms, door=1 if terrace else None)
        grid(w, a, b, BELT, 22.1, even("n", 5, a + .3, b - .3), [CROWN], tone, rooms)
        string(w, a, b, BELT - .02, faces="f")
        if terrace:
            canopy(w, a + span*.5 - 1.1, a + span*.5 + 1.1, 12.05, 1.1, 0., 2, .14, .55)
            w.window_box(a + span * .08, a + span * .34, PARAPET + .16, -.04, self.rng, BLOSSOMS, box=False)

    # ---- Field Street -------------------------------------------------
    def slate(self):
        """The dark corner, number 366: triple windows, a glazed ground floor, one long canopy."""
        rooms = self.rooms
        for i in (3, 4):
            w = self.wall(i)
            columns = even("s", 3, .35, w.width - .35)
            grid(w, 0, w.width, 8.1, 22.1, columns, [(f + .55, f + 2.75) for f in FLOORS], SLATE, rooms, PAINT, -.2, BRONZE_FRAME, .3)
            for x in ((columns[0][1] + columns[1][0]) / 2, (columns[1][1] + columns[2][0]) / 2):
                w.rect(x - .02, x + .02, 8.4, 22., .015, SLATE_JOINT)
            for f in FLOORS[1:]:
                w.rect(0, w.width, f - .02, f + .02, .015, SLATE_JOINT)
            # Glazed ground floor between slate piers.
            bays = [(.55, 2.95), (3.45, w.width - 3.45), (w.width - 2.95, w.width - .55)]
            edges = [0] + [v for bay in bays for v in bay] + [w.width]
            for k in range(4):
                left, right = edges[2*k], edges[2*k + 1]
                w.rect(left, right, 3.0, 8.1, 0., SLATE)
                if k: w.cheek(left, 3., 7.5, -.3, 0., SLATE, -1)
                if k < 3: w.cheek(right, 3., 7.5, -.3, 0., SLATE, 1)
            w.rect(0, w.width, 7.45, 8.1, 0., SLATE)
            for left, right in bays:
                w.rect(left, right, 3., 4.45, -.24, SLATE_JOINT)
                w.glass(left, right, 4.4, 7.45, -.28, rooms(1.), (0, 1, 0, 1), SHOP, SHOP_TINT)
            canopy(w, 0 if i == 3 else -.02, w.width + (1.5 if i == 3 else 0.), 7.74, 1.5, rods=3, thick=.32)
        self.wall(4).lettering("366", 1.5, 7.475, 1.515, .7, .22, "f6ead0", weight=700)
        self.plain(2, 3., SLATE)

    def entrance(self):
        """Tower one: the way in. Brick porch with the name, timber ceiling, lanterns, a bench with a cat."""
        m, rooms = self.m, self.rooms
        w = self.wall(6)
        width = w.width
        self.tower(w, 0, width, FIELD)
        for floor, what, tone in ((FLOORS[1], "blanket", 0), (FLOORS[1], "plant", 1), (FLOORS[2], "box", 0)):
            self.homely(w, width / 2 - 1.75, width / 2 + 1.75, floor, what, tone)
        a, b = 3.55, width - 3.55
        floor, crown, face = 4.18, 7.35, .26
        # Brick around the porch, with a terrace on top.
        for left, right, side in ((a - .1, a + .85, 1), (b - .85, b + .1, -1)):
            w.rect(left, right, 2.8, crown, face, FIELD, BRICK)
            w.cheek(left if side > 0 else right, 2.8, PARAPET, 0., face, FIELD, -side, .88, BRICK)
            w.cheek(right if side > 0 else left, 2.8, crown, -2.3, face, FIELD, side, .84, BRICK)
            w.odd_bricks(WORLD, self.rng, left, right, 4.2, crown, [], OLD_BRICKS, 11, face + .006)
        w.rect(a - .1, b + .1, crown, PARAPET, face, FIELD, BRICK)
        w.slab(a - .2, b + .2, PARAPET, PARAPET + .17, -.1, face + .1, BAR, METAL, "ftblr")
        string(w, a - .1, b + .1, 7.42, h=.2, out=face + .06, faces="ftb")
        door = width / 2
        w.odd_bricks(WORLD, self.rng, a - .1, b + .1, 7.7, PARAPET, [Hole(door - 2., door + 2., 7.7, 9.2)], OLD_BRICKS, 9, face + .006)
        w.lettering(".408", door, 8.52, face + .03, 1.72, .58, "fbe9c4", NEON, 760, 18)
        w.lettering("JACKSON", door, 7.86, face + .03, 3.7, .5, "fbe9c4", NEON, 760, 18)
        inner = (a + .85, b - .85)
        w.level(*inner, crown, -2.3, face, "c08a55", False, 1.12)
        for k in range(4):
            z = -2.0 + k * .55
            w.level(*inner, crown - .012, z, z + .05, "8a5c3c", False, 1.)
        w.level(*inner, floor, -2.3, face, "d9c3a0")
        w.rect(*inner, floor - 1.2, floor, face, "b79c7f", light=.8)
        w.rect(*inner, floor, crown, -2.3, "c9a077")
        w.rect(door - 1.62, door + 1.62, floor, 6.95, -2.27, BAR)
        for left, right, u in ((door - 1.55, door - .86, (.02, .22)), (door - .8, door - .04, (.26, .49)), (door + .04, door + .8, (.51, .74)), (door + .86, door + 1.55, (.78, .98))):
            w.glass(left, right, floor + .12, 6.85, -2.24, rooms(1.), (*u, .02, .98), SHOP, "8a6a4a")
        for x in (door - .12, door + .12):
            w.rect(x - .02, x + .02, floor + .95, floor + 1.55, -2.2, GILT, METAL)
        w.level(door - 1., door + 1., floor + .012, -2.1, -.9, "8a4a3d")
        for x in (inner[0] - .42, inner[1] + .42):
            w.sconce(x, 5.75, face, 1.35)
        for x in (door - 1.9, door + 1.9):
            px, pz = w.plan(x, -1.95)
            m.pot(px, floor, pz, .26, .5, "4f6f70", LEAF_DARK, (.38, 1.05), 6, phase=x)
        for k in (-1, 0, 1):
            pendant(w, door + k * 1.45, crown, -1.1, .12)
        # Bench and cat.
        x = inner[0] + .62
        w.slab(x - .28, x + .28, floor + .38, floor + .46, -1.75, -.25, WOOD, faces="ftlrb")
        w.slab(x - .3, x - .22, floor + .46, floor + .92, -1.75, -.25, WOOD, faces="fklrt")
        for z in (-1.6, -.45):
            w.slab(x - .24, x + .24, floor, floor + .38, z, z + .08, BAR, METAL, "fklr")
        self.cat(w, x + .03, floor + .46, -.7)
        # Shop windows left and right, dark boards and small canopies above them, flowers on the sills.
        for left, right in ((0., a - .1), (b + .1, width)):
            w.rect(left, right, 2.8, 4.62, 0., FIELD, BRICK, .92)
            w.rect(left, left + .5, 4.6, 9.0, 0., FIELD, BRICK)
            w.rect(right - .5, right, 4.6, 9.0, 0., FIELD, BRICK)
            p, q = left + .5, right - .5
            w.cheek(p, 4.6, 8.8, -.22, 0., BAR, 1)
            w.cheek(q, 4.6, 8.8, -.22, 0., BAR, -1)
            w.level(p, q, 4.62, -.22, .05, PALE)
            w.glass(p, q, 4.62, 7.15, -.22, rooms(1.), (0, 1, 0, 1), SHOP, SHOP_TINT)
            self.boards(w, p, q, 7.1, 8.8, -.14)
            w.slab(left, right, 8.8, 9.0, -.1, .14, BAR, METAL, "ftb")
            canopy(w, p - .1, q + .1, 7.3, 1.15, -.14, 2)
            w.window_box(p + .15, q - .15, 4.72, .02, self.rng, BLOSSOMS)

    def boards(self, w, a, b, y, h, z):
        """Dark weatherboarding above a shop window."""
        w.rect(a, b, y, h, z, "655a56")
        count = round((h - y) / .42)
        for k in range(1, count):
            level = y + (h - y) * k / count
            w.rect(a, b, level - .022, level + .022, z + .01, "4b4140")

    def cat(self, w, x, y, z):
        """Asleep in the evening sun, as every evening."""
        m = self.m
        fur, dark = "e7b27a", "c98a52"
        px, pz = w.plan(x, z)
        turn = math.atan2(w.dz, w.dx) + math.pi / 2
        m.lathe(px, pz, [(.1, y, .7), (.155, y + .07, .95), (.13, y + .17, 1.08), (0., y + .22, 1.12)], fur, 8, squash=(1.55, 1.), turn=turn)
        hx, hz = w.plan(x + .05, z + .22)
        m.lathe(hx, hz, [(.05, y + .02, .8), (.088, y + .09, 1.), (.07, y + .16, 1.08), (0., y + .19, 1.12)], fur, 7)
        for side in (-1, 1):
            w.shape(((x + .05 + side*.075, y + .14, z + .2), (x + .05 + side*.02, y + .175, z + .2), (x + .05 + side*.06, y + .245, z + .2)), dark, facing=(0, 0, 1))
        for k in range(3):
            w.level(x - .1, x + .12, y + .2 - .02 * abs(k - 1), z - .16 + k * .09, z - .12 + k * .09, dark, True, 1.)
        w.level(x + .1, x + .16, y + .02, z - .2, z + .22, dark, True, 1.1)

    def ballpark_tower(self):
        """Tower two, across from the gate of the ballpark: two balcony stacks, each over a brick bay, with shops between them."""
        rooms = self.rooms
        w = self.wall(29)
        width, half, out = w.width, w.width / 2, .24
        self.tower(w, 0, half, BALLPARK, 8.6)
        self.tower(w, half, width, BALLPARK_WEST, 8.6)
        for middle, floor, what, tone in ((half / 2, FLOORS[1], "box", 1), (half / 2, FLOORS[2], "blanket", 1), (half * 1.5, FLOORS[1], "blanket", 2), (half * 1.5, FLOORS[2], "plant", 0)):
            self.homely(w, middle - 1.75, middle + 1.75, floor, what, tone)
        bays = ((0, 2.45, "arch", 2.1), (2.45, 4.35, "board", 2.6), (4.35, 8.47, "brick", 2.75), (8.47, 12.75, "board", 3.05), (12.75, 17.18, "board", 3.2),
                (17.18, 21.3, "brick", 3.35), (21.3, 23.2, "board", 3.5), (23.2, width, "arch", 3.0))
        for k, (left, right, kind, sill) in enumerate(bays):
            tone = BALLPARK if k < 4 else BALLPARK_WEST
            if kind == "arch":
                # The arcades of both courts turn around the corner here.
                p, q = (left + .9, right - .35) if k == 0 else (left + .35, right - .9)
                w.rect(left, p, 1., PARAPET, out, tone, BRICK)
                w.rect(q, right, 1., PARAPET, out, tone, BRICK)
                w.rect(p, q, 6.6, PARAPET, out, tone, BRICK)
                w.cheek(p, 1., 6.6, -2., out, tone, 1, .8, BRICK)
                w.cheek(q, 1., 6.6, -2., out, tone, -1, .8, BRICK)
                w.cheek(right if k == 0 else left, 1., PARAPET, 0., out, tone, 1 if k == 0 else -1, .88, BRICK)
                w.level(p, q, 6.6, -2., out, "b8895c", False, .95)
                w.level(p, q, sill, -2., out, "cdb797", True, .9)
                w.glass(p, q, sill, 6.6, -1.98, rooms(1.), (.25, .75, 0, 1), SHOP, SHOP_TINT)
                w.slab(left - (.06 if k else .3), right + (.3 if k else .06), PARAPET, PARAPET + .16, -.05, out + .08, BAR, METAL, "ftb" + ("l" if k else "r"))
                continue
            if kind == "brick":
                w.rect(left, left + .75, 1., PARAPET, out, tone, BRICK)
                w.rect(right - .75, right, 1., PARAPET, out, tone, BRICK)
                w.rect(left, right, 6.55, PARAPET, out, tone, BRICK)
                w.rect(left, right, 1., sill, out - .06, tone, BRICK, .95)
                w.cheek(left, 1., PARAPET, 0., out, tone, -1, .88, BRICK)
                w.cheek(right, 1., PARAPET, 0., out, tone, 1, .88, BRICK)
                w.cheek(left + .75, sill, 6.55, -.1, out, tone, 1, .8, BRICK)
                w.cheek(right - .75, sill, 6.55, -.1, out, tone, -1, .8, BRICK)
                w.level(left + .75, right - .75, 6.55, -.1, out, tone, False, .62)
                w.level(left + .75, right - .75, sill, -.1, out + .06, PALE)
                w.slab(left - .08, right + .08, PARAPET, PARAPET + .16, -.05, out + .1, BAR, METAL, "ftblr")
                string(w, left, right, 6.62, h=.2, out=out + .06)
                w.glass(left + .75, right - .75, sill, 6.55, -.1, rooms(1.), (0, 1, 0, 1), SHOP, SHOP_TINT)
                for x in (left + .37, right - .37):
                    w.sconce(x, 4.9, out, 1.25, bracket=False)
                w.window_box(left + .95, right - .95, sill + .1, out - .04, self.rng, BLOSSOMS)
                continue
            w.rect(left, right, 1., sill, 0., tone, BRICK, .95)
            self.boards(w, left, right, 6.3, 8.6, 0.)
            w.level(left, right, sill, -.18, .05, PALE)
            w.cheek(left, sill, 6.3, -.18, 0., BAR, 1)
            w.cheek(right, sill, 6.3, -.18, 0., BAR, -1)
            w.glass(left, right, sill, 6.3, -.18, rooms(1.), (.25, .75, 0, 1) if right - left < 3 else (0, 1, 0, 1), SHOP, SHOP_TINT)
            w.slab(left, right, 8.6, 8.76, 0., .16, BAR, METAL, "ftb")
            if right - left < 3:
                canopy(w, left + .1, right - .1, 6.45, 1.3, 0., 2)
        # One long canopy over the wide shop, with a pier and a box of flowers under it.
        canopy(w, 8.7, 16.95, 6.45, 1.4, 0., 3)
        w.slab(12.6, 12.9, 1., 6.3, -.18, .1, BAR, METAL, "flr")
        w.window_box(9.3, 11.7, 3.5, .03, self.rng, BLOSSOMS[1:])

    def field_street(self):
        self.slate()
        self.plain(5, 2.8, FIELD, BRICK, .97)
        self.entrance()
        w = self.wall(7)
        self.side(w, 0, w.width, FIELD)
        arcade(w, 0, w.width, 2.4, PARAPET, 3, FIELD, self.rooms, 3.85, out=.26)
        self.ballpark_tower()
        w = self.wall(28)          # brick near the street, cream further in
        self.side(w, 0, 10.2, BALLPARK_WEST, 8.6)
        arcade(w, 0, 10.2, 1.6, PARAPET, 3, BALLPARK_WEST, self.rooms, 3.0, out=.26, over=(.24, 0.))
        w = self.wall(30)
        self.side(w, 0, w.width, BALLPARK, 8.6)
        arcade(w, 0, w.width, 1., PARAPET, 3, BALLPARK, self.rooms, 2.15, out=.26, over=(0., .24))
        # Tower three at the lower end of the street has one more floor.
        w = self.wall(51)
        self.tower(w, 0, w.width, AUGUSTA, 8.9, True)
        grid(w, 0, w.width, 5.7, 8.9, even("w", 4, 0, w.width), [LOW_ROW], AUGUSTA, self.rooms)
        string(w, 0, w.width, 8.8, faces="ftb")
        arcade(w, 0, w.width, -1., 5.7, 4, AUGUSTA, self.rooms, .95, 4.75)
        for i, tone, foot, floor in ((53, mix(AUGUSTA, VARDRY, .3), -1.2, .4), (50, AUGUSTA, 0., 1.15)):
            w = self.wall(i)
            self.side(w, 0, w.width, tone, 5.7, False)
            arcade(w, 0, w.width, foot, 5.7, 3, tone, self.rooms, floor, 4.75, lamps=False)
        self.plain(52, -1., AUGUSTA, BRICK, .95)

    # ---- Vardry Street ------------------------------------------------
    def vardry_places(self, i):
        w, pattern = self.wall(i), VARDRY_BAYS[i]
        sizes = {"b": 3.5, "w": (w.width - .8 - 3.5 * pattern.count("b")) / pattern.count("w")}
        x, places = .4, []
        for k in pattern:
            places.append((k, x, x + sizes[k]))
            x += sizes[k]
        return w, places

    def vardry(self):
        """The long quiet side: balcony stacks over brick porches, double windows between them."""
        rooms = self.rooms
        for i in (0, 1):
            w, places = self.vardry_places(i)
            groups, start = [], 0.
            for k, left, right in places:
                if k == "b":
                    if left > start + .5:
                        groups.append((start, left))
                    start = right
            if start < w.width - .5:
                groups.append((start, w.width))
            for n, (left, right) in enumerate(groups):
                inside = [(p + q) / 2 for k, p, q in places if k == "w" and p >= left - .5 and q <= right + .5]
                tone = mix(VARDRY, (FIELD, DARK_BRICK, AUGUSTA)[(n + i) % 3], (.5, .2, .5)[(n + i) % 3])
                grid(w, left, right, 2.2, BELT, spots("w" * len(inside), inside), [VARDRY_FIRST] + ROWS, tone, rooms)
            if places[0][0] == "b":
                w.rect(0, .4, 2.2, BELT, 0., VARDRY, BRICK)
            if places[-1][0] == "b":
                w.rect(w.width - .4, w.width, 2.2, BELT, 0., VARDRY, BRICK)
            crown = []
            for k, left, right in places:
                c = (left + right) / 2
                crown += spots("t", (c,)) if k == "b" else spots("nn", (c - .78, c + .78))
            grid(w, 0, w.width, BELT, 22.1, crown, [CROWN], VARDRY, rooms)
            string(w, 0, w.width, BELT - .02, faces="f")
            for k, left, right in places:
                if k == "b":
                    self.porch(w, left, right, VARDRY)
            for (k, _, right), (n, _, _) in zip(places, places[1:]):
                if k == n == "w" and i == 0:
                    w.slab(right - .06, right + .06, 3.4, 21.6, 0., .1, BAR, METAL, "flr")
        w = self.wall(85)
        grid(w, 0, w.width, 2.2, 22.1, even("w", 2, .3, w.width - .3), [VARDRY_FIRST] + ROWS + [CROWN], VARDRY, rooms)
        string(w, 0, w.width, BELT - .02, faces="f")

    def porch(self, w, a, b, tone):
        """A brick doorway one flight below the balconies, with a lantern, a painted door and two shrubs."""
        m, rooms, face = self.m, self.rooms, .26
        stack(w, a, b, 8.9, BELT - .3, rooms)
        w.rect(a, b, BELT - .3, BELT, 0., tone, BRICK)
        w.rect(a - .05, b + .05, 7.0, PARAPET, face, tone, BRICK)
        w.slab(a - .14, b + .14, PARAPET, PARAPET + .16, -.1, face + .1, BAR, METAL, "ftblr")
        string(w, a - .05, b + .05, 7.06, h=.2, out=face + .05)
        for left, right, side in ((a - .05, a + .7, 1), (b - .7, b + .05, -1)):
            w.rect(left, right, 2.2, 7.0, face, tone, BRICK)
            w.cheek(left if side > 0 else right, 2.2, PARAPET, 0., face, tone, -side, .88, BRICK)
            w.cheek(right if side > 0 else left, 2.2, 7.0, -1.7, face, tone, side, .82, BRICK)
        p, q, floor = a + .7, b - .7, 4.35
        w.rect(p, q, floor, 7.0, -1.7, "d8c3a0")
        w.level(p, q, 7.0, -1.7, .1, "b8895c", False, 1.)
        w.level(p, q, floor, -1.7, face, "cdb797")
        w.rect(p, q, 2.2, floor, face, "b79c7f", light=.85)
        door, k = p + .72, int(w.point(a, 0, 0)[0] * 3 + 700)
        w.rect(door - .52, door + .52, floor, 6.6, -1.67, CREAMY)
        w.rect(door - .42, door + .42, floor + .05, 6.5, -1.65, ("5f8580", "a65d46", "d0a350", "5b6f8c")[k % 4])
        w.glass(door + .62, q - .08, floor + .5, 6.5, -1.66, rooms(.8), (.0, .5, 0., 1.))
        pendant(w, (p + q) / 2, 7., -.7, .1)
        self.homely(w, a, b, FLOORS[1 + k % 2], "plant" if k % 3 == 1 else "blanket", k)
        w.sconce(b - .33, 5.4, face, 1.1, bracket=False)
        beside = a - .8 if k % 2 else b + .75
        x, z = w.plan(beside, .55)
        soil = 4.1 - (.5 * beside / w.width if w.width > 40 else 0.)
        m.bush(x, soil - .12, z, .72, 1.45 if k % 2 else 1.15, (LEAF, "7d9450", LEAF_DARK)[k % 3], 5, phase=k * .3)
        m.flowers(BLOSSOMS[k % 3:], self.rng, 5, .09)

    # ---- the courts ---------------------------------------------------
    def base(self, w, a, b, foot, top=5.55):
        """The courts stand on a low tan brick wall with a pale coping."""
        w.rect(a, b, foot, top, .0, TAN, BRICK, (.86, 1.))
        w.slab(a, b, top, top + .14, 0., .09, PALE, faces="fb" if b - a > 1.5 else "f")

    def court(self, i, tone=CREAMY, rails=0., count=None, y=5.69, plain=False):
        """One wall of a court."""
        w, kind, foot = self.wall(i), COURT[i], FOOT[i]
        width = w.width
        self.base(w, 0, width, foot)
        if kind == "p":
            w.rect(0, width, y, 22.1, 0., tone)
        elif kind == "s":
            slots(w, 0, width, y, 22.1, court_columns(kind, width, count), COURT_ROWS, tone, self.rooms)
        else:
            loggias(w, 0, width, y, 22.1, court_columns(kind, width, count), COURT_FLOORS, tone, self.rooms, min(1.2, width * .36), rails, plain=plain)
        return w

    def courts(self):
        rooms = self.rooms
        # Pool court, clockwise from tower one.
        self.plain(8, 2.6, NAVY)
        w = self.wall(9)
        self.base(w, 0, w.width, 2.4)
        loggias(w, 5.2, w.width, 5.69, 22.1, [(5.6, 8.2), (8.6, 11.0)], COURT_FLOORS, CREAMY, rooms)
        slots(w, 0, 5.2, 5.69, 22.1, [(.55, 2.2), (3.0, 4.65)], COURT_ROWS, CREAMY, rooms)
        for i in range(10, 28):
            self.court(i)
        w = self.wall(28)
        self.base(w, 10.2, w.width, 1.9)
        slots(w, 10.2, 13.3, 5.69, 22.1, [(10.9, 12.6)], COURT_ROWS, CREAMY, rooms)
        loggias(w, 13.3, w.width, 5.69, 22.1, [(13.7, 17.8), (18.2, w.width - .42)], COURT_FLOORS, CREAMY, rooms)
        for i, x, r, tall in ((18, 1.7, .85, 2.3), (18, 3.2, .95, 1.4), (14, 2.0, .85, 1.7)):
            px, pz = self.wall(i).plan(x, .85)
            self.m.bush(px, ground(POOL_GROUND, px, pz) - .15, pz, r, tall, LEAF if tall > 2 else LEAF_DARK, 5, phase=x)
        # Lawn court between towers two and three.
        self.plain(31, 1.2, NAVY)
        for i in (*range(32, 43), *range(44, 49)):
            self.court(i)
        self.plain(49, 0., NAVY)
        w = self.court(43, rails=.78, count=4)
        step = (w.width - .42) / 4
        for k in (1, 3):
            x = step * k + .21
            w.slab(x - .07, x + .07, 5.7, 21.8, 0., .12, BAR, METAL, "flr")

    # ---- Augusta Street, the garage and the south wing ------------------
    def augusta(self):
        rooms = self.rooms
        w = self.wall(54)
        self.side(w, 0, w.width, AUGUSTA, 5.7, False)
        arcade(w, 0, w.width, -1.4, 5.7, 3, AUGUSTA, rooms, .15, 4.6, lamps=False)
        self.plain(55, -1.4, AUGUSTA, BRICK, .95)
        w = self.wall(56)
        # Brick, a cream middle with balconies, brick again.
        for a, b in ((0, 6.6), (16., w.width)):
            grid(w, a, b, -1.4, 22.1, even("w", 2, a + .3, b - .3), [(1.7, 3.9), LOW_ROW] + ROWS + [CROWN], VARDRY, rooms)
            string(w, a, b, BELT - .02, faces="f")
        w.rect(6.6, 16., -1.4, 5.55, 0., TAN, BRICK, (.85, 1.))
        w.slab(6.6, 16., 5.55, 5.69, 0., .09, PALE, faces="fb")
        loggias(w, 6.6, 16., 5.69, 22.1, [(7.0, 11.1), (11.5, 15.6)], COURT_FLOORS, CREAMY, rooms, plain=True)
        self.brick_wall(57, 3, -1.4, VARDRY, 1.5)
        self.plain(58, -1.4, VARDRY, BRICK, .95)
        self.garage()
        # South wing towards Vardry Street.
        self.plain(61, -1.2, AUGUSTA, BRICK, .95)
        w = self.wall(62)
        third = w.width / 3
        for k in range(3):
            a, b = third * k, third * (k + 1)
            if k == 1:
                w.rect(a, b, -1.2, 5.55, 0., TAN, BRICK, (.85, 1.))
                w.slab(a, b, 5.55, 5.69, 0., .09, PALE, faces="fb")
                loggias(w, a, b, 5.69, 22.1, [(a + .42, a + 5.4), (a + 5.82, b - .42)], COURT_FLOORS, CREAMY, rooms, plain=True)
            else:
                grid(w, a, b, -1.2, 22.1, even("w", 3, a + .3, b - .3), [(1.7, 3.9), LOW_ROW] + ROWS + [CROWN], AUGUSTA, rooms)
                string(w, a, b, BELT - .02, faces="f")
        for i, count, sill in ((63, 1, 2.6), (65, 2, 2.6), (67, 3, 2.7), (68, 3, 2.8), (70, 4, 2.8)):
            self.brick_wall(i, count, -.4, AUGUSTA if i < 68 else VARDRY, sill)
        for i in (64, 66, 69):
            self.plain(i, -.4, AUGUSTA, BRICK, .95)
        w = self.wall(71)
        for k, (a, b) in enumerate(((0, 9.0), (9.0, 19.1), (19.1, w.width))):
            if k == 1:
                self.base(w, a, b, .6)
                loggias(w, a, b, 5.69, 22.1, [(a + .42, a + 4.85), (a + 5.25, b - .42)], COURT_FLOORS, CREAMY, rooms, plain=True)
            else:
                grid(w, a, b, .6, 22.1, even("w", 3, a + .3, b - .3), [LOW_ROW] + ROWS + [CROWN], VARDRY, rooms)
                string(w, a, b, BELT - .02, faces="f")
        for i in range(72, 85):
            self.court(i, plain=True)

    def brick_wall(self, i, count, foot, tone, sill):
        """A plain side with a row of windows on every floor, down to the street."""
        w = self.wall(i)
        grid(w, 0, w.width, foot, 22.1, even("w", count, .2, w.width - .2), [(sill, sill + 2.1), LOW_ROW] + ROWS + [CROWN], tone, self.rooms)
        string(w, 0, w.width, BELT - .02, faces="f")
        string(w, 0, w.width, sill - .75, h=.2, out=.07, faces="ft")

    def garage(self):
        """Open decks behind brick piers, and the neighbours' cars on top."""
        m, w = self.m, self.wall(60)
        width, back = w.width, -3.2
        tone = mix(AUGUSTA, TAN, .45)
        count, pier = 5, .9
        step = (width - pier) / count
        openings = [(step*k + pier, step*(k+1)) for k in range(count)]
        stops = [0] + [v for o in openings for v in o] + [width]
        for i in range(count + 1):
            w.rect(stops[2*i], stops[2*i+1], -1.3, 19.2, .0, tone, BRICK)
            if i: w.cheek(stops[2*i], 1., 18., -.5, 0., tone, -1, .8, BRICK)
            if i < count: w.cheek(stops[2*i+1], 1., 18., -.5, 0., tone, 1, .8, BRICK)
        levels = [(-1.3, 1.9), (4.6, 6.0), (8.4, 9.6), (11.9, 13.1), (15.4, 16.6), (18.4, 19.2)]
        p, q = openings[3]                                 # the way in
        for low, high in levels:
            if low < 0:
                for left, right in ((0, p), (q, width)):
                    w.rect(left, right, low, high, 0., tone, BRICK, .93)
                    w.level(left, right, high, back, 0., "9a8c7c", True, .7)
                continue
            w.rect(0, width, low, high, -.05, PALE, light=.93)
            w.level(pier, width - pier, low, back, -.05, "8d7f72", False, .7)
            if high < 19: w.level(pier, width - pier, high, back, -.05, "9a8c7c", True, .7)
        w.shape(((p, -.3, .1), (q, -.3, .1), (q, 1., back), (p, 1., back)), "9a8c7c", light=(.95, .95, .6, .6), facing=(0, 1, .3))
        for x, side in ((p, 1), (q, -1)):
            w.cheek(x, -1.3, 1.9, back, 0., tone, side, .75, BRICK)
        w.slab(p + .2, q - .2, 3.75, 3.97, -.02, .12, "e2b565", faces="fblr")
        w.slab(0, width, 19.2, 19.34, -.3, .06, BAR, METAL, "ftbk")
        w.rect(pier, width - pier, 1., 18.5, back, "57504f", light=.7)
        for _, high in levels[:-1]:
            w.rect(pier + 1., width - pier - 1., high + 2.05, high + 2.15, back + .1, "ffdf9a", LAMP)
        for k, x in enumerate((4.2, 11.6, 15.9, 26.2, 33.0)):
            self.car(w, x, levels[(k * 2 + 1) % 5][1] - .75, -1.9, ("c9694f", "7e9c8c", "e2b565", "efe5d2", "5b7d95")[k], True)
        # Upper deck.
        a, b, c, d = GARAGE
        half = lambda p, q: ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
        e, f = half(a, d), half(b, c)
        m.deck([a, e, f, b], 17.85, "b5a48d")
        m.deck([e, d, c, f], 18.35, "b5a48d")
        lane = Wall(m, f, e)
        lane.rect(0, lane.width, 17.85, 18.35, 0., "a39079", light=.8)
        # North of the opening a strip only half a metre wide stays as low as the deck.
        north = self.wall(59)
        corner = north.plan(north.width, -.5)
        north.rect(0, north.width, -1.4, 19.2, 0., VARDRY, BRICK, .95)
        north.slab(-.06, north.width, 19.2, 19.34, -.55, .06, BAR, METAL, "ft")
        Wall(m, corner, a).rect(0, math.dist(corner, a), 17.8, 19.2, 0., CREAMY_SHADE, light=.94)
        Wall(m, corner, RING[59]).rect(0, .5, 19.2, TOP, 0., VARDRY, BRICK, .95)
        for left, right in ((c, d), (b, c), (corner, b)):
            inner = Wall(m, right, left)
            inner.rect(0, inner.width, 17.8, TOP, .0, CREAMY_SHADE, light=.94)
            n = max(2, round(inner.width / 6))
            for k in range(n):
                x = inner.width * (k + .5) / n
                inner.glass(x - .9, x + .9, 19.2, 21., .04, self.rooms(), (0, 1, 0, 1))
        for k in range(12):
            x = 4 + k * 3.9
            lane.level(x - .06, x + .06, 18.37, .4, 5., CREAM)
            lane.level(x - .06, x + .06, 17.87, -5., -.4, CREAM)
        for x, z, y, c_ in PARKED:
            self.car(lane, x, y, z, c_)

    def car(self, w, x, y, z, colour, along=False):
        """A round little car: body, cabin, that is all one sees from above."""
        long_, wide = (2., .85) if along else (.85, 2.)
        w.slab(x - long_, x + long_, y + .28, y + .85, z - wide, z + wide, colour, faces="ft" if along else "fklrt")
        a, b = (1.15, .72) if along else (.72, 1.15)
        p = [(x - a, z - b), (x + a, z - b), (x + a, z + b), (x - a, z + b)]
        q = [(x - a * .78, z - b * .78), (x + a * .78, z - b * .78), (x + a * .78, z + b * .78), (x - a * .78, z + b * .78)]
        for k, facing in enumerate(((0, .4, -1), (1, .4, 0), (0, .4, 1), (-1, .4, 0))):
            j = (k + 1) % 4
            w.shape(((p[k][0], y + .85, p[k][1]), (p[j][0], y + .85, p[j][1]), (q[j][0], y + 1.42, q[j][1]), (q[k][0], y + 1.42, q[k][1])), "4a5863", OFFICE, .3,
                    facing=facing)
        w.shape([(u, y + 1.42, v) for u, v in q], colour, light=1.1, facing=(0, 1, 0))

    # ---- roof -----------------------------------------------------------
    def roof(self):
        m = self.m
        # The cap of the parapet leaves out the open side of the garage (walls 59 and 60).
        path = [RING[k % 86] for k in range(59 + 86, 60, -1)]
        m.sweep(path, [(.13, TOP - .24), (.13, TOP), (-.34, TOP)], BAR, lights=[1.05, 1.5])
        a, b, c, d = GARAGE
        north = self.wall(59)
        corner = north.plan(north.width, -.5)
        m.sweep([d, c, b, corner], [(.04, TOP - .16), (.04, TOP), (-.34, TOP)], BAR, lights=[1.05, 1.5])
        # Pale line under the dark cap on the brick parts, as on the towers.
        for first, last in ((1, -1), (7, 5), (31, 29), (55, 50), (71, 61)):
            corners = [RING[k % 86] for k in range(first + 1, last - 1, -1)]
            if first == 31:
                corners.append(self.wall(28).plan(10.2))
            m.sweep(corners, [(.1, TOP - .7), (.1, TOP - .24)], PALE, lights=[1.])
        away = Wall(m, d, a)
        hole = [a, b, c, away.plan(0, 1.5), away.plan(away.width, 1.5)]
        strip = [north.plan(north.width, .3), north.plan(-1.5, .3), north.plan(-1.5, -.6), north.plan(north.width, -.6)]
        m.deck(RING, DECK, SAND, .97, holes=[hole, strip])
        # The pale roofing is laid in lanes, every other one a little darker.
        roof = Polygon(RING).buffer(-.34, join_style="mitre").difference(Polygon(hole).buffer(.34, join_style="mitre")).difference(Polygon(strip).buffer(.34, join_style="mitre"))
        lane = Wall(m, (-86., -36.), (-86. + 8.8, -36. - 2.1))
        for k in range(0, 17, 2):
            left, right = lane.width * k, lane.width * (k + 1)
            piece = roof.intersection(Polygon([lane.plan(left, 40.), lane.plan(right, 40.), lane.plan(right, -130.), lane.plan(left, -130.)]))
            for part in getattr(piece, "geoms", [piece]):
                if part.area > 4.:
                    m.deck(part.simplify(.05), DECK + .02, mix(SAND, "c9b18a", .42), .97)
        self.plant()

    def plant(self):
        """Long rows of small coolers on the spine of every wing, stair heads and vents: the roof one knows from the air."""
        m = self.m
        for ax, az, bx, bz, count in ROOF_ROWS:
            row = Wall(m, (ax, az), (bx, bz))
            row.level(-.7, row.width + .7, DECK + .045, -1.1, 1.1, "bfa985")
            groups = max(1, round(count / 9))
            each = (row.width + .9) / groups
            for g in range(groups):
                left, right = each * g, each * (g + 1) - .9
                row.slab(left, right, DECK + .1, DECK + 1.05, -.52, .52, "6e605c", faces="fklr")
                row.level(left, right, DECK + 1.05, -.52, .52, "4f4547")
                n = round(count / groups)
                step = (right - left) / n
                for k in range(n):
                    x = left + step * (k + .5)
                    row.level(x - step * .37, x + step * .37, DECK + 1.08, -.4, .4, ("94867b", "a29488")[(g + k) % 2])
        for x, z in ROOF_STAIRS:
            s = Wall(m, (x, z), (x + 4.86, z - 1.17))
            s.slab(0, 4.2, DECK, DECK + 2.5, -3., 0., CREAMY, faces="fklr")
            s.slab(-.14, 4.34, DECK + 2.5, DECK + 2.72, -3.14, .14, BAR, METAL, "fklrt")
            s.rect(.6, 1.6, DECK, DECK + 2.05, .03, "8fa59a")
        for x, z in ROOF_VENTS:
            m.lathe(x, z, [(.3, DECK, .8), (.3, DECK + .7, 1.), (0., DECK + 1., 1.2)], "b9aa92", 4, smooth=False)

    # ---- what people left in the courts ---------------------------------
    def life(self):
        m = self.m
        axis, across = (.232, .973), (-.973, .232)          # away from Field Street, and along it
        # The pool: an arrow that points away from the street, with a brick rim to sit on.
        cx, cz = POOL
        at = lambda u, v: (cx + across[0]*u + axis[0]*v, cz + across[1]*u + axis[1]*v)
        path = [at(-3.9, -3.6), at(-3.9, 1.6), at(0, 5.2), at(3.9, 1.6), at(3.9, -3.6)]
        if Polygon(path).exterior.is_ccw:
            path.reverse()
        level = max(ground(POOL_GROUND, *p) for p in path) + .16
        m.flat([(x, level - .07, z) for x, z in path], "6fd0cf", 15, facing=(0, 1, 0), light=1.,
               uvs=[(.5 + (x - cx) / 26, .5 + (z - cz) / 26) for x, z in path])
        rim = path[::-1]
        m.sweep(rim, [(.42, 2.6), (.42, level - .06)], TAN, True, BRICK)
        m.sweep(rim, [(.5, level - .06), (.5, level + .05), (0., level + .05), (0., level - .1)], PALE, True, lights=[1., 1.08, .8])
        # Loungers and parasols between the pool and the street.
        w = Wall(m, at(6.5, -5.6), at(-6.5, -5.6))
        cushions = ("f4e8d0", "7fa8a0", "f4e8d0", "e39b7c", "f4e8d0", "e8c069", "f4e8d0")
        for k in range(7):
            for row in (0, 1):
                if (k + row) % 7 == 3:
                    continue
                x, z = 1.1 + k * 1.75, .4 + row * 2.6
                self.lounger(w, x, ground(POOL_GROUND, *w.plan(x, z)), z, cushions[(k + row * 3) % 7])
        for x, z, colours in ((3.75, 1.7, ("6d8f8a", "7c9d97")), (9.0, 1.7, ("f3e3c1", "fbf0d8")), (7.2, 4.4, ("6d8f8a", "7c9d97"))):
            px, pz = w.plan(x, z)
            self.parasol(px, ground(POOL_GROUND, px, pz), pz, colours)
        self.pool_fence()
        self.lawn(random.Random(77))

    def pool_fence(self):
        """An iron fence with an open gate between two brick posts, round shrubs behind it."""
        m = self.m
        w = Wall(m, (-36.6, -38.0), (-61.2, -30.7))          # seen from the street, from tower two to tower one
        y = lambda x, z=0.: ground(POOL_GROUND, *w.plan(x, z))
        gate = (w.width / 2 - 2.4, w.width / 2 + 2.4)
        for a, b in ((0., gate[0]), (gate[1], w.width)):
            ya, yb = y(a), y(b)

            def strip(s0, s1, low, high, light=1.):
                y0, y1 = ya + (yb - ya) * (s0 - a) / (b - a), ya + (yb - ya) * (s1 - a) / (b - a)
                w.shape(((s0, y0 + low, 0.), (s1, y1 + low, 0.), (s1, y1 + high, 0.), (s0, y0 + high, 0.)), BAR, METAL, light=light)
            strip(a, b, 1.17, 1.26, 1.2)
            strip(a, b, .12, .18)
            count = round((b - a) / .58)
            for k in range(1, count):
                s = a + (b - a) * k / count
                strip(s - .025, s + .025, .15, 1.2)
            for k in range(3):
                s = a + (b - a) * (k + .5) / 3
                x, z = w.plan(s, -.85)
                m.bush(x, y(s) - .15, z, .8, 1.15 + .3 * (k % 2), (LEAF_DARK, LEAF, "7d9450")[k], 5, squash=(1.15, .85), turn=-.29, phase=k * .4 + a)
                if k != 1:
                    m.flowers(BLOSSOMS[k:], self.rng, 5, .09)
        for x in gate:
            low, h = y(x) - .3, y(x) + 1.55
            w.slab(x - .36, x + .36, low, h, -.36, .36, BALLPARK, BRICK, "fklr")
            w.slab(x - .46, x + .46, h, h + .14, -.46, .46, PALE, faces="fklrt")
            px, pz = w.plan(x)
            m.lathe(px, pz, [(.1, h + .14, 1.), (.2, h + .25, 1.), (.17, h + .43, 1.), (0., h + .53, 1.)], "ffdf9a", 6, kind=LAMP)

    def lounger(self, w, x, y, z, cushion):
        """Feet to the pool, back to the street."""
        w.shape(((x - .33, y + .34, z - .75), (x + .33, y + .34, z - .75), (x + .33, y + .34, z + .45), (x - .33, y + .34, z + .45)), cushion, light=1.05, facing=(0, 1, 0))
        w.shape(((x - .33, y + .34, z + .45), (x + .33, y + .34, z + .45), (x + .33, y + .82, z + .95), (x - .33, y + .82, z + .95)), cushion, light=1., facing=(0, 1, -1))
        for side in (-1, 1):
            w.shape(((x + side*.33, y + .2, z - .75), (x + side*.33, y + .2, z + .5), (x + side*.33, y + .34, z + .45), (x + side*.33, y + .34, z - .75)), WOOD, facing=(side, 0, 0))
        w.rect(x - .33, x + .33, y + .2, y + .34, z - .75, WOOD, light=.8)
        w.rect(x - .31, x + .31, y - .05, y + .2, z + .2, "7a5138", light=.8)

    def parasol(self, x, y, z, colours):
        m = self.m
        m.tube((x, y - .1, z), (x, y + 2.45, z), .04, WOOD, 4)
        for i in range(8):
            a, b = math.tau * i / 8, math.tau * (i + 1) / 8
            p, q = [(x + math.cos(k) * 1.5, y + 2.05, z + math.sin(k) * 1.5) for k in (a, b)]
            mid = (a + b) / 2
            m.flat((p, q, (x, y + 2.6, z)), colours[i % 2], light=(.95, .95, 1.1), facing=(math.cos(mid), 1.4, math.sin(mid)))
            m.flat((p, q, (x + math.cos(mid) * 1.42, y + 1.86, z + math.sin(mid) * 1.42)), colours[i % 2], light=.9, facing=(math.cos(mid), 0, math.sin(mid)))

    def adirondack(self, x, z, y, turn, colour, legs=4):
        """A broad wooden garden chair with a fan back."""
        m = self.m
        c, s = math.cos(turn), math.sin(turn)
        at = lambda side, up, front: (x + side*c - front*s, y + up, z + side*s + front*c)
        to = lambda n: (n[0]*c - n[2]*s, n[1], n[0]*s + n[2]*c)
        m.flat([at(-.3, .2, -.3), at(.3, .2, -.3), at(.3, .38, .36), at(-.3, .38, .36)], colour, light=1.05, facing=(0, 1, 0))
        m.flat([at(-.3, .24, .36), at(.3, .24, .36), at(.3, .38, .36), at(-.3, .38, .36)], colour, light=.85, facing=to((0, 0, 1)))
        m.flat([at(-.27, .2, -.28), at(.27, .2, -.28), at(.36, .92, -.58), at(.18, 1.06, -.64), at(-.18, 1.06, -.64), at(-.36, .92, -.58)], colour, light=.97, facing=to((0, .3, 1)))
        for side in (-1, 1):
            m.flat([at(side*.29, .58, -.46), at(side*.45, .58, -.46), at(side*.47, .6, .4), at(side*.31, .6, .4)], colour, light=1.12, facing=(0, 1, 0))
            m.flat([at(side*.38, -.05, .3), at(side*.38, -.05, .4), at(side*.38, .6, .4), at(side*.38, .6, .3)], colour, light=.8, facing=to((side, 0, 0)))
            if legs == 4:
                m.flat([at(side*.34, -.05, -.5), at(side*.34, -.05, -.38), at(side*.34, .58, -.3), at(side*.34, .58, -.42)], colour, light=.8, facing=to((side, 0, 0)))

    def lawn(self, rng):
        """A lawn that follows the ground, eight chairs with a view of the ballpark, supper tables, a string of lights."""
        m = self.m
        # Frame of the court: u along the cream front, v towards the street.
        w = self.wall(43)
        at = w.plan
        edge = lambda u: 9.6 + 2.6 * math.sin(math.pi * (u - 1.5) / 16.8)
        us = [1.5 + 16.8 * k / 7 for k in range(8)]
        points = [[at(u, 2.6 + (edge(u) - 2.6) * t) for u in us] for t in (0., .36, .72, 1.)]
        verts = [(x, ground(LAWN_GROUND, x, z) + .07, z) for row in points for x, z in row]
        faces = []
        for j in range(3):
            for i in range(7):
                a = j * 8 + i
                faces += [(a, a + 9, a + 8), (a, a + 1, a + 9)]
        m.add(verts, [(0, 1, 0)] * len(verts), [shade("7fa053", 1.0 + .07 * ((i % 8 + i // 8) % 2)) for i in range(len(verts))], faces)
        nx, nz = w.out[0], w.out[2]
        for (ax, az), (bx, bz) in zip(points[-1], points[-1][1:]):
            ya, yb = ground(LAWN_GROUND, ax, az), ground(LAWN_GROUND, bx, bz)
            m.flat(((ax, ya - .15, az), (bx, yb - .15, bz), (bx, yb + .16, bz), (ax, ya + .16, az)), TAN, BRICK, facing=(nx, 0, nz))
            m.flat(((ax, ya + .16, az), (bx, yb + .16, bz), (bx - nx*.3, yb + .16, bz - nz*.3), (ax - nx*.3, ya + .16, az - nz*.3)), PALE, facing=(0, 1, 0))
        face = math.atan2(-nx, nz)
        for k in range(8):
            u = 2.9 + k * 2.0
            x, z = at(u, edge(u) - 1.35)
            self.adirondack(x, z, ground(LAWN_GROUND, x, z) + .07, face + (.22, -.12, .1, -.2, .16, -.08, .2, -.18)[k], "b57f4d", 2)
        # Shrubs and white roses along the tan wall, high and low.
        for k, (u, r, tall) in enumerate(((1.4, .85, 1.5), (3.1, .95, 2.7), (4.8, .9, 1.4), (9.0, .95, 1.7), (10.8, 1.05, 3.1), (16.2, .95, 2.5), (17.9, .9, 1.5))):
            x, z = at(u, .95)
            m.bush(x, ground(LAWN_GROUND, x, z) - .15, z, r, tall, (LEAF_DARK, LEAF, "7d9450")[(k * 2 + k // 3) % 3], 5, squash=(1.1, .85), turn=face, phase=k * .37)
            if k in (0, 2, 3, 6):
                m.flowers(("f7ecd8", "f7ecd8", "f4b2a3"), rng, 6, .1)
        # Supper outside: two long tables and a round one with a fire bowl.
        for u, v, turn in ((5.2, 13.6, .3), (14.2, 14.4, -.2)):
            x, z = at(u, v)
            y = ground(LAWN_GROUND, x, z)
            c, s = math.cos(face + turn), math.sin(face + turn)
            f = Wall(m, (x - c, z - s), (x + c, z + s))
            f.slab(0, 2., y + .7, y + .77, -.4, .4, WOOD, faces="ftlrkb")
            for side in (-1, 1):
                f.slab(0, 2., y + .42, y + .47, side*.75 - .14, side*.75 + .14, WOOD, faces="ftk")
            for px in (.3, 1.7):
                for side in (-1, 1):
                    f.shape(((px, y - .05, side*.8), (px + .08, y - .05, side*.8), (px + .08, y + .7, side*.1), (px, y + .7, side*.1)), "7a5138", facing=(0, 0, side))
        x, z = at(9.6, 15.0)
        y = ground(LAWN_GROUND, x, z)
        m.lathe(x, z, [(.45, y - .05, .8), (.52, y + .42, 1.), (.3, y + .44, .7)], TAN, 8, smooth=False)
        m.lathe(x, z, [(.2, y + .42, 1.), (.13, y + .5, 1.), (0., y + .66, 1.)], "ffcf80", 5, kind=LAMP)
        for k in range(4):
            a = k * math.tau / 4 + .5
            px, pz = x + math.cos(a) * 1.35, z + math.sin(a) * 1.35
            self.adirondack(px, pz, ground(LAWN_GROUND, px, pz), a + math.pi / 2, "4f7390")
        # Lights from tower to tower.
        east, west = self.wall(30), self.wall(50)
        self.lights(east.point(8.6, 6.3, .3), west.point(9.0, 5.4, .05), 1.7)
        self.lights(east.point(4.6, 6.3, .3), west.point(5.0, 5.4, .05), 1.5)

    def lights(self, a, b, sag, count=11):
        """Bulbs on a slack wire."""
        m = self.m
        points = [tuple(p + (q - p) * t - (sag * 4 * t * (1 - t) if k == 1 else 0) for k, (p, q) in enumerate(zip(a, b))) for t in [i / count for i in range(count + 1)]]
        for p, q in zip(points, points[1:]):
            m.flat((p, q, (q[0], q[1] + .028, q[2]), (p[0], p[1] + .028, p[2])), BAR, facing=(0, 0, 1))
        for x, y, z in points[1:-1]:
            m.lathe(x, z, [(0., y - .17, 1.), (.07, y - .1, 1.), (0., y, 1.)], "ffe0a0", 3, kind=LAMP)

    # ---- from beyond 150 metres -------------------------------------------
    def ribbon(self, w, columns, rows, colour, kind=BRICK, pieces=1, finish=WINDOW):
        """A strip of glass on every floor, crossed by the wall between the windows."""
        cuts = [round(len(columns) * k / pieces) for k in range(pieces + 1)]
        for low, high in rows:
            for p, q in zip(cuts, cuts[1:]):
                seed = self.rooms()
                w.glass(columns[p][0], columns[q-1][1], low, high, .06, seed if finish == WINDOW else blinds(seed),
                        PANE if finish == WINDOW else (0, 1, 0, 1), finish)
        for left, right in zip(columns, columns[1:]):
            w.rect(left[1], right[0], rows[0][0] - .05, rows[-1][1] + .05, .1, colour, kind)

    def far_stack(self, w, a, b, y):
        """The dark slot with its doors; every balcony is one slanted plane that shows its edge and its floor."""
        w.rect(a, b, y, BELT - .35, .05, RECESS, light=.8)
        for i, floor in enumerate(FLOORS[:3]):
            x = (a + b) / 2 + (.25 if i % 2 else -.25)
            w.glass(x - .98, x + .98, floor + .1, floor + 2.5, .09, self.rooms(.45), (0, 1, 0, 1))
            if i:
                w.shape(((a, floor - .3, 1.25), (b, floor - .3, 1.25), (b, floor, .06), (a, floor, .06)), mix(NAVY, "a3947e", .35), light=1.1, facing=(0, 1, .6))

    def far_tower(self, w, a, b, tone, base=9.):
        middle = (a + b) / 2
        for pair in tower_pairs(a, b):
            self.ribbon(w, pair, ROWS + [CROWN], tone)
        w.glass(middle - 1.45, middle + 1.45, *CROWN, .06, self.rooms(), PANE)
        self.far_stack(w, middle - 1.75, middle + 1.75, base)

    def far_arcade(self, w, a, b, openings, floor, crown, tone):
        pier = (b - a) / (openings * 3.3 + 1)
        step = (b - a - pier) / openings
        w.glass(a + pier, b - pier, floor, crown, .05, self.rooms(1.), (.25, .75, 0, 1), SHOP, SHOP_TINT)
        for k in range(1, openings):
            w.rect(a + step*k, a + step*k + pier, floor, crown, .09, tone, BRICK)

    def far_cream(self, w, a, b, foot, columns, kind="b"):
        """A piece of court wall: tan foot, cream frame, two floors of balconies in each pane or one dark upright strip."""
        if b - a > 1.6:
            w.rect(a, b, foot, 5.62, 0., TAN, BRICK, .93)
        w.rect(a, b, 5.62 if b - a > 1.6 else foot, 22.1, 0., CREAMY)
        for k, (left, right) in enumerate(columns):
            if kind == "s":
                w.glass(left, right, 5.7, 21.3, .05, .3, (.3, .7, .2, .9), OFFICE)
                low, high = COURT_ROWS[(int(abs(left + right) * 3 + abs(w.x)) + k) % 5]
                w.glass(left + .1, right - .1, low, high, .09, self.rooms(1.), (.22, .78, .05, .95))
            else:
                inset = (right - left) * .1
                for low, high, crop in ((5.8, 11.72, .95), (12.2, 18.12, .95), (18.6, 21.32, .45)):
                    w.glass(left + inset, right - inset, low, high, .05, self.rooms(), (.22, .48, .05, crop))

    def far(self):
        """The whole block in one sheet for each wall, with the same tones and finishes, so nothing jumps when it swaps."""
        m, rooms = self.m, self.rooms
        sheets = {0: (VARDRY, 2.2), 1: (VARDRY, 2.2), 5: (FIELD, 2.8), 6: (FIELD, 2.8), 7: (FIELD, 2.4), 30: (BALLPARK, 1.), 50: (AUGUSTA, 0.), 51: (AUGUSTA, -1.),
                  52: (AUGUSTA, -1.), 53: (mix(AUGUSTA, VARDRY, .3), -1.2), 54: (AUGUSTA, -1.4), 55: (AUGUSTA, -1.4), 57: (VARDRY, -1.4), 58: (VARDRY, -1.4), 61: (AUGUSTA, -1.2),
                  63: (AUGUSTA, -.4), 64: (AUGUSTA, -.4), 65: (AUGUSTA, -.4), 66: (AUGUSTA, -.4), 67: (AUGUSTA, -.4), 68: (VARDRY, -.4), 69: (AUGUSTA, -.4), 70: (VARDRY, -.4), 85: (VARDRY, 2.2)}
        for i, (tone, foot) in sheets.items():
            self.plain(i, foot, tone, BRICK)
        for i, tone, foot in ((2, SLATE, 3.), (3, SLATE, 3.), (4, SLATE, 3.), (8, NAVY, 2.6), (31, NAVY, 1.2), (49, NAVY, 0.)):
            self.plain(i, foot, tone)
        # Field Street.
        for i in (3, 4):
            w = self.wall(i)
            self.ribbon(w, even("s", 3, .35, w.width - .35), [(f + .55, f + 2.75) for f in FLOORS], SLATE, PAINT, 2 if i == 4 else 1, OFFICE)
            w.glass(.55, w.width - .55, 4.3, 7.4, .05, rooms(1.), (.02, .98, 0, 1), SHOP, SHOP_TINT)
            w.shape(((0, 7.42, 1.5), (w.width + (1.5 if i == 3 else 0), 7.42, 1.5), (w.width, 7.8, 0), (0, 7.8, 0)), mix("d8cfbd", BAR, .25), light=1.05, facing=(0, 1, .5))
        w = self.wall(6)
        middle = w.width / 2
        self.far_tower(w, 0, w.width, FIELD)
        for left, right, low, high in ((.5, 2.95, 4.62, 7.15), (w.width - 2.95, w.width - .5, 4.62, 7.15), (middle - 1.6, middle + 1.6, 4.3, 6.9)):
            w.glass(left, right, low, high, .05, rooms(1.), (0, 1, 0, 1), SHOP, SHOP_TINT)
        w.rect(middle - .86, middle + .86, 8.68, 8.95, .08, "fbe9c4", NEON)
        w.rect(middle - 1.85, middle + 1.85, 8., 8.25, .08, "fbe9c4", NEON)
        w = self.wall(29)
        half = w.width / 2
        for a, b, tone in ((0, half, BALLPARK), (half, w.width, BALLPARK_WEST)):
            w.rect(a, b, 1., 22.1, 0., tone, BRICK)
            self.far_tower(w, a, b, tone, 9.5)
            w.glass(a + (2.45 if not a else .1), b - (2.45 if a else .1), 3.2, 6.35, .05, rooms(1.), (0, 1, 0, 1), SHOP, SHOP_TINT)
        w.rect(8.47, 17.18, 6.5, 8.7, .05, "655a56")
        w.shape(((8.7, 6.2, 1.4), (16.95, 6.2, 1.4), (16.95, 6.55, .05), (8.7, 6.55, .05)), mix("d8cfbd", BAR, .25), light=1.05, facing=(0, 1, .5))
        w = self.wall(28)
        w.rect(0, 10.2, 1.6, 22.1, 0., BALLPARK_WEST, BRICK)
        self.far_cream(w, 10.2, 13.3, FOOT[28], [(10.9, 12.6)], "s")
        self.far_cream(w, 13.3, w.width, FOOT[28], [(13.7, 17.8), (18.2, w.width - .42)])
        for i, a, b, tone, openings, floor, crown in ((7, 0, None, FIELD, 3, 3.9, 6.6), (28, 0, 10.2, BALLPARK_WEST, 3, 3., 6.6), (30, 0, None, BALLPARK, 3, 2.2, 6.6), (50, 0, None, AUGUSTA, 3, 1.2, 4.75),
                                                      (53, 0, None, sheets[53][0], 3, .4, 4.75), (54, 0, None, AUGUSTA, 3, .2, 4.6)):
            w = self.wall(i)
            b = b or w.width
            self.ribbon(w, side_columns(a, b), ([LOW_ROW] if crown < 5 else []) + ROWS + [CROWN], tone)
            self.far_arcade(w, a, b, openings, floor, crown, tone)
        w = self.wall(51)
        self.far_tower(w, 0, w.width, AUGUSTA, 8.9)
        self.ribbon(w, even("w", 4, 0, w.width), [LOW_ROW], AUGUSTA)
        self.far_arcade(w, 0, w.width, 4, .95, 4.75, AUGUSTA)
        # Vardry Street.
        for i in (0, 1):
            w, places = self.vardry_places(i)
            run = []
            for k, left, right in places + [("b", None, None)]:
                if k == "w":
                    run.append(((left + right) / 2 - 1., (left + right) / 2 + 1.))
                    continue
                if run:
                    self.ribbon(w, run, [VARDRY_FIRST] + ROWS + [CROWN], VARDRY)
                    run = []
                if left is not None:
                    self.far_stack(w, left, right, PARAPET)
                    w.glass((left + right) / 2 - 1.45, (left + right) / 2 + 1.45, *CROWN, .06, rooms(), PANE)
                    w.rect(left + .7, right - .7, 4.35, 7., .05, "b89f80", light=.8)
        w = self.wall(85)
        self.ribbon(w, even("w", 2, .3, w.width - .3), [VARDRY_FIRST] + ROWS + [CROWN], VARDRY)
        # Courts.
        w = self.wall(9)
        self.far_cream(w, 0, 5.2, FOOT[9], [(.55, 2.2), (3.0, 4.65)], "s")
        self.far_cream(w, 5.2, w.width, FOOT[9], [(5.6, 8.2), (8.6, 11.0)])
        for i, kind in COURT.items():
            w = self.wall(i)
            self.far_cream(w, 0, w.width, FOOT[i], court_columns(kind, w.width, 4 if i == 43 else None), kind)
        # Augusta Street and the south wing.
        for i, cuts, count, tone, foot in ((56, (6.6, 16.), 2, VARDRY, -1.4), (62, (11.16, 22.32), 3, AUGUSTA, -1.2), (71, (9., 19.1), 3, VARDRY, .6)):
            w = self.wall(i)
            for a, b in ((0, cuts[0]), (cuts[1], w.width)):
                w.rect(a, b, foot, 22.1, 0., tone, BRICK)
                self.ribbon(w, even("w", count, a + .3, b - .3), ([(1.7, 3.9)] if foot < 0 else []) + [LOW_ROW] + ROWS + [CROWN], tone)
            a, b = cuts
            half = (a + b) / 2
            self.far_cream(w, a, b, foot, [(a + .42, half - .2), (half + .2, b - .42)])
        for i, count, sill in ((57, 3, 1.5), (63, 1, 2.6), (65, 2, 2.6), (67, 3, 2.7), (68, 3, 2.8), (70, 4, 2.8)):
            w = self.wall(i)
            self.ribbon(w, even("w", count, .2, w.width - .2), [(sill, sill + 2.1), LOW_ROW] + ROWS + [CROWN], sheets[i][0])
        self.far_garage()
        self.far_roof()

    def far_garage(self):
        m, w = self.m, self.wall(60)
        width, tone = w.width, mix(AUGUSTA, TAN, .45)
        w.rect(0, width, 1.9, 19.3, 0., PALE, light=.93)
        w.rect(0, width, -1.3, 1.9, 0., tone, BRICK)
        for low, high in ((1.9, 4.6), (6., 8.4), (9.6, 11.9), (13.1, 15.4), (16.6, 18.4)):
            w.rect(.9, width - .9, low, high, .05, "57504f", light=.8)
        for low in (3.9, 11.6):
            w.rect(1.9, width - 1.9, low, low + .1, .08, "ffdf9a", LAMP)
        step = (width - .9) / 5
        for k in range(6):
            w.rect(step*k, step*k + .9, 1.9, 19.2, .1, tone, BRICK)
        north = self.wall(59)
        north.rect(0, north.width, -1.4, 19.3, 0., VARDRY, BRICK)
        a, b, c, d = GARAGE
        corner = north.plan(north.width, -.5)
        m.flat([(x, 18.1, z) for x, z in GARAGE], "b5a48d", facing=(0, 1, 0))
        for left, right in ((c, d), (b, c), (corner, b)):
            inner = Wall(m, right, left)
            inner.rect(0, inner.width, 18.1, TOP, 0., CREAMY_SHADE, light=.94)
        half = lambda p, q: ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
        lane = Wall(m, half(b, c), half(a, d))
        for x, z, y, tint in PARKED:
            lane.level(x - .8, x + .8, 19.3, z - 1.9, z + 1.9, tint)

    def far_roof(self):
        m = self.m
        a, b, c, d = GARAGE
        north, away = self.wall(59), Wall(m, d, a)
        hole = [a, b, c, away.plan(0, 1.5), away.plan(away.width, 1.5)]
        strip = [north.plan(north.width, .3), north.plan(-1.5, .3), north.plan(-1.5, -.6), north.plan(north.width, -.6)]
        m.deck(RING, DECK, SAND, .95, holes=[hole, strip])
        # One slanted strip is the cap of the parapet from the street and from the air. In the courts it skips the small jogs.
        path = [RING[k % 86] for k in range(59 + 86, 60, -1)]
        path = list(LineString(path).simplify(.6).coords)
        m.sweep(path, [(.13, TOP - .26), (-.3, TOP)], BAR, lights=[1.3])
        for walls in ((1, 0), (7, 6), (30, 29), (54, 53), (51, 50), (71, 70), (62, 62)):
            m.sweep([RING[k % 86] for k in range(walls[0] + 1, walls[1] - 1, -1)], [(.12, TOP - .7), (.12, TOP - .24)], PALE, lights=[1.])
        for ax, az, bx, bz, _ in ROOF_ROWS:
            row = Wall(m, (ax, az), (bx, bz))
            row.slab(0, row.width, DECK, DECK + 1.05, -.52, .52, "6e605c", faces="fk")
            row.level(0, row.width, DECK + 1.05, -.52, .52, "7d7069")
        for x, z in ROOF_STAIRS:
            s = Wall(m, (x, z), (x + 4.86, z - 1.17))
            s.slab(0, 4.2, DECK, DECK + 2.6, -3., 0., CREAMY, faces="fklr")
            s.level(-.1, 4.3, DECK + 2.7, -3.1, .1, BAR)
        # The pool with its parasols, and the lawn.
        axis, across, (cx, cz) = (.232, .973), (-.973, .232), POOL
        at = lambda u, v: (cx + across[0]*u + axis[0]*v, cz + across[1]*u + axis[1]*v)
        m.flat([(*at(u, v)[:1], 3.75, at(u, v)[1]) for u, v in ((-4.2, -3.9), (-4.2, 1.8), (0, 5.6), (4.2, 1.8), (4.2, -3.9))], "7fcfcb", facing=(0, 1, 0))
        w = self.wall(43)
        lawn = [w.plan(u, v) for u, v in ((1.5, 2.6), (18.3, 2.6), (18.3, 9.6), (9.9, 12.2), (1.5, 9.6))]
        m.flat([(x, ground(LAWN_GROUND, x, z) + .12, z) for x, z in lawn], "7fa053", facing=(0, 1, 0))

    def build(self):
        if self.m.low:
            self.far()
            return self.m
        self.field_street()
        self.vardry()
        self.courts()
        self.augusta()
        self.roof()
        self.life()
        return self.m


# Coolers: from x, z to x, z and how many of them; stair heads; vents.
ROOF_ROWS = ((-77.5, -13., -70.5, -15.5, 5), (-66., -6., -44., 7.2, 18), (-26.6, -31., -21.4, -9.5, 16), (-20., 7., -13.6, 33., 18),
             (1., -21., 15., -24.4, 9), (24.5, -48.5, 30.5, -27., 16), (45.5, 23., 48.5, 41., 14), (8., 35.4, 26., 31., 14))
PARKED = ((6., 2.7, 18.35, "7e9c8c"), (13.8, 2.6, 18.35, "efe5d2"), (25.5, 2.8, 18.35, "c9694f"), (41.1, 2.7, 18.35, "5b7d95"),
          (17.7, -2.7, 17.85, "e2b565"), (29.4, -2.6, 17.85, "8f5b63"), (37.2, -2.8, 17.85, "efe5d2"))       # cars on the open deck
POOL = (-42.6, -17.5)
ROOF_STAIRS = ((-41.5, 14.), (-21., -34.), (34.5, -28.))
ROOF_VENTS = ((-72., -21.), (-37., 13.), (-14.5, -38.), (6., -26.), (35., -48.), (39., 40.))


def jackson(low=False):
    return Block(low).build()


if __name__ == "__main__":
    jackson().write(NAME)
    jackson(low=True).write(NAME, "_lod1")
