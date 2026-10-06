"""Readback wheel/steering/paint/emission contracts for the four ambient vehicles."""
import os as _os, sys as _sys
_sys.path.insert(0, _os.path.join(_os.path.dirname(_os.path.abspath(__file__)), '..', 'tools'))
import srs_write_gate; srs_write_gate.require('game/assets/v2/vehicles catalog + evidence')  # b36: writes only with --write
from pathlib import Path
import sys,json,hashlib,math,bpy
from mathutils import Quaternion,Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from validate_assets import validate,read_glb,accessor
from build_ambient_vehicles import DATA
results=[];cat={'schema_version':1,'units':'metres','front':'-Z','modules':[]};manifest=json.loads((P.SOURCE/'asset_manifest.json').read_text())
for base in DATA:
 for name in [base,base+'_lod1']:
  path=P.OUT/'vehicles'/(name+'.glb');v=validate(path);d,b=read_glb(path);r=manifest['vehicles/'+name];assert v['sha256']==r['sha256'];assert (8000<=r['triangles']<=15000 if name==base else r['triangles']<5000)
  assert len(d['skins'])==1 and d['materials'][0]['emissiveTexture'];assert d['materials'][0]['extensions']['KHR_materials_emissive_strength']['emissiveStrength']==2
  P.reset();bpy.ops.import_scene.gltf(filepath=str(path));rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');rig.animation_data_clear();mesh=next(o for o in bpy.context.scene.objects if o.type=='MESH' and any(m.type=='ARMATURE' for m in o.modifiers))
  def reset():
   for bone in rig.pose.bones:bone.matrix_basis.identity()
   bpy.context.view_layer.update()
  def vertices():
   bpy.context.view_layer.update();dep=bpy.context.evaluated_depsgraph_get();return [(mesh.matrix_world@v.co).copy() for v in mesh.evaluated_get(dep).data.vertices]
  reset();before=vertices();motions=[]
  for bn in ['wheel_front_L','wheel_front_R','wheel_rear_L','wheel_rear_R']:
   bone=rig.pose.bones[bn];axis=(rig.matrix_world.to_3x3()@bone.matrix.to_3x3()@Vector((0,1,0))).normalized();assert axis.dot(Vector((1,0,0)))>.999;gi=mesh.vertex_groups[bn].index;ids=[v.index for v in mesh.data.vertices if any(g.group==gi and g.weight>.99 for g in v.groups)];assert len(ids)>10;low=min(before[i].z for i in ids);ids=[i for i in ids if before[i].z<low+.015];bone.rotation_mode='QUATERNION';bone.rotation_quaternion=Quaternion((0,1,0),-.10);after=vertices();dy=sum(after[i].y-before[i].y for i in ids)/len(ids);assert dy<-.02,(name,bn,dy);motions.append({'bone':bn,'rotation':-.10,'contact_backward_delta_m':dy});reset()
   if 'front' in bn:assert bone.parent.name=='steer_front_'+bn[-1]
  for bn in ['steer_front_L','steer_front_R']:
   bone=rig.pose.bones[bn];axis=(rig.matrix_world.to_3x3()@bone.matrix.to_3x3()@Vector((0,1,0))).normalized();assert axis.dot(Vector((0,0,1)))>.999
  # UV cell separation means the paint mask cannot tint glass, tires, alloy or light lenses.
  painted=other=0
  for m in d['meshes']:
   for p in m['primitives']:
    uv=accessor(d,b,p['attributes']['TEXCOORD_0']);ids=[a[0] for a in accessor(d,b,p['indices'])]
    for k in range(0,len(ids),3):
     cells={(int(uv[j][0]*4),int(uv[j][1]*4)) for j in ids[k:k+3]};assert len(cells)==1,(name,'UV triangle crosses material tile',cells)
     if (0,0) in cells:painted+=1
     else:other+=1
  assert painted>100 and other>500
  results.append({'asset':name,'triangles':r['triangles'],'sha256':r['sha256'],'wheel_motion':motions,'paint_triangles':painted,'nonpaint_triangles':other,'status':'PASS'})
  if name==base:cat['modules'].append({'name':name,'path':r['asset'],'sha256':r['sha256'],'triangles':r['triangles'],'textures':r['textures'],'metadata':r['metadata'],'lod1':{k:manifest['vehicles/'+base+'_lod1'][k] for k in ['asset','sha256','triangles']}})
(P.OUT/'vehicles/ambient_vehicle_catalog.json').write_text(json.dumps(cat,indent=2)+'\n');(P.EVIDENCE/'codex-ambient-vehicle-validation.json').write_text(json.dumps({'status':'PASS','assets':results},indent=2)+'\n');print('AMBIENT_VEHICLES_PASS',len(results))
