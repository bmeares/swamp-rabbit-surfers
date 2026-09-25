"""Append new neighborhood houses after collision, access and exact-palette checks."""
from pathlib import Path
import sys,json,hashlib,collections,math
sys.path.insert(0,str(Path(__file__).resolve().parent))
from validate_assets import validate,read_glb,accessor
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/buildings';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence'
from neighborhood_houses import NAMES
if sys.argv[1:]:NAMES=sys.argv[1:]
batch='neighborhood-midcentury' if sys.argv[1:] else 'neighborhood-house'
CATALOG=OUT/'house_catalog.json'
original=json.loads(CATALOG.read_text());prior={m['name']:m for m in original['modules'] if m['name'] not in NAMES}
(E/f'codex-{batch}-prior-entries.json').write_text(json.dumps(prior,indent=2)+'\n')
def floor_height(tri,x,z):
 a,b,c=tri;den=(b[2]-c[2])*(a[0]-c[0])+(c[0]-b[0])*(a[2]-c[2])
 if abs(den)<1e-10:return None
 u=((b[2]-c[2])*(x-c[0])+(c[0]-b[0])*(z-c[2]))/den;v=((c[2]-a[2])*(x-c[0])+(a[0]-c[0])*(z-c[2]))/den;w=1-u-v
 return u*a[1]+v*b[1]+w*c[1] if min(u,v,w)>-1e-6 else None
modules=[];reports=[];samples=0;max_error=0
for name in NAMES:
 path=OUT/(name+'.glb');r=validate(path);reports.append(r);d,b=read_glb(path);meta=json.loads((E/f'codex-{name}.json').read_text())['metadata'];width,depth=meta['footprint_m'];markers={n['name']:n.get('translation',[0,0,0]) for n in d['nodes'] if any(n.get('name','')==k or n.get('name','').startswith(k+'_') for k in ['entrance','porch','light','stairs_entry'])}
 assert abs(markers['entrance'][1]-.45)<1e-6 and abs(markers['stairs_entry'][1])<1e-6
 floors=[];collision_bounds={}
 for node in d['nodes']:
  if not node.get('name','').endswith('-colonly'):continue
  coords=[]
  for p in d['meshes'][node['mesh']]['primitives']:
   vs=accessor(d,b,p['attributes']['POSITION']);ids=[i[0] for i in accessor(d,b,p['indices'])];coords+=vs;edges=collections.Counter()
   for i in range(0,len(ids),3):
    tri=[tuple(vs[k]) for k in ids[i:i+3]]
    if node['name']=='porch-colonly':floors.append(tri)
    else:
     for j in range(3):edges[tuple(sorted((tri[j],tri[(j+1)%3])))]+=1
   if node['name']!='porch-colonly':assert all(n>=2 and n%2==0 for n in edges.values()),(name,node['name'],'open collision')
  collision_bounds[node['name']]=[[min(v[i] for v in coords) for i in range(3)],[max(v[i] for v in coords) for i in range(3)]]
 for entryx in meta['entrance_x_m']:
  for offset in [-.6,0,.6]:
   for step in range(60):
    distance=.40+step*.05;expected=.45 if distance<2.60 else .30 if distance<3.0 else .15
    # Avoid exact stair edges, where both adjacent tread heights are valid.
    if min(abs(distance-v) for v in [2.6,3.0])<.001:continue
    values=[v for tri in floors if (v:=floor_height(tri,entryx+offset,-depth/2-distance)) is not None]
    assert values,(name,'unsupported porch approach',offset,distance)
    err=abs(max(values)-expected);assert err<1e-6,(name,distance,values,expected);samples+=1;max_error=max(max_error,err)
 if name.endswith('_alt'):
  primary_doc,primary_buf=read_glb(OUT/(name.removesuffix('_alt')+'.glb'));assert primary_buf==b,(name,'palette changes geometry buffer')
  for left,right in zip(primary_doc['meshes'],d['meshes']):assert left['primitives']==right['primitives']
  assert (OUT/(name+'_albedo.png')).read_bytes()!=(OUT/(name.removesuffix('_alt')+'_albedo.png')).read_bytes()
 modules.append({'name':name,'path':str(path.relative_to(ROOT)),'sha256':r['sha256'],'triangles':r['triangles'],'style':meta['style'],'palette':meta['palette'],'body_footprint_m':[width,depth],'visual_bounds_godot_m':r['bounds_m'],'lot_clearance_size_m':[r['bounds_m'][1][i]-r['bounds_m'][0][i] for i in [0,2]],'markers_godot_m':markers,'collision_bounds_godot_m':collision_bounds,'geometry_binary_sha256':hashlib.sha256(b).hexdigest(),'textures':{s:str((OUT/f'{name}_{s}.png').relative_to(ROOT)) for s in ['albedo','normal','orm','emissive']},'metadata':meta})
for m in modules:
 old=next((x for x in original['modules'] if x['name']==m['name'] and x['sha256']==m['sha256']),None)
 if old and 'lod1' in old:m['lod1']=old['lod1']
catalog=original;catalog['modules']=[*prior.values(),*modules]
CATALOG.write_text(json.dumps(catalog,indent=2)+'\n');(E/f'codex-{batch}-validation.json').write_text(json.dumps(reports,indent=2)+'\n')
assert {m['name']:m for m in catalog['modules'] if m['name'] in prior}==prior
check={'checks':'PASS','new_modules':len(modules),'preserved_prior_modules':len(prior),'palette_pairs_exact':len(NAMES)//2,'floor_samples':samples,'max_floor_height_error_m':max_error,'contract':'Budgets/markers/maps; closed body/roof collision; continuous porch/stair support along three approach lines per entrance; exact binary geometry across each palette pair; prior catalog records preserved.'}
(E/f'codex-{batch}-catalog-check.json').write_text(json.dumps(check,indent=2)+'\n');print(json.dumps(check))
