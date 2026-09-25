"""Detailed street/trail furniture and efficient matching streetlamp LODs."""
from pathlib import Path
import sys,math,random,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_cafe import box,picnic
from build_civic_v2 import bevel,quad,marker
NAMES=['lamp_post_main_st','lamp_post_main_st_lod1','lamp_post_cobra','lamp_post_cobra_lod1']
def prop_text(g,body,where,size,region='white'):
 bpy.ops.object.text_add(location=where,rotation=(math.pi/2,0,math.pi));o=bpy.context.object;o.data.body=body;o.data.align_x='CENTER';o.data.size=size;o.data.extrude=.002;o.data.bevel_depth=0;o.data.resolution_u=3;bpy.ops.object.convert(target='MESH');start=len(g.v)
 for v in o.data.vertices:g.vert(o.matrix_world@v.co)
 for f in o.data.polygons:g.face([start+i for i in f.vertices],[g.uv_at(region,.5,.5)]*len(f.vertices))
 bpy.data.objects.remove(o,do_unlink=True)
def finish(g,col,name,meta):
 if col and col.f:P.mesh('structure-colonly',col.v,col.f)
 stem='street_prop_atlas';mat=P.material(name,P.OUT/'props',stem);o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(61 if name.endswith('_lod1') else 40))
 if name.startswith('lamp_post_cobra'):
  next(n for n in mat.node_tree.nodes if n.label=='emissive').image=bpy.data.images.load(str(P.OUT/'props/cobra_emissive.png'),check_existing=True);mat.node_tree.nodes.get('Principled BSDF').inputs['Emission Strength'].default_value=4
  meta.update(emission_texture='cobra_emissive.png',emission_strength=4,emission_kelvin_approx=5000)
 return P.export('props',name,{'texture_stem':stem,'double_sided':True,**meta},texture_stem=stem)
def main_lamp(name):
 P.reset();g=Geometry();col=Geometry();low=name.endswith('_lod1');sides=8 if low else 32
 g.rod((0,0,0),(0,0,.34),.21,'paint',sides=sides,radius2=.13)
 g.rod((0,0,.34),(0,0,4.55),.078,'paint',sides=sides,radius2=.053,segments=1 if low else 5)
 if not low:
  for i in range(16):
   a=i*math.tau/16;g.rod((.075*math.cos(a),.075*math.sin(a),.42),(.054*math.cos(a),.054*math.sin(a),4.4),.006,'paint',sides=4)
  for z,r in [(.34,.13),(.48,.082),(4.36,.068)]:g.torus((0,0,z),r,.020,'paint',segments=24,sides=6,axis='Z')
  for x in [-.12,.12]:
   for y in [-.12,.12]:g.rod((x,y,.12),(x,y,.15),.024,'chrome',sides=6)
 # Hexagonal lantern, opaque emissive dielectric panes and cast iron cage.
 g.rod((0,0,4.51),(0,0,4.61),.25,'paint',sides=6)
 g.rod((0,0,4.62),(0,0,5.15),.20,'gold',sides=6,radius2=.28)
 for i in range(6):
  a=i*math.tau/6;g.rod((.207*math.cos(a),.207*math.sin(a),4.60),(.287*math.cos(a),.287*math.sin(a),5.17),.018,'paint',sides=4 if low else 8)
 g.rod((0,0,5.16),(0,0,5.48),.32,'paint',sides=6 if low else 24,radius2=.025)
 g.ellipsoid((0,0,5.51),(.060,.060,.085),'paint',segments=8 if low else 16,rings=3 if low else 8)
 if not low:
  g.torus((0,0,5.15),.30,.018,'paint',segments=24,sides=6,axis='Z');g.torus((0,0,4.61),.24,.018,'paint',segments=24,sides=6,axis='Z')
 # Basket silhouette and bracket are retained in the distant representation.
 g.rod((0,0,3.43),(.74,0,3.43),.028,'paint',sides=4 if low else 12)
 g.rod((.70,0,3.43),(.70,0,2.90),.012,'steel',sides=4 if low else 8)
 g.rod((.70,0,2.48),(.70,0,2.76),.17,'leather',sides=8 if low else 24,radius2=.32)
 if low:g.ellipsoid((.70,0,2.82),(.41,.35,.19),'hair',segments=8,rings=3)
 else:
  g.tube([(0,0,3.1),(.24,0,3.28),(.43,0,3.42)],[.024]*3,'paint',sides=8)
  for dx,dy in [(-.25,0),(.25,0),(0,.25),(0,-.25)]:g.rod((.70,0,2.98),(.70+dx,dy,2.76),.010,'steel',sides=6)
  g.torus((.70,0,2.77),.32,.012,'steel',segments=32,sides=6,axis='Z')
  for i in range(12):
   a=i*math.tau/12;g.tube([(.70+r*math.cos(a),r*math.sin(a),z) for r,z in [(.17,2.48),(.21,2.55),(.27,2.65),(.32,2.77)]],[.008]*4,'steel',sides=6)
  rng=random.Random(573)
  for i in range(22):
   a=rng.random()*math.tau;r=.36*math.sqrt(rng.random());g.ellipsoid((.70+r*math.cos(a),r*math.sin(a),2.79+rng.uniform(-.08,.12)),(.115,.075,.09),'hair',segments=8,rings=4)
  for i in range(8):
   a=i*math.tau/8;r=.26;x=.70+r*math.cos(a);y=r*math.sin(a);z=2.88+.06*math.sin(a*3)
   for j in range(5):
    t=j*math.tau/5;g.ellipsoid((x+.040*math.cos(t),y+.040*math.sin(t),z),(.039,.029,.016),'red',segments=8,rings=4)
   g.ellipsoid((x,y,z+.016),(.017,.017,.011),'white',segments=8,rings=4)
 col.rod((0,0,0),(0,0,.35),.21,'paint',sides=8,radius2=.13);col.rod((0,0,.35),(0,0,4.55),.08,'paint',sides=8,radius2=.054)
 marker('light',(0,0,4.87));marker('basket',(.70,0,2.76))
 finish(g,col,name,{'family':'lamp_post_main_st','lod':1 if low else 0,'height_m':5.595,'light_godot_m':[0,4.87,0],'collision':'Closed base and shaft; decorative lantern/basket excluded. Identical collision in both LODs.','emission':'Warm lantern panes only; fixture light anchor retained in LOD1.'})
