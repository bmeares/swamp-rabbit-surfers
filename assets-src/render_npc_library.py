"""Review selectable NPC combinations in warm light, with independent RGB palette tints."""
from pathlib import Path
import sys,math,json,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
args=sys.argv[sys.argv.index('--')+1:];clip=args[0] if args else 'idle';prototype='--prototype' in args;faces_only='--faces' in args
lineup=[
 ('slim_female','oval','long','sundress','#E5B695','#34251C','#52778B'),
 ('average_male','round','curls','business','#795035','#18120F','#687FA0'),
 ('athletic_female','angular','ponytail','cycling','#C58C64','#573520','#B95743'),
 ('sturdy_male','angular','bald','uniform','#DFAD84','#3D281A','#537354'),
 ('child','round','crop','casual','#B97F54','#201610','#DCB83D'),
 ('elder','angular','bald','business','#D9A67E','#B1ACA1','#806254'),
 ('slim_male','angular','cap','uniform','#624027','#19120F','#355779'),
 ('average_female','round','bob','hoodie','#E5C1A2','#AF7A3B','#795C8F'),
 ('athletic_male','oval','crop','cycling','#8F5936','#221712','#659297'),
 ('sturdy_female','oval','curls','sundress','#AC7048','#291D19','#A45471'),
 ('average_female','angular','ponytail','business','#764A31','#231A16','#75986E'),
 ('average_male','oval','long','casual','#D6A684','#BCA56D','#51687F')]
if prototype:lineup=[('average_female','round','bob','business','#E5B695','#573520','#52778B'),('child','round','crop','casual','#B97F54','#201610','#DCB83D')]
if faces_only:lineup=[('average_'+sex,face,'bald','casual','#DDAA82','#39271B','#52778B') for sex in ['male','female'] for face in ['oval','round','angular']]
if '--lod' in args:lineup=[(name+'_lod1',*rest) for name,*rest in lineup]
def color(h):
    a=[int(h[i:i+2],16)/255 for i in [1,3,5]];return tuple(t/12.92 if t<=.04045 else ((t+.055)/1.055)**2.4 for t in a)+(1,)
P.reset()
for i,(name,face,hair,outfit,skin_tint,hair_tint,outfit_tint) in enumerate(lineup):
    before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(P.OUT/'npc'/(name+'.glb')));objs=set(bpy.context.scene.objects)-before
    for o in list(objs):
        if o.type=='MESH' and o.name.startswith('Icosphere') and not o.data.materials:objs.remove(o);bpy.data.objects.remove(o,do_unlink=True)
    rig=next(o for o in objs if o.type=='ARMATURE')
    # Each import has its own scale/proportions and therefore must use its own action slot.
    if clip=='rest':
        rig.animation_data_clear()
        for bone in rig.pose.bones:bone.matrix_basis.identity()
    else:
        own=[a for a in bpy.data.actions if a.name==clip or a.name.startswith(clip+'.')]
        action=own[-1];rig.animation_data_create();rig.animation_data.action=action;rig.animation_data.action_slot=action.slots[0];bpy.context.scene.frame_set(7)
    for o in objs:
        if o.parent is None:o.location.x+=i*(.42 if faces_only else .86)
        if o.type!='MESH':continue
        base=o.name.split('.')[0]
        o.hide_render=base not in ('body','face_'+face,'hair_'+hair,'outfit_'+outfit)
        if o.hide_render:continue
        mat=P.material('preview_'+str(i)+'_'+base,P.OUT/'npc','npc_atlas');nodes=mat.node_tree.nodes;links=mat.node_tree.links;bsdf=nodes['Principled BSDF'];value=bsdf.inputs['Base Color'].links[0].from_socket
        vc=nodes.new('ShaderNodeVertexColor');vc.layer_name=o.data.color_attributes[0].name;sep=nodes.new('ShaderNodeSeparateColor');links.new(vc.outputs[0],sep.inputs[0])
        for channel,h in enumerate([outfit_tint,skin_tint,hair_tint]):
            mix=nodes.new('ShaderNodeMixRGB');mix.blend_type='MULTIPLY';links.new(sep.outputs[channel],mix.inputs[0]);links.new(value,mix.inputs[1]);mix.inputs[2].default_value=color(h);value=mix.outputs[0]
        links.new(value,bsdf.inputs['Base Color']);o.data.materials.clear();o.data.materials.append(mat)
bpy.context.view_layer.update();deps=bpy.context.evaluated_depsgraph_get();pts=[o.evaluated_get(deps).matrix_world@Vector(v) for o in bpy.context.scene.objects if o.type=='MESH' and not o.hide_render for v in o.evaluated_get(deps).bound_box];lo=Vector([min(p[i] for p in pts) for i in range(3)]);hi=Vector([max(p[i] for p in pts) for i in range(3)]);center=(lo+hi)/2;size=max(hi-lo)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.006));ground=bpy.context.object;mat=bpy.data.materials.new('ground');mat.use_nodes=True;mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.15,.105,.055,1);ground.data.materials.append(mat)
bpy.ops.object.camera_add(location=center+Vector((.14,1.8,.55))*size);cam=bpy.context.object;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=size*1.16
if faces_only:
    center=Vector((1.05,0,1.64));cam.location=center+Vector((0,3,0));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=40
scene=bpy.context.scene;scene.camera=cam;bpy.ops.object.light_add(type='SUN');sun=bpy.context.object;sun.rotation_euler=Vector((-.67,-.71,-math.sin(math.radians(12)))).to_track_quat('-Z','Y').to_euler();sun.data.energy=4.5;sun.data.color=(1,.66,.37);sun.data.angle=.017
scene.world=bpy.data.worlds.new('warm_sky');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.60,.55,.45,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.42;scene.view_settings.exposure=1.15
scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=32;scene.cycles.use_denoising=False;scene.render.threads_mode='FIXED';scene.render.threads=12;scene.render.resolution_x=1200 if prototype else 3000;scene.render.resolution_y=1200 if prototype else 1000;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.filepath=str(P.EVIDENCE/(('codex-npc-lod1-' if '--lod' in args else 'codex-npc-c-')+('faces-3m-' if faces_only else 'prototype-' if prototype else 'lineup-')+clip+'.png'));bpy.ops.render.render(write_still=True)
