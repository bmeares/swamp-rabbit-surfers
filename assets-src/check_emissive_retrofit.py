"""Byte-preservation audit for lighting fixtures appended to accepted GLBs."""
from pathlib import Path
import json
from validate_assets import read_glb,accessor,validate
from retrofit_emission import NAMES,ROOT,E,OUT
reports=[]
for name in NAMES:
 p=next(OUT.rglob(name+'.glb'));d,b=read_glb(p);old,ob=read_glb(E/(name+'-before-emission.glb'));assert b[:len(ob)]==ob
 for key in ['meshes','accessors','bufferViews']:
  assert d[key][:len(old[key])]==old[key],(name,key)
 assert d.get('skins')==old.get('skins') and d.get('animations')==old.get('animations')
 for i,node in enumerate(old['nodes']):
  actual=dict(d['nodes'][i]);expected=dict(node)
  if name=='greenlink_bus' and node.get('name')=='chassis':
   origchildren=expected.pop('children',[]);children=actual.pop('children',[]);assert children[:len(origchildren)]==origchildren
  assert actual==expected,(name,node['name'])
 r=validate(p);reports.append({'name':name,'sha256':r['sha256'],'preserved_binary_prefix_bytes':len(ob),'original_meshes':len(old['meshes']),'original_nodes':len(old['nodes']),'rig_and_animations_exact':d.get('skins')==old.get('skins') and d.get('animations')==old.get('animations'),'status':'PASS'})
(E/'codex-emissive-preservation-check.json').write_text(json.dumps(reports,indent=2)+'\n');print('EMISSIVE_PRESERVATION_PASS',len(reports))
