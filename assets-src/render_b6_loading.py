"""Refresh menu/loading art using the actual shared native geometry. Blender, CPU Cycles."""
import bpy,json,math,zlib,struct
from pathlib import Path
from mathutils import Vector,Matrix
R=Path(__file__).resolve().parents[1];OUT=R/'game/ui/loading'
D=json.loads((R/'web3/public/data/native_scenery.json').read_text())
S=Matrix(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1)))
def point(p):return Vector((p[0],-p[2],p[1]))
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=20;scene.cycles.use_denoising=True
 scene.render.resolution_x=1280;scene.render.resolution_y=720;scene.render.resolution_percentage=100
 scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.32,.44,.55,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.65
 scene.view_settings.view_transform='Standard'
def asset(path,matrix=None):
 before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(path));objects=set(bpy.context.scene.objects)-before
 parent=bpy.data.objects.new('Native placement',None);bpy.context.collection.objects.link(parent)
 for o in objects:
  if not o.parent:o.parent=parent
  if o.name.endswith(('-col','-colonly')):o.hide_render=True
  if o.type=='MESH' and o.data.color_attributes:
   attr=o.data.color_attributes[0];m=bpy.data.materials.new('Native vertex colours');m.use_nodes=True
   bs=m.node_tree.nodes.get('Principled BSDF');v=m.node_tree.nodes.new('ShaderNodeVertexColor');v.layer_name=attr.name
   m.node_tree.links.new(v.outputs['Color'],bs.inputs['Base Color']);bs.inputs['Roughness'].default_value=.85
   o.data.materials.clear();o.data.materials.append(m)
 if matrix:parent.matrix_world=S@matrix@S.inverted()
 return parent
H=json.loads((R/'game/data/heightmap_4m.json').read_text());HB=zlib.decompress((R/'game/data/heightmap_4m.bin').read_bytes())
def height(x,z):
 c=int((x-H['top_left_x_m'])/4);r=int((z-H['top_left_z_m'])/4)
 return struct.unpack_from('<e',HB,2*(r*H['cols']+c))[0]
def ground(cx,cz,size=320):
 step=4;n=int(size/step)+1;verts=[];faces=[]
 for j in range(n):
  for i in range(n):
   x=cx-size/2+i*step;z=cz-size/2+j*step;verts.append(point((x,height(x,z)-.12,z)))
 for j in range(n-1):
  for i in range(n-1):
   a=j*n+i;faces.append((a,a+1,a+n+1,a+n))
 mesh=bpy.data.meshes.new('Native terrain');mesh.from_pydata(verts,[],faces);mesh.update();o=bpy.data.objects.new('Native terrain',mesh);bpy.context.collection.objects.link(o)
 mat=bpy.data.materials.new('Park lawn');mat.diffuse_color=(.18,.27,.11,1);o.data.materials.append(mat)
def cam(eye,target):
 bpy.ops.object.camera_add(location=point(eye));o=bpy.context.object;o.rotation_euler=(point(target)-o.location).to_track_quat('-Z','Y').to_euler();o.data.lens=35;bpy.context.scene.camera=o
 bpy.ops.object.light_add(type='SUN',location=(0,0,100));o=bpy.context.object;o.rotation_euler=(.6,-.4,-.7);o.data.energy=2.2;o.data.angle=.15
 bpy.ops.mesh.primitive_plane_add(size=1600,location=(0,0,-4));m=bpy.data.materials.new('Lawn');m.use_nodes=True;m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.18,.27,.11,1);bpy.context.object.data.materials.append(m)
def render(name):
 bpy.context.scene.render.filepath=str(OUT/(name+'.png'));bpy.ops.render.render(write_still=True)
reset()
asset(R/'assets-src/falls_district.glb')
lm=next(l for l in json.loads((R/'game/data/landmarks.json').read_text()) if l['id']=='liberty_bridge')
core=asset(R/'game/assets/v3/falls_core.glb');core.location=point([lm['x'],-1.53,lm['z']]);core.rotation_euler.z=math.radians(-lm['heading_deg'])
b=next(b for b in D['city'] if b['slug']=='dt_p0051_m0087');o=asset(R/'game/assets/v3/heroes/falls_tower.glb');o.location=point(b['position'])
cam([-105,34,76],[40,27,-75]);render('b6_falls_skyline')
reset()
for k in D['kits']:
 p=k['matrix'];x,z=p[12],p[14]
 if -410<x<-170 and 850<z<980:
  m=Matrix(tuple(tuple(p[col*4+row] for col in range(4)) for row in range(4)))
  asset(R/'game/assets'/k['source'],m)
ground(-292,910)
cam([-284,21,878],[-292,20,938]);render('b6_mchan_homes')
