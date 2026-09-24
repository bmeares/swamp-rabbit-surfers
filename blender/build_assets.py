"""Reproducible, authored low-poly assets. Run with Blender --background.

blender -b --factory-startup --python blender/build_assets.py -- rider
"""
import argparse
import fcntl
import hashlib
import json
import math
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from palette import ROOT, uv

OUT = ROOT / 'game/assets/models'
SOURCE = ROOT / 'blender'
EVIDENCE = ROOT / '.claude/mailbox/game-v1/evidence'
PIECES = []
MATERIAL = None


def reset():
    global PIECES, MATERIAL
    bpy.ops.wm.read_factory_settings(use_empty=True)
    PIECES = []
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.scale_length = 1
    scene.render.fps = 24
    MATERIAL = bpy.data.materials.new('greenville_palette')
    MATERIAL.use_nodes = True
    nodes = MATERIAL.node_tree.nodes
    bsdf = nodes.get('Principled BSDF')
    bsdf.inputs['Roughness'].default_value = .86
    bsdf.inputs['Metallic'].default_value = 0
    bsdf.inputs['Specular IOR Level'].default_value = .15
    tex = nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(str(OUT / 'palette.png'))
    tex.image.pack()
    tex.interpolation = 'Closest'
    MATERIAL.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])


def finish(obj, name, color, bone=None):
    obj.name = name
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.data.materials.clear()
    obj.data.materials.append(MATERIAL)
    layer = obj.data.uv_layers.active or obj.data.uv_layers.new(name='palette_uv')
    layer.name = 'palette_uv'
    for loop in layer.data:
        loop.uv = uv(color)
    for polygon in obj.data.polygons:
        polygon.use_smooth = False
    if bone:
        group = obj.vertex_groups.new(name=bone)
        group.add(list(range(len(obj.data.vertices))), 1.0, 'REPLACE')
    PIECES.append(obj)
    return obj


def box(name, pos, size, color, bone=None, bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=pos)
    obj = bpy.context.object
    obj.scale = size
    if bevel:
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        mod = obj.modifiers.new('authored_edge_chamfer', 'BEVEL')
        mod.width = bevel
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return finish(obj, name, color, bone)


def ico(name, pos, scale, color, bone=None, subdivisions=1):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdivisions, radius=1, location=pos)
    obj = bpy.context.object
    obj.scale = scale
    return finish(obj, name, color, bone)


def rod(name, a, b, radius, color, bone=None, vertices=6, radius2=None):
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius,
                                   radius2=radius if radius2 is None else radius2,
                                   depth=(b-a).length, location=(a+b)/2)
    obj = bpy.context.object
    obj.rotation_mode = 'QUATERNION'
    obj.rotation_quaternion = (b-a).to_track_quat('Z', 'Y')
    return finish(obj, name, color, bone)


def mesh(name, verts, faces, color, bone=None):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    return finish(obj, name, color, bone)