def cobra_lamp(name):
 P.reset();g=Geometry();col=Geometry();low=name.endswith('_lod1');sides=8 if low else 32
 box(g,(0,0,.05),(.48,.48,.10),'steel');g.rod((0,0,.10),(0,0,7.84),.145,'steel',sides=sides,radius2=.087,segments=1 if low else 5)
 points=[(0,0,7.75),(0,.05,8.50),(0,.35,8.92),(0,1.05,9.22),(0,2.05,9.23)];g.tube(points,[.091,.083,.071,.058,.045],'steel',sides=6 if low else 24)
 if low:
  box(g,(0,2.45,9.14),(.46,1.03,.20),'steel');box(g,(0,2.45,9.035),(.36,.78,.018),'gold')
 else:
  bevel(g,(0,2.45,9.14),(.46,1.03,.20),'steel',.075);bevel(g,(0,2.45,9.035),(.36,.78,.03),'black',.028)
  for x in [-.105,.105]:
   for y in [2.17,2.35,2.53,2.71]:g.ellipsoid((x,y,9.018),(.063,.068,.015),'gold',segments=12,rings=6)
  for i in range(15):box(g,(0,2.03+i*.055,9.25),(.32,.018,.040),'steel')
  for x in [-.16,.16]:
   for y in [-.16,.16]:g.rod((x,y,.10),(x,y,.155),.029,'chrome',sides=6)
  for z,r in [(.18,.145),(7.73,.09)]:g.torus((0,0,z),r,.022,'steel',segments=32,sides=6,axis='Z')
  bevel(g,(0,.143,.75),(.14,.025,.32),'dark_paint',.012)
  for z in [.65,.85]:g.ellipsoid((0,.16,z),(.012,.008,.012),'chrome',segments=8,rings=4)
 box(col,(0,0,.05),(.48,.48,.10));col.rod((0,0,.10),(0,0,7.84),.145,'steel',sides=8,radius2=.087)
 marker('light',(0,2.45,9.015))
 finish(g,col,name,{'family':'lamp_post_cobra','lod':1 if low else 0,'height_m':9.27,'light_godot_m':[0,9.015,-2.45],'collision':'Closed base and shaft only; identical in both LODs.','emission':'Downward LED lens patches; fixture marker offset in front direction -Z.'})
