"""Godot v2: meters, Blender +Y front, GLB with shared external PBR PNGs."""
from pathlib import Path
import hashlib,json,fcntl,struct,tempfile
import bpy
ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT/'assets-src';OUT=ROOT/'game/assets/v2';EVIDENCE=ROOT/'.claude/mailbox/game-v2-unreal/evidence'

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system='METRIC';bpy.context.scene.unit_settings.scale_length=1
    bpy.context.preferences.filepaths.save_version=0

def mesh(name,verts,faces,uvs=None,colors=None):
    data=bpy.data.meshes.new(name);data.from_pydata(verts,[],faces);data.update()
    obj=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(obj)
    if uvs:
        layer=data.uv_layers.new(name='UVMap')
        for poly,coords in zip(data.polygons,uvs):
            for index,uv in zip(poly.loop_indices,coords):layer.data[index].uv=uv
    if colors:
        layer=data.color_attributes.new(name='Wind',type='FLOAT_COLOR',domain='POINT')
        for entry,color in zip(layer.data,colors):entry.color=color
    return obj

def material(name,folder,stem=None,masked=False):
    stem=stem or name;mat=bpy.data.materials.new(name);mat.use_nodes=True
    nodes=mat.node_tree.nodes;links=mat.node_tree.links;bsdf=nodes.get('Principled BSDF')
    bsdf.inputs['Metallic'].default_value=0
    for suffix in ['albedo','normal','orm']:
        node=nodes.new('ShaderNodeTexImage');node.image=bpy.data.images.load(str(Path(folder)/(stem+'_'+suffix+'.png')),check_existing=True)
        node.label=suffix
        if suffix!='albedo':node.image.colorspace_settings.name='Non-Color'
        if suffix=='albedo':
            links.new(node.outputs['Color'],bsdf.inputs['Base Color'])
            if masked:links.new(node.outputs['Alpha'],bsdf.inputs['Alpha'])
        elif suffix=='normal':
            normal=nodes.new('ShaderNodeNormalMap');links.new(node.outputs['Color'],normal.inputs['Color']);links.new(normal.outputs[0],bsdf.inputs['Normal'])
        else:
            sep=nodes.new('ShaderNodeSeparateColor');links.new(node.outputs['Color'],sep.inputs[0])
            links.new(sep.outputs[1],bsdf.inputs['Roughness']);links.new(sep.outputs[2],bsdf.inputs['Metallic'])
    emission=Path(folder)/(stem+'_emissive.png')
    if emission.exists():
        node=nodes.new('ShaderNodeTexImage');node.image=bpy.data.images.load(str(emission),check_existing=True);node.label='emissive'
        links.new(node.outputs['Color'],bsdf.inputs['Emission Color']);bsdf.inputs['Emission Strength'].default_value=1
    return mat

