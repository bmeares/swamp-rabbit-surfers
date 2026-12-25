#!/usr/bin/env python3
"""Everything that stands in Tina's play yard and on the opening-day lawn ("Room to Grow").

  python3 assets-src/room_to_grow/build.py        writes game/content/room_to_grow/art/{yard,toys,day}.glb and wish_*.png

One mesh per thing, meters, origin on the ground in the middle, front to -Z. Sizes follow the yard's 2.2 m tiles
(game/content/room_to_grow/rules.gd); children are 1.2 m tall. Same input, same bytes.
"""
import sys
from pathlib import Path
import numpy as np
from shapes import (GLOSS, LEAF, LOOSE, MATTE, ROOT, ball, both, bush, flat, grounded, hose, join, lathe, leaf, log, move, rbox,
                    rgb, rot, tint, tri, words, write_glb, yaw)

ART = ROOT / "game/content/room_to_grow/art"
OAK, OAK2, PALE, BARK = "#c9905a", "#b67d49", "#e6bd86", "#8d5c3a"
CREAM, PAPER, RUST, HONEY, TEAL, MOSS, SKY, PLUM, ROSE = "#f7e8c8", "#fff6e2", "#de6e43", "#f4b94c", "#35958e", "#6f9c46", "#6fb4d2", "#8a659c", "#ee9aa8"
SAND, SOIL, BRASS = "#efd49c", "#6b4732", "#e5ab45"
QUARTER = np.pi / 2


def wood(k, base=OAK):
    """boards of one batch are never quite the same"""
    return tint(base, (.10, -.07, .03, -.12, .14, -.02, .07)[k % 7])


def boards(n, size, at, step, base=OAK, turn=None, r=.02):
    return [rbox(size, np.asarray(at, float) + np.asarray(step, float) * k, wood(k * 3 + 1, base), r, turn) for k in range(n)]


def pots(at, h=.17, r=.075, cols=(RUST, HONEY, SKY)):
    out = []
    for k, c in enumerate(cols):
        x = at[0] + (k - 1) * r * 2.35
        out.append(lathe([(r * .82, 0), (r, .02), (r, h * .86), (r * 1.1, h * .9), (r * 1.1, h), (r * .86, h), (r * .84, h * .88), (0, h * .88)],
                         [PAPER, PAPER, PAPER, PAPER, PAPER, PAPER, c, c], (x, at[1], at[2]), 12, GLOSS))
        out.append(lathe([(r * 1.02, h * .25), (r * 1.03, h * .27), (r * 1.03, h * .68), (r * 1.02, h * .7)], c, (x, at[1], at[2]), 12, GLOSS))
    return out


# ---- the toys children ask for: chunky, one silhouette each. About 0.4 m, standing on y 0 -------------------------------------
def toy_ball():
    """six panels that meet at two caps, a little tilted"""
    r, out = .2, []
    axis = rot((0, 0, 1), -.55) @ rot((1, 0, 0), -.25)
    p = ball((0, 0, 0), r, RUST, 25, 15, GLOSS)
    I = p["idx"]
    mid = p["pos"][I].mean(1)
    s = (np.floor((np.arctan2(mid[:, 2], mid[:, 0]) / (2 * np.pi) + 1) * 6) % 6).astype(int)
    pal = np.array([rgb(q, GLOSS) for q in (RUST, PAPER, HONEY, PAPER, TEAL, PAPER)])
    P = p["pos"][I].reshape(-1, 3)
    out.append({"pos": P, "nrm": p["nrm"][I].reshape(-1, 3), "col": np.repeat(pal[s], 3, 0), "idx": np.arange(len(P)).reshape(-1, 3)})
    for y in (-1, 1): out.append(ball((0, y * r * .975, 0), (.055, .014, .055), RUST, 12, 6, GLOSS))
    return move(join(out), (0, r, 0), axis)


def toy_blocks():
    out, s = [], .2
    for (x, y, z, a, c, ch) in ((-.115, .1, 0, .10, RUST, "A"), (.115, .1, .01, -.14, SKY, "B"), (0, .3, 0, .22, HONEY, "C")):
        t = yaw(a)
        out.append(rbox((s, s, s), (x, y, z), c, .028, t, GLOSS))
        for k in range(4):
            q = t @ yaw(k * QUARTER)
            out.append(rbox((s * .74, s * .74, .006), np.array((x, y, z)) + q @ (0, 0, -s / 2 - .001), PAPER, .003, q))
            out.append(words(ch, s * .5, tint(c, -.25), np.array((x, y, z)) + q @ (0, 0, -s / 2 - .0055), q))
    return join(out)


def toy_paint():
    brush = [hose([(.05, .16, .0), (.15, .34, -.01), (.19, .42, -.01)], [.016, .02, .016], OAK, 7),
             hose([(.185, .41, -.01), (.205, .445, -.01)], .024, BRASS, 7, GLOSS),
             hose([(.20, .44, -.01), (.225, .49, -.01), (.245, .545, -.01)], [.026, .034, .006], PLUM, 8, GLOSS)]
    return join(pots((0, 0, 0), .21, .09, (RUST, HONEY, SKY)), brush)


def toy_books():
    out = []
    for k, (c, a, w) in enumerate(((MOSS, .10, .44), (RUST, -.16, .40), (SKY, .24, .36))):
        t, y, d = yaw(a), .005 + k * .105, w * .74
        out.append(rbox((w, .016, d), (0, y + .008, 0), c, .008, t, GLOSS))
        out.append(rbox((w, .016, d), (0, y + .092, 0), c, .008, t, GLOSS))
        out.append(rbox((w - .035, .07, d - .04), t @ np.array((.006, 0, 0)) + (0, y + .05, 0), PAPER, .008, t))
        out.append(rbox((.03, .1, d), t @ np.array((-w / 2 + .012, 0, 0)) + (0, y + .05, 0), c, .013, t, GLOSS))
        out.append(rbox((w * .5, .004, d * .36), t @ np.array((.01, 0, 0)) + (0, y + .1005, 0), CREAM, .002, t))
    return join(out)


