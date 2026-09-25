"""Four reference-informed Heritage Green museum exteriors; original geometry."""
from pathlib import Path
import sys,math,random,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_cafe import box,append_text
from build_civic_v2 import quad,bevel,brick_box,brick_face,flat_floor,collision_box,marker,bench,stone_planter,glass_grid,hvac
R=random.Random(619)
def masonry_detail(g,x0,x1,y,z0,z1):
 # A low brick band uses modeled recessed mortar and beveled brick faces.
 for row in range(int((z1-z0)/.085)):
  for i in range(int((x1-x0)/.25)):
   x=x0+(i+.5)*.25+(row%2)*.10;z=z0+(row+.5)*.085;w=.234;h=.071;b=.005
   corners=[(-w/2,-h/2),(w/2,-h/2),(w/2,h/2),(-w/2,h/2)]
   outer=[g.vert((x+u,y,z+v)) for u,v in corners];inner=[g.vert((x+math.copysign(abs(u)-b,u),y+.012,z+math.copysign(abs(v)-b,v))) for u,v in corners]
   uv=[g.uv_at('paint',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]];g.face(inner,uv)
   for j in range(4):k=(j+1)%4;g.face([outer[j],outer[k],inner[k],inner[j]],[uv[j],uv[k],uv[k],uv[j]])
def railing(g,a,b,h=1.05):
 a,b=Vector(a),Vector(b)
 for z in [.15,h]:g.rod(a+Vector((0,0,z)),b+Vector((0,0,z)),.025,'steel',sides=8)
 count=math.ceil((b-a).length/.16)
 for i in range(count+1):
  p=a.lerp(b,i/count);g.rod(p,p+Vector((0,0,h)),.014,'steel',sides=6)
def floor_piece(g,c,ps,region='skin'):
 ps=[Vector(p) for p in ps]
 if (ps[1]-ps[0]).cross(ps[2]-ps[0]).z<0:ps.reverse()
 quad(g,ps,region);ids=[c.vert(p) for p in ps];c.face(ids,[c.uv_at(region,.5,.5)]*4)
def path_lamp(g,x,y,z=0):
 g.rod((x,y,z),(x,y,z+.9),.045,'steel',sides=12);g.ellipsoid((x,y,z+.94),(.11,.11,.06),'gold',segments=12,rings=6);marker('path_light_'+str(x)+'_'+str(y),(x,y,z+.98))
def door(g,x,y,z,w=1.7,h=3):
 bevel(g,(x,y,z+h/2),(w,.12,h),'steel',.018);quad(g,[(x-w/2+.07,y+.075,z+.08),(x+w/2-.07,y+.075,z+.08),(x+w/2-.07,y+.075,z+h-.08),(x-w/2+.07,y+.075,z+h-.08)],'glass')
 for sx in [-1,1]:g.rod((x+sx*w*.34,y+.16,z+1),(x+sx*w*.34,y+.16,z+1.65),.023,'chrome',sides=12)
def finish(g,name,meta):
 mat=P.material(name,P.OUT/'landmarks');o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));P.export('landmarks',name,meta)
