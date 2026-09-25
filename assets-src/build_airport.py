"""KGMU exterior terminal, reusable hangar and airport furnishing assets."""
from pathlib import Path
import sys,math,random,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_cafe import box,append_text

def marker(name,p):
 o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.location=p;return o

def collision_box(name,c,size):
 g=Geometry();box(g,c,size);return P.mesh(name,g.v,g.f,g.uv)

def pane(g,x,y,z,w,h,back=False):
 sign=-1 if back else 1
 box(g,(x,y,z),(w,.045,h),'glass')
 for dx in [-w/2,0,w/2]:g.box((x+dx,y+sign*.035,z),(.06,.085,h+.10),'steel',bevel=.006)
 for dz in [-h/2,0,h/2]:g.box((x,y+sign*.04,z+dz),(w+.11,.085,.06),'steel',bevel=.006)
 g.box((x,y+sign*.06,z-h/2-.05),(w+.22,.23,.085),'white',bevel=.010)

def cladding(g,width,depth,cy,z0,height,second=False):
 nx=math.ceil(width/1.2);ny=math.ceil(depth/1.2);nz=math.ceil(height/.8)
 for side in ['front','back','left','right']:
  along=width if side in ['front','back'] else depth;n=nx if side in ['front','back'] else ny
  for i in range(n):
   p=-along/2+(i+.5)*along/n
   for j in range(nz):
    z=z0+(j+.5)*height/nz
    if side in ['front','back'] and ((second and 4.75<z<6.65) or (not second and .75<z<3.35)) and any(abs(p-x)<1.6 for x in ([-10,-6,-2,2,6,10] if second else [-14,-10,-6,-2,2,6,10,14])):continue
    center=(p,cy+(depth/2+.02)*(1 if side=='front' else -1),z) if side in ['front','back'] else ((width/2+.02)*(1 if side=='right' else -1),cy+p,z)
    size=(along/n-.018,.05,height/nz-.018) if side in ['front','back'] else (.05,along/n-.018,height/nz-.018)
    g.box(center,size,'paint',bevel=.005,bevel_segments=1)

