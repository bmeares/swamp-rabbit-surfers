"""Actual GLB street-height wildlife tableaux, with action selection."""
from pathlib import Path
import sys,math,json,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
label=sys.argv[sys.argv.index('--')+1];P.reset();records=[]
items=[('cardinal',(-.33,0,1.26),'perch'),('mockingbird',(0,0,1.26),'perch'),('blue_jay',(.33,0,1.26),'perch'),('butterfly_monarch',(-.19,.1,1.55),'flutter'),('butterfly_swallowtail',(.17,.1,1.55),'flutter')] if label=='birds' else [('great_blue_heron',(-.65,0,0),'stand'),('mallard',(-.25,.25,0),'idle'),('grey_squirrel',(.17,.30,0),'sit'),('dog',(.65,-.15,0),'walk'),('turtle_on_log',(-.15,-.45,0),None)] if label=='ground' else [('cardinal',(-.32,0,1.26),'fly'),('mockingbird',(0,0,1.26),'fly'),('blue_jay',(.32,0,1.26),'fly')]
if label=='dog_b':items=[('dog',(0,0,0),'walk')]
for name,loc,clip in items:
 before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(P.OUT/'wildlife'/(name+'.glb')));objs=set(bpy.context.scene.objects)-before
 for o in objs:
  if o.type=='ARMATURE':
   o.animation_data_clear();act=next(a for a in bpy.data.actions if a.name==clip or a.name.startswith(clip+'.'));o.animation_data_create();o.animation_data.action=act;o.animation_data.action_slot=act.slots[0]
  if o.name.split('.')[0].endswith('-colonly'):o.hide_render=True
  if o.parent is None:o.location+=Vector(loc)
 records.append({'asset':name,'position_blender':loc,'clip':clip})
scene=bpy.context.scene;scene.frame_set(1 if label!='flight' else 4)
if label=='birds':
 from geometry import Geometry
 mat=bpy.data.materials.new('branch_context');mat.diffuse_color=(.19,.12,.06,1);g=Geometry();g.rod((-.52,0,1.22),(.52,0,1.22),.039,sides=12);g.object('branch_context',mat)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.005));o=bpy.context.object;mat=bpy.data.materials.new('grass_context');mat.diffuse_color=(.14,.20,.105,1);o.data.materials.append(mat)
camloc=(1.8,3.1,1.75) if label=='ground' else (1.8,2.0,1.75) if label=='dog_b' else (1.15,2.5,1.75);target=Vector((0,0,.44 if label in ('ground','dog_b') else 1.36));bpy.ops.object.camera_add(location=camloc);cam=bpy.context.object;cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=55 if label=='ground' else 65 if label=='dog_b' else 77;scene.camera=cam
bpy.ops.object.light_add(type='SUN');sun=bpy.context.object;sun.rotation_euler=(.6,-.4,-.5);sun.data.energy=2.5;sun.data.angle=.12;scene.world=bpy.data.worlds.new('sky');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.62,.72,.86,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.5
scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=32;scene.cycles.use_denoising=True;scene.render.threads_mode='FIXED';scene.render.threads=12;scene.render.resolution_x=1700;scene.render.resolution_y=1100;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.filepath=str(P.EVIDENCE/f'codex-wildlife-{label}.png');bpy.ops.render.render(write_still=True);(P.EVIDENCE/f'codex-wildlife-{label}-camera.json').write_text(json.dumps({'camera_blender':camloc,'eye_height_m':1.75,'instances':records,'frame':scene.frame_current},indent=2)+'\n')
