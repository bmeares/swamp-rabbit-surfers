"""Ten-metre cellular ram-air paraglider, brake skinning and seated harness."""
from pathlib import Path
import sys,math,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry,armature
from build_airplane import text_geometry

def main(name):
 P.reset();g=Geometry();bones={'wing_root':((0,0,6),(0,0,6.3),None),'brake_L':((-3,-.6,5.6),(-3,-.6,5.9),'wing_root'),'brake_R':((3,-.6,5.6),(3,-.6,5.9),'wing_root')};rig=armature('paraglider_rig',bones)
 def coord(u,t,side):
  x=10*(u-.5);edge=abs(x)/5;chord=2.55*(1-.62*edge**2);y=chord*(.52-t)-.28*edge**2;z=6.65-1.18*edge**2
  thick=.23*(1-edge*.60)*math.sin(math.pi*t)**.65;cell=.018*math.sin(u*25*math.pi)**2*math.sin(math.pi*t);return (x,y,z+side*(thick+cell)+.06*math.sin(math.pi*t))
 def weights(u,t):
  f=max(0,(t-.65)/.35)*max(0,(abs(u-.5)-.1)/.4)*.85;return {'wing_root':1-f,('brake_L' if u<.5 else 'brake_R'):f}
 grid=[]
 for j in range(101):
  u=j/100;row=[]
  for k in range(64):
   side=1 if k<=32 else -1;t=k/32 if side==1 else 2-k/32;row.append(g.vert(coord(u,t,side),weights(u,t)))
  grid.append(row)
 for j in range(100):
  for k in range(64):
   region='paint' if j<35 or j>65 else 'white';region='dark_paint' if k in range(26,35) else region
   g.face((grid[j][k],grid[j+1][k],grid[j+1][(k+1)%64],grid[j][(k+1)%64]),[g.uv_at(region,u,v) for u,v in [(j/100,k/64),((j+1)/100,k/64),((j+1)/100,(k+1)/64),(j/100,(k+1)/64)]])
 for side in [0,100]:g.face(grid[side],[g.uv_at('paint',.5,.5)]*64)
 # Internal ribs and dark open leading-edge intake lips identify the separate cells.
 for j in range(26):
  u=j/25;points=[coord(u,t,1) for t in [k/24 for k in range(25)]];g.tube(points,[.005]*len(points),'white','wing_root',4)
  if j<25:
   ua=(j+.1)/25;ub=(j+.9)/25;points=[coord(ua,.025,1),coord(ub,.025,1),coord(ub,.045,-1),coord(ua,.045,-1)];ids=[g.vert(p,'wing_root') for p in points];g.face(ids,[g.uv_at('black',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
 # Cascaded suspension lines converge on left/right risers; lines stay visible at normal play distance.
 for s in [-1,1]:
  riser=Vector((s*.27,.03,1.32));junctions=[Vector((s*(.55+j*.4),.15-.33*j,3.2)) for j in range(3)]
  for j,junction in enumerate(junctions):
   g.rod(riser,junction,.006,'gold','wing_root',6)
   for k in range(5):
    u=.5+s*(.025+k*.10);tip=coord(u,.15+j*.31,-1);g.rod(junction,tip,.004,'white','wing_root',5)
  g.rod((s*.27,.03,.80),riser,.014,'rubber','wing_root',8);g.tube([(s*.29,.10,1.46),(s*.34,.14,1.34),(s*.31,.10,1.26)],[.012]*3,'dark_paint','wing_root',8)
  # Seat webbing and riser loops.
  g.tube([(s*.22,-.21,.88),(s*.27,.06,.72),(s*.20,.25,.55)],[.018]*3,'rubber','wing_root',8)
 g.ellipsoid((0,-.08,.34),(.28,.36,.31),'dark_paint','wing_root',28,16);g.box((0,.02,.57),(.49,.44,.10),'cloth','wing_root',.055,4);g.box((0,-.28,.85),(.49,.13,.58),'cloth','wing_root',.055,4)
 for s in [-1,1]:g.box((s*.12,.03,.67),(.05,.48,.025),'rubber','wing_root',.01);g.box((s*.12,.21,.69),(.065,.05,.035),'steel','wing_root',.009)
 # Branding is original lettering, following the top of the central canopy.
 if name.endswith('swamp_rabbit'):text_geometry(g,'SWAMP RABBIT',(0,.03,6.95),.24,'wing_root',rotation=(0,0,math.pi),region='dark_paint')
 else:text_geometry(g,'GREENVILLE',(0,.03,6.95),.24,'wing_root',rotation=(0,0,math.pi),region='dark_paint')
 o=g.object('paraglider',P.material(name,P.OUT/'vehicles'),rig);seat=bpy.data.objects.new('seat',None);bpy.context.collection.objects.link(seat);seat.location=(0,.02,.62)
 floor=min(v.co.z for v in o.data.vertices)
 for v in o.data.vertices:v.co.z-=floor
 for bone in rig.data.bones:pass
 # Harness lowest surface is authored near zero; subtract its tiny support offset from mesh and marker only.
 seat.location.z-=floor
 meta={'pilot_mount_offset_godot_m':[0,.12,0],'span_m':10,'cells':25,'rig':'wing_root, brake_L, brake_R; outer trailing-edge skin weights respond to brakes','seat_godot_m':[0,seat.location.z,-.02],'origin':'lowest harness point','livery':'Swamp Rabbit green/cream' if name.endswith('swamp_rabbit') else 'purple/white','animations':[],'collision':'Runtime flight controller','double_sided':True,'original_design':True}
 P.export('vehicles',name,meta,rig=rig)
 o.data.calc_loop_triangles();bpy.context.view_layer.objects.active=o;mod=o.modifiers.new('LOD1','DECIMATE');mod.ratio=5000/len(o.data.loop_triangles);bpy.ops.object.modifier_move_up(modifier=mod.name);bpy.ops.object.modifier_apply(modifier=mod.name)
 bpy.data.objects.remove(bpy.data.objects['front_reference'],do_unlink=True);P.export('vehicles',name+'_lod1',dict(meta,lod_of=name),rig=rig,texture_stem=name)
if __name__=='__main__':
 for n in sys.argv[sys.argv.index('--')+1:]:main(n)
