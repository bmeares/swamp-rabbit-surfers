"""Brick townhouse rows and mixed use, with individually selectable doors/signs."""
from pathlib import Path
import sys,math,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry
from build_cafe import box
from build_civic_v2 import brick_box,bevel,quad,marker
from build_house_kit import walk_quad
from build_museums import merge
from neighborhood_export import finish,selectable_quad

def sash(g,x,y,z,w=1.2,h=1.9):
 box(g,(x,y,z),(w+.15,.13,h+.17),'black');quad(g,[(x-w/2,y+.075,z-h/2),(x+w/2,y+.075,z-h/2),(x+w/2,y+.075,z+h/2),(x-w/2,y+.075,z+h/2)],'glass')
 for dx in [-w/2,0,w/2]:box(g,(x+dx,y+.12,z),(.06,.09,h+.12),'white')
 for dz in [-h/2,0,h/2]:box(g,(x,y+.12,z+dz),(w+.15,.09,.06),'white')
 box(g,(x,y+.13,z-h/2-.13),(w+.40,.30,.18),'skin');box(g,(x,y+.08,z+h/2+.16),(w+.28,.20,.17),'skin')
def stoop(g,walk,x,y):
 brick_box(g,(x,y+.5,.21),(1.9,1,.42));walk_quad(walk,x-.95,x+.95,y,y+1,.45)
 for i in range(3):
  h=.45-i*.15;box(g,(x,y+1.2+i*.4,h/2),(1.9,.4,h),'skin');walk_quad(walk,x-.95,x+.95,y+1+i*.4,y+1.4+i*.4,h)
 for side in [-1,1]:
  xx=x+side*.93
  for yy in [y+.25,y+.95]:g.rod((xx,yy,.45),(xx,yy,1.40),.026,'steel',sides=6)
  g.rod((xx,y+.18,1.42),(xx,y+1.05,1.42),.028,'steel',sides=6);g.rod((xx,y+1.05,1.42),(xx,y+2.10,.99),.028,'steel',sides=6)
  for j in range(5):
   yy=y+.22+j*.18;g.rod((xx,yy,.47),(xx,yy,1.40),.012,'steel',sides=4)
def row(units):
 P.reset();name=f'townhouse_row_{units}';w=6*units;d=12;h=9.8;g,bc,walk=Geometry(),Geometry(),Geometry();brick_box(g,(0,0,h/2),(w,d,h));box(bc,(0,0,h/2),(w,d,h));stem='mill_brick_atlas';mat=P.material(name,P.OUT/'buildings',stem);entries=[]
 for i in range(units):
  cx=-w/2+3+i*6;entryx=cx-1.3;entries.append(entryx)
  for floor in range(3):
   for dx in [-1.3,1.3]:
    if floor==0 and dx<0:continue
    sash(g,cx+dx,d/2+.075,2.05+floor*3.15,1.15,1.9)
  rear=Geometry()
  for floor in range(3):
   for dx in [-1.3,1.3]:sash(rear,-cx+dx,d/2+.075,2.05+floor*3.15,1.15,1.9)
  merge(g,rear,angle=math.pi);stoop(g,walk,entryx,d/2)
  # Door leaf/panels are isolated for per-unit shader instances and a shared mask.
  door=Geometry();bevel(door,(entryx,d/2+.16,1.61),(1.10,.15,2.30),'cloth',.02)
  for z in [.95,1.55,2.18]:bevel(door,(entryx,d/2+.25,z),(.82,.05,.44),'cloth',.012)
  door.object(f'door_{i+1}',mat)
  for dx in [-.66,.66]:bevel(g,(entryx+dx,d/2+.14,1.66),(.16,.28,2.50),'skin',.015)
  box(g,(entryx,d/2+.14,2.95),(1.57,.36,.22),'skin');sash(g,entryx,d/2+.10,3.25,1.12,.34);g.ellipsoid((entryx+.36,d/2+.30,1.51),(.03,.04,.03),'chrome',segments=10,rings=5)
  # Cornice rhythm and parapet caps divide each 6m property without gaps.
  for z,width,dep in [(9.45,6.02,.20),(9.75,6.10,.33),(10.01,6.15,.42)]:box(g,(cx,d/2+.07,z),(width,dep,.14),'skin')
  brick_box(g,(cx,d/2,9.93),(6,.30,.32));box(g,(cx,0,h+.04),(6,d,.10),'rubber')
  for xx in [cx-2.9,cx+2.9]:brick_box(g,(xx,d/2+.025,h/2),(.20,.10,h));g.rod((xx,-d/2+.10,.05),(xx,-d/2+.10,h),.045,'steel',sides=8)
  for dx in [-2.7+j*.3 for j in range(19)]:box(g,(cx+dx,d/2+.13,9.54),(.11,.22,.19),'skin')
  suff='' if i==0 else '_'+str(i+1);marker('entrance'+suff,(entryx,d/2+.45,.45));marker('stairs_entry'+suff,(entryx,d/2+2.2,0));marker('light'+suff,(entryx-.90,d/2+.5,2.75));g.ellipsoid((entryx-.90,d/2+.33,2.75),(.06,.06,.12),'gold',segments=12,rings=6)
 for side in [-1,1]:
  face=Geometry()
  for floor in range(3):
   for x in [-3,0,3]:sash(face,x,w/2+.075,2.05+floor*3.15,1.1,1.9)
  merge(g,face,angle=side*math.pi/2)
 P.mesh('shell-colonly',bc.v,bc.f);P.mesh('porch-colonly',walk.v,walk.f);o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));finish('buildings',name,{'footprint_m':[w,d],'total_floors':3,'unit_count':units,'unit_width_m':6,'entrance_x_m':entries,'entrance_height_m':.45,'stairs_projection_m':2.2,'double_sided':True,'neighborhood_group':6,'lod1_target_triangles':4500 if units==3 else 6000,'door_color_mask':{'file':'townhouse_door_mask.png','channel':'R','linear':True,'meshes':[f'door_{i+1}' for i in range(units)],'formula':'albedo = mix(base_albedo, selected_color * base_albedo / default_color, mask.r); assign independent material per door mesh','default_color_srgb':[33/255,70/255,60/255]},'auxiliary_textures':{'door_color_mask':'townhouse_door_mask.png'},'collision':'Closed main exterior shell; upward independent stoop and step surfaces; no interior.'},stem)