TOYS = {"ball": (toy_ball, RUST), "blocks": (toy_blocks, SKY), "paint": (toy_paint, PLUM), "books": (toy_books, MOSS)}


def crate(kind):
    """a wooden box in the kit's color, the toy looking out of it"""
    make, c = TOYS[kind]
    w, h, d, out = .52, .27, .40, []
    out.append(rbox((w - .04, .03, d - .04), (0, .03, 0), wood(1), .01))
    for k in range(2):
        y = .075 + k * .115
        for z in (-1, 1): out.append(rbox((w, .10, .032), (0, y, z * (d / 2 - .016)), tint(c, .06 - .10 * k), .013))
        for x in (-1, 1): out.append(rbox((.032, .10, d - .03), (x * (w / 2 - .016), y, 0), tint(c, .0 - .10 * k), .013))
    for x in (-1, 1):
        for z in (-1, 1): out.append(rbox((.055, h + .02, .055), (x * (w / 2 - .012), h / 2 + .01, z * (d / 2 - .012)), PALE, .02))
    for z in (-1, 1): out.append(rbox((.15, .05, .01), (0, .19, z * (d / 2 + .001)), PAPER, .004))
    toy = make()
    out.append(move(toy, (0, .10, 0), None, .82 if kind != "books" else .74))
    return join(out)


# ---- the four pieces of the yard ---------------------------------------------------------------------------------------------
def slide(at, high, run, wide, col, turn=0.0):
    """down along +X, with round side rails and a little lip to land on"""
    t = np.linspace(0, 1, 11)
    x = run * t
    y = .13 + (high - .13) * (1 - t) ** 1.55 * (1 - .12 * np.sin(np.pi * t))
    out = []
    n = len(t)
    prof = [(-wide / 2, .0), (-wide / 2 + .05, -.035), (0, -.05), (wide / 2 - .05, -.035), (wide / 2, .0)]
    P = np.array([(x[k], y[k] + dy, z) for k in range(n) for z, dy in prof])
    m = len(prof)
    I = []
    for k in range(n - 1):
        for j in range(m - 1):
            a = k * m + j
            I += [(a, a + 1, a + m), (a + 1, a + m + 1, a + m)]
    from shapes import sheet
    I = np.array(I)
    nn = np.cross(P[I[0, 1]] - P[I[0, 0]], P[I[0, 2]] - P[I[0, 0]])
    if nn[1] < 0: I = I[:, ::-1]
    out.append(both(sheet({"pos": P, "idx": I, "col": np.tile(rgb(col, GLOSS), (len(P), 1))})))
    for s in (-1, 1): out.append(hose([(x[k], y[k] + .035, s * wide / 2) for k in range(n)], .045, tint(col, .12), 8, GLOSS))
    out.append(log((run * .93, .13, -wide / 2), (run * .93, .13, wide / 2), .035, tint(col, -.1), None, 8, GLOSS))
    for s in (-1, 1): out.append(log((run * .62, 0, s * wide / 2.4), (run * .62, y[6] - .07, s * wide / 2.4), .035, OAK2, PALE, 8))
    return move(join(out), at, yaw(turn))


def gable(at, w, d, rise, cols, over=.12):
    """a little shingled roof, ridge along X"""
    out, rows = [], 3
    L = np.hypot(d / 2 + over, rise); a = np.arctan2(rise, d / 2 + over)
    for s in (-1, 1):
        for k in range(rows):
            u = (k + .5) / rows * L
            y = rise - np.sin(a) * u + .012 * (rows - k); z = np.cos(a) * u
            n = 5
            for i in range(n):
                x = (i + .5) / n * (w + 2 * over) - w / 2 - over
                out.append(rbox(((w + 2 * over) / n * .985, .05, L / rows * 1.16), (x, y, s * z), tint(cols[k % len(cols)], (.06, -.05, .02, -.08, .08)[(i * 2 + k) % 5]), .022,
                                rot((1, 0, 0), s * a)))
    out.append(log((-w / 2 - over - .03, rise + .035, 0), (w / 2 + over + .03, rise + .035, 0), .05, PALE, CREAM, 9))
    return move(join(out), at)


def tower():
    """play corner: a timber tower under a shingled roof, a slide, a ladder and a corner of sand"""
    out = []
    x0, x1, z0, z1, deck = -.86, -.06, .02, .82, .76
    for x in (x0, x1):
        for z in (z0, z1):
            out.append(log((x, -.12, z), (x, 1.60, z), .068, OAK, PALE, 9))
    out += boards(5, (.17, .055, .86), (x0 + .06, deck, (z0 + z1) / 2), (.17, 0, 0), OAK)
    for z in (z0, z1): out.append(log((x0 - .05, deck - .07, z), (x1 + .05, deck - .07, z), .045, OAK2, PALE, 8))
    # rails: a wavy board with a porthole feeling on two sides, a log on the others
    for k in range(4): out.append(rbox((.15, .44, .045), (x0 + .13 + k * .18, deck + .30, z1), (TEAL, CREAM, TEAL, CREAM)[k], .022))
    for k in range(4): out.append(rbox((.045, .44, .15), (x0, deck + .30, z0 + .13 + k * .18), (CREAM, TEAL, CREAM, TEAL)[k], .022))
    out.append(log((x0 - .04, deck + .56, z1), (x1 + .04, deck + .56, z1), .036, OAK2, PALE, 8))
    out.append(log((x0, deck + .56, z0 - .04), (x0, deck + .56, z1 + .04), .036, OAK2, PALE, 8))
    out.append(gable(((x0 + x1) / 2, 1.54, (z0 + z1) / 2), .86, .86, .44, (RUST, tint(RUST, .10), tint(RUST, -.10)), .15))
    out.append(log(((x0 + x1) / 2, 1.98, (z0 + z1) / 2), ((x0 + x1) / 2, 2.28, (z0 + z1) / 2), .018, PALE, None, 6))
    fx, fz = (x0 + x1) / 2 + .015, (z0 + z1) / 2
    out.append(tri((fx, 2.27, fz), (fx, 2.10, fz), (fx + .26, 2.185, fz + .03), HONEY))
    out.append(slide((x1 + .03, 0, (z0 + z1) / 2), deck + .02, 1.00, .50, HONEY))
    # ladder on the front
    for x in (-.70, -.22): out.append(log((x, -.05, z0 - .38), (x, deck + .22, z0 - .02), .04, OAK2, PALE, 8))
    for k in range(3):
        y = .17 + k * .22; z = z0 - .38 + .36 * (y + .05) / (deck + .27)
        out.append(log((-.75, y, z), (-.17, y, z), .036, PALE, CREAM, 8))
    # sand in the corner in front of the slide
    cx, cz, w = .50, -.55, .84
    for s in (-1, 1):
        out.append(log((cx - w / 2 - .11, .075, cz + s * w / 2), (cx + w / 2 + .07, .075, cz + s * w / 2), .075, wood(s + 2, OAK2), PALE, 9))
        out.append(log((cx + s * w / 2, .085, cz - w / 2 + .02), (cx + s * w / 2, .085, cz + w / 2 - .02), .07, wood(s + 4, OAK2), PALE, 9))
    out.append(sand(cx, cz, w / 2, w / 2, .07, 3))
    out += castle((cx - .14, .12, cz + .10), .8)
    out += bucket((cx + .22, .10, cz - .16), .8)
    return grounded(join(out))


