"""Greenville neighborhood archetypes; shared exact geometry for palette pairs."""
from pathlib import Path
import sys,math,json,struct,copy,hashlib,fcntl,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_cafe import box
from build_civic_v2 import quad,bevel,brick_box,marker
from build_storefronts import window
from build_museums import merge
from build_house_kit import slab,walk_quad,siding,gable_roof,hip_roof,rail as classic_rail
from neighborhood_houses import STYLES
from validate_assets import read_glb

def rail(g,x0,x1,y,z,turned=False):
 if not turned:return classic_rail(g,x0,x1,y,z)
 for zz in [z+.14,z+.94]:bevel(g,((x0+x1)/2,y,zz),(x1-x0,.075,.065),'white',.01)
 count=max(2,math.ceil((x1-x0)/.20))
 for i in range(1,count):
  x=x0+(x1-x0)*i/count;g.tube([(x,y,z+.18),(x,y,z+.53),(x,y,z+.90)],[.022,.039,.022],'white',sides=6)

def body(g,col,w,d,top,x=0,y=0,base=.45,brick=False):
 t=Geometry()
 if base<=.45:brick_box(t,(0,0,.225),(w,d,.45))
 if brick:brick_box(t,(0,0,(top+base)/2),(w,d,top-base))
 else:siding(t,w,d,base,top)
 merge(g,t,(x,y,0));box(col,(x,y,top/2),(w,d,top))
def roof(g,col,w,d,z,rise,x=0,y=0,hip=False,side=False):
 t,c=Geometry(),Geometry()
 if hip:hip_roof(t,c,w,d,z,rise)
 else:gable_roof(t,c,d if side else w,w if side else d,z,rise,trim=False)
 angle=math.pi/2 if side and not hip else 0
 merge(g,t,(x,y,0),angle);merge(col,c,(x,y,0),angle)
def windows(g,w,d,levels,entries,shutters=False,x0=0,y0=0):
 for side in range(4):
  t=Geometry();length=w if side%2==0 else d;depth=d if side%2==0 else w;count=max(2,round(length/2.8))
  for z in levels:
   for i in range(count):
    x=-length/2+(i+.5)*length/count
    if side==0 and z==levels[0] and any(abs(x+x0-e)<1.12 for e in entries):continue
    window(t,x,depth/2+.085,z,1.15,1.50,'painted')
    if shutters:
     for xx in (x-.78,x+.78):
      box(t,(xx,depth/2+.105,z),(.30,.07,1.56),'cloth')
      for j in range(9):box(t,(xx,depth/2+.15,z-.66+j*.16),(.26,.04,.035),'pants')
  merge(g,t,(x0,y0,0),side*math.pi/2)
def door(g,x,y,arched=False):
 if arched:
  ps=[(x-.55,y,.45),(x+.55,y,.45),(x+.55,y,2.1)]+[(x+.55*math.cos(a),y,2.1+.55*math.sin(a)) for a in [i*math.pi/16 for i in range(1,17)]]
  quad(g,ps,'wood',[(.5+(px-x)/1.2,(pz-.45)/2.3) for px,py,pz in ps])
  for side in [-1,1]:box(g,(x+side*.62,y,1.29),(.14,.15,1.68),'skin')
  for i in range(17):
   a=i*math.pi/16;g.rod((x+.62*math.cos(a),y-.08,2.1+.62*math.sin(a)),(x+.62*math.cos(a),y+.09,2.1+.62*math.sin(a)),.092,'skin',sides=4)
  for dx in [-.36,-.18,0,.18,.36]:box(g,(x+dx,y+.018,1.26),(.014,.025,1.60),'black')
 else:
  bevel(g,(x,y,1.58),(1.06,.14,2.26),'wood',.02)
  for z in [.95,1.59]:bevel(g,(x,y+.09,z),(.78,.025,.46),'paint',.012)
  box(g,(x,y+.09,2.27),(.76,.025,.43),'glass')
  for dx in [-.61,.61]:box(g,(x+dx,y,1.64),(.12,.18,2.38),'white')
  box(g,(x,y,2.86),(1.35,.18,.14),'white')
 g.ellipsoid((x-.36,y+.15,1.49),(.032,.031,.032),'chrome',segments=12,rings=6)
