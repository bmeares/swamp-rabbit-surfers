"""Original weathered brick, membrane roofing and rust for Hampton Station."""
from pathlib import Path
import runpy,sys,subprocess
import numpy as np
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parents[1];NAME='hampton_station';OUT=ROOT/'game/assets/v2/landmarks'
sys.argv=['build_architecture_textures.py',NAME]
runpy.run_path(str(ROOT/'assets-src/build_architecture_textures.py'),run_name='__main__')
a=np.array(Image.open(OUT/f'{NAME}_albedo.png'));n=np.array(Image.open(OUT/f'{NAME}_normal.png'));o=np.array(Image.open(OUT/f'{NAME}_orm.png'))
e=np.zeros((4096,4096,3),np.uint8);yy,xx=np.mgrid[:1024,:1024];rng=np.random.default_rng(1919)
def cell(i):
    r,c=divmod(i,4);return np.s_[r*1024:(r+1)*1024,c*1024:(c+1)*1024]
# Pale replacement membrane with faint standing seams and dirt runoff.
dirty=np.sin(yy*.015)*3+rng.normal(0,1.2,(1024,1024));seam=(xx%128<4)
a[cell(2)][:,:,:3]=np.clip(np.array([190,189,171])+dirty[:,:,None]-seam[:,:,None]*14,0,255)
o[cell(2)]=[255,210,0]
# Rust mottling is an authored procedural map, not photographic imagery.
coarse=np.array(Image.fromarray(rng.integers(0,255,(36,36),dtype=np.uint8)).resize((1024,1024),Image.Resampling.BICUBIC),float)/255
rust=np.clip((coarse-.30)*2.1,0,1)
a[cell(12)][:,:,:3]=np.uint8(np.array([47,50,44])*(1-rust[:,:,None])+np.array([132,75,38])*rust[:,:,None])
o[cell(12)]=np.stack([np.full_like(rust,246),180+rust*40,(1-rust)*140],axis=-1).astype(np.uint8)
a[cell(6)][:,:,:3]=np.uint8(np.clip(np.array([62,103,43])+rng.normal(0,1.3,(1024,1024,1)),0,255));o[cell(6)]=[255,235,0]
a[cell(9)][:,:,:3]=np.uint8(np.clip(np.array([35,66,28])+rng.normal(0,2,(1024,1024,1)),0,255));o[cell(9)]=[255,245,0]
# Grey gravel, a few coarse pale stones, and restrained concrete variation.
gravel=rng.normal(0,10,(1024,1024))+np.asarray(Image.fromarray(rng.integers(0,255,(150,150),dtype=np.uint8)).resize((1024,1024),Image.Resampling.BILINEAR),float)*.14-18
a[cell(8)][:,:,:3]=np.uint8(np.clip(np.array([123,126,118])+gravel[:,:,None],0,255));o[cell(8)]=[245,240,0]
dy,dx=np.gradient(gravel*.018);v=np.stack((-dx,dy,np.ones_like(dx)),axis=-1);v/=np.linalg.norm(v,axis=-1,keepdims=True);n[cell(8)]=np.uint8((v*.5+.5)*255)
a[cell(5)][:,:,:3]=np.uint8(np.clip(np.array([158,161,152])+dirty[:,:,None]*1.5,0,255))
# Local repairs/soot are subtle, keeping the authored brick coursing underneath.
brick=a[cell(1)][:,:,:3].astype(float)
patch=((xx>140)&(xx<395)&(yy>245)&(yy<410))|((xx>720)&(yy>730)&(yy<840))
brick=brick*(1-.20*patch[:,:,None]);brick+=coarse[:,:,None]*7-3
a[cell(1)][:,:,:3]=np.uint8(np.clip(brick,0,255))
# Original black-and-white wall mural with a geometric railway/tank emblem.
mural=Image.new('RGB',(1024,142),(225,225,210));d=ImageDraw.Draw(mural)
d.rectangle((8,8,1015,133),outline=(28,32,31),width=3)
d.rectangle((20,18,173,124),fill=(25,29,28))
d.rectangle((69,32,123,64),fill=(224,225,211));d.polygon([(64,32),(96,20),(128,32)],fill=(224,225,211))
for pts in [[(72,62),(60,106)],[(120,62),(132,106)],[(72,65),(126,99)],[(120,65),(65,99)]]:d.line(pts,fill=(224,225,211),width=3)
d.line([(39,112),(150,112)],fill=(224,225,211),width=3)
font=subprocess.check_output(['fc-match','-f','%{file}','sans-serif:style=Bold'],text=True).strip()
d.text((205,23),'HAMPTON',font=ImageFont.truetype(font,61),fill=(26,30,29))
d.text((641,36),'STATION',font=ImageFont.truetype(font,47),fill=(26,30,29))
d.line([(208,102),(978,102)],fill=(26,30,29),width=3)
a[cell(13)][:,:,:3]=np.array(mural.resize((1024,1024),Image.Resampling.LANCZOS));n[cell(13)]=[128,128,255];o[cell(13)]=[255,230,0]
e[cell(10)]=[252,211,138];o[cell(10)]=[255,95,0]
for suffix,arr in [('albedo',a),('normal',n),('orm',o),('emissive',e)]:Image.fromarray(arr).save(OUT/f'{NAME}_{suffix}.png')
