"""Build compact stylized Greenville Zoo residents as smooth GLBs.

Run: blender -b -noaudio --python assets-src/build_zoo_animals.py
The four prominent exhibit subjects replace close-up primitive stand-ins;
the other verified residents retain their lightweight runtime silhouettes.
"""

from pathlib import Path
import math
import os
import bpy
from mathutils import Vector


OUT = Path(__file__).resolve().parents[1] / "game/assets/v3/zoo"
OUT.mkdir(parents=True, exist_ok=True)


def material(name, rgb):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    m.use_nodes = True
    shader = m.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*rgb, 1)
    shader.inputs["Roughness"].default_value = 0.9
    return m


SAND = material("Giraffe cream", (0.82, 0.61, 0.34))
PATCH = material("Giraffe russet patches", (0.48, 0.23, 0.10))
HOOF = material("Dark hooves", (0.20, 0.17, 0.13))
LEOPARD = material("Amur leopard gold", (0.77, 0.58, 0.32))
PALE = material("Pale muzzle and belly", (0.92, 0.82, 0.60))
ROSETTE = material("Rosette chocolate", (0.18, 0.13, 0.11))
ORANGE = material("Orangutan russet", (0.63, 0.24, 0.10))
FACE = material("Primate face", (0.31, 0.22, 0.19))
RED = material("Red panda copper", (0.72, 0.27, 0.12))
WHITE = material("Red panda mask", (0.91, 0.83, 0.65))
DEEP = material("Deep brown paws", (0.23, 0.16, 0.14))
EYE = material("Eyes", (0.045, 0.042, 0.038))


def giraffe_coat_material():
    """Paint irregular Masai-style patches into the GLB material, never geometry."""
    width = height = 512
    image = bpy.data.images.new("Giraffe coat paint", width=width, height=height, alpha=True)
    pixels = [0.0] * (width * height * 4)
    nx, ny = 10, 8

    def jitter(x, y, salt):
        n = (x * 73856093) ^ (y * 19349663) ^ salt
        n = (n ^ (n >> 13)) * 1274126177
        return float(n & 65535) / 65535.0

    for py in range(height):
        v = (py + 0.5) / height
        for px in range(width):
            u = (px + 0.5) / width
            # A little low-frequency warp breaks the regular Voronoi cells.
            x = u * nx + 0.16 * math.sin(v * 31.0 + u * 7.0)
            y = v * ny + 0.13 * math.sin(u * 39.0 - v * 9.0)
            cx, cy = math.floor(x), math.floor(y)
            nearest = second = 1e9
            cell = (0, 0)
            for ox in (-1, 0, 1):
                for oy in (-1, 0, 1):
                    gx, gy = cx + ox, cy + oy
                    sx = gx + 0.22 + 0.56 * jitter(gx % nx, gy, 17)
                    sy = gy + 0.22 + 0.56 * jitter(gx % nx, gy, 53)
                    d = (x - sx) ** 2 + (y - sy) ** 2
                    if d < nearest:
                        second = nearest
                        nearest = d
                        cell = (gx % nx, gy)
                    elif d < second:
                        second = d
            seam = math.sqrt(second) - math.sqrt(nearest)
            if seam < 0.19:
                color = (0.91, 0.78, 0.53)
            else:
                shade = 0.83 + 0.28 * jitter(cell[0], cell[1], 91)
                color = (0.47 * shade, 0.235 * shade, 0.09 * shade)
            at = (py * width + px) * 4
            pixels[at:at + 4] = (*color, 1.0)
    image.pixels = pixels
    image.filepath_raw = str(OUT / "masai_giraffe_coat.png")
    image.file_format = "PNG"
    image.save()
    image.pack()
    coat = material("Giraffe smooth painted coat", (1.0, 1.0, 1.0))
    nodes = coat.node_tree.nodes
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    coat.node_tree.links.new(texture.outputs["Color"], nodes.get("Principled BSDF").inputs["Base Color"])
    return coat


COAT = giraffe_coat_material()


def reset():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)


def sphere(name, center, scale, mat, segments=16, rings=10):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, location=center)
    ob = bpy.context.object
    ob.name = name
    ob.scale = scale
    ob.data.materials.append(mat)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    for face in ob.data.polygons:
        face.use_smooth = True
    return ob


def taper(name, start, end, bottom, top, mat, vertices=12):
    a, b = Vector(start), Vector(end)
    direction = b - a
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=bottom, radius2=top,
                                    depth=direction.length, location=(a + b) / 2)
    ob = bpy.context.object
    ob.name = name
    ob.rotation_mode = "QUATERNION"
    ob.rotation_quaternion = direction.to_track_quat("Z", "Y")
    ob.data.materials.append(mat)
    for face in ob.data.polygons:
        face.use_smooth = True
    return ob


