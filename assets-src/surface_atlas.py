"""Deterministic PBR source atlas for authored hard surfaces, cloth and skin."""
from pathlib import Path
import json,math
import numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
REGIONS=['paint','dark_paint','rubber','steel','chrome','skin','hair','white','cloth','pants','gold','glass','leather','red','wood','black']
PALETTE=[(34,108,118),(24,39,49),(27,28,28),(108,113,116),(191,194,194),(182,128,96),(51,35,27),(215,215,199),(64,118,124),(43,52,61),(188,143,51),(51,91,106),(58,39,27),(162,43,31),(133,93,55),(13,16,19)]
def build(folder,stem,size=2048,overrides=None):
    folder=Path(folder);folder.mkdir(parents=True,exist_ok=True);n=size//4
    albedo=np.zeros((size,size,4),np.uint8);normal=np.zeros((size,size,3),np.uint8);orm=np.zeros((size,size,3),np.uint8)
    rng=np.random.default_rng(124);yy,xx=np.mgrid[:n,:n]
    for i,name in enumerate(REGIONS):
        x=i%4*n;y=i//4*n;color=(overrides or {}).get(name,PALETTE[i]);noise=rng.normal(0,1.4,(n,n))
        cloth=name in ('cloth','pants');height=np.sin(xx*math.pi/2)*np.cos(yy*math.pi/2)*(.015 if cloth else .002)
        if name=='wood':noise+=np.sin(xx*.09+np.sin(yy*.02))*8
        if name=='leather':noise+=rng.normal(0,2,(n,n))
        if name=='skin':noise*=.55
        a=np.empty((n,n,4),np.uint8)
        for c in range(3):a[:,:,c]=np.clip(color[c]+noise,0,255)
        a[:,:,3]=255;albedo[y:y+n,x:x+n]=a
        dy,dx=np.gradient(height);v=np.stack((-dx,dy,np.ones_like(dx)),axis=-1);v/=np.linalg.norm(v,axis=2)[:,:,None]
        normal[y:y+n,x:x+n]=((v*.5+.5)*255).astype(np.uint8)
        rough={'chrome':38,'steel':85,'glass':28,'paint':88,'dark_paint':105,'skin':140,'hair':160,'rubber':205,'cloth':210,'pants':200}.get(name,160)
        metallic=255 if name in ('steel','chrome','gold') else 0
        orm[y:y+n,x:x+n]=np.array([255,rough,metallic],np.uint8)
    for suffix,arr in [('albedo',albedo),('normal',normal),('orm',orm)]:Image.fromarray(arr).save(folder/(stem+'_'+suffix+'.png'))
    (folder/(stem+'_layout.json')).write_text(json.dumps({'size':size,'regions':{k:[i%4,i//4] for i,k in enumerate(REGIONS)},'origin':'top-left'},indent=2)+'\n')
if __name__=='__main__':
    root=ROOT/'game/assets/v2'
    build(root/'rider','rider_casual',overrides={'cloth':(57,105,111),'pants':(42,52,61)})
    build(root/'rider','rider_cycling',overrides={'cloth':(26,102,151),'pants':(25,30,38),'paint':(200,160,55)})
    build(root/'rider','rider_furman',overrides={'cloth':(69,45,92),'pants':(72,72,77),'paint':(69,45,92)})
    build(root/'vehicles','vehicle_atlas')
