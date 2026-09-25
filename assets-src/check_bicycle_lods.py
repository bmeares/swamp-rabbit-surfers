"""Readback wheel deformation and exact five-joint rest contract on bicycle LODs."""
from pathlib import Path
import sys,json,bpy,numpy as np
from mathutils import Quaternion
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from validate_assets import validate,read_glb
reports=[]
for name in ['bike','ebike','road_bike']:
 path=P.OUT/'vehicles'/(name+'_lod1.glb');r=validate(path);base,_=read_glb(path.with_stem(name));d,_=read_glb(path)
 def rest(doc):return {doc['nodes'][i]['name']:{k:v for k,v in doc['nodes'][i].items() if k in ['translation','rotation','scale','matrix']} for skin in doc['skins'] for i in skin['joints']}
 assert rest(base)==rest(d),(name,'rest rig mismatch');P.reset();bpy.ops.import_scene.gltf(filepath=str(path));rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');rig.animation_data_clear();mesh=next(o for o in bpy.context.scene.objects if o.type=='MESH')
 for bone in rig.pose.bones:bone.matrix_basis.identity()
 def vertices():
  bpy.context.view_layer.update();ev=mesh.evaluated_get(bpy.context.evaluated_depsgraph_get());data=ev.to_mesh();pts=np.array([v.co[:] for v in data.vertices]);ev.to_mesh_clear();return pts
 before=vertices();audit={}
 for bone in ['wheel_front','wheel_rear']:
  b=rig.pose.bones[bone];b.rotation_mode='QUATERNION';b.rotation_quaternion=Quaternion((0,1,0),.8);after=vertices();delta=np.linalg.norm(after-before,axis=1);gi=mesh.vertex_groups[bone].index;ids=[v.index for v in mesh.data.vertices if any(w.group==gi and w.weight>.99 for w in v.groups)];assert len(ids)>50 and delta[ids].max()>.10,(name,bone,'no wheel motion')
  fi=mesh.vertex_groups['frame'].index;fixed=[v.index for v in mesh.data.vertices if any(w.group==fi and w.weight>.999 for w in v.groups)];assert delta[fixed].max()<1e-5,(name,bone,'frame moved');audit[bone]={'strongly_weighted_vertices':len(ids),'maximum_motion_m':float(delta[ids].max()),'frame_motion_m':float(delta[fixed].max())};b.matrix_basis.identity()
 r['wheel_motion']=audit;r['rest_rig_exact']=True;reports.append(r)
(P.EVIDENCE/'codex-bicycle-lod-validation.json').write_text(json.dumps({'status':'PASS','reports':reports},indent=2)+'\n');print('BICYCLE_LOD_PASS',len(reports))