def eyes(name, x, y, z, separation, radius=0.055):
    for sign in (-1, 1):
        sphere(f"{name} eye", (x + sign * separation, y, z),
               (radius, radius * 0.65, radius), EYE, 10, 7)


def finish(name):
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for ob in meshes:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    meshes[0].name = name
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB",
                              use_selection=True, export_yup=True, export_apply=True)
    print(f"ZOO_GLB {name} faces={len(meshes[0].data.polygons)} path={OUT/name}.glb")


def giraffe():
    reset()
    # Long legs and a gently sloping back make the Masai silhouette readable
    # from the encounter deck. The patchwork is baked into COAT's base color.
    sphere("smooth painted torso", (0, 0.03, 2.44), (0.61, 1.27, 0.61), COAT, 24, 14)
    sphere("sloping shoulder", (0, -0.66, 2.55), (0.55, 0.60, 0.59), COAT, 20, 12)
    sphere("rounded rump", (0, 0.82, 2.36), (0.53, 0.55, 0.51), COAT, 20, 12)
    taper("painted rising neck", (0, -0.82, 2.55), (0, -1.18, 4.94),
          0.32, 0.18, COAT, 20)
    sphere("long refined head", (0, -1.42, 5.01), (0.28, 0.45, 0.22), SAND, 20, 12)
    sphere("soft muzzle", (0, -1.75, 4.94), (0.23, 0.18, 0.14), PALE)
    sphere("dark nostril", (0, -1.89, 4.97), (0.12, 0.055, 0.05), HOOF, 12, 7)
    eyes("giraffe", 0, -1.56, 5.15, 0.215, 0.063)
    for side in (-1, 1):
        taper("ossicone stalk", (side * 0.155, -1.22, 5.19),
              (side * 0.18, -1.20, 5.54), 0.062, 0.037, SAND, 10)
        sphere("ossicone tip", (side * 0.18, -1.20, 5.56),
               (0.075, 0.075, 0.075), PATCH, 10, 7)
        sphere("leaf ear", (side * 0.32, -1.19, 5.14),
               (0.23, 0.11, 0.105), SAND)
        for fore in (-1, 1):
            hip_y = -0.82 if fore < 0 else 0.88
            knee_y = -0.88 if fore < 0 else 1.02
            ankle_y = -0.90 if fore < 0 else 0.96
            hip = (side * 0.43, hip_y, 2.10 if fore < 0 else 2.02)
            knee = (side * 0.45, knee_y, 1.07)
            ankle = (side * 0.46, ankle_y, 0.21)
            taper("long upper leg", hip, knee, 0.18, 0.12, SAND, 14)
            sphere("small knee", knee, (0.125, 0.13, 0.13), SAND, 12, 8)
            taper("long lower leg", knee, ankle, 0.11, 0.085, SAND, 14)
            sphere("split hoof", (ankle[0], ankle[1] - 0.06, 0.12),
                   (0.145, 0.20, 0.12), HOOF, 12, 8)
    # A continuous short mane follows the back of the neck. The former row
    # of pointed tufts looked like dinosaur spikes at the close camera.
    taper("short mane ridge", (0, -0.58, 2.78), (0, -0.89, 4.88),
          0.11, 0.075, PATCH, 12)
    taper("slim tail", (0, 1.18, 2.39), (0, 1.70, 1.61),
          0.055, 0.036, SAND, 9)
    sphere("dark tail tuft", (0, 1.75, 1.54), (0.11, 0.13, 0.27), PATCH)
    finish("masai_giraffe")


def leopard():
    reset()
    sphere("sleek torso", (0, 0, 0.78), (0.39, 0.94, 0.38), LEOPARD, 20, 12)
    sphere("pale chest", (0, -0.56, 0.68), (0.31, 0.42, 0.29), PALE)
    sphere("cat head", (0, -0.96, 0.94), (0.34, 0.34, 0.29), LEOPARD)
    sphere("muzzle", (0, -1.22, 0.81), (0.23, 0.16, 0.15), PALE)
    sphere("nose", (0, -1.38, 0.86), (0.09, 0.08, 0.065), DEEP, 10, 7)
    eyes("leopard", 0, -1.23, 1.02, 0.15, 0.06)
    for side in (-1, 1):
        sphere("rounded ear", (side * 0.24, -0.99, 1.18), (0.11, 0.10, 0.13), LEOPARD)
        for fore in (-0.58, 0.58):
            taper("spotted leg", (side * 0.28, fore, 0.68), (side * 0.29, fore - 0.03, 0.13),
                  0.13, 0.10, LEOPARD)
            sphere("broad paw", (side * 0.29, fore - 0.13, 0.1), (0.14, 0.21, 0.10), PALE)
    tail = [(0, 0.75, 0.86), (0, 1.12, 0.75), (0.06, 1.43, 0.48), (0.12, 1.68, 0.54)]
    for a, b in zip(tail, tail[1:]):
        taper("long ringed tail", a, b, 0.11, 0.09, LEOPARD, 10)
    sphere("tail tip", tail[-1], (0.12, 0.14, 0.13), ROSETTE)
    for side in (-1, 1):
        for row, yy in enumerate((-0.69, -0.4, -0.1, 0.2, 0.5, 0.76)):
            for band, zz in enumerate((0.66, 0.86, 1.06)):
                sphere("dark rosette", (side * 0.37, yy + 0.05 * (band % 2), zz),
                       (0.026, 0.07, 0.052), ROSETTE, 8, 5)
    finish("amur_leopard")


