"""Compact modular garden and porch props for the residential neighborhood kit."""
from pathlib import Path
import sys,math,bpy,random
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry
from build_cafe import box
from build_civic_v2 import brick_box,bevel,quad,marker,stone_planter
from build_museums import masonry_detail
from neighborhood_export import finish

def build(name):
 P.reset();g,c=Geometry(),Geometry();stem='street_prop_atlas';meta={'neighborhood_group':5,'double_sided':True,'origin':'base centre at ground','collision':'Closed simple structural volumes; decorative foliage/wires/chains excluded.'}
 if name=='sidewalk_planter':
  stone_planter(g,0,0,1.8,.9);box(c,(0,0,.55),(1.8,.9,1.1));rng=random.Random(52)
  for i in range(24):
   x=rng.uniform(-.66,.66);y=rng.uniform(-.25,.25);z=rng.uniform(1.17,1.55)
   for j in range(3):
    a=j*math.tau/3+i;ps=[(x,y,z-.12),(x+.24*math.cos(a-.4),y+.24*math.sin(a-.4),z),(x+.32*math.cos(a),y+.32*math.sin(a),z+.04),(x+.24*math.cos(a+.4),y+.24*math.sin(a+.4),z)];quad(g,ps,'hair')
  meta['footprint_m']=[2,1];marker('planting_center',(0,0,1.1))
 elif name=='mailbox_post':
  bevel(g,(0,0,.55),(.16,.16,1.10),'wood',.015);box(c,(0,0,.55),(.16,.16,1.1));bevel(g,(0,.12,1.02),(.16,.72,.12),'wood',.014)
  # American rural mailbox: closed barrel roof and inset front door.
  radius=.19;z0=1.08;centerz=1.31;ys=[-.28,.34];profile=[(-radius,z0),(radius,z0)]+[(radius*math.cos(a),centerz+radius*math.sin(a)) for a in [i*math.pi/16 for i in range(17)]];rings=[]
  for y in ys:rings.append([g.vert((x,y,z)) for x,z in profile])
  for i in range(len(profile)):
   j=(i+1)%len(profile);g.face((rings[0][i],rings[0][j],rings[1][j],rings[1][i]),[g.uv_at('steel',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
  for ring in rings:g.face(ring,[g.uv_at('steel',.5+.45*math.cos(i*math.tau/len(ring)),.5+.45*math.sin(i*math.tau/len(ring))) for i in range(len(ring))])
  box(c,(0,.03,1.29),(.38,.62,.42));bevel(g,(0,.355,1.20),(.26,.035,.14),'paint',.025);g.rod((-.08,.385,1.23),(.08,.385,1.23),.014,'chrome',sides=8)
  box(g,(.22,-.02,1.43),(.035,.035,.35),'red');box(g,(.22,.04,1.61),(.035,.15,.10),'red');marker('mail_slot',(0,.37,1.27));meta['footprint_m']=[.5,.8]
 elif name=='garden_fence_picket':
  for x in [-1,1]:bevel(g,(x,0,.62),(.13,.13,1.24),'white',.012);g.rod((x,0,1.24),(x,0,1.37),.10,'white',sides=4,radius2=.015)
  for z in [.34,.87]:box(g,(0,-.04,z),(2.02,.10,.10),'white')
  for i in range(10):
   x=-.90+i*.20;box(g,(x,.03,.57),(.13,.06,1.10),'white');ps=[(x-.065,.062,1.12),(x+.065,.062,1.12),(x,.062,1.24)];quad(g,ps,'white',[(0,0),(1,0),(.5,1)]);quad(g,[(a,-.002,b) for a,y,b in ps],'white',[(0,0),(1,0),(.5,1)])
  box(c,(0,0,.62),(2,.14,1.24));meta.update(footprint_m=[2,.2],module_length_m=2)
 elif name=='garden_fence_chain_link':
  for x in [-1,1]:g.rod((x,0,0),(x,0,1.55),.038,'steel',sides=12);g.ellipsoid((x,0,1.57),(.05,.05,.05),'steel',segments=10,rings=5)
  for z in [.12,1.52]:g.rod((-1,0,z),(1,0,z),.022,'steel',sides=10)
  # Two continuous diagonal wire families, clipped to the panel rectangle.
  for slope in [-1,1]:
   for i in range(-18,19):
    intercept=i*.135;points=[]
    for x in [-.96,.96]:
     z=slope*x+intercept
     if .16<=z<=1.49:points.append((x,.025,z))
    for z in [.16,1.49]:
     x=(z-intercept)/slope
     if -.96<=x<=.96:points.append((x,.025,z))
    if len(points)==2:g.rod(points[0],points[1],.006,'chrome',sides=4)
  box(c,(0,0,.78),(2,.08,1.56));meta.update(footprint_m=[2,.12],module_length_m=2)
 elif name=='garden_fence_brick_wall':
  stem='neighborhood_masonry_atlas';brick_box(g,(0,0,.50),(2,.30,1));box(c,(0,0,.54),(2,.36,1.08));bevel(g,(0,0,1.04),(2.06,.43,.14),'skin',.02)
  for y in [-.151,.151]:masonry_detail(g,-.96,.96,y,.05,.99)
  meta.update(footprint_m=[2,.5],module_length_m=2)
 elif name=='porch_swing':
  for i in range(6):bevel(g,(0,-.28+i*.11,.50),(1.60,.095,.065),'wood',.012)
  for i in range(12):bevel(g,(-.72+i*.13,-.34,.87),(.10,.075,.67),'wood',.012)
  for x in [-.83,.83]:
   for y in [-.30,.30]:box(g,(x,y,.70),(.065,.065,.45),'wood')
   bevel(g,(x,0,.94),(.15,.77,.075),'wood',.02)
   for y in [-.30,.30]:
    for j in range(18):
     z=.97+j*.07;g.torus((x,y,z),.032,.006,'steel',segments=8,sides=4,axis='X' if j%2 else 'Z')
   marker('attach_left' if x<0 else 'attach_right',(x,0,2.22))
  for z in [.60,1.17]:box(g,(0,-.38,z),(1.75,.10,.09),'wood')
  box(c,(0,0,.48),(1.7,.7,.1));box(c,(0,-.35,.86),(1.7,.10,.7));marker('seat',(0,.02,.55));meta.update(footprint_m=[2,1],ground_clearance_m=.4675,collision_clearance_m=.43,placement_note='Origin at porch ground. Seat atY0.55; suspension attach markers atY2.22; chains decorative.')
 else:raise ValueError(name)
 if name.startswith('garden_fence_'):marker('snap_left',(-1,0,0));marker('snap_right',(1,0,0))
 P.mesh('shell-colonly',c.v,c.f);mat=P.material(name,P.OUT/'props',stem);o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));finish('props',name,meta,stem)
if __name__=='__main__':
 for n in sys.argv[sys.argv.index('--')+1:]:build(n)
