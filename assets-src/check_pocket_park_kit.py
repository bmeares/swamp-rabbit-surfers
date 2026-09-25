"""Name coverage, walkable shelter floors, outward collision and snap dimensions."""
from pathlib import Path
import json,hashlib,math,collections
import numpy as np
from validate_assets import read_glb,accessor
R=Path(__file__).resolve().parents[1];O=R/'game/assets/v2/props';E=R/'.claude/mailbox/game-v2-unreal/evidence';names=['park_sign','park_sign_county','little_free_library','gazebo','picnic_shelter','drinking_fountain','garden_bed','park_swing_set','dog_park_fence','flower_bed_edging'];reports=[]
def floor_y(tri,x,z):
 a,b,c=tri;den=(b[2]-c[2])*(a[0]-c[0])+(c[0]-b[0])*(a[2]-c[2])
 if abs(den)<1e-12:return None
 u=((b[2]-c[2])*(x-c[0])+(c[0]-b[0])*(z-c[2]))/den;v=((c[2]-a[2])*(x-c[0])+(a[0]-c[0])*(z-c[2]))/den;w=1-u-v
 return u*a[1]+v*b[1]+w*c[1] if min(u,v,w)>=-1e-7 else None
for name in names:
 d,b=read_glb(O/(name+'.glb'));meta=json.loads((E/f'codex-{name}.json').read_text())['metadata'];tris=[];components=[]
 for node in d['nodes']:
  if not node.get('name','').endswith('-colonly'):continue
  for p in d['meshes'][node['mesh']]['primitives']:
   v=np.asarray(accessor(d,b,p['attributes']['POSITION']));ix=np.asarray(accessor(d,b,p['indices'])).reshape(-1,3);ts=v[ix];tris.extend(ts);parents=list(range(len(ix)));seen={}
   def root(i):
    while parents[i]!=i:parents[i]=parents[parents[i]];i=parents[i]
    return i
   for i,tri in enumerate(ts):
    for xyz in tri:
     key=tuple(round(float(c),6) for c in xyz)
     if key in seen:parents[root(i)]=root(seen[key])
     else:seen[key]=i
   volumes=collections.defaultdict(float)
   for i,tri in enumerate(ts):volumes[root(i)]+=float(np.dot(tri[0],np.cross(tri[1],tri[2]))/6)
   assert all(value>1e-9 for value in volumes.values()),(name,node['name'],'inward/zero volume',volumes);components.extend(volumes.values())
 floor_samples=0
 if name in ['gazebo','picnic_shelter']:
  expected=meta['walk_floor_height_m'];r=1.20 if name=='gazebo' else 2.0;depth=1.20 if name=='gazebo' else 3.6
  for x in np.linspace(-r,r,9):
   for z in np.linspace(-depth,depth,9):
    heights=[h for t in tris if (h:=floor_y(t,x,z)) is not None and h<.30];assert heights and abs(max(heights)-expected)<1e-5,(name,x,z,heights);floor_samples+=1
    # Top floor support must face upward, not merely have a matching height.
    assert any((h:=floor_y(t,x,z)) is not None and abs(h-expected)<1e-5 and np.cross(t[1]-t[0],t[2]-t[0])[1]>0 for t in tris),(name,'inverted walking surface')
 if name=='dog_park_fence':
  marks={n['name']:n.get('translation',[0,0,0]) for n in d['nodes'] if 'mesh' not in n};assert math.dist(marks['snap_left'],marks['snap_right'])==2
 if name=='flower_bed_edging':
  for nm,a in [('snap_left',-.5),('snap_right',.5)]:
   n=next(n for n in d['nodes'] if n.get('name')==nm);wanted=[2*math.sin(a),0,2-2*math.cos(a)];assert math.dist(n['translation'],wanted)<1e-6;assert abs(n['rotation'][1]-math.sin(-a/2))<1e-6
  assert meta['arc_length_m']==meta['curve_radius_m']*meta['curve_angle_radians']==2
 reports.append({'name':name,'outward_closed_collision_components':len(components),'minimum_component_volume_m3':min(components),'upward_floor_samples':floor_samples})
source=R/'data/geo/parks.geojson';props=[f['properties'] for f in json.loads(source.read_text())['features']];atlas=json.loads((O/'park_names_atlas.json').read_text());assert [(p['name'],p.get('owner')) for p in props]==[(c['label'],c['owner']) for c in atlas['cells']];assert atlas['source_sha256']==hashlib.sha256(source.read_bytes()).hexdigest();assert len(atlas['name_to_cell'])==85;assert all(atlas['name_to_cell'][c['label']]==c['id'] for c in atlas['cells']);assert 'Ella Mae Logan Park' in atlas['name_to_cell'] and 'Henry Bacon McKoy Park' in atlas['name_to_cell']
report={'status':'PASS','park_name_count':85,'city_county_identical_cell_mapping':True,'source_names_owners_and_hash_exact':True,'park_source_sha256':atlas['source_sha256'],'assets':reports};(E/'codex-pocket-park-contract-check.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