def bench():
 P.reset();g=Geometry();col=Geometry()
 for j in range(6):bevel(g,(0,-.28+j*.112,.49),(1.95,.098,.060),'wood',.012)
 for j in range(6):
  z=.60+j*.09;bevel(g,(0,-.35-(z-.6)*.15,z),(1.95,.065,.075),'wood',.01)
 for x in [-.73,.73]:
  for y in [-.24,.24]:
   bevel(g,(x,y,.025),(.22,.18,.05),'paint',.008);g.tube([(x,y,.04),(x,y*.9,.24),(x,y*.65,.44)],[.055,.042,.048],'paint',sides=16)
   for dx in [-.06,.06]:g.rod((x+dx,y,.05),(x+dx,y,.075),.012,'chrome',sides=8)
  g.rod((x,-.30,.43),(x,.30,.43),.049,'paint',sides=16)
  g.rod((x,-.30,.45),(x,-.43,1.12),.038,'paint',sides=16)
  g.tube([(x,.28,.48),(x,.28,.68),(x,.19,.74),(x,-.24,.76),(x,-.38,.85)],[.029]*5,'paint',sides=12)
  for z in [.62,.88,1.06]:g.ellipsoid((x,-.44,z),(.013,.008,.013),'chrome',segments=12,rings=6)
 g.rod((-.76,0,.30),(.76,0,.30),.027,'paint',sides=12)
 box(col,(0,0,.26),(1.97,.65,.52));box(col,(0,-.38,.81),(1.97,.18,.62))
 for i,x in enumerate([-.48,.48]):marker(f'seat_{i}',(x,0,.53))
 marker('interact',(0,1.0,0));finish(g,col,'bench',{'footprint_m':[2,.82],'seats':2,'collision':'Coarse seat/back solids; decorative legs/arms included in silhouette only.'})
def bike_rack():
 P.reset();g=Geometry();col=Geometry();pts=[(-.38,0,.03),(-.38,0,.59)]+[(.38*math.cos(math.pi-i*math.pi/24),0,.59+.38*math.sin(math.pi-i*math.pi/24)) for i in range(1,25)]+[(.38,0,.03)]
 g.tube(pts,[.041]*len(pts),'paint',sides=32);col.tube(pts,[.046]*len(pts),'paint',sides=8)
 for x in [-.38,.38]:
  bevel(g,(x,0,.02),(.18,.22,.04),'steel',.009);box(col,(x,0,.02),(.18,.22,.04))
  for y in [-.07,.07]:g.rod((x,y,.04),(x,y,.056),.014,'chrome',sides=8)
 marker('bike_left',(-.32,.72,0));marker('bike_right',(.32,-.72,0));finish(g,col,'bike_rack',{'footprint_m':[.94,.22],'collision':'Low-sided closed tube matching the open inverted-U silhouette.'})
def picnic_table():
 P.reset();g=Geometry();col=Geometry();picnic(g,0,0)
 for x in [-.75,.75]:
  for y in [-.69,.69]:bevel(g,(x,y,.015),(.18,.15,.03),'steel',.006)
 box(col,(0,0,.416),(2.25,1.73,.832));marker('table_top',(0,0,.832))
 for name,y in [('seat_front',.73),('seat_back',-.73)]:
  marker(name,(0,y,.49))
  if y>0:bpy.data.objects[name].rotation_euler.z=math.pi
 finish(g,col,'picnic_table',{'footprint_m':[2.25,1.73],'collision':'Single coarse whole-furniture box. Seat markers face inward; tabletop marker at0.832m.'})
def rabbit_emblem(g,x,y,z,scale=1):
 g.ellipsoid((x+.035*scale,y,z),(.105*scale,.016*scale,.065*scale),'white',segments=16,rings=8)
 g.ellipsoid((x-.067*scale,y+.005,z+.06*scale),(.048*scale,.018*scale,.049*scale),'white',segments=12,rings=6)
 for dx in [-.085,-.048]:g.ellipsoid((x+dx*scale,y,z+.13*scale),(.017*scale,.014*scale,.072*scale),'white',segments=12,rings=6)
 g.ellipsoid((x+.13*scale,y,z+.025*scale),(.034*scale,.014*scale,.034*scale),'white',segments=12,rings=6)
