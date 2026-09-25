"""Fluor-b field-edge enclosure, dugouts, connected concourse and Main St gate.
Authored approximation; reference photos/maps are review-only, never textures.
"""
import math,bpy
from mathutils import Vector
from geometry import Geometry
import pipeline as P
from build_cafe import box,append_text
HOME=Vector((0,-43,0))
def radial(r,a,z=0):return HOME+Vector((r*math.sin(a),r*math.cos(a),z))
def face(g,ps,region='skin'):
 ps=list(ps)
 if (Vector(ps[1])-Vector(ps[0])).cross(Vector(ps[2])-Vector(ps[0])).z<0:ps.reverse()
 ids=[g.vert(p) for p in ps];g.face(ids,[g.uv_at(region,*uv) for uv in [(0,0),(1,0),(1,1),(0,1)][:len(ids)]])
def obox(g,c,size,t,region='hair'):
 start=len(g.v);box(g,(0,0,0),size,region);t=Vector(t).normalized();n=Vector((-t.y,t.x,0))
 for i in range(start,len(g.v)):
  x,y,z=g.v[i];g.v[i]=tuple(Vector(c)+t*x+n*y+Vector((0,0,z)))
def wall(g,c,a,b,height,width=.20,region='cloth',base=0):
 a,b=Vector(a),Vector(b);mid=(a+b)*.5;mid.z=base+height/2
 obox(g,mid,((b-a).length+.02,width,height),b-a,region)
 if c is not None:obox(c,mid,((b-a).length+.02,width,height),b-a,region)
def rail(g,c,a,b,base=5,height=1.1):
 a,b=Vector(a),Vector(b);a.z=base;b.z=base
 wall(g,c,a,b,.12,.12,'skin',base)
 if c is not None:wall(Geometry(),c,a,b,height,.10,'steel',base)
 for z in [.48,height]:g.rod(a+Vector((0,0,z)),b+Vector((0,0,z)),.024,'steel',sides=6)
 count=max(1,math.ceil((b-a).length/1.3))
 for i in range(count+1):
  p=a.lerp(b,i/count);g.rod(p,p+Vector((0,0,height)),.024,'steel',sides=6)
def ticket_label(g,where):
 # Flat small lettering, so repeated labels do not consume the hero mesh budget.
 bpy.ops.object.text_add();o=bpy.context.object;o.data.body='TICKETS';o.data.size=.32;o.data.align_x='CENTER';o.data.resolution_u=2;o.data.extrude=0;o.data.bevel_depth=0
 bpy.ops.object.convert(target='MESH');start=len(g.v)
 for v in o.data.vertices:g.vert((where[0],where[1]-v.co.x,where[2]+v.co.y))
 for f in o.data.polygons:g.face([start+i for i in f.vertices],[g.uv_at('white',.5,.5)]*len(f.vertices))
 bpy.data.objects.remove(o,do_unlink=True)
def brick_front(g,x,y0,y1,z0,z1):
 # Atlas brick courses: ten bricks over 2.4m and about 49 courses over 3.12m.
 ny=math.ceil((y1-y0)/2.4);nz=math.ceil((z1-z0)/3.12)
 for iy in range(ny):
  for iz in range(nz):
   ya=y0+iy*2.4;yb=min(y1,ya+2.4);za=z0+iz*3.12;zb=min(z1,za+3.12)
   ids=[g.vert(p) for p in [(x,ya,za),(x,yb,za),(x,yb,zb),(x,ya,zb)]]
   g.face(ids,[g.uv_at('hair',u,v) for u,v in [(0,0),((yb-ya)/2.4,0),((yb-ya)/2.4,(zb-za)/3.12),(0,(zb-za)/3.12)]])
