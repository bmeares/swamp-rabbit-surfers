"""Original brick, limestone, plaza stone and reflective-glass civic PBR atlases."""
from pathlib import Path
import sys,numpy as np
from PIL import Image
from surface_atlas import build
folder=Path(__file__).resolve().parents[1]/'game/assets/v2/landmarks'
for name in sys.argv[1:]:
 build(folder,name,4096,{'paint':(132,67,47),'dark_paint':(133,69,49),'rubber':(41,48,45),'steel':(123,141,138),'chrome':(181,191,181),'skin':(194,185,156),'hair':(58,76,42),'white':(220,213,189),'cloth':(68,91,86),'pants':(50,68,69),'gold':(241,208,142),'glass':(44,79,88),'leather':(122,114,94),'red':(131,59,40),'wood':(112,83,50),'black':(20,28,29)})
 if name=='hughes_main_library':
  # A warm buff brick distinguishes the library from Peace Center's red masonry.
  im=np.array(Image.open(folder/(name+'_albedo.png')))
  im[:1024,:2048,:3]=np.clip(im[:1024,:2048,:3].astype(int)+np.array([22,31,15]),0,255)
  Image.fromarray(im).save(folder/(name+'_albedo.png'))
 a=np.array(Image.open(folder/(name+'_albedo.png')));n=np.array(Image.open(folder/(name+'_normal.png')));o=np.array(Image.open(folder/(name+'_orm.png')));e=np.zeros((4096,4096,3),np.uint8);rng=np.random.default_rng(441);yy,xx=np.mgrid[:1024,:1024]
 coarse=np.asarray(Image.fromarray(rng.integers(0,255,(32,32),dtype=np.uint8)).resize((1024,1024),Image.Resampling.BICUBIC),float)/255-.5
 for i in [0,1,5,12,14]:
  row,col=divmod(i,4);sl=np.s_[row*1024:(row+1)*1024,col*1024:(col+1)*1024];noise=coarse*19+rng.normal(0,2,(1024,1024));h=coarse*.025+rng.normal(0,.006,(1024,1024))
  if i==1:
   course=yy//24;bx=(xx+course%2*48)%96;by=yy%24;mortar=(bx<3)|(by<3)
   noise+=((course*17+(xx+course%2*48)//96*37)%23-11)*.9
   a[sl][:,:,:3]=np.where(mortar[:,:,None],np.array([147,135,114]),np.clip(a[sl][:,:,:3].astype(float)+noise[:,:,None],0,255));h-=mortar*.11
  else:a[sl][:,:,:3]=np.clip(a[sl][:,:,:3].astype(float)+noise[:,:,None],0,255)
  if i==14:h+=np.sin(xx*.18+np.sin(yy*.008)*2)*.024
  dy,dx=np.gradient(h);v=np.stack((-dx*2,dy*2,np.ones_like(dx)),axis=-1);v/=np.linalg.norm(v,axis=-1,keepdims=True);n[sl]=np.uint8((v*.5+.5)*255);o[sl]=[248,201 if i<2 else 183,0]
 # Single opaque PBR glass atlas retains skyline/ceiling variation at all times.
 sl=np.s_[2048:3072,3072:4096];glass=np.zeros((1024,1024,3));t=yy/1023
 glass[:]=np.array([31,56,59])[None,None,:]*(1-t[:,:,None])+np.array([74,113,122])[None,None,:]*t[:,:,None]
 glass+=((yy%310)<10)[:,:,None]*-15+coarse[:,:,None]*9
 a[sl][:,:,:3]=np.uint8(np.clip(glass,0,255));o[sl]=[251,51,85];n[sl]=[128,128,255]
 lit=((yy>130)&(yy<370)).astype(float)*(np.sin(xx*.022)*.12+.88)
 e[sl]=np.uint8(lit[:,:,None]*np.array([40,26,13]))
 e[2048:3072,2048:3072]=[250,211,148]
 for suffix,arr in [('albedo',a),('normal',n),('orm',o),('emissive',e)]:Image.fromarray(arr).save(folder/(name+'_'+suffix+'.png'))