def trail_sign(name):
 P.reset();g=Geometry();col=Geometry();mile=name=='mile_marker';h=1.5 if mile else 2.15;w=.54 if mile else 1.08;boardh=.86 if mile else .79;z=h-.36
 bevel(g,(0,0,h/2),(.13,.13,h),'wood',.012);bevel(g,(0,.055,z),(w,.09,boardh),'paint',.025)
 box(col,(0,0,h/2),(.14,.14,h));box(col,(0,.055,z),(w,.11,boardh))
 for x in [-w/2+.055,w/2-.055]:
  for zz in [z-boardh/2+.055,z+boardh/2-.055]:g.ellipsoid((x,.113,zz),(.011,.008,.011),'chrome',segments=12,rings=6)
 if mile:
  prop_text(g,'SWAMP',(0,.11,z+.25),.070);prop_text(g,'RABBIT',(0,.11,z+.14),.070);prop_text(g,'MILE',(0,.11,z-.015),.105);marker('mile_number',(0,.119,z-.23));rabbit_emblem(g,0,.075,.47,.60)
 else:
  prop_text(g,'SWAMP RABBIT',(0,.11,z+.20),.088);prop_text(g,'TRAIL',(0,.11,z+.035),.13);rabbit_emblem(g,0,.112,z-.21,.85)
 marker('front',(0,.18,z));finish(g,col,name,{'footprint_m':[w,.14],'collision':'Closed post/panel.','display':'Mile number deliberately blank; engine attaches actual route distance at mile_number.' if mile else 'Raised trail name and original geometric rabbit emblem.'})
def trail_counter():
 P.reset();g=Geometry();col=Geometry();bevel(g,(0,0,.91),(.48,.32,1.82),'wood',.025)
 bevel(g,(0,.18,1.35),(.42,.11,.71),'paint',.018);box(g,(0,.243,1.34),(.335,.020,.49),'glass')
 prop_text(g,'TRAIL',(0,.245,1.69),.073);prop_text(g,'COUNT',(0,.245,1.59),.073)
 prop_text(g,'SWAMP RABBIT',(0,.171,.56),.035);rabbit_emblem(g,0,.18,.35,.70)
 # Sloped photovoltaic cap, raised rim and individual dark cells.
 from build_house_kit import slab
 ps=[(-.34,-.32,1.99),(.34,-.32,1.99),(.34,.32,1.85),(-.34,.32,1.85)];slab(g,ps,.05,'steel')
 for ix in range(4):
  for iy in range(4):
   x=-.30+ix*.155;y=-.28+iy*.145;z=1.99-(y+.32)*.14/.64+.008;quad(g,[(x,y,z),(x+.14,y,z),(x+.14,y+.13,z-.13*.14/.64),(x,y+.13,z-.13*.14/.64)],'pants')
 for x in [-.17,.17]:
  for z in [.08,1.76]:g.ellipsoid((x,.168,z),(.017,.010,.017),'chrome',segments=12,rings=6)
 box(col,(0,0,.91),(.48,.34,1.82));marker('display',(0,.262,1.34));marker('interact',(0,.70,0))
 finish(g,col,'trail_counter',{'footprint_m':[.68,.64],'display_size_m':[.335,.49],'display':'Blank screen; runtime counters supplied by engine, no synthetic totals. Display marker faces Godot-Z.','collision':'Closed main post.'})