def mixed():
 P.reset();name='mixed_use_3f';w,d,h=18,12,10.4;g,bc=Geometry(),Geometry();brick_box(g,(0,0,h/2),(w,d,h));box(bc,(0,0,h/2),(w,d,h));stem='storefront_brick_atlas';mat=P.material(name,P.OUT/'buildings',stem);sels={}
 for i in range(3):
  cx=-6+i*6
  for f in range(2):
   for dx in [-1.6,0,1.6]:sash(g,cx+dx,d/2+.065,5.60+f*3.15,1.15,1.9)
  for dx,ww in [(-1.75,1.55),(.50,2.60)]:sash(g,cx+dx,d/2+.075,1.65,ww,2.8)
  box(g,(cx-1.75,d/2+.21,1.2),(.04,.12,2.35),'chrome');g.rod((cx-1.2,d/2+.27,1.03),(cx-1.2,d/2+.27,1.53),.025,'chrome',sides=8)
  for dx in [-2.85,2.85]:bevel(g,(cx+dx,d/2+.1,1.88),(.30,.35,3.76),'skin',.02)
  node='sign' if i==0 else f'sign_{i+1}';cell=[0,2,14][i];obj=selectable_quad(node,5.2,.55,d/2+.29,3.18,mat,(4,8),(4096,4096),cell);obj.location.x=cx;sels[node]={'atlas':'storefront_signs_atlas.png','catalog':'storefront_signs_atlas.json','default_cell':cell}
  marker('entrance' if i==0 else f'entrance_{i+1}',(cx-1.75,d/2+.5,0));marker('light' if i==0 else f'light_{i+1}',(cx,d/2+.50,3.96));g.ellipsoid((cx,d/2+.33,3.96),(.11,.075,.065),'gold',segments=12,rings=6)
 for side in [1,2,3]:
  t=Geometry();length=w if side==2 else d;dep=d if side==2 else w
  for f in range(3):
   for i in range(5 if side==2 else 3):
    count=5 if side==2 else 3;x=-length/2+2.5+i*(length-5)/(count-1);sash(t,x,dep/2+.075,1.8+f*3.15,1.5,2.1)
  merge(g,t,angle=side*math.pi/2)
 for z in [3.95,7.4,10.28]:box(g,(0,d/2+.1,z),(w+.25,.26,.19),'skin')
 box(g,(0,0,h+.05),(w,d,.12),'rubber')
 for y in [-d/2,d/2]:brick_box(g,(0,y,h+.32),(w,.30,.64));bevel(g,(0,y,h+.69),(w+.25,.55,.16),'skin',.02)
 for x in [-w/2,w/2]:brick_box(g,(x,0,h+.32),(.30,d,.64));bevel(g,(x,0,h+.69),(.55,d+.25,.16),'skin',.02)
 P.mesh('shell-colonly',bc.v,bc.f);o=g.object(name,mat);o.data.set_sharp_from_angle(angle=math.radians(38));finish('buildings',name,{'footprint_m':[w,d],'total_floors':3,'shop_count':3,'double_sided':True,'neighborhood_group':6,'collision':'Closed exterior shell; shop entrances at grade; upper flats exterior only.'},stem,sels)
if __name__=='__main__':
 for n in sys.argv[sys.argv.index('--')+1:]:mixed() if n=='mixed_use_3f' else row(int(n.rsplit('_',1)[1]))
