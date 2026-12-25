"""Where the game's real trail ribbon and its grass shoulder come through the landings of grounds.py. Input: the ribbons' heights on
a 25 cm lattice, written by a headless run of the game (build/round-2026-12-24/play/steps/unity_dump.txt).

    python3 assets-src/december24/unity/trail_fit.py DUMP.json [--check]    -> trail_fit.json, which grounds.py reads
"""
import json, sys
from pathlib import Path
import numpy as np
from shapely.geometry import Point
from shapely.ops import unary_union
from shapely.prepared import prep
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
check = "--check" in sys.argv
if not check: (HERE/"trail_fit.json").write_text("{}")       # measure against the unfitted landings
import grounds as G_
dump, out = json.load(open(sys.argv[1])), {}
for name, shape, h in (("spinx", unary_union(G_.spinx_keep), G_.spinx_h), ("auro_sw", G_.yard, G_.deck_h), ("auro_ne", G_.round_, G_.deck_h)):
    d, P = dump[name], prep(shape)
    top = np.maximum(d["trail"], d["shoulder"]); need = []; worst = -9.
    for k in np.nonzero(top)[0]:
        x, z = d["x0"]+(k % d["wide"])*d["step"], d["z0"]+(k//d["wide"])*d["step"]
        if P.contains(Point(x, z)):
            e = float(top[k])-h(x, z); worst = max(worst, e)
            if e > -.018: need.append([x, z, round(e+.018, 4)])
    out[name] = need
    print(name, "highest over the concrete", round(worst, 3), "points", len(need))
d = dump["auro_sw"]      # the shoulder that looks out beside the south corner
out["auro_sw_grass"] = [[x, z] for k in np.nonzero(d["shoulder"])[0] for x, z in ((d["x0"]+(k % d["wide"])*d["step"], d["z0"]+(k//d["wide"])*d["step"]),)
                        if -1067 < x < -1055 and z > -630.5]
rest = [p for p in out["auro_sw_grass"] if not G_.yard.contains(Point(p))]
print("grass points beside the south corner", len(rest))
if not check: (HERE/"trail_fit.json").write_text(json.dumps(out))
