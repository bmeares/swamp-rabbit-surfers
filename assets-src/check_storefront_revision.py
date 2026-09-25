"""Prove revision-b preserves all data outside the requested sign/awning changes."""
from pathlib import Path
import json,sys,hashlib
sys.path.insert(0,str(Path(__file__).resolve().parent))
from validate_assets import read_glb,accessor,validate
from revise_storefronts import classify
ROOT=Path(__file__).resolve().parents[1];E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';OUT=ROOT/'game/assets/v2/buildings';BASE=E/'storefront-a-baseline'
checks=[]
for old in sorted(BASE.glob('*.glb')):
 name=old.stem;d,b=read_glb(old);new=OUT/old.name;q,c=read_glb(new);validate(new);_,p,_,groups,_=classify(d,b,name)
 assert c[:len(b)]==b,(name,'original buffers changed')
 assert q['materials'][0]==d['materials'][0] and q['images'][:len(d['images'])]==d['images']
 qp=next(m for m in q['meshes'] if m['name']==name)['primitives'][0]
 assert qp['attributes']==p['attributes']
 assert [v[0] for v in accessor(q,c,qp['indices'])]==groups['shell']
 # Exact original attribute arrays and exact retained index sequence prove every retained triangle record.
 for old_node in d['nodes']:
  new_node=next(n for n in q['nodes'] if n.get('name')==old_node.get('name'))
  assert {k:v for k,v in new_node.items() if not(old_node.get('name')=='sign' and k=='mesh')}==old_node,(name,old_node.get('name'),'node changed')
  if old_node.get('name','').endswith('-colonly'):assert q['meshes'][new_node['mesh']]==d['meshes'][old_node['mesh']]
 aw=next(m for m in q['meshes'] if m['name']=='awning')['primitives'][0]
 assert [v[0] for v in accessor(q,c,aw['indices'])]==groups['awning']
 for semantic in ['POSITION','NORMAL']:assert aw['attributes'][semantic]==p['attributes'][semantic]
 for mesh_name,count,default in [('sign',24,0),('awning',6,24)]:
  primitive=next(m for m in q['meshes'] if m['name']==mesh_name)['primitives'][0];coords=accessor(q,c,primitive['attributes']['TEXCOORD_0']);used={v[0] for v in accessor(q,c,primitive['indices'])}
  for choice in range(count):
   cell=choice if mesh_name=='sign' else 24+choice;dx=(cell%4-default%4)*.25;dy=(cell//4-default//4)*.125
   assert all(cell%4*.25<coords[k][0]+dx<(cell%4+1)*.25 and cell//4*.125<coords[k][1]+dy<(cell//4+1)*.125 for k in used),(name,mesh_name,choice,'UV escapes selected cell')
 for suffix in ['albedo','normal','orm','emissive']:
  style=name.split('_')[1];canonical=OUT/f'storefront_{style}_atlas_{suffix}.png';alias=OUT/f'{name}_{suffix}.png';assert canonical.read_bytes()==alias.read_bytes()
  source_report=json.loads((E/f'codex-{name}.json').read_text());assert hashlib.sha256(canonical.read_bytes()).hexdigest()==source_report['textures'][suffix]['sha256']
 checks.append({'name':name,'sha256':hashlib.sha256(new.read_bytes()).hexdigest(),'retained_shell_triangles_exact':len(groups['shell'])//3,'awning_geometry_triangles_exact':len(groups['awning'])//3,'removed_baked_letter_triangles':len(groups['old_sign'])//3,'original_buffer_bytes_unchanged':len(b),'colliders_and_marker_transforms':'exact'})
atlas=json.loads((OUT/'storefront_signs_atlas.json').read_text());assert sum(c['kind']=='sign' for c in atlas['cells'])>=24 and sum(c['kind']=='awning' for c in atlas['cells'])==6
assert len({tuple(c['uv_offset']) for c in atlas['cells']})==len(atlas['cells'])
report={'checks':'PASS','modules':len(checks),'contract':'Original binary prefix and all retained triangle attributes/indices exact; awning positions/normals exact; collider and marker records exact; canonical PBR materials/images unchanged;24signs/6awning cells.','assets':checks}
(E/'codex-storefront-b-identity-check.json').write_text(json.dumps(report,indent=2)+'\n');print('PASS',len(checks),'modules',sum(c['retained_shell_triangles_exact'] for c in checks),'exact shell triangles')