def childrens_museum_upstate():
 P.reset();g=Geometry();walk=Geometry();name='childrens_museum_upstate'
 flat_floor(g,'plaza-colonly',[(-27,-21,0),(27,-21,0),(27,23,0),(-27,23,0)])
 brick_box(g,(0,-2,5.5),(44,30,11));collision_box('building-colonly',(0,-2,5.5),(44,30,11));box(g,(0,-2,11.08),(44.4,30.4,.16),'rubber')
 # Actual elevation has a narrow continuous ribbon below a broad buff-brick parapet.
 glass_grid(g,-22,22,13.04,6.45,7.38,26,1)
 for z in [6.40,7.43]:bevel(g,(0,13.10,z),(44.3,.15,.10),'black',.012)
 bevel(g,(0,13.20,4.45),(44.3,.4,.3),'red',.045)
 masonry_detail(g,-21.7,21.7,13.015,4.7,6.30)
 for x in [-18,-12,-6,6,12,18]:
  g.rod((x,14,1.5),(x,14,4.3),.32,'skin',sides=32);g.rod((x,14,1.5),(x,14,1.66),.38,'skin',sides=32)
 for x in [-6,-3,0,3,6]:door(g,x,13.16,1.52,2.8,2.75)
 for x,word,region in [(-4.5,'EXIT','red'),(0,'MEMBERS','hair'),(4.5,'GUESTS','cloth')]:
  box(g,(x,13.27,4.0),(4.1,.08,.45),region);append_text(g,word,(x,13.33,3.88),.30,'white')
 append_text(g,"The Children's Museum",(10.2,13.13,9.25),.68,'black');append_text(g,'OF THE UPSTATE',(14,13.13,8.63),.35,'black')
 # Broad stair and a side ramp share the raised entrance terrace.
 floor_piece(g,walk,[(-22,13,1.5),(22,13,1.5),(22,16,1.5),(-22,16,1.5)])
 for i in range(10):
  y=16+i*.55;z=1.5-i*.15
  box(g,(0,y+.275,z/2),(12,.55,z),'skin');floor_piece(Geometry(),walk,[(-6,y,z),(6,y,z),(6,y+.55,z),(-6,y+.55,z)])
 floor_piece(g,walk,[(22,13,1.5),(24.4,13,1.5),(24.4,16,1.5),(22,16,1.5)])
 floor_piece(g,walk,[(22,16,1.5),(24.4,16,1.5),(24.4,22,0),(22,22,0)])
 for a,b in [((-22,16,1.5),(-6,16,1.5)),((6,16,1.5),(22,16,1.5)),((-6,16,1.5),(-6,21.5,0)),((6,16,1.5),(6,21.5,0)),((22,16,1.5),(22,22,0)),((24.4,13,1.5),(24.4,16,1.5)),((24.4,16,1.5),(24.4,22,0))]:railing(g,a,b)
 P.mesh('entry-colonly',walk.v,walk.f)
 # Original geometric play sculpture, distinct from the museum's collected work.
 bevel(g,(-17,18,.35),(4,3,.7),'skin',.05);bevel(g,(-17.5,18,1.9),(1.4,1.2,2.4),'wood',.10)
 g.ellipsoid((-16.4,18,3.7),(.95,.85,.95),'pants',segments=36,rings=20)
 g.rod((-18.3,18,3.2),(-18.3,18,4.8),1.0,'cloth',sides=3,radius2=.05)
 g.rod((-16.9,18,4.5),(-16.4,18,5.8),.8,'red',sides=32,radius2=.02)
 collision_box('sculpture-colonly',(-17,18,2.95),(4,3,5.9))
 for x in [-24,17]:stone_planter(g,x,19,4,3)
 for x in [-12,12]:bench(g,x,22,4)
 for x in [-9,9]:
  g.rod((x,21,0),(x,21,5),.09,'steel',sides=16)
  for sx in [-1,1]:
   g.rod((x,21,4.7),(x+sx*.75,21,5.3),.045,'steel',sides=8);g.ellipsoid((x+sx*.86,21,5.25),(.43,.22,.075),'gold',segments=16,rings=8)
  marker('entry_light_'+str(x),(x,21,5.15))
 for x,y in [(-12,-10),(12,-10)]:hvac(g,x,y,11.16)
 marker('entrance',(0,14.3,1.5));marker('ramp_entry',(23.2,22,0));marker('light',(0,14,4.2))
 finish(g,name,{'footprint_m':[54,44],'entrance_godot_m':[0,1.5,-14.3],'collision':'Plaza, solid building, entrance treads/terrace/ramp, sculpture solid; decorative rails/landscape visual.','reference':'https://tcmupstate.org/greenville/plan-your-visit/','modeled_limit':'Approximate exterior informed by contractor entrance photograph; original geometric sculpture, no exhibition copies or interior.','emission':'Window strips and twin-head entrance lamps; light/entry_light_* markers.'})