def join_meshes(name, rig=None):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in PIECES:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = PIECES[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    bpy.context.scene.cursor.location = (0, 0, 0)
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    # Joining objects that share a material need not leave duplicate slots.
    obj.data.materials.clear()
    obj.data.materials.append(MATERIAL)
    for p in obj.data.polygons:
        p.material_index = 0
    if rig:
        obj.parent = rig
        mod = obj.modifiers.new('skin', 'ARMATURE')
        mod.object = rig
    return obj


def armature(name, bones):
    data = bpy.data.armatures.new(name)
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    for name, (head, tail, parent) in bones.items():
        bone = data.edit_bones.new(name)
        bone.head, bone.tail = head, tail
        if parent:
            bone.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    for bone in obj.pose.bones:
        bone.rotation_mode = 'QUATERNION'
    return obj


def export(asset, rig=None, metadata=None, command=None):
    category, name = asset.split('/')
    path = OUT / category / (name + '.glb')
    path.parent.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.frame_set(1)
    if rig:
        # Keep animation_data alive: Blender's glTF action discovery requires it.
        rig.animation_data_create()
        rig.animation_data.action = None
        for p in rig.pose.bones:
            p.matrix_basis.identity()
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action='SELECT')
    source = SOURCE / category / (name + '.blend')
    source.parent.mkdir(parents=True, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(source))
    bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB',
        use_selection=True, export_yup=True, export_apply=False,
        export_animations=True, export_animation_mode='ACTIONS',
        export_force_sampling=True, export_frame_range=False,
        export_anim_single_armature=True, export_skins=True,
        export_leaf_bone=False, export_extras=True, export_cameras=False,
        export_lights=False, export_materials='EXPORT')
    count = 0
    collision_count = 0
    for obj in scene.objects:
        if obj.type == 'MESH':
            obj.data.calc_loop_triangles()
            count += len(obj.data.loop_triangles)
            if obj.name.endswith('-colonly'):
                collision_count += len(obj.data.loop_triangles)
    report = {'asset':str(path.relative_to(ROOT)), 'source':str(source.relative_to(ROOT)),
              'triangles':count, 'visual_triangles':count-collision_count,
              'collision_triangles':collision_count, 'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),
              'bytes':path.stat().st_size, 'forward':'-Z in glTF; +Y in Blender',
              'command':command or f'blender -b --factory-startup --python blender/build_assets.py -- {name}',
              'metadata':metadata or {}}
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    (EVIDENCE / f'codex-{name}.json').write_text(json.dumps(report, indent=2)+'\n')
    manifest_path=SOURCE/'asset_manifest.json'
    # Multiple independent Blender builds can finish together.
    manifest_path.touch(exist_ok=True)
    with manifest_path.open('r+') as handle:
        fcntl.flock(handle,fcntl.LOCK_EX)
        handle.seek(0)
        existing=handle.read()
        manifest=json.loads(existing) if existing else {}
        manifest[asset]=report
        handle.seek(0)
        handle.write(json.dumps(manifest,indent=2,sort_keys=True)+'\n')
        handle.truncate()
    print('ASSET_REPORT ' + json.dumps(report))
    return report


def solve_joint(start, end, length_a, length_b, bend):
    start, end, bend = Vector(start), Vector(end), Vector(bend)
    delta = end-start
    distance = min(max(delta.length, .001), length_a+length_b-.0001)
    direction = delta.normalized()
    along = (length_a**2-length_b**2+distance**2)/(2*distance)
    perpendicular = (bend-direction*bend.dot(direction)).normalized()
    return start + direction*along + perpendicular*math.sqrt(max(0,length_a**2-along**2))


def segment_pose(rig, name, head, tail):
    bone = rig.pose.bones[name]
    rest = bone.bone
    delta = (rest.tail_local-rest.head_local).rotation_difference(Vector(tail)-Vector(head))
    rotation = delta @ rest.matrix_local.to_quaternion()
    bone.matrix = Matrix.Translation(Vector(head)) @ rotation.to_matrix().to_4x4()
    bpy.context.view_layer.update()


