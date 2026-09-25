"""Regional Craftsman, shotgun, ranch and Victorian exteriors with palette pairs."""
from pathlib import Path
import sys,math,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_cafe import box
from build_civic_v2 import quad,bevel,brick_box,marker
from build_storefronts import window
from build_museums import merge
from build_mill_kit import pitched_roof
DIMS={'craftsman':(8,10,3.6),'shotgun':(5,14,3.5),'ranch':(16,9,3.5),'victorian':(10,12,6.8)}
NAMES=[f'house_{s}'+alt for s in DIMS for alt in ['', '_alt']]
def slab(g,ps,thick,region):
 start=len(g.v);n=len(ps)
 for off in [0,-thick]:
  for x,y,z in ps:g.vert((x,y,z+off))
 faces=[tuple(range(n)),tuple(reversed(range(n,2*n)))]+[(i,n+i,n+(i+1)%n,(i+1)%n) for i in range(n)]
 for f in faces:g.face([start+i for i in f],[g.uv_at(region,.5+.48*math.cos(j*math.tau/len(f)),.5+.48*math.sin(j*math.tau/len(f))) for j in range(len(f))])
def walk_quad(g,x0,x1,y0,y1,z):
 ps=[(x0,y0,z),(x1,y0,z),(x1,y1,z),(x0,y1,z)];quad(g,ps,'wood')
def siding(g,w,d,z0,z1):
 box(g,(0,0,(z0+z1)/2),(w,d,z1-z0),'paint')
 for row in range(math.ceil((z1-z0)/.16)):
  z=z0+.08+row*.16
  for y in [-d/2,d/2]:box(g,(0,y,z),(w,.065,.146),'paint')
  for x in [-w/2,w/2]:box(g,(x,0,z),(.065,d,.146),'paint')
 for x in [-w/2,w/2]:
  for y in [-d/2,d/2]:box(g,(x,y,(z0+z1)/2),(.14,.14,z1-z0),'white')
def gable_roof(g,col,w,d,z,rise,cx=0,cy=0,trim=True):
 # Ridge runs along Y; roofing is a thin closed slab over painted gable ends.
 for side in [-1,1]:
  xa=side*(w/2+.50);ps=[(cx+xa,cy-d/2-.5,z-.04),(cx,cy-d/2-.5,z+rise),(cx,cy+d/2+.5,z+rise),(cx+xa,cy+d/2+.5,z-.04)];slab(g,ps,.10,'rubber')
  for y in [-d/2-.51,d/2+.51]:g.rod((cx+xa,cy+y,z-.09),(cx,cy+y,z+rise-.05),.045,'white',sides=4)
  for i in range(1,math.ceil((w/2+.5)/.30)):
   t=i*.30/(w/2+.5);x=side*(w/2+.5)*(1-t);zz=z-.04+t*(rise+.04)
   quad(g,[(cx+x-.006,cy-d/2-.48,zz+.005),(cx+x+.006,cy-d/2-.48,zz+.005),(cx+x+.006,cy+d/2+.48,zz+.005),(cx+x-.006,cy+d/2+.48,zz+.005)],'black')
 for yy in [-d/2,d/2]:
  start=len(g.v)
  for y in [cy+yy-.025,cy+yy+.025]:
   for x,zz in [(-w/2,z),(w/2,z),(0,z+rise-.12)]:g.vert((cx+x,y,zz))
  for f in [(0,2,1),(3,4,5),(0,3,5,2),(1,2,5,4),(0,1,4,3)]:g.face([start+i for i in f],[g.uv_at('paint',.5,.5)]*len(f))
  for j in range(1,int(rise/.16)):
   h=j*.16;length=w*max(0,1-h/(rise-.12));box(g,(cx,cy+yy,h+z),(length,.07,.12),'paint')
  if trim:
   g.rod((cx-w*.32,cy+yy+.045,z+.08),(cx,cy+yy+.045,z+rise-.22),.045,'white',sides=4);g.rod((cx+w*.32,cy+yy+.045,z+.08),(cx,cy+yy+.045,z+rise-.22),.045,'white',sides=4)
 tmp=Geometry();pitched_roof(tmp,0,0,z,d,w,rise);merge(col,tmp,(cx,cy,0),math.pi/2)