def arched_window(g,x,y,z,w,h):
 r=w/2;spring=z+h-r;ps=[(x-r,y,z),(x+r,y,z),(x+r,y,spring)]+[(x+r*math.cos(i*math.pi/24),y,spring+r*math.sin(i*math.pi/24)) for i in range(1,25)]
 ids=[g.vert(p) for p in ps];g.face(ids,[g.uv_at('glass',(p[0]-x+r)/w,(p[2]-z)/h) for p in ps])
 for sign in [-1,1]:bevel(g,(x+sign*(r+.08),y+.035,(z+spring)/2),(.16,.18,spring-z),'skin',.015)
 for i in range(32):
  a=i*math.pi/32;b=(i+1)*math.pi/32
  quad(g,[(x+rr*math.cos(aa),y+.06,spring+rr*math.sin(aa)) for rr,aa in [(r,a),(r+.22,a),(r+.22,b),(r,b)]],'skin')
  g.rod((x+(r+.02)*math.cos(a),y+.068,spring+(r+.02)*math.sin(a)),(x+(r+.2)*math.cos(a),y+.068,spring+(r+.2)*math.sin(a)),.01,'dark_paint',sides=4)
 for zz in [z+h*.33,spring]:g.rod((x-r,y+.10,zz),(x+r,y+.10,zz),.035,'steel',sides=6)
 g.rod((x,y+.10,z),(x,y+.10,z+h),.035,'steel',sides=6);bevel(g,(x,y+.08,z-.09),(w+.4,.38,.18),'skin',.025)
def clock(g,center,angle=0):
 c=Geometry();r=1.25
 c.rod((0,-.06,0),(0,.06,0),1.44,'skin',sides=96);c.rod((0,.065,0),(0,.09,0),r,'white',sides=96)
 for i in range(60):
  a=i*math.tau/60;rr=.97 if i%5==0 else 1.12
  c.rod((rr*math.sin(a),.11,rr*math.cos(a)),(1.19*math.sin(a),.11,1.19*math.cos(a)),.014,'black',sides=4)
 for i,t in enumerate(['XII','I','II','III','IV','V','VI','VII','VIII','IX','X','XI']):
  a=i*math.tau/12;append_text(c,t,(-.89*math.sin(a),.13,.89*math.cos(a)-.09),.19,'black')
 c.rod((0,.17,0),(-.73,.17,.72),.031,'black',sides=6);c.rod((0,.18,0),(.49,.18,.21),.045,'black',sides=6);c.ellipsoid((0,.2,0),(.08,.035,.08),'steel',segments=16,rings=8)
 start=len(g.v);ca,sa=math.cos(angle),math.sin(angle)
 for x,y,z in c.v:g.vert(Vector(center)+Vector((x*ca-y*sa,x*sa+y*ca,z)))
 g.f += [tuple(start+i for i in f) for f in c.f];g.uv+=c.uv

