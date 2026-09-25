"""Road-cyclist drop-bar variant of the accepted bike contract."""
from pathlib import Path
import sys,json,bpy,bmesh
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry
bpy.ops.wm.open_mainfile(filepath=str(P.SOURCE/'vehicles/bike.blend'));bpy.context.preferences.filepaths.save_version=0;rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');o=next(o for o in bpy.context.scene.objects if o.type=='MESH');old=json.loads((P.SOURCE/'asset_manifest.json').read_text())['vehicles/bike'];rig.name='road_bike_rig';gi=o.vertex_groups['handlebar'].index;remove={v.index for v in o.data.vertices if v.co.z>1.075 and any(w.group==gi and w.weight>.9 for w in v.groups)}
bm=bmesh.new();bm.from_mesh(o.data);bm.verts.ensure_lookup_table();bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.index in remove],context='VERTS');bm.to_mesh(o.data);bm.free()
for name in ['wheel_front','wheel_rear']:
 gi=o.vertex_groups[name].index
 for v in o.data.vertices:
  if any(w.group==gi and w.weight>.9 for w in v.groups):v.co.x*=.72
mat=P.material('vehicle_atlas',P.OUT/'vehicles');g=Geometry();g.rod((0,.42,.98),(0,.49,1.10),.014,'steel','handlebar',16);g.rod((-.215,.49,1.10),(.215,.49,1.10),.013,'steel','handlebar',20)
for s in [-1,1]:
 points=[(s*.215,.49,1.10),(s*.235,.54,1.105),(s*.242,.605,1.08),(s*.242,.625,1.015),(s*.242,.605,.955),(s*.24,.55,.925),(s*.24,.475,.925)];g.tube(points,[.017]*len(points),'rubber','handlebar',16);g.ellipsoid((s*.23,.57,1.085),(.020,.05,.034),'dark_paint','handlebar',16,10);g.tube([(s*.235,.60,1.06),(s*.242,.61,1.01),(s*.243,.59,.98)],[.006]*3,'chrome','handlebar',10);g.tube([(s*.22,.53,1.09),(s*.17,.36,1.01),(s*.04,.37,.78)],[.002]*3,'rubber','frame',6)
d=g.object('drop_bars',mat,rig);bpy.ops.object.select_all(action='DESELECT');o.select_set(True);d.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.join();o.name='road_bike';o.data.materials.clear();o.data.materials.append(mat)
front=bpy.data.objects.get('front_reference')
if front:bpy.data.objects.remove(front,do_unlink=True)
meta=dict(old['metadata'],variant='Narrow road tires and wrapped drop bars; original accepted frame/crank/wheel/steering contract',hand_targets_godot_m=[[.235,1.085,-.57],[-.235,1.085,-.57]])
P.export('vehicles','road_bike',meta,rig=rig,texture_stem='vehicle_atlas');o.data.calc_loop_triangles();mod=o.modifiers.new('road_lod','DECIMATE');mod.ratio=6000/len(o.data.loop_triangles);bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_move_up(modifier=mod.name);bpy.ops.object.modifier_apply(modifier=mod.name);bpy.data.objects.remove(bpy.data.objects['front_reference'],do_unlink=True);P.export('vehicles','road_bike_lod1',dict(meta,lod_of='road_bike'),rig=rig,texture_stem='vehicle_atlas')
