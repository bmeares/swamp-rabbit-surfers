"""Render GLB deliveries with a 12-degree warm sun, using Cycles CPU."""
from pathlib import Path
import sys,math,json,struct
import bpy
from mathutils import Vector,Quaternion,Matrix
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
args=sys.argv[sys.argv.index('--')+1:];names=args
P.reset()
for i,item in enumerate(names):
    name,_,clip=item.partition('@')
    if name.startswith('rider_') and not clip:clip='idle'
    if name in ('slim','average','athletic','sturdy') and not clip:clip='idle'
    path=next(P.OUT.rglob(name+'.glb'))
    before=set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    objs=set(bpy.context.scene.objects)-before
    # Blender creates an auxiliary Icosphere for armature display; it is not GLB geometry.
    for o in list(objs):
        if o.type=='MESH' and o.name.startswith('Icosphere') and o.parent is None and not o.data.materials:
            objs.remove(o);bpy.data.objects.remove(o,do_unlink=True)
    if clip=='doors_open' and name=='greenlink_bus':
        rig=next(o for o in objs if o.type=='ARMATURE')
        for name_door in ('door_front','door_rear'):
            bone=rig.pose.bones[name_door];bone.rotation_mode='QUATERNION';bone.rotation_quaternion=Quaternion((0,1,0),1.1)
    elif clip and not clip.startswith('choices_') and clip not in ('cascade','reverse','rock5m','night','patio','field','stands','interior','mound','street','200m','night200m','docked','nightstreet','nightrear','wind90'):
        rig=next(o for o in objs if o.type=='ARMATURE')
        action=next(a for a in bpy.data.actions if a.name==clip or a.name.startswith(clip+'_'))
        rig.animation_data_create();rig.animation_data.action=action;rig.animation_data.action_slot=action.slots[0]
        bpy.context.scene.frame_set(7)
    if name in ('bike','ebike','trishaw') and any('@pedal' in n for n in names):
        rig=next(o for o in objs if o.type=='ARMATURE')
        bone=rig.pose.bones['crank'];bone.rotation_mode='QUATERNION';bone.rotation_quaternion=Quaternion((0,1,0),-math.tau*6/24)
    if clip=='wind90':
        next(o for o in objs if o.name.split('.')[0]=='wind_axis').rotation_euler.z=math.pi/2
    for o in objs:
        if o.parent is None:
            if any(n.endswith('@docked') for n in names):
                if name=='bcycle_bike':o.location+=Vector((-2,-.72,0))
            elif (any('@' in n for n in names) and any(n in ('bike','ebike','trishaw','jetpack') for n in names)) or ('falls_park' in names and 'liberty_bridge' in names) or 'hammock' in names or any(n.startswith('kgmu_hangar') for n in names):
                if name.startswith('rider_') and 'hammock' in names:o.matrix_world=Matrix.Rotation(math.pi/2,4,'Z')@o.matrix_world;o.location.z-=.29
                if name=='airplane' and any(n.startswith('kgmu_hangar') for n in names):o.location.z+=.15
            elif path.parent.name=='foliage':o.location.x+=i*(20 if 'mature' in name else 13 if any(s in name for s in ['young','medium']) else 1.6)
            elif path.parent.name=='npc':o.location.x+=i*1.0
            else:
                spacing=60 if name.startswith('unity_park_bridge') else 27 if name.startswith('mill_') else 20 if name.startswith('house_ranch') else 13 if path.parent.name=='buildings' else 5.5 if path.parent.name=='roads' else 2.5
                o.location+=Vector((i*spacing,0,0) if path.parent.name=='buildings' else ((i%3)*spacing,(i//3)*spacing,0))
        if o.name.split('.')[0].endswith(('-col','-colonly')):o.hide_render=True
    for o in objs:
        if o.type!='MESH' or o.hide_render:continue
        raw=path.read_bytes();njson=struct.unpack_from('<I',raw,12)[0];doc=json.loads(raw[20:20+njson]);stem=doc['images'][0]['uri'].removesuffix('_albedo.png')
        if doc.get('extras',{}).get('neighborhood_selectable'):continue
        if doc.get('extras',{}).get('falls_revision') in ['3','3b'] and o.name.split('.')[0] in ['granite_ledges','whitewater']:continue
        if doc.get('extras',{}).get('storefront_revision')=='b':
            if clip.startswith('choices_') and o.name.split('.')[0] in ('sign','awning'):
                selected=[int(v) for v in clip.split('_')[1:]];is_sign=o.name.split('.')[0]=='sign';cell=selected[0] if is_sign else 24+selected[1];default=0 if is_sign else 24
                for loop in o.data.uv_layers.active.data:
                    loop.uv.x+=(cell%4-default%4)*.25;loop.uv.y-=(cell//4-default//4)*.125
            continue
        mat=P.material('preview_'+name,path.parent,stem,masked=doc['materials'][0].get('alphaMode')=='MASK')
        strength=doc['materials'][0].get('extensions',{}).get('KHR_materials_emissive_strength',{}).get('emissiveStrength',1)
        if strength!=1:
            mat.node_tree.nodes.get('Principled BSDF').inputs['Emission Strength'].default_value=strength
            emission_uri=doc['images'][doc['textures'][doc['materials'][0]['emissiveTexture']['index']]['source']]['uri']
            next(n for n in mat.node_tree.nodes if n.label=='emissive').image=bpy.data.images.load(str(path.parent/emission_uri),check_existing=True)
        if path.parent.name=='npc':
            nodes=mat.node_tree.nodes;links=mat.node_tree.links;bsdf=nodes.get('Principled BSDF')
            base=bsdf.inputs['Base Color'].links[0].from_socket
            vc=nodes.new('ShaderNodeVertexColor');vc.layer_name=o.data.color_attributes[0].name
            sep=nodes.new('ShaderNodeSeparateColor');links.new(vc.outputs['Color'],sep.inputs[0])
            tint=nodes.new('ShaderNodeMixRGB');tint.blend_type='MULTIPLY';links.new(sep.outputs[0],tint.inputs[0]);links.new(base,tint.inputs[1])
            tint.inputs[2].default_value={'slim':(.55,.75,.90,1),'average':(.38,.70,.50,1),'athletic':(.85,.45,.20,1),'sturdy':(.52,.32,.68,1)}[name]
            links.new(tint.outputs[0],bsdf.inputs['Base Color'])
        o.data.materials.clear();o.data.materials.append(mat)
bpy.context.view_layer.update()
deps=bpy.context.evaluated_depsgraph_get()
pts=[o.evaluated_get(deps).matrix_world@Vector(v) for o in bpy.context.scene.objects if o.type=='MESH' and not o.hide_render for v in o.evaluated_get(deps).bound_box]
lo=Vector([min(v[i] for v in pts) for i in range(3)]);hi=Vector([max(v[i] for v in pts) for i in range(3)])
center=(lo+hi)/2;size=max(hi-lo)
bpy.ops.mesh.primitive_plane_add(size=size*200,location=(0,0,lo.z-.0015))
mat=bpy.data.materials.new('preview_ground');mat.use_nodes=True;mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.15,.105,.055,1);mat.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.9;bpy.context.object.data.materials.append(mat)
bpy.ops.object.camera_add(location=center+Vector((1.5,1.8,.9))*size)
cam=bpy.context.object;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=size*(1.85 if names[0]=='axis_probe' else (1.02 if names[0]=='liberty_bridge' or names[0].startswith('unity_park_bridge') else 1.42));cam.data.clip_end=size*300
if len(names)>1 and all(n.startswith(('storefront_','mill_','house_')) for n in names):
    cam.location=center+Vector((.45,3,1.0))*size;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.ortho_scale=size*1.20
if len(names)>1 and path.parent.name=='foliage':
    cam.location=center+Vector((.12,3,.8))*size;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.ortho_scale=size*1.20
if len(names)>1 and all(n.startswith('lamp_post_') for n in names):cam.data.ortho_scale=size*1.8
if names[0]=='fluor_field':cam.data.ortho_scale=size*1.15
if names[0]=='falls_park@cascade':
    center=Vector((0,-20,-4));cam.location=center+Vector((24,35,24));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.ortho_scale=40
elif names[0]=='falls_park@rock5m':
    center=bpy.data.objects['rock_review'].matrix_world.translation;cam.location=center+Vector((-1,1,3)).normalized()*5;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=38
elif names[0].endswith(('@reverse','@nightrear')):
    cam.location=center+Vector((-1.5,-1.8,.95))*size;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler()
elif names[0]=='swamp_rabbit_cafe@patio':
    center=Vector((-1,3.8,1.8));cam.location=Vector((6,10.8,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
elif names[0].startswith('storefront_') and names[0].endswith('@street'):
    center=Vector((0,4.8,3.8));cam.location=Vector((8.2,15,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
elif names[0].startswith('mill_wing_') and names[0].endswith('@street'):
    center=Vector((0,5.8,4));cam.location=Vector((11,22,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
elif names[0].startswith('mill_main_') and names[0].endswith('@street'):
    center=Vector((0,8,7.4));cam.location=Vector((19,33,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
elif names[0]=='mill_tower@street':
    center=Vector((0,3,10));cam.location=Vector((12,24,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
elif names[0]=='mill_tower@200m':
    center=Vector((0,0,13.375));cam.location=Vector((100,math.sqrt(30000),1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=50
elif names[0].startswith('house_') and names[0].endswith('@street'):
    style=names[0].split('@')[0].removeprefix('house_').removesuffix('_alt').removesuffix('_lod1');from neighborhood_houses import STYLES
    depth=STYLES[style]['size'][1] if style in STYLES else {'craftsman':10,'shotgun':14,'ranch':9,'victorian':12}[style];height=5.3 if style in ('victorian','queen_anne','foursquare','colonial') else 3
    center=Vector((0,depth/2,height));cam.location=Vector((12 if style!='ranch' else 16,depth/2+22,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=32
elif names[0].startswith('lamp_post_cobra') and names[0].endswith('@night200m'):
    center=Vector((0,2.45,6));cam.location=Vector((100,2.45+math.sqrt(30000),1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=50
elif names[0].startswith('lamp_post_cobra') and names[0].endswith('@street'):
    center=Vector((0,2.45,7.8));cam.location=Vector((4,8,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=32
elif names[0].endswith('@street') and names[0].split('@')[0] in ('childrens_museum_upstate','upcountry_history_museum','greenville_county_museum_of_art','sigal_music_museum'):
    nm=names[0].split('@')[0];center=Vector((0,10,5));cam.location=Vector((21,35,1.75));cam.data.lens=25
    if nm=='sigal_music_museum':center=Vector((0,4,4));cam.location=Vector((20,27,1.75))
    if nm=='upcountry_history_museum':center=Vector((3,10,9));cam.location=Vector((22,38,1.75));cam.data.lens=23
    cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP'
elif names[0]=='hughes_main_library@street':
    center=Vector((0,12,6));cam.location=Vector((13,34,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
elif names[0]=='peace_center@street':
    center=Vector((-2,17,6));cam.location=Vector((25,42,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
elif names[0]=='fluor_field@field':
    center=Vector((-16,27,4));cam.location=Vector((12,-36,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
elif names[0]=='fluor_field@stands':
    center=Vector((-10,-71,4));cam.location=Vector((14,-32,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
elif names[0]=='fluor_field@mound':
    center=Vector((0,-70,3.5));cam.location=Vector((0,-23.6,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
elif names[0]=='fluor_field@street':
    center=Vector((-78,23,3));cam.location=Vector((-103,7,2));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
elif names[0].startswith('unity_park_bridge') and names[0].endswith('@nightstreet'):
    center=Vector((12,0,1.1));cam.location=Vector((0,0,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=32
elif names[0]=='liberty_bridge@nightstreet':
    center=Vector((12,-.8,1.3));cam.location=Vector((0,-1.0,1.75));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=32
elif names[0]=='kgmu_hangar_large@interior':
    center=Vector((0,0,3.6));cam.location=Vector((12,28,2.2));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
elif names[0]=='kgmu_hangar@interior':
    center=Vector((0,0,2));cam.location=Vector((7,17,2.2));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='PERSP';cam.data.lens=25
scene=bpy.context.scene;scene.camera=cam
bpy.ops.object.light_add(type='SUN',location=(0,0,size*3));sun=bpy.context.object
sun.rotation_euler=Vector((math.cos(3.95)*math.cos(math.radians(12)),math.sin(3.95)*math.cos(math.radians(12)),-math.sin(math.radians(12)))).to_track_quat('-Z','Y').to_euler()
sun.data.energy=4.5;sun.data.angle=math.radians(1);sun.data.color=(1,.66,.37)
scene.world=bpy.data.worlds.new('golden_hour_sky');scene.world.use_nodes=True
scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.60,.55,.45,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.42
if names[0].endswith(('@night','@night200m','@nightstreet','@nightrear')):
    sun.data.energy=.025;sun.data.color=(.35,.45,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.015
scene.view_settings.exposure=1.15
scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=32;scene.cycles.use_denoising=False
scene.render.threads_mode='FIXED';scene.render.threads=12
scene.render.resolution_x=1200 if len(names)>1 else 900;scene.render.resolution_y=900;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG';scene.render.filepath=str(P.EVIDENCE/('codex-preview-'+('bridge-falls' if 'falls_park' in names and 'liberty_bridge' in names else 'hammock-rider' if 'hammock' in names and len(names)>1 else names[0])+'.png'))
scene.cycles.transparent_max_bounces=16
bpy.ops.render.render(write_still=True)
