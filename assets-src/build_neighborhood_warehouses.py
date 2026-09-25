"""West End / Village brick warehouses and original public-art props."""
from pathlib import Path
import sys,math,shutil,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry
from build_cafe import box
from build_civic_v2 import brick_box,bevel,quad,marker
from build_museums import merge,masonry_detail
from build_storefronts import window,text
from neighborhood_export import finish,selectable_quad

def arch_window(g,x,y,z,w=2,h=2.5):
 r=w/2;spring=z+h/2-r;bottom=z-h/2;ps=[(x-r,y,bottom),(x+r,y,bottom),(x+r,y,spring)]+[(x+r*math.cos(a),y,spring+r*math.sin(a)) for a in [i*math.pi/16 for i in range(1,17)]];quad(g,ps,'glass',[(.5+(px-x)/w,(pz-bottom)/h) for px,py,pz in ps])
 for side in [-1,1]:box(g,(x+side*(r+.04),y+.04,(bottom+spring)/2),(.12,.13,spring-bottom),'white')
 for i in range(13):
  a=(i+.5)*math.pi/13;p=(x+(r+.13)*math.cos(a),y+.035,spring+(r+.13)*math.sin(a));v=Geometry();box(v,(0,0,0),(.18,.19,.21),'dark_paint');
  # Tangential masonry voussoirs form a real arch silhouette on the facade.
  for vx,vy,vz in v.v:g.vert((p[0]+vx*math.sin(a)+vz*math.cos(a),p[1]+vy,p[2]-vx*math.cos(a)+vz*math.sin(a)))
  start=len(g.v)-len(v.v)
  for f,uv in zip(v.f,v.uv):g.face([start+j for j in f],uv)
 for xx in [-w*.25,0,w*.25]:box(g,(x+xx,y+.035,z-.12),(.043,.09,h-.3),'steel')
 for zz in [z-.45,spring]:box(g,(x,y+.04,zz),(w,.10,.05),'steel')
 bevel(g,(x,y+.07,bottom-.11),(w+.35,.36,.20),'skin',.025)

def warehouse(floors):
 P.reset();name=f'warehouse_brick_{floors}f';stem='mill_brick_atlas';g,bc=Geometry(),Geometry();w,d=18,16;h=floors*3.8+.4;brick_box(g,(0,0,h/2),(w,d,h));box(bc,(0,0,h/2),(w,d,h))
 for side in range(4):
  face=Geometry();length=w if side%2==0 else d;depth=d if side%2==0 else w;xs=[-length/2+2.5+i*(length-5)/4 for i in range(5)]
  for f in range(floors):
   for x in xs:
    if side==0 and f==0:continue
    if side in (0,1) and f==floors-1 and abs(x)<4:continue
    arch_window(face,x,depth/2+.03,2.15+f*3.8,1.8,2.60)
  for x in [-length/2+.15,length/2-.15]:
   brick_box(face,(x,depth/2+.055,h/2),(.34,.12,h));face.rod((x,depth/2+.15,.12),(x,depth/2+.15,h-.1),.055,'steel',sides=10)
  for z in [3.7+i*3.8 for i in range(floors)]:box(face,(0,depth/2+.07,z),(length,.16,.18),'skin')
  masonry_detail(face,-length/2+.4,length/2-.4,depth/2+.027,.08,.22)
  merge(g,face,angle=side*math.pi/2)
 # Loading bays remain exterior shells; corrugated steel shutters and low dock.
 for x in [-5.5,0,5.5]:
  bevel(g,(x,d/2+.11,1.85),(4.2,.20,3.3),'steel',.025)
  for j in range(22):box(g,(x,d/2+.23,.30+j*.14),(4.04,.05,.035),'black')
  for dx in [-2.2,2.2]:brick_box(g,(x+dx,d/2+.13,1.9),(.3,.3,3.8))
  box(g,(x,d/2+.20,3.6),(4.7,.45,.30),'skin');g.rod((x-.35,d/2+.30,1.1),(x+.35,d/2+.30,1.1),.03,'chrome',sides=8)
  box(g,(x,d/2+.53,.16),(4.7,1.05,.32),'skin');box(bc,(x,d/2+.53,.16),(4.7,1.05,.32))
  g.rod((x+2.35,d/2+.9,.02),(x+2.35,d/2+.9,.85),.07,'white',sides=12)
 # Shallow parapet with brick corbelling, metal coping and rooftop ventilation.
 box(g,(0,0,h+.06),(w,d,.12),'rubber')
 for y in [-d/2,d/2]:
  brick_box(g,(0,y,h+.35),(w,.35,.7));box(g,(0,y,h+.74),(w+.18,.54,.12),'skin')
  for x in range(-8,9):box(g,(x,y+.10*(1 if y>0 else -1),h-.14),(.35,.44,.3),'dark_paint')
 for x in [-w/2,w/2]:brick_box(g,(x,0,h+.35),(.35,d,.7));box(g,(x,0,h+.74),(.54,d+.18,.12),'skin')
 for x in [-5,5]:
  g.rod((x,-3,h),(x,-3,h+1.5),.21,'steel',sides=16);g.rod((x,-3,h+1.48),(x,-3,h+1.63),.34,'steel',sides=16)
 # Entry service door, fixture and authoritative front markers.
 window(g,7.9,d/2+.30,1.45,.75,2.4,'brick');marker('entrance',(7.9,d/2+.6,0));marker('light',(7.9,d/2+.60,3.3));g.ellipsoid((7.9,d/2+.43,3.3),(.13,.10,.08),'gold',segments=16,rings=8)
 P.mesh('shell-colonly',bc.v,bc.f);mat=P.material(name,P.OUT/'buildings',stem);o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));selectable_quad('sign',8.0,2.50,d/2+.055,h-3.10,mat,(2,4),(2048,2048))
 finish('buildings',name,{'footprint_m':[w,d],'total_floors':floors,'snap_grid_m':1,'origin':'main footprint centre at ground','features':'Arched industrial windows, loading shutters/dock, parapet corbels, faded selectable fictional ghost signs','collision':'Closed exterior shell and dock; no accessible interior','double_sided':True,'neighborhood_group':2},stem,{'sign':{'atlas':'warehouse_ghost_signs_atlas.png','catalog':'warehouse_ghost_signs_atlas.json','default_cell':0,'alpha':True}})

