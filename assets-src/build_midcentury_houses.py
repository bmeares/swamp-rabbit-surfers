"""Gower/Cleveland Forest brick-and-stone ranch and wooded-lot 1970s house."""
from pathlib import Path
import sys,math,random,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry
from build_cafe import box
from build_civic_v2 import brick_box,bevel,quad,marker
from build_neighborhood_houses import roof,deck,door,chimney,finish_pair
from build_house_kit import slab
from build_neighborhood_rows import sash
from build_museums import merge

def stone_face(g,x,y,z,w,h):
 box(g,(x,y-.025,z),(w,.10,h),'skin');rng=random.Random(33)
 for row in range(math.ceil(h/.28)):
  zz=z-h/2+(row+.5)*h/math.ceil(h/.28);count=math.ceil(w/.48)
  for col in range(count):
   xx=x-w/2+(col+.5)*w/count;bevel(g,(xx,y+.02+rng.uniform(0,.025),zz),(w/count-.016,.13,h/math.ceil(h/.28)-.018),'leather' if (row+col)%3 else 'skin',.018)
def build(style):
 P.reset();name='house_'+style;g,bc,rc,walk=Geometry(),Geometry(),Geometry(),Geometry()
 if style=='brick_ranch_stone':
  w,d=20,10;h=3.75;entryx=0;brick_box(g,(3,0,h/2),(14,10,h));box(bc,(3,0,h/2),(14,10,h));roof(g,rc,14,10,h+.12,1.5,3,hip=True)
  # Open carport occupies the left six metres of the declared overall footprint.
  for x in [-9.6,-4.3]:
   for y in [-4.4,4.4]:bevel(g,(x,y,1.55),(.16,.16,3.1),'steel',.015);box(bc,(x,y,1.55),(.16,.16,3.1))
  ps=[(-10.25,-5.3,3.35),(-3.75,-5.3,3.55),(-3.75,5.3,3.55),(-10.25,5.3,3.35)];slab(g,ps,.14,'rubber');slab(rc,ps,.14,'rubber');box(g,(-7,0,.045),(6,10,.09),'skin');marker('carport',( -7,0,0))
  for x in [3.2,7.5]:sash(g,x,5.07,2.05,2.8,1.65)
  for x in [-2.6]:sash(g,x,5.07,2.05,1.35,1.65)
  rear=Geometry()
  for x in [-7,-3,1]:sash(rear,x,5.07,2.05,1.8,1.65)
  merge(g,rear,angle=math.pi)
  for side in [-1,1]:
   t=Geometry()
   for x in [-2.8,1.5]:sash(t,x,0,2.05,1.7,1.65)
   merge(g,t,(10.07 if side==1 else -4.07,0,0),-side*math.pi/2)
  stone_face(g,0,5.10,1.68,3.2,3.36);stone_face(g,6.7,5.10,.57,6.5,1.1)
  brick_box(g,(8,-2,4.80),(1.15,1.05,3.1));box(bc,(8,-2,4.80),(1.15,1.05,3.1));stone_face(g,8,-1.46,4.8,1.15,3.1);bevel(g,(8,-2,6.42),(1.4,1.3,.20),'skin',.025)
  feature='1950s low hipped brick ranch, fieldstone entry/chimney accents, open six-metre carport'
 else:
  w,d=16,12;h=4.05;entryx=-3;front=3.9;back=5.3
  # Solid sloping-top exterior prism; the shed roof follows the same slope.
  verts=[(x,y,z) for z in [0,1] for y in [-6,6] for x in [-8,8]]
  verts=[(x,y,0 if z==0 else back if y<0 else front) for x,y,z in verts]
  for target in [g,bc]:
   start=len(target.v)
   for v in verts:target.vert(v)
   for f in [(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)]:target.face([start+i for i in f],[target.uv_at('paint',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
  brick_box(g,(0,0,.225),(16,12,.45))
  for y,top in [(-6,back),(6,front)]:
   for i in range(58):box(g,(-7.86+i*.275,y,top/2),(.26,.075,top),'paint')
  for x in [-8,8]:
   for i in range(44):
    y=-5.86+i*.275;top=back+(front-back)*(y+6)/12;box(g,(x,y,top/2),(.075,.26,top),'paint')
  ps=[(-8.6,-6.6,5.49),(8.6,-6.6,5.49),(8.6,6.6,3.95),(-8.6,6.6,3.95)];slab(g,ps,.18,'rubber');slab(rc,ps,.18,'rubber')
  for y,z in [(-6.6,5.40),(6.6,3.86)]:box(g,(0,y,z),(17.2,.17,.25),'wood')
  for x in [-6.1,1.15,5.4]:sash(g,x,6.10,2.1,2.4 if x<0 else 3.1,2.3)
  for side in [-1,1]:
   t=Geometry()
   for x in [-3,1.5]:sash(t,x,0,2.5,2.5,2.2)
   merge(g,t,(side*8.1,0,0),-side*math.pi/2)
  rear=Geometry()
  for x in [-5,-1,3,6]:sash(rear,x,6.1,4.36,2.2,.88);sash(rear,x,6.1,1.90,2.2,2.0)
  merge(g,rear,angle=math.pi);chimney(g,bc,5,-2,3.1,3.2);feature='1970s vertical wood siding, low shed roof, wide glazing and rear clerestory; wooded lot supplied by engine'
 yf=deck(g,walk,rc,entryx,3.6,d/2,[entryx],covered=True);door(g,entryx,d/2+.20)
 lx=entryx+.9;box(g,(lx,d/2+.3,2.75),(.16,.16,.32),'steel');g.ellipsoid((lx,d/2+.41,2.75),(.065,.065,.11),'gold',segments=12,rings=6)
 marker('entrance',(entryx,d/2+.45,.45));marker('porch',(entryx,d/2+1.3,.45));marker('stairs_entry',(entryx,yf+1.2,0));marker('light',(lx,d/2+.5,2.75))
 P.mesh('shell-colonly',bc.v,bc.f);P.mesh('roof-colonly',rc.v,rc.f);P.mesh('porch-colonly',walk.v,walk.f);mat=P.material(name,P.OUT/'buildings');o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));finish_pair(name,{'style':style,'palette':'primary','footprint_m':[w,d],'body_wall_height_m':h,'entrance_height_m':.45,'porch_projection_m':2.2,'stairs_projection_m':3.4,'entrance_x_m':[entryx],'features':feature,'collision':'Closed exterior shell and roof; carport columns included but bay open; upward supported porch/step surfaces. No interior.','double_sided':True,'neighborhood_group':7})
if __name__=='__main__':
 for s in sys.argv[sys.argv.index('--')+1:]:build(s)
