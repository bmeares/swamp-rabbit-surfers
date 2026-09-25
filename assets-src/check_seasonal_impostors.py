"""Audit all view frames, alpha agreement and bare-tree coverage at distance."""
from pathlib import Path
import json
import numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/foliage';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';items=json.loads((E/'codex-seasonal-impostor-manifest.json').read_text());reports=[]
for item in items:
 name=item['name'];a=np.array(Image.open(OUT/(name+'_impostor.png')).convert('RGBA'));n=np.array(Image.open(OUT/(name+'_impostor_normal.png')).convert('RGBA'));assert a.shape==n.shape==(1024,2048,4);assert np.array_equal(a[:,:,3],n[:,:,3]),name
 covers=[]
 for row in range(2):
  for col in range(8):
   mask=a[row*512:(row+1)*512,col*256:(col+1)*256,3]>127;assert mask.sum()>30,(name,row,col);covers.append(int(mask.sum()))
 if name.endswith('_winter') and not name.startswith(('southern_magnolia','loblolly_pine')):
  summer=np.array(Image.open(OUT/(name.removesuffix('_winter')+'_summer_impostor.png')).convert('RGBA'));ratio=float((a[:,:,3]>127).sum()/(summer[:,:,3]>127).sum());assert ratio<.40,(name,'winter canopy remains',ratio)
 else:ratio=None
 reports.append({'name':name,'frames':16,'opaque_pixels_per_frame':covers,'winter_to_summer_pixel_ratio':ratio,'albedo_normal_alpha':'exact'})
(E/'codex-seasonal-impostor-check.json').write_text(json.dumps({'status':'PASS','atlases':len(reports),'frames':len(reports)*16,'results':reports},indent=2)+'\n');print('SEASONAL_IMPOSTOR_CHECK_PASS',len(reports),'atlases',len(reports)*16,'views')
