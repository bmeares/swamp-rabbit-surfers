#!/usr/bin/env python3
"""Build central-city guidance from shared survey road/path vertices, not straight shortcuts.
Only shared vertices connect ways: bridges crossing a road do not become junctions.
Lengths stay in world metres internally; the UI formats feet and miles.
"""
from pathlib import Path
import json,math,collections
import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("game/data/story_routes.json")  # b36: real data build only with --write (docs/TESTING.md)
root=Path(__file__).resolve().parents[1]
w=json.loads((root/'game/data/world.json').read_text())
# A relocated road and both approaches move together. The trail keeps
# its separate guide vertices even when the two cross on the map.
spans=json.loads((root/'game/data/content/road_spans.json').read_text())['spans']
routes={key:line for s in spans.values() if s.get('reroute') for key,line in s['ribbons'].items()}
points=[];ids={};edges=[];names=[];ni={}
def node(p):
 k=tuple(round(v,1) for v in p)
 if k not in ids:ids[k]=len(points);points.append(k)
 return ids[k]
def way(pts,name):
 label=ni.setdefault(name,len(ni))
 for a,b in zip(pts,pts[1:]):
  if max(abs(a[0]),abs(a[1]),abs(b[0]),abs(b[1]))>12000:continue
  count=max(1,math.ceil(math.dist(a,b)/20))
  prev=node(a)
  for j in range(1,count+1):
   at=node([a[k]+(b[k]-a[k])*j/count for k in (0,1)])
   if at!=prev:edges.append([prev,at,label])
   prev=at
for r in w['roads']:
 if r['class'] not in ['motorway','motorway_link','trunk','trunk_link','construction','proposed']:
  p=r['pts']
  key='%d,%d|%d,%d'%tuple(round(v*10) for pt in (p[0],p[-1]) for v in pt)
  way(routes.get(key,p),r['name'] or 'Local street')
for pts in w['trail']:way(pts,'Swamp Rabbit Trail')
# The independently surveyed trail meets the Unity entrance street within 0.86m.
# Join this known at-grade entrance explicitly; never infer crossing junctions.
way([[-830.7,-469.2],[-830.0,-469.7]], "Unity Park trail entrance")
# b33 (Bennett: "the path to McHan St can also go through Falls Park"): the SRT runs under S Main St at the bridge, so the
# park is the way in. From S Main St at the Falls Park Dr signal round the restaurant's terrace, over the lawn and down to
# the SRT where the retaining wall lets it in, north of the Liberty Bridge: a 1 m grid search over the built game's
# colliders in December 2026 (no step over 0.36 m, no obstacle, a metre off the walls), then ridden by bike both ways.
# The SRT then leads south to Furman College Way (world.json, osm_to_world.furman_college_way) and up to the Howe St
# roundabout.
FALLS_PARK=[[-84.3,33.9],[-81.0,34.0],[-73.0,34.0],[-70.0,37.0],[-69.0,39.0],[-69.0,44.0],[-65.5,48.0],[-65.0,54.0],[-61.0,60.0],[-56.0,65.0],[-52.0,66.3],[-44.0,66.5],[-38.5,65.5],[-33.5,60.0],[-29.5,54.0],[-26.5,52.0],[-23.0,51.7],[-19.0,48.5],[-15.0,48.2],[-13.2,50.3]]
assert tuple(FALLS_PARK[0]) in ids and tuple(FALLS_PARK[-1]) in ids, 'Falls Park connector ends must be S Main / SRT vertices'
way(FALLS_PARK, "Falls Park")
# East-bank TD Stage walk: connect Japanese Dogwood Lane via Falls Park Trail (gis_441_0) onto the TD Stage east lawn
# so guidance reaches Steve Eager on the east bank instead of snapping to the west-bank SRT behind the stage wall.
fd=json.loads((root/'game/data/falls_district.json').read_text())
p441=next(p['pts'] for p in fd['paths'] if p.get('id')=='gis_441_0')
jdl_id=ni['Japanese Dogwood Lane']
jdl_pts={p for a,b,n in edges if n==jdl_id for p in (a,b)}
best_d,best_j,best_i=min((math.dist(points[j],p441[i]),j,i) for j in jdl_pts for i in range(len(p441)))
assert best_d<6.0, f'Japanese Dogwood Lane / gis_441_0 gap too wide: {best_d}'
way([list(points[best_j])]+p441[best_i:]+[[-74.8,-176.7]], "Falls Park")
# Keep the connected city network. Isolated paths get explicit final-approach guidance.
adj=collections.defaultdict(list)
for a,b,_ in edges:adj[a].append(b);adj[b].append(a)
seen=set();groups=[]
for p in range(len(points)):
 if p in seen:continue
 group={p};stack=[p];seen.add(p)
 while stack:
  for n in adj[stack.pop()]:
   if n not in seen:seen.add(n);group.add(n);stack.append(n)
 groups.append(group)
keep=max(groups,key=len);remap={old:i for i,old in enumerate(sorted(keep))}
d={'schema':1,'source':'world.json roads and trail, shared vertices only','points':[points[i] for i in sorted(keep)],'edges':[[remap[a],remap[b],n] for a,b,n in edges if a in keep and b in keep],'names':list(ni)}
(root/'game/data/story_routes.json').write_text(json.dumps(d,separators=(',',':'))+'\n')
print('STORY_ROUTES',len(d['points']),'points',len(d['edges']),'edges',len(groups),'components')