def build(g,poly,outfield):
 walk=Geometry();barrier=Geometry();ground=Geometry();details={}
 # A zero-height skirt shares the exact field polygon edge: no slab sidewall.
 outer=[p+(p-HOME).normalized()*12 for p in poly]
 for i in range(len(poly)):
  j=(i+1)%len(poly);face(ground,[poly[i],outer[i],outer[j],poly[j]],'paint')
 # Low padded field wall follows the same 40 chords as the field boundary.
 arcs=[radial(24,math.radians(68+i*224/40)) for i in range(41)]
 for a,b in zip(arcs,arcs[1:]):wall(g,barrier,a,b,1.05,.22)
 # Continuous concourse shares sector boundaries with the terrace geometry.
 for j in range(40):
  a0=math.radians(68+j*224/40);a1=math.radians(68+(j+1)*224/40)
  ps=[radial(40,a0,5),radial(44,a0,5),radial(44,a1,5),radial(40,a1,5)]
  face(g,ps);face(walk,ps)
  rail(g,barrier,radial(40,a0),radial(40,a1))
  wall(Geometry(),barrier,radial(44,a0),radial(44,a1),7,.22,'hair')
 # Netting begins immediately above the padded backstop, with structural poles.
 for j in range(28):
  a0=math.radians(101.6+j*5.6);a1=a0+math.radians(5.6)
  if j%4==0:g.rod(radial(24,a0,1.05),radial(24,a0,8),.055,'steel',sides=8)
  for z in [1.05+k*.48 for k in range(15)]:g.rod(radial(24,a0,z),radial(24,a1,z),.006,'black',sides=4)
  for k in range(5):
   a=a0+(a1-a0)*k/5;g.rod(radial(24,a,1.05),radial(24,a,8),.006,'black',sides=4)
  g.rod(radial(24,a0,8),radial(24,a1,8),.025,'steel',sides=6)
 g.rod(radial(24,math.radians(258.4),1.05),radial(24,math.radians(258.4),8),.055,'steel',sides=8)
 # Infield wings close both open corners; front dugout floors remain at field level.
 wing_seats=0
 for sign,angle,end in [(1,68,outfield[-1]),(-1,292,outfield[0])]:
  a=radial(24,math.radians(angle));t=(end-a).normalized();n=Vector((sign*abs(t.y),-abs(t.x),0));length=(end-a).length
  outer_start=radial(44,math.radians(angle));inner_start=radial(40,math.radians(angle))
  outer_end=end+n*12;inner_end=end+n*8
  def path(frac,side):return (inner_start if side==0 else outer_start).lerp(inner_end if side==0 else outer_end,frac)+Vector((0,0,5*(1-frac)))
  for k in range(24):
   f0=k/24;f1=(k+1)/24;ps=[path(f0,0),path(f1,0),path(f1,1),path(f0,1)]
   face(g,ps);face(walk,ps)
   # Vertical outside infill closes the field/stand/outfield joins to ground.
   p0,p1=path(f0,1),path(f1,1);q0=p0.copy();q0.z=0;q1=p1.copy();q1.z=0
   face(g,[q0,q1,p1,p0],'hair')
   # Rails follow sloping side-concourse edges.
   for side in [0,1]:
    pa,pb=path(f0,side),path(f1,side)
    g.rod(pa+Vector((0,0,1.1)),pb+Vector((0,0,1.1)),.028,'steel',sides=6)
    g.rod(pa,pa+Vector((0,0,1.1)),.026,'steel',sides=6)
    # Sloped quadrilateral prism collision, matching each rail segment.
    ids=[barrier.vert(p+off) for p in [pa,pb,pb+Vector((0,0,1.1)),pa+Vector((0,0,1.1))] for off in [-n*.06,n*.06]]
    for f in [(0,2,4,6),(1,7,5,3),(0,1,3,2),(6,4,5,7),(0,6,7,1),(2,3,5,4)]:barrier.face([ids[i] for i in f],[barrier.uv_at('steel',.5,.5)]*4)
  # Field edge continuous except the two actual dugout door openings.
  for s0,s1 in [(0,7),(8.2,19),(20.2,length)]:wall(g,barrier,a+t*s0,a+t*s1,1.05)
  # The dugouts are below seating/concourse grade, with field-level floors.
  d0=a+t*7;d1=a+t*20.2
  floor=[d0,d1,d1+n*3.2,d0+n*3.2];face(g,floor);face(walk,floor)
  roof=[p+Vector((0,0,2.1)) for p in floor];face(g,roof,'rubber')
  wall(g,barrier,d0+n*3.2,d1+n*3.2,2.1,.18,'cloth')
  for p in [d0,d1]:wall(g,barrier,p,p+n*3.2,2.1,.18,'cloth')
  for k in range(6):
   p=d0.lerp(d1,k/5);g.rod(p,p+Vector((0,0,2.1)),.045,'steel',sides=6)
  obox(g,(d0+d1)*.5+n*2.6+Vector((0,0,.48)),(11.6,.5,.10),t,'wood')
  obox(g,(d0+d1)*.5+n*2.9+Vector((0,0,.82)),(11.6,.08,.6),t,'wood')
  # Corner wedges meet the curved bowl exactly; no see-through backstop/wing gap.
  for row in range(8):
   off=row*2;z=.6+row*.62
   p0=radial(24+off,math.radians(angle),z);p1=radial(26+off,math.radians(angle),z)
   p2=a+n*(off+2)+Vector((0,0,z));p3=a+n*off+Vector((0,0,z))
   ps=[p0,p1,p2] if row==0 else [p0,p1,p2,p3]
   face(g,ps)
   if row:face(g,[p0-Vector((0,0,.62)),p3-Vector((0,0,.62)),p3,p0])
  # Additional seats meet the end of the original curved bowl.
  for row in range(6):
   off=3.4+row*1.8;z=2.25+row*.40
   ps=[a+n*off,a+t*22+n*off,a+t*22+n*(off+1.75),a+n*(off+1.75)]
   face(g,[p+Vector((0,0,z)) for p in ps]);face(g,[ps[0],ps[1],ps[1]+Vector((0,0,z)),ps[0]+Vector((0,0,z))])
   for k in range(33):
    p=a+t*(.6+k*.63)+n*(off+.8)+Vector((0,0,z));wing_seats+=1
    obox(g,p+Vector((0,0,.43)),(.44,.42,.055),t,'pants');obox(g,p+n*.21+Vector((0,0,.72)),(.44,.07,.53),t,'cloth');g.rod(p,p+Vector((0,0,.43)),.035,'steel',sides=4)
  # Grass berm outside the right-field corner; left side has a paved family porch.
  for k in range(16):
   f0=.33+k*.67/16;f1=.33+(k+1)*.67/16
   for l in range(8):
    def bp(f,u):
     base=a.lerp(end,f);height=3.8*(1-f)*math.sin(math.pi*u/14)
     return base+n*u+Vector((0,0,height))
    ps=[bp(f0,l*14/8),bp(f1,l*14/8),bp(f1,(l+1)*14/8),bp(f0,(l+1)*14/8)]
    face(g,ps,'paint' if sign==1 else 'skin')
  # Outfield corner return completes enclosure to the real wall.
  wall(g,barrier,end,end+n*7.8,1.1,.20,'hair')
 # Real outfield walls protect field without an enclosing stadium convex hull.
 for i,(a,b) in enumerate(zip(outfield,outfield[1:])):wall(Geometry(),barrier,a,b,9.14 if i<16 else 3.2,.22)
 # Main Street gate belongs at the LEFT-FIELD corner, per official seating map.
 # Ticket office and brick piers face outward along -X; central 6m passage stays open.
 gate=Vector((-79,23,0));face(g,[(-86,6,0),(-70,6,0),(-70,44,0),(-86,44,0)],'skin');face(walk,[(-86,6,0),(-70,6,0),(-70,44,0),(-86,44,0)])
 for yy in [12.5,33.5]:
  box(g,(-79,yy,2.2),(5,14,4.4),'hair');box(barrier,(-79,yy,2.2),(5,14,4.4),'hair')
  box(g,(-79,yy,4.48),(5.6,14.6,.18),'skin')
  brick_front(g,-81.51,yy-7,yy+7,0,4.4)
  for sign in [-1,1]:
   face(g,[(-79,yy-7.3,5.35),(-79+sign*2.8,yy-7.3,4.6),(-79+sign*2.8,yy+7.3,4.6),(-79,yy+7.3,5.35)],'steel')
   for k in range(33):g.rod((-79,yy-7.2+k*.45,5.36),(-79+sign*2.8,yy-7.2+k*.45,4.61),.012,'chrome',sides=4)
  for y in [yy-4.5,yy,yy+4.5]:
   box(g,(-81.52,y,2),( .08,2.5,2),'glass')
   box(g,(-81.60,y,1),( .30,2.8,.14),'skin')
   ticket_label(g,(-81.62,y,3.25))
   for z in [1.0,3.0]:box(g,(-81.59,y,z),(.1,2.6,.08),'steel')
   for d in [-1.25,1.25]:box(g,(-81.59,y+d,2),(.1,.07,2.0),'steel')
 for y in [19.7,26.3]:
  box(g,(-79,y,2.9),(1.5,1.1,5.8),'hair');box(barrier,(-79,y,2.9),(1.5,1.1,5.8),'hair');box(g,(-79,y,5.86),(1.7,1.3,.12),'skin');brick_front(g,-79.76,y-.55,y+.55,0,5.8)
 box(g,(-79,23,5.2),(.5,6.6,1.25),'cloth')
 text=Geometry();append_text(text,'FLUOR FIELD',(0,0,0),.61,'white');start=len(g.v)
 for x,y,z in text.v:g.vert((-79.28-y,23+x,4.98+z))
 g.f += [tuple(start+i for i in f) for f in text.f];g.uv+=text.uv
 # Open iron gate leaves flank the unobstructed passage.
 for y in [20.5,25.5]:
  for k in range(9):g.rod((-80.8+k*.22,y,0),(-80.8+k*.22,y,2.6),.025,'steel',sides=6)
  for z in [.2,2.4]:g.rod((-80.8,y,z),(-79.04,y,z),.04,'steel',sides=6)
 # Curved bowl's street-side brick piers and coping use close-scale texture tiles.
 for j in range(40):
  a0=math.radians(68+j*224/40);a1=math.radians(68+(j+1)*224/40)
  for z in [0,1.4,2.8]:face(g,[radial(44.02,a0,z),radial(44.02,a1,z),radial(44.02,a1,z+1.4),radial(44.02,a0,z+1.4)],'hair')
 # Ground-level access from the Main St gate to the side-concourse foot.
 end=outfield[0];n=Vector((-.793,-.609,0));ps=[(-79,20,0),tuple(end+n*12),tuple(end+n*8),(-79,26,0)]
 face(g,ps);face(walk,ps)
 for name,loc in [('main_st_gate',gate),('concourse_spawn',radial(42,math.pi,5)),('right_field_berm',outfield[-1]+Vector((4,-4,0)))]:
  o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.location=loc
 P.mesh('stands-colonly',walk.v,walk.f);P.mesh('field_barrier-colonly',barrier.v,barrier.f)
 details.update(wing_seats=wing_seats,concourse_height_m=5,concourse_width_m=4,gate_godot_m=[-79,0,-23],ground_skirt_shared_vertices=len(poly),dugout_floor_m=0)
 return ground,details
