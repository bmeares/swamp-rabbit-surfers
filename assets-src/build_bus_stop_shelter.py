"""Original Greenlink-branded shelter with open front, bench and transparent wind screens."""
from pathlib import Path
import sys,math,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry
from neighborhood_export import finish,selectable_quad
from build_civic_v2 import marker
P.reset();g,c=Geometry(),Geometry();mat=P.material('bus_stop_shelter',P.OUT/'props','street_prop_atlas')
for x in [-1.85,1.85]:
 for y in [-.65,.65]:
  g.box((x,y,1.2),(.075,.075,2.4),'dark_paint',bevel=.012);c.box((x,y,1.2),(.075,.075,2.4),'steel');g.box((x,y,.025),(.20,.20,.05),'steel',bevel=.02)
# Shallow arched roof, extruded to a thin closed shell.
rows=[]
for y in [-.92,.92]:
 row=[]
 for k in range(25):
  x=-2.15+4.30*k/24;z=2.43+.29*(1-(x/2.15)**2);row.append(g.vert((x,y,z)))
 rows.append(row)
for k in range(24):g.face((rows[0][k],rows[1][k],rows[1][k+1],rows[0][k+1]),[g.uv_at('cloth',u,v) for u,v in [(k/24,0),(k/24,1),((k+1)/24,1),((k+1)/24,0)]])
for y in [-.92,.92]:
 points=[(-2.15+4.3*k/24,y,2.43+.29*(1-((-2.15+4.3*k/24)/2.15)**2)) for k in range(25)];g.tube(points,[.037]*25,'dark_paint',sides=8)
for x in [-1.85,0,1.85]:g.rod((x,-.92,2.43+.29*(1-(x/2.15)**2)),(x,.92,2.43+.29*(1-(x/2.15)**2)),.03,'steel',sides=8)
c.box((0,0,2.55),(4.3,1.84,.30),'steel')
for x in [-1.85,1.85]:
 for z in [.35,2.18]:g.rod((x,-.65,z),(x,.65,z),.018,'steel',sides=8)
for z in [.35,2.18]:g.rod((-1.85,-.65,z),(1.85,-.65,z),.018,'steel',sides=8)
# Rear bench, leaving clear wheelchair space at the right end.
for x in [-1.30,.15]:g.box((x,-.39,.24),(.075,.39,.48),'steel',bevel=.015);c.box((x,-.39,.24),(.08,.4,.48),'steel')
for y in [-.55,-.43,-.31,-.19]:g.box((-.58,y,.49),(2.0,.10,.04),'wood',bevel=.01)
for z in [.67,.81,.95]:g.box((-.58,-.62,z),(2.,.045,.10),'wood',bevel=.008)
c.box((-.58,-.36,.47),(2,.48,.07),'steel');c.box((-.58,-.62,.80),(2,.06,.4),'steel')
for x in [-1.45,.30]:g.rod((x,-.56,.55),(x,-.56,.74),.014,'steel',sides=8);g.rod((x,-.56,.74),(x,-.20,.74),.014,'steel',sides=8)
g.box((0,.67,2.23),(2.8,.075,.31),'cloth',bevel=.02);g.box((1.42,-.60,1.48),(.52,.10,.81),'steel',bevel=.02)
g.box((0,0,2.47),(.55,.12,.035),'gold',bevel=.012)
selection={}
for name,ps in [('glass_back',[(-1.80,-.65,.39),(1.80,-.65,.39),(1.80,-.65,2.14),(-1.80,-.65,2.14)]),('glass_left',[(-1.85,-.61,.39),(-1.85,.61,.39),(-1.85,.61,2.14),(-1.85,-.61,2.14)]),('glass_right',[(1.85,-.61,.39),(1.85,.61,.39),(1.85,.61,2.14),(1.85,-.61,2.14)])]:
 o=P.mesh(name,ps,[(0,1,2,3)],[[(0,0),(1,0),(1,1),(0,1)]]);o.data.materials.append(mat);selection[name]={'atlas':'shelter_glass.png','alpha':True}
c.box((0,-.65,1.25),(3.7,.04,1.9),'steel')
for x in [-1.85,1.85]:c.box((x,0,1.25),(.04,1.3,1.9),'steel')
selectable_quad('sign',2.69,.25,.713,2.105,mat,(1,1),(2048,256));selection['sign']={'atlas':'greenlink_shelter_sign.png','default_cell':0}
o=selectable_quad('map_board',.43,.69,-.54,1.135,mat,(1,1),(512,768));o.location.x=1.42;selection['map_board']={'atlas':'greenlink_information_board.png','default_cell':0}
for name,p in [('light',(0,0,2.40)),('board_point',(0,1.15,0)),('wheelchair_space',(1.16,0,0)),('seat_1',(-1.12,-.35,.51)),('seat_2',(-.51,-.35,.51)),('seat_3',(.08,-.35,.51))]:marker(name,p)
g.object('shelter',mat);c.object('structure-colonly',mat);finish('props','bus_stop_shelter',{'family':'ambient vehicles group2','dimensions_m':[4.3,1.84,2.72],'collision':'Closed posts, bench and wind screens; front open','double_sided':True,'light_type_hint':'omni','lod1_target_triangles':1800,'branding':'Original Greenlink text sign and information board; not an official route map or fleet shelter CAD','reference':'https://www.greenvillesc.gov/rider-information'},'street_prop_atlas',selection)