def food_truck():
 from build_house_kit import slab
 from build_museums import merge
 P.reset();g=Geometry();col=Geometry();bevel(g,(0,-.60,1.79),(2.20,4.8,2.45),'paint',.055)
 bevel(g,(0,2.1,1.02),(2.18,1.8,.90),'paint',.05)
 start=len(g.v)
 for z,yf in [(1.47,3.0),(2.50,2.55)]:
  for x,y in [(-1.09,1.2),(1.09,1.2),(1.09,yf),(-1.09,yf)]:g.vert((x,y,z))
 for f in [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]:g.face([start+i for i in f],[g.uv_at('paint',.5,.5)]*4)
 quad(g,[(-.94,2.96,1.61),(.94,2.96,1.61),(.94,2.61,2.36),(-.94,2.61,2.36)],'glass')
 g.rod((0,2.968,1.59),(0,2.618,2.38),.018,'black',sides=6)
 for side in [-1,1]:
  quad(g,[(side*1.108,1.38,1.63),(side*1.108,2.76,1.63),(side*1.108,2.48,2.34),(side*1.108,1.38,2.34)],'glass')
  box(g,(side*1.11,2.08,1.09),(.03,1.3,.68),'dark_paint');bevel(g,(side*1.14,1.56,1.45),(.035,.18,.05),'chrome',.009)
  g.rod((side*1.08,2.26,1.83),(side*1.35,2.26,1.86),.027,'black',sides=8);bevel(g,(side*1.38,2.26,1.87),(.10,.25,.32),'black',.04)
  for y in [-1.95,1.95]:
   c=(side*1.05,y,.445);g.torus(c,.35,.095,'rubber',segments=40,sides=10,axis='X');g.rod((side*1.12,y,.445),(side*1.18,y,.445),.235,'steel',sides=24)
   for i in range(6):
    a=i*math.tau/6;g.rod((side*1.181,y+.13*math.cos(a),.445+.13*math.sin(a)),(side*1.198,y+.13*math.cos(a),.445+.13*math.sin(a)),.021,'chrome',sides=6)
  for z in [.58,2.88]:box(g,(side*1.115,-.60,z),(.035,4.58,.045),'chrome')
 for x in [-.75,.75]:
  g.ellipsoid((x,3.02,1.08),(.14,.04,.095),'gold',segments=16,rings=8);bevel(g,(x,-3.035,.9),(.15,.04,.29),'red',.018)
 bevel(g,(0,3.045,.61),(2.16,.16,.16),'steel',.035)
 for i in range(12):box(g,(-.47+i*.085,3.032,.91),(.035,.04,.28),'black')
 # Open-looking service recess, shelf and raised hatch on the passenger side.
 bevel(g,(1.13,-.55,1.99),(.10,2.6,1.10),'black',.025);box(g,(1.194,-.55,1.95),(.025,2.40,.78),'glass')
 bevel(g,(1.46,-.55,1.35),(.73,2.8,.10),'steel',.025)
 ps=[(1.19,-1.97,2.60),(1.19,.87,2.60),(2.02,.87,2.36),(2.02,-1.97,2.36)];slab(g,ps,.045,'paint')
 for y in [-1.83,.73]:g.rod((1.20,y,1.78),(1.95,y,2.34),.018,'chrome',sides=8)
 box(g,(1.90,-.55,2.33),(.04,2.35,.025),'gold')
 label=Geometry();prop_text(label,'RIVER BITES',(0,.01,2.74),.235);merge(g,label,(1.135,-.55,0),-math.pi/2)
 for x in [-.5,.5]:
  bevel(g,(x,-1.75,3.14),(.55,.75,.25),'steel',.025)
  for j in range(7):box(g,(x-.23+j*.075,-1.36,3.14),(.025,.025,.16),'black')
 box(col,(0,0,1.515),(2.25,6.10,3.03));marker('service',(2.3,-.55,0));marker('counter',(1.65,-.55,1.40));marker('light',(1.8,-.55,2.35))
 finish(g,col,'food_truck',{'footprint_m':[2.25,6.10],'service_projection_m':.90,'collision':'Coarse closed truck body; shelf/hatch visual. Static prop, wheels not animated.','sign':'Fictional RIVER BITES food business.'})
