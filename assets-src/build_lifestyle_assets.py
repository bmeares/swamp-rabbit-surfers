"""Original beveled furniture and loading renders, exported for both engines.
Run: blender --background --python assets-src/build_lifestyle_assets.py
"""
import bpy, math, json
from pathlib import Path
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'game/assets/v3/interiors';OUT.mkdir(parents=True,exist_ok=True)
ART=ROOT/'game/ui/loading';ART.mkdir(parents=True,exist_ok=True)
D=json.loads((ROOT/'game/data/lifestyle.json').read_text())
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
def mat(name,color,rough=.7):
 m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
 p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*color,1);p.inputs['Roughness'].default_value=rough
 return m
def rgb(hex):return tuple(int(hex[i:i+2],16)/255 for i in (1,3,5))
wood=mat('Warm oak',rgb('#9a704e'));linen=mat('Linen',rgb('#a8b59c'),.95);dark=mat('Walnut',rgb('#855c3d'));leaf=mat('Leaves',rgb('#48724e'));clay=mat('Terracotta',rgb('#b87e62'))
metal=mat('Brushed metal',(.16,.17,.18),.4)
def box(name,at,size,m,bevel=.035):
 bpy.ops.mesh.primitive_cube_add(size=1,location=at);o=bpy.context.object;o.name=name;o.dimensions=size
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(m)
 b=o.modifiers.new('Soft edges','BEVEL');b.width=min(bevel,min(size)/3);b.segments=3
 bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_apply(modifier=b.name)
 for p in o.data.polygons:p.use_smooth=True
 n=o.modifiers.new('Weighted normals','WEIGHTED_NORMAL');n.keep_sharp=True
 return o
def model(kind):
 if kind=='sofa':
  box('Upholstered base',(0,0,.22),(2.05,.84,.3),linen)
  for x in [-.52,.52]:box('Seat cushion',(x,-.05,.41),(.98,.76,.16),linen,.065)
  box('Padded back',(0,.36,.53),(2.1,.16,.25),linen)
  for x in [-1.02,1.02]:box('Arm',(x,0,.42),(.16,.9,.32),linen)
  for x in [-.85,.85]:
   for y in [-.32,.32]:box('Oak foot',(x,y,.07),(.09,.09,.14),wood,.015)
 elif kind=='table':
  box('Solid oak top',(0,0,.66),(1.1,.8,.08),wood)
  for x in [-.43,.43]:
   for y in [-.28,.28]:box('Tapered leg',(x,y,.32),(.065,.065,.64),dark,.012)
 elif kind=='shelf':
  for x in [-.51,.51]:box('Case side',(x,0,.85),(.075,.35,1.7),dark)
  box('Case backing',(0,.145,.85),(1.1,.04,1.7),dark)
  for z in [.08,.49,.9,1.31,1.66]:box('Shelf',(0,0,z),(1.1,.35,.07),wood,.015)
  colors=[mat('Book '+str(i),rgb(c)) for i,c in enumerate(['#425c67','#a46c54','#d2bd88','#597455'])]
  for row in range(3):
   for i in range(7):box('Book',(-.42+i*.13,-.04,.12+row*.41+.13),(.095,.21,.26+(i%2)*.025),colors[i%4],.008)
 elif kind=='plant':
  bpy.ops.mesh.primitive_cone_add(vertices=20,radius1=.13,radius2=.19,depth=.28,location=(0,0,.14));bpy.context.object.data.materials.append(clay)
  for i in range(9):
   angle=i*2.4;bpy.ops.mesh.primitive_uv_sphere_add(segments=12,ring_count=6,radius=1,location=(math.cos(angle)*.12,math.sin(angle)*.12,.44+i*.027));o=bpy.context.object;o.scale=(.16,.07,.2);o.rotation_euler[2]=angle;o.data.materials.append(leaf)
 elif kind=='rug':box('Woven rug',(0,0,.015),(2.5,1.7,.03),clay,.01)
 elif kind=='chair':
  box('Seat',(0,0,.44),(.7,.7,.08),clay)
  box('Back',(0,.3,.69),(.7,.09,.5),clay)
  for x in [-.26,.26]:
   for y in [-.26,.26]:box('Leg',(x,y,.22),(.06,.06,.44),metal,.008)
def export(kind):
 reset();model(kind);bpy.ops.object.select_all(action='SELECT')
 bpy.ops.export_scene.gltf(filepath=str(OUT/(kind+'.glb')),export_format='GLB',use_selection=True,export_apply=True)
for kind in [f['id'] for f in D['furniture']]+['chair']:export(kind)

def camera(at,target):
 bpy.ops.object.camera_add(location=at);c=bpy.context.object;c.rotation_euler=(Vector(target)-c.location).to_track_quat('-Z','Y').to_euler();c.data.lens=26;bpy.context.scene.camera=c

def light(at,energy,color,size):
 bpy.ops.object.light_add(type='AREA',location=at);l=bpy.context.object;l.data.energy=energy;l.data.color=color;l.data.shape='DISK';l.data.size=size;l.rotation_euler=(Vector((0,0,.5))-l.location).to_track_quat('-Z','Y').to_euler()
def render(name):
 s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.samples=24;s.cycles.use_denoising=True
 s.render.resolution_x=1280;s.render.resolution_y=720;s.render.resolution_percentage=100;s.render.image_settings.file_format='PNG';s.render.filepath=str(ART/(name+'.png'))
 s.world.color=(.22,.24,.27);bpy.ops.render.render(write_still=True)
reset();wall=mat('Warm plaster',rgb('#e7dcc8'));floor=mat('Floor',rgb('#ad8b63'))
box('Floor',(0,0,-.12),(12,10,.24),floor)
box('Back wall',(0,5,1.6),(12,.2,3.2),wall);box('Side wall',(-6,0,1.6),(.2,10,3.2),wall)
for x in range(-5,6):box('Board joint',(x,0,.006),(.018,10,.012),dark,.001)
for kind,at in [('sofa',(-2,1,0)),('table',(-2,-.5,0)),('rug',(-2,-.4,0)),('shelf',(2,4.65,0)),('plant',(-4.8,3,0)),('chair',(1,0,0))]:
 before=set(bpy.data.objects);model(kind)
 for o in set(bpy.data.objects)-before:o.location+=Vector(at)
light((-3,-4,5),950,(1,.81,.58),4);light((4,0,5),500,(.72,.82,1),5);camera((4,-6,3.2),(-1,1,1));render('b5_home_sunrise')
reset();box('Stage',(0,2,.18),(9,3,.36),dark);box('Back curtain',(0,4,2),(12,.1,4),clay)
box('Microphone',(0,1.8,1.05),(.04,.04,1.7),metal)
for x in [-4,-2,0,2,4]:
 for y in [-3.8,-2.4,-1]:
  before=set(bpy.data.objects);model('chair')
  for o in set(bpy.data.objects)-before:o.location+=Vector((x,y,0))
light((-3,0,5),1000,(1,.64,.3),3);light((3,0,5),1000,(.4,.55,1),3);camera((5,-6,3.8),(0,2,1));render('b5_concert_evening')
print('LIFESTYLE ASSETS COMPLETE')
