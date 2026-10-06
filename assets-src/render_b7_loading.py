"""Offline Ultra menu art from authored Godot assets and exact native placements.
Run after tools/bake_b7_render_scenes.gd: blender -b -t 12 -P this_file.
"""
import bpy,json,math,zlib,struct,os
from pathlib import Path
from mathutils import Vector,Matrix
R=Path(__file__).resolve().parents[1];OUT=R/'game/ui/loading';Q=R/'build/b7-qa'
D=json.loads((R/'web3/public/data/native_scenery.json').read_text())
TREES=json.loads((Q/'render_trees.json').read_text())
LMS=json.loads((R/'game/data/landmarks.json').read_text())
S=Matrix(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1)))
def point(p):return Vector((p[0],-p[2],p[1]))
def matrix(p):return Matrix(tuple(tuple(p[col*4+row] for col in range(4)) for row in range(4)))
cache={}
def reset():
 global cache
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False);cache={}
 scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=64;scene.cycles.use_denoising=True
 scene.render.resolution_x=1920;scene.render.resolution_y=1080;scene.render.resolution_percentage=100
 scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.36,.51,.68,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.35
 scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.055,.27,.75,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.85
 scene.view_settings.view_transform='AgX';scene.view_settings.exposure=.0
def compatible_glb(path):
 raw=path.read_bytes()
 if raw[:4]!=b'glTF':return path
 length,kind=struct.unpack_from('<II',raw,12)
 doc=json.loads(raw[20:20+length])
 if 'KHR_node_visibility' not in doc.get('extensionsUsed',[]):return path
 for key in ['extensionsUsed','extensionsRequired']:
  if key in doc:doc[key]=[e for e in doc[key] if e!='KHR_node_visibility']
 for node in doc.get('nodes',[]):node.get('extensions',{}).pop('KHR_node_visibility',None)
 encoded=json.dumps(doc,separators=(',',':')).encode();encoded+=b' '*((-len(encoded))%4)
 body=struct.pack('<II',len(encoded),kind)+encoded+raw[20+length:]
 out=Q/('blender_'+path.stem+'.glb');out.write_bytes(b'glTF'+struct.pack('<II',2,12+len(body))+body);return out

def asset(path,xf=None):
 path=Path(path)
 if not path.exists():return None
 if path not in cache:
  before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(compatible_glb(path)));objects=set(bpy.context.scene.objects)-before
  parent=bpy.data.objects.new('Native placement',None);bpy.context.collection.objects.link(parent)
  for o in objects:
   if not o.parent:o.parent=parent
   if o.name.endswith(('-col','-colonly')) or '_night_lights' in o.name:o.hide_render=True
   if o.type=='MESH':
    for m in o.data.materials:
     if not m or not m.use_nodes:continue
     bs=m.node_tree.nodes.get('Principled BSDF')
     if bs:
      for link in list(bs.inputs['Metallic'].links):m.node_tree.links.remove(link)
      bs.inputs['Metallic'].default_value=0
    if 'cascade_sheets' in o.name or o.name=='water':
     o.data.materials.clear();o.data.materials.append(material('White cascade' if 'cascade' in o.name else 'Reedy water',(.9,.94,.95) if 'cascade' in o.name else (.08,.25,.22),.55 if 'cascade' in o.name else .18))
   if o.type=='MESH' and '/foliage/' in str(path):
    for m in o.data.materials:
     if not m or not m.use_nodes:continue
     bs=m.node_tree.nodes.get('Principled BSDF')
     if bs:
      for link in list(bs.inputs['Metallic'].links):m.node_tree.links.remove(link)
      bs.inputs['Metallic'].default_value=0
     for tex in m.node_tree.nodes:
      if tex.type=='TEX_IMAGE' and tex.image and 'foliage_atlas_albedo' in tex.image.name:
       tex.image=bpy.data.images.load(str(R/'game/assets/v2/foliage/foliage_atlas_summer_albedo.png'),check_existing=True)
       if bs:
        for link in list(bs.inputs['Base Color'].links):m.node_tree.links.remove(link)
        m.node_tree.links.new(tex.outputs['Color'],bs.inputs['Base Color'])
   if o.type=='MESH' and o.data.color_attributes:
    attr=o.data.color_attributes[0]
    for m in o.data.materials:
     if not m or not m.use_nodes:continue
     bs=m.node_tree.nodes.get('Principled BSDF')
     if bs and (not bs.inputs['Base Color'].is_linked or path.stem=='rectangular_gazebo'):
      for link in list(bs.inputs['Base Color'].links):m.node_tree.links.remove(link)
      v=m.node_tree.nodes.new('ShaderNodeVertexColor');v.layer_name=attr.name;m.node_tree.links.new(v.outputs['Color'],bs.inputs['Base Color'])
  cache[path]=(parent,objects)
 else:
  template,objects=cache[path];parent=template.copy();bpy.context.collection.objects.link(parent)
  clones={o:o.copy() for o in objects}
  for o,c in clones.items():
   bpy.context.collection.objects.link(c);c.parent=clones.get(o.parent,parent);c.matrix_local=o.matrix_local.copy()
 if xf:parent.matrix_world=S@xf@S.inverted()
 return parent
