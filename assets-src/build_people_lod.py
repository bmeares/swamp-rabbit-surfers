"""Decimate accepted rigged source components in rest space, preserving selectors and maps."""
from pathlib import Path
import sys,json,bpy,numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from refresh_npc_sidecars import refresh
from repair_lod_weights import poses,repair
manifest=json.loads((P.SOURCE/'asset_manifest.json').read_text())
for base in sys.argv[sys.argv.index('--')+1:]:
 category='rider' if base.startswith('rider_') else 'npc';name=base+'_lod1';source=P.SOURCE/category/(base+'.blend');bpy.ops.wm.open_mainfile(filepath=str(source))
 front=bpy.data.objects.get('front_reference')
 if front:bpy.data.objects.remove(front,do_unlink=True)
 rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');rig.animation_data.action=None
 for bone in rig.pose.bones:bone.matrix_basis.identity()
 pose_data=poses(rig) if category=='npc' else None
 for obj in list(bpy.context.scene.objects):
  if obj.type!='MESH':continue
  target=8000 if category=='rider' else 1600 if obj.name=='body' else 1100 if obj.name.startswith('face_') else 600 if obj.name.startswith('hair_') else 4500
  obj.data.calc_loop_triangles();count=len(obj.data.loop_triangles)
  if count<=target:continue
  bpy.context.view_layer.objects.active=obj;mod=obj.modifiers.new('crowd_lod','DECIMATE');mod.ratio=target/count;mod.use_collapse_triangulate=True
  while obj.modifiers.find(mod.name)>0:bpy.ops.object.modifier_move_up(modifier=mod.name)
  bpy.ops.object.modifier_apply(modifier=mod.name)
  if category=='npc' and obj.name.startswith('outfit_'):repair(obj,pose_data)
 metadata=dict(manifest[category+'/'+base]['metadata']);metadata.update(lod=1,source_asset=category+'/'+base,source_sha256=manifest[category+'/'+base]['sha256'],intended_switch_m=40)
 report=P.export(category,name,metadata,rig=rig,texture_stem='npc_atlas' if category=='npc' else base)
 if category=='npc':
  info=json.loads((P.OUT/category/(base+'.json')).read_text());info.update(lod=1,source_asset=base,stored_triangles=report['triangles']);(P.OUT/category/(name+'.json')).write_text(json.dumps(info,indent=2)+'\n');refresh(name)
