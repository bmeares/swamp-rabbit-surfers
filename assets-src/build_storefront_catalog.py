"""Publish the measured storefront inventory and verify tiler-facing contracts."""
from pathlib import Path
import json,sys,math,hashlib
sys.path.insert(0,str(Path(__file__).resolve().parent))
from validate_assets import validate,read_glb,accessor
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/buildings';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence'
expected=[f'storefront_{s}_{f}f' for s in ['brick','stone','painted'] for f in range(2,6)]+['storefront_brick_2f_narrow','storefront_painted_3f_narrow','storefront_brick_3f_corner','storefront_stone_4f_corner']
modules=[];reports=[]
for name in expected:
 path=OUT/(name+'.glb');report=validate(path);reports.append(report);d,b=read_glb(path);source=json.loads((E/f'codex-{name}.json').read_text());meta=source['metadata'];w,depth=meta['footprint_m'];h=meta['roof_height_m']
 node=next(n for n in d['nodes'] if n.get('name')=='shell-colonly');pr=d['meshes'][node['mesh']]['primitives'][0];vs=accessor(d,b,pr['attributes']['POSITION']);bounds=[[min(v[i] for v in vs) for i in range(3)],[max(v[i] for v in vs) for i in range(3)]]
 assert max(abs(bounds[0][i]-[-w/2,0,-depth/2][i]) for i in range(3))<1e-5
 assert max(abs(bounds[1][i]-[w/2,h,depth/2][i]) for i in range(3))<1e-5
 markers={n['name']:n.get('translation',[0,0,0]) for n in d['nodes'] if n.get('name') in ['entrance','entrance_side','sign','sign_side','light','light_side']}
 assert abs(markers['entrance'][2]+depth/2+.4)<1e-5
 if name.endswith('_corner'):
  assert markers['entrance_side'][0]>w/2 and 'light_side' in markers
 canonical=meta['texture_stem'];maps={k:str((OUT/f'{canonical}_{k}.png').relative_to(ROOT)) for k in ['albedo','normal','orm','emissive']}
 for suffix in maps:assert (OUT/f'{name}_{suffix}.png').read_bytes()==(OUT/f'{canonical}_{suffix}.png').read_bytes(),(name,'compatibility texture differs',suffix)
 modules.append({'name':name,'path':str(path.relative_to(ROOT)),'sha256':report['sha256'],'triangles':report['triangles'],'footprint_m':[w,depth],'total_floors':meta['total_floors'],'roof_height_m':h,'style':meta['style'],'variant':'corner' if name.endswith('_corner') else 'narrow' if name.endswith('_narrow') else 'row','front_godot':'-Z','second_front_godot':meta['corner_second_front_godot'],'cornice_projection_m':.17,'facade_projection_m':1.19,'markers_godot_m':markers,'colliders':report['colliders'],'balcony_surfaces':meta['balconies']*(2 if name.endswith('_corner') else 1),'textures':maps,'texture_size':[2048,2048],'visual_bounds_m':report['bounds_m']})
for module in modules:
 module.update(revision='b',selectable_meshes={'sign':{'node':'sign','default_cell':0},'awning':{'node':'awning','default_cell':24}},selectable_atlas='game/assets/v2/buildings/storefront_signs_atlas.json')
catalog={'schema_version':2,'units':'metres','up':'Y','snap_grid_m':1,'origin':'shell footprint center at ground','placement_note':'Place shell edges using footprint, align fronts at -depth/2. Awnings and balconies project toward front; cornices project 0.17m. Corner second face is +X. Ground floor counts toward total_floors.','material_note':'Shells reference three shared four-map atlases, one per style. Separate sign/awning meshes use storefront_signs_atlas with independent UV offsets; sign node retains the former marker transform. Per-module NAME maps are byte-identical aliases for compatibility; prefer catalog canonical texture paths when overriding materials.','modules':modules}
(OUT/'storefront_catalog.json').write_text(json.dumps(catalog,indent=2)+'\n');(E/'codex-storefront-validation.json').write_text(json.dumps(reports,indent=2)+'\n');(E/'codex-storefront-catalog-check.json').write_text(json.dumps({'checks':'PASS','modules':len(modules),'styles':3,'shared_atlases':3,'triangles_min':min(v['triangles'] for v in modules),'triangles_max':max(v['triangles'] for v in modules),'contract':'Actual GLB shell bounds, front/side entrances, side lights, budgets, matching compatibility maps, all16 expected module names.'},indent=2)+'\n');print((E/'codex-storefront-catalog-check.json').read_text())