def upcountry_history_museum():
 P.reset();g=Geometry();name='upcountry_history_museum'
 flat_floor(g,'plaza-colonly',[(-25,-21,0),(25,-21,0),(25,23,0),(-25,23,0)])
 brick_box(g,(0,-2,5.5),(40,30,11));collision_box('building-colonly',(0,-2,5.5),(40,30,11));box(g,(0,-2,11.08),(40.4,30.4,.16),'rubber')
 brick_box(g,(8,10,9.6),(8,9,19.2));collision_box('tower-colonly',(8,10,9.6),(8,9,19.2))
 for z,w,d,h in [(14.3,8.6,9.6,.24),(19.1,8.8,9.8,.3),(19.45,9.2,10.2,.25)]:bevel(g,(8,10,z),(w,d,h),'skin',.04)
 for edge in range(4):
  for i in range(11):
   q=-3.9+i*.78;c=(8+q,10+(4.7 if edge==0 else -4.7),18.95) if edge%2==0 else (8+(4.3 if edge==1 else -4.3),10+q,18.95)
   bevel(g,c,(.28,.5,.5) if edge%2==0 else (.5,.28,.5),'skin',.025)
 clock(g,(8,14.59,16.9));clock(g,(12.09,10,16.9),-math.pi/2)
 arched_window(g,8,14.55,4.4,3.5,4.8)
 for x in [6.8,9.2]:
  bevel(g,(x,14.57,12),(1.2,.12,3.3),'skin',.02)
  for j in range(26):box(g,(x,14.65,10.47+j*.12),(1.08,.045,.047),'steel')
 door(g,8,14.58,.05,3.4,3.3)
 # Left hall's round window and paired recessed panels distinguish its mass.
 g.rod((-14,13.025,7.9),(-14,13.075,7.9),1.8,'skin',sides=64);g.rod((-14,13.08,7.9),(-14,13.11,7.9),1.60,'glass',sides=64)
 for dx in [-.53,.53]:g.rod((-14+dx,13.15,6.43),(-14+dx,13.15,9.37),.036,'steel',sides=8)
 g.rod((-15.57,13.15,7.9),(-12.43,13.15,7.9),.035,'steel',sides=8)
 arched_window(g,17,13.05,4.6,3.1,4.9);masonry_detail(g,-19.8,-7.2,13.02,.1,3.1)
 # Paneled metal entry link and shallow curved canopy, as seen in the exterior reference.
 box(g,(-2,14.0,3.9),(11,2.2,7.8),'steel');collision_box('entry_link-colonly',(-2,14.0,3.9),(11,2.2,7.8))
 for x in [-6.3,-4.1,-1.9,.3,2.5]:
  for z in [1.3,3.9,6.5]:bevel(g,(x,15.115,z),(2.15,.045,2.55),'steel',.012)
 for x in [-4.5,-2,.5]:door(g,x,15.17,.04,2.3,3.0)
 for i in range(32):
  x0=-7.6+i*11.2/32;x1=x0+11.2/32
  z0=3.4+.55*(1-((x0+2)/5.6)**2);z1=3.4+.55*(1-((x1+2)/5.6)**2)
  quad(g,[(x0,15.2,z0),(x1,15.2,z1),(x1,17.1,z1),(x0,17.1,z0)],'steel')
 bevel(g,(-2,15.21,5.4),(9.6,.15,1.15),'white',.025);append_text(g,'UPCOUNTRY HISTORY',(-2,15.31,5.57),.40,'black');append_text(g,'MUSEUM',(-2,15.31,5.08),.38,'black')
 for x in [-7,3]:
  g.ellipsoid((x,16,3.6),(.12,.12,.03),'gold',segments=12,rings=6);marker('entry_light_'+str(x),(x,16,3.55))
 for x in [-19,19]:stone_planter(g,x,19,4,3);bench(g,x,22,4)
 for x in [-9,5]:
  for y in [18,22]:path_lamp(g,x,y)
 for ix in range(16):
  for iy in range(7):bevel(g,(-8+ix*.85,16.6+iy*.85,.02),(.83,.83,.04),'skin',.007)
 for x,y in [(-12,-10),(10,-10)]:hvac(g,x,y,11.16)
 marker('entrance',(-2,16,0));marker('light',(-2,16,3.55))
 finish(g,name,{'footprint_m':[50,44],'entrance_godot_m':[-2,0,-16],'collision':'Flat plaza and separate museum/tower/entry-link solids.','reference':'https://www.upcountryhistory.org/','modeled_limit':'Approximate exterior informed by Heritage Green archival photo. Clock hands static decorative, not simulation time. No interior.','emission':'Subtle windows, canopy lights and path lamps with empties.'})
def merge(g,c,center=(0,0,0),angle=0):
 start=len(g.v);ca,sa=math.cos(angle),math.sin(angle)
 for x,y,z in c.v:g.vert(Vector(center)+Vector((x*ca-y*sa,x*sa+y*ca,z)))
 g.f += [tuple(start+i for i in f) for f in c.f];g.uv+=c.uv