def terminal():
 P.reset();g=Geometry();name='kgmu_terminal'
 box(g,(0,0,.075),(38,26,.15),'skin');box(g,(0,0,2.15),(34,16,4),'paint');cladding(g,34,16,0,.15,4)
 box(g,(0,-2,5.85),(24,10,3.4),'paint');cladding(g,24,10,-2,4.15,3.4,True)
 for y in [-8.15,8.15]:g.box((0,y,4.11),(34.5,.34,.23),'white',bevel=.02)
 for x in [-17.15,17.15]:g.box((x,0,4.11),(.34,16.5,.23),'white',bevel=.02)
 for y in [-7.15,3.15]:g.box((0,y,7.55),(24.5,.34,.30),'white',bevel=.02)
 for x in [-12.15,12.15]:g.box((x,-2,7.55),(.34,10.5,.30),'white',bevel=.02)
 for back in [False,True]:
  y=-8.05 if back else 8.05
  for x in [-14,-10,-6,-2,2,6,10,14]:pane(g,x,y,2.1,2.8,2.5,back)
  for x in [-10,-6,-2,2,6,10]:pane(g,x,-7.05 if back else 3.05,5.68,1.7,1.55,back)
 # Apron-facing glazed entrance with blue columns and central white gable.
 for x in [-3.6,3.6]:g.box((x,9.1,2.20),(.43,.43,4.1),'dark_paint',bevel=.018)
 box(g,(0,8.6,2.2),(3.4,.14,3.9),'glass')
 for x in [-1.7,0,1.7]:g.box((x,8.72,2.2),(.075,.12,4),'steel',bevel=.006)
 for x in [-.17,.17]:g.rod((x,8.84,1.2),(x,8.84,1.7),.018,'chrome',sides=12)
 ids=[g.vert(p) for p in [(-5,8.95,4.1),(5,8.95,4.1),(0,8.95,7.1)]];g.face(ids,[g.uv_at('paint',u,v) for u,v in [(0,0),(1,0),(.5,1)]])
 for a,b in [((-5,8.95,4.1),(0,8.95,7.1)),((0,8.95,7.1),(5,8.95,4.1))]:g.rod(a,b,.085,'white',sides=4)
 g.box((0,8.98,4.32),(7.2,.16,.6),'dark_paint',bevel=.03);append_text(g,'GREENVILLE DOWNTOWN AIRPORT',(0,9.08,4.2),.27);append_text(g,'GMU',(0,9.06,5.0),.80,'dark_paint')
 # Control tower: opaque support, maintenance platform, outward-sloped cab glazing.
 box(g,(0,-2,9.1),(5.5,5.5,3.1),'paint');g.box((0,-2,10.55),(7.5,7.5,.22),'white',bevel=.03)
 for side in [-1,1]:
  for axis in [0,1]:
   def pt(t,z):return (side*3.6,-2+t,z) if axis==0 else (t,-2+side*3.6,z)
   for z in [10.9,11.55]:g.rod(pt(-3.6,z),pt(3.6,z),.021,'steel',sides=10)
   for k in range(13):g.rod(pt(-3.6+k*.6,10.66),pt(-3.6+k*.6,11.6),.018,'steel',sides=8)
 for i in range(8):
  a0=math.pi/8+i*math.tau/8;a1=a0+math.tau/8
  p0=(2.85*math.cos(a0),-2+2.85*math.sin(a0),11);p1=(2.85*math.cos(a1),-2+2.85*math.sin(a1),11);q0=(3.35*math.cos(a0),-2+3.35*math.sin(a0),13.25);q1=(3.35*math.cos(a1),-2+3.35*math.sin(a1),13.25)
  ids=[g.vert(p) for p in [p0,p1,q1,q0]];g.face(ids,[g.uv_at('glass',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
  for a,b in [(p0,q0),(p0,p1),(q0,q1)]:g.rod(a,b,.065,'dark_paint',sides=10)
 g.box((0,-2,13.45),(7.5,7.5,.33),'white',bevel=.10)
 for x in [-2.9,2.9]:
  g.rod((x,-4.9,13.6),(x,-4.9,16.5),.035,'steel',sides=12);g.rod((x,-4.9,14.4),(x,-4.9,15.0),.067,'black',sides=12)
 g.rod((0,-2,13.6),(0,-2,14.25),.12,'steel',sides=16);g.ellipsoid((0,-2,14.46),(.25,.25,.34),'red',segments=24,rings=12);marker('light',(0,-2,14.46))
 # External ladder and roof service fittings remain readable near the building.
 for x in [-.38,.38]:g.rod((x,.85,7.6),(x,.85,13.4),.03,'steel',sides=10)
 for j in range(20):g.rod((-.38,.85,7.6+j*.29),(.38,.85,7.6+j*.29),.018,'steel',sides=8)
 for x in [-8.5,8.5]:
  g.box((x,-3,8.05),(1.4,2,.7),'steel',bevel=.035)
  for j in range(10):box(g,(x-.58+j*.13,-1.98,8.05),(.04,.018,.50),'black')
 # Low planting beds, bollards and a clear apron approach.
 rng=random.Random(839)
 for x in [-14,-8,8,14]:
  g.box((x,10.9,.38),(3.4,1.3,.46),'skin',bevel=.06)
  for j in range(24):g.ellipsoid((x+rng.uniform(-1.4,1.4),10.9+rng.uniform(-.4,.4),.70+rng.uniform(0,.30)),(.30,.23,.29),'hair',segments=10,rings=7)
 for x in [-5.2,5.2]:
  g.rod((x,11.6,.15),(x,11.6,1.1),.07,'dark_paint',sides=16);g.ellipsoid((x,11.6,1.06),(.08,.08,.10),'gold',segments=16,rings=10)
 mat=P.material(name,P.OUT/'landmarks');obj=g.object(name,mat);obj.data.set_sharp_from_angle(angle=math.radians(35))
 collision_box('terminal_base-colonly',(0,0,2.15),(34,16,4));collision_box('terminal_upper-colonly',(0,-2,5.85),(24,10,3.4));collision_box('terminal_tower-colonly',(0,-2,10.4),(7.5,7.5,5.7));P.mesh('apron-colonly',[(-19,-13,.15),(19,-13,.15),(19,13,.15),(-19,13,.15)],[(0,1,2,3)])
 marker('entrance',(0,9.9,.15));marker('apron',(0,12,.15))
 P.export('landmarks',name,{'footprint_m':[38,26],'double_sided':True,'reference':'https://www.greenvilledowntownairport.com/about-gmu','modeled_limit':'Approximate authored exterior from the airport public photograph; white terminal, blue columns, gabled entrance and glazed control tower. Not surveyed; no interior.','collision':'Three exterior shell volumes plus continuous apron slab.','emission':'Warm window/bollard lenses and red tower beacon, light empty on beacon.'})

def hangar():
 P.reset();g=Geometry();name='kgmu_hangar';width=24;depth=22;eave=6.2;peak=8.5
 box(g,(0,0,.075),(25,24,.15),'skin')
 for x in [-12,12]:box(g,(x,0,3.17),(.16,22,6.04),'paint')
 box(g,(0,-11,3.17),(24,.16,6.04),'paint')
 # Gabled roof and end wall, with rolled standing seams and exposed portal frames.
 for side in [-1,1]:
  ps=[(0,-11.4,peak),(side*12.5,-11.4,eave),(side*12.5,11.4,eave),(0,11.4,peak)];ids=[g.vert(p) for p in ps];g.face(ids,[g.uv_at('steel',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
  ids=[g.vert(p) for p in [(0,-11.1,peak),(side*12,-11.1,eave),(0,-11.1,eave)]];g.face(ids,[g.uv_at('paint',u,v) for u,v in [(0,1),(1,0),(0,0)]])
  for j in range(51):
   x=side*j*.245;z=peak-(peak-eave)*abs(x)/12.5;g.rod((x,-11.4,z+.02),(x,11.4,z+.02),.012,'chrome',sides=6)
  # Corrugated wall ribs at a real 0.25m pitch.
  for j in range(89):
   y=-11+j*.25;g.rod((side*12.11,y,.15),(side*12.11,y,6.2),.022,'steel',sides=6)
  g.rod((side*12.45,-11.4,6.18),(side*12.45,11.4,6.18),.060,'steel',sides=12)
  g.rod((side*12.45,-10.8,.15),(side*12.45,-10.8,6.15),.045,'steel',sides=12)
 for j in range(97):x=-12+j*.25;g.rod((x,-11.11,.15),(x,-11.11,6.2),.022,'steel',sides=6)
 for y in [-10,-6,-2,2,6,10]:
  for side in [-1,1]:
   g.rod((side*11.75,y,.15),(side*11.75,y,6.1),.085,'dark_paint',sides=8)
   g.rod((side*11.75,y,6.1),(0,y,8.3),.085,'dark_paint',sides=8)
   g.rod((side*11.75,y,6.1),(0,y,6.1),.04,'steel',sides=6)
   for k in range(4):
    x=side*(k+1)*2.3;z=8.3-2.2*abs(x)/11.75;g.rod((x,y,6.1),(x,y,z),.029,'steel',sides=6)
 # Door leaves are fully retracted against the inside side walls: 20m clear opening.
 for side in [-1,1]:
  box(g,(side*11.0,10.85,3.0),(1.9,.15,5.7),'dark_paint')
  for j in range(11):g.box((side*11.0,10.95,.4+j*.51),(1.78,.06,.47),'paint',bevel=.006)
  g.rod((side*10,11.03,.15),(side*10,11.03,5.9),.05,'steel',sides=10)
 box(g,(0,10.9,6.1),(24.4,.25,.35),'steel');g.box((0,11.08,6.32),(10,.13,.72),'dark_paint',bevel=.012);append_text(g,'GMU  HANGAR',(0,11.17,6.16),.50)
 for x in [-8,0,8]:
  box(g,(x,1,7.74),(1.1,.25,.10),'gold');marker('interior_light_'+str(x),(x,1,7.69))
  box(g,(x,11.15,5.85),(.43,.20,.17),'gold')
 for x in [-9,9]:
  g.box((x,-9.8,.65),(1.25,.75,1),'steel',bevel=.025)
  for j in range(3):box(g,(x,-9.38,.40+j*.24),(1.05,.07,.17),'dark_paint')
 # Painted parking guides stay flush with the floor.
 for x in [-4.5,4.5]:box(g,(x,0,.153),(.08,15,.005),'white')
 mat=P.material(name,P.OUT/'landmarks');o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38))
 for side in [-1,1]:collision_box('hangar_side_'+str(side)+'-colonly',(side*12,0,3.15),(.20,22,6))
 collision_box('hangar_back-colonly',(0,-11,3.15),(24,.20,6));P.mesh('apron-colonly',[(-12.5,-12,.15),(12.5,-12,.15),(12.5,12,.15),(-12.5,12,.15)],[(0,1,2,3)])
 roof=Geometry()
 for side in [-1,1]:
  start=len(roof.v);ps=[(0,-11.4,peak),(side*12.5,-11.4,eave),(side*12.5,11.4,eave),(0,11.4,peak)]
  if side<0:ps.reverse()
  for dz in [-.15,0]:
   for x,y,z in ps:roof.vert((x,y,z+dz))
  for f in [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]:roof.face([start+i for i in f],[roof.uv_at('steel',.5,.5)]*4)
 P.mesh('roof-colonly',roof.v,roof.f,roof.uv)
 marker('entrance',(0,11.5,.15));marker('plane_parking',(0,0,.15));marker('light',(0,1,7.69))
 P.export('landmarks',name,{'footprint_m':[25,24],'clear_door_width_m':20,'clear_door_height_m':5.7,'double_sided':True,'modular':True,'collision':'Side/back walls, solid sloped roof and continuous floor; entry and aircraft bay remain open.','emission':'Warm interior/entry lamps; no need to illuminate the whole white roof.','modeled_limit':'Original general-aviation hangar module; authored dimensions, not a surveyed individual KGMU hangar.'})

def hangar_large():
 from build_house_kit import slab
 from build_street_props import prop_text
 P.reset();g=Geometry();roof=Geometry();name='kgmu_hangar_large';width=40;depth=36;eave=8;peak=10.8
 box(g,(0,0,.075),(41,38,.15),'skin')
 for side in [-1,1]:
  box(g,(side*20,0,4.075),(.16,36,7.85),'paint')
  ps=[(0,-18.4,peak),(side*20.5,-18.4,eave),(side*20.5,18.4,eave),(0,18.4,peak)]
  slab(g,ps,.12,'steel');slab(roof,ps,.15,'steel')
  # Closed rear gable with continuous body below.
  start=len(g.v)
  for y in [-18.06,-18.18]:
   for x,z in [(0,peak),(side*20,eave),(0,eave)]:g.vert((x,y,z))
  for face in [(0,1,2),(5,4,3),(0,3,4,1),(1,4,5,2),(2,5,3,0)]:g.face([start+i for i in face],[g.uv_at('paint',.5,.5)]*len(face))
  for j in range(83):
   x=side*j*.25;z=peak-(peak-eave)*abs(x)/20.5
   g.rod((x,-18.4,z+.02),(x,18.4,z+.02),.012,'chrome',sides=6)
  for j in range(145):
   y=-18+j*.25;g.rod((side*20.11,y,.15),(side*20.11,y,eave),.022,'steel',sides=6)
  g.rod((side*20.45,-18.4,eave-.04),(side*20.45,18.4,eave-.04),.060,'steel',sides=12)
  for y in [-17.7,17.7]:g.rod((side*20.45,y,.15),(side*20.45,y,eave-.06),.045,'steel',sides=12)
 box(g,(0,-18,4.075),(40,.16,7.85),'paint')
 for j in range(161):
  x=-20+j*.25;g.rod((x,-18.11,.15),(x,-18.11,eave),.022,'steel',sides=6)
 # Exposed portal frames keep the central aircraft corridor unobstructed.
 for y in [-17,-13,-9,-5,-1,3,7,11,15,17]:
  for side in [-1,1]:
   g.rod((side*19.72,y,.15),(side*19.72,y,7.82),.095,'dark_paint',sides=8)
   g.rod((side*19.72,y,7.82),(0,y,10.57),.095,'dark_paint',sides=8)
   g.rod((side*19.72,y,7.82),(0,y,7.82),.045,'steel',sides=6)
   for k in range(5):
    x=side*(k+1)*3.2;z=10.57-2.75*abs(x)/19.72;g.rod((x,y,7.82),(x,y,z),.029,'steel',sides=6)
 # Fully retracted sliding leaves provide a 32m wide aperture.
 for side in [-1,1]:
  box(g,(side*18,17.84,3.9),(3.9,.18,7.5),'dark_paint')
  for j in range(14):box(g,(side*18,17.95,.43+j*.53),(3.78,.07,.49),'paint')
  g.rod((side*16,18.03,.15),(side*16,18.03,7.7),.055,'steel',sides=10)
 box(g,(0,17.95,7.82),(40.4,.30,.35),'steel');box(g,(0,18.14,8.22),(11,.14,.80),'dark_paint');prop_text(g,'GMU  HANGAR',(0,18.23,8.03),.60)
 for i,x in enumerate([-13,0,13]):
  for j,y in enumerate([-9,9]):
   z=peak-(peak-eave)*abs(x)/20.5-.46
   box(g,(x,y,z),(1.35,.30,.12),'gold');marker(f'interior_light_{i}_{j}',(x,y,z-.07))
  box(g,(x,18.23,7.5),(.52,.23,.18),'gold')
 for x in [-17,17]:
  box(g,(x,-16.6,.65),(1.6,.80,1),'steel')
  for j in range(3):box(g,(x,-16.17,.4+j*.24),(1.4,.07,.17),'dark_paint')
 for x in [-5.5,5.5]:box(g,(x,0,.153),(.08,26,.005),'white')
 mat=P.material(name,P.OUT/'landmarks');o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38))
 for side in [-1,1]:collision_box('hangar_side_'+str(side)+'-colonly',(side*20,0,4.075),(.20,36,7.85))
 collision_box('hangar_back-colonly',(0,-18,4.075),(40,.20,7.85));P.mesh('roof-colonly',roof.v,roof.f,roof.uv)
 P.mesh('apron-colonly',[(-20.5,-19,.15),(20.5,-19,.15),(20.5,19,.15),(-20.5,19,.15)],[(0,1,2,3)])
 marker('entrance',(0,18.5,.15));marker('plane_parking',(0,0,.15));marker('light',(0,9,peak-.53))
 P.export('landmarks',name,{'body_footprint_m':[width,depth],'footprint_m':[41,38],'clear_door_width_m':32,'clear_door_height_m':7.495,'double_sided':True,'modular':True,'collision':'Same five roles as original: side/back walls, solid sloped roof and continuous floor. Open entry and aircraft bay.','emission':'Six warm interior lamps below the roof slope and three entry lamps.','modeled_limit':'Original larger general-aviation module; authored dimensions, not a surveyed KGMU building.'})

def windsock():
 P.reset();g=Geometry();name='airport_windsock'
 g.rod((0,0,0),(0,0,.12),.28,'skin',sides=32);g.rod((0,0,.12),(0,0,5.7),.048,'steel',sides=24,radius2=.033)
 # Stays and rotating yoke; windsock points toward Blender +Y / Godot -Z.
 for a in [0,math.tau/3,2*math.tau/3]:g.rod((math.cos(a)*.8,math.sin(a)*.8,.05),(0,0,3.6),.009,'steel',sides=8)
 g.rod((0,0,5.65),(0,.48,5.65),.03,'steel',sides=12)
 rows=[]
 for j in range(41):
  t=j/40;y=.48+t*2.4;z=5.55-.46*t*t;radius=.32*(1-t)+.11*t;row=[]
  for k in range(40):
   a=k*math.tau/40;r=radius*(1+.025*math.sin(a*4+t*17));row.append(g.vert((r*math.cos(a),y,z+r*math.sin(a))))
  rows.append(row)
  if j:
   for k in range(40):g.face((rows[j-1][k],rows[j-1][(k+1)%40],row[(k+1)%40],row[k]),[g.uv_at('cloth' if int((j-.5)/8)%2==0 else 'white',u,v) for u,v in [(k/40,(j-1)/40),((k+1)/40,(j-1)/40),((k+1)/40,j/40),(k/40,j/40)]])
 # Open mouth rim and four fine yoke stays; no artificial end caps on the cloth.
 ring=[(.326*math.cos(k*math.tau/64),.48,5.55+.326*math.sin(k*math.tau/64)) for k in range(65)];g.tube(ring,[.009]*65,'steel',sides=8)
 for k in range(4):a=k*math.pi/2;g.rod((0,.25,5.65),(.32*math.cos(a),.48,5.55+.32*math.sin(a)),.008,'steel',sides=6)
 g.ellipsoid((0,0,5.86),(.075,.075,.10),'gold',segments=20,rings=10)
 mat=P.material(name,P.OUT/'props');g.object(name,mat);marker('light',(0,0,5.86));marker('wind_axis',(0,2,5.3));collision_box('pole-colonly',(0,0,2.85),(.10,.10,5.7))
 P.export('props',name,{'double_sided':True,'wind_direction':'Cloth extends Godot -Z. Rotate whole prop around Y to match wind; cloth is static curved geometry.','emission':'Small lit mast cap; light empty at cap.','collision':'Pole only; guy wires and fabric non-colliding.'})

def edge_light(name):
 P.reset();g=Geometry();g.rod((0,0,0),(0,0,.06),.12,'skin',sides=32);g.rod((0,0,.06),(0,0,.48),.023,'cloth' if name=='runway_edge_light' else 'dark_paint',sides=24)
 g.rod((0,0,.46),(0,0,.49),.062,'steel',sides=32)
 g.ellipsoid((0,0,.56),(.056,.056,.095),'gold',segments=32,rings=18)
 for z in [.50,.53,.56,.59,.62]:g.torus((0,0,z),.058,.002,'gold',segments=32,sides=8,axis='Z')
 for a in [0,math.pi/2,math.pi,math.pi*1.5]:g.rod((.067*math.cos(a),.067*math.sin(a),.48),(.067*math.cos(a),.067*math.sin(a),.65),.0025,'steel',sides=6)
 g.rod((0,0,.652),(0,0,.662),.071,'steel',sides=32)
 mat=P.material(name,P.OUT/'props');g.object(name,mat);marker('light',(0,0,.56))
 P.export('props',name,{'height_m':.662,'emission':'Blue' if name=='taxiway_edge_light' else 'Warm-white','light_empty_godot_m':[0,.56,0],'collision':'None, small breakaway-style scenery light; engine light pooling owns illumination.'})

if __name__=='__main__':
 for name in sys.argv[sys.argv.index('--')+1:]:
  if name=='kgmu_terminal':terminal()
  elif name=='kgmu_hangar':hangar()
  elif name=='kgmu_hangar_large':hangar_large()
  elif name=='airport_windsock':windsock()
  elif name in ['runway_edge_light','taxiway_edge_light']:edge_light(name)
  else:raise ValueError(name)
