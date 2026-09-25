"""Original fall leaf scatter atlas, eight alpha-cut decals at authored metre scale."""
from pathlib import Path
import random,math,json
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/roads';N=512;R=random.Random(4771)
albedo=Image.new('RGBA',(N*4,N*2),(72,44,21,0));normal=Image.new('RGB',albedo.size,(128,128,255));orm=Image.new('RGB',albedo.size,(250,205,0));cells=[]
for cell in range(8):
 im=Image.new('RGBA',(N,N),(72,44,21,0));d=ImageDraw.Draw(im);height=Image.new('L',(N,N),0);hd=ImageDraw.Draw(height);kind=['maple','willow','myrtle','mixed'][cell%4];count=30 if cell<4 else 85
 for i in range(count):
  species=R.choice(['maple','willow','myrtle']) if kind=='mixed' else kind;x=R.uniform(35,477);y=R.uniform(35,477);a=R.random()*math.tau;length=R.uniform(15,34);width=length*(.5 if species=='maple' else .10 if species=='willow' else .3)
  if species=='maple':shape=[(0,0),(-.3,.2),(-.85,.25),(-.65,.42),(-1,.58),(-.4,.56),(-.48,.87),(-.2,.78),(0,1.08),(.2,.78),(.48,.87),(.4,.56),(1,.58),(.65,.42),(.85,.25),(.3,.2)]
  else:shape=[(side*math.sin(t*math.pi)**.85,t) for side in [-1,1] for t in (np.linspace(0,1,18) if side<0 else np.linspace(1,0,18))]
  def pt(u,v):return (x+u*width*math.cos(a)-(v-.5)*length*math.sin(a),y+u*width*math.sin(a)+(v-.5)*length*math.cos(a))
  palette={'maple':(156,49,25),'willow':(145,99,43),'myrtle':(175,77,30)}[species];color=tuple(int(min(255,c*R.uniform(.75,1.18))) for c in palette)+(255,);poly=[pt(u,v) for u,v in shape];d.polygon(poly,fill=color);hd.polygon(poly,fill=R.randrange(85,150));d.line([pt(0,-.16),pt(0,1)],fill=(103,71,31,255),width=1);hd.line([pt(0,.1),pt(0,.94)],fill=190,width=2)
  for t in [.25,.45,.65]:
   for side in [-1,1]:d.line([pt(0,t),pt(side*.7*math.sin(math.pi*t),t+.12)],fill=tuple(min(255,c+18) for c in color[:3])+(255,),width=1)
 h=np.array(height.filter(ImageFilter.GaussianBlur(.8)),dtype=float)/255;dy,dx=np.gradient(h);vec=np.stack([-dx*2,dy*2,np.ones_like(h)],axis=-1);vec/=np.linalg.norm(vec,axis=-1)[:,:,None];nm=Image.fromarray(np.clip((vec*.5+.5)*255,0,255).astype(np.uint8));x=cell%4*N;y=cell//4*N;albedo.paste(im,(x,y));normal.paste(nm,(x,y));cells.append({'index':cell,'species':kind,'density':'sparse' if cell<4 else 'dense','leaf_count':count,'uv_top_left':[cell%4/4,cell//4/2],'uv_size':[.25,.5],'decal_size_m':[2,2]})
for suffix,im in [('albedo',albedo),('normal',normal),('orm',orm)]:im.save(OUT/f'leaf_litter_{suffix}.png')
(OUT/'leaf_litter_atlas.json').write_text(json.dumps({'size_px':[2048,1024],'alpha_cutoff':.5,'origin':'top-left image UV','surface_offset_m':.008,'collision':'none','cells':cells,'content':'Original procedurally drawn leaf silhouettes/veins; no photographs'},indent=2)+'\n');print('LEAF_LITTER_ATLAS_PASS',len(cells))