def hip_roof(g,col,w,d,z,rise):
 verts=[(-w/2-.55,-d/2-.55,z),(w/2+.55,-d/2-.55,z),(w/2+.55,d/2+.55,z),(-w/2-.55,d/2+.55,z),(-w*.25,0,z+rise),(w*.25,0,z+rise)]
 for f in [(0,1,5,4),(1,2,5),(2,3,4,5),(3,0,4)]:
  if len(f)==4:slab(g,[verts[i] for i in f],.10,'rubber')
  else:
   slab(g,[verts[i] for i in f],.10,'rubber')
 start=len(col.v)
 for v in verts:col.vert(v)
 for f in [(0,3,2,1),(0,1,5,4),(1,2,5),(2,3,4,5),(3,0,4)]:col.face([start+i for i in f],[col.uv_at('rubber',.5,.5)]*len(f))
 for a,b in [(0,4),(3,4),(1,5),(2,5),(4,5)]:g.rod(verts[a],verts[b],.05,'rubber',sides=8)
def rail(g,x0,x1,y,z,turned=False):
 for zz in [z+.14,z+.94]:bevel(g,((x0+x1)/2,y,zz),(x1-x0,.07,.065),'white',.01)
 count=max(2,math.ceil((x1-x0)/.16))
 for i in range(1,count):
  x=x0+(x1-x0)*i/count
  if turned:g.tube([(x,y,z+.18),(x,y,z+.37),(x,y,z+.49),(x,y,z+.63),(x,y,z+.90)],[.021,.036,.023,.036,.021],'white',sides=8)
  else:box(g,(x,y,z+.54),(.035,.035,.76),'white')
def porch(g,walk,col,w,d,style,entryx):
 width=4.2 if style=='ranch' else w;cx=entryx if style=='ranch' else 0;y0=d/2-.04;yf=d/2+2.2;floor=.45
 brick_box(g,(cx,(y0+yf)/2,.21),(width,yf-y0,.42));walk_quad(walk,cx-width/2,cx+width/2,y0,yf,floor)
 for i in range(math.ceil(width/.13)):box(g,(cx-width/2+.065+i*.13,(y0+yf)/2,.445),(.12,yf-y0,.03),'wood')
 for i in range(3):
  h=.45-i*.15;lo=yf+i*.4;hi=lo+.4;box(g,(entryx,(lo+hi)/2,h/2),(1.8,.4,h),'skin');walk_quad(walk,entryx-.9,entryx+.9,lo,hi,h)
 postxs=[cx-width/2+.18,cx+width/2-.18]
 if style=='craftsman':postxs += [-1.5,1.5]
 if style=='victorian':postxs += [-2.3,2.3]
 for x in postxs:
  if style=='craftsman':
   brick_box(g,(x,yf-.15,.88),(.48,.48,.88));g.rod((x,yf-.15,1.3),(x,yf-.15,3.05),.17,'white',sides=4,radius2=.11)
   for sign in [-1,1]:g.rod((x,yf-.15,2.45),(x+sign*.50,yf-.15,3.03),.06,'wood',sides=4)
  elif style=='victorian':
   g.tube([(x,yf-.15,.45),(x,yf-.15,1.5),(x,yf-.15,1.68),(x,yf-.15,2.65),(x,yf-.15,3.1)],[.072,.072,.12,.07,.10],'white',sides=12)
  else:bevel(g,(x,yf-.15,1.78),(.13,.13,2.66),'white',.012)
  box(g,(x,yf-.15,.51),(.23,.23,.12),'white');box(g,(x,yf-.15,3.05),(.25,.25,.15),'white')
 # Preserve an unobstructed opening over the entry steps.
 for a,b in [(cx-width/2+.22,entryx-1.0),(entryx+1.0,cx+width/2-.22)]:
  if b>a:rail(g,a,b,yf-.13,.45,turned=style=='victorian')
 if style in ['craftsman','shotgun']:
  # Front-gabled porch with a modest ridge under the main roofline.
  gable_roof(g,col,width,2.25,3.14,.95,cx,(y0+yf)/2)
 else:
  ps=[(cx-width/2-.3,y0,3.55),(cx+width/2+.3,y0,3.55),(cx+width/2+.3,yf+.3,3.05),(cx-width/2-.3,yf+.3,3.05)];slab(g,ps,.10,'rubber');slab(col,ps,.10,'rubber')
 box(g,(cx,yf+.04,3.03),(width+.35,.14,.15),'white')
 marker('stairs_entry',(entryx,yf+1.2,0));return yf

