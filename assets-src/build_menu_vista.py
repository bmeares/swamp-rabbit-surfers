"""Exact-view Cycles reference and engine-neutral menu camera/instance recipe."""
from pathlib import Path
import sys,math,json,hashlib,random,bpy,zlib
import numpy as np
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from validate_assets import read_glb
from build_falls_park import terrain_z
P.reset();out=P.OUT/'vista';out.mkdir(exist_ok=True);instances=[];texture_dependencies={}
# Read-only context from the same county heightmap and transform as the engine.
hmp=P.ROOT/'game/data/heightmap_4m';hmmeta=json.loads(hmp.with_suffix('.json').read_text());hmraw=zlib.decompress(hmp.with_suffix('.bin').read_bytes());hm=np.frombuffer(hmraw,dtype='<f2').reshape(hmmeta['rows'],hmmeta['cols']);lm=next(x for x in json.loads((P.ROOT/'game/data/landmarks.json').read_text()) if x['id']=='falls_park');theta=math.radians(-lm['heading_deg'])
def height_context(x,z):
 wx=lm['x']+math.cos(theta)*x+math.sin(theta)*z;wz=lm['z']-math.sin(theta)*x+math.cos(theta)*z;u=(wx-hmmeta['top_left_x_m'])/4;v=(wz-hmmeta['top_left_z_m'])/4;i=int(u);j=int(v);fu=u-i;fv=v-j;h=(float(hm[j,i])*(1-fu)+float(hm[j,i+1])*fu)*(1-fv)+(float(hm[j+1,i])*(1-fu)+float(hm[j+1,i+1])*fu)*fv;return h-4.547
verts=[];faces=[]
for j in range(101):
 z=-200+j*4
 for i in range(102):
  x=-202+i*4;verts.append((x,-z,height_context(x,z)))
for j in range(100):
 for i in range(101):
  x=-200+i*4;z=-198+j*4
  if abs(x)<62 and abs(z)<40:continue
  a=j*102+i;faces.append((a,a+102,a+103,a+1))
context=P.mesh('engine_heightmap_reference',verts,faces);mat=bpy.data.materials.new('context_grass');mat.use_nodes=True;mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.09,.12,.045,1);mat.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.95;context.data.materials.append(mat)
for poly in context.data.polygons:poly.use_smooth=True

def to_blender(p):return Vector((p[0],-p[2],p[1]))
def asset(name,position=(0,0,0),yaw=0):
 path=next(P.OUT.rglob(name+'.glb'));old=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(path));objs=set(bpy.context.scene.objects)-old;doc,_=read_glb(path);stem=doc['images'][0]['uri'].removesuffix('_albedo.png');mat=P.material('vista_'+name,path.parent,stem,masked=doc['materials'][0].get('alphaMode')=='MASK')
 for im in doc['images']:
  dep=(path.parent/im['uri']).resolve();key=str(dep.relative_to(P.ROOT/'game'))
  if key not in texture_dependencies:texture_dependencies[key]=hashlib.sha256(dep.read_bytes()).hexdigest()
 parent=bpy.data.objects.new('instance_'+str(len(instances)),None);bpy.context.collection.objects.link(parent)
 for o in objs:
  if o.parent is None:o.parent=parent
  if o.name.split('.')[0].endswith(('-col','-colonly')):o.hide_render=True
  if o.type=='MESH' and not o.hide_render:
   if o.name.split('.')[0] in ['granite_ledges','whitewater']:continue
   o.data.materials.clear();o.data.materials.append(mat)
 parent.location=to_blender(position);parent.rotation_euler.z=math.radians(yaw)
 instances.append({'asset':str(path.relative_to(P.ROOT/'game')),'position_m':list(position),'rotation_y_degrees':yaw,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()})
