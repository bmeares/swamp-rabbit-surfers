"""Bake shared 4K botanical material maps in Blender Cycles on CPU."""
from pathlib import Path
import sys,time,json
import numpy as np
import bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
P.reset();src=P.SOURCE/'foliage/atlas-source';out=P.OUT/'foliage';out.mkdir(parents=True,exist_ok=True)
bpy.ops.mesh.primitive_plane_add(size=2);obj=bpy.context.object
mat=bpy.data.materials.new('atlas_bake');mat.use_nodes=True;obj.data.materials.append(mat)
n=mat.node_tree.nodes;l=mat.node_tree.links;n.clear();output=n.new('ShaderNodeOutputMaterial');emit=n.new('ShaderNodeEmission');l.new(emit.outputs[0],output.inputs['Surface'])
scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=1
scene.render.threads_mode='FIXED';scene.render.threads=12
reports=[]
for suffix in ['albedo','normal','orm']:
    source=bpy.data.images.load(str(src/f'foliage_atlas_{suffix}.png'));target=bpy.data.images.new('baked_'+suffix,4096,4096,alpha=True)
    if suffix!='albedo':source.colorspace_settings.name=target.colorspace_settings.name='Non-Color'
    input_node=n.new('ShaderNodeTexImage');input_node.image=source;input_node.interpolation='Closest'
    target_node=n.new('ShaderNodeTexImage');target_node.image=target;n.active=target_node
    for link in list(emit.inputs['Color'].links):l.remove(link)
    l.new(input_node.outputs['Color'],emit.inputs['Color'])
    t=time.perf_counter();bpy.ops.object.bake(type='EMIT',margin=0);elapsed=time.perf_counter()-t
    if suffix=='albedo':
        srcpixels=np.empty(4096*4096*4,np.float32);dstpixels=np.empty_like(srcpixels)
        source.pixels.foreach_get(srcpixels);target.pixels.foreach_get(dstpixels);dstpixels[3::4]=srcpixels[3::4];target.pixels.foreach_set(dstpixels)
    target.filepath_raw=str(out/f'foliage_atlas_{suffix}.png');target.file_format='PNG';target.save()
    reports.append({'map':suffix,'size':[4096,4096],'cpu_bake_seconds':round(elapsed,3)})
    n.remove(input_node);n.remove(target_node);bpy.data.images.remove(source);bpy.data.images.remove(target)
(P.EVIDENCE/'codex-atlas-bake-timings.json').write_text(json.dumps(reports,indent=2)+'\n');print('ATLAS_BAKE_TIMINGS '+json.dumps(reports))
