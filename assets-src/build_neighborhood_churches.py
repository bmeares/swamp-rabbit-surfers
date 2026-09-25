"""Three Southern church archetypes, exterior silhouettes and stained glass."""
from pathlib import Path
import sys,math,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry
from build_cafe import box
from build_civic_v2 import brick_box,quad,bevel,marker
from build_house_kit import siding,walk_quad
from build_neighborhood_houses import roof
from build_museums import merge
from neighborhood_export import finish

def church_window(g,x,y,bottom,w,h,pointed=False):
 r=w/2;spring=bottom+h-(w*.78 if pointed else r)
 cap=[(x-r+2*r*i/12,y,spring+(h-(spring-bottom))*(1-abs(-1+2*i/12))**.78) for i in range(13)] if pointed else [(x+r*math.cos(i*math.pi/16),y,spring+r*math.sin(i*math.pi/16)) for i in range(17)]
 ps=[(x-r,y,bottom),(x+r,y,bottom),(x+r,y,spring)]+(list(reversed(cap)) if pointed else cap[1:]);quad(g,ps,'glass',[(.5+(px-x)/w,(pz-bottom)/h) for px,py,pz in ps])
 for side in [-1,1]:box(g,(x+side*(r+.08),y+.015,(bottom+spring)/2),(.16,.18,spring-bottom+.1),'skin')
 chain=cap
 for a,b in zip(chain,chain[1:]):g.rod((a[0],a[1]+.03,a[2]),(b[0],b[1]+.03,b[2]),.085,'skin',sides=6)
 box(g,(x,y+.04,bottom-.10),(w+.38,.32,.18),'skin');box(g,(x,y+.07,bottom+h*.39),(.045,.08,h*.78),'steel')
 for z in [bottom+h*.3,bottom+h*.6]:box(g,(x,y+.07,z),(w*.93,.08,.043),'steel')
def rose(g,x,y,z,r):
 points=[(x+r*math.cos(i*math.tau/40),y,z+r*math.sin(i*math.tau/40)) for i in range(40)];quad(g,points,'glass',[(.5+(px-x)/(2*r),.5+(pz-z)/(2*r)) for px,py,pz in points])
 for rr in [r+.07,r+.20]:
  for i in range(40):
   a=i*math.tau/40;b=(i+1)*math.tau/40;g.rod((x+rr*math.cos(a),y+.05,z+rr*math.sin(a)),(x+rr*math.cos(b),y+.05,z+rr*math.sin(b)),.07,'skin',sides=6)
 for i in range(8):
  a=i*math.tau/8;g.rod((x,y+.08,z),(x+r*math.cos(a),y+.08,z+r*math.sin(a)),.025,'skin',sides=6)
def bell(g,center):
 x,y,z=center;g.tube([(x,y,z+.50),(x,y,z+.36),(x,y,z+.08),(x,y,z-.20)],[.15,.25,.29,.44],'chrome',sides=20);g.rod((x,y,z-.22),(x,y,z-.29),.43,'black',sides=20);g.ellipsoid((x,y,z-.29),(.07,.07,.08),'chrome',segments=12,rings=6);g.rod((x,y,z+.51),(x,y,z+.80),.05,'steel',sides=8);marker('bell',(x,y,z))
def tower(g,bc,rc,x,y,width,top,white=False,spire=True):
 if white:
  t=Geometry();siding(t,width,width,0,top);merge(g,t,(x,y,0))
 else:brick_box(g,(x,y,top/2),(width,width,top))
 box(bc,(x,y,top/2),(width,width,top));box(g,(x,y,top+.05),(width+.25,width+.25,.15),'skin')
 for dx in [-width*.39,width*.39]:
  for dy in [-width*.39,width*.39]:box(g,(x+dx,y+dy,top+1.0),(.25,.25,1.9),'white' if white else 'skin');box(bc,(x+dx,y+dy,top+1.0),(.25,.25,1.9))
 box(g,(x,y,top+1.94),(width+.24,width+.24,.18),'white' if white else 'skin');bell(g,(x,y,top+.92))
 if spire:
  g.rod((x,y,top+2.1),(x,y,top+7.1),width*.77,'rubber',sides=8,radius2=.035);rc.rod((x,y,top+2.1),(x,y,top+7.1),width*.77,'rubber',sides=8,radius2=.035);crossz=top+7.1
 else:roof(g,rc,width+.15,width+.15,top+2.08,1.8,x,y,hip=True);crossz=top+4
 g.rod((x,y,crossz-.05),(x,y,crossz+1.1),.055,'white',sides=8);g.rod((x-.30,y,crossz+.70),(x+.30,y,crossz+.70),.055,'white',sides=8)