def sash_window(g,c,w=1.4,h=1.9,angle=0):
 part=Geometry();bevel(part,(0,0,0),(w+.16,.15,h+.18),'black',.018)
 quad(part,[(-w/2,.09,-h/2),(w/2,.09,-h/2),(w/2,.09,h/2),(-w/2,.09,h/2)],'glass')
 for i in range(1,4):
  x=-w/2+i*w/4;box(part,(x,.115,0),(.028,.032,h),'black')
 for j in range(1,5):
  z=-h/2+j*h/5;box(part,(0,.115,z),(w,.032,.028),'black')
 bevel(part,(0,.05,-h/2-.13),(w+.35,.42,.18),'skin',.025)
 for x in [-w/2-.07,w/2+.07]:
  for z in [-h/2+.3,h/2-.3]:part.ellipsoid((x,.115,z),(.018,.008,.018),'steel',segments=8,rings=4)
 merge(g,part,c,angle)
def scroll_bracket(g,center,angle=0):
 part=Geometry();ps=[]
 for i in range(17):
  t=i/16;ps.append((0,.10+.73*t-.16*math.sin(math.pi*t),-.90+.92*t+.13*math.sin(math.pi*t)))
 part.tube(ps,[.078]*len(ps),'white',sides=8)
 bevel(part,(0,.03,-.35),(.15,.18,1.2),'white',.02);bevel(part,(0,.48,.06),(.18,1.15,.16),'white',.025)
 for sx in [-1,1]:part.rod((sx*.075,.05,-.7),(sx*.075,.72,-.1),.022,'skin',sides=6)
 merge(g,part,center,angle)

def sigal_music_museum():
 P.reset();g=Geometry();walk=Geometry();name='sigal_music_museum'
 flat_floor(g,'plaza-colonly',[(-16.5,-12.5,0),(16.5,-12.5,0),(16.5,12.5,0),(-16.5,12.5,0)])
 brick_box(g,(0,-2,3.8),(25,16,7.6));collision_box('building-colonly',(0,-2,3.8),(25,16,7.6))
 bevel(g,(0,-2,.2),(25.2,16.2,.4),'skin',.045)
 masonry_detail(g,-12.3,12.3,6.015,.45,1.65)
 for side in [-1,1]:
  detail=Geometry();masonry_detail(detail,-7.8,7.8,0,.45,1.65);merge(g,detail,(side*12.515,-2,0),-side*math.pi/2)
 # Deep cream-colored eaves and low hipped roof with standing-seam divisions.
 box(g,(0,-2,7.62),(27.1,18.1,.24),'white');bevel(g,(0,-2,7.86),(27.35,18.35,.20),'steel',.04)
 v=[(-13.65,-11.15,7.95),(13.65,-11.15,7.95),(13.65,7.15,7.95),(-13.65,7.15,7.95),(-5,-2,9.25),(5,-2,9.25)]
 faces=[(0,1,5,4),(1,2,5),(2,3,4,5),(3,0,4),(3,2,1,0)]
 for f in faces:
  ids=[g.vert(v[i]) for i in f];g.face(ids,[g.uv_at('rubber',.5+v[i][0]/28,.5+(v[i][1]+2)/19) for i in f])
 P.mesh('roof-colonly',v,faces)
 for sign in [-1,1]:
  for i in range(45):
   x=-13.4+i*26.8/44;endx=max(-5,min(5,x));g.rod((x,-2+sign*9.1,7.97),(endx,-2,9.27),.013,'steel',sides=4)
 for x in [-11,-7,-3,1,5,9,12]:
  scroll_bracket(g,(x,6.0,7.45));scroll_bracket(g,(x,-10.0,7.45),math.pi)
 for side in [-1,1]:
  for y in [-9,-6,-3,0,3,5]:scroll_bracket(g,(side*12.5,y,7.45),-side*math.pi/2)
 # Dark multi-light sashes and pale sills preserve the historic exterior rhythm.
 for x in [-10,-6,-2,2,6,10]:
  for z in [2.2,5.55]:sash_window(g,(x,6.06,z))
 for side in [-1,1]:
  for y in [-8,-4,0,4]:
   for z in [2.2,5.55]:sash_window(g,(side*12.56,y,z),angle=-side*math.pi/2)
 for z in [3.78,7.3]:bevel(g,(0,-2,z),(25.1,16.1,.11),'white',.02)
 # Entrance at grade with a short terrace; ramp provides a smooth approach.
 door(g,0,6.17,.45,1.65,2.85)
 floor_piece(g,walk,[(-2.2,6.2,.45),(2.2,6.2,.45),(2.2,8,.45),(-2.2,8,.45)])
 for i in range(3):
  y=8+i*.4;z=.45-i*.15;box(g,(0,y+.2,z/2),(4.4,.4,z),'skin');floor_piece(Geometry(),walk,[(-2.2,y,z),(2.2,y,z),(2.2,y+.4,z),(-2.2,y+.4,z)])
 floor_piece(g,walk,[(2.2,6.4,.45),(7,6.4,0),(7,7.8,0),(2.2,7.8,.45)])
 P.mesh('entry-colonly',walk.v,walk.f)
 for x in [-2.3,2.3]:railing(g,(x,8,.45),(x,9.2,0),.9)
 for x in [-8,8]:
  stone_planter(g,x,8.8,5.3,2.2)
  for z in [1.0,6.9]:
   bevel(g,(x,6.15,z),(.16,.18,.23),'steel',.025);g.ellipsoid((x,6.27,z),(.05,.015,.07),'gold',segments=12,rings=6);marker('facade_light_'+str(x)+'_'+str(z),(x,6.45,z))
 bevel(g,(10.6,11,1.6),(4.5,.55,3.2),'white',.08);box(g,(10.6,11.30,1.7),(4.4,.025,1.9),'cloth')
 append_text(g,'SIGAL',(10.6,11.34,2.0),.66,'white');append_text(g,'MUSIC MUSEUM',(10.6,11.34,1.38),.30,'white')
 bevel(g,(0,6.14,3.9),(9,.16,.7),'skin',.025);append_text(g,'MUSIC MUSEUM',(0,6.24,3.71),.42,'black')
 for x in [-14.3,14.3]:
  for y in [-7,2,10]:path_lamp(g,x,y)
 for x in [-11.8,11.8]:g.rod((x,6.14,.05),(x,6.14,7.4),.055,'white',sides=12)
 marker('entrance',(0,7,.45));marker('light',(0,6.4,3.5))
 finish(g,name,{'footprint_m':[33,25],'entrance_godot_m':[0,.45,-7],'collision':'Flat plaza, solid two-story shell, closed hipped roof, entrance steps/terrace/ramp.','reference':'https://sigalmusicmuseum.org/','modeled_limit':'Approximate historic exterior with authored scroll brackets and original procedural textures; no interior or temporary colored event lighting.','emission':'Warm facade fixtures and path lamps, restrained glazing, matching facade_light/path_light empties.'})
