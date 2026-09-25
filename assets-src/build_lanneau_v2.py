"""Original Lanneau house study: NPS nomination and archive front photograph."""
from pathlib import Path
import sys,math,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_civic_v2 import quad,bevel,brick_box,brick_face,marker
from build_museums import merge,arched_window,scroll_bracket
from neighborhood_export import finish

def polygon(g,c,r,z0,z1,n=8,region='paint',brick=False):
 x,y=c;pts=[Vector((x+r*math.cos(math.tau*i/n+math.pi/8),y+r*math.sin(math.tau*i/n+math.pi/8),0)) for i in range(n)]
 g.face([g.vert(p+Vector((0,0,z0))) for p in reversed(pts)],[g.uv_at(region,.5,.5)]*n)
 g.face([g.vert(p+Vector((0,0,z1))) for p in pts],[g.uv_at(region,.5,.5)]*n)
 for a,b in zip(pts,pts[1:]+pts[:1]):
  if brick:brick_face(g,a,b,z0,z1)
  else:quad(g,[a+Vector((0,0,z0)),b+Vector((0,0,z0)),b+Vector((0,0,z1)),a+Vector((0,0,z1))],region)
 return pts

def roof(g,x,y,r,z,h):
 profiles=[(0,1.07),(.12,1.01),(.30,.90),(.55,.78),(.78,.70),(1,.67)]
 for (t0,r0),(t1,r1) in zip(profiles,profiles[1:]):
  for j in range(8):
   a=j*math.tau/8+math.pi/8;b=a+math.tau/8
   quad(g,[(x+rr*r*math.cos(aa),y+rr*r*math.sin(aa),z+t*h) for rr,aa,t in [(r0,a,t0),(r0,b,t0),(r1,b,t1),(r1,a,t1)]],'rubber')
 for j in range(8):
  a=j*math.tau/8+math.pi/8;g.tube([(x+rr*r*math.cos(a),y+rr*r*math.sin(a),z+t*h+.015) for t,rr in profiles],[.035]*len(profiles),'steel',sides=8)
 for zz,rr in [(z,r*1.08),(z+.1,r*1.065),(z+h,r*.72),(z+h+.12,r*.71)]:polygon(g,(x,y),rr,zz,zz+.10,region='white')
 polygon(g,(x,y),r*.70,z+h+.10,z+h+.15,region='rubber')

def rail(g,a,b,z,h=.91):
 a,b=Vector(a),Vector(b);count=math.ceil((b-a).length/.15)
 for zz in [z+.09,z+h]:g.rod(a+Vector((0,0,zz)),b+Vector((0,0,zz)),.047,'white',sides=8)
 for i in range(count+1):
  p=a.lerp(b,i/count)
  g.tube([p+Vector((0,0,z+v*h)) for v in [.1,.22,.37,.50,.63,.78,1]],[(.025,.025),(.022,.022),(.035,.035),(.046,.046),(.035,.035),(.022,.022),(.027,.027)],'white',sides=10)

def window(g,x,y,z,w=1.0,h=2.15,angle=0):
 q=Geometry();arched_window(q,0,0,0,w,h)
 # Pale arched hood, recessed timber sash, slender glazing bars.
 for xx in [-w/2+.06,w/2-.06]:bevel(q,(xx,.10,h*.44),(.05,.05,h*.86),'white',.007)
 for zz in [h*.25,h*.50,h*.75]:bevel(q,(0,.11,zz),(w-.1,.04,.035),'white',.006)
 merge(g,q,(x,y,z),angle)

