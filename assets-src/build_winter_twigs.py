"""Winter-b: append eight fine leafless twig cards, preserving all bark/collision."""
from pathlib import Path
import math,random,json,struct,hashlib,fcntl
import numpy as np
from PIL import Image,ImageDraw
from validate_assets import read_glb,accessor,validate
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/foliage';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';R=random.Random(7113);N=1024
# One original leafless spray; no leaf-shaped silhouettes anywhere in this cell.
im=Image.new('RGBA',(N,N),(92,85,74,0));draw=ImageDraw.Draw(im)
def branch(a,b,width,depth):
 mid=((a[0]+b[0])/2+R.uniform(-10,10),(a[1]+b[1])/2+R.uniform(-10,10));shade=R.randrange(83,108);color=(shade+8,shade+3,shade-4,255);draw.line([a,mid,b],fill=color,width=max(1,width))
 if depth:
  vx=b[0]-a[0];vy=b[1]-a[1];length=math.hypot(vx,vy);angle=math.atan2(vy,vx)
  for t in [.38,.62,.84]:
   origin=(a[0]+vx*t,a[1]+vy*t)
   for side in [-1,1]:
    aa=angle+side*R.uniform(.30,.68);le=length*R.uniform(.27,.43);end=(origin[0]+math.cos(aa)*le,origin[1]+math.sin(aa)*le);branch(origin,end,max(1,width-1),depth-1)
for i in range(7):
 a=(512+R.uniform(-42,42),900-i*80);angle=-math.pi/2+R.uniform(-1.0,1.0);length=R.uniform(280,440);b=(a[0]+math.cos(angle)*length,a[1]+math.sin(angle)*length);branch(a,b,3,2)
# Fade to a clean alpha gutter so crossed planes do not expose rectangular edges.
bounds=im.getchannel('A').getbbox();spray=im.crop(bounds).resize((N-48,N-48),Image.Resampling.LANCZOS);im=Image.new('RGBA',(N,N),(92,85,74,0));im.paste(spray,(24,24))
a=np.array(im);yy,xx=np.mgrid[0:N,0:N];edge=np.minimum.reduce([xx,yy,N-1-xx,N-1-yy]);a[:,:,3][edge<18]=0;im=Image.fromarray(a)
for stem in ['foliage_atlas_winter','dogwood_atlas_winter']:
 for suffix,color in [('albedo',None),('normal',(128,128,255)),('orm',(250,190,0))]:
  p=OUT/(stem+'_'+suffix+'.png');atlas=Image.open(p).convert('RGBA' if suffix=='albedo' else 'RGB');atlas.paste(im if color is None else Image.new('RGB',(N,N),color),(3*N,3*N));atlas.save(p)
catpath=OUT/'seasonal_catalog.json';cat=json.loads(catpath.read_text());reports=[]
for m in cat['modules']:
 if not m['bare']:continue
 name=m['name'];p=OUT/(name+'.glb');backup=E/(name+'-before-twigs.glb')
 if not backup.exists():backup.write_bytes(p.read_bytes())
 d,b=read_glb(backup);buf=bytearray(b);summer=next(x for x in cat['modules'] if x['name']==name.replace('_winter','_summer'));lo,hi=summer['bounds_godot_m'];w=hi[0]-lo[0];dep=hi[2]-lo[2];h=hi[1];species=m['species'];start=h*{'willow_oak':.40,'red_maple':.34,'crepe_myrtle':.30,'dogwood':.26}[species];ch=h-start;pos=[];norm=[];uv=[];wind=[];idx=[]
 for j in range(8):
  angle=(j%4)*math.pi/4+.19;level=j//4;center=np.array([(lo[0]+hi[0])/2, start+ch*(.42 if level==0 else .67),(lo[2]+hi[2])/2]);right=np.array([math.cos(angle),0,math.sin(angle)]);width=min(w,dep)*(.98 if level==0 else .80);height=ch*.68
  for u,v in [(0,0),(1,0),(1,1),(0,1)]:
   q=center+right*(u-.5)*width+np.array([0,(v-.5)*height,0]);q=np.minimum(np.maximum(q,lo),hi);pos.append(tuple(float(x) for x in q));norm.append((-math.sin(angle),0,math.cos(angle)));uv.append(((3+.012+u*.976)/4,(3+.012+(1-v)*.976)/4));wind.append((.12+.10*v,0,0,1))
  k=j*4;idx.extend([(k,),(k+1,),(k+2,),(k,),(k+2,),(k+3,)])
 def add(rows,kind='VEC3',component=5126,target=34962):
  nonlocal_dummy=None
  buf.extend(b'\0'*(-len(buf)%4));offset=len(buf);dims={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[kind];fmt='<'+('f' if component==5126 else 'I')*dims
  for row in rows:buf.extend(struct.pack(fmt,*row))
  d['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':len(buf)-offset,'target':target});a={'bufferView':len(d['bufferViews'])-1,'componentType':component,'count':len(rows),'type':kind}
  if kind=='VEC3':a.update(min=[min(v[i] for v in rows) for i in range(3)],max=[max(v[i] for v in rows) for i in range(3)])
  d['accessors'].append(a);return len(d['accessors'])-1
 primitive={'attributes':{'POSITION':add(pos),'NORMAL':add(norm),'TEXCOORD_0':add(uv,'VEC2'),'COLOR_0':add(wind,'VEC4')},'indices':add(idx,'SCALAR',5125,34963),'material':0};mi=len(d['meshes']);d['meshes'].append({'name':'winter_twigs','primitives':[primitive]});ni=len(d['nodes']);d['nodes'].append({'name':'winter_twigs','mesh':mi});d['scenes'][d.get('scene',0)]['nodes'].append(ni)
 # Preserve the original front marker unless the decorative twig envelope extends it.
 ref=next(n for n in d['nodes'] if n.get('name')=='front_reference');ref['translation'][2]=min(ref['translation'][2],min(v[2] for v in pos));d.setdefault('extras',{}).update(winter_revision='b',twig_cards=8);d['buffers'][0]['byteLength']=len(buf);raw=json.dumps(d,separators=(',',':')).encode();raw+=b' '*(-len(raw)%4);buf+=b'\0'*(-len(buf)%4);p.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(raw)+len(buf))+struct.pack('<I4s',len(raw),b'JSON')+raw+struct.pack('<I4s',len(buf),b'BIN\0')+buf)
 r=validate(p);m.update(sha256=r['sha256'],triangles=r['triangles'],bounds_godot_m=r['bounds_m'],winter_revision='b',twig_cards=8,twig_triangles=16);reports.append({'name':name,'sha256':r['sha256'],'triangles':r['triangles'],'added_cards':8,'added_triangles':16})
catpath.write_text(json.dumps(cat,indent=2)+'\n');(E/'codex-winter-b-build.json').write_text(json.dumps(reports,indent=2)+'\n');print('WINTER_B_BUILT',len(reports))
