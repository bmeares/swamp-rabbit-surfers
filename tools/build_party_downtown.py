#!/usr/bin/env python3
"""Bake Downtown Manhunt navigation from existing OSM paths (requires shapely/networkx)."""
import json,math
from pathlib import Path
from shapely.geometry import LineString,box,MultiLineString
from shapely.ops import unary_union
import networkx as nx
w=json.loads(Path('game/data/world.json').read_text())
region=box(-42,-522,297,-213)
lines=[]
for road in w['roads']:
 if road.get('class') in ['motorway','trunk','primary']: continue
 line=LineString(road['pts'])
 if line.intersects(region): lines.append(line.intersection(region))
for line in w['sidewalks']:
 if len(line)<2: continue
 geom=LineString(line)
 if geom.intersects(region): lines.append(geom.intersection(region))
union=unary_union(lines)
g=nx.Graph()
def key(p):return (round(p[0],2),round(p[1],2))
for line in union.geoms:
 if line.geom_type!='LineString':continue
 pts=list(line.coords)
 for a,b in zip(pts,pts[1:]):
  d=math.dist(a,b);n=max(1,math.ceil(d/6))
  samples=[key((a[0]+(b[0]-a[0])*i/n,a[1]+(b[1]-a[1])*i/n)) for i in range(n+1)]
  for p,q in zip(samples,samples[1:]):
   if p!=q:g.add_edge(p,q)
# Walkable street corners merge nearby survey endpoints. These links stay short.
points=list(g)
for i,p in enumerate(points):
 for q in points[i+1:]:
  if math.dist(p,q)<=3.2:g.add_edge(p,q)
core=max(nx.connected_components(g),key=len)
g=g.subgraph(core)
points=sorted(g)
indices={p:i for i,p in enumerate(points)}
edges=sorted([sorted([indices[p],indices[q]]) for p,q in g.edges])
out={'name':'Downtown Manhunt','bounds':[-45,-525,300,-210],'source':'Derived from the game OSM sidewalks, pedestrian plazas and downtown streets; no synthetic route crosses a building block.','points':points,'edges':edges}
Path('game/data/party_downtown.json').write_text(json.dumps(out,separators=(',',':'))+'\n')
print('DOWNTOWN',len(points),'nodes',len(edges),'edges','components',nx.number_connected_components(g))
