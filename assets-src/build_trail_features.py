"""Trail structures: measured game spans, source-grounded Springer portal details."""
from pathlib import Path
import sys,math,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from neighborhood_export import finish,selectable_quad
from build_civic_v2 import marker
from build_museums import merge

def main(name):
 P.reset();category='props' if name in ['trailhead_kiosk','trail_gate_bollards'] else 'landmarks';g,c=Geometry(),Geometry();mat=P.material(name,P.OUT/category,'trail_atlas');sel={};meta={'family':'trail features','lod1_target_triangles':2500,'double_sided':True,'reference_accuracy':'Authored game dimensions; not survey or engineering drawings'}
 if name.startswith('srt_truss_bridge_'):
  span=int(name.split('_')[-1][:-1]);half=span/2;steps=span//5
  # Walking deck and longitudinal steel stringers. Only deck receives collision.
  for i in range(int(span/.20)):
   x=-half+(i+.5)*.20;g.box((x,0,.12),(.192,4.2,.16),'wood',bevel=.008,bevel_segments=1)
  ids=[c.vert(v) for v in [(-half,-2.1,.20),(half,-2.1,.20),(half,2.1,.20),(-half,2.1,.20)]];c.face(ids,[c.uv_at('steel',.5,.5)]*4)
  for y in [-1.95,-.65,.65,1.95]:g.box((0,y,.08),(span,.12,.16),'dark_paint',bevel=.01,bevel_segments=1)
  for y in [-2.17,2.17]:
   for z in [.18,3.45]:g.box((0,y,z),(span,.18,.18),'dark_paint',bevel=.012,bevel_segments=2)
   for j in range(steps+1):
    x=-half+j*5;g.box((x,y,1.80),(.19,.20,3.30),'dark_paint',bevel=.012,bevel_segments=2)
    g.box((x,y,3.46),(.46,.23,.48),'dark_paint',bevel=.018,bevel_segments=1);g.box((x,y,.27),(.46,.23,.48),'dark_paint',bevel=.018,bevel_segments=1)
    for z in [.12,.34,3.32,3.56]:
     for xx in [-.15,.15]:g.rod((x+xx,y-.135,z),(x+xx,y+.135,z),.028,'steel',sides=8)
    if j<steps:
     g.rod((x,y,.27),(x+5,y,3.40),.095,'dark_paint',sides=4);g.rod((x,y,3.4),(x+5,y,.27),.065,'dark_paint',sides=4)
   # Fine lower pedestrian guards, top rail and wheel curb.
   for z in [.33,1.30]:g.box((0,y,z),(span,.075,.08),'dark_paint',bevel=.01,bevel_segments=1)
   for j in range(int(span/.25)+1):g.rod((-half+j*.25,y,.35),(-half+j*.25,y,1.26),.012,'steel',sides=6)
  for j in range(steps+1):
   x=-half+j*5;g.box((x,0,3.51),(.16,4.50,.16),'dark_paint',bevel=.012,bevel_segments=1)
   if j<steps:g.rod((x,-2.15,3.53),(x+5,2.15,3.53),.038,'steel',sides=6);g.rod((x,2.15,3.53),(x+5,-2.15,3.53),.038,'steel',sides=6)
  for x,label in [(-half,'start'),(half,'end')]:marker(label,(x,0,.20))
  meta.update(span_m=span,span_axis='X',clear_deck_width_m=4.2,deck_surface_y_m=.20,collision='deck-colonly; engine retains safe traversal bounds',representation='Original SRT-inspired through-truss bridge module; no claim of a specific surveyed bridge',lod1_target_triangles=28000 if span==60 else 11000)
 elif name=='springer_street_tunnel':
  # Flat lintel and rectangular concrete lining, as actual photograph on city plan p47.
  g.box((0,0,.08),(6.4,40,.16),'white');c.box((0,0,.08),(6.4,40,.16),'white')
  for x in [-3.2,3.2]:g.box((x,0,1.78),(.40,40,3.56),'white',bevel=.035);c.box((x,0,1.78),(.40,40,3.56),'white')
  g.box((0,0,3.57),(6.8,40,.38),'white',bevel=.035);c.box((0,0,3.57),(6.8,40,.38),'white')
  for y in [-20,20]:
   g.box((0,y,3.54),(7.1,.60,.48),'cloth',bevel=.035)
   for sign in [-1,1]:
    wing=Geometry();wing.box((sign*4.8,y,1.75),(3.3,.42,3.5),'white',bevel=.03);merge(g,wing)
    c.box((sign*4.8,y,1.75),(3.3,.42,3.5),'white')
   for z in [3.86,4.32]:g.rod((-3.5,y,z),(3.5,y,z),.026,'paint',sides=12)
   for j in range(15):g.rod((-3.5+j*.5,y,3.72),(-3.5+j*.5,y,4.36),.026,'paint',sides=10)
   g.rod((0,y,.16),(0,y,1.33),.070,'red',sides=20);c.rod((0,y,.16),(0,y,1.33),.074,'steel',sides=10)
   for z in [.45,.75,1.05]:g.rod((0,y,z),(0,y,z+.12),.073,'black',sides=20)
   marker('entrance_north' if y>0 else 'entrance_south',(0,y,.16))
  for y in range(-18,20,4):
   g.box((0,y,3.34),(.95,.22,.065),'dark_paint',bevel=.015);g.box((0,y,3.299),(.81,.15,.012),'gold',bevel=.008);marker('light_'+str(y+18),(0,y,3.20))
   for x in [-2.994,2.994]:g.box((x,y,1.7),(.004,.017,3.0),'cloth')
  # Original mural atlas projected onto sidewalls; transparent by default, switchable later.
  mural=Geometry()
  for x in [-2.995,2.995]:
   for j in range(10):
    y=-20+j*4;cell=j%12;col=cell%4;row=cell//4;u0=(col+2/1024)/4;u1=(col+1-2/1024)/4;v0=1-(row+1-2/1024)/3;v1=1-(row+2/1024)/3
    ids=[mural.vert(p) for p in [(x,y,.20),(x,y+4,.20),(x,y+4,3.15),(x,y,3.15)]];mural.face(ids,[(u0,v0),(u1,v0),(u1,v1),(u0,v1)])
  mural.object('mural',mat);sel['mural']={'atlas':'neighborhood_murals_atlas.png','default_hidden':True,'default_cell':'multiple original cells','enable':'Set material baseColorFactor alpha to1 for community art variant'}
  meta.update(length_m=40,length_axis='Z',clear_width_m=6,clear_height_m=3.19,default_appearance='Plain concrete; optional mural transparent by default',reference='https://haynie-sirrine.community/content/files/2025/04/2024-Haynie-Sirrine-Neighborhood-Plan.pdf page47 actual top photo only',reference_confirmed='Flat concrete lintel, central yellow bollard, green roadside railing; corrected by fable0095',modeled='Interior dimensions, fixture spacing and mural variant are game-authored; no interior survey',lod1_target_triangles=3500)
 elif name=='trailhead_kiosk':
  for x in [-.92,.92]:g.box((x,0,1.35),(.16,.18,2.70),'wood',bevel=.02);c.box((x,0,1.35),(.16,.18,2.70),'steel');g.box((x,0,.08),(.25,.28,.16),'steel',bevel=.015)
  g.box((0,0,1.57),(1.75,.15,1.78),'wood',bevel=.025);c.box((0,0,1.57),(1.75,.15,1.78),'steel')
  for sign in [-1,1]:
   ids=[g.vert(v) for v in [(-1.18,0,2.98),(1.18,0,2.98),(1.18,sign*.72,2.68),(-1.18,sign*.72,2.68)]];g.face(ids,[g.uv_at('dark_paint',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
  # Pitched roof authored from quads with framed eaves.
  for sign in [-1,1]:
   for j in range(12):
    x=-1.1+j*.2;g.rod((x,0,2.98),(x,sign*.72,2.68),.034,'dark_paint',sides=4)
   g.rod((-1.18,sign*.72,2.68),(1.18,sign*.72,2.68),.05,'wood',sides=4)
  selectable_quad('map_board',1.0,1.50,.083,.82,mat,(1,1),(1024,1536));sel['map_board']={'atlas':'trailhead_map.png','default_cell':0};marker('read_point',(0,1.2,0));meta.update(map='Original schematic trail orientation, not official navigation',lod1_target_triangles=1500)
 elif name=='trail_gate_bollards':
  for x in [-2.8,-.65,.65,2.8]:
   g.rod((x,0,0),(x,0,1.1),.072,'paint',sides=20);g.ellipsoid((x,0,1.1),(.072,.072,.06),'paint',segments=20,rings=8);g.rod((x,0,.85),(x,0,.96),.074,'white',sides=20);c.rod((x,0,0),(x,0,1.16),.075,'steel',sides=10);g.box((x,0,.025),(.22,.22,.05),'steel',bevel=.01)
  for sign in [-1,1]:
   for z in [.45,.85]:g.rod((sign*.73,0,z),(sign*2.73,0,z),.035,'paint',sides=12);c.rod((sign*.73,0,z),(sign*2.73,0,z),.037,'steel',sides=8)
   g.rod((sign*.73,0,.45),(sign*2.73,0,.85),.02,'paint',sides=8)
  marker('clear_passage',(0,0,0));meta.update(clear_passage_m=1.156,collision='Closed bollards and side gates; central accessible passage',lod1_target_triangles=1800)
 elif name=='adaptive_sports_pavilion':
  g.box((0,0,.10),(8.6,6.6,.20),'white',bevel=.04);c.box((0,0,.10),(8.6,6.6,.20),'white')
  for x in [-3.8,0,3.8]:
   for y in [-2.8,2.8]:
    g.box((x,y,1.62),(.20,.20,2.84),'wood',bevel=.025);c.box((x,y,1.62),(.22,.22,2.84),'steel');g.box((x,y,.29),(.29,.29,.18),'steel',bevel=.015)
    g.rod((x,y,2.4),(x+.65 if x<3 else x-.65,y,3.0),.072,'wood',sides=4)
  for y in [-2.8,2.8]:g.box((0,y,3.05),(8.2,.20,.24),'wood',bevel=.025)
  # Long metal gable roof with close ribs and open timber trusses.
  for j in range(23):
   x=-4.4+j*.4
   for sign in [-1,1]:g.rod((x,0,4.10),(x,sign*3.4,3.03),.085,'paint',sides=4)
  for sign in [-1,1]:
   vertices=[(-4.5,0,4.1),(4.5,0,4.1),(4.5,sign*3.45,3.02),(-4.5,sign*3.45,3.02)];ids=[g.vert(v) for v in vertices];g.face(ids,[g.uv_at('paint',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
  for x in [-3.8,0,3.8]:
   g.rod((x,-2.8,3),(x,2.8,3),.09,'wood',sides=4)
   for sign in [-1,1]:g.rod((x,0,4.03),(x,sign*2.8,3),.085,'wood',sides=4);g.rod((x,0,3.03),(x,0,4.0),.07,'wood',sides=4)
  for x in [-2.5,0,2.5]:
   marker('trishaw_bay_'+str(int(x+3)),(x,0,.2));g.box((x,-2.1,.24),(1.3,.04,.008),'white')
  for i,x in enumerate([-2.2,2.2]):g.box((x,0,3.38),(.75,.14,.04),'gold',bevel=.015);marker('light_'+str(i),(x,0,3.3))
  marker('accessible_entry',(0,3.3,.20));meta.update(dimensions_m=[9,6.9,4.19],lod1_target_triangles=3000,representation='Modeled open adaptive-cycling shelter; not a verified replica of the actual Commons facility',location_context='Roger C. Peace Adaptive Sports and Wellness Center,157WelbornStSuiteB101,TheCommons',reference='https://service.greenvillemed.sc.edu/need/detail/?need_id=1158741',collision='Slab and columns, unobstructed wide bays; roof above traversal')
 else:raise ValueError(name)
 g.object(name,mat);c.object('deck-colonly' if name.startswith('srt_truss') else 'structure-colonly',mat);finish(category,name,meta,'trail_atlas',sel)

if __name__=='__main__':
 for name in sys.argv[sys.argv.index('--')+1:]:main(name)
