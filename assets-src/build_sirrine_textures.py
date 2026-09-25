"""Original limestone, fieldstone, turf and painted metal stadium atlas."""
from pathlib import Path
import math
import numpy as np
from PIL import Image
from surface_atlas import build

OUT=Path(__file__).resolve().parents[1]/'game/assets/v2/landmarks';NAME='sirrine_stadium'
build(OUT,NAME,4096,{'paint':(221,222,212),'dark_paint':(109,114,107),
    'skin':(132,141,144),'steel':(113,130,138),'chrome':(202,215,225),
    'cloth':(71,107,46),'pants':(83,119,50),'glass':(50,73,78),
    'gold':(246,224,174),'white':(232,229,207),'red':(144,37,36),
    'wood':(105,79,51),'leather':(225,178,35),'rubber':(47,49,44),'black':(23,28,25)})
a=np.array(Image.open(OUT/f'{NAME}_albedo.png'));n=np.array(Image.open(OUT/f'{NAME}_normal.png'))
o=np.array(Image.open(OUT/f'{NAME}_orm.png'));e=np.zeros((4096,4096,3),np.uint8)
rng=np.random.default_rng(1936);yy,xx=np.mgrid[:1024,:1024]
def cell(i):
    r,c=divmod(i,4);return np.s_[r*1024:(r+1)*1024,c*1024:(c+1)*1024]
for i in [0,1,5,8,9]:
    noise=rng.normal(0,2.4,(1024,1024));height=noise*.009
    if i==5:height+=np.cos(yy*math.pi/16)*.045
    if i in [8,9]:noise+=np.sin(xx*.7+np.sin(yy*.5))*3
    a[cell(i)][:,:,:3]=np.clip(a[cell(i)][:,:,:3].astype(float)+noise[:,:,None],0,255)
    dy,dx=np.gradient(height);v=np.stack((-dx,dy,np.ones_like(dx)),axis=-1);v/=np.linalg.norm(v,axis=-1,keepdims=True)
    n[cell(i)]=np.uint8((v*.5+.5)*255);o[cell(i)]=[255,220 if i in [8,9] else 193,0]
# Periodic, irregular fieldstone cells. Nearest-site boundaries form mortar joints.
best=np.full((1024,1024),1e6);second=best.copy();owner=np.zeros((1024,1024),np.int16)
tones=[];index=0
for row in range(9):
    for col in range(11):
        cx=(col+.5+rng.uniform(-.32,.32)+(row%2)*.35)*1024/11%1024
        cy=(row+.5+rng.uniform(-.29,.29))*1024/9%1024
        dx=np.minimum(abs(xx-cx),1024-abs(xx-cx))/(1024/11)
        dy=np.minimum(abs(yy-cy),1024-abs(yy-cy))/(1024/9)
        dist=dx*dx+dy*dy
        replace=dist<best;second=np.where(replace,best,np.minimum(second,dist));best=np.minimum(best,dist);owner[replace]=index
        tones.append(np.array([113,119,111])+rng.uniform(-24,23)+rng.uniform(-7,7,3));index+=1
mortar=second-best<.046
grain=rng.normal(0,3.3,(1024,1024));crag=np.sin(xx*.035+np.cos(yy*.047))*5
rock=np.array(tones)[owner]+grain[:,:,None]+crag[:,:,None]
a[cell(1)][:,:,:3]=np.uint8(np.clip(np.where(mortar[:,:,None],np.array([70,77,73]),rock),0,255))
height=np.where(mortar,-.8,.10*np.sin(xx*.07)*np.cos(yy*.04))+grain*.014
dy,dx=np.gradient(height);v=np.stack((-dx*2,dy*2,np.ones_like(dx)),axis=-1);v/=np.linalg.norm(v,axis=-1,keepdims=True)
n[cell(1)]=np.uint8((v*.5+.5)*255);o[cell(1)]=[238,223,0]
# Bright aluminium benches and grey asphalt separate the structural materials.
o[cell(4)]=[255,63,245]
a[cell(2)][:,:,:3]=np.clip(np.array([73,82,87])+rng.normal(0,2,(1024,1024,1)),0,255);o[cell(2)]=[255,231,0]
# Alpha-cut chain-link swatch. Every other cell remains fully opaque.
wire=(abs((xx+2*yy)%64-32)<1.6)|(abs((xx-2*yy)%64-32)<1.6)
a[cell(6)][:,:,:3]=[151,169,179];a[cell(6)][:,:,3]=wire.astype(np.uint8)*255
o[cell(6)]=[255,80,230];n[cell(6)]=[128,128,255]
# Running-bond brick for the service building, separate from WPA fieldstone.
row=yy//24;mortar=((xx+(row%2)*48)%96<4)|(yy%24<3)
a[cell(14)][:,:,:3]=np.clip(np.array([131,73,54])+rng.normal(0,2,(1024,1024,1))-mortar[:,:,None]*22,0,255)
o[cell(14)]=[255,210,0]
e[cell(10)]=[255,234,191];o[cell(10)]=[255,90,0]
for suffix,arr in [('albedo',a),('normal',n),('orm',o),('emissive',e)]:Image.fromarray(arr).save(OUT/f'{NAME}_{suffix}.png')
