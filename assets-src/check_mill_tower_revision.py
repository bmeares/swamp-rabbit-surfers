"""Audit unchanged tower body/anchors while replacing the roof cap."""
from pathlib import Path
import sys,collections,json
sys.path.insert(0,str(Path(__file__).resolve().parent))
from validate_assets import read_glb,accessor,validate
ROOT=Path(__file__).resolve().parents[1];E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';p=ROOT/'game/assets/v2/buildings/mill_tower.glb';old,ob=read_glb(E/'codex-mill-tower-before-cap.glb');new,nb=read_glb(p)
def records(d,b,mesh,below=None):
 out=collections.Counter()
 for pr in mesh['primitives']:
  pos=accessor(d,b,pr['attributes']['POSITION']);norm=accessor(d,b,pr['attributes']['NORMAL']);uv=accessor(d,b,pr['attributes']['TEXCOORD_0']) if 'TEXCOORD_0' in pr['attributes'] else [()]*len(pos);ids=[v[0] for v in accessor(d,b,pr['indices'])]
  for i in range(0,len(ids),3):
   tri=ids[i:i+3]
   if below is not None and max(pos[k][1] for k in tri)>below:continue
   out[tuple(sorted(tuple(pos[k])+tuple(norm[k])+tuple(uv[k]) for k in tri))]+=1
 return out
om=next(m for m in old['meshes'] if m['name']=='mill_tower');nm=next(m for m in new['meshes'] if m['name']=='mill_tower');retained=records(old,ob,om,21.27);current=records(new,nb,nm);assert not(retained-current),'lower body changed'
for node in old['nodes']:
 if 'mesh' not in node and node.get('name')!='front_reference':assert node==next(n for n in new['nodes'] if n.get('name')==node.get('name'))
on=next(n for n in old['nodes'] if n.get('name')=='shell-colonly');nn=next(n for n in new['nodes'] if n.get('name')=='shell-colonly');assert records(old,ob,old['meshes'][on['mesh']])==records(new,nb,new['meshes'][nn['mesh']])
assert old['materials']==new['materials'] and old['images']==new['images']
r=validate(p);meta=json.loads((E/'codex-mill_tower.json').read_text())['metadata'];assert meta['roof_cap_height_m']>=3.5
r.update(checks='PASS: exact lower-body triangle records/shell collider/marker transforms/materials/images; taller closed cap; ordinary GLB checks',retained_lower_body_triangles=sum(retained.values()),roof_cap_height_m=meta['roof_cap_height_m'])
(E/'codex-mill-c-identity-check.json').write_text(json.dumps(r,indent=2)+'\n');print(r['sha256'],r['triangles'],r['retained_lower_body_triangles'])
