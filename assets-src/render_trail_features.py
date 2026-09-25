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
if label in ['portal','interior','mural']:
 add('landmarks','springer_street_tunnel');camloc=(8,34,1.75) if label=='portal' else (1.1,17,1.75);target=Vector((0,19,2.0) if label=='portal' else (0,-8,1.7));lens=35
 if label=='mural':
  for m in bpy.data.objects['mural'].data.materials:
   inp=m.node_tree.nodes['Principled BSDF'].inputs['Alpha']
   for link in list(inp.links):m.node_tree.links.remove(link)
   inp.default_value=1
 if label!='portal':
  for y in range(-18,20,4):
   bpy.ops.object.light_add(type='AREA',location=(0,y,3.22));o=bpy.context.object;o.data.energy=90;o.data.shape='RECTANGLE';o.data.size=.80;o.data.size_y=.15;o.data.color=(1,.82,.60)
elif label.startswith('bridge'):
 span=60 if label.endswith('60') else 30;add('landmarks',f'srt_truss_bridge_{span}m');camloc=(span*1.1,span*.75,1.75);target=Vector((0,0,1.9));lens=33
elif label=='pavilion':add('landmarks','adaptive_sports_pavilion');camloc=(12,16,1.75);target=Vector((0,0,2));lens=42
else:add('props','trailhead_kiosk',(-3,0,0));add('props','trail_gate_bollards',(1.7,0,0));camloc=(7,12,1.75);target=Vector((0,0,1.35));lens=40
bpy.ops.mesh.primitive_plane_add(size=500,location=(0,0,-.02));o=bpy.context.object;mat=bpy.data.materials.new('ground');mat.diffuse_color=(.16,.18,.12,1);o.data.materials.append(mat)
bpy.ops.object.camera_add(location=camloc);cam=bpy.context.object;cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=lens;scene=bpy.context.scene;scene.camera=cam
bpy.ops.object.light_add(type='SUN');sun=bpy.context.object;sun.rotation_euler=(.45,-.65,-.5);sun.data.energy=3;sun.data.angle=.08;scene.world=bpy.data.worlds.new('sky');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.60,.70,.86,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.45
scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=32;scene.cycles.use_denoising=True;scene.render.threads_mode='FIXED';scene.render.threads=12;scene.render.resolution_x=1700;scene.render.resolution_y=950;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.filepath=str(P.EVIDENCE/f'codex-trail-{label}.png');bpy.ops.render.render(write_still=True)
(P.EVIDENCE/f'codex-trail-{label}-camera.json').write_text(json.dumps({'camera_eye_height_m':1.75,'camera_blender':camloc,'target_blender':list(target),'instances':records,'preview_lights':'Area lights at supplied fixture markers' if label in ['interior','mural'] else 'Sun/sky only'},indent=2)+'\n')
