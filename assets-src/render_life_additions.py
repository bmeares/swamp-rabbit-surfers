"""Readback previews of new flight/water/outfit assets and animation poses."""
from pathlib import Path
import sys,math,json,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
label=sys.argv[sys.argv.index('--')+1];P.reset();records=[]
def add(category,name,loc,clip=None,frame=1):
 before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(P.OUT/category/(name+'.glb')));objs=set(bpy.context.scene.objects)-before
 for o in objs:
  if o.type=='ARMATURE' and clip:
   o.animation_data_clear();action=next(a for a in bpy.data.actions if a.name==clip or a.name.startswith(clip+'.'));o.animation_data_create();o.animation_data.action=action;o.animation_data.action_slot=action.slots[0]
   # A frozen evaluated pose avoids all actors sharing one global frame in the tableau.
   bpy.context.scene.frame_set(frame);bpy.context.view_layer.update();mats={b.name:b.matrix.copy() for b in o.pose.bones};o.animation_data.action=None
   for b in o.pose.bones:b.matrix=mats[b.name]
  if o.parent is None:o.location+=Vector(loc)
  if o.name.split('.')[0].endswith('-colonly'):o.hide_render=True
 records.append({'name':name,'clip':clip,'frame':frame,'location_blender':loc})
if label=='paraglider':add('vehicles','paraglider_swamp_rabbit',(0,0,0));add('rider','rider_casual',(0,0,.12),'glide');camloc=(13,18,1.75);target=Vector((0,0,3.5));lens=39
elif label=='gear':
 add('vehicles','road_bike',(-2,0,0));add('props','patio_table_set',(0,0,0));add('props','stroller',(2,0,0));camloc=(4.8,7,1.75);target=Vector((0,0,.60));lens=45
elif label=='water':
 for x,clip,frame in [(-1.4,'swim',9),(0,'tread',12),(1.4,'dive',30)]:add('rider','rider_cycling',(x,0,0),clip,frame)
 camloc=(3.8,7.7,1.75);target=Vector((0,0,-.10));lens=48
else:
 add('rider','rider_jogger',(-.62,0,0),'run',7);add('rider','rider_skater',(.62,0,0),'skate',8);camloc=(3.0,6.0,1.75);target=Vector((0,0,.9));lens=57
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-1.25 if label=='water' else -.005));o=bpy.context.object;mat=bpy.data.materials.new('ground');mat.use_nodes=True;mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.16,.20,.15,1);o.data.materials.append(mat)
if label=='water':
 # A sparse surface grid shows water level while preserving the underwater pose evidence.
 from geometry import Geometry
 g=Geometry();mat=bpy.data.materials.new('waterline_grid');mat.use_nodes=True;mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.05,.4,.5,1)
 for x in range(-4,5):g.rod((x,-2,0),(x,2,0),.003,sides=4)
 for y in range(-2,3):g.rod((-4,y,0),(4,y,0),.003,sides=4)
 g.object('waterline_grid',mat)
bpy.ops.object.camera_add(location=camloc);cam=bpy.context.object;cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=lens;scene=bpy.context.scene;scene.camera=cam;bpy.ops.object.light_add(type='SUN');sun=bpy.context.object;sun.rotation_euler=(.6,-.45,-.35);sun.data.energy=3;sun.data.angle=.08;scene.world=bpy.data.worlds.new('sky');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.60,.70,.86,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.45;scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=32;scene.cycles.use_denoising=True;scene.render.threads_mode='FIXED';scene.render.threads=12;scene.render.resolution_x=1700;scene.render.resolution_y=1200 if label=='paraglider' else 950;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.filepath=str(P.EVIDENCE/f'codex-life-additions-{label}.png');bpy.ops.render.render(write_still=True);(P.EVIDENCE/f'codex-life-additions-{label}-camera.json').write_text(json.dumps({'camera_eye_height_m':1.75,'camera_blender':camloc,'instances':records},indent=2)+'\n')
