"""Reference-informed civic landmarks with pedestrian architectural detail."""
from pathlib import Path
import sys,math,random,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_cafe import box,append_text
R=random.Random(722)
def quad(g,ps,region,uv=None):
 ids=[g.vert(p) for p in ps];g.face(ids,[g.uv_at(region,u,v) for u,v in (uv or [(0,0),(1,0),(1,1),(0,1)])])
def bevel(g,c,size,region='skin',width=.025):g.box(c,size,region,bevel=width,bevel_segments=1)
def brick_face(g,a,b,z0,z1):
 a,b=Vector(a),Vector(b);length=(b-a).length;nx=math.ceil(length/2.56);nz=math.ceil((z1-z0)/3.4)
 for ix in range(nx):
  p=a.lerp(b,ix/nx);q=a.lerp(b,(ix+1)/nx)
  for iz in range(nz):
   zz=z0+iz*(z1-z0)/nz;zh=z0+(iz+1)*(z1-z0)/nz
   quad(g,[p+Vector((0,0,zz)),q+Vector((0,0,zz)),q+Vector((0,0,zh)),p+Vector((0,0,zh))],'dark_paint',[(0,0),(length/nx/2.56,0),(length/nx/2.56,(zh-zz)/3.4),(0,(zh-zz)/3.4)])
def brick_box(g,c,size):
 x,y,z=c;dx,dy,dz=[d/2 for d in size];box(g,c,size,'paint')
 for a,b in [((x-dx,y-dy-.002,0),(x+dx,y-dy-.002,0)),((x+dx+.002,y-dy,0),(x+dx+.002,y+dy,0)),((x+dx,y+dy+.002,0),(x-dx,y+dy+.002,0)),((x-dx-.002,y+dy,0),(x-dx-.002,y-dy,0))]:brick_face(g,a,b,z-dz,z+dz)
def flat_floor(g,name,ps):
 quad(g,ps,'skin');P.mesh(name,ps,[(0,1,2,3)])
def collision_box(name,c,size):
 geom=Geometry();box(geom,c,size);P.mesh(name,geom.v,geom.f)
def marker(name,p):
 o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.location=p

def bench(g,x,y,length=4):
 for i in range(7):bevel(g,(x,y-.42+i*.14,.55),(length,.115,.09),'wood',.012)
 for dx in [-length*.38,length*.38]:
  bevel(g,(x+dx,y,.28),(.14,.76,.5),'steel',.025)
  for yy in [-.30,.30]:g.ellipsoid((x+dx,y+yy,.563),(.016,.016,.004),'chrome',segments=8,rings=4)

def append_text_centered(g,text,where,size,region='white'):
 # b37: append_text() aligns the text TOP at `where`, so the lettering hung down over the planter coping. This one centres the
 # lettering's vertical extent on where.z (the glyph bounding box, not the line box).
 import bpy,math
 bpy.ops.object.text_add(location=(0,0,0),rotation=(math.pi/2,0,math.pi));o=bpy.context.object;o.data.body=text;o.data.align_x='CENTER';o.data.size=size;o.data.extrude=.006;o.data.bevel_depth=.0015;o.data.resolution_u=5;bpy.ops.object.convert(target='MESH')
 zs=[(o.matrix_world@v.co).z for v in o.data.vertices];dz=where[2]-(min(zs)+max(zs))*.5
 start=len(g.v)
 for v in o.data.vertices:
  q=o.matrix_world@v.co;g.vert((q.x+where[0],q.y+where[1],q.z+dz))
 for f in o.data.polygons:g.face([start+i for i in f.vertices],[g.uv_at(region,.5,.5)]*len(f.vertices))
 bpy.data.objects.remove(o,do_unlink=True)
