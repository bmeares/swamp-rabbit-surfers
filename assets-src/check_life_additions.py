"""Final readback of new props, flight controls, outfits and water clip contracts."""
from pathlib import Path
import sys,json,math,hashlib,bpy
from mathutils import Vector,Quaternion
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from validate_assets import validate,read_glb,accessor
specs=['vehicles/'+n for n in ['paraglider','paraglider_lod1','paraglider_swamp_rabbit','paraglider_swamp_rabbit_lod1','road_bike','road_bike_lod1']]+['props/'+n for n in ['stroller','stroller_lod1','patio_table_set','patio_table_set_lod1']]+['rider/'+n+s for n in ['rider_casual','rider_cycling','rider_furman','rider_jogger','rider_skater'] for s in ['', '_lod1']]+['npc/'+n for n in ['slim','average','athletic','sturdy']];results=[]
for spec in specs:
 cat,name=spec.split('/');path=P.OUT/cat/(name+'.glb');r=validate(path);d,buf=read_glb(path);extra={}
 if cat=='rider' or cat=='npc' or name.startswith('paraglider'):
  P.reset();bpy.ops.import_scene.gltf(filepath=str(path));rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');rig.animation_data_clear();meshes=[o for o in bpy.context.scene.objects if o.type=='MESH' and any(m.type=='ARMATURE' for m in o.modifiers)]
  def positions():
   bpy.context.view_layer.update();dep=bpy.context.evaluated_depsgraph_get();return [o.matrix_world@v.co for o in meshes for v in o.evaluated_get(dep).data.vertices]
  if name.startswith('paraglider'):
   before=positions();assert abs(max(v.x for v in before)-min(v.x for v in before)-10)<.08;seat=bpy.data.objects['seat'];assert abs(seat.location.z-.59)<.01;motions=[]
   for bn in ['brake_L','brake_R']:
    for bone in rig.pose.bones:bone.matrix_basis.identity()
    bone=rig.pose.bones[bn];bone.rotation_mode='QUATERNION';bone.rotation_quaternion=Quaternion((1,0,0),.25);after=positions();delta=max((a-b).length for a,b in zip(before,after));assert delta>.025;motions.append({'bone':bn,'max_skin_motion_m':delta})
   extra['brake_motion']=motions
  else:
   out=[]
   for clip in d['extras']['life_animation_extensions']:
    a=bpy.data.actions[clip];rig.animation_data_create();rig.animation_data.action=a;rig.animation_data.action_slot=a.slots[0];start,end=a.frame_range;first=None;motion=0
    for j in range(5):
     frame=start+(end-start)*j/4;bpy.context.scene.frame_set(int(frame),subframe=frame-int(frame));ps=positions();assert all(math.isfinite(c) for p in ps for c in p)
     if first is None:first=ps
     motion=max(motion,max((p-q).length for p,q in zip(first,ps)))
    assert motion>.001,(spec,clip,'no deformation');out.append({'clip':clip,'max_deformation_m':motion,'loop':d['extras']['life_animation_extensions'][clip]['loop']})
   extra['water_glide_motion']=out
 if name=='patio_table_set':
  for key in ['seat_1','seat_2']:
   node=next(n for n in d['nodes'] if n.get('name')==key);assert abs(node['translation'][1]-.48)<1e-5
 if name=='stroller':assert next(n for n in d['nodes'] if n.get('name')=='push_handle')['translation']==[0,1.0499999523162842,.5099999904632568]
 results.append({'asset':spec,'triangles':r['triangles'],'sha256':r['sha256'],'status':'PASS',**extra});print('CHECKED',spec,flush=True)
(P.EVIDENCE/'codex-life-additions-validation.json').write_text(json.dumps({'status':'PASS','assets':results},indent=2)+'\n');print('LIFE_ADDITIONS_PASS',len(results))