def entrance(g,walk,x,y,width=3.4):
 brick_box(g,(x,y+.7,.21),(width,1.4,.42));walk_quad(walk,x-width/2,x+width/2,y,y+1.4,.45)
 for i in range(3):
  h=.45-i*.15;box(g,(x,y+1.6+i*.4,h/2),(width,.4,h),'skin');walk_quad(walk,x-width/2,x+width/2,y+1.4+i*.4,y+1.8+i*.4,h)
 for dx in [-.6,.6]:
  bevel(g,(x+dx,y+.10,1.80),(1.12,.18,2.7),'wood',.025)
  for z in [1.15,2.08]:bevel(g,(x+dx,y+.22,z),(.85,.06,.65),'paint',.02)
  g.rod((x+dx*.22,y+.30,1.47),(x+dx*.22,y+.30,1.78),.024,'chrome',sides=8)
 for dx in [-1.28,1.28]:box(g,(x+dx,y+.08,1.85),(.17,.32,2.85),'skin')
 box(g,(x,y+.10,3.31),(2.75,.36,.22),'skin');marker('entrance',(x,y+.55,.45));marker('stairs_entry',(x,y+2.6,0));marker('light',(x+1.6,y+.5,2.9));box(g,(x+1.6,y+.3,2.9),(.20,.20,.38),'steel');g.ellipsoid((x+1.6,y+.43,2.9),(.075,.06,.12),'gold',segments=16,rings=8)

def build(name):
 P.reset();g,bc,rc,walk=Geometry(),Geometry(),Geometry(),Geometry();white=name=='church_white_clapboard';stone=name=='church_stone';w,d,h=(8,16,4.6) if white else (14,24,7.4) if stone else (12,22,7.2)
 if white:siding(g,w,d,.45,h);brick_box(g,(0,0,.225),(w,d,.45))
 else:brick_box(g,(0,0,h/2),(w,d,h))
 box(bc,(0,0,h/2),(w,d,h));roof(g,rc,w,d,h+.12,3.1 if white else 4.2)
 # Side aisle windows and buttresses in every bay, complete rear elevation.
 for side in [-1,1]:
  t=Geometry()
  for yy in range(-int(d/2)+3,int(d/2),4):
   church_window(t,yy,w/2+.055,1.45,1.12 if white else 1.65,2.50 if white else 4.15,pointed=not white and not stone)
   if not white:
    for z,width,proj,height in [(1.25,.65,.9,2.5),(3.7,.54,.68,2.4),(5.65,.42,.48,1.5)]:brick_box(t,(yy+1.75,w/2+proj/2,z),(width,proj,height))
  merge(g,t,angle=side*math.pi/2)
 for x in ([-w*.28,w*.28] if white else [w*.28]):church_window(g,x,d/2+.06,1.6,1.15 if white else 1.6,2.4 if white else 3.6,not white and not stone)
 t=Geometry()
 for x in [-w*.3,0,w*.3]:church_window(t,x,d/2+.055,1.5,1.4,2.6 if white else 4.0,not white and not stone)
 merge(g,t,angle=math.pi);entrance(g,walk,0,d/2)
 if white:
  tower(g,bc,rc,0,d/2-1.35,2.1,8.1,True);church_window(g,0,d/2+.055,3.5,.75,1.15)
 else:
  rose(g,0,d/2+.07,h+.9,1.2 if stone else 1.4);tower(g,bc,rc,-w/2+1.65,d/2-.90,3.5,11.0 if stone else 12.0,False,not stone)
  # Buttress caps and entry archivolt make the front legible at walking distance.
  church_window(g,0,d/2+.09,3.45,2.5,1.6,not stone)
 if not white:
  for z in [1.8,6.7]:church_window(g,-w/2+1.65,d/2+.88,z,1.45,3.2,not stone)
 box(g,(0,d/2,h+.06),(w,.08,.18),'white' if white else 'skin')
 for x in [-w/2,w/2]:
  for y in [-d/2,d/2]:g.rod((x,y,.05),(x,y,h),.05,'steel',sides=10)
 P.mesh('shell-colonly',bc.v,bc.f);P.mesh('roof-colonly',rc.v,rc.f);P.mesh('entry-colonly',walk.v,walk.f);mat=P.material(name,P.OUT/'buildings');o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));finish('buildings',name,{'footprint_m':[w,d],'total_floors':2,'style':'Southern clapboard' if white else 'Romanesque stone' if stone else 'brick Gothic','entrance_height_m':.45,'entry_depth_m':2.6,'features':'Stained-glass windows, open belfry and bell marker; distinct roof/tower silhouettes','double_sided':True,'neighborhood_group':3,'collision':'Closed exterior body/tower and roof volumes; upward platform/stair walking surfaces. No interior.'})
if __name__=='__main__':
 for name in sys.argv[sys.argv.index('--')+1:]:build(name)
