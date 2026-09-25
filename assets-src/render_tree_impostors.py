"""Cycles orthographic tree views with alpha-cut albedo and neutral unlit capture."""
from pathlib import Path
import sys,math,json,struct,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
args=sys.argv[sys.argv.index('--')+1:];check='--check' in args;names=[a for a in args if not a.startswith('--')]
normal_capture='--normal' in args
folder=P.EVIDENCE/'codex-impostor-frames';folder.mkdir(exist_ok=True)
for name in names:
    meta=None
    for lod in ([0,1] if check else [0]):
        P.reset();path=P.OUT/'foliage'/(name+('_lod1' if lod else '')+'.glb');bpy.ops.import_scene.gltf(filepath=str(path))
        meshes=[]
        for o in list(bpy.context.scene.objects):
            if o.type!='MESH':continue
            if o.name.split('.')[0].endswith(('-col','-colonly')):bpy.data.objects.remove(o,do_unlink=True);continue
            meshes.append(o)
        points=[o.matrix_world@v.co for o in meshes for v in o.data.vertices]
        if meta is None:
            height=max(p.z for p in points);radius=max(math.hypot(p.x,p.y) for p in points);width=max(2*radius,height*.5)*1.05
            meta={'source_glb':str(path.relative_to(P.ROOT)),'tree_height_m':height,'frame_width_m':width,'frame_height_m':2*width,'center_height_m':height/2,'atlas_size_px':[2048,1024],'frame_size_px':[256,512],'columns':8,'rows':2,'azimuth_degrees':[i*45 for i in range(8)],'elevation_degrees':[0,30],'azimuth_convention':'Godot camera position (sin azimuth, elevation, -cos azimuth), zero sees front -Z; clockwise viewed from above','alpha_cutoff':.5,'lighting':'Cycles unlit base-color capture with transparent background; no baked sun/shadows; runtime lighting applies'}
        mat=bpy.data.materials.new('capture');mat.use_nodes=True;nodes=mat.node_tree.nodes;nodes.clear();links=mat.node_tree.links
        out=nodes.new('ShaderNodeOutputMaterial');tex=nodes.new('ShaderNodeTexImage');raw=path.read_bytes();doc=json.loads(raw[20:20+struct.unpack_from('<I',raw,12)[0]]);tex.image=bpy.data.images.load(str(path.parent/doc['images'][0]['uri']));tex.interpolation='Linear'
        emission=nodes.new('ShaderNodeEmission');links.new(tex.outputs['Color'],emission.inputs['Color']);transparent=nodes.new('ShaderNodeBsdfTransparent');cut=nodes.new('ShaderNodeMath');cut.operation='GREATER_THAN';cut.inputs[1].default_value=.5;links.new(tex.outputs['Alpha'],cut.inputs[0]);mix=nodes.new('ShaderNodeMixShader');links.new(cut.outputs[0],mix.inputs[0]);links.new(transparent.outputs[0],mix.inputs[1]);links.new(emission.outputs[0],mix.inputs[2]);links.new(mix.outputs[0],out.inputs[0])
        if normal_capture:
            geo=nodes.new('ShaderNodeNewGeometry');sep=nodes.new('ShaderNodeSeparateXYZ');links.new(geo.outputs['Normal'],sep.inputs[0]);combine=nodes.new('ShaderNodeCombineXYZ')
            for channel,source,sign in [(0,0,1),(1,2,1),(2,1,-1)]:
                m=nodes.new('ShaderNodeMath');m.operation='MULTIPLY_ADD';m.inputs[1].default_value=.5*sign;m.inputs[2].default_value=.5;links.new(sep.outputs[source],m.inputs[0]);links.new(m.outputs[0],combine.inputs[channel])
            links.new(combine.outputs[0],emission.inputs['Color'])
        for o in meshes:o.data.materials.clear();o.data.materials.append(mat)
        scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=4 if check else 8;scene.cycles.use_denoising=False;scene.cycles.transparent_max_bounces=128;scene.render.threads_mode='FIXED';scene.render.threads=12;scene.render.film_transparent=True
        scene.render.resolution_x=128 if check else 256;scene.render.resolution_y=256 if check else 512;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGBA';scene.view_settings.view_transform='Raw' if normal_capture else 'Standard';scene.view_settings.look='None';scene.view_settings.exposure=0;scene.view_settings.gamma=1
        scene.world=bpy.data.worlds.new('uniform_neutral');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(1,1,1,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=1
        bpy.ops.object.camera_add();cam=bpy.context.object;cam.data.type='ORTHO';cam.data.ortho_scale=meta['frame_height_m'];scene.camera=cam;center=Vector((0,0,meta['center_height_m']))
        for row,elev in enumerate([0] if check else [0,30]):
            for view in range(8):
                a=view*math.tau/8;e=math.radians(elev);cam.location=center+Vector((math.sin(a)*math.cos(e),math.cos(a)*math.cos(e),math.sin(e)))*meta['frame_height_m']*3;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler()
                scene.render.filepath=str(folder/(name+('_lod1' if lod else '')+f'_{row}_{view}'+('_check' if check else '_normal' if normal_capture else '')+'.png'));bpy.ops.render.render(write_still=True)
        print('TREE_RENDER_DONE',name,lod,flush=True)
    if not normal_capture:(folder/(name+'.json')).write_text(json.dumps(meta,indent=2))