def rider():
    reset()
    bones = {'hips':((0,0,.98),(0,0,1.10),None),
             'spine':((0,0,1.10),(0,0,1.48),'hips'),
             'head':((0,0,1.48),(0,0,1.78),'spine')}
    for side, x in [('L',.145),('R',-.145)]:
        bones.update({
            'upper_arm.'+side:((x*1.65,0,1.44),(x*2,0,1.17),'spine'),
            'forearm.'+side:((x*2,0,1.17),(x*2.05,.025,.93),'upper_arm.'+side),
            'thigh.'+side:((x,0,.98),(x,0,.55),'hips'),
            'shin.'+side:((x,0,.55),(x,0,.12),'thigh.'+side),
            'foot.'+side:((x,0,.12),(x,.19,.08),'shin.'+side),
        })
    rig = armature('rider_rig',bones)
    box('shorts',(0,0,.955),(.35,.23,.23),'navy','hips',.035)
    # Tapered jersey with contrast collar and chest stripe.
    verts=[(-.17,-.12,1.04),(.17,-.12,1.04),(.17,.12,1.04),(-.17,.12,1.04),
           (-.235,-.14,1.43),(.235,-.14,1.43),(.235,.14,1.43),(-.235,.14,1.43)]
    mesh('jersey',verts,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],'teal','spine')
    box('chest_flash',(0,.143,1.32),(.4,.009,.065),'gold','spine')
    rod('neck',(0,0,1.43),(0,0,1.55),.075,'skin_warm','head',8)
    ico('face',(0,.015,1.625),(.135,.12,.17),'skin_warm','head',2)
    ico('nose',(0,.127,1.615),(.032,.035,.027),'skin_warm','head')
    for x in [-.051,.051]:
        box('eye',(x,.119,1.657),(.017,.009,.024),'black','head')
        rod('helmet_strap',(x*2,0,1.70),(x,.06,1.49),.009,'navy','head',4)
    ico('helmet',(0,0,1.755),(.154,.145,.097),'gold','head',2)
    for x in [-.06,0,.06]:
        box('helmet_vent',(x,.004,1.838),(.025,.10,.013),'gold_dark','head')
    for side,x in [('L',.145),('R',-.145)]:
        for part, radius, col in [('upper_arm',.073,'teal'),('forearm',.056,'skin_warm'),
                                  ('thigh',.093,'navy'),('shin',.062,'skin_warm')]:
            key=part+'.'+side
            a,b,_=bones[key]
            rod(key,a,b,radius,col,key,8,radius*.8)
        for joint,col,radius in [('upper_arm','teal',.078),('forearm','skin_warm',.060),('shin','skin_warm',.069)]:
            key=joint+'.'+side
            ico('joint_'+key,bones[key][0],(radius,)*3,col,key)
        ico('glove.'+side,bones['forearm.'+side][1],(.064,.064,.066),'navy','forearm.'+side)
        box('shoe.'+side,(x,.072,.071),(.155,.285,.12),'ivory','foot.'+side,.025)
        box('sole.'+side,(x,.072,.022),(.16,.292,.035),'rubber','foot.'+side)
        box('sock.'+side,(x,0,.17),(.112,.115,.09),'ivory','shin.'+side)
    join_meshes('rider_mesh',rig)
    clips = {'idle':48,'walk':24,'run':18,'pedal':24,'coast':48,'skate':36}
    for clip, duration in clips.items():
        action = bpy.data.actions.new(clip)
        action.use_fake_user = True
        rig.animation_data_create()
        rig.animation_data.action = action
        for frame in range(1,duration+2,2):
            # Include identical first/last poses for seamless loops.
            frame=min(frame,duration+1)
            t=(frame-1)/duration*2*math.pi
            riding=clip in ('pedal','coast')
            hips=Vector((0,-.18 if riding else 0,1.04 if riding else .98))
            if clip=='idle': hips.z+=.009*math.sin(t)
            if clip in ('walk','run'): hips.z+=.012*math.cos(2*t)
            if clip=='skate': hips.x=.04*math.sin(t); hips.z-=.06
            lean=.38 if riding else (.14 if clip in ('run','skate') else 0)
            spinebase=hips+Vector((0,0,.12))
            spinetop=spinebase+Vector((0,math.sin(lean)*.38,math.cos(lean)*.38))
            segment_pose(rig,'hips',hips,spinebase)
            segment_pose(rig,'spine',spinebase,spinetop)
            segment_pose(rig,'head',spinetop,spinetop+Vector((0,0,.30)))
            for side,sign in [('L',1),('R',-1)]:
                phase=t+(0 if sign==1 else math.pi)
                hip=hips+Vector((sign*.145,0,0))
                if riding:
                    angle=phase if clip=='pedal' else (math.pi/2 if sign==1 else 3*math.pi/2)
                    ankle=Vector((sign*.145,.02+.165*math.sin(angle),.36+.165*math.cos(angle)+.10))
                elif clip in ('walk','run'):
                    stride=.24 if clip=='walk' else .38
                    ankle=Vector((sign*.145,stride*math.sin(phase),.12+(.10 if clip=='walk' else .20)*max(0,math.cos(phase))))
                elif clip=='skate':
                    ankle=Vector((sign*(.145+.22*max(0,math.sin(phase))),.08*math.cos(phase),.12))
                else: ankle=Vector((sign*.145,0,.12))
                knee=solve_joint(hip,ankle,.43,.43,(0,1,0))
                segment_pose(rig,'thigh.'+side,hip,knee)
                segment_pose(rig,'shin.'+side,knee,ankle)
                segment_pose(rig,'foot.'+side,ankle,ankle+Vector((0,.19,-.04)))
                shoulder=spinetop+Vector((sign*.239,0,-.04))
                if riding: wrist=Vector((sign*.295,.46,1.12))
                else:
                    swing=(-.22*math.sin(phase) if clip in ('walk','run') else .02*math.sin(phase))
                    wrist=shoulder+Vector((sign*.065,swing,-.47 if clip!='run' else -.35))
                elbow=solve_joint(shoulder,wrist,.275,.242,(0,-1,0))
                segment_pose(rig,'upper_arm.'+side,shoulder,elbow)
                segment_pose(rig,'forearm.'+side,elbow,wrist)
            for pb in rig.pose.bones:
                pb.keyframe_insert('location',frame=frame,group=pb.name)
                pb.keyframe_insert('rotation_quaternion',frame=frame,group=pb.name)
        if duration%2:
            raise ValueError('Use even animation periods')
    return export('rider/rider',rig,{'animations':list(clips),'height_m':1.852,
                  'animation_fps':24,'in_place':True,'rider_mount_offset_m':[0,0,0]})


