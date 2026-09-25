"""Original cast-bronze, aged patina, stone and brick atlas for public-art studies."""
from pathlib import Path
import numpy as np
from PIL import Image,ImageFilter
from surface_atlas import build
O=Path(__file__).resolve().parents[1]/'game/assets/v2/props';build(O,'bronze_atlas',overrides={'steel':(72,64,47),'dark_paint':(47,47,37),'gold':(119,96,61),'white':(149,150,144),'wood':(121,72,52)})
rng=np.random.default_rng(626);p=O/'bronze_atlas_albedo.png';a=np.array(Image.open(p));normal=np.array(Image.open(O/'bronze_atlas_normal.png'));orm=np.array(Image.open(O/'bronze_atlas_orm.png'))
for cell,color in [(3,(72,64,47)),(1,(48,48,39)),(10,(116,92,58))]:
 x=cell%4*512;y=cell//4*512;coarse=Image.fromarray(rng.integers(0,256,(32,32),dtype='uint8')).resize((512,512),Image.Resampling.BICUBIC).filter(ImageFilter.GaussianBlur(9));coarse=np.asarray(coarse)/255;fine=rng.normal(0,1,(512,512));patina=np.clip((coarse-.48)*2.8,0,.55)
 for k in range(3):a[y:y+512,x:x+512,k]=np.clip(color[k]*(1-patina)+np.array([48,72,60])[k]*patina+fine*2.2,0,255)
 height=np.asarray(Image.fromarray(np.uint8(np.clip(128+fine*25,0,255))).filter(ImageFilter.GaussianBlur(1.1)))/255;dy,dx=np.gradient(height);v=np.stack([-dx*.5,dy*.5,np.ones_like(dx)],-1);v/=np.linalg.norm(v,axis=2)[...,None];normal[y:y+512,x:x+512]=np.uint8((v*.5+.5)*255);orm[y:y+512,x:x+512]=np.stack([np.full_like(coarse,255),130+coarse*35,np.full_like(coarse,240)],-1).astype('uint8')
# Red fired brick on the memorial steps: granular clay, without timber grain.
x,y=1024,1536;grain=rng.normal(0,3,(512,512));
for k,c in enumerate((121,72,52)):a[y:y+512,x:x+512,k]=np.uint8(np.clip(c+grain,0,255))
orm[y:y+512,x:x+512]=[255,218,0]
for suffix,data in [('albedo',a),('normal',normal),('orm',orm)]:Image.fromarray(data).save(O/f'bronze_atlas_{suffix}.png')