asset('falls_park');asset('liberty_bridge');rng=random.Random(872)
# Preview-only material equivalent for the engine water swap, retaining exact mesh/UVs.
texture_dependencies['assets/v2/landmarks/falls_park_foam.png']=hashlib.sha256((P.OUT/'landmarks/falls_park_foam.png').read_bytes()).hexdigest()
water=bpy.data.objects['water'];wm=bpy.data.materials.new('runtime_water_reference');wm.use_nodes=True;wn=wm.node_tree.nodes;wl=wm.node_tree.links;bs=wn.get('Principled BSDF');bs.inputs['Base Color'].default_value=(.058,.061,.034,1);bs.inputs['Roughness'].default_value=.08;bs.inputs['Specular IOR Level'].default_value=.6
tex=wn.new('ShaderNodeTexNoise');tex.inputs['Scale'].default_value=6;tex.inputs['Detail'].default_value=3;coord=wn.new('ShaderNodeTexCoord');wl.new(coord.outputs['Object'],tex.inputs['Vector']);bump=wn.new('ShaderNodeBump');bump.inputs['Strength'].default_value=.18;bump.inputs['Distance'].default_value=.04;wl.new(tex.outputs['Fac'],bump.inputs['Height']);wl.new(bump.outputs['Normal'],bs.inputs['Normal'])
fm=bpy.data.materials.new('broken_translucent_foam');fm.use_nodes=True;fn=fm.node_tree.nodes;fl=fm.node_tree.links;fb=fn.get('Principled BSDF');fb.inputs['Roughness'].default_value=.40;im=fn.new('ShaderNodeTexImage');im.image=bpy.data.images.load(str(P.OUT/'landmarks/falls_park_foam.png'));uv=fn.new('ShaderNodeUVMap');subtract=fn.new('ShaderNodeVectorMath');subtract.operation='SUBTRACT';subtract.inputs[1].default_value=(.0025,.0025,0);scale=fn.new('ShaderNodeVectorMath');scale.operation='SCALE';scale.inputs['Scale'].default_value=1/.245;fl.new(uv.outputs[0],subtract.inputs[0]);fl.new(subtract.outputs[0],scale.inputs[0]);fl.new(scale.outputs[0],im.inputs['Vector']);fl.new(im.outputs['Color'],fb.inputs['Base Color']);fl.new(im.outputs['Alpha'],fb.inputs['Alpha'])
water.data.materials.clear();water.data.materials.append(wm);water.data.materials.append(fm)
for poly in water.data.polygons:
 uv0=water.data.uv_layers.active.data[poly.loop_indices[0]].uv
 if int(uv0.x*4)==0 and int((1-uv0.y)*4)==3:poly.material_index=1

