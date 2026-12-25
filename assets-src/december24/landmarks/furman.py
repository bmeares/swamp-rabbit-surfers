"""Furman's bell tower on its little peninsula. After photos of the lake (Commons, looked at only): a plain buff
tower with pairs of arched openings, a clock and a thin wide roof; brick walks and clipped box hedges as
everywhere on the campus. The shore wall keeps the line of the old model, because the collision does."""
import math

import shapely

from kit import BRICK, CLOCK, LAMP, PAINT, STONE, WINDOW, Hole, mix, rod, seed_of, window

BUFF, PALE, SHADE, ROOF, BRICKS, WALK = "dcc7a0", "eddcb9", "b9a07c", "6f6459", "96543f", "ad7458"
RX, RY, CD, NECK, SHORE = 15., 16., 1., 4.6, -26.


def tower(m):
    for r, y0, y1 in ((4., 0., .15), (3.65, .15, .5)):
        for f in m.box(-r, r, -r, r, key=f"step{y0}"):
            f.moulding(0., f.width, [(0., y0), (0., y1 - .05), (-.05, y1), (-.8, y1)], "c9b594", crease=60., caps=False)
    r = 3.0
    for i, f in enumerate(m.box(-r, r, -r, r, key="base", ground=.5)):
        w = f.width
        door = Hole(w / 2 - 1.0, w / 2 + 1.0, .5, 4.1, rise=1.0, deep=True)
        f.shades = [(5.3, .8, .22)]
        f.wall(.5, 5.3, [door], BUFF, STONE)
        f.reveal(door, .55, SHADE)
        z = .02 if m.low else -.55
        f.sheet(door.a, door.b, .5, 3.1, z, "6b4532")
        f.sheet(door.a, door.b, 3.1, 4.1, z, "4d4038", WINDOW, .25, uv=((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
        if not m.low:
            for s in (-1, 1):       # double doors with iron straps
                a = w / 2 + (s - 1) * .5 + .03
                f.panel(a + .08, a + .86, .75, 2.9, z, .05, "7d5239", bevel=.05)
                for y in (1.1, 2.4):
                    f.sheet(a + .02, a + .92, y, y + .09, z + .06, "bronze")
            f.sheet(door.a, door.b, 3.02, 3.16, z + .06, "5a3a2b")
        f.arch_band(door, .34, .10, PALE, key=not m.low)
        for x in (.36, w - .36):
            f.post(x, .72, .5, 5.3, 0., .10, PALE)
        f.moulding(0., w, [(0., .5), (.14, .5), (.14, .98), (.05, 1.08), (0., 1.08)], PALE)
        f.moulding(0., w, [(0., 5.2), (.12, 5.26), (.28, 5.42), (.30, 5.62), (.22, 5.7), (-.55, 5.78)], PALE, crease=45., caps=False)
        if i == 2:      # a bronze plate beside the campus door
            f.panel(w - 1.75, w - .95, 1.6, 2.2, 0., .05, "bronze", bevel=.03)
    r = 2.5
    for i, f in enumerate(m.box(-r, r, -r, r, key="shaft", ground=5.6)):
        w, c = 2 * r, r
        pairs = [(6.6, 9.5, .60, .62), (10.7, 13.2, .62, .62), (16.7, 18.7, .86, .72), (19.8, 22.2, 1.02, .78)]
        holes = [[Hole(c + s * off - wide / 2, c + s * off + wide / 2, a, b, rise=wide / 2, deep=True) for s in (-1, 1)] for a, b, wide, off in pairs]
        f.shades = [(22.7, .9, .25)]
        f.wall(5.7, 10.0, holes[0], BUFF, STONE)
        f.wall(10.0, 16.0, holes[1], BUFF, STONE)
        f.wall(16.0, 22.7, holes[2] + holes[3], BUFF, STONE)
        for k, hs in enumerate(holes):
            for j, h in enumerate(hs):
                deep = .45 if k > 1 else .32
                f.reveal(h, deep, mix(SHADE, "recess", .25))
                room = .2 if k > 1 else f.room("slit", k, j, lit=.35)
                f.sheet(h.a, h.b, h.y, h.h, .02 if m.low else -deep, "5a4a40" if k > 1 else "4d4a4a", WINDOW, room, uv=((.1, .45), (.45, .45), (.45, .1), (.1, .1)))
                f.arch_band(h, .13, .06, PALE, key=False)
                f.sill(h.a - .1, h.b + .1, h.y + .02, .12, PALE, back=-deep + .05, h=.16)
                if m.low:
                    continue
                if k > 1:           # the belfry: a balustrade, and a bell in every opening
                    for q in range(4):
                        x = h.a + h.w * (q + .5) / 4
                        f.post(x, .07, h.y, h.y + .55, -.16, -.08, PALE)
                    f.block(h.a, h.b, h.y + .55, h.y + .66, -.2, -.02, PALE, ends=False)
                if k == 3:
                    x, y = h.x, h.y + 1.25
                    prof = [(.30, 0.), (.21, .18), (.17, .40), (.0, .50)]
                    for (r0, y0), (r1, y1) in zip(prof, prof[1:]):
                        for q in range(5):
                            a, b = math.pi * q / 5, math.pi * (q + 1) / 5
                            p = [(x + r0 * math.cos(a), y + y0, -.36 + r0 * .5 * math.sin(a)), (x + r0 * math.cos(b), y + y0, -.36 + r0 * .5 * math.sin(b)),
                                 (x + r1 * math.cos(b), y + y1, -.36 + r1 * .5 * math.sin(b)), (x + r1 * math.cos(a), y + y1, -.36 + r1 * .5 * math.sin(a))]
                            n = [(math.cos(t), .3, math.sin(t)) for t in (a, b, b, a)]
                            f.poly(p, "c08a3c", normals=n, mapping=[(.5, .5)] * 4)
        for x in (.3, w - .3):
            f.post(x, .6, 5.7, 22.7, 0., .09, PALE)
        if not m.low:
            for a, b in ((5.7, 9.95), (10.35, 13.6), (16.3, 22.7)):
                f.post(c, .26, a, b, 0., .06, PALE)
        for y in (9.95, 13.75, 16.0, 19.15):
            f.moulding(0., w, [(0., y), (.10, y + .04), (.16, y + .12), (.16, y + .24), (.10, y + .30), (0., y + .32)], PALE, crease=30.)
        # the clock, turned by the paint with the hour of the game
        y, q0 = 14.98, .82
        n = 12 if m.low else 24
        g = [(math.cos(math.tau * j / n), math.sin(math.tau * j / n)) for j in range(n)]
        for j in range(n):
            (a, b), (p, q) = g[j], g[(j + 1) % n]
            f.poly(((c, y, .1), (c + a * q0, y + b * q0, .1), (c + p * q0, y + q * q0, .1)), "fff3dc", CLOCK,
                   mapping=((.5, .5), (.5 + a * .5, .5 - b * .5), (.5 + p * .5, .5 - q * .5)))
            if not m.low:
                R = q0 + .16
                f.poly(((c + a * q0, y + b * q0, .14), (c + a * R, y + b * R, .14), (c + p * R, y + q * R, .14), (c + p * q0, y + q * q0, .14)), SHADE, mapping=[(.5, .5)] * 4)
                f.poly(((c + a * R, y + b * R, .14), (c + a * R, y + b * R, 0.), (c + p * R, y + q * R, 0.), (c + p * R, y + q * R, .14)), SHADE, light=.85, mapping=[(.5, .5)] * 4)
        # crown: a deep shadowed neck with brackets under the thin wide roof
        f.moulding(0., w, [(0., 22.6), (.14, 22.66), (.2, 22.86), (.0, 22.92)], PALE, crease=30.)
        f.sheet(0., w, 22.9, 23.55, 0., SHADE)
        if not m.low:
            for k in range(7):
                f.bracket(.32 + (w - .64) * k / 6, .2, 22.92, 23.55, .74, PALE)
        e = .95
        f.poly(((-e, 23.55, e), (w + e, 23.55, e), (w, 23.55, 0.), (0., 23.55, 0.))[::-1], mix(BUFF, ROOF, .35), light=.8, mapping=[(.5, .5)] * 4)
        f.poly(((-e, 23.55, e), (w + e, 23.55, e), (w + e, 23.80, e), (-e, 23.80, e)), PALE, mapping=[(.5, .5)] * 4)
        e += .12
        f.poly(((-e, 23.80, e), (w + e, 23.80, e), (w + e, 24.02, e), (-e, 24.02, e)), ROOF, mapping=[(.5, .5)] * 4)
        f.poly(((-e, 24.02, e), (w + e, 24.02, e), (c, 25.75, -r)), mix(ROOF, "sage", .2), mapping=[(.5, .5)] * 3)
    f = m.at()
    m.lathe(0, 0, [(.42, 25.4), (.36, 25.75), (.16, 25.9), (.12, 26.05)], ROOF, 10)
    m.lathe(0, 0, [(.0, 26.0), (.2, 26.1), (.26, 26.28), (.2, 26.46), (.04, 26.55), (.0, 26.8)], "brass", 10)
    if not m.low:
        for a in range(4):          # uplights
            for s in (-1.5, 1.5):
                g = m.at(0., 0., a * math.pi / 2)
                g.block(s - .17, s + .17, 0., .16, 3.98, 4.32, "bronze", under=False)
                g.poly(((s - .1, .165, 4.25), (s + .1, .165, 4.25), (s + .1, .165, 4.05), (s - .1, .165, 4.05)), "lamp", LAMP)


# --- the peninsula ---------------------------------------------------------------------------------------------------

def outline(step=1.6):
    """The shore wall from left to right. Same points as the collision of the old model."""
    ay = math.acos(NECK / RX)
    join = CD - RY * math.sin(ay)
    n = max(2, int((join - SHORE) / step))
    left = [(-NECK, SHORE + (join - SHORE) * i / n) for i in range(n)]
    t0, t1 = math.pi + ay, -ay
    k = max(8, int(RX * (t0 - t1) * 1.05 / step))
    lobe = [(RX * math.cos(t0 - (t0 - t1) * i / k), CD + RY * math.sin(t0 - (t0 - t1) * i / k)) for i in range(k + 1)]
    right = [(NECK, join + (SHORE - join) * i / n) for i in range(1, n + 1)]
    return left + lobe + right


def loft(m, pts, profile, colour, kind=PAINT, closed=False, key=""):
    """Runs a profile of (offset to the left of the way, y) along a line of (x, d) points."""
    n = len(pts)
    out = []
    for i, (x, d) in enumerate(pts):
        a = pts[i - 1] if i or closed else pts[i]
        b = pts[(i + 1) % n] if i < n - 1 or closed else pts[i]
        p, q = (x - a[0], d - a[1]), (b[0] - x, b[1] - d)
        lp, lq = math.hypot(*p) or 1., math.hypot(*q) or 1.
        p, q = (p[0] / lp, p[1] / lp), (q[0] / lq, q[1] / lq)
        if a == (x, d):
            p = q
        if b == (x, d):
            q = p
        t = (p[0] + q[0], p[1] + q[1])
        k = math.hypot(*t) or 1.
        t = (t[0] / k, t[1] / k)
        cos = max(.5, t[0] * p[0] + t[1] * p[1])
        out.append(((-t[1] / cos, t[0] / cos), (x, d)))
    f = m.at()
    for i in range(n if closed else n - 1):
        (na, a), (nb, b) = out[i], out[(i + 1) % n]
        for (o0, y0), (o1, y1) in zip(profile, profile[1:]):
            size = math.hypot(o1 - o0, y1 - y0)
            ny = (o1 - o0) / size
            no = -(y1 - y0) / size
            v = [(a[0] + na[0] * o0, y0, a[1] + na[1] * o0), (b[0] + nb[0] * o0, y0, b[1] + nb[1] * o0),
                 (b[0] + nb[0] * o1, y1, b[1] + nb[1] * o1), (a[0] + na[0] * o1, y1, a[1] + na[1] * o1)]
            nn = [(na[0] * no, ny, na[1] * no), (nb[0] * no, ny, nb[1] * no)]
            if kind == BRICK:       # bricks want flat walls
                mid = ((na[0] + nb[0]) * no, 2 * ny, (na[1] + nb[1]) * no)
                nn = [mid, mid]
            light = 1. + .06 * max(0., ny) - .3 * max(0., -ny)
            f.poly(v[::-1], colour, kind, light=light, normals=[nn[0], nn[1], nn[1], nn[0]][::-1], mapping=[(.5, .5)] * 4)


WALL = [(-.18, 0.), (-.18, .58), (.18, .58), (.18, 0.)]
CAP = [(-.18, .56), (-.26, .57), (-.28, .62), (-.24, .70), (.24, .70), (.28, .62), (.26, .57), (.18, .56)]


def strip(m, pts, r0, r1, y, colour, edge="e8d6b4", border=.16):
    """A brick walk along a line: rows of slightly different bricks between two pale edges."""
    if m.low:
        loft(m, pts, [(r0, y), (r1, y)], colour)
        return
    loft(m, pts, [(r0, y), (r0 + border, y)], edge)
    loft(m, pts, [(r1 - border, y), (r1, y)], edge)
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        loft(m, [a, b], [(r0 + border, y), (r1 - border, y)], mix(colour, ("rose", "clay", "tan")[i % 3], .10 + .15 * seed_of("walk", r0, i)))


def lerp(p, q, n):
    return [(p[0] + (q[0] - p[0]) * i / n, p[1] + (q[1] - p[1]) * i / n) for i in range(n + 1)]


def hedge_row(m, pts, wide, high, key):
    """A clipped box hedge with soft shoulders."""
    if m.low:
        loft(m, pts, [(-wide / 2, 0.), (-wide / 2, high), (wide / 2, high), (wide / 2, 0.)], "leaf3")
        return
    w = wide / 2
    prof = [(-w * .94, 0.), (-w, high * .45), (-w * .97, high * .78), (-w * .72, high * .97), (0., high * 1.03), (w * .72, high * .97), (w * .97, high * .78), (w, high * .45), (w * .94, 0.)]
    loft(m, pts, prof, "507a41")
    f = m.at()
    for end, inner in ((pts[0], pts[1]), (pts[-1], pts[-2])):       # rounded ends
        x, d = end
        k = math.hypot(x - inner[0], d - inner[1])
        t = ((x - inner[0]) / k, (d - inner[1]) / k)
        s = (-t[1], t[0]) if end is pts[-1] else (t[1], -t[0])
        c = (x + t[0] * w * .5, high * .5, d + t[1] * w * .5)
        ring = [(x + s[0] * o, y, d + s[1] * o) for o, y in prof]
        ring = ring if end is pts[-1] else ring[::-1]
        for a, b in zip(ring, ring[1:] + ring[:1]):
            f.poly((b, a, c), "507a41", light=.95, normals=[(t[0], .5, t[1])] * 3, mapping=[(.5, .5)] * 3)
    for i, (a, b) in enumerate(zip(pts, pts[1:])):      # leafy lumps that break the straight edge
        for q in range(2):
            t = (q + .5) / 2
            s = seed_of(key, i, q)
            o = (s - .5) * wide * .7
            f.blob(a[0] + (b[0] - a[0]) * t + o * .5, high * .97, a[1] + (b[1] - a[1]) * t + o * .5, .36, .07 + .05 * s, .36, ("558043", "5b8646", "4c763e")[int(s * 97) % 3], (key, i, q), sides=6, rings=1)


def lamp(m, x, d):
    """A campus lantern: a sturdy post with a rounded glass head."""
    if m.low:
        return
    m.lathe(x, d, [(.24, 0.), (.22, .16), (.13, .5), (.08, .62), (.07, 2.75), (.15, 2.94)], "forest", 7)
    m.lathe(x, d, [(.13, 2.94), (.21, 3.02), (.25, 3.5)], "lamp", 7, kind=LAMP)
    m.lathe(x, d, [(.31, 3.48), (.29, 3.56), (.06, 3.8), (0., 3.95)], "forest", 7)


def arcs(r, a0, a1, n, x=0., d=0.):
    return [(x + r * math.sin(a0 + (a1 - a0) * i / n), d + r * math.cos(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def flowers(m, pts, key, blooms):
    if m.low:
        return
    f = m.at()
    for i, (x, d) in enumerate(pts):
        s = seed_of(key, i)
        f.blob(x, .1, d, .2, .16, .2, ("leaf", "leaf2")[i % 2], (key, i), sides=5, rings=1)
        g = m.at(x, d, math.tau * s)
        g.flower(0., .27 + .1 * s, .03, .13, blooms[int(s * 991) % len(blooms)], tilt=.9)


def walk(m):
    pts = outline(3.2 if m.low else 1.6)
    step = 39.4 if m.low else 4.4
    k = int((44 - NECK) / step)
    whole = [(-44 + (44 - NECK) * i / k, SHORE) for i in range(k)] + pts + [(NECK + (44 - NECK) * i / k, SHORE) for i in range(1, k + 1)]
    loft(m, whole, WALL if not m.low else WALL[:1] + [(-.18, .68), (.18, .68), (.18, 0.)], BRICKS, BRICK)
    if not m.low:
        loft(m, whole, CAP, "d8c6a6")
        piers = [(-44., SHORE), (44., SHORE), (-NECK, SHORE), (NECK, SHORE)] + [(s * x, SHORE) for s in (-1, 1) for x in (13., 23., 33.5)] + [pts[i] for i in range(6, len(pts) - 5, 6)]
        for x, d in piers:
            for f in m.box(x - .32, x + .32, d - .32, d + .32, key=f"pier{x:.1f}{d:.1f}"):
                f.sheet(0., .64, 0., .86, 0., BRICKS, BRICK, uv=[(.5, .5)] * 4)
                f.moulding(0., .64, [(0., .84), (.08, .86), (.10, .92), (.06, .99), (-.12, 1.05), (-.32, 1.08)], "e3d2b1", crease=70., caps=False)
    # brick walks
    n = 12 if m.low else 36
    y = .065
    ring = arcs(5.05, 0., math.tau, n)
    strip(m, ring, -1.15, 1.15, y, WALK)
    ay = math.acos(NECK / RX)
    t0, t1 = math.pi + ay - .1, -ay + .1
    e = [(math.cos(t0 - (t0 - t1) * i / (n + 8)) * (RX - 3.1), CD + math.sin(t0 - (t0 - t1) * i / (n + 8)) * (RY - 3.1)) for i in range(n + 9)]
    strip(m, e, -1.1, 1.1, y, WALK)
    strip(m, lerp((0., SHORE - .7), (0., -6.05), 1 if m.low else 14), -1.5, 1.5, y + .014, WALK)
    strip(m, lerp((0., 6.05), (0., CD + RY - 4.1), 1 if m.low else 4), -1.3, 1.3, y + .018, WALK)
    for s in (-1, 1):
        strip(m, lerp((s * 6.05, 0.), (s * (RX - 4.1), 0.), 1 if m.low else 4), -1.3, 1.3, y + .018, WALK)
    strip(m, lerp((-44., SHORE - 2.3), (44., SHORE - 2.3), 1 if m.low else 44), -1.6, 1.6, y - .004, WALK)
    # clipped hedges round the plaza and along the neck, with flowers at their feet
    for q in range(4):
        a = q * math.pi / 2
        hedge_row(m, arcs(7.05, a + .34, a + math.pi / 2 - .34, 3 if m.low else 7), .95, .72, f"ring{q}")
        flowers(m, arcs(7.85, a + .36, a + math.pi / 2 - .36, 9), f"f{q}", (("yellow", "petal"), ("violet", "petal"), ("yellow", "pink"), ("violet", "yellow"))[q])
    for s in (-1, 1):
        for a, b in ((-24.2, -19.6), (-18.2, -13.6)):
            hedge_row(m, lerp((s * 2.75, a), (s * 2.75, b), 1 if m.low else 4), .85, .62, f"neck{s}{a}")
        flowers(m, lerp((s * 2.0, -24.), (s * 2.0, -13.8), 13), f"n{s}", ("violet", "petal", "yellow"))
    # lamps where the game has its lights, benches towards the water
    spots = []
    for k in range(8):
        t = math.pi + ay - .35 - (math.pi + 2 * ay - .7) * k / 7
        spots.append((math.cos(t) * (RX - 1.55), CD + math.sin(t) * (RY - 1.55)))
    spots += [(x, SHORE - 4.35) for x in (-36, -18, -5, 5, 18, 36)]
    for x, d in spots:
        lamp(m, x, d)
    if not m.low:
        for t in (2.4, 1.2, .1, 3.3):
            x, d = math.cos(t) * (RX - 5.0), CD + math.sin(t) * (RY - 5.0)
            m.at(x, d, t - math.pi / 2).bench(0., 1.9)
        for x in (-30, -12, 12, 30):
            m.at(x, SHORE - .55 - 1.0, 0.).bench(0., 1.9)


# --- the lakeside stage ------------------------------------------------------------------------------------------------

def stage(m):
    cx, cd = 20., -40.
    half = math.pi / 2
    n = 24
    m.lathe(cx, cd, [(8.8, 0.), (8.8, .98), (8.72, 1.05), (8.3, 1.05)], PALE, n, -half, half)
    k = 1 if m.low else 11          # the boards of the floor
    for i in range(k):
        a, b = -8.8 + 17.6 * i / k, -8.8 + 17.6 * (i + 1) / k
        top = lambda x: cd + math.sqrt(max(0., 8.8 ** 2 - x * x))  # noqa: E731
        xs = [a, b] if not m.low else [-8.8, -6, 0, 6, 8.8]
        for p, q in zip(xs, xs[1:]):
            c = mix("b98a62", "cedar", .3 * seed_of("board", i))
            for t in (((cx + p, 1.05, cd - 3.2), (cx + q, 1.05, cd - 3.2), (cx + q, 1.05, top(q))), ((cx + p, 1.05, cd - 3.2), (cx + q, 1.05, top(q)), (cx + p, 1.05, top(p)))):
                m.tri(t, c)
    for x0, d0, x1, d1 in ((cx + 8.8, cd - 3.2, cx - 8.8, cd - 3.2), (cx - 8.8, cd - 3.2, cx - 8.8, cd), (cx + 8.8, cd, cx + 8.8, cd - 3.2)):
        f = m.front(x0, d0, x1, d1, key=f"apron{x0}{d0}")
        f.sheet(0., f.width, 0., .95, 0., PALE)
        f.moulding(0., f.width, [(0., .92), (.12, .94), (.14, 1.02), (.08, 1.08), (-.3, 1.08)], "f5e8cc", crease=60.)
    g = m.at(cx, cd - 3.2, math.pi)
    for i in range(3):
        g.block(-2.6, 2.6, .35 * i if not m.low else 0., .35 * (i + 1), 0., .35 * (3 - i), "f0e1c2", under=False)
    # the curved back wall, a colonnade before it and one light roof beam over both
    m.lathe(cx, cd, [(8.62, 1.0), (8.62, 4.95)], PALE, n, -half, half)
    m.lathe(cx, cd, [(8.2, 4.95), (8.2, 1.05)], "e6cfa8", n, -half, half)
    m.lathe(cx, cd, [(8.0, 1.05), (8.0, 1.5), (8.2, 1.58)], "8d6a86", n, -half, half)
    for i in range(9):
        a = -half + math.pi * (i + .5) / 9
        x, d = cx + 7.3 * math.sin(a), cd + 7.3 * math.cos(a)
        m.lathe(x, d, [(.36, 1.05), (.36, 1.2), (.26, 1.3), (.23, 4.5), (.34, 4.72), (.36, 4.95)], "f5e8cc", 9)
    m.lathe(cx, cd, [(6.9, 4.95), (6.9, 5.5), (6.74, 5.58), (6.74, 5.78), (8.95, 5.78), (8.95, 5.58), (8.78, 5.5), (8.78, 4.95), (6.9, 4.95)], "f5e8cc", n, -half - .03, half + .03, crease=20.)
    for s in (-1, 1):
        x, d = cx + s * 9.6, cd + .2
        for f in m.box(x - .7, x + .7, d - .7, d + .7, key=f"pylon{s}"):
            f.sheet(0., 1.4, 0., 6.1, 0., BRICKS, BRICK, uv=[(.5, .5)] * 4)
            f.moulding(0., 1.4, [(0., 0.), (.1, 0.), (.1, .5), (0., .58)], "e3d2b1")
            f.moulding(0., 1.4, [(0., 6.0), (.14, 6.06), (.16, 6.24), (.08, 6.32), (-.7, 6.6)], "f5e8cc", crease=50., caps=False)
    if not m.low:                   # bulbs under the beam
        g = m.at(cx, cd)
        for i in range(8):
            a = -half + math.pi * (i + 1) / 9
            g.drop_lamp(7.3 * math.sin(a), 4.55, 7.3 * math.cos(a), .11)
    # seats in the lawn
    wide = math.radians(65)
    for i, r in enumerate((13., 16.2, 19.4, 22.6, 25.8)):
        gap = 1.75 / r
        for a0, a1 in ((math.pi - wide, math.pi - gap), (math.pi + gap, math.pi + wide)):
            m.lathe(cx, cd, [(r - .3, 0.), (r - .3, .36), (r - .25, .42), (r + .25, .42), (r + .3, .36), (r + .3, 0.)], ("dcc9a7", "d3bf9b")[i % 2], 9, a0, a1, crease=30.)
            for a in (a0, a1):
                x, d = math.sin(a), math.cos(a)
                m.at().poly(((cx + (r - .3) * x, 0., cd + (r - .3) * d), (cx + (r + .3) * x, 0., cd + (r + .3) * d), (cx + (r + .3) * x, .42, cd + (r + .3) * d), (cx + (r - .3) * x, .42, cd + (r - .3) * d)), "cbb693")
    strip(m, lerp((cx, cd - 27.), (cx, cd - 4.3), 1 if m.low else 14), -1.4, 1.4, .065, WALK)


# --- the grass ---------------------------------------------------------------------------------------------------------

GRASS, LAWN = "99a762", .03         # the game's ground lies under the lake here, so the lawns are part of the model


def lawns(m):
    """The garden inside the shore wall, the ground of the lake walk and the bank with the stage."""
    m.area(shapely.Polygon(outline(3.2 if m.low else 1.6)), LAWN, GRASS)
    walk_ = shapely.box(-44., -30.9, 44., SHORE)
    bank = shapely.box(-2.6 + 9., -65.4 + 9., 42. - 9., -32. - 1.).buffer(9., quad_segs=2 if m.low else 7).intersection(shapely.box(-60, -80, 60, -30.))
    land = shapely.union(walk_, bank)
    if not m.low:                   # soft inner corners where the bank meets the walk
        land = land.buffer(2.5, join_style="mitre").buffer(-2.5, quad_segs=5).union(walk_)
    m.area(land, LAWN, GRASS)
    if not m.low:                   # a little lighter where people sit
        m.area(shapely.Point(20., -52.).buffer(11.5, quad_segs=9).intersection(bank.buffer(-1.5)), LAWN + .012, GRASS, light=1.05)
    ring = shapely.LineString(shapely.geometry.polygon.orient(land, 1.).exterior.coords)
    shore = shapely.line_merge(ring.difference(shapely.box(-60, SHORE - .2, 60, 60)))
    f = m.at()
    for line in getattr(shore, "geoms", [shore]):
        if not m.low:
            line = shapely.segmentize(line, 5.)
        pts = [tuple(q) for q in line.coords]
        loft(m, pts, [(-1.7, -.9), (0., LAWN)] if m.low else [(-1.8, -.9), (-1.05, -.16), (-.45, .0), (0., LAWN)], "c9b78c" if m.low else "bcae7b")
        if m.low:
            continue
        for i in range(int(line.length / 3.1)):         # reeds and round stones at the water's edge
            s = seed_of("shore", i, round(line.length))
            q = line.interpolate(3.1 * (i + s))
            if q.y > SHORE - 5.5 or (abs(q.x - 20.) < 3. and q.y < -60.):
                continue
            c = shapely.Point(20., -46.)
            k = 1. + (.5 + .5 * s) / q.distance(c)
            x, d = c.x + (q.x - c.x) * k, c.y + (q.y - c.y) * k
            if i % 3 == 0:
                f.blob(x, -.02, d, .42 + .3 * s, .24 + .12 * s, .4 + .2 * s, ("d3c3a2", "bfae92")[i % 2], ("stone", i), sides=7, rings=2)
            else:
                m.grass(f, x, -.1, d, 1. + .5 * s, ("reed", i), ("8f9a55", "a9a25c")[i % 2])


def draw(m):
    with m.part("tower"):
        tower(m)
    with m.part("walk"):
        walk(m)
        lawns(m)
    with m.part("amphitheater"):
        stage(m)
