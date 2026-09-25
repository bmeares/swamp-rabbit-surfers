"""Museum-specific original palettes, masonry and board-formed concrete."""
from pathlib import Path
import subprocess,sys,numpy as np
from PIL import Image
SRC=Path(__file__).resolve().parent;OUT=SRC.parent/'game/assets/v2/landmarks'
for name in sys.argv[1:]:
 subprocess.run([sys.executable,str(SRC/'build_civic_textures.py'),name],check=True)
 a=np.array(Image.open(OUT/(name+'_albedo.png')));n=np.array(Image.open(OUT/(name+'_normal.png')));o=np.array(Image.open(OUT/(name+'_orm.png')))
 def tint(index,delta):
  row,col=divmod(index,4);sl=np.s_[row*1024:(row+1)*1024,col*1024:(col+1)*1024];a[sl][:,:,:3]=np.uint8(np.clip(a[sl][:,:,:3].astype(float)+delta,0,255))
 if name=='childrens_museum_upstate':
  for i in [0,1]:tint(i,[36,60,50])
  for i,c in [(14,[225,183,40]),(8,[125,65,149]),(9,[55,154,173]),(13,[225,77,48])]:
   row,col=divmod(i,4);sl=np.s_[row*1024:(row+1)*1024,col*1024:(col+1)*1024];a[sl][:,:,:3]=c;o[sl]=[250,120,0];n[sl]=[128,128,255]
 elif name=='sigal_music_museum':
  for i in [0,1]:tint(i,[-16,-8,-4])
 elif name=='greenville_county_museum_of_art':
  rng=np.random.default_rng(889);yy,xx=np.mgrid[:1024,:1024]
  for i in [0,1]:
   row,col=divmod(i,4);sl=np.s_[row*1024:(row+1)*1024,col*1024:(col+1)*1024]
   noise=rng.normal(0,1.7,(1024,1024))+np.sin(xx*.15)*1.8;grain=np.sin(xx*.46+np.sin(yy*.015)*.25)*.022+rng.normal(0,.008,(1024,1024));groove=xx%171<3
   rgb=np.array([164,164,151] if i==0 else [131,135,126]);a[sl][:,:,:3]=np.uint8(np.clip(rgb+noise[:,:,None]-groove[:,:,None]*13,0,255));grain-=groove*.055
   dy,dx=np.gradient(grain);v=np.stack((-dx*2,dy*2,np.ones_like(dx)),axis=-1);v/=np.linalg.norm(v,axis=-1,keepdims=True);n[sl]=np.uint8((v*.5+.5)*255);o[sl]=[248,202,0]
 for suffix,arr in [('albedo',a),('normal',n),('orm',o)]:Image.fromarray(arr).save(OUT/(name+'_'+suffix+'.png'))
