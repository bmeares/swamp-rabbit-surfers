"""Original short-coat pigments with continuous brown/white markings."""
from pathlib import Path
import numpy as np
from PIL import Image
O=Path(__file__).resolve().parents[1]/'game/assets/v2/wildlife';a=np.array(Image.open(O/'bird_atlas_albedo.png'));N=512;yy,xx=np.mgrid[:N,:N];rng=np.random.default_rng(900);u=xx/N;v=1-yy/N
brown=np.array((137,87,50));white=np.array((225,221,209))
for i,c in [(15,brown),(7,(84,46,27)),(4,white),(0,brown),(2,brown)]:
 r,k=divmod(i,4);fur=rng.normal(0,1.5,(N,N));col=np.broadcast_to(c,(N,N,3)).copy().astype(float)
 if i==0:
  width=.026+.038*(1-v)**2;mask=np.abs(u-.25)<width+.005*np.sin(v*12);col[mask]=white
 if i==2:
  belly=(u>.61+.015*np.sin(v*17))&(u<.90+.014*np.sin(v*11))&(v>.18)&(v<.86)
  chest=(v>.71+.017*np.sin(u*24))&(u>.47)&(u<.995);col[belly|chest]=white
 a[r*N:(r+1)*N,k*N:(k+1)*N,:3]=np.uint8(np.clip(col+fur[:,:,None],0,255))
Image.fromarray(a).save(O/'dog_b_albedo.png');Image.new('RGB',(2048,2048),(128,128,255)).save(O/'dog_b_normal.png');Image.new('RGB',(2048,2048),(255,184,0)).save(O/'dog_b_orm.png')
