"""Original warm granite and flow-oriented whitewater atlas; no photographic pixels."""
from pathlib import Path
import numpy as np,json,hashlib
from PIL import Image
R=Path(__file__).resolve().parents[1];O=R/'game/assets/v2/landmarks';E=R/'.claude/mailbox/game-v2-unreal/evidence';rng=np.random.default_rng(90328);N=2048

def noise(w,h,nx,ny=None):return np.asarray(Image.fromarray(rng.random((ny or nx,nx)).astype('float32')).resize((w,h),Image.Resampling.BICUBIC))
y,x=np.mgrid[:N,:N].astype(float)/N;fine=noise(N,N,1400);grain=noise(N,N,420);patch=noise(N,N,12);vein=noise(N,N,43);stone=(grain-.5)*28+(patch-.5)*24+(fine>.75)*26-(fine<.24)*24
A=np.zeros((N*2,N*2,3),np.uint8);NM=np.zeros_like(A);ORM=np.zeros_like(A)
for k,color in enumerate([(151,141,122),(78,78,65),(138,138,117),(114,105,87)]):
 rgb=np.array(color)[None,None,:]+stone[:,:,None];lichen=np.clip((patch*.6+vein*.4-.57)*4,0,.8) if k in [0,2] else np.zeros_like(x);rgb=rgb*(1-lichen[:,:,None])+np.array([152,157,123])[None,None,:]*lichen[:,:,None];streak=(np.sin(x*48+vein*2)*.5+.5)**14*np.clip(y-.15,0,1)*(.35 if k in [1,3] else .06);rgb*=1-streak[:,:,None]
 height=(grain-.5)*.026+(fine-.5)*.024+np.sin(y*65+patch*2)*.009;gy,gx=np.gradient(height);normal=np.stack([-gx*5,gy*5,np.ones_like(x)],axis=-1);normal/=np.linalg.norm(normal,axis=-1)[:,:,None];sl=np.s_[(k//2)*N:(k//2+1)*N,(k%2)*N:(k%2+1)*N];A[sl]=np.clip(rgb,0,255);NM[sl]=np.clip((normal*.5+.5)*255,0,255);ORM[sl]=np.stack([np.full_like(x,245),np.full_like(x,210 if k in [0,2] else 92),np.zeros_like(x)],axis=-1)
for suffix,array in [('albedo',A),('normal',NM),('orm',ORM)]:Image.fromarray(array).save(O/('falls_park_granite_'+suffix+'.png'))
# Each half of a 2048 square atlas is one tile: left=fall sheet, right=foam pool.
H,W=2048,1024;y,x=np.mgrid[:H,:W].astype(float);u=x/(W-1);v=y/(H-1);coarse=noise(W,H,65,20);streaks=noise(W,H,180,28);bubbles=noise(W,H,260,400);warp=noise(W,H,20,35);ridges=np.sin(u*570+warp*5+v*8)*.5+.5;sheet=np.clip(.42+.65*streaks+.15*bubbles-.5*np.maximum(0,.35-coarse)*3,0,1);sheet*=np.clip(np.minimum(u,1-u)*22,0,1)*np.clip(np.minimum(v,1-v)*20,0,1);sheet*=np.clip((coarse+.10)*1.6,.45,1);sheetcolor=np.clip(122+streaks*80+bubbles*38+ridges*12,0,245);height=streaks*.015+ridges*.004
poolnoise=noise(W,H,80,140);poolfine=noise(W,H,330,550);radius=np.sqrt(((u-.5)*2)**2+((v-.5)*2)**2);pool=np.clip((1-radius+.12*(poolnoise-.5))*8,0,1)*np.clip((poolnoise-.29)*3,0,1)*(.65+.35*poolfine);poolcolor=np.clip(215+poolfine*38,0,255)
a=np.zeros((H,2048,4),np.uint8);n=np.zeros((H,2048,3),np.uint8)
for tile,alpha,color,h in [(0,sheet,sheetcolor,height),(1,pool,poolcolor,poolnoise*.012+poolfine*.007)]:
 sl=np.s_[:,tile*W:(tile+1)*W];coverage=np.clip(alpha*(.88 if tile==0 else .75),0,1);alpha=(rng.random(alpha.shape)<coverage).astype(float);a[sl]=np.stack([color,color,np.clip(color+2,0,255),alpha*255],axis=-1).astype('uint8');gy,gx=np.gradient(h);normal=np.stack([-gx*18,gy*18,np.ones_like(gx)],axis=-1);normal/=np.linalg.norm(normal,axis=-1)[:,:,None];n[sl]=np.clip((normal*.5+.5)*255,0,255)
Image.fromarray(a).save(O/'falls_park_whitewater_albedo.png');Image.fromarray(n).save(O/'falls_park_whitewater_normal.png');Image.new('RGB',(2048,2048),(255,90,0)).save(O/'falls_park_whitewater_orm.png')
# Only the formerly teal water cell changes in the accepted shared atlas.
p=O/'falls_park_albedo.png';backup=E/'falls_park-albedo-before-falls3.png'
if not backup.exists():backup.write_bytes(p.read_bytes())
a=np.array(Image.open(backup));old=a.copy();sl=np.s_[2048:3072,3072:4096];variation=noise(1024,1024,35)-.5
for c,value in enumerate([68,70,48]):a[sl][:,:,c]=np.clip(value+variation*12,0,255)
Image.fromarray(a).save(p);mask=np.ones(a.shape[:2],bool);mask[sl]=False;assert np.array_equal(a[mask],old[mask]);print('FALLS3_TEXTURES_PASS')