def wheel(name, center, radius, bone, tire=.033, segments=20):
    # Torus axle is Blender X / Godot X. This geometry is naturally faceted.
    bpy.ops.mesh.primitive_torus_add(major_segments=segments,minor_segments=6,
        location=center,major_radius=radius-tire,minor_radius=tire,
        rotation=(0,math.pi/2,0))
    finish(bpy.context.object,name+'_tire','rubber',bone)
    cx,cy,cz=center
    rod(name+'_axle',(cx-.065,cy,cz),(cx+.065,cy,cz),.032,'steel',bone,8)
    for i in range(8):
        angle=2*math.pi*i/8
        rod(name+'_spoke',(cx,cy,cz),(cx,cy+math.cos(angle)*(radius-tire),cz+math.sin(angle)*(radius-tire)),.008,'silver',bone,4)


def vehicle(name):
    reset()
    tri=name=='trishaw'
    skate=name=='skates'
    bones={'root':((0,0,0),(0,0,.2),None)}
    if skate:
        for side,x in [('L',.145),('R',-.145)]:
            bones['foot.'+side]=((x,0,.12),(x,.19,.08),'root')
        # Contract bones are present for consumers using a common vehicle rig.
        bones.update({'wheel_front':((0,.2,.045),(.1,.2,.045),'root'),
                      'wheel_rear':((0,-.1,.045),(.1,-.1,.045),'root'),
                      'crank':((0,0,.1),(.1,0,.1),'root'),
                      'handlebar':((0,0,.12),(0,0,.22),'root')})
        rig=armature(name+'_rig',bones)
        for side,x in [('L',.145),('R',-.145)]:
            bone='foot.'+side
            box('boot_'+side,(x,.055,.17),(.165,.31,.19),'navy',bone,.025)
            box('cuff_'+side,(x,-.018,.265),(.17,.17,.11),'teal',bone,.015)
            box('rail_'+side,(x,.055,.073),(.085,.32,.045),'silver',bone)
            for y in [-.07,.015,.1,.185]:
                rod('inline_wheel',(x-.027,y,.041),(x+.027,y,.041),.041,'gold',bone,10)
            for y in [-.025,.075]:
                box('buckle',(x,y,.257),(.174,.028,.018),'gold',bone)
        join_meshes(name+'_mesh',rig)
        return export('vehicles/'+name,rig,{'attach':'foot.L and foot.R are independent boot transforms; see README',
                                             'ground_lift_m':.08})
    rear=(0,-.62,.34)
    front=(0,.62,.34)
    crank=(0,.02,.34)
    seat=(0,-.18,.99)
    head=(0,.48,.98)
    if tri:
        rear=(0,-.85,.34)
        front=(0,.75,.30)
        seat=(0,-.40,.99)
        crank=(0,-.20,.34)
        head=(0,.26,.98)
    handle_y=.24 if tri else .46
    if tri:
        for side,x in [('L',.69),('R',-.69)]:
            bones['wheel_'+side]=((x,front[1],.30),(x+.15,front[1],.30),'root')
    else: bones['wheel_front']=(front,(.15,front[1],front[2]),'handlebar')
    bones['wheel_rear']=(rear,(.15,rear[1],rear[2]),'root')
    bones['crank']=(crank,(.15,crank[1],crank[2]),'root')
    bones['handlebar']=(head,(head[0],head[1],head[2]+.15),'root')
    # Parents must be made before child bones.
    bones={k:bones[k] for k in ['root','handlebar']+[k for k in bones if k not in ('root','handlebar')]}
    rig=armature(name+'_rig',bones)
    color='coral' if tri else ('teal_dark' if name=='ebike' else 'teal')
    wheel('rear',rear,.34,'wheel_rear')
    if tri:
        for side,x in [('L',.69),('R',-.69)]: wheel('front_'+side,(x,.75,.30),.30,'wheel_'+side)
    else: wheel('front',front,.34,'wheel_front')
    for a,b in [(rear,crank),(crank,seat),(seat,rear),(seat,head),(head,crank)]:
        rod('frame',a,b,.03,color,'root',8)
    for sign in [-1,1]:
        fork_a=(sign*.055,head[1],head[2])
        fork_b=(sign*.055,front[1],front[2])
        rod('fork',fork_a,fork_b,.022,color,'handlebar',6)
        rod('seat_stay',(sign*.05,rear[1],rear[2]),seat,.017,color,'root',6)
    box('saddle',(seat[0],seat[1]-.025,seat[2]+.04),(.24,.30,.065),'navy','root',.025)
    rod('stem',head,(0,handle_y,1.12),.022,'steel','handlebar',6)
    rod('handlebar',(-.33,handle_y,1.12),(.33,handle_y,1.12),.019,'steel','handlebar',8)
    for x in [-.295,.295]:
        rod('grip',(x-.06,handle_y,1.12),(x+.06,handle_y,1.12),.026,'rubber','handlebar',8)
        y=crank[1]
        z=crank[2]+(.165 if x>0 else -.165)
        rod('crank_arm',(x*.4,y,crank[2]),(x*.4,y,z),.02,'steel','crank',6)
        box('pedal',(x*.5,y,z),(.105,.085,.025),'rubber','crank')
    rod('chainring',(-.055,crank[1],crank[2]),(.055,crank[1],crank[2]),.10,'slate','crank',12)
    for offset in [-.07,.07]:
        rod('chain',(.06,rear[1],rear[2]+offset),(.06,crank[1],crank[2]+offset),.007,'steel','root',4)
    box('reflector_front',(0,head[1]+.027,1.055),(.07,.025,.04),'ivory','handlebar')
    box('reflector_rear',(0,seat[1]-.17,.99),(.055,.024,.035),'flower_red','root')
    if name=='ebike':
        battery=box('battery',(0,.24,.65),(.10,.12,.38),'navy','root',.025)
        battery.rotation_euler.x=-.45
        rod('motor',(-.083,.02,.34),(.083,.02,.34),.115,'slate','root',12)
        box('display',(0,.46,1.15),(.095,.06,.035),'black','handlebar')
        box('screen',(0,.46,1.171),(.072,.04,.006),'mint','handlebar')
        box('rear_rack',(0,-.61,.74),(.30,.43,.035),'steel','root')
        for x in [-.13,.13]: rod('rack_stay',(x,-.65,.36),(x,-.60,.74),.015,'steel','root',6)
    if tri:
        rod('front_axle',(-.69,.75,.30),(.69,.75,.30),.035,'steel','root',8)
        box('passenger_floor',(0,.85,.31),(1.15,.95,.10),'coral','root',.035)
        box('passenger_seat',(0,.72,.61),(1.08,.55,.14),'ivory','root',.045)
        box('passenger_back',(0,.40,.85),(1.12,.14,.52),'ivory','root',.04)
        box('footrest',(0,1.25,.32),(1.03,.27,.045),'navy','root')
        for x in [-.55,.55]:
            rod('armrest_post',(x,.68,.40),(x,.68,.84),.023,'steel','root',6)
            rod('armrest',(x,.43,.84),(x,1.03,.84),.032,'coral','root',6)
            rod('canopy_support',(x,.43,.83),(x,.37,1.65),.02,'steel','root',6)
        # Two-tone curved canopy with open front passenger sight line.
        box('canopy',(0,.72,1.68),(1.30,1.03,.07),'coral','root',.025)
        box('canopy_stripe',(0,.72,1.723),(.30,1.03,.012),'cream','root')
    join_meshes(name+'_mesh',rig)
    return export('vehicles/'+name,rig,{'wheel_radius_m':.34,
             'rider_offset_godot_m':[0,0,.22] if tri else [0,0,0],
             'wheel_spin_local_axis':'Y (bone longitudinal axis; world X)',
             'handlebar_steer_local_axis':'Y (world vertical)'})


