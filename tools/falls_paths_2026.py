#!/usr/bin/env python3
"""Falls Park's upper paths after the falls and the Liberty Bridge moved to where they really are (December 2026).

    python3 tools/falls_paths_2026.py            edits game/data/falls_district.json in place

Everything here is in world metres and turned into the falls' own frame for the file. Afterwards run
assets-src/landmarks/falls_2026.py: it shapes the ground to these lines, and falls_district.gd lays the slabs on it.
tools/build_falls_district.py wrote the first version of the file; its --write would undo this and later hand edits.
"""
import json, math, re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FILE = ROOT / "game/data/falls_district.json"
CX, SX, OY, OZ = -0.990268, 0.139173, -3.078578, 95.6
GD = (ROOT / "game/world/liberty.gd").read_text()
num = lambda n: [float(v) for v in re.findall(r"-?\d+\.?\d*", re.search(rf"^const {n} := (.*)$", GD, re.M)[1].split("#")[0].replace("Vector2", ""))]
(C0, C1), (R,), (EAST,), (WEST,), (WALK,) = num("CENTER"), num("RADIUS"), num("EAST"), num("WEST"), num("WALK")


def local(x, z): return CX * x - SX * (z - OZ), SX * x + CX * (z - OZ)
def world(x, z): return CX * x + SX * z, OZ - SX * x + CX * z
def deck_y(a):
    d = -math.degrees(a) - 8.0
    return (-8.66484393e-05 * d - 4.33944634e-02) * d + 5.64952
def end(a): return C0 + R * math.sin(a), C1 - R * math.cos(a)


def dense(pts, step=1.0):
    out = [tuple(pts[0])]
    for a, b in zip(pts, pts[1:]):
        n = max(1, math.ceil(math.dist(a, b) / step)); out += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(1, n + 1)]
    return out


def slab_edge(srt, a, b, side):
    """Going down the stairs a-b and on past their foot, `side` metres beside their middle: where the trail's slab begins."""
    u = [(b[i] - a[i]) / math.dist(a, b) for i in (0, 1)]; line = [q[:2] for q in srt["core_pts"]]
    def off(p, a, b):
        k = max(0, min(1, sum((p[i] - a[i]) * (b[i] - a[i]) for i in (0, 1)) / math.dist(a, b) ** 2)); return math.dist(p, [a[i] + (b[i] - a[i]) * k for i in (0, 1)])
    for k in range(150):
        p = [a[0] - u[0] * k / 100 - u[1] * side, a[1] - u[1] * k / 100 + u[0] * side]
        if min(off(p, q, r) for q, r in zip(line, line[1:])) < srt["hw"] - .03: break
    return [round(v, 3) for v in p]


