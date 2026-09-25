"""Pushable stroller and a two-seat restaurant bistro set."""
from pathlib import Path
import sys,math,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry
from build_civic_v2 import marker
from build_museums import merge
from neighborhood_export import finish

def main(name):
 P.reset();g,c=Geometry(),Geometry();mat=P.material(name,P.OUT/'props','street_prop_atlas');meta={'family':'life additions','double_sided':True,'lod1_target_triangles':1800}
 if name=='stroller':
  for x in [-.28,.28]:
   for y in [-.36,.35]:
    g.torus((x,y,.105),.079,.026,'rubber',segments=24,sides=8);g.rod((x-.033,y,.105),(x+.033,y,.105),.062,'steel',sides=16)
    for j in range(5):
     a=j*math.tau/5;g.rod((x+.037,y,.105),(x+.037,y+.059*math.sin(a),.105+.059*math.cos(a)),.006,'chrome',sides=6)
   g.rod((x,-.36,.13),(x,.20,.71),.018,'steel',sides=12);g.rod((x,.35,.13),(x,-.32,.77),.018,'steel',sides=12);g.rod((x,-.32,.77),(x,-.51,1.05),.018,'steel',sides=12);c.rod((x,-.36,.13),(x,.20,.71),.021,'steel',sides=6)
  g.rod((-.28,-.51,1.05),(.28,-.51,1.05),.025,'rubber',sides=14);marker('push_handle',(0,-.51,1.05));marker('child_seat',(0,.03,.49))
  g.box((0,.05,.43),(.49,.47,.085),'cloth',bevel=.038);g.box((0,-.20,.66),(.48,.08,.45),'cloth',bevel=.035);g.box((0,.27,.31),(.44,.22,.04),'rubber',bevel=.02)
  c.box((0,.02,.53),(.51,.52,.30),'steel');g.box((0,-.01,.235),(.46,.51,.085),'dark_paint',bevel=.025)
  # Canopy is a modeled fabric arc with exposed ribs and a scalloped front valance.
  rows=[]
  for x in [-.30,.30]:
   row=[]
   for j in range(17):
    a=-.2+j/16*1.95;row.append(g.vert((x,-.18+.30*math.sin(a),.80+.30*math.cos(a))))
   rows.append(row)
  for j in range(16):g.face((rows[0][j],rows[1][j],rows[1][j+1],rows[0][j+1]),[g.uv_at('cloth',u,v) for u,v in [(0,j/16),(1,j/16),(1,(j+1)/16),(0,(j+1)/16)]])
  for j in [0,6,12,16]:
   a=-.2+j/16*1.95;g.rod((-.30,-.18+.30*math.sin(a),.80+.30*math.cos(a)),(.30,-.18+.30*math.sin(a),.80+.30*math.cos(a)),.006,'steel',sides=6)
  for x in [-.13,.13]:g.box((x,-.148,.63),(.037,.025,.29),'rubber',bevel=.009)
  g.box((0,.11,.51),(.053,.04,.038),'steel',bevel=.008);g.rod((-.29,.17,.64),(.29,.17,.64),.018,'rubber',sides=12)
  meta.update(dimensions_m=[.65,.99,1.1],collision='Seat/frame closed volumes; runtime push controller can replace collision',push_handle_godot_m=[0,1.05,.51])
 elif name=='patio_table_set':
  g.rod((0,0,.705),(0,0,.745),.39,'wood',sides=48);g.rod((0,0,.06),(0,0,.70),.032,'steel',sides=16);c.rod((0,0,.70),(0,0,.75),.39,'steel',sides=24);c.rod((0,0,.02),(0,0,.71),.04,'steel',sides=8)
  for k in range(4):
   a=k*math.pi/2;g.rod((0,0,.07),(.30*math.cos(a),.30*math.sin(a),.025),.016,'steel',sides=10)
  for idx,x in enumerate([-.86,.86]):
   q,qc=Geometry(),Geometry()
   for xx in [-.205,.205]:
    for y in [-.19,.19]:q.rod((xx,y,0),(xx,y,.45),.014,'steel',sides=10);qc.rod((xx,y,0),(xx,y,.45),.016,'steel',sides=6)
    q.tube([(xx,-.19,.03),(xx,-.21,.48),(xx,-.30,.92)],[.014]*3,'steel',sides=10)
   for y in [-.17,-.085,0,.085,.17]:q.box((0,y,.46),(.43,.072,.027),'wood',bevel=.006)
   for j in range(5):q.box((0,-.24-j*.012,.58+j*.07),(.43,.035,.056),'wood',bevel=.006)
   qc.box((0,0,.45),(.44,.43,.04),'steel');qc.box((0,-.275,.73),(.44,.07,.38),'steel');angle=-math.pi/2 if x<0 else math.pi/2;merge(g,q,(x,0,0),angle);merge(c,qc,(x,0,0),angle);marker('seat_'+str(idx+1),(x,0,.48));bpy.data.objects['seat_'+str(idx+1)].rotation_euler.z=angle
  marker('tabletop',(0,0,.75));meta.update(dimensions_m=[2.20,.80,.94],seat_height_m=.48,collision='Closed table top/pedestal and chair seats/backs/legs')
 else:raise ValueError(name)
 g.object(name,mat);c.object('structure-colonly',mat);finish('props',name,meta,'street_prop_atlas')
if __name__=='__main__':
 for name in sys.argv[sys.argv.index('--')+1:]:main(name)