def artprop(name):
 P.reset();g,col=Geometry(),Geometry();stem='street_prop_atlas';mat=P.material(name,P.OUT/'props',stem)
 if name=='mural_panel':
  # Four metre square thin wall panel, local bottom at grade; attach via wall_mount.
  box(g,(0,0,2),(4,.05,4),'white');box(col,(0,0,2),(4,.05,4));selectable_quad('mural',3.98,3.98,.031,.01,mat,(4,3),(4096,3072));marker('wall_mount',(0,-.025,2));selection={'mural':{'atlas':'neighborhood_murals_atlas.png','catalog':'neighborhood_murals_atlas.json','default_cell':0}};footprint=[4,.05]
 else:
  # Freestanding iron gallery blade, inset timber panel, original raised lettering.
  g.rod((-.65,0,0),(-.65,0,2.8),.055,'steel',sides=16);g.rod((-.65,0,2.75),(.67,0,2.75),.055,'steel',sides=16);box(col,(-.65,0,1.4),(.12,.12,2.8));bevel(g,(0,0,2.05),(1.15,.12,1.12),'wood',.04);box(col,(0,0,2.05),(1.15,.12,1.12));box(g,(0,.075,2.05),(1.03,.03,1.0),'cloth');text(g,'VILLAGE',(0,.095,2.29),.16,'white');text(g,'GALLERY',(0,.095,2.02),.15,'white');text(g,'ART / OPEN',(0,.095,1.76),.095,'white')
  for x in [-.40,.40]:g.rod((x,0,2.62),(x,0,2.79),.02,'steel',sides=8)
  g.rod((-.65,0,0),(-.65,0,.10),.14,'steel',sides=16);marker('sign',(0,.10,2.05));selection=None;footprint=[1.4,.28]
 P.mesh('shell-colonly',col.v,col.f);o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));finish('props',name,{'footprint_m':footprint,'origin':'ground-centred base / mural bottom centre','double_sided':True,'neighborhood_group':2,'collision':'Closed thin panel and/or iron post; wall-mounted panel can disable collision in runtime.'},stem,selection)
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:]
 for n in args:
  if n.startswith('warehouse_'):warehouse(int(n.split('_')[-1][0]))
  else:artprop(n)
