"""Original architectural stone/brick, grain and lit-window atlases."""
from pathlib import Path
import sys,numpy as np
from PIL import Image
from surface_atlas import build
folder=Path(__file__).resolve().parents[1]/'game/assets/v2/landmarks'
for name in sys.argv[1:]:
 build(folder,name,4096,{'paint':(139,66,44),'dark_paint':(122,60,42),'rubber':(43,45,42),'steel':(92,102,99),'chrome':(165,171,165),'skin':(173,164,143),'hair':(54,79,33),'white':(219,208,178),'cloth':(49,99,99),'pants':(59,69,59),'gold':(245,217,153),'glass':(61,75,75),'leather':(99,64,39),'red':(170,44,26),'wood':(134,99,58),'black':(21,29,29)})
 a=np.array(Image.open(folder/(name+'_albedo.png')));n=np.array(Image.open(folder/(name+'_normal.png')));o=np.array(Image.open(folder/(name+'_orm.png')));e=np.zeros((4096,4096,3),np.uint8)
 rng=np.random.default_rng(925);yy,xx=np.mgrid[:1024,:1024]
 coarse=np.asarray(Image.fromarray(rng.integers(0,255,(32,32),dtype=np.uint8)).resize((1024,1024),Image.Resampling.BICUBIC),float)/255-.5
 grain=rng.normal(0,1,(1024,1024))
 for i in [0,1,5,12,14]:
  row,col=divmod(i,4);sl=np.s_[row*1024:(row+1)*1024,col*1024:(col+1)*1024]
  height=coarse*.04+grain*.008;noise=coarse*25+grain*3
  if i==1:
   course=(yy//21);offset=(course%2)*48;bx=(xx+offset)%96;by=yy%21;mortar=(bx<4)|(by<3)
   noise+=((course*17+(xx+offset)//96*37)%23-11)*1.5
   a[sl][:,:,:3]=np.where(mortar[:,:,None],np.array([144,134,117]),np.clip(a[sl][:,:,:3].astype(float)+noise[:,:,None],0,255));height+=np.where(mortar,-.11,0)
  else:a[sl][:,:,:3]=np.clip(a[sl][:,:,:3].astype(float)+noise[:,:,None],0,255)
  if i==14:height+=.025*np.sin(xx*.17+np.sin(yy*.012)*3)
  dy,dx=np.gradient(height);v=np.stack((-dx*2,dy*2,np.ones_like(dx)),axis=-1);v/=np.linalg.norm(v,axis=-1,keepdims=True);n[sl]=np.uint8((v*.5+.5)*255);o[sl]=[244,205 if i<2 else 180,0]
 # Glass reflects daylight, while modest warm windows and bulbs read at night.
 e[2048:3072,3072:4096]=[62,39,17];e[2048:3072,2048:3072]=[255,194,112]
 for suffix,arr in [('albedo',a),('normal',n),('orm',o),('emissive',e)]:Image.fromarray(arr).save(folder/(name+'_'+suffix+'.png'))
