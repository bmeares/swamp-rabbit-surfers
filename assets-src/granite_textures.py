"""Original multiscale granite, mineral grain, wet stone and shaded moss maps."""
import numpy as np
from PIL import Image

def apply(folder,stem):
    a=np.array(Image.open(folder/(stem+'_albedo.png')));n=np.array(Image.open(folder/(stem+'_normal.png')));orm=np.array(Image.open(folder/(stem+'_orm.png')));rng=np.random.default_rng(4417);size=1024
    def noise(cells):
        q=rng.integers(0,255,(cells,cells),dtype=np.uint8);return np.asarray(Image.fromarray(q).resize((size,size),Image.Resampling.BICUBIC),dtype=float)/255
    fine=noise(512);grain=noise(170);patch=noise(10);vein=noise(34)
    mineral=(fine>.75)*22-(fine<.24)*20;stone=(grain-.5)*20+(patch-.5)*16+mineral
    h=(grain-.5)*.08+(fine-.5)*.075;dy,dx=np.gradient(h);normal=np.stack((-dx*4,dy*4,np.ones_like(dx)),axis=-1);normal/=np.linalg.norm(normal,axis=-1,keepdims=True);normal=np.uint8((normal*.5+.5)*255)
    for row,col,color,moss in [(0,3,(121,117,105),False),(1,0,(79,87,78),False),(3,3,(111,110,94),True)]:
        sl=np.s_[row*size:(row+1)*size,col*size:(col+1)*size]
        rgb=np.array(color)[None,None,:]+stone[:,:,None]
        if moss:
            mask=np.clip((patch*.72+vein*.28-.42)*4,0,.88)[:,:,None]
            moss_rgb=np.stack((55+grain*25,67+grain*28,31+grain*17),axis=-1);rgb=rgb*(1-mask)+moss_rgb*mask
            lichen=(fine>.73)&(patch<.38);rgb[lichen]=[150,158,125]
        a[sl][:,:,:3]=np.uint8(np.clip(rgb,0,255));n[sl]=normal
        orm[sl][:,:,2]=0;orm[sl][:,:,0]=180 if row==1 else 242;orm[sl][:,:,1]=np.uint8(np.clip((95 if row==1 else 205)+(grain-.5)*20,0,255))
    Image.fromarray(a).save(folder/(stem+'_albedo.png'));Image.fromarray(n).save(folder/(stem+'_normal.png'));Image.fromarray(orm).save(folder/(stem+'_orm.png'))
    # Octahedral upper hemisphere: dry crown in the center, damp flanks outside.
    yy,xx=np.mgrid[:size,:size];v=1-yy/(size-1);u=xx/(size-1)
    radial=np.abs((xx/(size-1)-.5)*2)+np.abs((yy/(size-1)-.5)*2)
    wet=np.clip((radial-.55)/.65,0,1);wet=wet*wet*(3-2*wet)
    dry=np.array([124,121,110])[None,None,:]+stone[:,:,None]
    damp=np.array([70,78,72])[None,None,:]+stone[:,:,None]*.55
    rgb=dry*(1-wet[:,:,None])+damp*wet[:,:,None]
    shade=np.exp(-((u-.25)/.22)**4);moss=np.clip((patch*.72+vein*.28-.45)*3.5,0,.8)*shade
    moss_rgb=np.stack((57+grain*24,69+grain*28,34+grain*16),axis=-1);rgb=rgb*(1-moss[:,:,None])+moss_rgb*moss[:,:,None]
    sl=np.s_[3072:4096,3072:4096];a[sl][:,:,:3]=np.uint8(np.clip(rgb,0,255))
    h=(grain-.5)*.027+(fine-.5)*.025;dy,dx=np.gradient(h);norm=np.stack((-dx*4,dy*4,np.ones_like(dx)),axis=-1);norm/=np.linalg.norm(norm,axis=-1,keepdims=True);n[sl]=np.uint8((norm*.5+.5)*255)
    orm[sl][:,:,0]=np.uint8(242-wet*62);orm[sl][:,:,1]=np.uint8(210-wet*115);orm[sl][:,:,2]=0
    Image.fromarray(a).save(folder/(stem+'_albedo.png'));Image.fromarray(n).save(folder/(stem+'_normal.png'));Image.fromarray(orm).save(folder/(stem+'_orm.png'))