H=json.loads((R/'game/data/heightmap_4m.json').read_text());HB=zlib.decompress((R/'game/data/heightmap_4m.bin').read_bytes())
def height(x,z):
 c=max(0,min(H['cols']-1,int((x-H['top_left_x_m'])/4)));r=max(0,min(H['rows']-1,int((z-H['top_left_z_m'])/4)))
 return struct.unpack_from('<e',HB,2*(r*H['cols']+c))[0]
def material(name,color,rough=.9):
 m=bpy.data.materials.new(name);m.use_nodes=True;bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(*color,1);bs.inputs['Roughness'].default_value=rough;return m
def ground(cx,cz,size=650,hole=False):
 name='falls' if hole else ('unity' if cx < -1000 else 'mchan')
 sampled=struct.unpack('<'+str(326*326)+'f',(Q/(name+'_heights.bin')).read_bytes())
 step=2;n=int(size/step)+1;verts=[];faces=[]
 fx=matrix(D['landmarks']['falls_park']).inverted()
 for j in range(n):
  for i in range(n):
   x=cx-size/2+i*step;z=cz-size/2+j*step;verts.append(point((x,sampled[j*n+i],z)))
 for j in range(n-1):
  for i in range(n-1):
   a=j*n+i;p=verts[a];local=fx@Vector((p.x,p.z,-p.y))
   if hole and abs(local.x)<64 and abs(local.z)<43:continue
   faces.append((a,a+1,a+n+1,a+n))
 mesh=bpy.data.meshes.new('Surveyed terrain');mesh.from_pydata(verts,[],faces);mesh.update();o=bpy.data.objects.new('Surveyed terrain',mesh);bpy.context.collection.objects.link(o);o.data.materials.append(material('Park lawn',(.16,.27,.075)))
def populate(cx,cz,radius=250):
 for k in D['kits']:
  p=k['matrix']
  if math.hypot(p[12]-cx,p[14]-cz)<radius:asset(R/'game/assets'/k['source'],matrix(p))
 for b in D['city']:
  p=b['position']
  if math.hypot(p[0]-cx,p[2]-cz)>radius or b['slug']=='dt_m0113_p0098':continue
  path=R/'game'/b['path'][6:]
  xf=Matrix.Translation(Vector(p));asset(path,xf)
 for lm in LMS:
  if math.hypot(lm['x']-cx,lm['z']-cz)>radius or lm.get('hidden'):continue
  path=R/'game'/lm.get('model','res://missing')[6:]
  if lm['id']=='falls_park':path=R/'game/assets/v3/falls_core.glb'
  if lm['id'] in D['landmarks']:asset(path,matrix(D['landmarks'][lm['id']]))
 count=0
 for t in TREES:
  p=t['p'];distance=math.hypot(p[0]-cx,p[2]-cz)
  if distance>170:continue
  path=R/'game/assets/v2/foliage'/(t['species']+'.glb')
  xf=Matrix.Translation(Vector(p))@Matrix.Rotation(t['yaw'],4,'Y')@Matrix.Scale(t['scale'],4)
  asset(path,xf);count+=1
 print('Ultra trees',count,flush=True)
def cam(eye,target,lens=38):
 bpy.ops.object.camera_add(location=point(eye));o=bpy.context.object;o.rotation_euler=(point(target)-o.location).to_track_quat('-Z','Y').to_euler();o.data.lens=lens;bpy.context.scene.camera=o
 bpy.ops.object.light_add(type='SUN',location=(0,0,100));o=bpy.context.object;o.rotation_euler=(.5,-.5,-.8);o.data.energy=2.4;o.data.angle=.09
 scene=bpy.context.scene;scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGB'
def render(name):
 bpy.context.scene.render.filepath=str(OUT/(name+'.png'));bpy.ops.render.render(write_still=True)
if 'falls' in os.getenv('SRS_ART_SCENES','falls,unity,mchan'):
 reset();ground(-25,45,hole=True);asset(Q/'falls_ground.glb');asset(R/'assets-src/falls_district.glb');populate(-25,45,340)
 cam([-110,22,196],[-25,13,100],28);render('b7_falls_ultra')
if 'unity' in os.getenv('SRS_ART_SCENES','falls,unity,mchan'):
 reset();ground(-1060,-710);asset(Q/'unity_ground.glb');populate(-1060,-710,300)
# Native river ribbon and both actual Unity bridge models sit in their surveyed frame.
 cam([-1070,12,-606],[-1034,7,-650],35);render('b7_unity_ultra')
if 'mchan' in os.getenv('SRS_ART_SCENES','falls,unity,mchan'):
 reset();ground(-292,911);asset(Q/'mchan_ground.glb');populate(-292,911,220)
 cam([-308,25,884],[-308,24,935],32);render('b7_mchan_ultra')
