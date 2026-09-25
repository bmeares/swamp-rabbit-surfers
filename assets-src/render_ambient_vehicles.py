"""Street-eye proof of actual traffic GLBs and their paint-mask variants."""
from pathlib import Path
import sys,math,json,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
label=sys.argv[sys.argv.index('--')+1];names=['sedan','small_suv'] if label=='a' else ['pickup','delivery_van'] if label=='b' else ['sedan','pickup'];P.reset();records=[]
def lin(v):v=v/255;return v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4
for idx,name in enumerate(names):
 before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(P.OUT/'vehicles'/(name+'.glb')));objs=set(bpy.context.scene.objects)-before;off=Vector((idx*3.65,0,0));color=[65,96,137] if idx==0 else [145,58,43]
 for o in objs:
  if o.parent is None:o.location+=off
  if o.type!='MESH' or not any(m.type=='ARMATURE' for m in o.modifiers):continue
  mat=o.data.materials[0].copy();o.data.materials[0]=mat;nodes=mat.node_tree.nodes;links=mat.node_tree.links;bsdf=nodes.get('Principled BSDF');base=bsdf.inputs['Base Color'].links[0].from_socket;mask=nodes.new('ShaderNodeTexImage');mask.image=bpy.data.images.load(str(P.OUT/'vehicles/ambient_vehicle_paint_mask.png'),check_existing=True);mask.image.colorspace_settings.name='Non-Color';t=nodes.new('ShaderNodeMixRGB');t.blend_type='MULTIPLY';t.inputs[0].default_value=1;links.new(base,t.inputs[1]);t.inputs[2].default_value=tuple(lin(c)/lin(d) for c,d in zip(color,[190,196,202]))+(1,);mix=nodes.new('ShaderNodeMixRGB');links.new(mask.outputs['Color'],mix.inputs[0]);links.new(base,mix.inputs[1]);links.new(t.outputs[0],mix.inputs[2]);links.new(mix.outputs[0],bsdf.inputs['Base Color'])
 records.append({'name':name,'position_blender':list(off),'paint_srgb':color})
bpy.ops.mesh.primitive_plane_add(size=150);o=bpy.context.object;mat=bpy.data.materials.new('street');mat.use_nodes=True;mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.075,.085,.088,1);mat.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.85;o.data.materials.append(mat)
bpy.ops.object.camera_add(location=(9.4,13.4,1.75));cam=bpy.context.object;target=Vector((1.8,0,1.05));cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=53;scene=bpy.context.scene;scene.camera=cam;bpy.ops.object.light_add(type='SUN');sun=bpy.context.object;sun.rotation_euler=(.6,-.5,-.4);sun.data.energy=3;sun.data.angle=.09;scene.world=bpy.data.worlds.new('sky');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.65,.73,.85,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.4
if label=='night':sun.data.energy=.015;scene.world.node_tree.nodes['Background'].inputs[1].default_value=.01
scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=32;scene.cycles.use_denoising=True;scene.render.threads_mode='FIXED';scene.render.threads=12;scene.render.resolution_x=1700;scene.render.resolution_y=850;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.filepath=str(P.EVIDENCE/f'codex-ambient-vehicles-{label}.png');bpy.ops.render.render(write_still=True);(P.EVIDENCE/f'codex-ambient-vehicles-{label}-camera.json').write_text(json.dumps({'camera_eye_height_m':1.75,'camera_blender':list(cam.location),'instances':records},indent=2)+'\n')
