"""Meter cube with its front face mapped to the atlas's red half."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
import bpy
import pipeline as P
P.reset();name='axis_probe';folder=P.OUT/'pipeline'
bpy.ops.mesh.primitive_cube_add(size=1,location=(0,0,.5));o=bpy.context.object;o.name=name
bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
for poly in o.data.polygons:
    for index in poly.loop_indices:o.data.uv_layers.active.data[index].uv=(.75,.5) if poly.normal.y>.9 else (.25,.5)
o.data.materials.append(P.material(name,folder))
bpy.ops.mesh.primitive_cube_add(size=1,location=(0,0,.5));c=bpy.context.object;c.name='axis_probe-col'
bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
P.export('pipeline',name,{'expected_dimensions_m':[1,1,1],'front_witness':'red atlas region on front face at Godot Z=-0.5','test_only':True})
