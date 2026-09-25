"""Final delivery integrity: all eight catalogs, final GLBs/maps/sources/manifest."""
from pathlib import Path
import json,hashlib
from validate_assets import read_glb
R=Path(__file__).resolve().parents[1];E=R/'.claude/mailbox/game-v2-unreal/evidence';manifest=json.loads((R/'assets-src/asset_manifest.json').read_text());groups={i:[] for i in range(1,9)};lods=0;texturepaths=set();reports=[]
for rel in ['buildings/house_catalog.json','buildings/warehouse_catalog.json','buildings/neighborhood_civic_catalog.json','props/street_prop_catalog.json']:
 cat=json.loads((R/'game/assets/v2'/rel).read_text())
 for m in cat['modules']:
  group=m.get('metadata',{}).get('neighborhood_group')
  if not group:continue
  p=R/m['path'];key=p.parent.name+'/'+m['name'];record=manifest[key];sha=hashlib.sha256(p.read_bytes()).hexdigest();assert m['sha256']==record['sha256']==sha,(key,'catalog/manifest hash mismatch');assert m['triangles']==record['triangles'];assert (R/record['source']).is_file();d,b=read_glb(p)
  for im in d['images']:assert (p.parent/im['uri']).is_file();texturepaths.add(str((p.parent/im['uri']).relative_to(R)))
  for v in record['textures'].values():assert hashlib.sha256((R/v['file']).read_bytes()).hexdigest()==v['sha256'],(key,'texture mismatch',v['file']);texturepaths.add(v['file'])
  if 'lod1' in m:
   lp=R/m['lod1']['path'];ls=hashlib.sha256(lp.read_bytes()).hexdigest();lr=manifest[key+'_lod1'];assert m['lod1']['sha256']==lr['sha256']==ls;assert (R/lr['source']).is_file();lods+=1
  elif m['triangles']>3000:raise AssertionError((key,'missing required LOD1'))
  groups[group].append(m['name']);reports.append({'group':group,'name':m['name'],'sha256':sha,'lod1_sha256':m.get('lod1',{}).get('sha256')})
assert [len(groups[i]) for i in range(1,9)]==[16,5,3,3,6,3,4,10],groups
report={'status':'PASS','base_assets':len(reports),'lod1_assets':lods,'unique_texture_files':len(texturepaths),'groups':groups,'artifacts':reports};(E/'codex-neighborhood-final-integrity.json').write_text(json.dumps(report,indent=2)+'\n');print('NEIGHBORHOOD_FINAL_INTEGRITY',len(reports),'base',lods,'LOD1',len(texturepaths),'maps')
