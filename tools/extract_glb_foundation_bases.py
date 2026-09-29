"""Blender background script: ground contours of named GLB collision meshes.

blender -b --factory-startup --python tools/extract_glb_foundation_bases.py -- MODEL.glb OUT.json name1,name2
"""
import bpy
import hashlib
import json
import sys
from pathlib import Path


def hull(points):
    points = sorted(set(points))
    if len(points) < 3:
        return points
    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lower = []
    for p in points:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    upper = []
    for p in reversed(points):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    model, out, names = Path(args[0]), Path(args[1]), args[2].split(",")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=str(model))
    contours = []
    for obj in bpy.data.objects:
        if obj.type != "MESH" or obj.name not in names:
            continue
        verts = [obj.matrix_world @ v.co for v in obj.data.vertices]
        if not verts:
            continue
        low = min(v.z for v in verts)
        ground = [(round(v.x, 5), round(-v.y, 5)) for v in verts if v.z <= low + 0.05]
        contour = hull(ground)
        if len(contour) >= 3:
            contours.append({"mesh": obj.name, "minimum_y_m": round(low, 5),
                             "polygon_local_xz": contour})
    missing = sorted(set(names) - {c["mesh"] for c in contours})
    if missing:
        raise RuntimeError(f"Missing collision base meshes: {missing}")
    result = {"schema": 1, "model": str(model),
              "model_sha256": hashlib.sha256(model.read_bytes()).hexdigest(),
              "contours": contours}
    out.write_text(json.dumps(result, indent=2) + "\n")
    print("GLB_FOUNDATION_BASES", str(out), len(contours))


main()
