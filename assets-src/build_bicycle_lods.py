"""Explicit skeletal LOD1s retaining the accepted bicycle wheel/crank/steer rig."""
from pathlib import Path
import sys,json,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
for name in sys.argv[sys.argv.index('--')+1:]:
 bpy.ops.wm.open_mainfile(filepath=str(P.SOURCE/'vehicles'/(name+'.blend')));bpy.context.preferences.filepaths.save_version=0;rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');rig.animation_data_clear()
 for bone in rig.pose.bones:bone.matrix_basis.identity()
 for o in bpy.context.scene.objects:
  if o.type!='MESH':continue
  o.data.calc_loop_triangles();bpy.context.view_layer.objects.active=o;mod=o.modifiers.new('skeletal_lod','DECIMATE');mod.ratio=min(1,6200/len(o.data.loop_triangles));mod.use_collapse_triangulate=True
  while o.modifiers.find(mod.name)>0:bpy.ops.object.modifier_move_up(modifier=mod.name)
  bpy.ops.object.modifier_apply(modifier=mod.name)
 front=bpy.data.objects.get('front_reference')
 if front:bpy.data.objects.remove(front,do_unlink=True)
 base=json.loads((P.SOURCE/'asset_manifest.json').read_text())['vehicles/'+name];meta=dict(base['metadata'],lod=1,source_asset='vehicles/'+name,source_sha256=base['sha256'],intended_switch_m=40,preserved_joints=['frame','crank','handlebar','wheel_front','wheel_rear'])
 P.export('vehicles',name+'_lod1',meta,rig=rig,texture_stem='vehicle_atlas')
