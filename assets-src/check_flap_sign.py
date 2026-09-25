"""Reimport the delivered airplane and verify positive local-X flap rotation lowers its aft edge."""
from pathlib import Path
import sys,json,bpy
from mathutils import Quaternion
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
P.reset();bpy.ops.import_scene.gltf(filepath=str(P.OUT/'vehicles/airplane.glb'))
rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');mesh=next(o for o in bpy.context.scene.objects if o.type=='MESH')
rig.animation_data_clear()
for bone in rig.pose.bones:bone.matrix_basis.identity()
bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get();before=[(mesh.matrix_world@v.co).copy() for v in mesh.evaluated_get(deps).data.vertices]
result=[]
for name in ['flap_L','flap_R']:
    group=mesh.vertex_groups[name].index;ids=[v.index for v in mesh.data.vertices if any(g.group==group and g.weight>.99 for g in v.groups)]
    aft=min(before[i].y for i in ids);ids=[i for i in ids if before[i].y<aft+.02]
    rig.pose.bones[name].rotation_mode='QUATERNION';rig.pose.bones[name].rotation_quaternion=Quaternion((1,0,0),.35)
    bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get();after=[mesh.matrix_world@v.co for v in mesh.evaluated_get(deps).data.vertices]
    delta=sum(after[i].z-before[i].z for i in ids)/len(ids);assert delta<-.02,(name,delta)
    result.append({'bone':name,'positive_local_X_rad':.35,'mean_trailing_edge_vertical_delta_m':delta,'vertices_sampled':len(ids)})
(P.EVIDENCE/'codex-flap-sign.json').write_text(json.dumps(result,indent=2));print('FLAP_SIGN_PASS',result)