# Plant banks beyond the waterline, preserving the open central cascade.
for side in [-1,1]:
 for j in range(9):
  x=side*(26+(j%3)*8+rng.uniform(-1.5,1.5));z=12+(j//3)*11+rng.uniform(-2,2);species=['willow_oak_mature_fall','red_maple_mature_fall','southern_magnolia_mature_fall'][j%3];asset(species,(x,terrain_z(x,-z),z),rng.uniform(0,360))
 for j in range(3):
  x=side*(22+j*3);z=8+j*9;asset('dogwood_medium_fall',(x,terrain_z(x,-z),z),rng.uniform(0,360))
# Back tree row closes the finite local terrain edge without inventing architecture.
for j in range(9):
 x=-40+j*10;z=38
 if abs(x)<15:continue
 asset(['willow_oak_mature_fall','red_maple_mature_fall'][j%2],(x,terrain_z(x,-z),z),rng.uniform(0,360))
for j in range(12):
 x=-55+j*10;z=46+(j%2)*12
 if abs(x)<12:continue
 asset(['red_maple_medium_fall','willow_oak_medium_fall'][j%2],(x,height_context(x,z),z),rng.uniform(0,360))
for side in [-1,1]:
 for x,z,species in [(19,30,'red_maple_young_fall'),(22,18,'dogwood_young_fall'),(16,37,'crepe_myrtle_medium_fall')]:asset(species,(side*x,terrain_z(side*x,-z),z),rng.uniform(0,360))
position=[-7,1.75,1.0];look=[0,-3.8,25];vertical_fov=38
bpy.ops.object.camera_add(location=to_blender(position));camera=bpy.context.object;camera.rotation_euler=(to_blender(look)-camera.location).to_track_quat('-Z','Y').to_euler();camera.data.type='PERSP';camera.data.sensor_fit='VERTICAL';camera.data.sensor_height=24;camera.data.lens=24/(2*math.tan(math.radians(vertical_fov/2)));camera.data.clip_end=500
scene=bpy.context.scene;scene.camera=camera;scene.world=bpy.data.worlds.new('golden_hour');scene.world.use_nodes=True;nodes=scene.world.node_tree.nodes;links=scene.world.node_tree.links;bg=nodes.get('Background');sky=nodes.new('ShaderNodeTexSky');sky.sky_type='MULTIPLE_SCATTERING';sky.sun_elevation=math.radians(12);sky.sun_rotation=math.radians(125);sky.sun_disc=False;links.new(sky.outputs['Color'],bg.inputs['Color']);bg.inputs['Strength'].default_value=.08
sun_toward=Vector((math.cos(math.radians(125))*math.cos(math.radians(12)),math.sin(math.radians(125))*math.cos(math.radians(12)),math.sin(math.radians(12))))
bpy.ops.object.light_add(type='SUN');sun=bpy.context.object;sun.rotation_euler=(-sun_toward).to_track_quat('-Z','Y').to_euler();sun.data.energy=4.5;sun.data.angle=math.radians(1);sun.data.color=(1,.70,.44)
scene.view_settings.exposure=.35;scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=32;scene.cycles.use_denoising=True;scene.render.threads_mode='FIXED';scene.render.threads=12;scene.render.resolution_x=1600;scene.render.resolution_y=900;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.filepath=str(out/'menu_vista.png')
source=P.SOURCE/'vista/menu_vista.blend';source.parent.mkdir(exist_ok=True);bpy.ops.wm.save_as_mainfile(filepath=str(source)) if '--close' not in sys.argv else None;recipe={'version':1,'coordinate_system':'Godot right-handed Y-up; all coordinates relative to shared Liberty Bridge/Falls Park local origin and heading. Apply the same world parent transform to camera and instances.','camera':{'position_m':position,'look_at_m':look,'up':[0,1,0],'vertical_fov_degrees':vertical_fov,'aspect_ratio':'16:9','clip_near_m':.1,'clip_far_m':500},'time_of_day':'18:30','season':'fall','lighting':{'sun_elevation_degrees':12,'sun_direction_godot':[sun_toward.x,sun_toward.z,-sun_toward.y],'sun_color_linear':[1,.70,.44],'sun_energy_blender':4.5,'sky':'Multiple-scattering atmosphere without sun disk; strength .08. Authored golden-hour reference, not astronomical clock calibration.'},'instances':instances,'texture_dependencies_sha256':texture_dependencies,'terrain_context':{'source':'game/data/heightmap_4m.bin','sha256':hashlib.sha256(hmp.with_suffix('.bin').read_bytes()).hexdigest(),'metadata':'game/data/heightmap_4m.json','sampling':'4m bilinear, same world frame and minus shared model Y4.547; +/-200m cropped context, hole for accepted Falls mesh. Preview only: the engine already supplies this terrain.','surface':'Simple neutral grass reference material; engine land-use/OSM scenery supplies final surroundings.'},'reference':{'image':'menu_vista.png','renderer':'Blender Cycles CPU, 32 samples, denoised, Standard view transform, exposure +0.35','resolution':[1600,900],'source':'assets-src/vista/menu_vista.blend','water_reference':'Existing water node uses a glossy static approximation (.08 roughness) and existing foam polygons sample supplemental falls_park_foam.png with blended alpha. See its JSON UV contract.','limits':'Static imported asset materials except documented water swap. Engine animated water, wind, fog, exposure and UI compositing will differ; preserve camera/projection and placement first.'}}
(out/'menu_vista.json').write_text(json.dumps(recipe,indent=2)+'\n') if '--close' not in sys.argv else None
if '--close' in sys.argv:
 target=Vector((-.7,-17.5,-4.4));camera.location=target+Vector((1.7,2,1.5)).normalized()*3;camera.rotation_euler=(target-camera.location).to_track_quat('-Z','Y').to_euler();camera.data.lens=24/(2*math.tan(math.radians(48/2)));scene.render.filepath=str(P.EVIDENCE/'codex-falls3-close3m.png');scene.render.resolution_x=1200;scene.render.resolution_y=900;bpy.ops.wm.save_as_mainfile(filepath=str(P.SOURCE/'vista/falls3_close.blend'));(P.EVIDENCE/'codex-falls3-close-camera.json').write_text(json.dumps({'camera_blender':list(camera.location),'target_blender':list(target),'distance_m':(camera.location-target).length},indent=2)+'\n')
bpy.ops.render.render(write_still=True)
