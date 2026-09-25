"""Original turf, warning-track, concrete, brick and stadium-light PBR atlas."""
from pathlib import Path
import numpy as np
from PIL import Image
from surface_atlas import build
folder=Path(__file__).resolve().parents[1]/'game/assets/v2/landmarks';name='fluor_field'
build(folder,name,4096,{'paint':(55,83,35),'dark_paint':(68,97,42),'rubber':(30,42,36),'steel':(108,117,113),'chrome':(182,186,174),'skin':(153,148,134),'hair':(125,66,45),'white':(217,214,187),'cloth':(29,80,58),'pants':(34,95,65),'gold':(231,199,90),'glass':(50,65,64),'leather':(155,104,68),'red':(217,214,187),'wood':(103,79,51),'black':(13,24,22)})
a=np.array(Image.open(folder/(name+'_albedo.png')));n=np.array(Image.open(folder/(name+'_normal.png')));o=np.array(Image.open(folder/(name+'_orm.png')));e=np.zeros((4096,4096,3),np.uint8);rng=np.random.default_rng(315);yy,xx=np.mgrid[:1024,:1024]
for i in [0,1,5,6,12]:
 row,col=divmod(i,4);sl=np.s_[row*1024:(row+1)*1024,col*1024:(col+1)*1024];noise=rng.normal(0,3,(1024,1024));h=rng.normal(0,.014,(1024,1024))
 if i in [0,1]:
  noise+=np.sin(xx*.67+np.sin(yy*.05))*5;h+=.010*np.sin(xx*.9+yy*.4)
 if i==6:
  course=yy//21;bx=(xx+course%2*48)%96;by=yy%21;mortar=(bx<4)|(by<3);a[sl][:,:,:3]=np.where(mortar[:,:,None],np.array([139,131,113]),a[sl][:,:,:3]);h-=mortar*.05
 a[sl][:,:,:3]=np.clip(a[sl][:,:,:3].astype(float)+noise[:,:,None],0,255);dy,dx=np.gradient(h);v=np.stack((-dx*2,dy*2,np.ones_like(dx)),axis=-1);v/=np.linalg.norm(v,axis=-1,keepdims=True);n[sl]=np.uint8((v*.5+.5)*255);o[sl]=[247,221 if i in [0,1,12] else 188,0]
e[3072:4096,1024:2048]=[235,225,191];e[2048:3072,3072:4096]=[47,32,19] # white floodlight/score text, glass windows
for suffix,arr in [('albedo',a),('normal',n),('orm',o),('emissive',e)]:Image.fromarray(arr).save(folder/(name+'_'+suffix+'.png'))