def build(name):
 P.reset();style=name.split('_')[1];w,d,h=DIMS[style];g=Geometry();bodycol=Geometry();roofcol=Geometry();walk=Geometry();base=.45;top=base+h
 brick_box(g,(0,0,.225),(w,d,.45));box(bodycol,(0,0,top/2),(w,d,top))
 if style=='ranch':brick_box(g,(0,0,base+h/2),(w,d,h))
 else:siding(g,w,d,base,top)
 floors=2 if style=='victorian' else 1;entryx=-.80 if style=='shotgun' else -3.8 if style=='ranch' else 0
 # Windows on every exposed elevation; the front door stays clear.
 for side in range(4):
  face=Geometry();length=w if side%2==0 else d;depth=d if side%2==0 else w;count=max(2,round(length/3));xs=[-length/2+(i+.5)*length/count for i in range(count)]
  for floor in range(floors):
   for x in xs:
    if side==0 and floor==0 and abs(x-entryx)<1.15:continue
    window(face,x,depth/2+.085,base+1.8+floor*3.3,1.15 if style!='ranch' else 1.95,1.52,'painted')
    for xx in [x-.76,x+.76] if style in ['shotgun','victorian'] else []:
     box(face,(xx,depth/2+.10,base+1.8+floor*3.3),(.28,.065,1.58),'cloth')
     for j in range(10):box(face,(xx,depth/2+.15,base+1.13+floor*3.3+j*.145),(.24,.035,.035),'pants')
  merge(g,face,angle=side*math.pi/2)
 # Solid paneled door and glazed transom, framed at the raised porch elevation.
 y=d/2+.12;bevel(g,(entryx,y,base+1.16),(1.06,.14,2.30),'wood',.022)
 for z in [base+.45,base+1.16]:bevel(g,(entryx,y+.09,z),(.78,.035,.48),'paint',.012)
 box(g,(entryx,y+.10,base+1.91),(.78,.035,.56),'glass');g.ellipsoid((entryx-.34,y+.15,base+1.04),(.033,.032,.033),'chrome',segments=12,rings=6)
 for xx in [entryx-.60,entryx+.60]:box(g,(xx,y,base+1.2),(.10,.20,2.4),'white')
 box(g,(entryx,y,base+2.42),(1.3,.20,.12),'white')
 if style=='ranch':hip_roof(g,roofcol,w,d,top+.12,1.65)
 else:gable_roof(g,roofcol,w,d,top+.12,1.65 if style=='shotgun' else 2.25 if style=='craftsman' else 3.0)
 yf=porch(g,walk,roofcol,w,d,style,entryx)
 # Rafter tails, fascia, downpipes and a brick chimney articulate close-range roof edges.
 for side in [-1,1]:
  box(g,(side*(w/2+.35),0,top+.02),(.16,d+.9,.19),'white')
  for j in range(math.ceil(d/.65)):
   yy=-d/2+.2+j*.65;box(g,(side*(w/2+.22),yy,top-.08),(.75,.075,.18),'wood')
  g.rod((side*(w/2+.1),-d/2+.12,.10),(side*(w/2+.1),-d/2+.12,top+.1),.043,'steel',sides=10)
 cx=-w*.30;cy=-d*.25;brick_box(g,(cx,cy,top+.60),(.85,.85,2.1));bevel(g,(cx,cy,top+1.68),(1.02,1.02,.18),'skin',.02);box(g,(cx,cy,top+1.79),(.6,.6,.04),'black');box(bodycol,(cx,cy,top+.60),(.85,.85,2.1))
 if style=='victorian':
  # Projecting upper bay with three glazed faces and a small polygonal cap.
  bx=w*.29;by=d/2+.52;bz=4.9
  bevel(g,(bx,by,bz),(2.35,1.10,2.48),'paint',.035);box(bodycol,(bx,by,bz),(2.35,1.10,2.48))
  window(g,bx,by+.58,bz,1.45,1.70,'painted')
  for dx in [-1.19,1.19]:
   face=Geometry();window(face,0,0,bz,.65,1.70,'painted');merge(g,face,(bx+dx,by,0),-math.pi/2 if dx>0 else math.pi/2)
  slab(g,[(bx-1.35,by-.70,bz+1.40),(bx+1.35,by-.70,bz+1.40),(bx+1.35,by+.80,bz+1.25),(bx-1.35,by+.80,bz+1.25)],.12,'rubber')
  for i in range(18):g.rod((bx-1.08+i*.127,by+.61,bz+1.1),(bx-1.08+i*.127,by+.61,bz+1.32),.018,'white',sides=6)
  # Asymmetric steep cross-gable and pierced timber trim distinguish the Victorian.
  gable_roof(g,roofcol,2.75,1.45,bz+1.43,2.25,bx,by-.05)
  gy=by+.73
  for side in [-1,1]:
   for i in range(7):
    t=(i+.5)/7;x=bx+side*(1.23*(1-t));zz=bz+1.52+2.05*t
    g.rod((x,gy,zz),(x,gy,zz-.30),.019,'white',sides=6);g.ellipsoid((x,gy,zz-.31),(.045,.03,.045),'white',segments=8,rings=4)
  g.rod((bx,gy,bz+3.45),(bx,gy,bz+4.02),.03,'white',sides=8)
  for x in [-4.82,-2.3,2.3,4.82]:
   for sign in [-1,1]:g.tube([(x,yf-.15,2.65),(x+sign*.20,yf-.15,2.86),(x+sign*.48,yf-.15,2.99)],[.036]*3,'white',sides=6)
 # Porch luminaire and entry markers; no lights baked into daytime albedo.
 lx=entryx+.9;lz=base+2.25;box(g,(lx,d/2+.25,lz),(.15,.13,.30),'black');g.ellipsoid((lx,d/2+.34,lz),(.053,.048,.105),'gold',segments=16,rings=8)
 marker('entrance',(entryx,d/2+.40,.45));marker('porch',(entryx,d/2+1.30,.45));marker('light',(lx,d/2+.45,lz))
 P.mesh('shell-colonly',bodycol.v,bodycol.f);P.mesh('roof-colonly',roofcol.v,roofcol.f);P.mesh('porch-colonly',walk.v,walk.f)
 mat=P.material(name,P.OUT/'buildings');o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38))
 P.export('buildings',name,{'style':style,'palette':'alternate' if name.endswith('_alt') else 'primary','footprint_m':[w,d],'body_wall_height_m':top,'entrance_height_m':.45,'porch_projection_m':2.2,'stairs_projection_m':3.4,'collision':'Closed body/chimney/bay, closed roof volumes, upward porch/step walking surfaces. Decorative posts and rails have no collision. No interiors.','emission':'Window panes and porch fixture, light empty.','double_sided':True})
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:]
 for name in NAMES if args==['all'] else args:build(name)