def stone_planter(g,x,y,w,d):
 box(g,(x,y,.52),(w,d,1.04),'leather')
 for row in range(4):
  z=.13+row*.25
  for edge in range(4):
   length=w if edge%2==0 else d;count=math.ceil(length/.58)
   for i in range(count):
    a=-length/2+(i+.5)*length/count
    c=(x+a,y+(d/2+.01)*(1 if edge==0 else -1),z) if edge%2==0 else (x+(w/2+.01)*(1 if edge==1 else -1),y+a,z)
    size=(length/count-.015,.10,.23) if edge%2==0 else (.10,length/count-.015,.23)
    bevel(g,c,size,'leather',.015)
 for c,size in [((x,y+d/2,1.075),(w+.16,.4,.16)),((x,y-d/2,1.075),(w+.16,.4,.16)),((x+w/2,y,1.075),(.4,d,.16)),((x-w/2,y,1.075),(.4,d,.16))]:bevel(g,c,size,'skin',.025)
 box(g,(x,y,1.01),(w-.45,d-.45,.03),'black')
 for i in range(int(w*d*2)):
  px=x+R.uniform(-w/2+.3,w/2-.3);py=y+R.uniform(-d/2+.3,d/2-.3)
  for j in range(3):g.rod((px,py,1.02),(px+R.uniform(-.16,.16),py+R.uniform(-.16,.16),R.uniform(1.22,1.55)),.035,'hair',sides=5,radius2=.002)

def glass_grid(g,x0,x1,y,z0,z1,nx,nz):
 for ix in range(nx):
  for iz in range(nz):
   xa=x0+(x1-x0)*ix/nx;xb=x0+(x1-x0)*(ix+1)/nx;za=z0+(z1-z0)*iz/nz;zb=z0+(z1-z0)*(iz+1)/nz
   quad(g,[(xa+.018,y,za+.018),(xb-.018,y,za+.018),(xb-.018,y,zb-.018),(xa+.018,y,zb-.018)],'glass')
   # Point-fixed glass spiders and bosses are visible along the entrance elevation.
   for px in [xa+.085,xb-.085]:
    for zz in [za+.085,zb-.085]:
     g.rod((px,y-.01,zz),(px,y+.045,zz),.023,'chrome',sides=8)
  xx=x0+(x1-x0)*ix/nx;bevel(g,(xx,y+.06,(z0+z1)/2),(.065,.12,z1-z0),'steel',.012)
 for iz in range(nz+1):
  zz=z0+(z1-z0)*iz/nz;bevel(g,((x0+x1)/2,y+.06,zz),(x1-x0,.12,.065),'steel',.012)

def hvac(g,x,y,z):
 bevel(g,(x,y,z+.7),(3.5,2.2,1.4),'steel',.07)
 for sx in [-.9,.9]:
  g.ellipsoid((x+sx,y,z+1.45),(.66,.66,.07),'black',segments=24,rings=4)
  g.torus((x+sx,y,z+1.51),.67,.023,'chrome',segments=32,sides=6,axis='Z')
  for i in range(15):
   off=-.56+i*.08;length=math.sqrt(max(0,.6*.6-off*off));g.rod((x+sx+off,y-length,z+1.52),(x+sx+off,y+length,z+1.52),.012,'steel',sides=4)
 for i in range(22):box(g,(x-1.76,y-.97+i*.092,z+.7),(.03,.045,1.05),'black')

