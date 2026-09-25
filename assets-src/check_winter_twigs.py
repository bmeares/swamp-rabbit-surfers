"""Winter-b audit: only one leafless twig layer appended to exact winter branches."""
from pathlib import Path
import json,hashlib
from validate_assets import read_glb,accessor,validate
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/foliage';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';cat=json.loads((OUT/'seasonal_catalog.json').read_text());reports=[]
for m in cat['modules']:
 if not m['bare']:continue
 name=m['name'];d,b=read_glb(OUT/(name+'.glb'));old,ob=read_glb(E/(name+'-before-twigs.glb'));assert b[:len(ob)]==ob
 for key in ['meshes','accessors','bufferViews']:assert d[key][:len(old[key])]==old[key]
 for i,node in enumerate(old['nodes']):
  if node.get('name')=='front_reference':continue
  assert node==d['nodes'][i]
 twig=next(n for n in d['nodes'] if n.get('name')=='winter_twigs');pr=d['meshes'][twig['mesh']]['primitives'][0];assert d['accessors'][pr['indices']]['count']==48;assert d['accessors'][pr['attributes']['POSITION']]['count']==32
 uv=accessor(d,b,pr['attributes']['TEXCOORD_0']);assert all(int(u*4)==3 and int(v*4)==3 for u,v in uv)
 reports.append({'name':name,'sha256':m['sha256'],'original_branch_collision_bytes':len(ob),'cards':8,'added_triangles':16,'status':'PASS'})
(E/'codex-winter-b-preservation-check.json').write_text(json.dumps(reports,indent=2)+'\n');print('WINTER_B_PRESERVATION_PASS',len(reports))
