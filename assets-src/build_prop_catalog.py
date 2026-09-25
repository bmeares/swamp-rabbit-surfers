"""Measure owned street props and audit interchangeable streetlight LODs."""
from pathlib import Path
import sys,json
sys.path.insert(0,str(Path(__file__).resolve().parent))
from validate_assets import validate,read_glb,accessor
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/props';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence'
NAMES=['lamp_post_main_st','lamp_post_main_st_lod1','lamp_post_cobra','lamp_post_cobra_lod1','bench','bike_rack','trail_sign','mile_marker','picnic_table','food_truck','market_tent','bcycle_station','bcycle_bike','trail_counter']
modules=[];reports=[]
for name in NAMES:
 p=OUT/(name+'.glb')
 if not p.exists():continue
 r=validate(p);reports.append(r);d,b=read_glb(p);meta=json.loads((E/f'codex-{name}.json').read_text())['metadata'];markers={n['name']:n.get('translation',[0,0,0]) for n in d['nodes'] if 'mesh' not in n and n.get('name')!='front_reference'}
 if name.startswith('lamp_post_'):
  assert max(abs(markers['light'][i]-meta['light_godot_m'][i]) for i in range(3))<1e-6
  if name.endswith('_lod1'):
   near=OUT/(name.removesuffix('_lod1')+'.glb');qd,qb=read_glb(near)
   assert next(n for n in qd['nodes'] if n.get('name')=='light')==next(n for n in d['nodes'] if n.get('name')=='light')
   a=next(n for n in qd['nodes'] if n.get('name')=='structure-colonly');c=next(n for n in d['nodes'] if n.get('name')=='structure-colonly');pa=qd['meshes'][a['mesh']]['primitives'][0];pc=d['meshes'][c['mesh']]['primitives'][0]
   assert accessor(qd,qb,pa['indices'])==accessor(d,b,pc['indices'])
   for key in pa['attributes']:assert accessor(qd,qb,pa['attributes'][key])==accessor(d,b,pc['attributes'][key])
 maps={s:str((OUT/f'street_prop_atlas_{s}.png').relative_to(ROOT)) for s in ['albedo','normal','orm','emissive']}
 if meta.get('emission_texture'):
  maps['emissive']=str((OUT/meta['emission_texture']).relative_to(ROOT))
  assert d['materials'][0]['extensions']['KHR_materials_emissive_strength']['emissiveStrength']==meta['emission_strength']==4
 for suffix,path in maps.items():assert (OUT/f'{name}_{suffix}.png').read_bytes()==(ROOT/path).read_bytes()
 module={'name':name,'path':str(p.relative_to(ROOT)),'sha256':r['sha256'],'triangles':r['triangles'],'visual_bounds_godot_m':r['bounds_m'],'markers_godot_m':markers,'colliders':r['colliders'],'textures':maps,'metadata':meta}
 if name.startswith('lamp_post_'):module.update(light_type_hint='omni' if 'main_st' in name else 'spot_down',light_direction_godot=[0,-1,0],lod_suggested_distance_m=40)
 modules.append(module)
catalog={'schema_version':1,'units':'metres','up':'Y','front':'-Z','origin':'ground-centred prop base','material_note':'Shared street_prop_atlas 2K four-map set; Cobra lamps use dedicated cooler emissive map and strength 4; per-name copies are compatibility aliases. Prefer canonical paths.','modules':modules}
(OUT/'street_prop_catalog.json').write_text(json.dumps(catalog,indent=2)+'\n');(E/'codex-street-prop-validation.json').write_text(json.dumps(reports,indent=2)+'\n')
check={'checks':'PASS','modules':len(modules),'lamp_lod_pairs':2,'contract':'Budget/markers/ground/front/maps; exact light-node and collision geometry across both lamp LOD pairs; canonical texture aliases.'};(E/'codex-street-prop-catalog-check.json').write_text(json.dumps(check,indent=2)+'\n');print(json.dumps(check))