def main():
    D = json.loads(FILE.read_text()); T = D["tiers"]
    plaza_y = deck_y(EAST); e, w = end(EAST), end(WEST)
    T["deck"] = {"center": [C0, C1], "radius": R, "half_width": WALK, "east": [round(v, 4) for v in (*e, deck_y(EAST))], "west": [round(v, 4) for v in (*w, deck_y(WEST))], "source": "game/world/liberty.gd"}
    # the round lawn at the bridge's east end: centre (53.2, 76.5), its paved ring 7.6 to 12.5 m out (falls_2026.py lays it from -64 to 70 degrees)
    ring = lambda deg, r=10.05: (53.2 - r * math.cos(math.radians(deg)), 76.5 + r * math.sin(math.radians(deg)))
    turn = [local(*ring(d, 10.05 + .5 * max(0, d - 110) / 60)) for d in range(70, 166, 12)]
    new = {
        "falls_west_deck_landing": dict(width_m=3.7, pts=[w, (w[0] + 1.65, w[1] + 1.75), (57.3, 17.95)], y_start=deck_y(WEST), y_end_nat=8.0, join_world=list(world(57.3, 17.95)),
                                        source="The bridge's west end, level with its deck, up to the shelf path"),
        "falls_east_plateau_path": dict(width_m=3.7, pts=turn + [(-62.0, 30.5)], y_start=plaza_y, y_end_nat=3.94, source="On from the plaza around the round lawn to the South Main sidewalk"),
        "falls_east_left_fork": dict(width_m=3.4, pts=[local(*q) for q in (ring(-64), (51.8, 66.0), (54.6, 63.9), (56.8, 61.9), (58.25, 59.9))], y_start=plaza_y, y_end_nat=3.94, join_world=[58.25, 59.9],
                                     source="From the plaza's north end to the Grand Bohemian walk"),
    }
    for p in T["paths"]:
        if p["id"] in new:
            keep = p["id"]; p.clear(); p.update(id=keep, **new[keep]); p["pts"] = [[round(a, 4), round(b, 4)] for a, b in p["pts"]]
    T["carve"] = [c for c in T["carve"] if c["id"] not in new]
    for p in T["paths"]:
        if p["id"] not in new: continue
        q = dense(p["pts"]); at = [0.0]
        for a, b in zip(q, q[1:]): at.append(at[-1] + math.dist(a, b))
        T["carve"].append({"id": p["id"], "fit": True, "hw": round(p["width_m"] / 2, 3), "drop": 0.06, "pts": [[round(a, 3), round(b, 3), round(p["y_start"] + (p["y_end_nat"] + .055 - p["y_start"]) * s / at[-1], 3)] for (a, b), s in zip(q, at)]})
    # the stairs from the trail up to the shelf. Their lowest step is a deep one that reaches to the edge of the trail's slab ("front": its two
    # corners there), and the ground comes up to it: half a metre of ditch lay between the two, with the trail's grass shoulder standing in it.
    # At the top the path to the shelf begins under the last step: the two meet at an angle.
    st = next(s for s in T["stairs"] if s["id"] == "west_srt_to_shelf"); st["flights"] = [f for f in st["flights"] if not f.get("foot")]
    first, last = st["flights"][0], st["flights"][-1]; along = lambda a, b, m: [round(a[i] + (b[i] - a[i]) * m / math.dist(a, b), 3) for i in (0, 1)]
    ground = first["y0"] - .05; step = round(first["y0"] + (first["y1"] - first["y0"]) / first["n"], 3)
    front = [slab_edge(T["srt"], first["a"], first["b"], side * st["width"] / 2) for side in (-1, 1)]
    st["flights"].insert(0, dict(a=[round((p + q) / 2, 3) for p, q in zip(*front)], b=first["a"], y0=step, y1=step, n=0, landing=True, foot=True, front=front))
    c = next(c for c in T["carve"] if c["id"] == st["id"]); up = lambda x: first["y0"] + (first["y1"] - first["y0"]) * x / math.dist(first["a"], first["b"])
    c["pts"] = [[*along(first["a"], first["b"], x), round(max(ground + c["drop"], up(x)), 3)] for x in (-.6, 0, .4, .8)] + [q for q in c["pts"] if math.dist(q[:2], first["a"]) > 1.0 and q[0] > first["a"][0]]
    link = next(p for p in T["paths"] if p["id"] == "falls_west_shelf_link"); link["pts"] = [along(last["b"], last["a"], .25)] + [q for q in link["pts"] if q[0] > last["b"][0] + .1]
    # sidewalk 4090 ran on through the old park; its way is the plateau path and the left fork now
    D["paths"] = [p for p in D["paths"] if p["id"] != "sidewalk_4090_falls_link"]
    T["source"] = "tools/build_falls_district.py tiers(), then tools/falls_paths_2026.py: the bridge lands on the round plaza (east) and the shelf path (west)"
    D["core"]["footprint_local_m"] = [124, 112]; D["core"]["source"] = "assets-src/landmarks/falls_2026.py: City survey, air photo and Bennett's photos; it lies where the real falls are"
    D["features"] = [f for f in D["features"] if f["id"] != "west_overlook"]
    for f in D["features"]:
        if f["id"] == "west_terrace_garden": f["xz"] = [-53.92, 82.3]; f["source"] = "Bennett V11: flagstones, a low stone wall, a black rail and flower beds; part of the falls model"
    D["seasonal_flower_anchors"] = [[-53.92, 82.3, 4.7, 5.6, 146, 230], [-129.0, -51.0]]      # x, z, from and to metres, from and to degrees (0 east, 90 south)
    FILE.write_text(json.dumps(D, separators=(",", ":")) if "\n" not in FILE.read_text().strip() else json.dumps(D, indent=1))
    print("bridge ends", world(*e), round(plaza_y + OY, 3), world(*w), round(deck_y(WEST) + OY, 3))


main()
