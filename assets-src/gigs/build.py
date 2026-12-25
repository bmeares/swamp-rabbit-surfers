#!/usr/bin/env python3
"""The parcels of the neighbors' errands: a crate of produce, a library book with its bell-tower bookmark, and the stool it waits on.
  python3 assets-src/gigs/build.py        writes game/content/gigs/parcels.glb
One paint for all: game/content/room_to_grow/art/paint.gdshader. Meters, y up, front to -Z, origin on the ground in the middle."""
import sys
from pathlib import Path
import numpy as np
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "assets-src" / "room_to_grow"))
from shapes import GLOSS, LEAF, ball, bush, flat, grounded, hose, join, lathe, leaf, log, move, rbox, rot, tint, write_glb, yaw  # noqa: E402

OUT = ROOT / "game/content/gigs/parcels.glb"
WOOD, SLAT = "#b98350", "#d6a469"
rs = np.random.default_rng(12)


def crate():
    W, H, D = .52, .23, .36
    p = [rbox((W - .03, .022, D - .03), (0, .022, 0), WOOD)]
    for x in (-1, 1):
        for z in (-1, 1): p.append(rbox((.04, H + .02, .04), (x * (W / 2 - .035), H / 2 + .01, z * (D / 2 - .035)), WOOD, .008))
    for k, y in enumerate((.058, .128, .198)):
        c = tint(SLAT, (.10, -.08, .04)[k])
        for z in (-1, 1): p.append(rbox((W, .056, .018), (0, y, z * D / 2), c, .007))
        for x in (-1, 1): p.append(rbox((.018, .056, D), (x * W / 2, y, 0), tint(c, -.05), .007))
    # greens at the back, tomatoes and squash in front, a bunch of carrots over the edge
    for x, r, s in ((-.15, .105, 3), (.05, .115, 8)):
        p.append(bush((x, .215, .06), (r, r * .8, r), "#7fae58", s, 12, 8, .2))
        for a in range(7): p.append(leaf((x, .20, .06), .15, .055, "#8fbf62", 1.0, a * .9 + s, .9, 4))
    for x, z in ((-.18, -.1), (-.08, -.115), (-.13, -.03), (.02, -.09)):
        r = .05 + rs.uniform(-.004, .005)
        p.append(ball((x, .235, z), (r, r * .86, r), "#d5523c", 12, 8, GLOSS))
        p.append(ball((x, .235 + r * .84, z), (.016, .007, .016), "#5f8a3c", 6, 4))
    for x, z, a in ((.115, -.1, .5), (.17, -.035, .2)):
        t = rot((0, 1, 0), a) @ rot((1, 0, 0), np.pi / 2 - .12)
        p.append(lathe([(0, -.1), (.028, -.088), (.036, -.05), (.03, .02), (.02, .07), (.015, .09), (0, .094)], "#efbb45", (x, .25, z), 12, GLOSS, t))
    for k in range(4):
        a = np.array([.2 + k * .012, .25 + .012 * (k % 2), .12 - k * .032]); b = a + (.085, -.075, -.012)
        p.append(hose([a, a * .5 + b * .5 + (0, .012, 0), b], [.02, .017, .004], "#e88436", 8))
        for j in range(3): p.append(leaf(a, .12, .02, "#6f9e4a", .8, 1.9 + j * .5, .5, 4))
    return grounded(join(p), .2)


def book():
    W, T, L = .23, .06, .31
    teal, page, gold = "#2f7f7c", "#f6e9c8", "#e2ab45"
    p = [rbox((W - .02, T - .018, L - .022), (.006, T / 2, 0), page, .006)]
    for y in (.007, T - .007): p.append(rbox((W, .013, L), (0, y, 0), teal, .006))
    p.append(rbox((.02, T, L), (-W / 2 + .004, T / 2, 0), tint(teal, -.14), .009))
    for z in (-.1, .1): p.append(rbox((.023, T * .98, .012), (-W / 2 + .003, T / 2, z), gold, .004, finish=GLOSS))
    top = T + .0015
    p.append(rbox((.15, .003, .012), (.01, top, .10), gold, .001, finish=GLOSS)); p.append(rbox((.15, .003, .012), (.01, top, -.10), gold, .001, finish=GLOSS))
    # the bell tower, stamped on the cover
    p.append(rbox((.036, .003, .085), (.01, top, -.02), page, .001)); p.append(rbox((.05, .003, .012), (.01, top, .022), page, .001))
    p.append({**flat([(-.018, .03), (.038, .03), (.01, .076)], top + .001, page), })
    # the bookmark hangs out below the pages
    p.append(rbox((.034, .004, .11), (.05, T * .55, -L / 2 - .035), "#c8553d", .0015)); p.append(ball((.05, T * .55, -L / 2 - .1), (.011, .011, .011), gold, 8, 6, GLOSS))
    for x in (-.007, 0, .007): p.append(hose([(.05 + x * .3, T * .55, -L / 2 - .108), (.05 + x, T * .5, -L / 2 - .15)], [.004, .005], gold, 5))
    return join(p)


def stool():
    p = [lathe([(0, .40), (.15, .40), (.185, .408), (.195, .425), (.185, .442), (.15, .45), (0, .45)], SLAT, n=20)]
    for k in range(3):
        a = k * 2 * np.pi / 3 + .5; d = np.array([np.cos(a), 0, np.sin(a)])
        p.append(log(d * .175, d * .10 + (0, .41, 0), .021, WOOD, tint(WOOD, -.2), 9))
    for k in range(3):
        a = k * 2 * np.pi / 3 + .5; b = a + 2 * np.pi / 3
        q = lambda t: np.array([np.cos(t) * .146, .16, np.sin(t) * .146])
        p.append(log(q(a), q(b), .011, WOOD, None, 7))
    return grounded(join(p), .3)


def post():
    """one of the two posts of a hammock; its cloth hangs from y 1.1, the ground is at y -.65"""
    p = [log((0, -1.0, 0), (.05, 1.32, 0), .068, WOOD, SLAT, 11, taper=.9), log((.03, -.62, .02), (.40, -.66, .02), .035, tint(WOOD, -.12), WOOD, 8)]
    p.append(log((.34, -.66, .0), (.05, -.12, .0), .026, tint(WOOD, -.06), WOOD, 8))
    for k in range(4): p.append(lathe([(.066, -.014), (.085, -.007), (.085, .007), (.066, .014)], "#efe0bd", (.045, 1.06 + k * .026, 0), 12))
    return join(p)


OUT.parent.mkdir(parents=True, exist_ok=True)
print(write_glb(OUT, {"crate": crate(), "book": book(), "stool": stool(), "post": post()}))
if len(sys.argv) > 1:      # a folder: every model in a file of its own, to look at
    for name, part in (("crate", crate()), ("book", book()), ("stool", stool())): write_glb(Path(sys.argv[1]) / f"{name}.glb", {name: part})
