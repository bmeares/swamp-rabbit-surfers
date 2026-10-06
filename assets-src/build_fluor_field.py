"""Rideable flat ball field with tall left-field wall, seating bowl and stadium lights."""
from pathlib import Path
import sys,math,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_cafe import box,append_text
import stadium_enclosure
HOME=Vector((0,-43,0))
def radial(r,a,z=0):return HOME+Vector((r*math.sin(a),r*math.cos(a),z))
def boundary(a):return radial(128-34*abs(a/(math.pi/4)),a)
def quad(g,points,region='paint',uv=None):
 ids=[g.vert(p) for p in points];g.face(ids,uv or [g.uv_at(region,u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
def oriented_box(g,c,size,a,region):
 start=len(g.v);box(g,(0,0,0),size,region);ca,sa=math.cos(a),math.sin(a)
 for i in range(start,len(g.v)):
  x,y,z=g.v[i];g.v[i]=tuple(Vector(c)+Vector((x*ca-y*sa,x*sa+y*ca,z)))
def inpoly(x,y,poly):
 inside=False
 for a,b in zip(poly,poly[1:]+poly[:1]):
  if (a.y>y)!=(b.y>y) and x<(b.x-a.x)*(y-a.y)/(b.y-a.y)+a.x:inside=not inside
 return inside
def clip_axis(points,axis,bound,greater):
 """Sutherland–Hodgman half-plane clipping, preserving shared field edges."""
 if not points:return []
 result=[]
 for a,b in zip(points[-1:]+points[:-1],points):
  ia=(a[axis]>=bound) if greater else (a[axis]<=bound)
  ib=(b[axis]>=bound) if greater else (b[axis]<=bound)
  if ia!=ib:
   t=(bound-a[axis])/(b[axis]-a[axis]);result.append(a.lerp(b,t))
  if ib:result.append(b)
 return result
def main():
 P.reset();surface=Geometry();g=Geometry();wall=[boundary(-math.pi/4+i*math.pi/2/48) for i in range(49)];foul=[radial(24,math.radians(68+j*224/40)) for j in range(41)];poly=wall+foul
 if sum(a.x*b.y-b.x*a.y for a,b in zip(poly,poly[1:]+poly[:1]))<0:poly.reverse()
 # Clip a single turf layer to the field footprint. The former full-field
 # n-gon beneath 1 mm turf tiles caused depth fighting in long stadium views.
 turf_area=0.0
 for ix in range(-35,35):
  for iy in range(-45,44):
   x,y=ix*2,iy*2;tile=list(poly)
   for axis,bound,greater in [(0,x,True),(0,x+2,False),(1,y,True),(1,y+2,False)]:
    tile=clip_axis(tile,axis,bound,greater)
   if len(tile)<3:continue
   area=abs(sum(a.x*b.y-b.x*a.y for a,b in zip(tile,tile[1:]+tile[:1])))*.5
   if area<1e-8:continue
   turf_area+=area;ids=[surface.vert((p.x,p.y,0)) for p in tile]
   region='paint' if (iy//3)%2==0 else 'dark_paint'
   # Constant swatches avoid shared-atlas mip bleed in distant shallow views.
   # Alternating regions retain the broad mowing stripes without noisy repeats.
   surface.face(ids,[surface.uv_at(region,.5,.5)]*len(tile))
 expected_area=abs(sum(a.x*b.y-b.x*a.y for a,b in zip(poly,poly[1:]+poly[:1])))*.5
 assert abs(turf_area-expected_area)<.01,(turf_area,expected_area)
 for i in range(48):
  a0=-math.pi/4+i*math.pi/96;a1=a0+math.pi/96
  ids=[surface.vert(p) for p in [HOME+Vector((0,0,.04)),radial(40,a0,.04),radial(40,a1,.04)]];surface.face(ids,[surface.uv_at('leather',.5,.5)]*3)
  p0,p1=wall[i],wall[i+1];q0=p0-(p0-HOME).normalized()*3;q1=p1-(p1-HOME).normalized()*3
  quad(surface,[p0+Vector((0,0,.04)),p1+Vector((0,0,.04)),q1+Vector((0,0,.04)),q0+Vector((0,0,.04))],'leather',[surface.uv_at('leather',.5,.5)]*4)
 diamond=[HOME+Vector(p) for p in [(0,0,.08),(19.4,19.4,.08),(0,38.8,.08),(-19.4,19.4,.08)]];quad(surface,diamond,'paint',[surface.uv_at('paint',.5,.5)]*4)
 for p in diamond:box(surface,p+Vector((0,0,.025)),(.40,.40,.04),'white')
 surface.ellipsoid((0,-23.6,.12),(2.8,2.8,.028),'leather',segments=48,rings=6);box(surface,(0,-23.6,.16),(.61,.15,.018),'white')
 for sign in [-1,1]:surface.rod(HOME+Vector((0,0,.12)),boundary(sign*math.pi/4)+Vector((0,0,.12)),.035,'white',sides=4)
 # Paneled outfield walls with coping, supports, scoreboard and foul-pole net panels.
 for i,(a,b) in enumerate(zip(wall,wall[1:])):
  height=9.14 if i<16 else 3.2;mid=(a+b)*.5;t=(b-a).normalized();normal=Vector((t.y,-t.x,0));angle=math.atan2(t.y,t.x)
  oriented_box(g,mid+Vector((0,0,height/2)),((b-a).length+.02,.22,height),angle,'cloth')
  g.rod(a+Vector((0,0,height)),b+Vector((0,0,height)),.09,'pants',sides=8)
  for j in range(1,4):
   p=a.lerp(b,j/4);g.rod(p+normal*.14,p+normal*.14+Vector((0,0,height)),.016,'pants',sides=6)
  if i%2==0:g.rod(mid-normal*.7,mid-normal*.7+Vector((0,0,height)),.075,'steel',sides=8)
 score=(wall[7]+wall[8])*.5;t=(wall[8]-wall[7]).normalized();normal=Vector((t.y,-t.x,0));angle=math.atan2(t.y,t.x);score+=normal*.19+Vector((0,0,4.6))
 oriented_box(g,score,(16,.15,3.3),angle,'black')
 # Scoreboard numerals and grids follow its actual wall orientation.
 text=Geometry();append_text(text,'DRIVE  0 0 0 0 0 0 0 0 0',(0,.10,.62),.60,'red');append_text(text,'AWAY   0 0 0 0 0 0 0 0 0',(0,.10,-.55),.60,'red')
 for v in text.v:g.vert(score+Vector((-v[0]*t.x+v[1]*normal.x,-v[0]*t.y+v[1]*normal.y,v[2])))
 start=len(g.v)-len(text.v);g.f += [tuple(start+i for i in f) for f in text.f];g.uv+=text.uv
 for p in [wall[0],wall[-1]]:
  g.rod(p,p+Vector((0,0,15)),.11,'gold',sides=16)
  for z in range(3,15):g.rod(p+Vector((0,0,z)),p+Vector((1.2,0,z)),.016,'gold',sides=6)
  g.rod(p+Vector((1.2,0,3)),p+Vector((1.2,0,15)),.018,'gold',sides=6)
 # Concrete terraces, individual seats, stair aisles and curved brick concourse.
 seats=0
 for j in range(20):
  a0=math.radians(68+j*224/20);a1=math.radians(68+(j+1)*224/20);am=(a0+a1)/2
  for row in range(8):
   r0=24+row*2;r1=r0+1.94;z=.6+row*.62
   quad(g,[radial(r0,a0,z),radial(r1,a0,z),radial(r1,a1,z),radial(r0,a1,z)],'skin')
   quad(g,[radial(r0,a0,max(0,z-.62)),radial(r0,a1,max(0,z-.62)),radial(r0,a1,z),radial(r0,a0,z)],'skin')
   count=max(4,int((r0+1)*(a1-a0)/.56)-2)
   for k in range(count):
    a=a0+(a1-a0)*(k+1)/(count+1);p=radial(r0+1,a,z);theta=-a;seats+=1
    oriented_box(g,p+Vector((0,0,.43)),(.45,.42,.055),theta,'pants');back=p+Vector((.21*math.sin(a),.21*math.cos(a),.72));oriented_box(g,back,(.45,.07,.53),theta,'cloth')
    g.rod(p,p+Vector((0,0,.43)),.035,'steel',sides=4)
   for step in range(3):
    rr=r0+step*.64;zz=z-.62+(step+1)*.62/3;quad(g,[radial(rr,a0,zz),radial(rr+.63,a0,zz),radial(rr+.63,a0+.017,zz),radial(rr,a0+.017,zz)],'skin')
  for z in [.11,3.5,7]:
   g.rod(radial(44,a0,z),radial(44,a1,z),.11,'skin',sides=6)
  quad(g,[radial(44,a0,0),radial(44,a1,0),radial(44,a1,7),radial(44,a0,7)],'hair')
  for a in [a0+.025,a1-.025]:g.rod(radial(44.2,a,0),radial(44.2,a,7.4),.14,'hair',sides=4)
  # Concourse window bay and exterior cornice.
  quad(g,[radial(44.3,a0+.045,4.2),radial(44.3,a1-.045,4.2),radial(44.3,a1-.045,6.2),radial(44.3,a0+.045,6.2)],'glass')
  if 3<=j<=16:
   quad(g,[radial(29,a0,9),radial(44,a0,10.5),radial(44,a1,10.5),radial(29,a1,9)],'rubber')
   for a in [a0,a1]:
    g.rod(radial(40,a,0),radial(40,a,10.1),.10,'steel',sides=10);g.rod(radial(29,a,8.8),radial(44,a,10.3),.09,'steel',sides=8)
   for r in [30,34,38,42]:g.rod(radial(r,a0,9+(r-29)*.1),radial(r,a1,9+(r-29)*.1),.045,'steel',sides=8)
  for r in [24,40]:g.rod(radial(r,a0,1 if r==24 else 6.2),radial(r,a1,1 if r==24 else 6.2),.025,'steel',sides=8)
 for index,a in enumerate([100,150,210,260]):
  p=radial(46,math.radians(a));g.rod(p,p+Vector((0,0,25)),.29,'steel',sides=24,radius2=.16)
  box(g,p+Vector((0,0,24.3)),(7,.65,2.2),'black')
  for x in [-2.7,-1.35,0,1.35,2.7]:
   for z in [23.8,24.8]:
    g.ellipsoid(p+Vector((x,.40,z)),(.46,.15,.35),'steel',segments=12,rings=6);g.ellipsoid(p+Vector((x,.55,z)),(.37,.035,.27),'red',segments=12,rings=6)
  marker=bpy.data.objects.new('stadium_light_'+str(index),None);bpy.context.collection.objects.link(marker);marker.location=p+Vector((0,.55,24.3))
 ground,enclosure=stadium_enclosure.build(g,poly,wall)
 mat=P.material('fluor_field',P.OUT/'landmarks');surface.object('playing_surface',mat);ground.object('flush_perimeter_ground',mat);obj=g.object('fluor_field_structure',mat);obj.data.set_sharp_from_angle(angle=math.radians(38))
 P.mesh('field-colonly',[tuple(v) for v in poly],[tuple(range(len(poly)))])
 marker=bpy.data.objects.new('field_spawn',None);bpy.context.collection.objects.link(marker);marker.location=(0,25,0)
 P.export('landmarks','fluor_field',{'footprint_m':[177,202],'double_sided':True,'playing_surface':'playing_surface','turf_area_m2':round(turf_area,4),'single_turf_layer':True,'min_surface_separation_m':.04,'collision':'field-colonly is the unchanged flat field; stands-colonly is the connected 4m concourse and side ramps, gate plaza and field-level dugouts; field_barrier-colonly contains perimeter walls and concourse rails. Never convex-hull stadium.','left_field_wall_height_m':9.14,'center_field_distance_m':128,'seats':seats+enclosure['wing_seats'],'enclosure':enclosure,'home_plate_godot_m':[0,0,43],'center_field_godot_m':[0,0,-85],'emission':'White floodlight lenses and scoreboard type, subdued concourse windows; stadium_light_0..3 empties locate optional pooled lights.','reference':'https://www.milb.com/greenville/ballpark','modeled_limit':'Authored approximate stadium based on v1 field dimensions; not a surveyed seating or building plan.'})
if __name__=='__main__':main()
