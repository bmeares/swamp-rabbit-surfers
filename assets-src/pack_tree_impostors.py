"""Pack sixteen Cycles views and their Godot-space normals into runtime atlases."""
from pathlib import Path
import sys,json,hashlib,math
from PIL import Image
root=Path(__file__).resolve().parents[1];folder=root/'.claude/mailbox/game-v2-unreal/evidence/codex-impostor-frames';out=root/'game/assets/v2/foliage';reports=[]
for name in sys.argv[1:]:
    meta=json.loads((folder/(name+'.json')).read_text());maps={}
    for suffix in ['', '_normal']:
        atlas=Image.new('RGBA',(2048,1024),(0,0,0,0))
        for row in range(2):
            for col in range(8):
                frame=Image.open(folder/(name+f'_{row}_{col}'+suffix+'.png')).convert('RGBA');assert frame.size==(256,512)
                atlas.paste(frame,(col*256,row*512))
        path=out/(name+'_impostor'+suffix+'.png');atlas.save(path);maps['normal' if suffix else 'albedo']={'file':path.name,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()}
    meta.update(textures=maps,normal_space='Tree-local Godot XYZ encoded RGB = normal*.5+.5; load as linear/non-color, not sRGB. Rotate by tree instance transform, then normalize. Two-sided leaf normals face the sampled view.',quad_center_local=[0,meta['center_height_m'],0],root_pixel_y=[256+meta['center_height_m']/meta['frame_height_m']*512*math.cos(math.radians(e)) for e in [0,30]],frame_uv='u=(column+frame_u)/8; v=(row+frame_v)/2 with top-left image origin; clamp to frame interior to prevent neighboring-angle bleed',runtime='Alpha scissor .5. Disable sRGB on normal texture. Choose/blend nearest azimuth and elevation frames; preserve quad center and meter dimensions. Wind only on near/LOD1 geometry.')
    (out/(name+'_impostor.json')).write_text(json.dumps(meta,indent=2)+'\n');reports.append(meta)
(folder.parent/'codex-impostor-delivery-manifest.json').write_text(json.dumps(reports,indent=2)+'\n');print('IMPOSTORS_PACKED',len(reports))
