"""Fit local churches and neighborhood schools to Greenville street frontages.

Run python3 tools/bake_community_sites.py --write after regenerating the
building data. Rows are indices in buildings.json / SRB1. Only the 61 lots
left after downtown, landmark, mill and Swamp Rabbit Trail exclusions are
candidates. Each fit must have room for its front walk and landing.

The mesh is placed in a surveyed footprint's street-facing section. A large
school's remaining wings stay at their original outlines. Courtyards and the
less accessible or redundant outbuildings keep the existing massing.
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
from collections import Counter

from shapely import STRtree
from shapely.geometry import Polygon, Point, LineString

DATA = Path("game/data")
OUT = DATA / "content/community_sites.json"
# Kinds are the neighborhood kit choices from _church_type, before fitting.
KINDS = {
    "church_stone": [220, 417, 619],
    "church_white_clapboard": [986,1043,1051,3385,3826,4223,5907],
    "church_brick_gothic": [
        298,413,414,427,457,539,541,542,544,546,837,879,937,990,1122,1307,
        1658,2406,3135,3281,3567,3807,4414,5549,5553,5554,5648,5751,5894,
        5925,6721,7134,7911,7935,7937,8081,8321,9061,9062,9068,9070,
    ],
    "school_1920s": [398,524,543,966,969,1203,1309,5632,7319],
}
# Half-width, front step, rear wall, in meters. The foot of the step
# falls on the center of the local entrance, which points along -Z.
SIZE = {
    "church_white_clapboard": (4.55,10.6,8.6),
    "church_stone": (7.92,14.6,13.1),
    "church_brick_gothic": (7.08,13.6,11.6),
    "school_1920s": (14.4,11.6,9.4),
}
HALF_WIDTH = {"living_street": 2.5, "residential": 3, "unclassified": 3,
              "primary": 5, "secondary": 4.5, "tertiary": 4, "pedestrian": 2,
              "trunk": 6, "motorway": 7, "cycleway": 1.5}


def unit(x,y):
    length = math.hypot(x,y)
    return (x/length,y/length)


def offset(c, d, k):
    return (c[0]+d[0]*k, c[1]+d[1]*k)


def point(p):
    return [round(v,3) for v in p]


def polygonal(g):
    if g.is_empty:
        return []
    if g.geom_type == "Polygon":
        return [g]
    return [p for part in g.geoms for p in polygonal(part)] if hasattr(g,"geoms") else []


def fit(poly, key, kind, streets, roads, edges, buildings, lots):
    rect = list(poly.minimum_rotated_rectangle.exterior.coords)
    c = tuple(poly.centroid.coords[0])
    # Align the narrow front of a nave, the wide front of a school, or
    # the long straight side with the entrance. A street may be behind a
    # side wing, so try both opposite faces.
    axes = [unit(b[0]-a[0],b[1]-a[1]) for a,b in zip(rect[:2],rect[1:3])]
    near = [int(i) for i in streets.query(poly.buffer(85))]
    blocks = [i for i in buildings.query(poly.buffer(12)) if i!=key]
    spans = sorted([math.dist(a,b) for a,b in zip(rect[:2],rect[1:3])])
    if kind.startswith("church_"):
        if spans[0]<11.1: kind="church_white_clapboard"
        if kind=="church_brick_gothic" and spans[0]>24 and poly.area>1050:
            kind="church_stone"
    width,front,rear = SIZE[kind]
    preferred = min(1.245,max(.88,math.sqrt(poly.area/(2*width*(front+rear)))*.97))
    score = math.inf
    selected = None
    for axis in axes:
        for sign in (1,-1):
            forward = (axis[0]*sign,axis[1]*sign)
            side = (-forward[1],forward[0])
            depth = max((x-c[0])*forward[0]+(y-c[1])*forward[1]
                        for x,y in poly.exterior.coords)
            shifts = (0.,-7.,7.,-15.,15.) if poly.area>1750 else (0.,-3.,3.)
            for scale in (preferred, max(.87,preferred*.89), .865):
                for slide in shifts:
                    mid=offset(c,side,slide)
                    for advance in (max(0.,depth-front*scale-1.4),0.):
                        base = offset(mid,forward,advance)
                        if not poly.covers(Point(base)): continue
                        def xy(x,z):
                            return offset(offset(base,side,x*scale),forward,z*scale)
                        box=Polygon([xy(-width,-rear),xy(width,-rear),
                                     xy(width,front),xy(-width,front)])
                        cover=box.intersection(poly).area/box.area
                        if cover < .52: continue
                        if any(box.distance(lots[i])<1.6 for i in blocks): continue
                        if any(box.distance(roads[i])<edges[i]+1 for i in near): continue
                        foot=xy(0,front)
                        for i in near:
                            if edges[i] >= 6:
                                continue
                            road = roads[i]
                            rb=road.interpolate(road.project(Point(foot))).coords[0]
                            distance=math.dist(foot,rb)
                            if distance<edges[i]+1.6 or distance>70.: continue
                            delta=unit(rb[0]-foot[0],rb[1]-foot[1])
                            cos=delta[0]*forward[0]+delta[1]*forward[1]
                            if cos<.62: continue
                            cost=(1.-cover)*16+(1.-cos)*14+distance*.19+abs(slide)*.16+abs(preferred-scale)*18
                            if cost>=score: continue
                            landing=offset(foot,forward,.75*scale)
                            curb=offset(rb,delta,-edges[i]-.04)
                            walk=LineString([landing,curb])
                            if any(walk.distance(lots[j])<1.75 for j in buildings.query(walk.buffer(2)) if j!=key):
                                continue
                            if any(walk.distance(roads[j])<edges[j]-.1 for j in near if i!=j): continue
                            score=cost
                            selected=(base,forward,scale,box,walk,foot,curb)
    if not selected: return None
    base,forward,scale,box,walk,foot,curb=selected
    wings=[]
    if poly.area>box.area*2.25:
        keep=box.buffer(2.4,join_style=2).union(walk.buffer(3.86))
        for part in polygonal(poly.difference(keep).buffer(-2.,join_style=2).buffer(2.,join_style=2)):
            if part.area<83 or part.interiors: continue
            wings.append([point(x) for x in list(part.simplify(.38).exterior.coords)[:-1]])
    return {"fid":key,"model":kind,"at":point(base),"dir":[round(n,7) for n in forward],
            "scale":round(scale,5),"extent":[width,front,rear],"curb":point(curb),
            "step":point(foot),"wings":wings}


def bake():
    lots = [Polygon(json.loads(line)["pts"]).buffer(0) for line in
            (DATA/"buildings.json").read_text().splitlines() if line.strip()]
    buildings=STRtree(lots)
    roads, edges=[],[]
    for row in json.loads((DATA/"world.json").read_text())["roads"]:
        if row["class"] not in HALF_WIDTH or len(row["pts"])<2: continue
        roads.append(LineString(row["pts"]))
        edges.append(HALF_WIDTH[row["class"]])
    streets=STRtree(roads)
    out=[]
    for kind, keys in KINDS.items():
        for key in keys:
            # The two school outbuildings share the campus of 543.
            if key in (969,7319): continue
            site=fit(lots[key],key,kind,streets,roads,edges,buildings,lots)
            if site:
                out.append(site)
            else:
                print("Retain original shell",key)
    return sorted(out,key=lambda p:p["fid"])


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--write",action="store_true")
    args=parser.parse_args()
    result=bake()
    print(len(result),"sites",Counter(p["model"] for p in result))
    if args.write:
        tmp=OUT.with_suffix(".part")
        tmp.write_text(json.dumps(result,separators=(",",":"))+"\n")
        tmp.replace(OUT)
