#!/usr/bin/env python3
"""Bake the Three Parks Loop route (Unity -> Falls -> Cleveland, A* over world.json trail lines, joins within 6 m) into src/interact/data/loop_route.json.
Same algorithm as game/interact/loop.gd. Output: {route:[[x,z],..], cp:[idx,idx,idx], junctions:[idx..]}"""
import json, heapq, math, os
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
w = json.load(open(f'{ROOT}/game/data/world.json'))
JOIN = 6.0
pts, grid, adj = [], {}, {}
def key(v): return (math.floor(v[0] / JOIN), math.floor(v[1] / JOIN))
for l in w['trail']:
    prev = -1
    for q in l:
        v = (q[0], q[1]); k = key(v); same = -1
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for j in grid.get((k[0] + dx, k[1] + dz), []):
                    if math.dist(pts[j], v) < JOIN: same = j
        if same < 0:
            pts.append(v); same = len(pts) - 1; grid.setdefault(k, []).append(same); adj[same] = set()
        if prev >= 0 and prev != same: adj[prev].add(same); adj[same].add(prev)
        prev = same
def closest(v): return min(range(len(pts)), key=lambda i: math.dist(pts[i], v))
def astar(a, b):
    o = [(0, a)]; g = {a: 0}; came = {}
    while o:
        _, c = heapq.heappop(o)
        if c == b:
            p = [c]
            while c in came: c = came[c]; p.append(c)
            return p[::-1]
        for n in adj[c]:
            ng = g[c] + math.dist(pts[c], pts[n])
            if ng < g.get(n, 1e18): g[n] = ng; came[n] = c; heapq.heappush(o, (ng + math.dist(pts[n], pts[b]), n))
    return []
unity = (-1088.7, -736.1); falls = (0.0, 60.0); clev = (1257.9, -100.8)
ends = [unity, falls, clev]
path, cp = [], []
for i in range(2):
    leg = astar(closest(ends[i]), closest(ends[i + 1]))
    assert leg, 'no trail path'
    if i == 1: leg = leg[1:]
    else: cp.append(0)
    path += leg; cp.append(len(path) - 1)
route = [[round(pts[i][0], 1), round(pts[i][1], 1)] for i in path]
junc = [k for k, i in enumerate(path) if len(adj[i]) >= 3]
os.makedirs(f'{ROOT}/web3/src/interact/data', exist_ok=True)
json.dump({'route': route, 'cp': cp, 'junctions': junc}, open(f'{ROOT}/web3/src/interact/data/loop_route.json', 'w'), separators=(',', ':'))
L = sum(math.dist(route[i], route[i + 1]) for i in range(len(route) - 1))
print('route pts', len(route), 'length m', round(L), 'cp', cp, 'junctions', len(junc))
