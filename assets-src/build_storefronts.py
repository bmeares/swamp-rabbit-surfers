"""Main Street storefront kit: authored masonry, shopfronts, awnings and balconies."""
from pathlib import Path
import sys,math,bpy,json
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_cafe import box
from build_civic_v2 import quad,bevel,brick_box,collision_box,marker
from build_museums import masonry_detail,merge
NAMES=[f'storefront_{style}_{floors}f' for style in ['brick','stone','painted'] for floors in range(2,6)]+['storefront_brick_2f_narrow','storefront_painted_3f_narrow','storefront_brick_3f_corner','storefront_stone_4f_corner']
def text(g,body,where,size,region='red'):
 bpy.ops.object.text_add(location=where,rotation=(math.pi/2,0,math.pi));o=bpy.context.object;o.data.body=body;o.data.align_x='CENTER';o.data.size=size;o.data.extrude=.005;o.data.bevel_depth=0;o.data.resolution_u=3;bpy.ops.object.convert(target='MESH');start=len(g.v)
 for v in o.data.vertices:g.vert(o.matrix_world@v.co)
 for f in o.data.polygons:g.face([start+i for i in f.vertices],[g.uv_at(region,.5,.5)]*len(f.vertices))
 bpy.data.objects.remove(o,do_unlink=True)
def window(g,x,y,z,w,h,style):
 bevel(g,(x,y,z),(w+.21,.12,h+.22),'skin' if style!='painted' else 'white',.022)
 box(g,(x,y+.07,z),(w+.06,.04,h+.07),'black');quad(g,[(x-w/2,y+.101,z-h/2),(x+w/2,y+.101,z-h/2),(x+w/2,y+.101,z+h/2),(x-w/2,y+.101,z+h/2)],'glass')
 for zz in [-h/2,h/2]:bevel(g,(x,y+.14,z+zz),(w+.13,.08,.065),'white',.010)
 for xx in [-w/2,0,w/2]:bevel(g,(x+xx,y+.14,z),(.058,.08,h),'white',.010)
 box(g,(x,y+.15,z+.15),(w,.06,.045),'white')
 bevel(g,(x,y+.15,z-h/2-.15),(w+.40,.32,.18),'skin',.024)
 if style=='brick':
  # Soldier-course lintels and a keystone sit above each upper sash.
  for i in range(9):bevel(g,(x-w/2-.10+i*(w+.20)/8,y+.07,z+h/2+.27),(.12,.20,.24),'paint',.01)
  bevel(g,(x,y+.15,z+h/2+.29),(.23,.25,.32),'skin',.02)
 elif style=='stone':bevel(g,(x,y+.06,z+h/2+.27),(w+.55,.30,.23),'skin',.03)
def balcony(g,walk,x,y,z,w=2.15):
 box(g,(x,y+.58,z-.055),(w,1.12,.11),'steel')
 ps=[(x-w/2,y+.02,z),(x+w/2,y+.02,z),(x+w/2,y+1.14,z),(x-w/2,y+1.14,z)];ids=[walk.vert(p) for p in ps];walk.face(ids,[walk.uv_at('steel',.5,.5)]*4)
 for a,b in [((x-w/2,y+.03,z),(x-w/2,y+1.14,z)),((x-w/2,y+1.14,z),(x+w/2,y+1.14,z)),((x+w/2,y+1.14,z),(x+w/2,y+.03,z))]:
  a,b=Vector(a),Vector(b)
  for zz in [.12,1.05]:g.rod(a+Vector((0,0,zz)),b+Vector((0,0,zz)),.025,'steel',sides=8)
  for i in range(math.ceil((b-a).length/.13)+1):
   t=i/math.ceil((b-a).length/.13);p=a.lerp(b,t);g.rod(p,p+Vector((0,0,1.05)),.012,'steel',sides=6)
 # Under-balcony diagonal brackets.
 for xx in [x-w*.36,x+w*.36]:g.rod((xx,y+.05,z-.8),(xx,y+1.08,z-.13),.035,'steel',sides=8)
