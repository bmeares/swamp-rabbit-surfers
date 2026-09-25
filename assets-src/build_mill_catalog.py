"""Measure mill modules and verify closed collision surfaces from final GLBs."""
from pathlib import Path
import json,sys,collections
sys.path.insert(0,str(Path(__file__).resolve().parent))
from validate_assets import validate,read_glb,accessor
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/buildings';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence'
modules=[];reports=[];edge_count=0
for name in ['mill_wing_12m','mill_wing_24m','mill_water_tower','mill_smokestack','mill_main_3f','mill_main_4f','mill_tower']:
 path=OUT/(name+'.glb');r=validate(path);reports.append(r);d,b=read_glb(path);meta=json.loads((E/f'codex-{name}.json').read_text())['metadata'];collisions={}
 for node in d['nodes']:
  if not node.get('name','').endswith('-colonly'):continue
  coords=[]
  for p in d['meshes'][node['mesh']]['primitives']:
   vs=accessor(d,b,p['attributes']['POSITION']);idx=[v[0] for v in accessor(d,b,p['indices'])];edges=collections.Counter()
   # Match exact positions since glTF duplicates vertices at normals/UV seams.
   for i in range(0,len(idx),3):
    tri=[tuple(vs[k]) for k in idx[i:i+3]]
    for j in range(3):edges[tuple(sorted((tri[j],tri[(j+1)%3])))]+=1
   # Touching sawtooth prisms can share boundary edges; all incidences must be even.
   assert all(n>=2 and n%2==0 for n in edges.values()),(name,node['name'],'open collider')
   edge_count+=len(edges);coords+=vs
  bounds=[[min(v[i] for v in coords) for i in range(3)],[max(v[i] for v in coords) for i in range(3)]];collisions[node['name']]=bounds
 if name.startswith('mill_wing_'):
  width=meta['footprint_m'][0];bounds=collisions['shell-colonly']
  assert all(abs(bounds[0][i]-[-width/2,0,-6][i])<1e-5 and abs(bounds[1][i]-[width/2,6,6][i])<1e-5 for i in range(3))
  assert abs(collisions['roof-colonly'][1][1]-8)<1e-5
 if name.startswith('mill_main_') or name=='mill_tower':
  width,depth=meta['footprint_m'];height=meta['wall_height_m'];bounds=collisions['shell-colonly']
  assert all(abs(bounds[0][i]-[-width/2,0,-depth/2][i])<1e-5 and abs(bounds[1][i]-[width/2,height,depth/2][i])<1e-5 for i in range(3))
  for side,x in [('left',-width/2),('right',width/2)]:
   for end,z in [('front',-depth/2),('rear',depth/2)]:
    marker=next(n for n in d['nodes'] if n.get('name')==f'corner_{side}_{end}');assert marker.get('translation',[0,0,0])==[x,0,z]
 canonical=meta['texture_stem'];maps={s:str((OUT/f'{canonical}_{s}.png').relative_to(ROOT)) for s in ['albedo','normal','orm','emissive']}
 for suffix in maps:assert (OUT/f'{name}_{suffix}.png').read_bytes()==(OUT/f'{canonical}_{suffix}.png').read_bytes()
 markers={n['name']:n.get('translation',[0,0,0]) for n in d['nodes'] if 'mesh' not in n and n.get('name') not in ['front_reference']}
 modules.append({'name':name,'path':str(path.relative_to(ROOT)),'sha256':r['sha256'],'triangles':r['triangles'],'footprint_m':meta['footprint_m'],'visual_bounds_godot_m':r['bounds_m'],'collision_bounds_godot_m':collisions,'markers_godot_m':markers,'textures':maps,'metadata':meta})
(OUT/'mill_catalog.json').write_text(json.dumps({'schema_version':1,'units':'metres','up':'Y','front':'-Z','snap_grid_m':1,'origin':'main footprint centre at ground','modules':modules},indent=2)+'\n')
(E/'codex-mill-validation.json').write_text(json.dumps(reports,indent=2)+'\n')
check={'checks':'PASS','modules':len(modules),'collision_edges_checked':edge_count,'contract':'Closed collision edges, wing/main/tower shell bounds, roof heights, corner markers, all7 budgets, required markers, canonical/compatibility maps.'}
(E/'codex-mill-catalog-check.json').write_text(json.dumps(check,indent=2)+'\n');print(json.dumps(check))