def export(category,name,metadata,rig=None,texture_stem=None,masked=False):
    folder=OUT/category;folder.mkdir(parents=True,exist_ok=True);stem=texture_stem or name
    source=SOURCE/category/(name+'.blend');source.parent.mkdir(parents=True,exist_ok=True)
    visual=[o for o in bpy.context.scene.objects if o.type=='MESH' and not o.name.endswith(('-col','-colonly'))]
    points=[o.matrix_world@v.co for o in visual for v in o.data.vertices]
    front=bpy.data.objects.new('front_reference',None);bpy.context.collection.objects.link(front)
    front.location=(0,max(p.y for p in points),0);front['meaning']='Blender +Y / Godot -Z visual extent'
    if rig:
        rig.animation_data_create();rig.animation_data.action=None
        for bone in rig.pose.bones:bone.matrix_basis.identity()
    bpy.ops.object.select_all(action='SELECT');bpy.context.scene.frame_set(1)
    bpy.ops.wm.save_as_mainfile(filepath=str(source))
    path=folder/(name+'.glb')
    with tempfile.TemporaryDirectory(prefix='gltf-',dir=SOURCE) as temp:
        temp=Path(temp);intermediate=temp/(name+'.gltf')
        bpy.ops.export_scene.gltf(filepath=str(intermediate),export_format='GLTF_SEPARATE',use_selection=True,
            export_yup=True,export_apply=True,export_tangents=True,export_extras=True,
            export_animations=rig is not None,export_animation_mode='ACTIONS',export_force_sampling=True,
            export_frame_range=False,export_anim_single_armature=True,export_skins=True,export_leaf_bone=False,
            export_vertex_color='ACTIVE',export_all_vertex_colors=False,export_keep_originals=True,
            export_cameras=False,export_lights=False)
        doc=json.loads(intermediate.read_text());assert len(doc['buffers'])==1
        binary=(temp/doc['buffers'][0]['uri']).read_bytes();doc['buffers'][0].pop('uri')
        # All output maps are explicit and shared. Do not rely on Blender's
        # inferred material packing or embed/copy images into each asset.
        suffixes=['albedo','normal','orm']+(['emissive'] if (folder/(stem+'_emissive.png')).exists() else [])
        doc['images']=[{'uri':stem+'_'+suffix+'.png'} for suffix in suffixes]
        if metadata.get('emission_texture'):doc['images'][suffixes.index('emissive')]['uri']=metadata['emission_texture']
        doc['samplers']=[{'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':10497}]
        doc['textures']=[{'source':i,'sampler':0} for i in range(len(suffixes))]
        mat={'name':stem,'pbrMetallicRoughness':{'baseColorTexture':{'index':0},'metallicRoughnessTexture':{'index':2},'metallicFactor':1,'roughnessFactor':1},
             'normalTexture':{'index':1},'occlusionTexture':{'index':2},'doubleSided':masked or metadata.get('double_sided',False)}
        if masked:mat.update(alphaMode='MASK',alphaCutoff=.5)
        if 'emissive' in suffixes:mat.update(emissiveTexture={'index':3},emissiveFactor=[1,1,1])
        if metadata.get('emission_strength'):mat['extensions']={'KHR_materials_emissive_strength':{'emissiveStrength':metadata['emission_strength']}}
        doc['materials']=[mat]
        for m in doc['meshes']:
            for primitive in m['primitives']:primitive['material']=0
        doc.pop('extensionsUsed',None);doc.pop('extensionsRequired',None)
        if metadata.get('emission_strength'):doc['extensionsUsed']=['KHR_materials_emissive_strength']
        if metadata.get('life_animation_extensions'):doc.setdefault('extras',{})['life_animation_extensions']=metadata['life_animation_extensions']
        encoded=json.dumps(doc,separators=(',',':')).encode();encoded+=b' '*((-len(encoded))%4)
        binary+=b'\0'*((-len(binary))%4)
        total=12+8+len(encoded)+8+len(binary)
        path.write_bytes(struct.pack('<4sII',b'glTF',2,total)+struct.pack('<I4s',len(encoded),b'JSON')+encoded+struct.pack('<I4s',len(binary),b'BIN\0')+binary)
    tris=col=0
    for obj in bpy.context.scene.objects:
        if obj.type!='MESH':continue
        obj.data.calc_loop_triangles()
        if obj.name.endswith(('-col','-colonly')):col+=len(obj.data.loop_triangles)
        else:tris+=len(obj.data.loop_triangles)
    maps={}
    for suffix in suffixes:
        p=folder/(metadata['emission_texture'] if suffix=='emissive' and metadata.get('emission_texture') else stem+'_'+suffix+'.png');head=p.read_bytes()[:24]
        maps[suffix]={'file':str(p.relative_to(ROOT)),'size':list(struct.unpack('>II',head[16:24])),'sha256':hashlib.sha256(p.read_bytes()).hexdigest()}
    report=dict(asset=str(path.relative_to(ROOT)),source=str(source.relative_to(ROOT)),triangles=tris,collision_triangles=col,
        sha256=hashlib.sha256(path.read_bytes()).hexdigest(),bytes=path.stat().st_size,textures=maps,metadata=metadata)
    EVIDENCE.mkdir(parents=True,exist_ok=True);(EVIDENCE/f'codex-{name}.json').write_text(json.dumps(report,indent=2)+'\n')
    manifest=SOURCE/'asset_manifest.json';manifest.touch(exist_ok=True)
    with manifest.open('r+') as f:
        fcntl.flock(f,fcntl.LOCK_EX);old=f.read();items=json.loads(old) if old else {};items[category+'/'+name]=report
        f.seek(0);f.write(json.dumps(items,indent=2,sort_keys=True)+'\n');f.truncate()
    print('EXPORT_REPORT '+json.dumps(report));return report