def liberty_bridge():
    reset()
    n=40
    # Authored arc: pedestrian deck, open waterfall-side view, one-sided suspension.
    # Arc length 105 m; breadth 3.7 m. Ground-level origin at deck midpoint.
    radius=90
    half=105/(2*radius)
    def point(t,side=0,z=0):
        return Vector(((radius+side)*math.sin(t), (radius+side)*math.cos(t)-radius,z))
    for i in range(n):
        t0=-half+2*half*i/n
        t1=-half+2*half*(i+1)/n
        verts=[tuple(point(t,s,z)) for z in [-.25,0] for t in [t0,t1] for s in [-1.85,1.85]]
        mesh('deck_segment',verts,[(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)],'concrete')
        for side in [-1.85,1.85]:
            rod('handrail',point(t0,side,1.15),point(t1,side,1.15),.046,'silver',vertices=6)
            rod('lower_rail',point(t0,side,.40),point(t1,side,.40),.020,'steel',vertices=4)
            rod('railing_post',point(t0,side,0),point(t0,side,1.15),.028,'steel',vertices=6)
            for z in [.18,.62,.84,.99]: rod('guard_wire',point(t0,side,z),point(t1,side,z),.009,'silver',vertices=4)
        rod('outer_edge_truss',point(t0,1.85,-1.0),point(t1,1.85,-1.0),.08,'ivory',vertices=6)
        rod('truss_web',point(t0,1.85,-1.0),point(t1,1.85,-.15),.038,'ivory',vertices=6)
    for side in [-1.85,1.85]: rod('end_post',point(half,side,0),point(half,side,1.15),.028,'steel',vertices=6)
    tower_t=.345
    tops=[]
    for sign in [-1,1]:
        base=point(sign*tower_t,4.5,-8.0)
        top=base+Vector((0,7.1,27.4))
        rod('inclined_mast',base,top,.60,'ivory',vertices=10,radius2=.25)
        tops.append(top)
        anchor=point(sign*half,9,0)
        rod('backstay',top,anchor,.085,'steel',vertices=6)
        box('anchor_block',anchor,(1.6,1.6,.55),'warm_gray')
    # Main cable follows the convex outer edge in plan, with a low central sag.
    def cable(t):
        ratio=t/tower_t
        return Vector((94.5*math.sin(t),tops[0].y+3*(1-ratio*ratio),4+15.4*ratio*ratio))
    for i in range(32):
        t0=-tower_t+2*tower_t*i/32
        t1=-tower_t+2*tower_t*(i+1)/32
        rod('main_cable',cable(t0),cable(t1),.09,'steel',vertices=6)
        if i%2==0:
            rod('suspender',cable(t0),point(t0,1.85,.1),.036,'steel',vertices=6)
    # Dedicated walkable deck collider is created by Godot from this named mesh.
    visual=join_meshes('liberty_bridge_visual')
    visual['description']='Stylized Liberty Bridge; origin at deck surface midpoint; +X/-X endpoints'
    PIECES.clear()
    verts=[];faces=[]
    for i in range(n+1):
        t=-half+2*half*i/n
        verts.extend([tuple(point(t,s,0)) for s in [-1.85,1.85]])
    for i in range(n): faces.append((2*i,2*i+2,2*i+3,2*i+1))
    collider=mesh('deck-colonly',verts,faces,'concrete')
    collider['purpose']='Godot trimesh walkable deck; imported as collision only'
    return export('landmarks/liberty_bridge',metadata={'arc_length_m':105,'deck_width_m':3.7,
        'mast_lean_deg':14.53,'suspension_side':'single convex side only; positive Blender Y / Godot -Z',
        'mast_base_godot_y_m':-8.0,'mast_top_godot_y_m':19.4,
        'origin':'deck surface at center of span; bank elevations supplied by world',
        'collision':'deck-colonly: continuous upward-facing deck strip',
        'references':['https://www.sbp.de/en/project/liberty-bridge-greenville/',
                      'https://storymaps.arcgis.com/stories/913d6b52987a4434aff5dfa8be7ed968']})


