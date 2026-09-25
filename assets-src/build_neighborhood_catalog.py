"""Append verified neighborhood group assets to their owning catalogs."""
from pathlib import Path
import sys,json,hashlib,collections,math
from validate_assets import validate,read_glb,accessor
ROOT=Path(__file__).resolve().parents[1];E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';OUT=ROOT/'game/assets/v2'
def audit(path):
 report=validate(path);d,b=read_glb(path);closed=0;marks={};selectable=d.get('extras',{}).get('neighborhood_selectable',{})
 for n in d['nodes']:
  if 'mesh' not in n and n.get('name')!='front_reference':marks[n['name']]=n.get('translation',[0,0,0])
  if n.get('name') in selectable:marks[n['name']]=n.get('translation',[0,0,0])
  if not n.get('name','').endswith('-colonly') or n.get('name','').startswith(('entry-','porch-')):continue
  for p in d['meshes'][n['mesh']]['primitives']:
   vs=accessor(d,b,p['attributes']['POSITION']);ix=[v[0] for v in accessor(d,b,p['indices'])];edges=collections.Counter()
   for i in range(0,len(ix),3):
    tri=[tuple(vs[k]) for k in ix[i:i+3]]
    for j in range(3):edges[tuple(sorted((tri[j],tri[(j+1)%3])))]+=1
   assert all(v%2==0 and v>=2 for v in edges.values()),(path.stem,n['name'],'open collider');closed+=1
 for name,spec in selectable.items():
  atlas=json.loads((path.parent/spec['catalog']).read_text());node=next(n for n in d['nodes'] if n.get('name')==name);uv=[v for p in d['meshes'][node['mesh']]['primitives'] for v in accessor(d,b,p['attributes']['TEXCOORD_0'])];default=atlas['cells'][spec['default_cell']];assert len(uv)>=4
  for cell in atlas['cells']:
   for u,v in uv:
    u+=cell['uv_offset'][0]-default['uv_offset'][0];v+=cell['uv_offset'][1]-default['uv_offset'][1];assert cell['uv_offset'][0]<u<cell['uv_offset'][0]+cell['uv_scale'][0] and cell['uv_offset'][1]<v<cell['uv_offset'][1]+cell['uv_scale'][1],(name,cell['id'],u,v)
  assert not any(n.get('name')==name and n.get('name','').endswith('-colonly') for n in d['nodes'])
 return report,marks,closed

def main():
 group=int(sys.argv[1]);paths=[ROOT/p for p in sys.argv[2:]];cats={};reports=[]
 for path in paths:
  r,marks,closed=audit(path);meta=json.loads((E/f'codex-{path.stem}.json').read_text())['metadata'];target=path.parent/('street_prop_catalog.json' if path.parent.name=='props' else 'warehouse_catalog.json' if path.stem.startswith('warehouse_') else 'neighborhood_civic_catalog.json');cat=cats.setdefault(target,json.loads(target.read_text()) if target.exists() else {'schema_version':1,'units':'metres','up':'Y','front':'-Z','origin':'main footprint centre at ground','modules':[]});old=next((m for m in cat['modules'] if m['name']==path.stem),None);m={'name':path.stem,'path':str(path.relative_to(ROOT)),'sha256':r['sha256'],'triangles':r['triangles'],'visual_bounds_godot_m':r['bounds_m'],'markers_godot_m':marks,'colliders':r['colliders'],'textures':r['textures'],'metadata':meta}
  for key in ['footprint_m','total_floors']:
   if key in meta:m[key]=meta[key]
  if old and old['sha256']==r['sha256'] and 'lod1' in old:m['lod1']=old['lod1']
  cat['modules']=[x for x in cat['modules'] if x['name']!=path.stem]+[m];reports.append({**r,'closed_collider_components':closed})
 for p,c in cats.items():p.write_text(json.dumps(c,indent=2)+'\n')
 (E/f'codex-neighborhood-group{group}-validation.json').write_text(json.dumps({'status':'PASS','assets':reports},indent=2)+'\n');print('GROUP_CATALOG_PASS',group,len(reports))
if __name__=='__main__':main()
