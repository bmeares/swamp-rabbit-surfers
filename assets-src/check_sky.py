"""Validate panorama seams, lunar orientation and actual sampled phase lighting."""
from pathlib import Path
import sys,json,hashlib,math
import numpy as np
from PIL import Image,ImageDraw
sys.path.insert(0,str(Path(__file__).resolve().parent));from validate_assets import read_glb,accessor,validate
R=Path(__file__).resolve().parents[1];S=R/'game/assets/v2/sky';E=R/'.claude/mailbox/game-v2-unreal/evidence'
st=np.asarray(Image.open(S/'stars.png'));assert st.shape==(2048,4096,3);assert np.array_equal(st[:,0],st[:,-1]);assert np.all(st[0]==st[0,0]) and np.all(st[-1]==st[-1,0])
d,b=read_glb(S/'moon.glb');assert not any(n.get('name','').endswith(('-col','-colonly')) for n in d['nodes']);assert len(d['meshes'])==1
p=d['meshes'][0]['primitives'][0];pos=np.array(accessor(d,b,p['attributes']['POSITION']));uv=np.array(accessor(d,b,p['attributes']['TEXCOORD_0']));ns=np.array(accessor(d,b,p['attributes']['NORMAL']));assert len(accessor(d,b,p['indices']))==384
assert np.max(abs(pos[:,2]))<1e-6 and np.max(abs(ns-np.array([0,0,-1])))<1e-6
assert np.max(abs(uv[:,0]-(.5-pos[:,0]/2)))<1e-6 and np.max(abs(uv[:,1]-(.5-pos[:,1]/2)))<1e-6
al=np.asarray(Image.open(S/'moon_albedo.png')).astype(float)/255;n=np.asarray(Image.open(S/'moon_normal.png')).astype(float)/127.5-1;n/=np.linalg.norm(n,axis=2)[:,:,None];mask=al[:,:,3]>.5
assert n[1024,1536,0]>.4 and n[512,1024,1]>.4 and n[1024,1024,2]>.97
linear=np.where(al[:,:,:3]<=.04045,al[:,:,:3]/12.92,((al[:,:,:3]+.055)/1.055)**2.4)
canvas=Image.new('RGB',(1920,420),(3,5,10));draw=ImageDraw.Draw(canvas);fractions={}
for i,(label,phase) in enumerate([('New',0),('Waxing crescent',.125),('First quarter',.25),('Full',.5),('Last quarter',.75)]):
 a=phase*math.tau;sun=np.array([math.sin(a),0,-math.cos(a)]);lit=np.maximum(0,n@sun);fractions[label]=float(np.mean(lit[mask]>.01));rgb=linear*lit[:,:,None]*mask[:,:,None];srgb=np.where(rgb<=.0031308,rgb*12.92,1.055*rgb**(1/2.4)-.055);tile=Image.fromarray(np.clip(srgb*255,0,255).astype('uint8')).resize((360,360),Image.Resampling.LANCZOS);canvas.paste(tile,(i*384+12,10));draw.text((i*384+20,390),label,fill='white')
assert fractions['New']==0 and fractions['Full']>.99 and .48<fractions['First quarter']<.51 and .12<fractions['Waxing crescent']<.16
canvas.save(E/'codex-moon-phase-proof.png');report={'status':'PASS','glb':validate(S/'moon.glb'),'phase_lit_area':fractions,'checks':['exact equirectangular seam and constant poles','unit disk / front -Z / no collision / 128 triangles','actual GLB UV orientation and normals','actual texture phase sampled in linear space'],'hashes':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in S.iterdir() if p.suffix in ['.png','.glb']}};(E/'codex-sky-check.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report,indent=2))
