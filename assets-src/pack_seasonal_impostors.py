"""Pack seasonal captures or byte-identical reusable views and record provenance."""
from pathlib import Path
import json,hashlib,math
from PIL import Image
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/foliage';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';FR=E/'codex-impostor-frames';plan=json.loads((E/'codex-seasonal-impostor-plan.json').read_text());reports=[]
# Pack each actual capture first so copies never depend on loop order.
for item in plan:
 name=item['name']
 for key,suffix in [('albedo_source',''),('normal_source','_normal')]:
  if item[key]!=name:continue
  atlas=Image.new('RGBA',(2048,1024),(0,0,0,0))
  for row in range(2):
   for col in range(8):
    im=Image.open(FR/(name+f'_{row}_{col}'+suffix+'.png')).convert('RGBA');assert im.size==(256,512);atlas.paste(im,(col*256,row*512))
  atlas.save(OUT/(name+'_impostor'+suffix+'.png'))
for item in plan:
 name=item['name'];source=item['albedo_source'];meta=json.loads(((FR/(name+'.json')) if source==name else (OUT/(source+'_impostor.json'))).read_text());maps={}
 for key,suffix in [('albedo_source',''),('normal_source','_normal')]:
  src=OUT/(item[key]+'_impostor'+suffix+'.png');dest=OUT/(name+'_impostor'+suffix+'.png')
  if src!=dest:dest.write_bytes(src.read_bytes())
  maps['normal' if suffix else 'albedo']={'file':dest.name,'sha256':hashlib.sha256(dest.read_bytes()).hexdigest(),'capture_source':item[key],'byte_shared':src!=dest}
 meta.update(source_glb='game/assets/v2/foliage/'+name+'.glb',textures=maps,season=name.rsplit('_',1)[-1],normal_space='Tree-local Godot XYZ encoded RGB = normal*.5+.5; linear/non-color. Rotate by instance transform and normalize.',quad_center_local=[0,meta['center_height_m'],0],root_pixel_y=[256+meta['center_height_m']/meta['frame_height_m']*512*math.cos(math.radians(e)) for e in [0,30]],frame_uv='u=(column+frame_u)/8; v=(row+frame_v)/2, top-left image origin. Clamp frame interior.',runtime='Alpha scissor .5, neutral seasonal tint (already authored color). Wind on near/LOD1 geometry only.')
 (OUT/(name+'_impostor.json')).write_text(json.dumps(meta,indent=2)+'\n');reports.append({'name':name,'source_glb':meta['source_glb'],'textures':maps,'tree_height_m':meta['tree_height_m'],'frame_width_m':meta['frame_width_m']})
(E/'codex-seasonal-impostor-manifest.json').write_text(json.dumps(reports,indent=2)+'\n');print('SEASONAL_IMPOSTORS_PASS',len(reports))