def facade(g,walk,width,depth,floors,style):
 y=depth/2+.045;doorx=-width*.32;shopx=width*.13;shopw=width*.55;trim='white' if style=='painted' else 'skin';floorheight=3.1
 # Base piers have individual masonry; show only the parts not covered by glass.
 if style=='brick':
  masonry_detail(g,-width/2+.12,width/2-.12,y,.06,.40)
  for xx in [-width/2+.25,width/2-.25]:masonry_detail(g,xx-.17,xx+.17,y,.4,3.0)
 else:
  for j in range(8):
   for xx in [-width/2+.22,width/2-.22]:bevel(g,(xx,y+.03,.2+j*.38),(.4,.13,.35),trim,.014)
 window(g,shopx,y+.04,1.45,shopw,1.92,style)
 window(g,doorx,y+.07,1.35,.98,2.20,style)
 for zz in [.95,1.55]:g.rod((doorx+.32,y+.23,zz),(doorx+.32,y+.32,zz),.022,'chrome',sides=8)
 g.rod((doorx+.32,y+.32,.95),(doorx+.32,y+.32,1.55),.024,'chrome',sides=12)
 # Flat sign face, raised emissive lettering and two small gooseneck fixtures.
 bevel(g,(0,y+.15,2.99),(width-.32,.20,.50),'cloth',.035)
 label={'brick':'TRAIL SUPPLY','stone':'THE BOOKSHOP','painted':'RIVER MARKET'}[style]
 text(g,label,(0,y+.265,2.83),.34 if width>4 else .21)
 for xx in [-width*.30,width*.30]:
  g.tube([(xx,y+.18,3.18),(xx,y+.45,3.50),(xx,y+.67,3.40)], [.023]*3,'steel',sides=8)
  g.ellipsoid((xx,y+.67,3.36),(.11,.13,.035),'gold',segments=12,rings=6)
 # Sloping fabric awning and real metal support arms; alternating narrow pale stripes.
 aw=width-.28;segments=24 if width>4 else 12
 for i in range(segments):
  xa=-aw/2+i*aw/segments;xb=xa+aw/segments
  quad(g,[(xa,y+.20,2.77),(xb,y+.20,2.77),(xb,y+1.12,2.43),(xa,y+1.12,2.43)],'cloth' if i%3 else 'white')
  box(g,((xa+xb)/2,y+1.115,2.32),(xb-xa,.04,.22),'cloth' if i%3 else 'white')
 for xx in [-aw/2,0,aw/2]:g.rod((xx,y+.13,2.15),(xx,y+1.10,2.43),.023,'steel',sides=8)
 centers=[0] if width<=4 else [-2.48,0,2.48]
 for level in range(floors-1):
  floor=3.3+level*floorheight;has_balcony=style=='painted' and level==0 or style=='stone' and floors>=4 and level==1 or style=='brick' and floors>=4 and level==1
  for x in centers:
   bal=has_balcony and x==0
   window(g,x,y,floor+(1.3 if bal else 1.52),1.5,2.48 if bal else 1.85,style)
   if bal:balcony(g,walk,x,y,floor+.04)
  bevel(g,(0,y-.01,floor-.07),(width+.02,.21,.14),trim,.025)
  # Small wall tie plates and drain scuppers give brick bays plausible construction detail.
  for x in [-width*.39,width*.39]:
   g.ellipsoid((x,y+.03,floor+1.55),(.095,.027,.095),'black',segments=12,rings=6)
   for a in [0,math.pi/2]:g.rod((x-.12*math.cos(a),y+.055,floor+1.55-.12*math.sin(a)),(x+.12*math.cos(a),y+.055,floor+1.55+.12*math.sin(a)),.022,'steel',sides=6)
 return {'awning_projection_m':1.17,'balconies':len(walk.f)}