def peace_center():
 P.reset();g=Geometry()
 # Street plaza stays at origin grade; preserve v1 placement and approximate scale.
 flat_floor(g,'plaza-colonly',[(-37,-35,0),(37,-35,0),(37,35,0),(-37,35,0)])
 # Large-format plaza joints and lightly beveled paver edges at pedestrian scale.
 for ix in range(46):
  for iy in range(9):
   x=-35.2+ix*1.56;y=20.3+iy*1.56
   bevel(g,(x,y,.018),(1.53,1.53,.036),'skin',.008)
 brick_box(g,(0,-12,13),(42,27,26));box(g,(0,-12,26.08),(42.3,27.3,.16),'rubber')
 collision_box('stage_house-colonly',(0,-12,13),(42,27,26))
 # Curved upper concert hall: brick skin, recessed square limestone inserts, bands.
 ring=[]
 for i in range(97):
  a=-math.pi+i*math.tau/96;ring.append(Vector((24*math.sin(a),-1+17*math.cos(a),0)))
 for i,(a,b) in enumerate(zip(ring,ring[1:])):
  brick_face(g,a,b,9.6,23)
  for z in [10.1,13.2,17.0,22.65,23.05]:g.rod(a+Vector((0,0,z)),b+Vector((0,0,z)),.055 if z<23 else .10,'paint' if z<23 else 'skin',sides=6)
  if i%4==1:
   mid=(a+b)*.5;n=Vector((mid.x/24**2,(mid.y+1)/17**2,0)).normalized();t=Vector((n.y,-n.x,0));center=mid+n*.03+Vector((0,0,20.45))
   # Recessed limestone tile with a thin bronze perimeter.
   quad(g,[center+t*x+Vector((0,0,z)) for x,z in [(-.72,-.85),(.72,-.85),(.72,.85),(-.72,.85)]],'skin')
   for x in [-.75,.75]:g.rod(center+t*x+Vector((0,0,-.89)),center+t*x+Vector((0,0,.89)),.022,'steel',sides=6)
   for z in [-.89,.89]:g.rod(center-t*.75+Vector((0,0,z)),center+t*.75+Vector((0,0,z)),.022,'steel',sides=6)
 ids=[g.vert((p.x,p.y,23.1)) for p in ring[:-1]];g.face(ids,[g.uv_at('rubber',.5+.48*p.x/24,.5+.48*(p.y+1)/17) for p in ring[:-1]])
 # The flyable upper hall has its own closed collision shell.
 verts=[(p.x,p.y,z) for z in [9.6,23.1] for p in ring[:-1]];nn=len(ring)-1
 faces=[tuple(reversed(range(nn))),tuple(range(nn,2*nn))]+[(i,(i+1)%nn,(i+1)%nn+nn,i+nn) for i in range(nn)]
 P.mesh('hall-colonly',verts,faces)
 # Opaque glass exterior encloses the lobby; no unfinished interior is exposed.
 box(g,(0,2,4.8),(51,32,9.6),'glass');collision_box('lobby-colonly',(0,2,4.8),(51,32,9.6))
 glass_grid(g,-25.5,25.5,18.012,.2,9.6,22,4)
 box(g,(0,2,9.68),(51.8,32.8,.16),'steel')
 # Paired full-height limestone portals make the offset entry easy to recognize.
 for x in [-12.5,-6.5,25.8]:bevel(g,(x,18.2,5.1),(.46,.65,10.2),'skin',.025)
 bevel(g,(-9.5,18.2,10.2),(6.5,.72,.38),'skin',.035)
 glass_grid(g,-12.2,-6.8,18.24,.10,9.9,3,4)
 for x in [-11.35,-9.55,-7.75]:
  bevel(g,(x,18.42,1.65),(1.70,.08,3.1),'steel',.015)
  quad(g,[(x-.78,18.47,.18),(x+.78,18.47,.18),(x+.78,18.47,3.12),(x-.78,18.47,3.12)],'glass')
  g.rod((x+.5,18.58,1.05),(x+.5,18.58,1.82),.025,'chrome',sides=12)
  for zz in [1.05,1.82]:g.rod((x+.5,18.47,zz),(x+.5,18.58,zz),.022,'chrome',sides=8)
 # Slender glazed entrance canopy with real cross-members, rods and warm downlights.
 quad(g,[(-16,18.7,3.52),(-3,18.7,3.52),(-3,22.4,3.65),(-16,22.4,3.65)],'cloth')
 for x in [-16+i*1.3 for i in range(11)]:
  g.rod((x,18.7,3.45),(x,22.4,3.58),.042,'steel',sides=8)
  g.rod((x,18.8,4.8),(x,21.8,3.64),.014,'chrome',sides=6)
 for x in [-14.5,-11,-7.5,-4]:
  g.ellipsoid((x,20.4,3.45),(.11,.11,.022),'gold',segments=12,rings=6);marker('entry_light_'+str(x),(x,20.4,3.4))
 # Side elevations have the same glass floor bands and external vertical fins.
 for sign in [-1,1]:
  for iy in range(16):
   y=-13+iy*2
   bevel(g,(sign*25.57,y,4.8),(.12,.065,9.4),'steel',.012)
  for zz in [3.3,6.4,9.5]:bevel(g,(sign*25.6,2,zz),(.12,32,.065),'steel',.012)
  for yy in [-22,-17,-12,-7]:
   box(g,(sign*21.015,yy,3),(.04,2.7,4.8),'black')
 # Visible service roof vents and rainwater downpipes.
 for x,y in [(-12,-19),(10,-19),(-12,-8),(10,-8)]:hvac(g,x,y,26.16)
 for x in [-20.9,20.9]:
  for y in [-25.6,1.55]:g.rod((x,y,.15),(x,y,25.9),.07,'steel',sides=12)
 # Front monument matches the long stone seat wall and raised silver letters.
 # b38: the front monument (planter + steel panel + 'THE PEACE CENTER') is built at runtime by game/world/landmark_signs.gd, sitting on the terrain
 # (the plaza slope buries 1-2 m of it here, which cut the lettering off)
 for x in [-29,29]:stone_planter(g,x,23.5,4.5,11)
 for x,y in [(-19,24),(19,24),(-19,31),(19,31)]:bench(g,x,y,5)
 for x in [-33,33]:
  for y in [17,32]:
   g.rod((x,y,0),(x,y,5),.085,'steel',sides=16);bevel(g,(x,y,5.07),(.6,.6,.12),'steel',.035);quad(g,[(x-.22,y-.22,5),(x+.22,y-.22,5),(x+.22,y+.22,5),(x-.22,y+.22,5)],'gold');marker('plaza_light_'+str(x)+'_'+str(y),(x,y,4.95))
 marker('entrance',(-9.5,19,0));marker('plaza',(0,25,0));marker('light',(-9.5,20.4,3.4))
 mat=P.material('peace_center',P.OUT/'landmarks');o=g.object('peace_center',mat);o.data.set_sharp_from_angle(angle=math.radians(38))
 P.export('landmarks','peace_center',{'footprint_m':[74,70],'front_godot':'-Z','entrance_godot_m':[-9.5,0,-19],'collision':'Flat plaza and separate lobby/stage-house/upper-hall exterior solids; plaza furniture visual. No accessible interior.','reference':['https://www.peacecenter.org/about','https://garvindesigngroup.com/projects/civic/peace-center/'],'modeled_limit':'Approximate concert hall/lobby and street plaza within v1 footprint. River terrace/TD Stage are outside this module. Original procedural textures; photo references not shipped.','emission':'Low-level lobby panes, entry canopy downlights, plaza fixtures; entry_light/plaza_light empties.'})
