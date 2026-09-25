"""Street-eye lineup of actual delivered GLBs; no substitute geometry/materials."""
from pathlib import Path
import sys,math,json,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from validate_assets import read_glb
args=sys.argv[sys.argv.index('--')+1:];label=args[0];names=args[1:];P.reset();x=0;records=[];maxheight=0;gap=1.2 if label.startswith(('streetscape','park_small','park_signs')) else 4
for name in names:
 path=next(P.OUT.rglob(name+'.glb'));doc,buf=read_glb(path);before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(path));objs=set(bpy.context.scene.objects)-before
 for o in objs:
  if o.name.split('.')[0].endswith(('-colonly','-col')):o.hide_render=True
 if label.endswith('_doors'):
  colors=[(.52,.12,.10),(.12,.22,.43),(.67,.43,.13),(.34,.48,.29),(.78,.72,.58)]
  def lin(x):return x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4
  for o in objs:
   nm=o.name.split('.')[0]
   if o.type!='MESH' or not nm.startswith('door_'):continue
   idx=int(nm.split('_')[1])-1;mat=o.data.materials[0].copy();o.data.materials[0]=mat;nodes=mat.node_tree.nodes;links=mat.node_tree.links;bsdf=nodes.get('Principled BSDF');base=bsdf.inputs['Base Color'].links[0].from_socket
   mask=nodes.new('ShaderNodeTexImage');mask.image=bpy.data.images.load(str(P.OUT/'buildings/townhouse_door_mask.png'),check_existing=True);mask.image.colorspace_settings.name='Non-Color';tint=nodes.new('ShaderNodeMixRGB');tint.blend_type='MULTIPLY';tint.inputs[0].default_value=1;links.new(base,tint.inputs[1]);tint.inputs[2].default_value=tuple(lin(c)/lin(d) for c,d in zip(colors[idx%5],[33/255,70/255,60/255]))+(1,);mix=nodes.new('ShaderNodeMixRGB');links.new(mask.outputs['Color'],mix.inputs[0]);links.new(base,mix.inputs[1]);links.new(tint.outputs[0],mix.inputs[2]);links.new(mix.outputs[0],bsdf.inputs['Base Color'])
 visible=[o for o in objs if o.type=='MESH' and not o.hide_render];pts=[o.matrix_world@Vector(v) for o in visible for v in o.bound_box];lo=Vector([min(v[k] for v in pts) for k in range(3)]);hi=Vector([max(v[k] for v in pts) for k in range(3)]);maxheight=max(maxheight,hi.z);offset=Vector((x-lo.x,-hi.y,0))
 for o in objs:
  if o.parent is None:o.location+=offset
 records.append({'name':name,'blender_offset_m':list(offset)});x+=hi.x-lo.x+gap
width=x-gap
bpy.ops.mesh.primitive_plane_add(size=1000,location=(0,0,-.015));g=bpy.context.object;mat=bpy.data.materials.new('grass_context');mat.diffuse_color=(.13,.17,.095,1);g.data.materials.append(mat)
bpy.ops.mesh.primitive_cube_add(size=1,location=(width/2,1.25,-.028));o=bpy.context.object;o.scale=(width+20,2.5,.04);mat=bpy.data.materials.new('sidewalk_context');mat.diffuse_color=(.36,.35,.32,1);o.data.materials.append(mat)
bpy.ops.object.camera_add(location=(width/2, width*.99+8,1.75));cam=bpy.context.object;target=Vector((width/2,-4,4.7 if label.startswith('houses') else maxheight*.48));cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=39;cam.data.clip_end=1000
scene=bpy.context.scene;scene.camera=cam;bpy.ops.object.light_add(type='SUN');sun=bpy.context.object;sun.rotation_euler=Vector((-.6,-.75,-.21)).to_track_quat('-Z','Y').to_euler();sun.data.energy=4.0;sun.data.angle=math.radians(1);sun.data.color=(1,.72,.47)
scene.world=bpy.data.worlds.new('golden_sky');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.57,.63,.72,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.45
scene.view_settings.exposure=.50;scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=32;scene.cycles.use_denoising=True;scene.render.threads_mode='FIXED';scene.render.threads=12;scene.render.resolution_x=1800;scene.render.resolution_y=900 if label.startswith('churches') else 650;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.filepath=str(P.EVIDENCE/f'codex-neighborhood-{label}.png');
if 'night' in label:sun.data.energy=.03;sun.data.color=(.40,.52,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.025;scene.view_settings.exposure=.8
bpy.ops.render.render(write_still=True)
(P.EVIDENCE/f'codex-neighborhood-{label}-camera.json').write_text(json.dumps({'camera_blender_m':list(cam.location),'camera_eye_height_m':1.75,'target_blender_m':list(target),'instances':records},indent=2)+'\n')