def sand(cx, cz, rx, rz, h, seed, n=9, round_=False):
    rs = np.random.default_rng(seed)
    g = np.linspace(-1, 1, n)
    P = []
    for v in g:
        for u in g:
            x, z = (u * np.sqrt(1 - v * v / 2), v * np.sqrt(1 - u * u / 2)) if round_ else (u, v)
            edge = max(abs(u), abs(v))
            P.append((cx + x * rx, h + .055 * (1 - edge ** 2) + (.012 * rs.normal() if edge < .99 else 0), cz + z * rz))
    from shapes import S, sheet
    p = {"pos": np.array(P), "idx": S.grid(n, n), "col": np.tile(rgb(SAND, LOOSE), (n * n, 1))}
    I = p["idx"]
    if np.cross(p["pos"][I[0, 1]] - p["pos"][I[0, 0]], p["pos"][I[0, 2]] - p["pos"][I[0, 0]])[1] < 0: p["idx"] = I[:, ::-1]
    return sheet(p, -1)


def castle(at, k=1.0):
    c = tint(SAND, -.05)
    out = [lathe([(.15, 0), (.12, .15), (.125, .16), (0, .165)], c, (0, 0, 0), 12, LOOSE),
           lathe([(.085, .15), (.07, .27), (0, .275)], tint(SAND, .08), (0, 0, 0), 10, LOOSE),
           lathe([(.09, 0), (.075, .12), (0, .125)], c, (.17, -.01, .06), 10, LOOSE),
           log((0, .26, 0), (0, .40, 0), .007, PALE, None, 5), tri((.005, .40, 0), (.005, .32, 0), (.10, .36, 0), RUST)]
    return [move(p, at, None, k) for p in out]


def bucket(at, k=1.0, col=TEAL):
    out = [lathe([(.055, 0), (.08, .13), (.09, .135), (.09, .15), (.074, .15), (.07, .10), (0, .10)], [col] * 5 + [SAND] * 2, (0, 0, 0), 12, GLOSS),
           hose([(-.082, .14, 0), (-.06, .22, .02), (0, .25, .03), (.06, .22, .02), (.082, .14, 0)], .008, PAPER, 6)]
    return [move(p, at, yaw(.6), k) for p in out]


def seats():
    """caregiver seats: a cushioned bench that plainly looks one way, a pot of herbs, a cup"""
    out = []
    for x in (-.70, .70):
        out.append(rbox((.10, .46, .11), (x, .23, -.17), OAK2, .03)); out.append(rbox((.10, .98, .11), (x, .49, .23), OAK2, .035, rot((1, 0, 0), .10)))
        out.append(rbox((.12, .06, .56), (x, .66, .02), PALE, .028))
        out.append(rbox((.08, .24, .08), (x, .54, -.18), OAK2, .028))
    out += boards(4, (1.54, .055, .115), (0, .435, -.19), (0, 0, .125), OAK)
    for k in range(3): out.append(rbox((1.42, .125, .05), (0, .62 + k * .155, .245 + k * .016), wood(k * 2 + 1), .022, rot((1, 0, 0), .10)))
    for x, c in ((-.36, TEAL), (.33, HONEY)):
        out.append(rbox((.56, .10, .46), (x, .50, -.02), c, .045, None, MATTE, 2))
        out.append(rbox((.44, .34, .10), (x, .74, .19), tint(c, .14), .045, rot((1, 0, 0), .12), MATTE, 2))
    # the mat in front of their feet: a half moon, on the side they look to
    a = np.linspace(0, np.pi, 15)
    for r, c, y in ((.60, TEAL, .016), (.48, CREAM, .021), (.34, RUST, .026)):
        out.append(flat([(np.cos(t) * r, -.34 - np.sin(t) * r * .92) for t in a], y, c))
    out += [lathe([(.10, 0), (.13, .20), (.145, .205), (.145, .24), (.12, .24), (.11, .20), (0, .20)], [RUST] * 5 + [SOIL] * 2, (.96, 0, .10), 12),
            bush((.96, .34, .10), (.17, .16, .17), MOSS, 5)]
    for k in range(4): out.append(ball((.96 + .13 * np.cos(k * 1.7), .40 + .05 * (k % 2), .10 + .13 * np.sin(k * 1.7)), .03, PAPER if k % 2 else ROSE, 7, 5))
    return grounded(join(out))


