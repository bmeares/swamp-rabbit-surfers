"""Read back the delivered skinned bus and verify actual wheel/door motion."""
from pathlib import Path
import sys,json,bpy
from mathutils import Quaternion,Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
P.reset();bpy.ops.import_scene.gltf(filepath=str(P.OUT/'vehicles/greenlink_bus.glb'))
rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');mesh=next(o for o in bpy.context.scene.objects if o.type=='MESH')
rig.animation_data_clear()
def reset():
    for b in rig.pose.bones:b.matrix_basis.identity()
    bpy.context.view_layer.update()
def vertices():
    bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get()
    return [(mesh.matrix_world@v.co).copy() for v in mesh.evaluated_get(deps).data.vertices]
def ids(name):
    idx=mesh.vertex_groups[name].index
    return [v.index for v in mesh.data.vertices if any(g.group==idx and g.weight>.99 for g in v.groups)]
reset();before=vertices();result=[]
for name in ('door_front','door_rear'):
    b=rig.pose.bones[name];axis=(rig.matrix_world.to_3x3()@b.matrix.to_3x3()@Vector((0,1,0))).normalized()
    assert axis.dot(Vector((0,0,1)))>.999,(name,axis)
    selected=ids(name);far=min(before[i].y for i in selected);selected=[i for i in selected if before[i].y<far+.02]
    b.rotation_mode='QUATERNION';b.rotation_quaternion=Quaternion((0,1,0),1.1);after=vertices()
    dx=sum(after[i].x-before[i].x for i in selected)/len(selected);assert dx>.75,(name,dx)
    result.append({'bone':name,'local_Y_rotation_rad':1.1,'far_edge_outward_delta_m':dx});reset()
for name in ('wheel_front_L','wheel_front_R','wheel_rear_L','wheel_rear_R'):
    b=rig.pose.bones[name];axis=(rig.matrix_world.to_3x3()@b.matrix.to_3x3()@Vector((0,1,0))).normalized()
    assert axis.dot(Vector((1,0,0)))>.999,(name,axis)
    selected=ids(name);low=min(before[i].z for i in selected);selected=[i for i in selected if before[i].z<low+.004]
    b.rotation_mode='QUATERNION';b.rotation_quaternion=Quaternion((0,1,0),-.10);after=vertices()
    dy=sum(after[i].y-before[i].y for i in selected)/len(selected);assert dy<-.035,(name,dy)
    result.append({'bone':name,'local_Y_rotation_rad':-.10,'contact_patch_backward_delta_m':dy});reset()
    if 'front' in name:assert b.parent.name=='steer_front_'+name[-1]
for name in ('steer_front_L','steer_front_R'):
    b=rig.pose.bones[name];axis=(rig.matrix_world.to_3x3()@b.matrix.to_3x3()@Vector((0,1,0))).normalized()
    assert axis.dot(Vector((0,0,1)))>.999,(name,axis)
(P.EVIDENCE/'codex-bus-rig.json').write_text(json.dumps(result,indent=2));print('BUS_RIG_PASS',result)