def deck(g,walk,roofcol,cx,width,y0,entries,turned=False,covered=True):
 yf=y0+2.2;brick_box(g,(cx,(y0+yf)/2,.21),(width,2.2,.42));walk_quad(walk,cx-width/2,cx+width/2,y0,yf,.45)
 for i in range(math.ceil(width/.13)):box(g,(cx-width/2+.065+i*.13,(y0+yf)/2,.445),(.12,2.2,.03),'wood')
 for x in entries:
  for i in range(3):
   h=.45-i*.15;lo=yf+i*.4;box(g,(x,lo+.2,h/2),(1.8,.4,h),'skin');walk_quad(walk,x-.9,x+.9,lo,lo+.4,h)
 if covered:
  cuts=[cx-width/2+.18]+[cx-width/2+i*width/math.ceil(width/3) for i in range(1,math.ceil(width/3))]+[cx+width/2-.18]
  cuts=[x for x in cuts if not any(abs(x-e)<.98 for e in entries)]
  for x in cuts:
   if turned:g.tube([(x,yf-.14,.45),(x,yf-.14,1.48),(x,yf-.14,1.65),(x,yf-.14,2.75),(x,yf-.14,3.08)],[.075,.075,.12,.075,.10],'white',sides=10)
   else:bevel(g,(x,yf-.14,1.77),(.17,.17,2.64),'white',.012)
   for z in [.52,3.02]:box(g,(x,yf-.14,z),(.29,.29,.14),'white')
  ps=[(cx-width/2-.3,y0,3.6),(cx+width/2+.3,y0,3.6),(cx+width/2+.3,yf+.3,3.12),(cx-width/2-.3,yf+.3,3.12)]
  slab(g,ps,.10,'rubber');slab(roofcol,ps,.10,'rubber');box(g,(cx,yf+.07,3.07),(width+.4,.15,.17),'white')
 # Rail only on uninterrupted porch segments, leaving every stair open.
 intervals=[(cx-width/2+.22,cx+width/2-.22)]
 for e in entries:
  intervals=[p for a,b in intervals for p in ((a,min(b,e-1)),(max(a,e+1),b)) if p[1]>p[0]+.05]
 for a,b in intervals:rail(g,a,b,yf-.14,.45,turned)
 return yf

def dormer(g,rc,x,y,z,w=2.1,h=1.65):
 box(g,(x,y-.7,z+h/2),(w,1.8,h),'paint');box(rc,(x,y-.7,z+h/2),(w,1.8,h));window(g,x,y+.23,z+h*.49,w*.59,h*.69,'painted');roof(g,rc,w,2,z+h,.85,x,y-.7)
def chimney(g,bc,x,y,z,h=2):
 brick_box(g,(x,y,z+h/2),(.86,.86,h));box(bc,(x,y,z+h/2),(.86,.86,h));bevel(g,(x,y,z+h+.03),(1.03,1.03,.16),'skin',.02);box(g,(x,y,z+h+.12),(.62,.62,.035),'black')
def fishscale(g,x,y,z,w,rise):
 # Individually scalloped overlapping timber shingles, clipped inside the gable.
 for row in range(int(rise/.20)-1):
  zz=z+.12+row*.20;half=w*.5*(1-(zz-z+.20)/rise)
  for k in range(-int(half/.22),int(half/.22)+1):
   xx=x+k*.22+(row%2)*.11
   if abs(xx-x)+.105>half:continue
   ps=[(xx-.105,y,zz+.20),(xx+.105,y,zz+.20)]+[(xx+.105*math.cos(a),y,zz+.065-.105*math.sin(a)) for a in [i*math.pi/6 for i in range(7)]]
   quad(g,ps,'cloth',[(.5+(px-xx)*4,(pz-zz)*3) for px,py,pz in ps])
def finish_pair(name,metadata):
 report=P.export('buildings',name,metadata);d,b=read_glb(P.OUT/'buildings'/(name+'.glb'));alt=name+'_alt';nd=copy.deepcopy(d)
 for im in nd['images']:im['uri']=im['uri'].replace(name,alt)
 for mat in nd['materials']:mat['name']=mat['name'].replace(name,alt)
 for node in nd['nodes']:
  if node.get('name')==name:node['name']=alt
 for mesh in nd['meshes']:
  if mesh.get('name')==name:mesh['name']=alt
 enc=json.dumps(nd,separators=(',',':')).encode();enc+=b' '*(-len(enc)%4);path=P.OUT/'buildings'/(alt+'.glb');path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(enc)+len(b))+struct.pack('<I4s',len(enc),b'JSON')+enc+struct.pack('<I4s',len(b),b'BIN\0')+b)
 P.reset();bpy.ops.import_scene.gltf(filepath=str(path));source=P.SOURCE/'buildings'/(alt+'.blend');bpy.ops.wm.save_as_mainfile(filepath=str(source))
 report=copy.deepcopy(report);report.update(asset=str(path.relative_to(P.ROOT)),source=str(source.relative_to(P.ROOT)),sha256=hashlib.sha256(path.read_bytes()).hexdigest(),bytes=path.stat().st_size);report['metadata']['palette']='alternate'
 for suffix,info in report['textures'].items():
  p=P.OUT/'buildings'/f'{alt}_{suffix}.png';info.update(file=str(p.relative_to(P.ROOT)),sha256=hashlib.sha256(p.read_bytes()).hexdigest())
 (P.EVIDENCE/f'codex-{alt}.json').write_text(json.dumps(report,indent=2)+'\n')
 with (P.SOURCE/'asset_manifest.json').open('r+') as f:
  fcntl.flock(f,fcntl.LOCK_EX);m=json.load(f);m['buildings/'+alt]=report;f.seek(0);json.dump(m,f,indent=2,sort_keys=True);f.write('\n');f.truncate()
 print('PALETTE_PAIR_EXACT',name,flush=True)

