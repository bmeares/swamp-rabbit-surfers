"""Inspect delivered trail GLBs at a 1.75 m camera height."""
from pathlib import Path
import sys,math,json,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
label=sys.argv[sys.argv.index('--')+1];P.reset();records=[]
def add(category,name,location=(0,0,0)):
 before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(P.OUT/category/(name+'.glb')))
 for o in set(bpy.context.scene.objects)-before:
  if o.name.split('.')[0].endswith(('-colonly','-col')):o.hide_render=True
  if o.parent is None:o.location+=Vector(location)
 records.append({'name':name,'location':location})
add('props',label);camloc=(3.7,7.2,1.75);target=Vector((0,0,1.15));lens=53
bpy.ops.mesh.primitive_plane_add(size=500,location=(0,0,-.02));o=bpy.context.object;mat=bpy.data.materials.new('ground');mat.diffuse_color=(.16,.18,.12,1);o.data.materials.append(mat)
bpy.ops.object.camera_add(location=camloc);cam=bpy.context.object;cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=lens;scene=bpy.context.scene;scene.camera=cam
bpy.ops.object.light_add(type='SUN');sun=bpy.context.object;sun.rotation_euler=(.45,-.65,-.5);sun.data.energy=3;sun.data.angle=.08;scene.world=bpy.data.worlds.new('sky');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.60,.70,.86,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.45
scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=32;scene.cycles.use_denoising=True;scene.render.threads_mode='FIXED';scene.render.threads=12;scene.render.resolution_x=1700;scene.render.resolution_y=950;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.filepath=str(P.EVIDENCE/f'codex-bronze-{label}.png');bpy.ops.render.render(write_still=True)
(P.EVIDENCE/f'codex-bronze-{label}-camera.json').write_text(json.dumps({'camera_eye_height_m':1.75,'camera_blender':camloc,'target_blender':list(target),'instances':records,'preview_lights':'Area lights at supplied fixture markers' if label in ['interior','mural'] else 'Sun/sky only'},indent=2)+'\n')