def rusty_the_rabbit():
    reset()
    # Individual designed angular masses echo the corten-steel plate sculpture.
    rod('round_plinth',(0,0,0),(0,0,.10),1.30,'concrete',vertices=16)
    ico('haunches',(0,-.30,1.27),(.70,.65,.77),'rust',subdivisions=1)
    # Sculpted chest narrows to a tall neck, unlike a seated generic bunny.
    verts=[]
    rings=[(.76,-.02,.38,.36),(1.34,.04,.48,.46),(1.90,.14,.38,.32),
           (2.35,.21,.19,.22),(2.62,.27,.24,.22)]
    for z,y,rx,ry in rings:
        for i in range(8):
            a=2*math.pi*i/8
            verts.append((rx*math.cos(a),y+ry*math.sin(a),z))
    faces=[tuple(reversed(range(8))),tuple(range(32,40))]
    for j in range(4):
        for i in range(8):
            a=j*8+i;b=j*8+(i+1)%8;c=b+8;d=a+8
            faces.extend([(a,b,c),(a,c,d)])
    mesh('chest_and_neck',verts,faces,'rust')
    ico('head',(0,.31,2.72),(.49,.42,.40),'rust',subdivisions=2)
    ico('muzzle',(0,.69,2.56),(.35,.28,.25),'rust_light',subdivisions=1)
    ico('nose',(0,.88,2.66),(.12,.08,.10),'rust_dark',subdivisions=1)
    for sign in [-1,1]:
        ico('rear_knee',(sign*.51,-.26,1.02),(.30,.34,.44),'rust_light')
        rod('hind_shin',(sign*.54,-.25,.88),(sign*.51,-.23,.28),.12,'rust',vertices=5,radius2=.08)
        ico('rear_foot',(sign*.50,-.02,.22),(.23,.37,.14),'rust',subdivisions=1)
        rod('front_leg',(sign*.24,.32,1.52),(sign*.26,.63,.29),.12,'rust',vertices=5,radius2=.082)
        ico('front_wrist',(sign*.26,.61,.43),(.13,.14,.18),'rust_light')
        for toe in [-1,0,1]:
            box('front_toe',(sign*.26+toe*.09,.80,.21),(.084,.36-.04*abs(toe),.18),'rust',bevel=.018)
        # Broad, hollow, asymmetric ears are the reference sculpture's signature.
        base=Vector((sign*.25,.23,2.95))
        tip=Vector((sign*(1.03 if sign>0 else .70),.10,3.40 if sign>0 else 3.67))
        along=(tip-base).normalized()
        across=Vector((along.z,0,-along.x)).normalized()
        mid=(base+tip)/2
        ring=[]
        for i in range(8):
            angle=2*math.pi*i/8
            ring.append(mid+along*(tip-base).length*.59*math.cos(angle)+across*.29*math.sin(angle))
        outer=[tuple(v) for v in ring]
        inner=[tuple(mid+(v-mid)*.79+Vector((0,-.045,0))) for v in ring]
        earverts=outer+inner+[tuple(mid+Vector((0,-.18,0))),tuple(mid+Vector((0,-.23,0)))]
        earfaces=[]
        for i in range(8):
            j=(i+1)%8
            earfaces.extend([(i,j,j+8,i+8),(i+8,j+8,16),(j,i,17)])
        ear=mesh('cupped_ear',earverts,earfaces,'rust_light')
        layer=ear.data.uv_layers.active
        for polygon in ear.data.polygons:
            if polygon.index%3==1:
                for loop in polygon.loop_indices: layer.data[loop].uv=uv('rust_dark')
        ico('eye',(sign*.29,.626,2.83),(.078,.03,.048),'rust_dark')
        box('tooth',(sign*.063,.838,2.352),(.105,.07,.155),'ivory',bevel=.008)
    ico('tail',(0,-.87,1.15),(.23,.23,.28),'rust_light')
    obj=join_meshes('rusty_the_rabbit')
    obj['description']='Stylized authored interpretation of Dale Rogers corten rabbit at Unity Park'
    return export('landmarks/rusty_the_rabbit',metadata={'height_m':3.74,
        'scale_note':'Height is an art-direction approximation, not a surveyed measurement.',
        'references':['https://www.greenvillesc.gov/1993/Art-in-the-Park']})


if __name__=='__main__':
    args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['all']
    builders={'rider':rider,'bike':lambda:vehicle('bike'),'ebike':lambda:vehicle('ebike'),
              'skates':lambda:vehicle('skates'),'trishaw':lambda:vehicle('trishaw'),
              'liberty_bridge':liberty_bridge,'rusty_the_rabbit':rusty_the_rabbit}
    for name in (builders if args==['all'] else args):
        builders[name]()
