"""Reimport delivered Hyatt GLBs and render warm-sun and night evidence on CPU."""
from pathlib import Path
import sys,math,json,hashlib
import bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P

E=P.ROOT/'.claude/mailbox/game-v2-polish/evidence'
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['overview','street','night','lod1']
for view in args:
    P.reset();low=view=='lod1';name='hyatt_regency'+('_lod1' if low else '')
    bpy.ops.import_scene.gltf(filepath=str(P.OUT/'landmarks'/f'{name}.glb'))
    mat=P.material('hyatt_preview',P.OUT/'landmarks','hyatt_regency')
    mat.node_tree.nodes.get('Principled BSDF').inputs['Emission Strength'].default_value=1 if view=='night' else 0
    for o in bpy.context.scene.objects:
        if o.type=='MESH':
            if o.name.endswith('-colonly'):o.hide_render=True
            elif not o.name.startswith('atrium_glass'):o.data.materials.clear();o.data.materials.append(mat)
    bpy.ops.mesh.primitive_plane_add(size=1000,location=(0,0,-.005))
    ground=bpy.data.materials.new('ground');ground.diffuse_color=(.14,.11,.075,1)
    bpy.context.object.data.materials.append(ground)
    bpy.ops.object.camera_add()
    cam=bpy.context.object
    if view in ('overview','lod1'):
        cam.location=(91,113,69);target=Vector((0,0,12));cam.data.type='ORTHO';cam.data.ortho_scale=111
    else:
        cam.location=(0,65,1.75);target=Vector((0,20,16));cam.data.type='PERSP';cam.data.lens=23
    cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
    scene=bpy.context.scene;scene.camera=cam
    bpy.ops.object.light_add(type='SUN');sun=bpy.context.object
    sun.rotation_euler=Vector((-.75,-.60,-math.sin(math.radians(12)))).normalized().to_track_quat('-Z','Y').to_euler()
    # Exact elevation, with warm western light.
    sun.rotation_euler=Vector((math.cos(3.95)*math.cos(math.radians(12)),math.sin(3.95)*math.cos(math.radians(12)),-math.sin(math.radians(12)))).to_track_quat('-Z','Y').to_euler()
    sun.data.energy=3.0;sun.data.color=(1,.66,.37);sun.data.angle=math.radians(1)
    scene.world=bpy.data.worlds.new('sky');scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes['Background'];bg.inputs[0].default_value=(.6,.55,.45,1);bg.inputs[1].default_value=.4
    if view=='night':
        sun.data.energy=.04;sun.data.color=(.35,.45,1);bg.inputs[1].default_value=.025
        for x in [-28,-15,7.5,15]:
            bpy.ops.object.light_add(type='AREA',location=(x,23,4.20));light=bpy.context.object
            light.data.energy=140;light.data.color=(1,.70,.38);light.data.shape='DISK';light.data.size=2
    scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=24;scene.cycles.use_denoising=False
    scene.render.threads_mode='FIXED';scene.render.threads=12
    scene.view_settings.view_transform='Standard';scene.view_settings.exposure=.3
    scene.render.resolution_x=1100;scene.render.resolution_y=820;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG';scene.render.filepath=str(E/f'hyatt-{view}.png')
    camera={'asset':name,'view':view,'position_blender_m':list(cam.location),'target_blender_m':list(target),
            'sha256':hashlib.sha256((P.OUT/'landmarks'/f'{name}.glb').read_bytes()).hexdigest(),
            'atlas_emission_strength':1 if view=='night' else 0,
            'sun_elevation_degrees':12,'renderer':'Cycles CPU','samples':24,
            'night_auxiliary_lights':'Four 140W area lights at canopy markers' if view=='night' else 'none'}
    (E/f'hyatt-{view}-camera.json').write_text(json.dumps(camera,indent=2)+'\n')
    bpy.ops.render.render(write_still=True)
