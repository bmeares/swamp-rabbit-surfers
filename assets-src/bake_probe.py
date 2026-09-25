"""Timed CPU shader bake, actual separate 2K PBR maps for the meter probe."""
from pathlib import Path
import sys,time,json
sys.path.insert(0,str(Path(__file__).resolve().parent))
import bpy
import pipeline as P
P.reset();folder=P.OUT/'pipeline';folder.mkdir(parents=True,exist_ok=True)
bpy.ops.mesh.primitive_plane_add(size=2);obj=bpy.context.object
mat=bpy.data.materials.new('procedural_probe');mat.use_nodes=True;obj.data.materials.append(mat)
n=mat.node_tree.nodes;l=mat.node_tree.links;n.clear()
out=n.new('ShaderNodeOutputMaterial');emit=n.new('ShaderNodeEmission');l.new(emit.outputs[0],out.inputs['Surface'])
uv=n.new('ShaderNodeTexCoord');sep=n.new('ShaderNodeSeparateXYZ');l.new(uv.outputs['UV'],sep.inputs[0])
mask=n.new('ShaderNodeMath');mask.operation='GREATER_THAN';mask.inputs[1].default_value=.5;l.new(sep.outputs['X'],mask.inputs[0])
mix=n.new('ShaderNodeMixRGB');mix.inputs[1].default_value=(.03,.12,.23,1);mix.inputs[2].default_value=(.65,.018,.008,1);l.new(mask.outputs[0],mix.inputs[0])
scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=1
scene.render.threads_mode='FIXED';scene.render.threads=12
results=[]
for suffix,value in [('albedo',None),('normal',(.5,.5,1,1)),('orm',(1,.6,0,1))]:
    image=bpy.data.images.new('probe_'+suffix,width=2048,height=2048,alpha=True)
    if suffix!='albedo':image.colorspace_settings.name='Non-Color'
    tex=n.new('ShaderNodeTexImage');tex.image=image;n.active=tex
    for link in list(emit.inputs['Color'].links):l.remove(link)
    if value:l.new(n.new('ShaderNodeRGB').outputs[0],emit.inputs['Color']);emit.inputs['Color'].links[0].from_node.outputs[0].default_value=value
    else:l.new(mix.outputs[0],emit.inputs['Color'])
    t=time.perf_counter();bpy.ops.object.bake(type='EMIT',margin=4);elapsed=time.perf_counter()-t
    image.filepath_raw=str(folder/('axis_probe_'+suffix+'.png'));image.file_format='PNG';image.save()
    results.append({'map':suffix,'size':[2048,2048],'cpu_bake_seconds':round(elapsed,3)})
(P.EVIDENCE/'codex-bake-benchmark.json').write_text(json.dumps(results,indent=2)+'\n');print('BAKE_TIMINGS '+json.dumps(results))
