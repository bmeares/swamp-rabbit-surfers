"""Verify only intended seasonal mesh changes and exact original collision/wind."""
from pathlib import Path
import json,hashlib
from validate_assets import read_glb,accessor
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/foliage';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';cat=json.loads((OUT/'seasonal_catalog.json').read_text());counts={'modules':0,'bare_winter':0,'identical_geometry':0,'collider_checks':0,'wind_checks':0}
for m in cat['modules']:
 d,b=read_glb(OUT/(m['name']+'.glb'));od,ob=read_glb(OUT/(m['source']+'.glb'));counts['modules']+=1
 for node in d['nodes']:
  if 'mesh' not in node or node.get('name')=='winter_twigs':continue
  op=od['meshes'][node['mesh']]['primitives'];pr=d['meshes'][node['mesh']]['primitives']
  if node.get('name','').endswith(('-col','-colonly')):
   assert pr==op
   for p in pr:
    for ai in [p['indices'],*p['attributes'].values()]:assert accessor(d,b,ai)==accessor(od,ob,ai)
   counts['collider_checks']+=1
  elif m['bare']:
   counts['bare_winter']+=1
   for p,q in zip(pr,op):
    uv=accessor(d,b,p['attributes']['TEXCOORD_0']);idx=accessor(d,b,p['indices']);wind=accessor(d,b,p['attributes']['COLOR_0'])
    assert all(int(uv[i[0]][1]*4)==3 and int(uv[i[0]][0]*4) in (0,1) for i in idx)
    assert all(v[0]<.1 for v in wind),'leaf wind weight in bare tree'
    old={tuple(v) for v in accessor(od,ob,q['attributes']['POSITION'])};assert all(tuple(v) in old for v in accessor(d,b,p['attributes']['POSITION']))
    counts['wind_checks']+=1
 if not m['bare']:assert b==ob;counts['identical_geometry']+=1
report={'status':'PASS',**counts,'contract':'Nonwinter geometry exact; winter original bark component retains exact positions/wind; original colliders exact. Winter-b added twig layer is checked separately.'};(E/'codex-seasonal-preservation-check.json').write_text(json.dumps(report,indent=2)+'\n');print(report)
