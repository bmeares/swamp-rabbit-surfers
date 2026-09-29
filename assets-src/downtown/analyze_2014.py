#!/usr/bin/env python3
"""Compare Bennett's greenville-2014.skp (dumped to work/g14 by skpdump/run.sh dump greenville-2014.skp g14) with the
downtown catalog: per mesh island, height / footprint / tri count and the best catalog match. Analysis only: nothing
from the 2014 model is merged (see docs/CHECKPOINT-downtown.md, "greenville-2014.skp")."""
import json, os, sys, collections
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import geo, build_downtown as B
from shapely.strtree import STRtree
W = os.path.join(HERE, "work", "g14")
info = json.load(open(W + "/info.json")); g = np.fromfile(W + "/geom.bin", dtype=B.DT)
cat = json.load(open(os.path.join(B.OUT, "downtown_catalog.json")))
b = g[np.isin(g["node"], [0, 13, 17, 27, 31, 34]) & (g["flags"] & 1 == 1)]  # not Google Earth terrain / snapshot / 2D man
P = b["p"].reshape(-1, 3, 3).astype(float)
nc, tl, _ = B.islands(P)
G = geo.model_to_game(P.reshape(-1, 3), info).reshape(-1, 3, 3)  # UTM-grid axes, verified: no extra rotation needed
cps = [B.Polygon(x["footprint"][0]) for x in cat["buildings"]]; ct = STRtree(cps)
for i in range(nc):
    ix = np.nonzero(tl == i)[0]
    if len(ix) < 4: continue
    T = G[ix]; fp = B.footprint(T)
    if fp.area < 300: continue
    best = max(((fp.intersection(cps[j]).area / fp.union(cps[j]).area, j) for j in ct.query(fp.buffer(20))), default=(0, None))
    c = cat["buildings"][best[1]] if best[1] is not None else None
    print(i, len(ix), "tris h=%.1f area=%.0f at (%.0f,%.0f)" % (np.ptp(T[:, :, 1]), fp.area, fp.centroid.x, fp.centroid.y),
          "->", (c["slug"], c["height_m"], c["tris_lod0"], round(best[0], 2)) if c else None)