def main():
 P.reset();g,c=Geometry(),Geometry()
 # The street-facing porch and corner pavilions follow the NPS photograph.
 brick_box(g,(0,-1.6,4.32),(16.8,12.2,8.64));c.box((0,-1.6,4.32),(16.8,12.2,8.64),'steel')
 for zz,h,w,d in [(.13,.26,17.25,12.6),(.92,.14,17.1,12.5),(4.78,.16,17.1,12.5),(8.42,.15,17.15,12.6),(8.68,.23,17.7,12.9)]:bevel(g,(0,-1.6,zz),(w,d,h),'white',.035)
 g.box((0,-1.6,8.82),(17.75,12.95,.17),'rubber')
 # Paired projecting polygonal bays; their mansard caps flank the taller central tower.
 for x in [-6.2,6.2]:
  pts=polygon(g,(x,3.6),2.38,.90,8.65,brick=True);polygon(c,(x,3.6),2.38,0,8.7,region='steel')
  for z in [.94,4.75,8.53,8.73]:polygon(g,(x,3.6),2.52,z,z+.15,region='white')
  roof(g,x,3.6,2.42,8.91,2.1)
  for j,(a,b) in enumerate(zip(pts,pts[1:]+pts[:1])):
   p=(a+b)*.5;n=(p-Vector((x,3.6,0))).normalized();angle=math.atan2(-n.x,n.y)
   if p.y>3.3 or abs(p.x)>7.5:
    for z in [1.35,5.2]:window(g,p.x+n.x*.022,p.y+n.y*.022,z,1.02,2.17,angle)
   for z in [1.04,4.94]:
    g.rod(a+Vector((0,0,z)),a+Vector((0,0,z+3.42)),.075,'white',sides=8)
 # Shallow main hipped roof behind the tower.
 for a,b in [((-8.85,-8.075,8.91),(8.85,-8.075,8.91)),((8.85,-8.075,8.91),(8.85,4.875,8.91)),((8.85,4.875,8.91),(-8.85,4.875,8.91)),((-8.85,4.875,8.91),(-8.85,-8.075,8.91))]:
  quad(g,[a,b,(b[0]*.77,-1.6+(b[1]+1.6)*.7,10.7),(a[0]*.77,-1.6+(a[1]+1.6)*.7,10.7)],'rubber')
 g.box((0,-1.6,10.70),(13.65,9.07,.08),'rubber')
 polygon(g,(0,2.25),2.3,7.9,12.9,brick=True);polygon(c,(0,2.25),2.3,7.9,13.0,region='steel')
 for z in [8.1,9.1,12.66,12.94]:polygon(g,(0,2.25),2.48,z,z+.17,region='white')
 roof(g,0,2.25,2.43,13.1,2.1)
 for j in range(8):
  a=(j+.5)*math.tau/8+math.pi/8;x=2.14*math.cos(a);y=2.25+2.14*math.sin(a)
  window(g,x,y,10.17,.73,1.95,math.atan2(-math.cos(a),math.sin(a)))
  g.rod((2.30*math.cos(a-math.pi/8),2.25+2.30*math.sin(a-math.pi/8),9.15),(2.30*math.cos(a-math.pi/8),2.25+2.30*math.sin(a-math.pi/8),12.62),.09,'white',sides=8)
 g.rod((0,2.25,15.30),(0,2.25,15.80),.06,'white',sides=16);g.ellipsoid((0,2.25,15.76),(.11,.11,.12),'white',segments=24,rings=12)
 # Front sash pairs and central upper balcony door.
 for x in [-3.18,-1.95,1.95,3.18]:
  for z in [1.35,5.2]:window(g,x,4.52,z,.92,2.22)
 window(g,0,4.54,5.0,1.55,2.60)
 bevel(g,(0,4.59,2.4),(1.95,.14,2.92),'black',.025)
 for x in [-.45,.45]:
  bevel(g,(x,4.70,2.39),(.83,.10,2.77),'wood',.015)
  for z in [1.46,2.35,3.25]:bevel(g,(x,4.77,z),(.63,.04,.63),'leather',.01)
  g.rod((x*.25,4.84,2.16),(x*.25,4.84,2.48),.018,'gold',sides=10)
 # Full-width raised porch with turned balusters, slim columns and scroll capitals.
 porch=[(-9.5,5.2),(-9.5,7.45),(-4.1,7.45),(-3.0,8.15),(3.,8.15),(4.1,7.45),(9.5,7.45),(9.5,5.2)]
 for z in [1.05,4.57]:
  ids=[g.vert((x,y,z)) for x,y in porch];g.face(ids,[g.uv_at('white',.5,.5)]*len(ids))
  for (x,y),(xx,yy) in zip(porch,porch[1:]+porch[:1]):g.rod((x,y,z),(xx,yy,z),.115,'white',sides=8)
 # Closed solids preserve porch collision, while stairs remain individually walkable.
 brick_box(g,(0,6.25,.50),(19,2.5,1.0));brick_box(g,(0,7.42,.50),(6,1.46,1.0))
 c.box((0,6.25,.515),(19,2.5,1.03),'steel');c.box((0,7.42,.515),(6,1.46,1.03),'steel')
 for x,y in porch[:-1]:
  g.rod((x,y,1.05),(x,y,4.44),.081,'white',sides=16,radius2=.067)
  for z in [1.13,1.42,4.28,4.44]:bevel(g,(x,y,z),(.29,.29,.13),'white',.025)
  scroll_bracket(g,(x,y,4.37));scroll_bracket(g,(x,y,4.37),math.pi/2)
 for a,b in zip(porch[:-1],porch[1:]):
  rail(g,(*a,0),(*b,0),4.61,.91)
  if not(a[0]==-3 and b[0]==3):rail(g,(*a,0),(*b,0),1.11,.79)
 for j in range(7):
  h=(j+1)*.15;y=9.70-j*.24;g.box((0,y,h/2),(5.4,.27,h),'white',bevel=.013);c.box((0,y,h/2),(5.4,.27,h),'steel')
 for sign in [-1,1]:
  for j in range(7):bevel(g,(sign*2.93,9.70-j*.24,(j+1)*.15+.16),(.5,.3,.32),'white',.035)
 # Side and rear elevations remain detailed for free flight and garden views.
 for sign in [-1,1]:
  for y in [-6.3,-3.5,-.7,2.1]:
   for z in [1.35,5.2]:window(g,sign*8.42,y,z,1.10,2.2,-sign*math.pi/2)
 for x in [-6.4,-3.2,0,3.2,6.4]:
  for z in [1.35,5.2]:window(g,x,-7.72,z,1.10,2.2,math.pi)
 for x in [-5.7,4.7]:
  brick_box(g,(x,-3.4,11.08),(.9,.85,2.18));bevel(g,(x,-3.4,12.16),(1.11,1.06,.20),'white',.025)
 # Cornice dentils and paired brackets along every main elevation.
 for sign in [-1,1]:
  for i in range(69):
   x=-8.3+i*.244;bevel(g,(x,-1.6+sign*6.23,8.40),(.11,.24,.20),'white',.012)
  for j in range(49):bevel(g,(sign*8.53,-7.5+j*.244,8.40),(.24,.11,.20),'white',.012)
 marker('entrance',(0,9.93,0));marker('porch',(0,6.1,1.05));g.object('lanneau_house',P.material('lanneau_house',P.OUT/'landmarks','sigal_music_museum'));c.object('structure-colonly',P.material('lanneau_collision',P.OUT/'landmarks','sigal_music_museum'))
 finish('landmarks','lanneau_norwood_funderburk_house',{'family':'remaining hero landmarks','reference':['https://npgallery.nps.gov/GetAsset/b9cf77ea-9956-407f-af0f-0065d3502e16','https://npgallery.nps.gov/GetAsset/1e563204-afce-4298-9dd7-bce5ecc135b9/proxy/lores'],'confirmed':'Two-and-a-half-story brick house; projecting corner pavilions; octagonal central tower; arched windows; full-width porch, scroll posts and roof balustrade.','modeled':'Approximate exterior dimensions within v1 footprint, 15.88 m maximum modeled finial. Closed exterior, no accessible interior. NPS archive photograph used as shape reference only.','lod1_target_triangles':18000,'front_godot':'-Z'},'sigal_music_museum')
if __name__=='__main__':main()