def curved_label(g,text,z,size,r=16.06,serif=False):
 bpy.ops.object.text_add(rotation=(math.pi/2,0,math.pi));o=bpy.context.object;o.data.body=text;o.data.align_x='CENTER';o.data.size=size;o.data.extrude=.009;o.data.bevel_depth=.002;o.data.bevel_resolution=1;o.data.resolution_u=4
 if serif:o.data.font=bpy.data.fonts.load('/usr/share/fonts/liberation-serif-fonts/LiberationSerif-Regular.ttf')
 bpy.ops.object.convert(target='MESH');start=len(g.v)
 for v in o.data.vertices:
  q=o.matrix_world@v.co;a=q.x/r;g.vert((r*math.sin(a),r*math.cos(a)+q.y,z+q.z))
 for f in o.data.polygons:g.face([start+i for i in f.vertices],[g.uv_at('white',.5,.5)]*len(f.vertices))
 bpy.data.objects.remove(o,do_unlink=True)

def cylinder_collision(name,r,z0,z1,steps=64):
 vertices=[(r*math.sin(i*math.tau/steps),r*math.cos(i*math.tau/steps),z) for z in [z0,z1] for i in range(steps)]
 faces=[tuple(range(steps)),tuple(reversed(range(steps,steps*2)))]+[(i,i+steps,(i+1)%steps+steps,(i+1)%steps) for i in range(steps)]
 P.mesh(name,vertices,faces)