def market_tent():
 from build_house_kit import slab
 P.reset();g=Geometry();col=Geometry()
 for x in [-1.42,1.42]:
  for y in [-1.42,1.42]:
   bevel(g,(x,y,.025),(.24,.24,.05),'steel',.014);g.rod((x,y,.05),(x,y,2.45),.038,'steel',sides=24);col.rod((x,y,0),(x,y,2.45),.055,'steel',sides=8)
   box(g,(x,y,1.45),(.095,.095,.12),'black')
 for side in range(4):
  a=side*math.pi/2;ps=[(-1.55,-1.55),(1.55,-1.55)];edge=[(x*math.cos(a)-y*math.sin(a),x*math.sin(a)+y*math.cos(a)) for x,y in ps]
  for j in range(12):
   t0=j/12;t1=(j+1)/12;ends=[(edge[0][0]*(1-t)+edge[1][0]*t,edge[0][1]*(1-t)+edge[1][1]*t,2.40-.085*math.sin(math.pi*t)) for t in [t0,t1]]
   slab(g,[(0,0,3.18),*ends],.018,'cloth')
   p,q=ends;quad(g,[p,q,(q[0],q[1],q[2]-.23),(p[0],p[1],p[2]-.23)],'white')
  p,q=edge;g.rod((p[0]*.92,p[1]*.92,2.33),(q[0]*.92,q[1]*.92,2.33),.026,'steel',sides=8)
  g.rod((p[0]*.92,p[1]*.92,2.33),(0,0,3.11),.028,'steel',sides=8)
 # Folding table and simple wooden produce crates under the canopy.
 bevel(g,(0,-.85,.84),(2.4,.70,.08),'wood',.018);box(col,(0,-.85,.42),(2.4,.70,.84))
 for x in [-.95,.95]:
  for sign in [-1,1]:g.rod((x,-.85+sign*.25,.04),(x,-.85-sign*.25,.80),.025,'steel',sides=8)
 for x in [-.72,0,.72]:
  for j in range(3):
   box(g,(x,-.85,.90+j*.075),(.55,.45,.035),'wood')
   for dx in [-.26,.26]:box(g,(x+dx,-.85,.98),(.035,.48,.22),'wood')
 prop_text(g,'REEDY GROWERS',(0,1.556,2.15),.115,'paint')
 marker('service',(0,2.05,0));marker('counter',(0,-.45,.88));finish(g,col,'market_tent',{'footprint_m':[3.10,3.10],'collision':'Four closed legs plus table in one collider; open aisle and canopy overhead.','sign':'Fictional REEDY GROWERS market stall.'})
def bcycle_station():
 P.reset();g=Geometry();col=Geometry();bevel(g,(-.35,.475,.04),(6.65,.35,.08),'skin',.02);box(col,(-.35,.475,.04),(6.65,.35,.08))
 for i,x in enumerate([-2,-1,0,1,2]):
  bevel(g,(x+.28,.15,.04),(.25,.66,.08),'skin',.012);box(col,(x+.28,.15,.04),(.25,.66,.08))
  bevel(g,(x+.28,0,.37),(.20,.36,.58),'paint',.045);box(col,(x+.28,0,.37),(.20,.36,.58))
  bevel(g,(x+.1,0,.70),(.45,.28,.13),'black',.025);g.ellipsoid((x+.3,.195,.48),(.027,.012,.027),'white',segments=12,rings=6)
  for y in [-.13,.13]:g.rod((x+.28,y,.66),(x+.28,y,.73),.017,'chrome',sides=8)
  marker(f'dock_{i}',(x,-.72,0))
 bevel(g,(-3.17,.10,.04),(.62,.62,.08),'skin',.02);box(col,(-3.17,.10,.04),(.62,.62,.08))
 bevel(g,(-3.17,.10,.90),(.48,.35,1.64),'paint',.045);box(col,(-3.17,.10,.90),(.48,.35,1.64))
 bevel(g,(-3.17,.29,1.33),(.39,.045,.54),'black',.02);box(g,(-3.17,.318,1.34),(.31,.015,.41),'glass')
 prop_text(g,'B CYCLE',(-3.17,.29,1.64),.076);prop_text(g,'RIDE THE TRAIL',(-3.17,.29,.87),.032)
 rabbit_emblem(g,-3.17,.29,.64,.70);marker('display',(-3.17,.337,1.34));marker('interact',(-3.17,.90,0))
 finish(g,col,'bcycle_station',{'footprint_m':[6.65,.86],'dock_count':5,'dock_contract':'Place bcycle_bike origin at dock_N with matching rotation; frontwheel centre lies0.72m toward localfront, atdockrail. DockY=0keepsboth tires grounded; baseplates avoid the tire corridor.','display_size_m':[.31,.41],'collision':'Rear plinth, offset baseplates, five posts and kiosk; wheel slots stay open.'})
