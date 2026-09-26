"""Blender: inventory model files (tris, size, materials, textures, clips).
blender -b -P tools/external/inventory.py -- out.json file1 file2 ..."""
import bpy, sys, json, os
args = sys.argv[sys.argv.index('--') + 1:]
out, files = args[0], args[1:]
res = {}
for f in files:
    try:
        if f.endswith('.blend'):
            bpy.ops.wm.open_mainfile(filepath=f, load_ui=False)
        else:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            if f.endswith('.fbx'): bpy.ops.import_scene.fbx(filepath=f)
            else: bpy.ops.import_scene.gltf(filepath=f)
    except Exception as e:
        res[f] = {'error': str(e)}; continue
    dg = bpy.context.evaluated_depsgraph_get()
    tris = 0; lo = [1e9] * 3; hi = [-1e9] * 3; mats = set(); tex = set(); vcol = False
    for o in bpy.context.scene.objects:
        if o.type != 'MESH' or o.hide_render: continue
        e = o.evaluated_get(dg); m = e.to_mesh()
        m.calc_loop_triangles(); tris += len(m.loop_triangles)
        vcol = vcol or len(m.color_attributes) > 0
        for v in m.vertices:
            w = e.matrix_world @ v.co
            for i in range(3): lo[i] = min(lo[i], w[i]); hi[i] = max(hi[i], w[i])
        for s in o.material_slots:
            if s.material:
                mats.add(s.material.name)
                if s.material.node_tree:
                    for n in s.material.node_tree.nodes:
                        if n.type == 'TEX_IMAGE' and n.image: tex.add(n.image.name)
        e.to_mesh_clear()
    res[f] = {'tris': tris, 'size_xyz_blender': [round(hi[i] - lo[i], 2) for i in range(3)], 'min_z': round(lo[2], 2),
              'materials': sorted(mats), 'textures': sorted(tex), 'vcol': vcol,
              'actions': sorted(a.name for a in bpy.data.actions),
              'armatures': [o.name for o in bpy.context.scene.objects if o.type == 'ARMATURE'],
              'objects': len([o for o in bpy.context.scene.objects if o.type == 'MESH'])}
json.dump(res, open(out, 'w'), indent=1)