def hughes_main_library():
 P.reset();g=Geometry();R.seed(723)
 flat_floor(g,'plaza-colonly',[(-30,-25,0),(30,-25,0),(30,25,0),(-30,25,0)])
 brick_box(g,(0,-9,5.4),(54,29,10.8));box(g,(0,-9,10.94),(54.6,29.6,.28),'rubber');collision_box('main_wing-colonly',(0,-9,5.4),(54,29,10.8))
 # Recessed tall glazing below the curved brick fascia; cylindrical clerestory above.
 steps=72
 def rp(r,a,z):return Vector((r*math.sin(a),r*math.cos(a),z))
 for j in range(steps):
  a0=-math.pi/2+j*math.pi/steps;a1=a0+math.pi/steps
  if abs((a0+a1)/2)<1.10:
   for k in range(4):quad(g,[rp(15.05,a0,k*2.15+.02),rp(15.05,a1,k*2.15+.02),rp(15.05,a1,(k+1)*2.15-.02),rp(15.05,a0,(k+1)*2.15-.02)],'glass')
  else:brick_face(g,rp(16,a0,0),rp(16,a1,0),0,8.6)
  brick_face(g,rp(16,a0,0),rp(16,a1,0),8.6,11.6)
  quad(g,[rp(15.3,a0,11.6),rp(15.3,a1,11.6),rp(15.3,a1,13.45),rp(15.3,a0,13.45)],'glass')
  for r,z,region in [(16.12,8.55,'skin'),(16.12,11.6,'skin'),(15.5,13.5,'steel')]:g.rod(rp(r,a0,z),rp(r,a1,z),.07,region,sides=8)
  # Canopy soffit bridges the glass recess and shelters the entrance columns.
  quad(g,[rp(15.05,a0,8.52),rp(16.12,a0,8.52),rp(16.12,a1,8.52),rp(15.05,a1,8.52)],'skin')
  if j%3==0:
   g.rod(rp(15.07,a0,.05),rp(15.07,a0,8.55),.033,'steel',sides=6)
   g.rod(rp(15.32,a0,11.6),rp(15.32,a0,13.48),.045,'white',sides=6)
  for z in [2.15,4.3,6.45]:g.rod(rp(15.08,a0,z),rp(15.08,a1,z),.025,'steel',sides=6)
 roof=[rp(15.5,-math.pi/2+j*math.pi/steps,13.55) for j in range(steps+1)];ids=[g.vert(p) for p in roof];g.face(ids,[g.uv_at('rubber',.5+p.x/32,p.y/16) for p in roof])
 # Ground-to-fascia columns, matching the official entrance photo rather than a short porch.
 for j in range(8):
  a=-1.05+j*2.10/7;p=rp(15.62,a,0)
  g.rod(p,p+Vector((0,0,8.58)),.35,'paint',sides=48,radius2=.32)
  for z in [.10,8.48]:g.rod(p+Vector((0,0,z-.10)),p+Vector((0,0,z+.10)),.38,'skin',sides=48)
  light=rp(15.6,a,8.48);g.ellipsoid(light,(.11,.11,.03),'gold',segments=12,rings=6);marker('porch_light_'+str(j),light-Vector((0,0,.05)))
 # Small physical brick courses on the two lower wing fronts survive a close walk-by.
 for sign in [-1,1]:
  for row in range(30):
   for i in range(40):
    x=sign*(16.5+(i+.5)*.25);z=.13+row*.085;y=5.51;w=.237;h=.072;b=.006
    corners=[(-w/2,-h/2),(w/2,-h/2),(w/2,h/2),(-w/2,h/2)]
    outer=[g.vert((x+u,y,z+v)) for u,v in corners];inner=[g.vert((x+math.copysign(abs(u)-b,u),y+.012,z+math.copysign(abs(v)-b,v))) for u,v in corners]
    uv=[g.uv_at('paint',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]];g.face(inner,uv)
    for k in range(4):q=(k+1)%4;g.face([outer[k],outer[q],inner[q],inner[k]],[uv[k],uv[q],uv[q],uv[k]])
  # Upper reading-room ribbon and repeated window bays along the sides.
  for ix in range(5):
   x=sign*(17.3+ix*2.0);bevel(g,(x,5.55,6.8),(1.8,.10,4.7),'steel',.018);quad(g,[(x-.82,5.61,4.54),(x+.82,5.61,4.54),(x+.82,5.61,9.06),(x-.82,5.61,9.06)],'glass')
  for iy in range(8):
   y=-21+iy*3.5;bevel(g,(sign*27.02,y,6.7),(.12,2.6,4.7),'steel',.016)
   quad(g,[(sign*27.09,y-1.2,4.45),(sign*27.09,y+1.2,4.45),(sign*27.09,y+1.2,8.95),(sign*27.09,y-1.2,8.95)],'glass')
   g.rod((sign*27.11,y,4.45),(sign*27.11,y,8.95),.033,'white',sides=6)
 # A dedicated double-door bay sits directly beneath the serif Library lettering.
 for x in [-2.1,-.7,.7,2.1]:
  y=math.sqrt(15.05**2-x*x)+.06;bevel(g,(x,y,1.55),(1.32,.08,3.0),'steel',.012)
  quad(g,[(x-.6,y+.05,.13),(x+.6,y+.05,.13),(x+.6,y+.05,2.97),(x-.6,y+.05,2.97)],'glass')
  g.rod((x+.43,y+.16,1.1),(x+.43,y+.16,1.8),.025,'chrome',sides=12)
 curved_label(g,'Library',9.05,1.95,16.08,True);curved_label(g,'HUGHES MAIN',11.05,.36,16.08);curved_label(g,'GREENVILLE COUNTY LIBRARY SYSTEM',8.72,.25,16.08)
 cylinder_collision('rotunda_glass-colonly',15.05,0,8.6);cylinder_collision('rotunda_upper-colonly',16,8.6,13.55)
 # Grass lawns flank the flat, accessible stone entry path.
 for x0,x1 in [(-30,-5),(5,30)]:quad(g,[(x0,6,.012),(x1,6,.012),(x1,25,.012),(x0,25,.012)],'hair')
 for ix in range(8):
  for iy in range(8):bevel(g,(-4.2+ix*1.2,16.3+iy*1.15,.025),(1.17,1.12,.05),'skin',.009)
 for x in [-22,22]:
  stone_planter(g,x,20,5,2.4);bench(g,x,17,4.5)
  for j in range(4):
   y=10+j*2;g.rod((x,y,0),(x,y,.9),.055,'steel',sides=12);g.ellipsoid((x,y,.94),(.11,.11,.06),'gold',segments=12,rings=6);marker('path_light_'+str(x)+'_'+str(j),(x,y,1))
 for x,y in [(-17,-15),(17,-15),(0,-14)]:hvac(g,x,y,11.08)
 bevel(g,(-22,23.2,.6),(8,.8,1.2),'skin',.04);append_text(g,'HUGHES MAIN',(-22,23.65,.69),.49,'black');append_text(g,'LIBRARY',(-22,23.65,.23),.41,'black')
 # Book return slot and sheltered box at the approach are modeled as visible wayfinding.
 bevel(g,(7.2,18.8,.95),(1.4,1.0,1.9),'steel',.08);box(g,(7.2,19.32,1.35),(1.06,.025,.18),'black');append_text(g,'RETURNS',(7.2,19.35,1.57),.16,'white')
 marker('entrance',(0,16.4,0));marker('book_return',(7.2,19.6,0));marker('plaza',(0,22,0));marker('light',(0,15.6,8.43))
 mat=P.material('hughes_main_library',P.OUT/'landmarks');o=g.object('hughes_main_library',mat);o.data.set_sharp_from_angle(angle=math.radians(38))
 P.export('landmarks','hughes_main_library',{'footprint_m':[60,50],'front_godot':'-Z','entrance_godot_m':[0,0,-16.4],'collision':'Flat plaza, solid main wing, lower rotunda glass and upper rotunda shell; porch gap outside glass remains accessible.','reference':'https://www.greenvillelibrary.org/locations/main','modeled_limit':'Approximate exterior scaled to v1 footprint; official entrance photo informs tall columns, brick fascia and recessed clerestory. No accessible interior.','emission':'Porch downlights and path lamps with matching empties; restrained window glow.'})

if __name__=='__main__':
 for name in sys.argv[sys.argv.index('--')+1:]:globals()[name]()
