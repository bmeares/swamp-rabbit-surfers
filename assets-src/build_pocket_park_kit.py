"""Pocket-park amenities with original geometry and data-driven park signs."""
from pathlib import Path
import sys,math,json,random,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry
from build_cafe import box
from build_civic_v2 import bevel,quad,marker
from build_house_kit import slab,gable_roof
from build_museums import merge
from neighborhood_export import finish,selectable_quad

def planting(g,w,d,z,n,seed=17):
 rng=random.Random(seed)
 for i in range(n):
  x=rng.uniform(-w/2,w/2);y=rng.uniform(-d/2,d/2);height=rng.uniform(.20,.52);g.rod((x,y,z),(x,y,z+height),.012,'hair',sides=5)
  for j in range(5):
   a=j*math.tau/5+i;zz=z+height*(.35+j*.11);length=.15+j*.012;ps=[(x,y,zz),(x+length*.75*math.cos(a-.4),y+length*.75*math.sin(a-.4),zz+.05),(x+length*math.cos(a),y+length*math.sin(a),zz+.08),(x+length*.75*math.cos(a+.4),y+length*.75*math.sin(a+.4),zz+.05)];quad(g,ps,'hair')

def build(name):
 P.reset();g,col=Geometry(),Geometry();roofcol=Geometry();stem='street_prop_atlas';mat=P.material(name,P.OUT/'props',stem);meta={'neighborhood_group':8,'double_sided':True,'origin':'base centre at ground','collision':'Closed structural volumes; decorative foliage, wire, chains and fixtures excluded.'};selection=None
 if name in ['park_sign','park_sign_county']:
  county=name.endswith('county');post='wood' if county else 'steel'
  for x in [-1.20,1.20]:
   bevel(g,(x,0,1.20),(.12,.12,2.4),post,.012);box(col,(x,0,1.20),(.12,.12,2.4));g.ellipsoid((x,0,2.43),(.08,.08,.05),post,segments=12,rings=6)
  bevel(g,(0,0,1.60),(2.34,.13,1.26),'cloth',.045);box(col,(0,0,1.60),(2.34,.13,1.26));atlas=json.loads((P.OUT/'props/park_names_atlas.json').read_text());cell=next(c['id'] for c in atlas['cells'] if (c['owner']=='county' if county else c['label']=='Ella Mae Logan Park'));selectable_quad('sign',2.23,1.15,.075,1.025,mat,(8,16),(4096,4096),cell);marker('sign_center',(0,.09,1.6));selection={'sign':{'atlas':'park_names_county_atlas.png' if county else 'park_names_atlas.png','catalog':'park_names_atlas.json','default_cell':cell}};meta.update(footprint_m=[2.5,.2],branding='county' if county else 'city',park_names=85)
 elif name=='little_free_library':
  bevel(g,(0,0,.63),(.18,.18,1.26),'wood',.018);box(col,(0,0,.63),(.18,.18,1.26));bevel(g,(0,0,1.53),(.72,.44,.74),'paint',.025);box(col,(0,0,1.53),(.72,.44,.74));box(g,(0,.235,1.51),(.58,.035,.52),'black')
  for x in [-.31,.31]:bevel(g,(x,.27,1.52),(.065,.06,.62),'white',.01)
  for z in [1.21,1.83]:bevel(g,(0,.27,z),(.69,.06,.065),'white',.01)
  for i in range(7):
   x=-.235+i*.076;hh=.28+(i%3)*.065;bevel(g,(x,.275,1.245+hh/2),(.058,.07,hh),['cloth','red','pants','white','paint'][i%5],.006)
   for z in [1.29,1.245+hh-.04]:box(g,(x,.315,z),(.041,.009,.011),'skin')
  g.ellipsoid((.265,.325,1.5),(.025,.018,.025),'chrome',segments=10,rings=5);roof=Geometry()
  for side in [-1,1]:
   ps=[(side*.47,-.32,1.94),(0,-.32,2.28),(0,.32,2.28),(side*.47,.32,1.94)];slab(g,ps,.045,'rubber');slab(roofcol,ps,.045,'rubber')
  for y in [-.23,.23]:quad(g,[(-.36,y,1.88),(.36,y,1.88),(0,y,2.24)],'paint',[(0,0),(1,0),(.5,1)])
  marker('interaction',(0,.55,1.5));meta['footprint_m']=[1,.8]
 elif name=='gazebo':
  radius=2;ps=[(radius*math.sin(i*math.tau/8+math.pi/8),radius*math.cos(i*math.tau/8+math.pi/8),.15) for i in reversed(range(8))];slab(g,ps,.15,'wood');slab(col,ps,.15,'wood');posts=[]
  for i in range(8):
   a=i*math.tau/8+math.pi/8;x=1.75*math.sin(a);y=1.75*math.cos(a);posts.append((x,y));bevel(g,(x,y,1.42),(.14,.14,2.54),'wood',.012);box(col,(x,y,1.42),(.14,.14,2.54))
  for i in range(7):
   a,b=posts[i],posts[(i+1)%8]
   for z in [.35,1.12,2.61]:g.rod((*a,z),(*b,z),.035 if z<2 else .075,'wood',sides=4)
   for j in range(1,7):
    t=j/7;x=a[0]*(1-t)+b[0]*t;y=a[1]*(1-t)+b[1]*t;box(g,(x,y,.75),(.035,.035,.75),'wood')
  g.rod((0,0,2.71),(0,0,4.03),2.32,'rubber',sides=8,radius2=.06);roofcol.rod((0,0,2.71),(0,0,4.03),2.32,'rubber',sides=8,radius2=.06)
  for x,y in posts:g.rod((x,y,2.64),(0,0,3.86),.055,'wood',sides=4)
  box(g,(0,1.98,.038),(1.35,.35,.075),'wood');box(col,(0,1.98,.038),(1.35,.35,.075));g.ellipsoid((0,0,2.62),(.14,.14,.055),'gold',segments=12,rings=6);marker('light',(0,0,2.58));marker('entrance',(0,2.3,0));meta.update(footprint_m=[4,4],diameter_m=4,roof_diameter_m=4.64,walk_floor_height_m=.15,lod1_target_triangles=1200)
 elif name=='picnic_shelter':
  box(g,(0,0,.06),(6,10,.12),'skin');box(col,(0,0,.06),(6,10,.12))
  for x in [-2.4,2.4]:
   for y in [-4.35,0,4.35]:bevel(g,(x,y,1.45),(.15,.15,2.9),'steel',.01);box(col,(x,y,1.45),(.15,.15,2.9));box(g,(x,y,.14),(.30,.30,.10),'steel')
   box(g,(x,0,2.75),(.18,9.1,.28),'wood')
  for y in [-4.35,0,4.35]:
   box(g,(0,y,2.73),(5.1,.16,.18),'wood')
   for sign in [-1,1]:g.rod((sign*2.5,y,2.76),(0,y,4.15),.085,'wood',sides=4);g.rod((sign*1.4,y,2.76),(0,y,4.15),.045,'wood',sides=4)
  gable_roof(g,roofcol,5,9,2.90,1.4,trim=False)
  for y in [-3.5,3.5]:g.ellipsoid((0,y,2.65),(.15,.28,.055),'gold',segments=12,rings=6);marker('light' if y<0 else 'light_2',(0,y,2.60))
  marker('entrance',(0,5.3,0));meta.update(footprint_m=[6,10],roof_size_m=[6,10],walk_floor_height_m=.12)
 elif name=='drinking_fountain':
  g.rod((0,0,0),(0,0,.87),.16,'cloth',sides=20);col.rod((0,0,0),(0,0,.87),.16,'cloth',sides=12);g.rod((0,0,0),(0,0,.08),.24,'steel',sides=20)
  for x,z in [(0,.93),(.42,.69)]:
   if x:box(g,(.22,0,.55),(.44,.12,.12),'cloth');box(col,(.22,0,.55),(.44,.12,.12))
   g.tube([(x,0,z-.12),(x,0,z-.08),(x,0,z)],[.08,.17,.22],'chrome',sides=24);g.torus((x,0,z),.22,.018,'chrome',segments=32,sides=8,axis='Z');g.rod((x,0,z-.10),(x,0,z-.09),.033,'black',sides=12);col.rod((x,0,z-.12),(x,0,z+.015),.23,'steel',sides=12)
   g.tube([(x,.13,z),(x,.13,z+.10),(x,.08,z+.14),(x,.04,z+.10)],[.018]*4,'chrome',sides=10);g.ellipsoid((x,-.17,z-.02),(.03,.02,.025),'chrome',segments=12,rings=6)
  marker('water',(0,.04,1.03));marker('water_lower',(.42,.04,.79));meta['footprint_m']=[1,.6]
 elif name=='garden_bed':
  for z in [.12,.34]:
   for x in [-.44,.44]:bevel(g,(x,0,z),(.10,2.98,.20),'wood',.012)
   for y in [-1.44,1.44]:bevel(g,(0,y,z),(.8,.10,.20),'wood',.012)
  for x in [-.42,.42]:
   for y in [-1.42,1.42]:bevel(g,(x,y,.25),(.16,.16,.5),'wood',.014)
  box(g,(0,0,.37),(.8,2.8,.05),'black');box(col,(0,0,.22),(1,3,.44));planting(g,.62,2.60,.40,28);marker('planting_center',(0,0,.4));meta['footprint_m']=[1,3]
 elif name=='park_swing_set':
  for x in [-2,2]:
   for y in [-1.3,1.3]:g.rod((x,y,.04),(x,0,2.8),.065,'cloth',sides=12);col.rod((x,y,.04),(x,0,2.8),.07,'steel',sides=8);box(g,(x,y,.025),(.20,.20,.05),'steel')
   g.rod((x,-.67,1.35),(x,.67,1.35),.038,'cloth',sides=10)
  g.rod((-2.16,0,2.8),(2.16,0,2.8),.075,'cloth',sides=16);col.rod((-2.16,0,2.8),(2.16,0,2.8),.075,'steel',sides=8)
  for k,cx in enumerate([-.8,.8]):
   bevel(g,(cx,0,.48),(.58,.34,.075),'rubber',.028);box(col,(cx,0,.48),(.58,.34,.075));marker('seat_'+str(k+1),(cx,0,.53))
   for x in [cx-.26,cx+.26]:
    points=[(x,0,.52+i*2.2/32) for i in range(33)];g.tube(points,[.010 if i%2 else .018 for i in range(33)],'steel',sides=6);g.torus((x,0,2.76),.075,.014,'steel',segments=12,sides=6,axis='X')
  meta.update(footprint_m=[4.5,3],lod1_target_triangles=1200)
 elif name=='dog_park_fence':
  for x in [-1,1]:g.rod((x,0,0),(x,0,1.85),.038,'cloth',sides=12);g.ellipsoid((x,0,1.88),(.05,.05,.05),'cloth',segments=10,rings=5)
  for z in [.10,1.82]:g.rod((-1,0,z),(1,0,z),.024,'cloth',sides=10)
  for slope in [-1,1]:
   for i in range(-20,22):
    intercept=i*.13;points=[]
    for x in [-.96,.96]:
     z=slope*x+intercept
     if .13<=z<=1.78:points.append((x,.02,z))
    for z in [.13,1.78]:
     x=(z-intercept)/slope
     if -.96<=x<=.96:points.append((x,.02,z))
    if len(points)==2:g.rod(points[0],points[1],.006,'steel',sides=4)
  box(col,(0,0,.93),(2,.08,1.86));marker('snap_left',(-1,0,0));marker('snap_right',(1,0,0));meta.update(footprint_m=[2,.12],module_length_m=2)
 elif name=='flower_bed_edging':
  radius=2;count=14
  for i in range(count):
   a=-.5+(i+.5)/count;x=radius*math.sin(a);y=radius*math.cos(a)-radius;t=Geometry();bevel(t,(0,0,.12),(.137,.12,.24),'leather',.018);merge(g,t,(x,y,0),-a);c=Geometry();box(c,(0,0,.12),(.141,.12,.24));merge(col,c,(x,y,0),-a)
  for nm,a in [('snap_left',-.5),('snap_right',.5)]:marker(nm,(radius*math.sin(a),radius*math.cos(a)-radius,0));bpy.data.objects[nm].rotation_euler.z=-a
  meta.update(footprint_m=[2,.4],arc_length_m=2,curve_radius_m=2,curve_angle_radians=1,snap_yaw_radians={'snap_left':.5,'snap_right':-.5})
 else:raise ValueError(name)
 col.object('shell-colonly',mat)
 if roofcol.v:roofcol.object('roof-colonly',mat)
 o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));finish('props',name,meta,stem,selection)
if __name__=='__main__':
 for n in sys.argv[sys.argv.index('--')+1:]:build(n)