def concrete_block(g,c,size):
 x,y,z=c;w,d,h=size;box(g,c,size,'dark_paint');rows=4
 # Board-formed concrete panel seams are geometry; fine grain comes from the normal map.
 for side in [-1,1]:
  nx=math.ceil(w/.60);ny=math.ceil(d/.60)
  for j in range(rows):
   zz=z-h/2+(j+.5)*h/rows
   for i in range(nx):bevel(g,(x-w/2+(i+.5)*w/nx,y+side*(d/2+.02),zz),(w/nx-.013,.075,h/rows-.018),'paint',.008)
   for i in range(ny):bevel(g,(x+side*(w/2+.02),y-d/2+(i+.5)*d/ny,zz),(.075,d/ny-.013,h/rows-.018),'paint',.008)
 box(g,(x,y,z+h/2+.06),(w+.15,d+.15,.12),'rubber')

def greenville_county_museum_of_art():
 P.reset();g=Geometry();walk=Geometry();name='greenville_county_museum_of_art'
 flat_floor(g,'plaza-colonly',[(-27.5,-20.5,0),(27.5,-20.5,0),(27.5,22.5,0),(-27.5,22.5,0)])
 concrete_block(g,(-11,-1,6),(22,30,12));concrete_block(g,(10,2,6.5),(20,24,13))
 collision_box('gallery_left-colonly',(-11,-1,6),(22,30,12));collision_box('gallery_right-colonly',(10,2,6.5),(20,24,13))
 # Tall recessed glazing and a pale rectangular portal, per the museum's 2025 photo.
 glass_grid(g,1.6,6.9,14.12,2.05,11.2,3,3)
 for x in [2.0,6.4]:bevel(g,(x,14.27,5.05),(.35,.52,6.1),'skin',.04)
 bevel(g,(4.2,14.27,8.12),(4.75,.52,.40),'skin',.04);door(g,4.2,14.31,2.0,2.7,4.9)
 append_text(g,'GREENVILLE COUNTY MUSEUM OF ART',(13.1,14.15,4.9),.34,'black')
 floor_piece(g,walk,[(-.5,14.1,2),(8.7,14.1,2),(8.7,16.5,2),(-.5,16.5,2)])
 for i in range(10):
  yy=16.5+i*.55;zz=2-i*.2;box(g,(4.1,yy+.275,zz/2),(9.2,.55,zz),'skin');floor_piece(Geometry(),walk,[(-.5,yy,zz),(8.7,yy,zz),(8.7,yy+.55,zz),(-.5,yy+.55,zz)])
 # Side approach is a continuous sloping floor, not a stack of collision boxes.
 floor_piece(g,walk,[(-19,14.1,0),(-.5,14.1,2),(-.5,16.3,2),(-19,16.3,0)])
 for a,b in [((-.6,16.5,2),(-.6,22,0)),((8.8,16.5,2),(8.8,22,0)),((-19,14.0,0),(-.5,14.0,2)),((-19,16.4,0),(-.5,16.4,2))]:railing(g,a,b)
 for x in [-1,9.2]:
  bevel(g,(x,15.4,2.45),(.65,3.0,.9),'paint',.025);bevel(g,(x,15.4,2.96),(.83,3.18,.12),'skin',.025)
 P.mesh('entry-colonly',walk.v,walk.f)
 # Lawn panels and a brick-paved promenade; contact remains at ground level.
 quad(g,[(-27,17,.015),(-8,17,.015),(-8,22.5,.015),(-27,22.5,.015)],'hair')
 quad(g,[(11,14.5,.015),(27,14.5,.015),(27,22.5,.015),(11,22.5,.015)],'hair')
 for ix in range(45):
  for iy in range(4):bevel(g,(-26.4+ix*1.19,21.6+iy*.21,.026),(1.16,.19,.052),'red',.009)
 # Original open, twisting ribbon sculpture; no collected artwork is replicated.
 bevel(g,(-17,19.2,.25),(3.8,3,.5),'skin',.045)
 for j in range(3):
  points=[]
  for i in range(41):
   t=i/40;a=j*math.tau/3+t*math.pi*1.5;r=.45+.85*math.sin(math.pi*t)
   points.append((-17+r*math.cos(a),19.2+r*.6*math.sin(a),.50+5*t))
  g.tube(points,[(.16,.30)]*len(points),'red',sides=8)
 for x in [-24,-8,12,24]:
  for y in [18,22]:path_lamp(g,x,y)
 for x,y,z in [(-15,-8,12.13),(-6,-8,12.13),(11,-8,13.13)]:hvac(g,x,y,z)
 # Slim wall lamps emphasize the entrance without a permanent exhibit/banner texture.
 for x in [1.1,7.4]:
  bevel(g,(x,14.4,8.6),(.18,.3,.32),'steel',.025);g.ellipsoid((x,14.58,8.55),(.055,.02,.085),'gold',segments=12,rings=6);marker('entry_light_'+str(x),(x,14.8,8.45))
 marker('entrance',(4.2,15.2,2));marker('ramp_entry',(-19,15.2,0));marker('light',(4.2,14.8,8.4))
 finish(g,name,{'footprint_m':[55,43],'entrance_godot_m':[4.2,2,-15.2],'collision':'Flat plaza, two solid galleries, continuous entrance stairs/landing/side ramp.','reference':'https://gcma.org/','modeled_limit':'Approximate exterior based on official 2025 entrance photo; vertical concrete panels, gray portal and small black sign. Original abstract sculpture, no collection replicas/interior.','emission':'Entry fixtures/path lamps and muted glazing, matching empties.'})

if __name__=='__main__':
 for name in sys.argv[sys.argv.index('--')+1:]:globals()[name]()
