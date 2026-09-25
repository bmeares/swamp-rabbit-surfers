"""Trail cafe/grocery with red brickwork, timber dining porch and bicycle landmark."""
from pathlib import Path
import sys,math,random,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
R=random.Random(830)
def box(g,c,size,region='wood'):
 x,y,z=c;dx,dy,dz=[v/2 for v in size];ids=[g.vert((x+sx*dx,y+sy*dy,z+sz*dz)) for sz in [-1,1] for sy in [-1,1] for sx in [-1,1]]
 for face in [(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)]:g.face([ids[i] for i in face],[g.uv_at(region,u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
def append_text(g,text,where,size,region='white'):
 bpy.ops.object.text_add(location=where,rotation=(math.pi/2,0,math.pi));o=bpy.context.object;o.data.body=text;o.data.align_x='CENTER';o.data.size=size;o.data.extrude=.006;o.data.bevel_depth=.0015;o.data.resolution_u=5;bpy.ops.object.convert(target='MESH');start=len(g.v)
 for v in o.data.vertices:g.vert(o.matrix_world@v.co)
 for f in o.data.polygons:g.face([start+i for i in f.vertices],[g.uv_at(region,.5,.5)]*len(f.vertices))
 bpy.data.objects.remove(o,do_unlink=True)
def brick(g,x,z,w=.23):
 # Recessed mortar and a modeled bevel catch grazing light at pedestrian distance.
 y=2.018;h=.065;b=.004;coords=[(-w/2,-h/2),(w/2,-h/2),(w/2,h/2),(-w/2,h/2)]
 outer=[g.vert((x+u,y,z+v)) for u,v in coords];inner=[g.vert((x+math.copysign(abs(u)-b,u),y+.018,z+math.copysign(abs(v)-b,v))) for u,v in coords]
 u0,v0=R.random()*.65,R.random()*.65
 uv=[g.uv_at('paint',u0+u*.3,v0+v*.3) for u,v in [(0,0),(1,0),(1,1),(0,1)]];g.face(inner,uv)
 for i in range(4):j=(i+1)%4;g.face((outer[i],outer[j],inner[j],inner[i]),[uv[i],uv[j],uv[j],uv[i]])
def window(g,x,w=2.1,z=1.9,h=1.9):
 box(g,(x,2.055,z),(w,.09,h),'glass')
 for dx in [-w/2,0,w/2]:g.box((x+dx,2.12,z),(.065,.11,h+.12),'wood',bevel=.007)
 for dz in [-h/2,0,h/2]:g.box((x,2.13,z+dz),(w+.14,.11,.065),'wood',bevel=.007)
 g.box((x,2.16,z-h/2-.08),(w+.30,.34,.13),'skin',bevel=.015)
 for j in range(6):box(g,(x,2.075,z+h/2-.14-j*.14),(w-.10,.04,.025),'white')
def picnic(g,x,y):
 for j in range(5):g.box((x,y+(j-2)*.145,.79),(2.25,.135,.065),'wood',bevel=.012)
 for sign in [-1,1]:
  for j in range(2):g.box((x,y+sign*(.66+j*.14),.46),(2.25,.13,.06),'wood',bevel=.010)
  for dx in [-.75,.75]:g.rod((x+dx,y+sign*.69,.06),(x+dx,y+sign*.19,.77),.048,'steel',sides=12)
 for dx in [-.75,.75]:g.rod((x+dx,y-.84,.43),(x+dx,y+.84,.43),.036,'steel',sides=12)
 for dx in [-.75,.75]:
  for dy in [-.3,.3]:g.ellipsoid((x+dx,y+dy,.828),(.008,.008,.002),'black',segments=8,rings=4)
def bike(g):
 for x in [-1.55,1.55]:
  g.torus((x,1.88,6.45),.70,.035,'red',segments=64,sides=10,axis='Y')
  # Geometry.torus supports X/Z; rotate this X-plane wheel into the facade XZ plane.
  start=len(g.v)-64*10
  for i in range(start,len(g.v)):
   px,py,pz=g.v[i];g.v[i]=(x+(py-1.88),1.88+(px-x),pz)
  for j in range(28):
   a=j*math.tau/28;g.rod((x,1.88,6.45),(x+.69*math.cos(a),1.88,6.45+.69*math.sin(a)),.006,'red',sides=6)
 for a,b in [((-1.55,6.45),(0,6.27)),((0,6.27),(-.55,7.33)),((-.55,7.33),(-1.55,6.45)),((-.55,7.33),(.95,7.33)),((.95,7.33),(0,6.27)),((.95,7.33),(1.55,6.45)),((.95,7.33),(1.12,7.69)),((.86,7.69),(1.47,7.69)),((-.55,7.33),(-.62,7.56))]:g.rod((a[0],1.88,a[1]),(b[0],1.88,b[1]),.039,'red',sides=16)
 g.box((-.62,1.88,7.56),(.52,.18,.05),'red',bevel=.025)
def main():
 P.reset();g=Geometry();name='swamp_rabbit_cafe'
 box(g,(0,0,.06),(25,24,.12),'skin');box(g,(0,-5,2.65),(20,14,5.18),'dark_paint')
 # Rear and side masonry keep real brick scale with repeated atlas panels.
 for side in ['rear','left','right']:
  length=20 if side=='rear' else 14
  for i in range(math.ceil(length/2.56)):
   a=i*2.56;b=min(length,a+2.56)
   for j in range(2):
    z0=.12+j*3.68;z1=min(5.24,z0+3.68)
    ps=[(t,z) for t,z in [(a,z0),(b,z0),(b,z1),(a,z1)]]
    ids=[g.vert((-10+t,-12.006,z) if side=='rear' else ((-10.006 if side=='left' else 10.006),-12+t,z)) for t,z in ps]
    g.face(ids,[g.uv_at('dark_paint',u,v) for u,v in [(0,0),((b-a)/2.56,0),((b-a)/2.56,(z1-z0)/3.68),(0,(z1-z0)/3.68)]])
 # Running-bond facade, with openings excluded from the masonry.
 openings=[(-7,2.2,.8,3.0),(-3.3,3.8,.85,2.8),(1.1,1.9,.1,3.0),(5.0,2.2,.8,3.0),(8.0,2.2,.8,3.0)]
 for row in range(68):
  z=.19+row*.075
  for col in range(84):
   x=-9.94+col*.24+(row%2)*.12
   if x>9.88 or any(abs(x-cx)<w/2+.1 and lo<z<hi for cx,w,lo,hi in openings):continue
   brick(g,x,z)
 # Coping, recessed storefront glazing and service counter.
 for y in [-12.08,2.08]:g.box((0,y,5.3),(20.38,.27,.24),'skin',bevel=.035)
 for x in [-10.08,10.08]:g.box((x,-5,5.3),(.27,14.36,.24),'skin',bevel=.035)
 for x in [-7,5,8]:window(g,x)
 window(g,-3.3,3.8,1.8,1.7);g.box((-3.3,2.64,1.04),(4.2,1.15,.13),'wood',bevel=.025)
 window(g,1.1,1.75,1.56,2.80);g.rod((1.70,2.28,1.22),(1.70,2.28,1.62),.019,'chrome',sides=16)
 g.box((0,2.07,4.35),(18.8,.14,.92),'leather',bevel=.02);append_text(g,'SWAMP RABBIT CAFE & GROCERY',(0,2.16,4.15),.53)
 # Covered timber porch with joists, rafters, brackets and standing-seam roof.
 for x in [-9.2,-4.6,0,4.6,9.2]:
  g.box((x,8.6,1.9),(.19,.19,3.6),'wood',bevel=.009)
  for sign in [-1,1]:g.rod((x,8.6,3.07),(x+sign*.68,8.6,3.77),.067,'wood',sides=4)
 for y in [2.5,8.6]:g.box((0,y,3.8),(20.0,.20,.29),'wood',bevel=.012)
 for i in range(34):x=-9.9+i*.60;g.box((x,5.55,3.9),(.075,6.6,.21),'wood',bevel=.006)
 box(g,(0,5.6,4.045),(20.3,6.9,.065),'rubber')
 for i in range(101):x=-10+i*.20;g.rod((x,2.15,4.09),(x,9.05,4.09),.012,'steel',sides=8)
 # Visible strings of warm lamps, ceiling fans and patio furniture.
 for y in [3.1,5.6,8.3]:
  points=[(-9.6+j*.4,y,3.60-.18*math.sin(j/48*math.pi)**2) for j in range(49)];g.tube(points,[.008]*49,'black',sides=6)
  for j in range(17):
   x=-9.6+j*1.2;z=3.60-.18*math.sin(j/16*math.pi)**2;g.rod((x,y,z),(x,y,z-.12),.015,'black',sides=8);g.ellipsoid((x,y,z-.18),(.043,.043,.058),'gold',segments=12,rings=8)
 for x in [-6,0,6]:
  g.rod((x,5.4,3.83),(x,5.4,3.25),.035,'black',sides=12);g.ellipsoid((x,5.4,3.23),(.17,.17,.07),'black',segments=24,rings=10)
  for k in range(5):
   a=k*math.tau/5;g.rod((x+.12*math.cos(a),5.4+.12*math.sin(a),3.22),(x+.74*math.cos(a),5.4+.74*math.sin(a),3.24),.07,'wood',sides=4)
 for x,y in [(-6.9,4.4),(-6.9,7.2),(-.5,4.4),(-.5,7.2),(6.6,4.4),(6.6,7.2)]:picnic(g,x,y)
 for j in range(7):
  x=-4.5+j*1.4;pts=[(x-.35,10.7,.14),(x-.35,10.7,.64)]+[(x+.35*math.cos(math.pi-k*math.pi/20),10.7,.64+.35*math.sin(math.pi-k*math.pi/20)) for k in range(21)]+[(x+.35,10.7,.14)];g.tube(pts,[.033]*len(pts),'cloth',sides=12)
 for x in [-10.7,10.7]:
  g.box((x,6.4,.49),(1.1,1.5,.75),'wood',bevel=.02)
  for j in range(40):
   a=R.random()*math.tau;r=R.random()*.55;g.ellipsoid((x+r*math.cos(a),6.4+r*math.sin(a),.98+R.random()*.5),(.12,.08,.21),'hair',segments=8,rings=6)
 # Flat grocery roof with seams, exhaust vents and the identifying roof bicycle.
 box(g,(0,-5,5.23),(19.8,13.8,.10),'rubber')
 for j in range(81):x=-9.9+j*.245;g.rod((x,-11.8,5.3),(x,1.8,5.3),.012,'steel',sides=8)
 for x in [-5.4,5.4]:
  g.box((x,-7,5.65),(1.8,2.4,.7),'steel',bevel=.035)
  for j in range(12):box(g,(x-.78+j*.14,-5.785,5.65),(.05,.025,.52),'black')
 bike(g)
 mat=P.material(name,P.OUT/'landmarks');o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(35))
 # Exterior shell collision and continuous patio floor; aisles remain navigable.
 c=Geometry();box(c,(0,-5,2.65),(20,14,5.18));P.mesh('building-colonly',c.v,c.f,c.uv)
 P.mesh('patio-colonly',[(-12.5,-12,.12),(12.5,-12,.12),(12.5,12,.12),(-12.5,12,.12)],[(0,1,2,3)])
 for name_m,p in [('entrance',(1.1,2.45,.12)),('counter',(-3.3,3.5,.12)),('patio',(0,7.1,.12))]:
  marker=bpy.data.objects.new(name_m,None);bpy.context.collection.objects.link(marker);marker.location=p
 # Ground anchors let the engine add furniture collision without rebuilding visuals.
 furniture=[(f'picnic_table_{i}',(x,y,.12),(2.25,.71,1.73)) for i,(x,y) in enumerate([(-6.9,4.4),(-6.9,7.2),(-.5,4.4),(-.5,7.2),(6.6,4.4),(6.6,7.2)])]
 furniture += [(f'bike_rack_{i}',(-4.5+i*1.4,10.7,.12),(.766,.903,.066)) for i in range(7)]
 furniture += [(f'planter_{i}',(x,6.4,.12),(1.1,.745,1.5)) for i,x in enumerate([-10.7,10.7])]
 for name_m,p,size in furniture:
  marker=bpy.data.objects.new(name_m,None);bpy.context.collection.objects.link(marker);marker.location=p
  marker['collider_size_godot_xyz']=list(size);marker['collider_center_offset_godot_xyz']=[0,size[1]/2,0]
 P.export('landmarks',name,{'footprint_m':[25,24],'reference':'https://www.swamprabbitcafe.com/ourstory','modeled_limit':'Authored approximate grocery/patio interpretation, not a survey; reference photograph informs timber porch, string lights, fans and picnic furniture.','emission':'Warm string lamps and low interior window emission in dedicated PNG.','collision':'Exterior grocery shell plus continuous patio floor; decorative furniture uses optional engine proximity collision.','details':'Running-bond beveled facade bricks, coping, glazed service windows/counter, timber rafters/braces, seam roofs, ceiling fans, six picnic tables, seven bike racks, planters, roof bicycle.'})
if __name__=='__main__':main()