def orangutan():
    reset()
    sphere("broad russet torso", (0, 0, 1.19), (0.55, 0.39, 0.72), ORANGE, 20, 12)
    sphere("round head", (0, -0.12, 2.08), (0.40, 0.40, 0.42), ORANGE, 20, 12)
    sphere("face mask", (0, -0.47, 2.03), (0.31, 0.105, 0.31), FACE)
    sphere("wide muzzle", (0, -0.53, 1.84), (0.22, 0.10, 0.12), FACE)
    eyes("orangutan", 0, -0.56, 2.18, 0.14, 0.06)
    for side in (-1, 1):
        sphere("cheek", (side * 0.31, -0.28, 1.98), (0.14, 0.18, 0.19), ORANGE)
        taper("long arm", (side * 0.48, -0.03, 1.69), (side * 0.83, -0.16, 0.38),
              0.20, 0.13, ORANGE, 14)
        sphere("hand", (side * 0.84, -0.20, 0.30), (0.16, 0.15, 0.20), FACE)
        taper("bent leg", (side * 0.30, 0.05, 0.7), (side * 0.34, -0.08, 0.19),
              0.21, 0.17, ORANGE, 14)
        sphere("wide foot", (side * 0.35, -0.24, 0.13), (0.20, 0.31, 0.12), FACE)
    finish("orangutan")


def red_panda():
    reset()
    sphere("red panda body", (0, 0.08, 0.49), (0.30, 0.57, 0.32), RED, 20, 12)
    sphere("pale belly", (0, -0.12, 0.42), (0.29, 0.40, 0.19), DEEP)
    sphere("red panda head", (0, -0.50, 0.82), (0.32, 0.29, 0.29), RED, 20, 12)
    for side in (-1, 1):
        sphere("white cheek", (side * 0.18, -0.745, 0.76), (0.16, 0.07, 0.14), WHITE)
        sphere("dark tear mark", (side * 0.145, -0.81, 0.84), (0.075, 0.035, 0.105), DEEP, 11, 7)
        sphere("white brow", (side * 0.16, -0.80, 0.96), (0.13, 0.045, 0.075), WHITE, 11, 7)
    sphere("muzzle", (0, -0.79, 0.69), (0.19, 0.08, 0.10), WHITE)
    sphere("small nose", (0, -0.83, 0.71), (0.07, 0.07, 0.06), DEEP, 10, 7)
    eyes("red panda", 0, -0.82, 0.86, 0.13, 0.045)
    for side in (-1, 1):
        sphere("dark pointed ear", (side * 0.24, -0.54, 1.07), (0.13, 0.10, 0.18), DEEP, 12, 8)
        for fore in (-0.32, 0.32):
            taper("short black leg", (side * 0.22, fore, 0.43), (side * 0.22, fore - 0.02, 0.10),
                  0.10, 0.08, DEEP, 10)
    tail = [(0, 0.48, 0.49), (0, 0.87, 0.46), (0.10, 1.20, 0.41), (0.17, 1.42, 0.43)]
    for i, (a, b) in enumerate(zip(tail, tail[1:])):
        taper("bushy banded tail", a, b, 0.18, 0.16 if i < 2 else 0.09,
              WHITE if i == 1 else RED, 14)
    for y in (0.64, 1.05, 1.32):
        sphere("tail ring", (0.05, y, 0.46), (0.19, 0.08, 0.17), WHITE, 12, 8)
    finish("red_panda")


builders = {"giraffe": giraffe, "leopard": leopard, "orangutan": orangutan, "red_panda": red_panda}
only = os.environ.get("ZOO_ONLY", "")
for name, builder in builders.items():
    if not only or name == only:
        builder()
