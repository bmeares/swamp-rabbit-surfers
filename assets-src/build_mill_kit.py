"""Modular Textile Crescent industrial wings, water tower and smokestack."""
from pathlib import Path
import sys,math,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_cafe import box
from build_civic_v2 import quad,bevel,brick_box,collision_box,marker
from build_museums import masonry_detail,merge
from build_storefronts import window
NAMES=['mill_wing_12m','mill_wing_24m','mill_water_tower','mill_smokestack']
def finish(g,name,meta,metal=False):
 stem='mill_metal_atlas' if metal else 'mill_brick_atlas';mat=P.material(name,P.OUT/'buildings',stem);o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));return P.export('buildings',name,{'snap_grid_m':1,'origin':'footprint centre at ground','texture_stem':stem,'double_sided':True,**meta},texture_stem=stem)
def wing(name):
 P.reset();g=Geometry();length=12 if name.endswith('12m') else 24;depth=12;brick_box(g,(0,0,3),(length,depth,6));collision_box('shell-colonly',(0,0,3),(length,depth,6))
 for sign in [-1,1]:
  face=Geometry();masonry_detail(face,-length/2+.1,length/2-.1,6.03,.12,.65)
  for x in range(-length//2+2,length//2,4):
   window(face,x,6.035,3.35,2.35,3.5,'brick')
   for off in [-.6,.6]:box(face,(x+off,6.20,3.35),(.035,.035,3.5),'steel')
   for z in [2.15,3.35,4.55]:box(face,(x,6.20,z),(2.35,.035,.035),'steel')
  for x in [-length/2+.12,length/2-.12]:face.rod((x,6.08,.1),(x,6.08,6.1),.065,'steel',sides=12)
  face.rod((-length/2,6.14,6.02),(length/2,6.14,6.02),.11,'steel',sides=12)
  merge(g,face,angle=0 if sign==1 else math.pi)
 roofcol=Geometry()
 for bay in range(length//4):
  x0=-length/2+bay*4;x1=x0+4
  quad(g,[(x0,-6,6.03),(x1,-6,8),(x1,6,8),(x0,6,6.03)],'rubber')
  # Roof and northlight glazing create actual sawtooth silhouettes.
  for yy in [-6+i*.6 for i in range(21)]:g.rod((x0,yy,6.05),(x1,yy,8.02),.014,'steel',sides=4)
  quad(g,[(x1,-6,6.05),(x1,6,6.05),(x1,6,7.96),(x1,-6,7.96)],'glass')
  for yy in [-6+i for i in range(13)]:g.rod((x1+.025,yy,6.03),(x1+.025,yy,8.03),.035,'steel',sides=6)
  for z in [6.04,7.0,8.0]:g.rod((x1+.025,-6,z),(x1+.025,6,z),.04,'steel',sides=6)
  for y in [-6,6]:
   # Closed thin gable prism gives outward normals on both long elevations.
   start=len(g.v)
   for yy in [y-.04,y+.04]:
    for x,z in [(x0,6),(x1,6),(x1,8)]:g.vert((x,yy,z))
   for f in [(0,2,1),(3,4,5),(0,3,5,2),(1,2,5,4),(0,1,4,3)]:
    g.face([start+i for i in f],[g.uv_at('dark_paint',(g.v[start+i][0]-x0)/4,(g.v[start+i][2]-6)/3.68) for i in f])
  verts=[(x0,-6,6),(x1,-6,6),(x1,-6,8),(x0,6,6),(x1,6,6),(x1,6,8)];start=len(roofcol.v)
  for p in verts:roofcol.vert(p)
  for f in [(0,2,1),(3,4,5),(0,3,5,2),(1,2,5,4),(0,1,4,3)]:roofcol.face([start+i for i in f],[roofcol.uv_at('rubber',.5,.5)]*len(f))
 P.mesh('roof-colonly',roofcol.v,roofcol.f)
 # Industrial service door on each module's end, leaving the long frontage for windows.
 for sign in [-1,1]:
  door=Geometry();bevel(door,(0,0,1.65),(2.8,.15,3.3),'steel',.035)
  for i in range(16):box(door,(0,.085,.12+i*.2),(2.65,.045,.025),'black')
  door.rod((-.8,.14,1.1),(.8,.14,1.1),.04,'chrome',sides=8);merge(g,door,(sign*(length/2+.03),0,0),-sign*math.pi/2)
  g.ellipsoid((sign*(length/2+.17),0,3.6),(.035,.18,.10),'gold',segments=12,rings=6)
 marker('entrance',(length/2+.5,0,0));marker('light',(length/2+.32,0,3.6));marker('snap_left',(-length/2,0,0));marker('snap_right',(length/2,0,0))
 finish(g,name,{'footprint_m':[length,12],'wall_height_m':6,'roof_height_m':8.04,'sawtooth_pitch_m':4,'collision':'Separate closed wall shell and closed sawtooth roof prisms; no interior.','emission':'Northlight/window panes and end-door fixture; light marker.'})
def water_tower():
 P.reset();g=Geometry();col=Geometry();name='mill_water_tower'
 for x in [-2.4,2.4]:
  for y in [-2.4,2.4]:
   bevel(g,(x,y,.2),(.9,.9,.4),'skin',.05);g.rod((x,y,.4),(x*.72,y*.72,13),.14,'steel',sides=16);col.rod((x,y,0),(x*.72,y*.72,13),.18,'steel',sides=8)
   for dx in [-.27,.27]:
    for dy in [-.27,.27]:g.rod((x+dx,y+dy,.4),(x+dx,y+dy,.48),.037,'chrome',sides=6)
 for z in [3,7,11]:
  r0=2.4*(1-.28*(z-2)/13);r1=2.4*(1-.28*(z+2)/13)
  for side in [-1,1]:
   for sign in [-1,1]:
    g.rod((sign*r0,side*r0,z-2),(-sign*r1,side*r1,z+2),.055,'steel',sides=8)
    g.rod((side*r0,sign*r0,z-2),(side*r1,-sign*r1,z+2),.055,'steel',sides=8)
   g.rod((-r0,side*r0,z),(r0,side*r0,z),.07,'steel',sides=8);g.rod((side*r0,-r0,z),(side*r0,r0,z),.07,'steel',sides=8)
 # Closed cylindrical tank with shallow conical cap, welded bands and raised rivets.
 g.rod((0,0,12.5),(0,0,17.2),3.3,'steel',sides=96,segments=6)
 col.rod((0,0,12.5),(0,0,17.2),3.3,'steel',sides=48)
 g.rod((0,0,17.2),(0,0,18.3),3.5,'rubber',sides=96,radius2=.06)
 col.rod((0,0,17.2),(0,0,18.3),3.5,'rubber',sides=48,radius2=.06)
 for z in [12.55,13.72,14.9,16.07,17.18]:
  for i in range(96):
   a=i*math.tau/96;b=(i+1)*math.tau/96
   quad(g,[(3.312*math.cos(aa),3.312*math.sin(aa),zz) for aa,zz in [(a,z-.025),(b,z-.025),(b,z+.025),(a,z+.025)]],'chrome')
  for i in range(24):
   a=i*math.tau/24;g.ellipsoid((3.32*math.cos(a),3.32*math.sin(a),z),(.034,.034,.034),'chrome',segments=8,rings=4)
 # Annular service catwalk and guardrail beneath the tank; not an enclosing floor disk.
 for i in range(64):
  a=i*math.tau/64;b=(i+1)*math.tau/64
  quad(g,[(r*math.cos(aa),r*math.sin(aa),12.65) for r,aa in [(3.28,a),(3.55,a),(3.55,b),(3.28,b)]],'steel')
  for z in [13.15,13.70]:g.rod((3.53*math.cos(a),3.53*math.sin(a),z),(3.53*math.cos(b),3.53*math.sin(b),z),.025,'steel',sides=6)
  if i%2==0:g.rod((3.53*math.cos(a),3.53*math.sin(a),12.65),(3.53*math.cos(a),3.53*math.sin(a),13.7),.025,'steel',sides=6)
 # Ladder rungs and protective hoops climb the visible outside face.
 for x in [-.31,.31]:g.rod((x,3.45,.05),(x,3.45,17.30),.037,'steel',sides=10)
 for i in range(55):g.rod((-.31,3.45,.3+i*.30),(.31,3.45,.3+i*.30),.028,'steel',sides=8)
 for z in [3+i*1.4 for i in range(10)]:
  for j in range(16):
   a=j*math.pi/16;b=(j+1)*math.pi/16;g.rod((.47*math.cos(a),3.45+.47*math.sin(a),z),(.47*math.cos(b),3.45+.47*math.sin(b),z),.018,'steel',sides=6)
 for a in [0,math.pi/4,math.pi/2,3*math.pi/4,math.pi]:g.rod((.47*math.cos(a),3.45+.47*math.sin(a),3),(.47*math.cos(a),3.45+.47*math.sin(a),15.6),.018,'steel',sides=6)
 g.rod((0,0,0),(0,0,12.5),.18,'steel',sides=24);g.rod((0,0,18.3),(0,0,18.65),.045,'steel',sides=12);g.ellipsoid((0,0,18.68),(.10,.10,.06),'gold',segments=16,rings=8)
 P.mesh('structure-colonly',col.v,col.f);marker('light',(0,0,18.68));marker('ladder_base',(0,3.8,0))
 finish(g,name,{'footprint_m':[7.1,7.84],'height_m':18.74,'collision':'Tank/roof and four separate leg solids in one structure mesh; ladder/catwalk visual.','emission':'Small mast fixture at light marker; no lit steel.'},metal=True)
def smokestack():
 P.reset();g=Geometry();name='mill_smokestack'
 brick_box(g,(0,0,1),(4,4,2));bevel(g,(0,0,2.05),(4.15,4.15,.20),'skin',.025)
 for sign in [-1,1]:
  wall=Geometry();masonry_detail(wall,-1.96,1.96,2.02,.10,1.95);merge(g,wall,angle=0 if sign==1 else math.pi)
 # Tapered shaft panels retain masonry scale instead of stretching one brick across 28m.
 radius=lambda z:1.50-(z-2)*.55/26
 for row in range(26):
  z0=2+row;z1=z0+1
  for i in range(48):
   a=i*math.tau/48;b=(i+1)*math.tau/48
   ids=[g.vert((radius(z)*math.cos(t),radius(z)*math.sin(t),z)) for t,z in [(a,z0),(b,z0),(b,z1),(a,z1)]]
   width=radius((z0+z1)/2)*math.tau/48
   g.face(ids,[g.uv_at('dark_paint',u*width/2.56,v/3.68) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
 # Individual low courses and their chamfers survive pedestrian close views.
 for row in range(30):
  z=2.15+row*.08;r=radius(z);count=round(math.tau*r/.25)
  for i in range(count):
   a=(i+.5*(row%2))*math.tau/count;b=a+math.tau/count*.95
   outer=[g.vert((rr*math.cos(t),rr*math.sin(t),zz)) for rr,t,zz in [(r+.004,a,z),(r+.004,b,z),(r+.004,b,z+.071),(r+.004,a,z+.071)]]
   inner=[g.vert(((r+.017)*math.cos(t),(r+.017)*math.sin(t),zz)) for t,zz in [(a+.003,z+.004),(b-.003,z+.004),(b-.003,z+.067),(a+.003,z+.067)]]
   uv=[g.uv_at('paint',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]];g.face(inner,uv)
   for k in range(4):j=(k+1)%4;g.face((outer[k],outer[j],inner[j],inner[k]),[uv[k],uv[j],uv[j],uv[k]])
 for z in [6.5,11,15.5,20,24.5,27.5]:
  r=radius(z)
  for i in range(64):
   a=i*math.tau/64;b=(i+1)*math.tau/64
   quad(g,[((r+.035)*math.cos(t),(r+.035)*math.sin(t),zz) for t,zz in [(a,z-.065),(b,z-.065),(b,z+.065),(a,z+.065)]],'steel')
 # Open annular lip and recessed dark flue, with a solid safety collider below.
 for i in range(64):
  a=i*math.tau/64;b=(i+1)*math.tau/64
  quad(g,[(r*math.cos(t),r*math.sin(t),28) for r,t in [(1.05,a),(1.05,b),(.72,b),(.72,a)]],'skin')
  quad(g,[(r*math.cos(t),r*math.sin(t),z) for r,t,z in [(.72,a,28),(.72,b,28),(.72,b,27.35),(.72,a,27.35)]],'black')
 g.rod((0,0,27.30),(0,0,27.35),.72,'black',sides=64)
 col=Geometry();box(col,(0,0,1),(4,4,2));col.rod((0,0,2),(0,0,28),1.5,'rubber',sides=48,radius2=.95);P.mesh('structure-colonly',col.v,col.f)
 marker('base',(0,2.3,0));finish(g,name,{'footprint_m':[4,4],'height_m':28,'collision':'Closed base and tapered solid shaft; flue is visual only.','emission':'Dedicated compatible emissive atlas; masonry has zero emission.'})
def segmental_window(g,x,y,base,w=1.85,h=2.72):
 # Shallow circular segment over a tall multi-light industrial sash.
 half=w/2;rise=.32;radius=(half*half+rise*rise)/(2*rise);spring=base+h-rise;cz=spring-(radius-rise);phi=math.asin(half/radius);count=8
 arc=[(x+radius*math.sin(-phi+i*2*phi/count),cz+radius*math.cos(-phi+i*2*phi/count)) for i in range(count+1)]
 poly=[(x-half,base),(x+half,base)]+list(reversed(arc));start=len(g.v);n=len(poly)
 for yy in [y+.07,y+.10]:
  for xx,zz in poly:g.vert((xx,yy,zz))
 for ids in [list(range(start,start+n)),list(reversed(range(start+n,start+2*n)))]:g.face(ids,[g.uv_at('glass',(g.v[i][0]-x+half)/w,(g.v[i][2]-base)/h) for i in ids])
 for i in range(n):j=(i+1)%n;g.face((start+i,start+j,start+n+j,start+n+i),[g.uv_at('glass',.5,.5)]*4)
 # Brick voussoirs form a real arched lintel, each with shallow depth.
 for i in range(count):
  a=-phi+i*2*phi/count+.006;b=-phi+(i+1)*2*phi/count-.006;start=len(g.v)
  for yy in [y+.03,y+.23]:
   for r,t in [(radius,a),(radius,b),(radius+.20,b),(radius+.20,a)]:g.vert((x+r*math.sin(t),yy,cz+r*math.cos(t)))
  for f in [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]:g.face([start+k for k in f],[g.uv_at('paint',.15,.5)]*4)
  quad(g,[(x+r*math.sin(t),y+.13,cz+r*math.cos(t)) for r,t in [(radius-.04,a),(radius-.04,b),(radius,b),(radius,a)]],'steel')
 for xx in [-half,-half/2,0,half/2,half]:
  top=cz+math.sqrt(radius*radius-xx*xx);box(g,(x+xx,y+.135,(base+top)/2),(.042,.055,top-base),'steel')
 for zz in [base,base+.86,base+1.72,spring]:box(g,(x,y+.14,zz),(w,.06,.045),'steel')
 box(g,(x,y+.13,base-.11),(w+.32,.35,.19),'skin')
def pitched_roof(g,cx,cy,z,w,d,rise,region='rubber'):
 start=len(g.v)
 for p in [(-w/2,-d/2,0),(w/2,-d/2,0),(w/2,d/2,0),(-w/2,d/2,0),(-w/2,0,rise),(w/2,0,rise)]:g.vert((cx+p[0],cy+p[1],z+p[2]))
 for f in [(0,3,2,1),(0,4,3),(1,2,5),(0,1,5,4),(3,4,5,2)]:g.face([start+i for i in f],[g.uv_at(region,(g.v[start+i][0]-cx+w/2)/w,(g.v[start+i][1]-cy+d/2)/d) for i in f])
def industrial_facade(g,width,y,floors,loading=True,window_width=1.85):
 height=floors*4.2;count=round(width/4);centers=[-width/2+(i+.5)*width/count for i in range(count)]
 for floor in range(floors):
  for i,x in enumerate(centers):
   base=floor*4.2+.8
   if loading and floor==0 and i in [1,count-2]:
    bevel(g,(x,y+.10,1.70),(2.7,.18,3.4),'steel',.02)
    for j in range(19):box(g,(x,y+.205,.11+j*.17),(2.62,.02,.035),'black')
    for xx in [-1.15,1.15]:box(g,(x+xx,y+.24,1.6),(.08,.08,3.1),'black')
    g.rod((x-.30,y+.27,1.25),(x+.30,y+.27,1.25),.028,'chrome',sides=8)
    bevel(g,(x,y+.13,3.51),(3.05,.35,.20),'skin',.018)
   else:segmental_window(g,x,y,base,w=window_width)
  box(g,(0,y+.075,(floor+1)*4.2-.35),(width,.20,.12),'paint')
 for i in range(count+1):
  x=-width/2+i*width/count;brick_box(g,(x,y+.035,height/2),(.38,.24,height))
 for offset,projection in [(0,.10),(.14,.18),(.28,.25)]:box(g,(0,y+projection/2,height-.1+offset),(width+.22,.24+projection,.13),'paint')
 for i in range(round(width/.32)):
  x=-width/2+.16+i*.32;box(g,(x,y+.18,height-.33),(.16,.31,.34),'paint')
 for x in [-width/2+.3,width/2-.3]:g.rod((x,y+.21,.06),(x,y+.21,height-.12),.055,'steel',sides=8)
def mill_main(name):
 P.reset();g=Geometry();roofcol=Geometry();floors=3 if name.endswith('3f') else 4;h=floors*4.2;w=24;d=16
 brick_box(g,(0,0,h/2),(w,d,h));collision_box('shell-colonly',(0,0,h/2),(w,d,h))
 for sign in [-1,1]:
  f=Geometry();industrial_facade(f,w,d/2+.025,floors);merge(g,f,angle=0 if sign==1 else math.pi)
  f=Geometry();industrial_facade(f,d,w/2+.025,floors,loading=False);merge(g,f,angle=-sign*math.pi/2)
 pitched_roof(g,0,0,h+.25,w+.7,d+.7,1.15);pitched_roof(roofcol,0,0,h,w,d,1.40)
 for x in [-12.25+i*.7 for i in range(36)]:
  for sign in [-1,1]:g.rod((x,sign*8.35,h+.27),(x,0,h+1.42),.014,'steel',sides=4)
 # Raised glazed roof monitor with pitched metal cap.
 box(g,(0,0,h+1.66),(16,3.0,1.60),'black');box(roofcol,(0,0,h+1.66),(16,3.0,1.60))
 for sign in [-1,1]:
  for i in range(16):
   x=-7.5+i;box(g,(x,sign*1.515,h+1.88),(.92,.025,.95),'glass')
   box(g,(x-.48,sign*1.55,h+1.87),(.06,.07,1.13),'steel')
  for z in [h+1.32,h+2.42]:box(g,(0,sign*1.55,z),(16.12,.09,.07),'steel')
 pitched_roof(g,0,0,h+2.49,16.7,3.7,.28);pitched_roof(roofcol,0,0,h+2.46,16.7,3.7,.31)
 P.mesh('roof-colonly',roofcol.v,roofcol.f)
 for x in [-6,6]:
  g.rod((x,8.20,3.65),(x,8.65,3.85),.032,'steel',sides=8);g.ellipsoid((x,8.65,3.80),(.16,.12,.06),'gold',segments=12,rings=6);marker('light' if x<0 else 'light_right',(x,8.70,3.80))
 marker('entrance',(-6,8.65,0));marker('snap_left',(-12,0,0));marker('snap_right',(12,0,0))
 for x in [-12,12]:
  for y in [-8,8]:marker(f'corner_{"left" if x<0 else "right"}_{"front" if y>0 else "rear"}',(x,y,0))
 finish(g,name,{'footprint_m':[24,16],'total_floors':floors,'storey_height_m':4.2,'wall_height_m':h,'roof_height_m':h+2.77,'collision':'Closed main shell plus closed low-pitch roof/monitor solids; no interior.','emission':'Window and monitor panes plus two entrance fixtures; named light markers.','snap':'X ends at +/-12m; four corner anchors at X+/-12 and GodotZ+/-8.'})
def mill_tower():
 P.reset();g=Geometry();roofcol=Geometry();h=21;w=6
 brick_box(g,(0,0,h/2),(w,w,h));collision_box('shell-colonly',(0,0,h/2),(w,w,h))
 for side in range(4):
  face=Geometry();industrial_facade(face,6,3.025,5,loading=False,window_width=1.5)
  # Compact ground entrance is centered between the two stair-window stacks.
  bevel(face,(0,3.18,1.40),(1.05,.16,2.80),'steel',.02)
  for j in range(4):box(face,(0,3.275,.4+j*.6),(.87,.025,.035),'black')
  merge(g,face,angle=side*math.pi/2)
 # Pyramidal metal roof and brick corbelled cap, all closed for collision.
 for target in [g,roofcol]:
  start=len(target.v)
  for p in [(-3.55,-3.55,h+.28),(3.55,-3.55,h+.28),(3.55,3.55,h+.28),(-3.55,3.55,h+.28),(0,0,h+5.08)]:target.vert(p)
  for f in [(0,3,2,1),(0,1,4),(1,2,4),(2,3,4),(3,0,4)]:target.face([start+i for i in f],[target.uv_at('steel',.5,.5)]*len(f))
 for side in range(4):
  f=Geometry();box(f,(0,3.48,h+.20),(7.10,.18,.22),'skin')
  for x in [-2.8,0,2.8]:
   f.rod((x,3.08,h-.65),(x,3.48,h+.08),.065,'steel',sides=4);box(f,(x,3.31,h+.05),(.15,.55,.13),'skin')
  for i in range(15):
   x=-3.50+i*.50;f.rod((x,3.55,h+.31),(x*.025,.08875,h+4.98),.022,'steel',sides=6)
  merge(g,f,angle=side*math.pi/2)
 for x,y in [(-3.55,-3.55),(3.55,-3.55),(3.55,3.55),(-3.55,3.55)]:g.rod((x,y,h+.31),(0,0,h+5.10),.032,'steel',sides=8)
 g.rod((0,0,h+5.08),(0,0,h+5.75),.032,'steel',sides=12);g.ellipsoid((0,0,h+5.52),(.12,.12,.12),'chrome',segments=16,rings=8)
 # Static small clock fills the gap between the two highest stair windows.
 g.rod((0,3.25,19.9),(0,3.34,19.9),.55,'white',sides=64)
 for i in range(48):
  a=i*math.tau/48;b=(i+1)*math.tau/48;g.rod((.56*math.sin(a),3.36,19.9+.56*math.cos(a)),(.56*math.sin(b),3.36,19.9+.56*math.cos(b)),.025,'steel',sides=6)
 for i in range(12):
  a=i*math.tau/12;g.rod((.40*math.sin(a),3.39,19.9+.40*math.cos(a)),(.48*math.sin(a),3.39,19.9+.48*math.cos(a)),.018,'black',sides=4)
 for a,r in [(-math.pi/3,.29),(math.pi/3,.41)]:g.rod((0,3.41,19.9),(r*math.sin(a),3.41,19.9+r*math.cos(a)),.022,'black',sides=6)
 P.mesh('roof-colonly',roofcol.v,roofcol.f);marker('entrance',(0,3.65,0));marker('light',(0,3.45,3.15));g.ellipsoid((0,3.32,3.15),(.13,.08,.06),'gold',segments=12,rings=6)
 for x in [-3,3]:
  for y in [-3,3]:marker(f'corner_{"left" if x<0 else "right"}_{"front" if y>0 else "rear"}',(x,y,0))
 finish(g,'mill_tower',{'footprint_m':[6,6],'total_floors':5,'storey_height_m':4.2,'wall_height_m':21,'roof_height_m':26.75,'roof_cap_height_m':4.8,'revision':'c','collision':'Closed stair-tower shell unchanged; closed taller pyramidal roof; no accessible stairs/interior.','emission':'Arched stair-window panes and entrance fixture.','clock':'Static decorative clock hands, no time animation.','snap':'Four corner markers X/GodotZ +/-3; align a tower corner with the selected main corner.'})
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['all']
 for name in NAMES+['mill_main_3f','mill_main_4f','mill_tower'] if args==['all'] else args:
  if name.startswith('mill_wing_'):wing(name)
  elif name=='mill_water_tower':water_tower()
  elif name=='mill_smokestack':smokestack()
  elif name.startswith('mill_main_'):mill_main(name)
  elif name=='mill_tower':mill_tower()
  else:raise ValueError(name)
