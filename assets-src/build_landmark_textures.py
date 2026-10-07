"""Original 4K atlas maps for authored landmark materials."""
from pathlib import Path
import sys,numpy as np
from PIL import Image
from surface_atlas import build
folder=Path(__file__).resolve().parents[1]/'game/assets/v2/landmarks'
for name in sys.argv[1:]:
    if name=='rusty_the_rabbit':
        build(folder,name,size=4096,overrides={'paint':(82,41,23),'dark_paint':(43,22,12),'gold':(106,54,29),'white':(202,197,170),'skin':(151,140,115)})
        rng=np.random.default_rng(487);n=1024;small=rng.integers(0,255,(64,64),dtype=np.uint8);broad=np.array(Image.fromarray(small).resize((n,n),Image.Resampling.BICUBIC),float)/255-.5
        p=folder/(name+'_albedo.png');a=np.array(Image.open(p));normal=np.array(Image.open(folder/(name+'_normal.png')));orm=np.array(Image.open(folder/(name+'_orm.png')))
        for row,col in [(0,0),(0,1),(2,2)]:
            sl=(slice(row*n,(row+1)*n),slice(col*n,(col+1)*n));noise=broad*18+rng.normal(0,3,(n,n));tile=a[sl][:,:,:3];tile[:]=np.clip(tile.astype(float)+noise[:,:,None],0,255)
            h=broad*.15+rng.normal(0,.015,(n,n));dy,dx=np.gradient(h);v=np.stack((-dx,dy,np.ones_like(dx)),axis=-1);v/=np.linalg.norm(v,axis=-1,keepdims=True);normal[sl]=np.uint8((v*.5+.5)*255);orm[sl]=[245,211,35]
        orm[:,:,2]=np.minimum(orm[:,:,2],35)
        Image.fromarray(a).save(p);Image.fromarray(normal).save(folder/(name+'_normal.png'));Image.fromarray(orm).save(folder/(name+'_orm.png'))
    elif name=='unity_atlas':build(folder,name,size=4096,overrides={'paint':(176,98,48),'dark_paint':(55,30,20),'gold':(150,82,38),'wood':(89,72,53),'skin':(151,141,119),'white':(192,191,170),'cloth':(79,130,155),'pants':(97,126,63),'red':(165,68,35)})
    elif name=='liberty_bridge':build(folder,name,size=4096,overrides={'paint':(195,202,197),'white':(169,170,159),'steel':(116,126,130)})
    elif name=='falls_park':
        build(folder,name,size=4096,overrides={'paint':(75,91,45),'dark_paint':(85,100,53),'rubber':(63,67,61),'steel':(121,117,101),'chrome':(89,96,88),'skin':(159,145,117),'hair':(67,45,26),'white':(191,195,176),'cloth':(153,85,135),'pants':(43,75,37),'gold':(218,175,43),'glass':(63,96,94),'leather':(123,150,146)})
        p=folder/(name+'_orm.png');a=np.array(Image.open(p));a[:,:,2]=0;a[:,:,1]=210;a[1024:2048,0:1024,0]=180;a[1024:2048,0:1024,1]=95;a[2048:3072,3072:4096,1]=65;Image.fromarray(a).save(p)
        p=folder/(name+'_albedo.png');a=np.array(Image.open(p));rng=np.random.default_rng(58)
        for row,col in [(0,0),(0,1),(0,2),(0,3),(1,0)]:
            tile=a[row*1024:(row+1)*1024,col*1024:(col+1)*1024,:3];noise=rng.normal(0,6,(1024,1024,1));tile[:]=np.clip(tile.astype(float)+noise,0,255)
        Image.fromarray(a).save(p)
        from granite_textures import apply
        apply(folder,name)
        # Dedicated otherwise-unused red tile supplies warm path bollard lenses.
        p=folder/(name+'_albedo.png');a=np.array(Image.open(p));a[3072:4096,1024:2048,:3]=[244,216,160];Image.fromarray(a).save(p)
        e=np.zeros((4096,4096,3),dtype=np.uint8);e[3072:4096,1024:2048]=[255,194,110];Image.fromarray(e).save(folder/(name+'_emissive.png'))
