"""Purpose-built distant silhouettes where automatic reduction removes thin framing."""
import math
from geometry import Geometry

def water_tower(name,material):
 g=Geometry()
 for x in [-2.4,2.4]:
  for y in [-2.4,2.4]:g.box((x,y,.2),(.9,.9,.4),'skin');g.rod((x,y,.4),(x*.72,y*.72,13),.14,'steel',sides=6)
 for z in [3,7,11]:
  r0=2.4*(1-.28*(z-2)/13);r1=2.4*(1-.28*(z+2)/13)
  for side in [-1,1]:
   for sign in [-1,1]:
    g.rod((sign*r0,side*r0,z-2),(-sign*r1,side*r1,z+2),.055,'steel',sides=3);g.rod((side*r0,sign*r0,z-2),(side*r1,-sign*r1,z+2),.055,'steel',sides=3)
   g.rod((-r0,side*r0,z),(r0,side*r0,z),.07,'steel',sides=3);g.rod((side*r0,-r0,z),(side*r0,r0,z),.07,'steel',sides=3)
 g.rod((0,0,12.5),(0,0,17.2),3.3,'steel',sides=24);g.rod((0,0,17.2),(0,0,18.3),3.5,'rubber',sides=24,radius2=.06)
 for i in range(20):
  a=i*math.tau/20;b=(i+1)*math.tau/20;ids=[g.vert((r*math.cos(t),r*math.sin(t),12.65)) for r,t in [(3.28,a),(3.55,a),(3.55,b),(3.28,b)]];g.face(ids,[g.uv_at('steel',.5,.5)]*4)
  for z in [13.15,13.7]:g.rod((3.53*math.cos(a),3.53*math.sin(a),z),(3.53*math.cos(b),3.53*math.sin(b),z),.025,'steel',sides=3)
  if i%2==0:g.rod((3.53*math.cos(a),3.53*math.sin(a),12.65),(3.53*math.cos(a),3.53*math.sin(a),13.7),.025,'steel',sides=3)
 for x in [-.31,.31]:g.rod((x,3.45,.05),(x,3.45,17.3),.037,'steel',sides=3)
 for i in range(20):g.rod((-.31,3.45,.3+i*.84),(.31,3.45,.3+i*.84),.028,'steel',sides=3)
 for z in [3,8.6,14.2]:
  for j in range(8):
   a=j*math.pi/8;b=(j+1)*math.pi/8;g.rod((.47*math.cos(a),3.45+.47*math.sin(a),z),(.47*math.cos(b),3.45+.47*math.sin(b),z),.018,'steel',sides=3)
 for a in [0,math.pi/2,math.pi]:g.rod((.47*math.cos(a),3.45+.47*math.sin(a),3),(.47*math.cos(a),3.45+.47*math.sin(a),15.6),.018,'steel',sides=3)
 g.rod((0,0,0),(0,0,12.5),.18,'steel',sides=6);g.rod((0,0,18.3),(0,0,18.65),.045,'steel',sides=3);g.ellipsoid((0,0,18.68),(.1,.1,.06),'gold',segments=8,rings=4)
 return g.object(name,material)

def smokestack(name,material):
 g=Geometry();g.box((0,0,1),(4,4,2),'paint');g.box((0,0,2.05),(4.15,4.15,.2),'skin',bevel=.025)
 radius=lambda z:1.5-(z-2)*.55/26
 for row in range(13):
  z0=2+row*2;z1=z0+2
  for i in range(32):
   a=i*math.tau/32;b=(i+1)*math.tau/32;ids=[g.vert((radius(z)*math.cos(t),radius(z)*math.sin(t),z)) for t,z in [(a,z0),(b,z0),(b,z1),(a,z1)]];w=radius((z0+z1)/2)*math.tau/32;g.face(ids,[g.uv_at('dark_paint',u*w/2.56,v*2/3.68) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
 for z in [6.5,11,15.5,20,24.5,27.5]:
  for i in range(32):
   a=i*math.tau/32;b=(i+1)*math.tau/32;r=radius(z)+.035;ids=[g.vert((r*math.cos(t),r*math.sin(t),zz)) for t,zz in [(a,z-.065),(b,z-.065),(b,z+.065),(a,z+.065)]];g.face(ids,[g.uv_at('steel',.5,.5)]*4)
 for i in range(32):
  a=i*math.tau/32;b=(i+1)*math.tau/32
  for ps,region in [([(r*math.cos(t),r*math.sin(t),28) for r,t in [(1.05,a),(1.05,b),(.72,b),(.72,a)]],'skin'), ([(r*math.cos(t),r*math.sin(t),z) for r,t,z in [(.72,a,28),(.72,b,28),(.72,b,27.35),(.72,a,27.35)]],'black')]:
   ids=[g.vert(p) for p in ps];g.face(ids,[g.uv_at(region,.5,.5)]*4)
 g.rod((0,0,27.30),(0,0,27.35),.72,'black',sides=32)
 return g.object(name,material)

def porch_swing(name,mat):
 """Retain every seat/slat silhouette; represent tiny chain links by continuous rods."""
 from build_cafe import box
 from build_civic_v2 import bevel
 g=Geometry()
 for i in range(6):bevel(g,(0,-.28+i*.11,.50),(1.60,.095,.065),'wood',.012)
 for i in range(12):bevel(g,(-.72+i*.13,-.34,.87),(.10,.075,.67),'wood',.012)
 for x in [-.83,.83]:
  for y in [-.30,.30]:box(g,(x,y,.70),(.065,.065,.45),'wood')
  bevel(g,(x,0,.94),(.15,.77,.075),'wood',.02)
  for y in [-.30,.30]:g.rod((x,y,.932),(x,y,2.198),.023,'steel',sides=6)
 for z in [.60,1.17]:box(g,(0,-.38,z),(1.75,.10,.09),'wood')
 o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));return o
