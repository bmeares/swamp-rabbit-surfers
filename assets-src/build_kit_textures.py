"""Original 2K masonry/paint architectural atlases for repeatable building kits."""
from pathlib import Path
import sys,numpy as np
from PIL import Image
from surface_atlas import build
OUT=Path(__file__).resolve().parents[1]/'game/assets/v2/buildings'
def generate(name):
 kind=name.split('_')[1];palette={'paint':(139,67,46),'dark_paint':(128,63,43),'rubber':(40,45,42),'steel':(91,101,96),'chrome':(178,182,170),'skin':(193,184,157),'hair':(57,76,42),'white':(219,214,192),'cloth':(33,70,60),'pants':(75,83,78),'gold':(244,213,146),'glass':(41,69,76),'leather':(118,104,82),'red':(241,218,172),'wood':(125,88,49),'black':(22,29,27)}
 if kind=='stone':palette.update(paint=(190,180,152),dark_paint=(184,174,148),cloth=(51,67,83))
 if kind=='painted':palette.update(paint=(137,166,157),dark_paint=(130,155,146),cloth=(62,76,96))
 if name.startswith('mill_'):palette.update(paint=(120,66,47),dark_paint=(117,65,47),steel=(97,108,101),chrome=(132,143,131),skin=(159,149,126))
 size=2048;cell=size//4;build(OUT,name,size,palette)
 a=np.array(Image.open(OUT/(name+'_albedo.png')));n=np.array(Image.open(OUT/(name+'_normal.png')));o=np.array(Image.open(OUT/(name+'_orm.png')));e=np.zeros((size,size,3),np.uint8);rng=np.random.default_rng(966);yy,xx=np.mgrid[:cell,:cell]
 coarse=np.asarray(Image.fromarray(rng.integers(0,255,(24,24),dtype=np.uint8)).resize((cell,cell),Image.Resampling.BICUBIC),float)/255-.5
 for i in [0,1,5,14]:
  row,col=divmod(i,4);sl=np.s_[row*cell:(row+1)*cell,col*cell:(col+1)*cell];noise=coarse*17+rng.normal(0,2,(cell,cell));h=coarse*.026+rng.normal(0,.006,(cell,cell))
  if i==1 and kind!='painted':
   bh=12 if kind=='brick' else 85;bw=48 if kind=='brick' else 171;course=yy//bh;bx=(xx+course%2*(bw//2))%bw;by=yy%bh;mortar=(bx<2)|(by<2)
   a[sl][:,:,:3]=np.where(mortar[:,:,None],np.array([150,138,112]) if kind=='brick' else np.array([132,128,112]),np.clip(a[sl][:,:,:3].astype(float)+noise[:,:,None],0,255));h-=mortar*.10
  else:a[sl][:,:,:3]=np.clip(a[sl][:,:,:3].astype(float)+noise[:,:,None],0,255)
  if i==14:h+=.024*np.sin(xx*.3+np.sin(yy*.012)*2)
  dy,dx=np.gradient(h);v=np.stack((-dx*2,dy*2,np.ones_like(dx)),axis=-1);v/=np.linalg.norm(v,axis=-1,keepdims=True);n[sl]=np.uint8((v*.5+.5)*255);o[sl]=[247,197,0]
 sl=np.s_[2*cell:3*cell,3*cell:4*cell];t=yy/(cell-1);glass=np.array([33,52,55])[None,None,:]*(1-t[:,:,None])+np.array([77,105,111])[None,None,:]*t[:,:,None];glass-=((yy%150)<6)[:,:,None]*10
 a[sl][:,:,:3]=np.uint8(glass);o[sl]=[251,62,75];n[sl]=[128,128,255];lit=(yy>cell*.15)&(yy<cell*.60);e[sl]=np.uint8(lit[:,:,None]*np.array([57,36,17]))
 e[2*cell:3*cell,2*cell:3*cell]=[246,211,154];e[3*cell:4*cell,cell:2*cell]=[130,88,43]
 for suffix,arr in [('albedo',a),('normal',n),('orm',o),('emissive',e)]:Image.fromarray(arr).save(OUT/(name+'_'+suffix+'.png'))
if __name__=='__main__':
 if sys.argv[1:]==['storefronts']:
  import shutil
  names=[f'storefront_{s}_{f}f' for s in ['brick','stone','painted'] for f in range(2,6)]+['storefront_brick_2f_narrow','storefront_painted_3f_narrow','storefront_brick_3f_corner','storefront_stone_4f_corner']
  for style in ['brick','stone','painted']:generate(f'storefront_{style}_atlas')
  for name in names:
   for suffix in ['albedo','normal','orm','emissive']:shutil.copyfile(OUT/f'storefront_{name.split("_")[1]}_atlas_{suffix}.png',OUT/f'{name}_{suffix}.png')
 elif sys.argv[1:]==['mills']:
  import shutil
  for style in ['brick','metal']:generate(f'mill_{style}_atlas')
  for name in ['mill_wing_12m','mill_wing_24m','mill_water_tower','mill_smokestack','mill_main_3f','mill_main_4f','mill_tower']:
   style='metal' if name=='mill_water_tower' else 'brick'
   for suffix in ['albedo','normal','orm','emissive']:shutil.copyfile(OUT/f'mill_{style}_atlas_{suffix}.png',OUT/f'{name}_{suffix}.png')
 else:
  for name in sys.argv[1:]:generate(name)
