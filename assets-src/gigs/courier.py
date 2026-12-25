#!/usr/bin/env python3
"""The rush parcel of the Courier Sprint: brown paper, string, a label and a stamp.
  python3 assets-src/gigs/courier.py        writes game/content/gigs/courier.glb
Same paint, units and front as orders.py beside it."""
import sys
from pathlib import Path
import numpy as np
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "assets-src" / "room_to_grow"))
from shapes import ball, grounded, hose, join, rbox, rot, tint, write_glb  # noqa: E402

PAPER, STRING, CREAM, RED = "#c69560", "#f3e6cb", "#fbf3df", "#c8553d"


def bow(at, s, col):
    at = np.asarray(at, float)
    p = [ball(at, (.022 * s, .02 * s, .018 * s), tint(col, -.08), 10, 7)]
    for x in (-1, 1):
        loop = [at, at + (x * .035 * s, .03 * s, -.006), at + (x * .075 * s, .022 * s, -.008), at + (x * .07 * s, -.012 * s, -.006), at + (x * .03 * s, -.01 * s, -.002), at]
        p.append(hose(loop, .0095 * s, col, 7, flat=1.7))
        p.append(hose([at, at + (x * .025 * s, -.04 * s, -.008), at + (x * .045 * s, -.085 * s, -.004)], [.011 * s, .011 * s, .013 * s], tint(col, -.05), 6, flat=1.6))
    return p


def parcel():
    w, h, d = .40, .25, .28
    p = [rbox((w, h, d), (0, h / 2, 0), PAPER, .022, n=3)]
    p.append(rbox((w + .003, .006, .05), (0, h, 0), tint(PAPER, -.10), .002))                       # where the paper is folded over
    for x in (-1, 1): p.append(rbox((.006, h * .62, d * .62), (x * w / 2, h / 2, 0), tint(PAPER, -.08), .002))
    e = .004
    for x in (-.07,):                                                                                # string, both ways round
        p.append(hose([(x, e, -d / 2 - e), (x, h + e, -d / 2 - e), (x, h + e, d / 2 + e), (x, e, d / 2 + e)], .0065, STRING, 7))
    p.append(hose([(-w / 2 - e, h + e, .0), (w / 2 + e, h + e, .0)], .0065, STRING, 7))
    for x in (-1, 1): p.append(hose([(x * (w / 2 + e), h + e, 0), (x * (w / 2 + e), e, 0)], .0065, STRING, 7))
    p += bow((-.07, h + .016, 0), .95, STRING)
    p.append(rbox((.17, .11, .006), (.075, .125, -d / 2 - .001), CREAM, .003))                       # the label and its lines
    for k, l in enumerate((.10, .12, .075)): p.append(rbox((l, .009, .004), (.055 + l / 2 - .05, .148 - k * .024, -d / 2 - .005), "#6d5a48", .001))
    p.append(rbox((.034, .038, .004), (.135, .155, -d / 2 - .005), RED, .001))
    p.append(rbox((.15, .004, .10), (.09, h + .001, -.075), RED, .001))                              # RUSH: a red sticker on top
    p.append(rbox((.12, .003, .012), (.09, h + .004, -.06), CREAM, .001))
    p.append(rbox((.12, .003, .012), (.09, h + .004, -.09), CREAM, .001))
    return grounded(join(p), .2)


if __name__ == "__main__":
    out = ROOT / "game/content/gigs/courier.glb"
    write_glb(out, {"rush": parcel()})
    print(out, out.stat().st_size)
