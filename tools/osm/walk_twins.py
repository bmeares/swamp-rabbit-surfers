#!/usr/bin/env python3
"""Sidewalks that are drawn twice with a slit of grass between them: which copy to leave out.

    python3 tools/osm/walk_twins.py            report only
    python3 tools/osm/walk_twins.py --write    game/data/walk_twins.json, read by game/world/deck_clean.gd

The county's and the city's survey both hold most sidewalks. Where the two lines lie closer than a walk is wide, they make one
broad band, and that is how the town has always looked. Where they lie farther apart, there are suddenly two sidewalks beside each
other: one of them ran right along the steps of her cottage on Pinckney Street. Of such a pair one goes, if the other is there all
along: the copy without a surveyed width, else the shorter one.
December 2026: a copy that lies inside the other's band nearly all along goes too. Both surveys wobble, each in its own way, so the
edge of the double band ran in steps and waves; one line alone has one clean edge (world_builder rounds its bends). Around the landmarks nothing is touched: their own paving was fitted to the lines as they are.
"""
import json, math, sys
from pathlib import Path
from shapely.geometry import LineString, Point
from shapely.strtree import STRtree

ROOT = Path(__file__).resolve().parents[2]
WIDE = 1.5                      # m, a walk as world_builder draws it
APART = (WIDE - .15, 3.0)       # m between the two centre lines
SEEN = .25                      # of its length with grass between the two: enough to be noticed
SHARE = .85                     # of its length beside the other: then nothing is missing when it goes
SAME = .9                       # of its length inside the other's band: the same walk drawn twice
KEEP_OFF = 120.0                # m around every landmark
DOWNTOWN = (-420.0, -1000.0, 620.0, 460.0)
key = lambda a, b: "%d,%d|%d,%d" % (round(a[0] * 10), round(a[1] * 10), round(b[0] * 10), round(b[1] * 10))

walks = json.loads((ROOT / "game/data/world.json").read_text())["sidewalks"]
widths = json.loads((ROOT / "game/data/path_grade.json").read_text())["sidewalks"]["w"]
marks = [(l["x"], l["z"]) for l in json.loads((ROOT / "game/data/landmarks.json").read_text())]
lines = [LineString(w) if len(w) > 1 else None for w in walks]
ids = [i for i, l in enumerate(lines) if l is not None and l.length > 6.0]
tree = STRtree([lines[i] for i in ids])


def authored(line):
    x0, z0, x1, z1 = line.bounds
    if x0 < DOWNTOWN[2] and x1 > DOWNTOWN[0] and z0 < DOWNTOWN[3] and z1 > DOWNTOWN[1]:
        return True
    return any(line.distance(Point(m)) < KEEP_OFF for m in marks)


def rank(i):                    # the smaller one stays
    return (widths[i] <= 0, -lines[i].length, i)


def beside(a, b):               # share of a that runs along b, apart / so close that they are one band
    n = max(4, int(a.length / 2.5))
    apart = close = 0
    for k in range(n):
        s = a.length * (k + .5) / n
        p, q = a.interpolate(max(s - .5, 0)), a.interpolate(min(s + .5, a.length))
        mid = a.interpolate(s)
        t = b.project(mid)
        u, v = b.interpolate(max(t - .5, 0)), b.interpolate(min(t + .5, b.length))
        la, lb = math.hypot(q.x - p.x, q.y - p.y), math.hypot(v.x - u.x, v.y - u.y)
        if la < .1 or lb < .1 or abs((q.x - p.x) * (v.x - u.x) + (q.y - p.y) * (v.y - u.y)) < .94 * la * lb:
            continue
        d = mid.distance(b)
        if d < APART[0]: close += 1
        elif d < APART[1]: apart += 1
    return apart / n, close / n


drop, length, kept_off, same = set(), 0.0, 0, 0
for i in sorted(ids, key=rank, reverse=True):       # the least wanted first; what it runs beside must itself stay
    pairs = [ids[k] for k in tree.query(lines[i].buffer(APART[1])) if ids[k] != i and ids[k] not in drop and rank(ids[k]) < rank(i)]
    shares = [beside(lines[i], lines[j]) for j in pairs]
    slit = any(a >= SEEN and a + c >= SHARE for a, c in shares)
    inside = any(c >= SAME for a, c in shares)
    if not slit and not inside:
        continue
    x0, z0, x1, z1 = lines[i].bounds
    downtown = x0 < DOWNTOWN[2] and x1 > DOWNTOWN[0] and z0 < DOWNTOWN[3] and z1 > DOWNTOWN[1]
    if downtown if inside else authored(lines[i]):
        kept_off += 1
        continue
    drop.add(i)
    same += not slit
    length += lines[i].length
print("%d of them lay inside the other copy" % same)
print("%d of %d sidewalks left out (%.1f of %.0f km); %d more stay because a landmark is near" % (len(drop), len(walks), length / 1000,
      sum(l.length for l in lines if l is not None) / 1000, kept_off))
if "--write" in sys.argv:
    out = {"n": len(walks), "sig": key(walks[0][0], walks[-1][-1]), "drop": sorted(drop), "note": "tools/osm/walk_twins.py"}
    (ROOT / "game/data/walk_twins.json").write_text(json.dumps(out, separators=(",", ":")) + "\n")
    print("written game/data/walk_twins.json")
if 3029 in drop or 9689 in drop: print("Pinckney Street:", [i for i in (3029, 9689) if i in drop], "goes")