def build(name):
 P.reset();parts=name.split('_');style=parts[1];floors=int(parts[2][0]);narrow=name.endswith('_narrow');corner=name.endswith('_corner');w=4 if narrow else 8;d=8 if corner else 10;h=3.3+(floors-1)*3.1;g=Geometry();f=Geometry();walk=Geometry()
 brick_box(g,(0,0,h/2),(w,d,h));collision_box('shell-colonly',(0,0,h/2),(w,d,h))
 bevel(g,(0,0,.17),(w+.04,d+.04,.34),'leather',.022)
 details=facade(f,walk,w,d,floors,style);merge(g,f)
 if corner:
  merge(g,f,angle=-math.pi/2)
  side=Geometry();merge(side,walk,angle=-math.pi/2);merge(walk,side)
 if walk.f:P.mesh('balcony-colonly',walk.v,walk.f)
 # Parapets surround a usable flat rooftop. Side elevations stay plain for row placement.
 for z,projection,height in [(h-.10,.12,.25),(h+.18,.17,.16)]:
  for y in [-d/2,d/2]:bevel(g,(0,y,z),(w+projection*2,.24,height),'skin',.025)
  for x in [-w/2,w/2]:bevel(g,(x,0,z),(.24,d,height),'skin',.025)
 quad(g,[(-w/2+.15,-d/2+.15,h+.006),(w/2-.15,-d/2+.15,h+.006),(w/2-.15,d/2-.15,h+.006),(-w/2+.15,d/2-.15,h+.006)],'rubber')
 for i in range(max(6,int(w/.28))):
  x=-w/2+.18+i*(w-.36)/(max(6,int(w/.28))-1);bevel(g,(x,d/2+.06,h-.34),(.13,.28,.24),'skin',.018)
 for x in [-w/2+.16,w/2-.16]:g.rod((x,-d/2-.035,.1),(x,-d/2-.035,h-.05),.045,'steel',sides=12)
 # Compact condenser with modeled fan/guard, plus a capped vent stack.
 bevel(g,(w*.22,-d*.22,h+.48),(1.35,1.20,.92),'steel',.05)
 g.ellipsoid((w*.22,-d*.22,h+.98),(.48,.48,.04),'black',segments=24,rings=6)
 for i in range(13):
  x=-.42+i*.07;yy=math.sqrt(max(0,.45**2-x*x));g.rod((w*.22+x,-d*.22-yy,h+1.025),(w*.22+x,-d*.22+yy,h+1.025),.010,'chrome',sides=4)
 for i in range(12):box(g,(w*.22-.69,-d*.22-.5+i*.09,h+.48),(.02,.035,.68),'black')
 g.rod((-w*.25,-d*.24,h),(-w*.25,-d*.24,h+.75),.16,'steel',sides=24);g.ellipsoid((-w*.25,-d*.24,h+.79),(.24,.24,.05),'steel',segments=24,rings=6)
 marker('entrance',(-w*.32,d/2+.40,0));marker('sign',(0,d/2+.31,2.99));marker('light',(0,d/2+.67,3.37))
 if corner:marker('entrance_side',(d/2+.40,w*.32,0));marker('sign_side',(d/2+.31,0,2.99));marker('light_side',(d/2+.67,0,3.37))
 texture_stem=f'storefront_{style}_atlas';mat=P.material(name,P.OUT/'buildings',texture_stem);o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38))
 P.export('buildings',name,{'footprint_m':[w,d],'total_floors':floors,'roof_height_m':h,'style':style,'front_godot':'-Z','corner_second_front_godot':'+X' if corner else None,'snap_grid_m':1,'facade_projection_m':1.19,'cornice_projection_m':.17,'origin':'shell footprint center at ground','collision':'Closed shell including flat roof; separate balcony walking planes where present. Awnings/railings decorative, no accessible interiors.','emission':'Window atlas, raised fictional shop signs and two gooseneck fixtures; light/sign/entrance markers.','double_sided':True,'texture_stem':texture_stem,**details},texture_stem=texture_stem)
 from revise_storefronts import revise
 report=revise(P.OUT/'buildings'/(name+'.glb'))
 # Keep editable source scenes in sync with the final split-mesh GLBs.
 P.reset();bpy.ops.import_scene.gltf(filepath=str(P.OUT/'buildings'/(name+'.glb')))
 bpy.ops.wm.save_as_mainfile(filepath=str(P.SOURCE/'buildings'/(name+'.blend')))
 return report
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:];names=NAMES if args==['all'] else args
 for name in names:build(name)
