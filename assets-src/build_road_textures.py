"""Original, deterministic, tileable road and ground PBR image maps."""
from pathlib import Path
import math,json
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/roads';OUT.mkdir(parents=True,exist_ok=True)
N=2048;rng=np.random.default_rng(4903)

def noise(scale):
    s=max(2,N//scale);a=rng.integers(0,255,(s,s),dtype=np.uint8)
    if scale==1:return a.astype(np.float32)/255-.5
    im=Image.fromarray(np.tile(a,(3,3))).resize((N*3,N*3),Image.Resampling.BICUBIC).crop((N,N,N*2,N*2));return np.asarray(im,dtype=np.float32)/255-.5

def save(name,rgb,height,rough,alpha=None):
    # Height is in millimeters; one tile spans four meters, so preserve physical slope.
    dy=(np.roll(height,-1,axis=0)-np.roll(height,1,axis=0))/(8000/N)
    dx=(np.roll(height,-1,axis=1)-np.roll(height,1,axis=1))/(8000/N)
    normal=np.stack((-dx,dy,np.ones_like(dx)),axis=-1);normal/=np.linalg.norm(normal,axis=-1,keepdims=True)
    normal=np.uint8(np.clip((normal*.5+.5)*255,0,255))
    alpha=np.full((N,N),255,np.uint8) if alpha is None else alpha
    Image.fromarray(np.dstack((np.uint8(np.clip(rgb,0,255)),alpha))).save(OUT/(name+'_albedo.png'))
    Image.fromarray(normal).save(OUT/(name+'_normal.png'))
    cavity=np.clip(1+height*.055,.60,1);orm=np.stack((cavity*255,np.broadcast_to(rough,(N,N)),np.zeros((N,N))),axis=-1)
    Image.fromarray(np.uint8(np.clip(orm,0,255))).save(OUT/(name+'_orm.png'))

fine=noise(1);mid=noise(12);broad=noise(170)
asphalt=np.stack([49+fine*29+mid*12+broad*5,48+fine*28+mid*12+broad*5,46+fine*26+mid*11+broad*5],axis=-1)
y,x=np.mgrid[:N,:N];line=(abs(y-N*.5)<N*.014)&(x<N*.5)
paint=np.stack([214+fine*16,170+fine*15,58+fine*13],axis=-1);wear=(noise(2)>.39)&(noise(23)>.03);mask=line&~wear
rgb=asphalt.copy();rgb[mask]=paint[mask];height=fine*.8+mid*.35+mask*.35
save('srt_asphalt',rgb,height,214+fine*15)
# Edge paint is a separate alpha decal, not baked into the asphalt.
a=np.uint8(np.clip((.49-abs(y/N-.5))/.04,0,1)*255);a[wear]=np.uint8(a[wear]*.6)
rgb=np.stack([219+fine*12,215+fine*12,195+fine*10],axis=-1)
save('trail_edge_line',rgb,fine*.12,np.full((N,N),196),a)
# Running-bond brick units, 0.25 by 0.125 meters, tile perfectly over 4 m.
unitx=N//16;unity=N//32;row=y//unity;col=((x+(row%2)*unitx//2)//unitx)%16
bx=(x+(row%2)*unitx//2)%unitx;by=y%unity;edge=np.minimum.reduce([bx,unitx-1-bx,by,unity-1-by]);mortar=edge<3
palette=rng.uniform(.79,1.17,(32,16));variation=palette[row,col]
brick=np.stack([135*variation+fine*18+mid*9,66*variation+fine*12+mid*6,42*variation+fine*10+mid*5],axis=-1)
brick[mortar]=np.stack([81+fine*15,76+fine*15,65+fine*14],axis=-1)[mortar]
height=np.minimum(edge/4,1)*3+fine*.35;save('main_st_brick_pavers',brick,height-3,221+fine*12)
# One-meter concrete panels with narrow joints and restrained aggregate variation.
seam=(x%(N//4)<5)|(y%(N//4)<5);rgb=np.stack([155+fine*15+mid*9+broad*10,150+fine*14+mid*9+broad*9,138+fine*13+mid*8+broad*8],axis=-1);rgb[seam]*=.56
save('concrete_sidewalk',rgb,fine*.22-seam*3,220+fine*10)
# Wrapped irregular pebbles: draw neighboring tile copies to preserve all edges.
im=Image.new('RGB',(N,N),(66,65,58));h=Image.new('L',(N,N),0);d=ImageDraw.Draw(im);dh=ImageDraw.Draw(h)
for i in range(1800):
    cx,cy=rng.integers(0,N,2);rx,ry=rng.integers(12,35,2);a=rng.uniform(0,math.tau);v=int(rng.integers(77,156));color=(v+int(rng.integers(-8,16)),v+int(rng.integers(-6,9)),v-int(rng.integers(0,20)))
    pts=[(math.cos(t)*rx,math.sin(t)*ry) for t in np.linspace(0,math.tau,12,endpoint=False)]
    pts=[(px*math.cos(a)-py*math.sin(a),px*math.sin(a)+py*math.cos(a)) for px,py in pts]
    hval=int(rng.integers(150,255))
    for ox in [-N,0,N]:
        for oy in [-N,0,N]:
            poly=[(cx+px+ox,cy+py+oy) for px,py in pts];d.polygon(poly,fill=color);dh.polygon(poly,fill=hval)
base=np.asarray(im,dtype=np.float32);height=np.asarray(h.filter(ImageFilter.GaussianBlur(4)),dtype=np.float32)/255*14-8
save('river_rock',base+fine[:,:,None]*15,height,190+fine*20)
# Bark-chip mulch. Each chip is rotated, ridged and wrapped at tile boundaries.
im=Image.new('RGB',(N,N),(43,26,15));h=Image.new('L',(N,N),0);d=ImageDraw.Draw(im);dh=ImageDraw.Draw(h)
for i in range(6500):
    cx,cy=rng.integers(0,N,2);length,width=rng.uniform(10,43),rng.uniform(3,10);a=rng.uniform(0,math.tau);v=rng.uniform(.6,1.5)
    pts=[(-length/2,-width/2),(length*.4,-width*.6),(length/2,width*.3),(-length*.35,width/2)]
    pts=[(px*math.cos(a)-py*math.sin(a),px*math.sin(a)+py*math.cos(a)) for px,py in pts];color=tuple(int(q*v) for q in (100,58,29))
    hval=int(rng.integers(60,255))
    for ox in [-N,0,N]:
        for oy in [-N,0,N]:
            poly=[(cx+px+ox,cy+py+oy) for px,py in pts];d.polygon(poly,fill=color);dh.polygon(poly,fill=hval)
base=np.asarray(im,dtype=np.float32);height=np.asarray(h.filter(ImageFilter.GaussianBlur(.8)),dtype=np.float32)/255*6-4
save('mulch',base+fine[:,:,None]*13,height,238+fine*9)
print('WROTE six original PBR texture sets')
