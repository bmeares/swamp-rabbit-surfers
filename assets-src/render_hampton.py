"""Hampton delivered-GLB overview and ground-level CPU visual review."""
from pathlib import Path
import sys,math,json,hashlib
import bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
E=P.ROOT/'.claude/mailbox/game-v2-polish/evidence'
views=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['overview','entry','courtyard','lod1']
for view in views:
    P.reset();name='hampton_station'+('_lod1' if view=='lod1' else '');path=P.OUT/'landmarks'/f'{name}.glb'
    bpy.ops.import_scene.gltf(filepath=str(path));mat=P.material('hampton_preview',path.parent,'hampton_station')
    for o in bpy.context.scene.objects:
        if o.type=='MESH':
            if o.name.endswith('-colonly'):o.hide_render=True
            else:o.data.materials.clear();o.data.materials.append(mat)
    bpy.ops.mesh.primitive_plane_add(size=1600,location=(0,0,-.03));mat=bpy.data.materials.new('ground');mat.diffuse_color=(.15,.14,.08,1);bpy.context.object.data.materials.append(mat)
    mat.use_nodes=True;mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(.045,.10,.018,1)
    bpy.ops.object.camera_add();cam=bpy.context.object
    if view in ['overview','lod1']:
        cam.location=(178,205,155);target=Vector((18,-15,4));cam.data.type='ORTHO';cam.data.ortho_scale=270
    elif view=='entry':
        cam.location=(-17,110,1.75);target=Vector((-25,68,3.5));cam.data.type='PERSP';cam.data.lens=28
    else:
        cam.location=(5,10,1.75);target=Vector((-3,-35,3));cam.data.type='PERSP';cam.data.lens=24
    cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();scene=bpy.context.scene;scene.camera=cam
    bpy.ops.object.light_add(type='SUN');sun=bpy.context.object
    sun.rotation_euler=Vector((math.cos(3.95)*math.cos(math.radians(12)),math.sin(3.95)*math.cos(math.radians(12)),-math.sin(math.radians(12)))).to_track_quat('-Z','Y').to_euler()
    sun.data.energy=3;sun.data.color=(1,.66,.37);sun.data.angle=math.radians(1)
    scene.world=bpy.data.worlds.new('warm_sky');scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes['Background'];bg.inputs[0].default_value=(.60,.55,.45,1);bg.inputs[1].default_value=.4
    scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=24;scene.cycles.use_denoising=False;scene.render.threads_mode='FIXED';scene.render.threads=12
    scene.view_settings.view_transform='Standard';scene.view_settings.exposure=.3
    scene.render.resolution_x=1100;scene.render.resolution_y=820;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG';scene.render.filepath=str(E/f'hampton-{view}.png')
    (E/f'hampton-{view}-camera.json').write_text(json.dumps({'asset':name,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'position_blender_m':list(cam.location),
        'target_blender_m':list(target),'sun_elevation_degrees':12,'renderer':'Cycles CPU','samples':24},indent=2)+'\n')
    bpy.ops.render.render(write_still=True)