def bcycle_bike():
 P.reset();g=Geometry();col=Geometry()
 for y in [-.72,.72]:
  g.torus((0,y,.34),.29,.050,'rubber',segments=40,sides=8,axis='X');g.torus((0,y,.34),.245,.016,'chrome',segments=40,sides=6,axis='X');g.rod((-.07,y,.34),(.07,y,.34),.040,'steel',sides=16)
  for i in range(24):
   a=i*math.tau/24
   for side in [-1,1]:g.rod((side*.055,y,.34),(0,y+.235*math.cos(a),.34+.235*math.sin(a)),.0035,'chrome',sides=4)
  # Partial steel fender follows the top of each wheel.
  pts=[(0,y+.354*math.cos(a),.34+.354*math.sin(a)) for a in [math.pi*j/20 for j in range(21)]];g.tube(pts,[(.036,.012)]*len(pts),'white',sides=6)
 rear=(0,-.72,.34);crank=(0,-.05,.34);seat=(0,-.26,.83);head=(0,.48,.78);front=(0,.72,.34)
 for a,b in [(rear,seat),(rear,crank),(crank,seat),(seat,(0,.0,.51)),((0,.0,.51),head),(crank,(0,.26,.39)),((0,.26,.39),head),(head,front)]:g.rod(a,b,.028,'white',sides=16)
 g.rod(seat,(0,-.29,.99),.018,'chrome',sides=12);bevel(g,(0,-.31,1.0),(.24,.28,.075),'black',.035)
 g.rod(head,(0,.41,1.07),.019,'chrome',sides=12);g.tube([(-.31,.48,1.08),(-.23,.35,1.09),(.23,.35,1.09),(.31,.48,1.08)],[.019]*4,'chrome',sides=12)
 for x in [-.31,.31]:g.rod((x,.44,1.08),(x,.56,1.08),.026,'black',sides=12)
 g.rod((-.11,-.05,.34),(.11,-.05,.34),.039,'steel',sides=16)
 for side in [-1,1]:
  g.rod((side*.11,-.05,.34),(side*.11,-.05+side*.13,.29),.014,'chrome',sides=8);box(g,(side*.17,-.05+side*.13,.29),(.16,.09,.04),'black')
 # Front utility basket: open wire floor/sides instead of a solid cube.
 for z in [.92,1.18]:
  for a,b in [((-.23,.45,z),(.23,.45,z)),((.23,.45,z),(.23,.82,z)),((.23,.82,z),(-.23,.82,z)),((-.23,.82,z),(-.23,.45,z))]:g.rod(a,b,.012,'paint',sides=6)
 for x in [-.22+i*.055 for i in range(9)]:
  g.rod((x,.46,.92),(x,.81,.92),.006,'paint',sides=4)
  for y in [.45,.82]:g.rod((x,y,.92),(x,y,1.18),.006,'paint',sides=4)
 for y in [.46+i*.058 for i in range(7)]:
  for x in [-.23,.23]:g.rod((x,y,.92),(x,y,1.18),.006,'paint',sides=4)
 box(col,(0,0,.59),(.66,2.12,1.18));marker('dock_mount',(0,.72,.34));marker('saddle',(0,-.31,1.04));marker('wheel_front',(0,.72,.34));marker('wheel_rear',(0,-.72,.34))
 finish(g,col,'bcycle_bike',{'footprint_m':[.66,2.12],'collision':'Single coarse display-bike envelope. Static prop; use accepted rideable bike for simulation.','dock_contract':'Frontwheel0.72m towardlocalfront; placeoriginatstationdock_N.','emission':'None on bike geometry; shared atlas emission regions unused.'})
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:]
 for name in NAMES if args==['lamps'] else args:
  if name.startswith('lamp_post_main_st'):main_lamp(name)
  elif name.startswith('lamp_post_cobra'):cobra_lamp(name)
  elif name=='bench':bench()
  elif name=='bike_rack':bike_rack()
  elif name=='picnic_table':picnic_table()
  elif name in ['trail_sign','mile_marker']:trail_sign(name)
  elif name=='trail_counter':trail_counter()
  elif name=='food_truck':food_truck()
  elif name=='market_tent':market_tent()
  elif name=='bcycle_station':bcycle_station()
  elif name=='bcycle_bike':bcycle_bike()
  else:raise ValueError(name)