def build(style):
 P.reset();spec=STYLES[style];w,d,h=spec['size'];top=h+.45;g,bc,rc,walk=Geometry(),Geometry(),Geometry(),Geometry();entries=[-3,3] if style=='mill_duplex' else [0];levels=[2.2,5.5] if style in ('queen_anne','foursquare','colonial') else [2.2]
 if style=='split_level':
  body(g,bc,8,d,3.85,-4,brick=True);body(g,bc,8,d,5.15,4,base=1.75);brick_box(g,(4,0,.875),(8,d,1.75));roof(g,rc,8,d,3.97,1.15,-4,side=True);roof(g,rc,8,d,5.27,1.15,4,side=True)
  windows(g,8,d,[2.2],entries,x0=-4);windows(g,8,d,[3.5],[],x0=4)
  for x in [2,5.5]:window(g,x,d/2+.09,.94,1.7,.65,'painted')
  window(g,-4,d/2+.14,2.15,3.4,1.7,'painted')
 else:
  body(g,bc,w,d,top,brick=style in ('tudor_cottage','colonial'))
  if style=='colonial':siding(g,w+.03,d+.03,3.4,top)
  windows(g,w,d,levels,entries,style in ('colonial','cape_cod'))
  if style in ('foursquare','mill_cottage','mill_duplex'):roof(g,rc,w,d,top+.12,2.0 if style=='foursquare' else 1.65,hip=True)
  else:roof(g,rc,w,d,top+.12,4.2 if style=='tudor_cottage' else 3.1 if style=='queen_anne' else 3.4 if style=='cape_cod' else 2.5,side=style in ('colonial','cape_cod'))
 if style in ('queen_anne','foursquare','mill_cottage','mill_duplex'):yf=deck(g,walk,rc,-1.05 if style=='queen_anne' else 0,w+2.1 if style=='queen_anne' else w,d/2,entries,style=='queen_anne')
 else:yf=deck(g,walk,rc,0,3.6,d/2,entries,covered=style in ('colonial','split_level'))
 for i,x in enumerate(entries):
  door(g,x,d/2+.16,style=='tudor_cottage');lx=x+.88;lz=2.72;box(g,(lx,d/2+.26,lz),(.15,.14,.30),'black');g.ellipsoid((lx,d/2+.35,lz),(.055,.05,.10),'gold',segments=16,rings=8)
  suffix='' if i==0 else '_'+str(i+1)
  marker('entrance'+suffix,(x,d/2+.40,.45));marker('porch'+suffix,(x,d/2+1.3,.45));marker('light'+suffix,(lx,d/2+.45,lz));marker('stairs_entry'+suffix,(x,yf+1.2,0))
 if style=='queen_anne':
  # Octagonal turret grows from the right front corner; its roof dominates skyline.
  tx,ty=4.3,5.3;rad=1.85
  g.rod((tx,ty,0),(tx,ty,8.3),rad,'paint',sides=8);bc.rod((tx,ty,0),(tx,ty,8.3),rad,'paint',sides=8)
  for z in [.35,3.55,6.85,8.20]:g.rod((tx,ty,z),(tx,ty,z+.12),rad+.09,'white',sides=8)
  for k in range(8):
   a=(k+.5)*math.tau/8;nx,ny=math.sin(a),math.cos(a)
   for z in [2.1,5.5,7.45]:
    t=Geometry();window(t,0,rad*math.cos(math.pi/8)+.035,z,.68,1.4 if z<7 else .95,'painted');merge(g,t,(tx,ty,0),-a)
  g.rod((tx,ty,8.32),(tx,ty,11.6),rad+.28,'rubber',sides=16,radius2=.045);rc.rod((tx,ty,8.32),(tx,ty,11.6),rad+.28,'rubber',sides=16,radius2=.045)
  g.rod((tx,ty,11.55),(tx,ty,12.12),.035,'white',sides=8);g.ellipsoid((tx,ty,11.91),(.10,.10,.10),'gold',segments=12,rings=6)
  # Wrap left porch continues to mid-depth, joined without a rail across the turn.
  brick_box(g,(-w/2-1.05,2,.21),(2.1,8,.42));walk_quad(walk,-w/2-2.1,-w/2,-2,6,.45)
  ps=[(-w/2,-2,3.6),(-w/2,6,3.6),(-w/2-2.4,6,3.12),(-w/2-2.4,-2,3.12)];slab(g,ps,.1,'rubber');slab(rc,ps,.1,'rubber')
  for yy in [-1.8,.7,3.2,5.7]:
   g.tube([(-7,yy,.45),(-7,yy,1.5),(-7,yy,1.68),(-7,yy,2.8),(-7,yy,3.1)],[.075,.075,.12,.075,.1],'white',sides=10)
  t=Geometry();rail(t,-1.8,5.7,0,.45,True);merge(g,t,(-7,0,0),math.pi/2)
  # Distinct off-centre fish-scale cross-gable above porch.
  roof(g,rc,3.9,2.2,7.30,2.8,-2.3,5.45);fishscale(g,-2.3,6.59,7.32,3.9,2.66);window(g,-2.3,6.62,8.3,.80,1.15,'painted')
 elif style=='foursquare':dormer(g,rc,0,3.8,7.62,2.9,1.30)
 elif style=='tudor_cottage':
  roof(g,rc,4.3,2.3,3.83,3.15,-2.45,3.9)
  for cx,ww,y,z,rise in [(0,w,d/2+.075,top,4.2),(-2.45,4.3,5.08,3.83,3.15)]:
   box(g,(cx,y,z+.07),(ww,.12,.15),'wood')
   for xx in [-ww*.25,0,ww*.25]:
    height=rise*(1-abs(xx)/(ww/2))-.15;box(g,(cx+xx,y,z+height/2),(.15,.12,height),'wood')
   for side in [-1,1]:g.rod((cx+side*ww*.48,y,z+.03),(cx,y,z+rise-.10),.075,'wood',sides=4)
  chimney(g,bc,4.0,1.0,2.8,4.8)
 elif style=='cape_cod':
  for x in [-2.7,2.7]:dormer(g,rc,x,3.6,4.3,1.65,1.45)
 elif style=='colonial':
  # Broad side porch, with an open access from main front porch area.
  t,tw,tr=Geometry(),Geometry(),Geometry();deck(t,tw,tr,0,5,-2,[0],covered=True);merge(g,t,(8,0,0),-math.pi/2);merge(walk,tw,(8,0,0),-math.pi/2);merge(rc,tr,(8,0,0),-math.pi/2)
  # Classical centred entry pediment and cornice dentils.
  roof(g,rc,3.0,1.7,3.55,.65,0,6.05)
  for i in range(47):box(g,(-5.8+i*.25,d/2+.10,top-.14),(.095,.19,.16),'white')
 elif style=='mill_duplex':
  box(g,(0,d/2+.02,1.7),(.14,.1,2.5),'white');marker('unit_divider',(0,0,.45))
 if style!='tudor_cottage':chimney(g,bc,-w*.30,-d*.23,top-.45,2.25 if style!='split_level' else 3.25)
 # Drains and eave trim make the rear and side approaches complete.
 for side in [-1,1]:
  g.rod((side*(w/2+.10),-d/2+.15,.06),(side*(w/2+.10),-d/2+.15,top+.08),.042,'steel',sides=10)
  for j in range(math.ceil(d/.65)):box(g,(side*(w/2+.16),-d/2+.2+j*.65,top-.08),(.55,.075,.15),'wood')
 P.mesh('shell-colonly',bc.v,bc.f);P.mesh('roof-colonly',rc.v,rc.f);P.mesh('porch-colonly',walk.v,walk.f)
 name='house_'+style;mat=P.material(name,P.OUT/'buildings');o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38))
 meta={'style':style,'palette':'primary','footprint_m':[w,d],'body_wall_height_m':top,'entrance_height_m':.45,'porch_projection_m':2.2,'stairs_projection_m':3.4,'entrance_x_m':entries,'features':spec['features'],'collision':'Closed body/roof, upward porch and step walking surfaces; exterior only. Decorative posts/rails excluded.','emission':'Warm window panes and porch fixtures, light empty per entrance.','double_sided':True,'neighborhood_group':1}
 finish_pair(name,meta)
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:]
 for style in STYLES if args==['all'] else args:build(style)
