"""CPU render exported GLBs, optionally displaying a named rider clip."""
from pathlib import Path
import sys
import bpy
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[1]
args=sys.argv[sys.argv.index('--')+1:]
asset=args[0]
bpy.ops.wm.read_factory_settings(use_empty=True)
groups={
    'unity_kit': [('unity_park_bridge',(-30,0,0)),('unity_park_bridge_west',(20,20,0)),('unity_park_observation_tower',(20,-20,0)),('furman_bell_tower',(-20,-25,0))],
    'museum_kit': [('childrens_museum_upstate',(-40,30,0)),('upcountry_history_museum',(35,30,0)),('greenville_county_museum_of_art',(-40,-35,0)),('sigal_music_museum',(35,-35,0))],
    'mill_kit': [('mill_wing_12m',(-20,0,0)),('mill_wing_24m',(5,0,0)),('mill_water_tower',(20,-15,0)),('mill_smokestack',(-20,-15,0))],
    'house_kit': [('house_small',(-14,12,0)),('house_medium',(0,12,0)),('house_mill_village',(14,12,0)),('house_small_alt',(-14,-8,0)),('house_medium_alt',(0,-8,0)),('house_mill_village_alt',(14,-8,0))],
    'nature_kit': [('tree_oak',(-7,1,0)),('tree_pine',(0,1,0)),('tree_crepe_myrtle',(6,1,0)),
                   ('tree_oak_small',(-6,-5,0)),('tree_pine_small',(0,-5,0)),('tree_crepe_myrtle_small',(5,-5,0)),
                   ('bush',(-2,4,0)),('grass_tuft',(1,4,0))],
    'furniture_kit': [('lamp_post',(-4,0,0)),('bench',(-1,0,0)),('bike_rack',(1,0,0)),
                     ('trail_sign',(3,0,0)),('mile_marker',(5,0,0)),('trash_can',(0,2,0))],
    'storefront_alts': [('storefront_1w_alt',(-5,0,0)),('storefront_2w_alt',(3,0,0))],
    'park_bridge': [('falls_park',(0,0,0)),('liberty_bridge',(0,0,0))],
}
for name,offset in groups.get(asset,[(asset,(0,0,0))]):
    before=set(bpy.context.scene.objects)
    path=next((ROOT/'game/assets/models').rglob(name+'.glb'))
    bpy.ops.import_scene.gltf(filepath=str(path))
    for obj in set(bpy.context.scene.objects)-before:
        if obj.parent is None:obj.location+=Vector(offset)
for obj in bpy.context.scene.objects:
    if obj.name.endswith(('-colonly','-col')):
        obj.hide_render=True
if len(args)>1 and asset=='rider':
    clip=args[1]
    rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
    action=next(a for a in bpy.data.actions if a.name==clip or a.name.startswith(clip+'_'))
    rig.animation_data_create()
    rig.animation_data.action=action
    rig.animation_data.action_slot=action.slots[0]
    bpy.context.scene.frame_set(7)
else: clip='rest'
if asset=='rider' and clip in ('pedal','coast'):
    bpy.ops.import_scene.gltf(filepath=str(ROOT/'game/assets/models/vehicles/bike.glb'))
bpy.context.view_layer.update()
deps=bpy.context.evaluated_depsgraph_get()
points=[]
for obj in bpy.context.scene.objects:
    if obj.type=='MESH' and not obj.hide_render:
        evaluated=obj.evaluated_get(deps)
        points.extend(evaluated.matrix_world@Vector(v) for v in evaluated.bound_box)
lo=Vector([min(v[i] for v in points) for i in range(3)])
hi=Vector([max(v[i] for v in points) for i in range(3)])
center=(lo+hi)/2
size=max(hi-lo)
bpy.ops.mesh.primitive_plane_add(size=size*200,location=(0,0,lo.z-.02))
plane=bpy.context.object
mat=bpy.data.materials.new('preview_floor')
mat.diffuse_color=(.17,.23,.24,1)
plane.data.materials.append(mat)
bpy.ops.object.camera_add(location=center+Vector((1.3,1.9,1.0))*size)
camera=bpy.context.object
camera.rotation_euler=(center-camera.location).to_track_quat('-Z','Y').to_euler()
camera.data.type='ORTHO'
camera.data.ortho_scale=size*1.42
if asset in ('liberty_bridge','park_bridge'):
    camera.location=center+Vector((.35,-1.7,1.0))*size
    camera.rotation_euler=(center-camera.location).to_track_quat('-Z','Y').to_euler()
    camera.data.ortho_scale=size*1.22
if asset=='fluor_field':
    camera.location=center+Vector((1.1,-1.7,1.8))*size
    camera.rotation_euler=(center-camera.location).to_track_quat('-Z','Y').to_euler()
    camera.data.ortho_scale=size*1.25
bpy.context.scene.camera=camera
bpy.ops.object.light_add(type='AREA',location=center+Vector((1,1,2))*size)
light=bpy.context.object
light.data.energy=45*size*size
light.data.shape='DISK'
light.data.size=size*2
light.rotation_euler=(center-light.location).to_track_quat('-Z','Y').to_euler()
scene=bpy.context.scene
scene.world=bpy.data.worlds.new('preview_world')
scene.world.use_nodes=True
scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.5,.6,.7,1)
scene.world.node_tree.nodes['Background'].inputs[1].default_value=.35
scene.render.engine='CYCLES'
scene.cycles.device='CPU'
scene.cycles.samples=24
scene.cycles.use_denoising=False
scene.render.threads_mode='FIXED'
scene.render.threads=8
scene.render.resolution_x=800
scene.render.resolution_y=800
if asset in ('liberty_bridge','park_bridge'):
    scene.render.resolution_x=1400
    scene.render.resolution_y=800
scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'
scene.render.filepath=str(ROOT/f'.claude/mailbox/game-v1/evidence/codex-preview-{asset}-{clip}.png')
bpy.ops.render.render(write_still=True)