def awning(w, d, y, z, cols, n=7):
    """striped cloth with a scalloped edge towards -Z"""
    out = []
    from shapes import sheet
    for k in range(n):
        x0, x1 = -w / 2 + w * k / n, -w / 2 + w * (k + 1) / n
        c = cols[k % 2]
        P, I = [], []
        steps = 6
        for j in range(steps + 1):
            t = j / steps
            yy, zz = y - .26 * t ** 1.5, z - d * t
            P += [(x0, yy, zz), ((x0 + x1) / 2, yy + .018, zz), (x1, yy, zz)]
        base = len(P); m = 6
        for j in range(m + 1):
            a = np.pi * j / m
            P.append(((x0 + x1) / 2 - np.cos(a) * (x1 - x0) / 2, y - .26 - .09 * np.sin(a) - .05, z - d - .004))
        P += [(x0, y - .26, z - d - .002), (x1, y - .26, z - d - .002)]
        for j in range(steps):
            for i in (0, 1):
                a = j * 3 + i; I += [(a, a + 3, a + 1), (a + 1, a + 3, a + 4)]
        for j in range(m): I.append((base + m + 1 if j < m / 2 else base + m + 2, base + j, base + j + 1))
        I.append((base + m + 1, base + m // 2, base + m + 2))
        out.append(both(sheet({"pos": np.array(P), "idx": np.array(I), "col": np.tile(rgb(c), (len(P), 1))})))
    return out


def backpack(at, col, turn=0.0, k=1.0):
    out = [rbox((.24, .30, .14), (0, .15, 0), col, .06, None, MATTE, 2), rbox((.18, .13, .05), (0, .10, -.085), tint(col, .16), .024),
           rbox((.245, .10, .15), (0, .27, -.004), tint(col, -.12), .045), rbox((.05, .03, .02), (0, .225, -.082), BRASS, .008, None, GLOSS),
           hose([(-.05, .30, .02), (0, .36, .02), (.05, .30, .02)], .012, tint(col, -.2), 6)]
    return move(join(out), at, yaw(turn), k)


def desk():
    """pickup desk: a painted counter under a striped awning, backpacks waiting on their hooks"""
    out = []
    w, d = 1.50, .56
    cols = (TEAL, CREAM)
    n = 9
    for k in range(n): out.append(rbox((w / n * .97, .80, .05), (-w / 2 + (k + .5) * w / n, .43, -d / 2), cols[k % 2], .02))
    for s in (-1, 1):
        for k in range(3): out.append(rbox((.05, .80, d / 3 * .97), (s * w / 2, .43, -d / 2 + (k + .5) * d / 3), cols[k % 2], .02))
    out.append(rbox((w + .02, .08, d + .02), (0, .05, 0), OAK2, .03))
    out.append(rbox((w + .16, .07, d + .16), (0, .875, -.02), OAK, .032, None, MATTE, 2))
    out.append(rbox((w - .1, .03, d - .1), (0, .40, .03), wood(2), .01))
    for s in (-1, 1): out.append(log((s * .74, -.05, .26), (s * .74, 2.02, .26), .045, OAK2, PALE, 9)); out.append(log((s * .74, .88, -.32), (s * .74, 1.80, -.32), .036, OAK2, PALE, 8))
    out.append(log((-.84, 1.99, .26), (.84, 1.99, .26), .042, OAK2, PALE, 8)); out.append(log((-.84, 1.78, -.32), (.84, 1.78, -.32), .036, OAK2, PALE, 8))
    out += awning(1.78, .86, 2.07, .32, (RUST, PAPER), 9)
    # the sign hangs on the counter's face
    out.append(rbox((.94, .30, .045), (0, .52, -d / 2 - .045), OAK2, .02)); out.append(rbox((.88, .24, .03), (0, .52, -d / 2 - .062), PAPER, .014))
    out.append(words("PICKUP", .135, tint(TEAL, -.25), (0, .52, -d / 2 - .0785)))
    # on the counter: a bell, a jar of flowers, a clipboard
    top = .91
    out += [lathe([(.075, 0), (.075, .012), (.06, .02)], BARK, (-.10, top, -.10), 12), lathe([(.062, .018), (.056, .05), (.03, .072), (.012, .078), (.012, .092), (0, .096)], BRASS, (-.10, top, -.10), 12, GLOSS)]
    out += flowers((.50, top, -.06), 7)
    out += [rbox((.22, .014, .30), (-.48, top + .008, -.06), OAK2, .006, yaw(.18)), rbox((.18, .008, .25), (-.48, top + .018, -.065), PAPER, .003, yaw(.18)), rbox((.08, .02, .03), (-.45, top + .022, .06), BRASS, .008, yaw(.18), GLOSS)]
    out.append(backpack((-.42, .42, .10), RUST, np.pi)); out.append(backpack((.02, .42, .10), SKY, np.pi)); out.append(backpack((.44, .42, .10), HONEY, np.pi))
    return grounded(join(out))


def flowers(at, seed, k=1.0):
    rs = np.random.default_rng(seed)
    out = [lathe([(.05, 0), (.058, .02), (.058, .10), (.044, .115), (.048, .13), (.038, .13), (0, .11)], SKY, (0, 0, 0), 10, GLOSS)]
    for i in range(6):
        a, r = i * 1.05 + rs.uniform(0, .4), rs.uniform(.03, .085)
        top = (np.cos(a) * r, .24 + rs.uniform(-.03, .05), np.sin(a) * r)
        out.append(hose([(top[0] * .2, .10, top[2] * .2), (top[0] * .6, .18, top[2] * .6), top], .006, MOSS, 5, LEAF))
        out += blossom(top, .042, (RUST, PAPER, HONEY, ROSE)[i % 4])
    return [move(p, at, None, k) for p in out]


def blossom(at, r, col, eye=HONEY, up=.35):
    out = []
    for i in range(5):
        a = i * 2 * np.pi / 5
        out.append(ball(np.array(at) + (np.cos(a) * r * .62, 0, np.sin(a) * r * .62), (r * .5, r * .28, r * .5), col, 7, 5))
    out.append(ball(np.array(at) + (0, r * .16, 0), r * .34, eye if col != HONEY else BARK, 7, 5))
    return out


def cabbage(at, r, col, seed, rings=((8, 1.0, .75), (6, .80, 1.12), (4, .55, 1.42))):
    out = []
    for q, (n, k, lift) in enumerate(rings):
        for i in range(n):
            out.append(leaf(at, r * k * 1.25, r * k * .52, tint(col, .10 * q), lift, i * 2 * np.pi / n + q * .4 + seed, .7, 5))
    return out


def tomato(at, h, seed):
    """a leafy cone tied to its cane, fruit all round"""
    x, y, z = at
    out = [log((x, y - .05, z), (x, y + h + .14, z), .014, PALE, None, 6)]
    for i, (k, r) in enumerate(((.16, .155), (.42, .14), (.66, .115), (.87, .08))):
        out.append(bush((x + .02 * (-1) ** i, y + h * k, z), (r, h * .17, r), MOSS, seed * 7 + i, 12, 8, .10))
        for j in range(5): out.append(leaf((x, y + h * (k - .04), z), r * 1.55, .045, MOSS, .55, j * 1.257 + i * .6 + seed, 1.1, 4))
    for i in range(7):
        a = i * 2.4 + seed; k = (i % 4) / 4
        r = .155 - .055 * k
        out.append(ball((x + np.cos(a) * r, y + h * (.14 + k * .8), z + np.sin(a) * r), .036, RUST if i % 4 else HONEY, 9, 7, GLOSS))
    return out


def sunflower(at, h, seed, face=0.0):
    x, y, z = at
    out = [hose([(x, y, z), (x + .02, y + h * .5, z), (x, y + h, z - .02)], .016, MOSS, 6, LEAF)]
    for i in range(3): out.append(leaf((x, y + h * (.25 + .2 * i), z), .20, .06, MOSS, .5, i * 2.3 + seed, .9))
    c = np.array((x, y + h + .02, z - .04)); t = yaw(face) @ rot((1, 0, 0), -.95)
    for i in range(11):
        a = i * 2 * np.pi / 11
        out.append(ball(c + t @ (np.cos(a) * .095, 0, np.sin(a) * .095), (.052, .012, .028), HONEY, 7, 5, MATTE, t @ yaw(-a)))
    out.append(ball(c, (.066, .03, .066), BARK, 10, 6, MATTE, t))
    return out


def garden():
    """quiet garden: a raised timber bed with things to eat and to look at, a watering can, a stump to sit on"""
    out = []
    w, d = 1.66, .98
    for k in range(2):
        y = .10 + k * .18
        for s in (-1, 1):
            out.append(log((-w / 2 - .13, y, s * d / 2), (w / 2 + .13, y, s * d / 2), .098, wood(k * 2 + s + 1, OAK2), PALE, 10))
            out.append(log((s * w / 2, y + .02, -d / 2 - .02), (s * w / 2, y + .02, d / 2 + .02), .092, wood(k + s + 3, OAK2), PALE, 10))
    top = .34
    p = sand(0, 0, w / 2 - .05, d / 2 - .05, top, 9); p["col"][:] = rgb(SOIL, LOOSE); out.append(p)
    top += .03
    for i, x in enumerate((-.58, -.20, .18, .56)): out += cabbage((x, top, -.24), .17, (MOSS, "#a4bf56", MOSS, "#8f6a9c")[i], i * .8)
    out += tomato((-.50, top, .20), .56, 1) + tomato((-.10, top, .24), .62, 2)
    out += sunflower((.30, top, .26), .86, 1, .25) + sunflower((.60, top, .20), .66, 2, -.3)
    for i in range(6):
        x = .22 + .10 * i
        out.append(bush((x, top + .05, .02 + .05 * (i % 2)), (.07, .07, .07), MOSS, 40 + i, 8, 6))
        out += blossom((x, top + .125, .02 + .05 * (i % 2)), .045, (HONEY, RUST)[i % 2], BARK)
    # watering can at the corner
    can = [lathe([(.10, 0), (.115, .02), (.105, .20), (.09, .215), (.075, .215), (.07, .15), (0, .15)], [TEAL] * 5 + [SKY] * 2, (0, 0, 0), 14, GLOSS),
           hose([(.09, .06, 0), (.18, .14, 0), (.26, .25, 0)], [.026, .02, .018], TEAL, 8, GLOSS), ball((.27, .262, 0), (.036, .022, .036), BRASS, 9, 6, GLOSS, rot((0, 0, 1), -.7)),
           hose([(-.095, .18, 0), (-.19, .17, 0), (-.18, .06, 0), (-.105, .05, 0)], .014, TEAL, 7, GLOSS), hose([(-.07, .21, 0), (0, .30, 0), (.07, .21, 0)], .012, TEAL, 7, GLOSS)]
    out.append(move(join(can), (-.72, 0, -.76), yaw(.5)))
    return grounded(join(out), .35, .10)


# ---- fence, gate, floor, delivery -----------------------------------------------------------------------------------------------
def fence():
    """one panel along Z, 1.1 m (half a tile), from -0.55 to 0.55: rails and four round-topped pickets; the posts are their own"""
    out = []
    for y in (.20, .46): out.append(rbox((.045, .07, 1.08), (0, y, 0), tint(CREAM, -.06), .02))
    for k in range(4):
        z = -.40 + k * .267
        h = (.60, .66, .66, .60)[k]
        out.append(rbox((.05, h - .10, .15), (-.035, h / 2 - .02, z), (CREAM, PAPER)[k % 2], .022))
        out.append(ball((-.035, h - .085, z), (.026, .075, .075), (CREAM, PAPER)[k % 2], 10, 7))
    return grounded(join(out), .3, .12)


def post():
    return grounded(join(log((0, -.25, 0), (0, .74, 0), .062, OAK, PALE, 10), ball((0, .77, 0), .066, HONEY, 10, 7)), .3, .12)


def gate():
    """the way in, along Z with the path through it on X: two stout posts, an arched board with the name on both sides"""
    out = []
    for s in (-1, 1):
        z = s * 1.02
        out.append(log((0, -.3, z), (0, 2.16, z), .10, OAK, PALE, 11))
        for k in range(5):
            a = k * 2 * np.pi / 5 + .3 * s
            out.append(ball((np.cos(a) * .13, .04, z + np.sin(a) * .13), (.095, .075, .095), ("#cdbb9e", "#b9a68f", "#d9cbb0")[k % 3], 8, 6))
        out.append(ball((0, 2.19, z), .10, HONEY, 11, 8))
        out.append(log((0, 1.62, z), (0, 1.96, z - s * .34), .04, OAK2, PALE, 8))
    n = 9
    t = np.linspace(-1, 1, n)
    out.append(hose([(0, 2.02 + .20 * (1 - v * v), v * 1.20) for v in t], .062, OAK2, 9))
    # the board follows the arch
    P = []
    for face, x in ((-1, -.05), (1, .05)):
        m = 15
        tt = np.linspace(-.80, .80, m)
        rows = []
        for v in tt: rows.append(((x, 1.60 + .14 * (1 - v * v) - .02, v), (x, 1.98 + .17 * (1 - v * v) - .02, v)))
        P.append(rows)
    V, I = [], []
    m = len(P[0])
    for rows in P:
        for lo, hi in rows: V += [lo, hi]
    for f, flip in ((0, 1), (1, 0)):
        for k in range(m - 1):
            a = f * 2 * m + 2 * k
            q = [(a, a + 1, a + 2), (a + 1, a + 3, a + 2)]
            I += [t_[::-1] if flip else t_ for t_ in q]
    V = np.array(V)
    from shapes import sheet
    col = np.tile(rgb(TEAL), (len(V), 1))
    board = both(sheet({"pos": V, "idx": np.array(I), "col": col}))
    out.append(board)
    rim = [(0, r[0][1], r[0][2]) for r in P[0]] + [(0, r[1][1], r[1][2]) for r in P[0][::-1]]
    out.append(hose(rim + rim[:1], .058, PALE, 8))
    for s in (-1, 1):
        out.append(words("PLAY YARD", .165, PAPER, (s * .054, 1.855, 0), yaw(QUARTER * (1 if s < 0 else -1)), 800, 1.30))
    # leaves and flowers climb the post beside the bell
    for i in range(7):
        a = i * 1.5; y = .28 + i * .24
        out.append(bush((np.cos(a) * .10, y, 1.02 + np.sin(a) * .10), (.10, .09, .10), MOSS, 60 + i, 8, 6, .2))
        if i % 2: out += blossom((np.cos(a) * .18, y + .05, 1.02 + np.sin(a) * .18), .05, (ROSE, PAPER)[i // 2 % 2])
    out.append(log((-.04, 1.50, -1.02), (-.42, 1.50, -1.02), .032, BARK, None, 8)); out.append(log((-.05, 1.28, -1.02), (-.26, 1.48, -1.02), .022, BARK, None, 7))
    return grounded(join(out), .35, .10)


def bell():
    """hangs from (0, 0, 0): it swings about its own ring"""
    return join(hose([(0, .0, 0), (0, -.05, 0)], .014, BARK, 6),
                lathe([(.02, -.04), (.055, -.055), (.075, -.10), (.082, -.17), (.115, -.225), (.125, -.24), (.108, -.24), (.07, -.17), (0, -.12)], BRASS, (0, 0, 0), 16, GLOSS),
                ball((0, -.25, 0), .03, BARK, 8, 6), hose([(0, -.27, 0), (.005, -.40, 0), (0, -.52, 0)], .010, CREAM, 6), ball((0, -.54, 0), (.026, .034, .026), RUST, 8, 6))


def pallet():
    out = []
    for z in (-.62, 0, .62): out.append(rbox((2.36, .10, .13), (0, .06, z), wood(3, OAK2), .03))
    for k in range(8): out.append(rbox((.255, .055, 1.54), (-1.03 + k * .294, .135, 0), wood(k * 3 + 2, PALE), .02, yaw(.012 * (-1) ** k)))
    return grounded(join(out), .2, .22)


def arrow():
    """shows down onto a tile: round, golden, from y 0 (its tip) up"""
    a = np.linspace(0, 1, 2)
    return join(lathe([(0, 0), (.05, .03), (.30, .34), (.30, .40), (.26, .42), (.12, .42)], HONEY, (0, 0, 0), 20, GLOSS), lathe([(.12, .40), (.12, .76), (.09, .80), (0, .81)], HONEY, (0, 0, 0), 16, GLOSS))


# ---- opening day -------------------------------------------------------------------------------------------------------------------
def table():
    """the table the kits stand on, long side to the children (-Z)"""
    out = []
    w, d, h = 2.70, .62, .60
    for s in (-1, 1):
        for z in (-1, 1): out.append(log((s * (w / 2 - .22) + .10 * z, -.15, z * .22), (s * (w / 2 - .22) - .06 * z, h - .03, -z * .16), .038, OAK2, PALE, 8))
        out.append(log((s * (w / 2 - .22), .22, -.24), (s * (w / 2 - .22), .22, .24), .028, OAK2, PALE, 7))
    for k in range(4): out.append(rbox((w, .06, d / 4 * .97), (0, h, -d / 2 + (k + .5) * d / 4), wood(k * 2 + 1), .024))
    # a runner of cloth that hangs over the children's side, pennant edge
    n = 9
    for k in range(n):
        x0 = -w / 2 + .06 + (w - .12) * k / n; x1 = -w / 2 + .06 + (w - .12) * (k + 1) / n
        c = (TEAL, PAPER, RUST, PAPER, HONEY, PAPER)[k % 6]
        z = -d / 2 - .012
        P = np.array([(x0, h + .034, d / 2 - .1), (x1, h + .034, d / 2 - .1), (x0, h + .034, z), (x1, h + .034, z), (x0, h - .15, z - .01), (x1, h - .15, z - .01), ((x0 + x1) / 2, h - .27, z - .01)])
        from shapes import sheet
        out.append(both(sheet({"pos": P, "idx": np.array([(0, 1, 2), (1, 3, 2), (2, 3, 4), (3, 5, 4), (4, 5, 6)]), "col": np.tile(rgb(c), (7, 1))}, .5)))
    return grounded(join(out))


def sandbox():
    out = []
    n, R = 8, 1.18
    for k in range(n):
        a0, a1 = 2 * np.pi * k / n, 2 * np.pi * (k + 1) / n
        out.append(log((np.cos(a0) * R, .11, np.sin(a0) * R), (np.cos(a1) * R, .11, np.sin(a1) * R), .125, wood(k, OAK2), None, 10))
        out.append(ball((np.cos(a0) * R, .12, np.sin(a0) * R), (.145, .15, .145), PALE, 10, 7))
    for k in (0, 3, 6):
        a = 2 * np.pi * (k + .5) / n
        out.append(rbox((.24, .05, .74), (np.cos(a) * 1.08, .245, np.sin(a) * 1.08), wood(k + 2, PALE), .022, yaw(-a)))
    out.append(sand(0, 0, 1.12, 1.12, .12, 4, 13, True))
    out += castle((-.32, .17, .20), 1.55) + bucket((.42, .15, -.22), 1.25, RUST) + bucket((.62, .15, .22), 1.0, TEAL)
    out += [hose([(.18, .19, .42), (.34, .20, .52)], .014, OAK, 6), rbox((.11, .02, .13), (.12, .185, .37), HONEY, .009, yaw(-1.0), GLOSS)]
    return grounded(join(out), .3, .10)


def stumps():
    """a balance beam and stumps to hop along, along X"""
    out = []
    for k, (x, z, h) in enumerate(((-1.75, .10, .16), (-1.28, -.12, .24), (-.80, .06, .32))):
        out.append(lathe([(.20, -.12), (.19, h - .03), (.17, h)], [BARK, tint(BARK, .12), PALE], (x, 0, z), 12))
        out.append(lathe([(.172, h), (.165, h + .004), (.11, h + .005), (.105, h + .005), (.06, h + .005), (0, h + .006)], [PALE, CREAM, CREAM, PALE, CREAM, PALE], (x, 0, z), 12))
    out.append(log((-.42, .30, 0), (1.55, .30, 0), .125, OAK, PALE, 12))
    for x in (-.18, 1.30):
        for s in (-1, 1): out.append(log((x, -.12, s * .24), (x, .30, -s * .06), .062, BARK, PALE, 9))
    return grounded(join(out), .3, .12)


def craft_table():
    """a round table for small painters, four stools"""
    out = [lathe([(.05, .40), (.46, .40), (.50, .42), (.50, .455), (.47, .475), (0, .475)], [OAK2, OAK2, PALE, PALE, PALE, tint(PALE, .15)], (0, 0, 0), 20), log((0, -.1, 0), (0, .42, 0), .085, OAK2, None, 10),
           lathe([(.27, -.05), (.27, .03), (.12, .07)], OAK2, (0, 0, 0), 14)]
    for k, c in enumerate((RUST, SKY, HONEY, MOSS)):
        a = k * QUARTER + .5; x, z = np.cos(a) * .82, np.sin(a) * .82
        out.append(lathe([(.15, .24), (.17, .26), (.17, .285), (.14, .30), (0, .305)], c, (x, 0, z), 14, GLOSS))
        for j in range(3):
            b = j * 2 * np.pi / 3 + a
            out.append(log((x + np.cos(b) * .14, -.08, z + np.sin(b) * .14), (x + np.cos(b) * .08, .25, z + np.sin(b) * .08), .022, OAK, None, 7))
    for k, (x, z, a) in enumerate(((.22, .10, .4), (-.20, .16, -.5), (-.02, -.25, 1.4))):
        out.append(rbox((.25, .005, .19), (x, .478, z), PAPER, .002, yaw(a)))
        out.append(flat([(x + .05 * np.cos(t), z + .05 * np.sin(t)) for t in np.linspace(0, 5.6, 8)], .4815, (RUST, TEAL, HONEY)[k]))
    out.append(move(join(pots((0, 0, 0), .12, .045)), (.02, .475, .02)))
    return grounded(join(out), .3, .12)


def bunting():
    """two poles and a string of flags, along X, 5.6 m; the name of the day needs no words"""
    out, half, top = [], 2.8, 2.75
    for s in (-1, 1):
        out.append(log((s * half, -.3, 0), (s * half, top + .08, 0), .055, OAK, PALE, 9)); out.append(ball((s * half, top + .13, 0), .075, HONEY, 10, 7))
    f = lambda x: top - .62 * (1 - (x / half) ** 2)
    xs = np.linspace(-half, half, 17)
    out.append(hose([(x, f(x), 0) for x in xs], .014, CREAM, 6))
    n = 14
    cols = (RUST, PAPER, TEAL, HONEY, ROSE, SKY)
    for k in range(n):
        x = -half + .22 + (2 * half - .44) * (k + .5) / n; w = .155
        sway = .05 * np.sin(k * 1.9)
        out.append(tri((x - w, f(x - w) - .01, 0), (x, (f(x - w) + f(x + w)) / 2 - .36, sway), (x + w, f(x + w) - .01, 0), cols[k % 6]))
    return join(out)


def sign():
    """a painted board on two posts"""
    out = []
    for s in (-1, 1): out.append(log((s * .74, -.3, .03), (s * .74, 1.52, .03), .062, OAK, PALE, 9)); out.append(ball((s * .74, 1.55, .03), .072, HONEY, 10, 7))
    out.append(rbox((1.62, .80, .06), (0, 1.02, -.03), OAK2, .03, None, MATTE, 2)); out.append(rbox((1.52, .70, .04), (0, 1.02, -.052), TEAL, .018))
    out.append(words("ROOM", .19, PAPER, (0, 1.20, -.0735))); out.append(words("TO GROW", .19, PAPER, (0, .92, -.0735)))
    out.append(move(join(blossom((0, 0, 0), .07, HONEY, RUST)), (-.58, 1.20, -.075), rot((1, 0, 0), -QUARTER))); out.append(move(join(blossom((0, 0, 0), .07, ROSE)), (.58, 1.20, -.075), rot((1, 0, 0), -QUARTER)))
    for k in range(6):
        x = -.80 + k * .32
        out.append(bush((x, .10, -.05 + .06 * (k % 2)), (.17, .14, .15), MOSS, 80 + k, 9, 6)); out += blossom((x + .03, .245, -.10), .055, (RUST, PAPER, HONEY)[k % 3])
    return grounded(join(out), .35, .10)


def flyer():
    P = [rbox((.24, .008, .32), (0, 0, 0), PAPER, .003), rbox((.20, .004, .08), (0, .006, -.10), TEAL, .001), rbox((.12, .004, .10), (0, .006, .04), RUST, .001)]
    return join(P)


# ---- the same toys as little pictures, for the wish and the buttons ------------------------------------------------------------------
def picture(part, path, size=256, over=3, turn=(-.42, .42), fill=.80):
    from PIL import Image, ImageFilter
    n = size * over
    t = rot((1, 0, 0), turn[0]) @ yaw(turn[1])
    P, N = part["pos"] @ t.T, part["nrm"] @ t.T
    P, N = P * (-1, 1, -1), N * (-1, 1, -1)            # seen from the front (-Z)
    lo, hi = P[:, :2].min(0), P[:, :2].max(0)
    k = n * fill / (hi - lo).max(); mid = (lo + hi) / 2
    X = (P[:, 0] - mid[0]) * k + n / 2; Y = n / 2 - (P[:, 1] - mid[1]) * k; Z = P[:, 2]
    sun = np.array((-.45, .75, .55)); sun /= np.linalg.norm(sun)
    light = .62 + .46 * np.clip(N @ sun, 0, 1) + .10 * np.clip(N[:, 1], 0, 1)
    shine = np.clip(N @ ((sun + (0, 0, 1)) / np.linalg.norm(sun + (0, 0, 1))), 0, 1) ** 40 * .35 * (part["col"][:, 3] < .6)
    C = np.clip(part["col"][:, :3] * light[:, None] + shine[:, None], 0, 1)
    img, dep = np.zeros((n, n, 3)), np.full((n, n), -1e9)
    for a, b, c in part["idx"]:
        x, y = X[[a, b, c]], Y[[a, b, c]]
        area = (x[1] - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (y[1] - y[0])
        if abs(area) < 1e-6 or N[[a, b, c], 2].max() < -.2: continue
        x0, x1, y0, y1 = int(max(x.min(), 0)), int(min(x.max() + 1, n - 1)), int(max(y.min(), 0)), int(min(y.max() + 1, n - 1))
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
        w1 = ((gx - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (gy - y[0])) / area
        w2 = ((x[1] - x[0]) * (gy - y[0]) - (gx - x[0]) * (y[1] - y[0])) / area
        w0 = 1 - w1 - w2
        z = w0 * Z[a] + w1 * Z[b] + w2 * Z[c]
        s = (w0 >= -1e-3) & (w1 >= -1e-3) & (w2 >= -1e-3) & (z > dep[y0:y1 + 1, x0:x1 + 1])
        dep[y0:y1 + 1, x0:x1 + 1][s] = z[s]
        img[y0:y1 + 1, x0:x1 + 1][s] = (w0[..., None] * C[a] + w1[..., None] * C[b] + w2[..., None] * C[c])[s]
    hit = Image.fromarray(((dep > -1e8) * 255).astype(np.uint8))
    rim = hit.filter(ImageFilter.GaussianBlur(over * 2.6)).point(lambda v: 255 if v > 14 else 0)     # a line of dark plum round the toy
    a = np.asarray(hit) > 127
    out = np.zeros((n, n, 4), np.uint8)
    r = np.asarray(rim) > 127
    out[r] = (70, 45, 48, 255)
    out[a] = np.concatenate([(img[a] * 255).round().astype(np.uint8), np.full((a.sum(), 1), 255, np.uint8)], 1)
    im = Image.fromarray(out)
    q = np.asarray(im).astype(float); q[..., :3] *= q[..., 3:] / 255
    q = q.reshape(size, over, size, over, 4).mean((1, 3))
    al = q[..., 3:]
    q[..., :3] = np.where(al > 0, q[..., :3] * 255 / np.maximum(al, 1e-6), 0)
    Image.fromarray(np.clip(q, 0, 255).round().astype(np.uint8)).save(path, optimize=True)


def main():
    ART.mkdir(parents=True, exist_ok=True)
    files = {
        "yard": {"play": tower(), "seat": seats(), "pickup": desk(), "garden": garden(), "fence": fence(), "post": post(), "gate": gate(), "bell": bell(),
                 "pallet": pallet(), "arrow": arrow()},
        "toys": {**{"toy_" + k: grounded(f(), .1, .06) for k, (f, _) in TOYS.items()}, **{"kit_" + k: crate(k) for k in TOYS}, "flyer": flyer()},
        "day": {"table": table(), "sandbox": sandbox(), "stumps": stumps(), "craft": craft_table(), "bunting": bunting(), "sign": sign()},
    }
    for name, models in files.items():
        n = write_glb(ART / f"{name}.glb", models)
        print(name, n)
        if "-v" in sys.argv:
            for k, m in models.items(): print("  ", k, m["pos"].min(0).round(2), m["pos"].max(0).round(2))
    turns = {"ball": (-.25, .4), "blocks": (-.32, .38), "paint": (-.30, -.12), "books": (-.55, .5)}
    for k, (f, _) in TOYS.items(): picture(f(), ART / f"wish_{k}.png", turn=turns[k])


if __name__ == "__main__": main()
