"""Append owned life-queue assets to category catalogs without replacing earlier entries."""
from pathlib import Path
import sys,json
from validate_assets import validate,read_glb
R=Path(__file__).resolve().parents[1];O=R/'game/assets/v2';M=json.loads((R/'assets-src/asset_manifest.json').read_text())
for spec in sys.argv[1:]:
 category,name=spec.split('/');path=O/category/(name+'.glb');r=validate(path);d,b=read_glb(path);report=M[spec];catalog=O/category/('street_prop_catalog.json' if category=='props' else 'life_catalog.json');c=json.loads(catalog.read_text()) if catalog.exists() else {'schema_version':1,'units':'metres','up':'Y','front':'-Z','modules':[]};old=next((m for m in c['modules'] if m['name']==name),None);item={'name':name,'path':report['asset'],'sha256':r['sha256'],'triangles':r['triangles'],'visual_bounds_godot_m':r['bounds_m'],'markers_godot_m':{n['name']:n.get('translation',[0,0,0]) for n in d['nodes'] if 'mesh' not in n and n.get('name') not in ['front_reference'] and not n.get('name','').endswith('_rig') and n.get('name') not in {d['nodes'][i].get('name') for skin in d.get('skins',[]) for i in skin['joints']}},'colliders':r['colliders'],'textures':report['textures'],'metadata':report['metadata']}
 lod=M.get(spec+'_lod1')
 if lod:item['lod1']={'path':lod['asset'],'sha256':lod['sha256'],'triangles':lod['triangles']}
 elif old and old.get('sha256')==r['sha256'] and old.get('lod1'):item['lod1']=old['lod1']
 c['modules']=[m for m in c['modules'] if m['name']!=name]+[item];catalog.write_text(json.dumps(c,indent=2)+'\n');print('REGISTERED',spec)
