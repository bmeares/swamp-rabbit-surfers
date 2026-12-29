#!/usr/bin/env python3
"""Data checks for game/data/path_grade.json (tools/osm/path_grade.py) against world.json and the heightmap, no Godot:

  * the overlay was cut for this heightmap and this world.json (sizes, sidewalk count and ends, bridge keys);
  * each road profile meets the raster within 12 cm at its endpoints and has grade <= 9 %;
  * base trail clearance >= 3 m under the slab, >= 2.4 m under River Street's shallow girders.
    South Church's short decks and the underlying trail are both regraded in the engine.
  * Unity Park bridge ends meet their individual baked landing heights within 6 cm;
  * report trail steps > 20 % at 2 m intervals outside the documented exception zones.

Run from the repo root:  python3 tools/check_path_grade.py     (exit 0 = PASS)
"""
import json, math, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "osm"))
import path_grade as P  # noqa: E402

bad = 0


def check(ok, msg):
    global bad
    print(("PASS  " if ok else "FAIL  ") + msg)
    bad += 0 if ok else 1


def main():
    doc = json.load(open(P.OUT))
    world = json.load(open(os.path.join(P.DATA, "world.json")))
    R = P.Raster()
    check(doc["size"] == [R.cols, R.rows], "cut for this heightmap (%dx%d)" % (R.cols, R.rows))
    sw = doc["sidewalks"]
    sl = world["sidewalks"]
    check(sw["n"] == len(sl) and sw["sig"] == P.key_of(sl[0][0], sl[-1][-1]), "sidewalk table matches world.json (%d lines)" % len(sl))
    check(all(w == -1 or w == 0 or 90 <= w <= 450 for w in sw["w"]), "sidewalk widths 0.9-4.5 m, 0 unknown, -1 duplicate")
    E = R.h.copy()
    for i, j, h in doc["edits"]:
        E[j, i] = h
    recs = P.merged_roads(world["roads"])
    keys = {P.key_of(r["pts"][0], r["pts"][-1]) for r, _ in recs}
    from shapely.geometry import LineString, Point
    trail_lines = [LineString(l) for l in world["trail"]]
    for b in doc["bridges"]:
        tag = "%s %s" % (b["name"], b["key"])
        check(b["key"] in keys, "bridge key matches a merged way: " + tag)
        y = np.array(b["y"])
        u = np.array(b["u"])
        grade = float(np.max(np.abs(np.diff(y) / np.diff(u))))
        check(grade <= 0.09, "%s: max deck grade %.1f %% <= 9 %%" % (tag, grade * 100))
        road = next(r for r, _ in recs if P.key_of(r["pts"][0], r["pts"][-1]) == b["key"])
        p0, p1 = road["pts"][0], road["pts"][-1]
        for label, p, yy in (("start", p0, y[0]), ("end", p1, y[-1])):
            ground = R.at(p[0], p[1], E)
            check(abs(ground - yy) < 0.12, "%s: deck %s %.2f vs terrain %.2f (flush within 12 cm)" % (tag, label, yy, ground))
        L = LineString(road["pts"])
        least = 99.0
        # At the trail, falls_district.gd::_river_st_bridge uses a 12 cm
        # web below the 37 cm slab. The full-height beams stop on either side.
        depth = b["thick"] + (0.12 if b["name"] == "River Street" else 0.0)
        for t in trail_lines:
            if L.distance(t) >= b["deck_hw"] - 1.0:
                continue
            for s in np.arange(0.0, t.length, 1.0):
                q = t.interpolate(s)
                if L.distance(q) < b["deck_hw"] - 1.0:
                    ub = L.project(q)
                    if ub < 3.0 or ub > b["len"] - 3.0:
                        continue
                    deck = float(np.interp(ub, u, y))
                    least = min(least, deck - depth - (R.at(q.x, q.y, E) + 0.2))
        if least < 90:
            need = 2.4 if b["name"] == "River Street" else 3.0
            if b["key"] in {"2272,3123|2138,3507", "2223,3540|2369,3160"}:
                # church_bridge.gd changes both the southern abutments and
                # the bed. check_b40_srt_bridges.gd probes the final colliders.
                print("WARN  %s: %.2f m before the Church Street runtime grades" % (tag, least))
            else:
                check(least >= need, "%s: passage under the deck over the trail %.2f m >= %.1f m" % (tag, least, need))
    for d in P.span_deck_levels(R, world, P.span_decks()):
        c, ax, hs = np.array(d["c"]), np.array(d["ax"]), d["hs"]
        levels = doc["span_decks"][d["id"]]["t"]
        check(levels == [round(d["T0"], 3), round(d["T1"], 3)], "%s: landing levels match both banks" % d["id"])
        for label, e, top in (("-X", c - ax * hs, levels[0]), ("+X", c + ax * hs, levels[1])):
            ground = R.at(*e, E)
            check(abs(ground - top) < 0.06, "%s %s end: terrain %.2f vs deck end top %.2f" % (d["id"], label, ground, top))
    riv = [LineString(l) for l in world["river"] if len(l) > 1]
    steep = 0
    for l in world["trail"]:
        prev = None
        for a, b in zip(l, l[1:]):
            dist = math.hypot(b[0] - a[0], b[1] - a[1])
            n = max(1, int(dist / 2))
            for k in range(n + 1):
                x = a[0] + (b[0] - a[0]) * k / n
                z = a[1] + (b[1] - a[1]) * k / n
                y = R.at(x, z, E)
                if prev and (x, z) != prev[0]:
                    dd = math.hypot(x - prev[0][0], z - prev[0][1])
                    if dd > 0.5 and abs(y - prev[1]) / dd > 0.2 and not P.fixed_zone(x, z) and P.O.rail_except_w(x, z) >= 0.999 \
                            and not any(r.distance(Point(x, z)) < 30 for r in riv):
                        steep += 1
                prev = ((x, z), y)
    print("info: trail 2 m steps > 20 %% outside the exception / river zones: %d (humps under streets: see trail_hump_crossings)" % steep)
    print("PASS" if bad == 0 else "FAIL (%d)" % bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
