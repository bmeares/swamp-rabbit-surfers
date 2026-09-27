"""Falls Park core: broad Piedmont granite shelves and two asymmetrical Reedy cascades.

The 124 x 80 m local frame, outer two metre elevations, and named Godot nodes
match the v2 Falls Park contract. Blender coordinates: +Y is north, +Z is up.
Reference: Bennett V02/V04/V07/V09/V12 and W02/W05; all art authored here.
"""
from pathlib import Path
import math
import random
import sys
import json
import struct
import tempfile

import bpy

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "assets-src"))
import pipeline as P
import falls_bank_fit as BANK
from geometry import Geometry

OUT = ROOT / "game/assets/v3/falls_core.glb"
SOURCE = ROOT / "assets-src/landmarks/v3_falls_core.blend"
RNG = random.Random(1005)


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def center(y):
    # Localized OSM Reedy centerline, south (low y) to north. The old near-zero
    # center made a symmetric artificial chute 20-45 m off the surveyed river.
    points=[(-55,-45.7),(-24.8,-38.0),(-9,-28.4),(12.2,2.3),(20.9,19.9),(32.3,43.1),(51.9,82.9)]
    for (y0,x0),(y1,x1) in zip(points,points[1:]):
        if y<=y1:
            return x0+(x1-x0)*(y-y0)/(y1-y0)
    return points[-1][1]


def half_width(y):
    # The channel opens across a broad shelf then gathers into the lower pool.
    # Banks meander at different frequencies so neither edge forms a chute.
    s=-y
    return (8.0 + 9.8 * smooth(-35, -18, s) - 7.3 * smooth(5, 22, s)
            + 1.2 * math.sin(s*.12) + .55 * math.sin(s*.31))


def profile(y, side):
    # Two channels reach the same lower pool by different routes. The east
    # channel is a long inclined sheet; the west has short shelves and lips.
    s=-y
    if side > 0:
        return -0.5 - 2.5 * smooth(-19, -13, s) - 3.2 * smooth(-11, -4, s) - 2.3 * smooth(-2, 4, s)
    return -0.5 - 1.4 * smooth(-20, -16, s) - 3.0 * smooth(-13, -7, s) - 1.2 * smooth(-5, -1, s) - 2.4 * smooth(0, 6, s)


def ripple(x, y):
    # Coherent low-amplitude strata, no tile teeth or triangular bank walls.
    return (0.12 * math.sin(x * .28 + y * .09) + 0.07 * math.sin(x * .71 - y * .22)
            + 0.05 * math.cos(x * .49 + y * .37))


def ground_z(x, y):
    c = center(y)
    r = abs(x - c)
    w = half_width(y)
    left = profile(y, -1)
    right = profile(y, 1)
    side_mix = smooth(-3, 3, x - c)
    bed = left * (1-side_mix) + right * side_mix - .48
    # The large granite middle shelf splits the water at low flow. Smaller
    # ledges step toward two deep pools; these are part of the terrain collider.
    shelf = (1.65 * math.exp(-abs((x-c+4.0)/10.5)**4 - abs((y-7.5)/8.5)**4)
             + 1.12 * math.exp(-abs((x-c+10)/5.5)**4 - abs((y-18)/5.2)**4)
             + .86 * math.exp(-abs((x-c-7.5)/5.0)**4 - abs((y+1)/5.0)**4)
             + .42 * math.exp(-((x-c+2)/15.0)**2 - ((y-5)/13.0)**2))
    shelf *= 1+.10*math.sin(x*.45+y*.32)+.06*math.sin(x*.91-y*.28)
    river = bed + shelf + ripple(x,y) * .55
    bank = smooth(w-1, w+18, r)
    # Bank tops use the actual surveyed outer frame; internal grade is broad.
    garden_bank = .15 + .28*math.sin(y*.08) + .12*math.cos(x*.07)
    z = river*(1-bank) + garden_bank*bank
    # Match every outer edge to the calibrated terrain sample, rather than a
    # hand-shaped vertical escarpment at the edge of the 124x80 terrain hole.
    perimeter = 1-smooth(0, 9, min(62-abs(x),40-abs(y)))
    z += (BANK.sample(x,y)-z)*perimeter
    return z


def water_z(x,y):
    blend=smooth(-7,7,x-center(y))
    return profile(y,-1)*(1-blend)+profile(y,1)*blend + .055


def terrain():
    g = Geometry()
    nx, ny = 124, 80
    verts=[]
    for j in range(ny+1):
        y=-40+j
        for i in range(nx+1):
            x=-62+i
            verts.append((x,y,ground_z(x,y)))
    faces=[];uv=[]
    for j in range(ny):
        for i in range(nx):
            a=j*(nx+1)+i
            f=(a,a+1,a+nx+2,a+nx+1)
            faces.append(f)
            x=-62+i+.5;y=-40+j+.5;r=abs(x-center(y));w=half_width(y)
            rock = r < w+3 and -11 < y < 27
            region=('black' if math.sin(x*.47+y*.19)>.15 else 'steel') if rock else 'dark_paint' if r<w+8 else 'paint'
            uv.append([g.uv_at(region,(verts[k][0]/5)%1,(verts[k][1]/5)%1) for k in f])
    # One visual and one exact matching concave collider. Godot's falls_y grid
    # samples the visual surface; no different hidden collision profile exists.
    offset=len(g.v)
    for p in verts:g.vert(p)
    for f,c in zip(faces,uv):g.face([offset+k for k in f],c)
    mat=P.material('falls_park',P.OUT/'landmarks')
    obj=g.object('falls_park_terrain',mat)
    obj.data.set_sharp_from_angle(angle=math.radians(50))
    P.mesh('terrain-colonly',verts,faces,uv)


def add_strip(g, name, y0,y1, center_fn, width_fn, elevation_fn, slices=120, across=24):
    start=len(g.v)
    for j in range(slices+1):
        y=y0+(y1-y0)*j/slices
        c=center_fn(y);w=width_fn(y)
        for i in range(across+1):
            x=c+w*(2*i/across-1)
            g.vert((x,y,elevation_fn(x,y)))
    for j in range(slices):
        for i in range(across):
            a=start+j*(across+1)+i
            g.face((a,a+1,a+across+2,a+across+1),
                   [g.uv_at('glass',u,v) for u,v in ((i/across,j/slices),((i+1)/across,j/slices),((i+1)/across,(j+1)/slices),(i/across,(j+1)/slices))])


def water():
    g=Geometry()
    # One connected Reedy surface across the stepped granite. Stone rises
    # through shallow sections; discontinuous strips left square pool seams.
    add_strip(g,'river',-40,40,center,lambda y:half_width(y)-.65,water_z,320,40)
    g.object('water',P.material('falls_park',P.OUT/'landmarks'))


def granite():
    # Sparse rounded ledge silhouettes lift above the baked shelf. The collider
    # remains the continuous sculpted surface underneath them.
    g=Geometry()
    for x,y,rx,ry,h in [(center(14)-2,14,6,7,.42),(center(19)-11,19,4.5,3,.28),(center(14)+8,14,4,4,.26),
                        (center(2)+2,2,5,3,.22),(center(-4)-5,-4,3,4,.25),(center(-11)+11,-11,3.4,2.4,.25)]:
        z=ground_z(x,y)-.1
        g.ellipsoid((x,y,z),(rx,ry,h),'steel',None,24,8)
    g.object('granite_ledges',P.material('falls_park',P.OUT/'landmarks'))


def main():
    P.reset()
    terrain();water();granite()
    OUT.parent.mkdir(parents=True,exist_ok=True)
    SOURCE.parent.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE))
    # GLB geometry refers to the existing authored v2 material atlas. Keeping
    # its external URI avoids another 36 MB of copied or reimported textures.
    with tempfile.TemporaryDirectory(prefix='v3-falls-') as tmp:
        path=Path(tmp)/'core.gltf'
        bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLTF_SEPARATE',export_yup=True,
            export_apply=True,export_extras=True,export_cameras=False,export_lights=False)
        doc=json.loads(path.read_text())
        raw=(Path(tmp)/doc['buffers'][0]['uri']).read_bytes()
        doc['buffers'][0].pop('uri')
        atlas_kinds={'albedo','normal','orm','emissive'}
        seen=set()
        for im in doc['images']:
            low=im.get('uri','').lower()
            suffix=next((s for s in atlas_kinds if low.endswith('_'+s+'.png')),None)
            if suffix is None:
                raise ValueError(f'Unknown Falls atlas image: {low}')
            seen.add(suffix)
            im.clear()
            im['uri']='../v2/landmarks/falls_park_'+suffix+'.png'
        assert seen==atlas_kinds, f'Falls material atlas incomplete: {seen}'
        for m in doc['materials']:
            assert m.get('emissiveFactor',[0,0,0])==[1,1,1]
            tex=m.get('emissiveTexture',{}).get('index')
            assert tex is None or doc['images'][doc['textures'][tex]['source']]['uri'].endswith('_emissive.png'), m
        encoded=json.dumps(doc,separators=(',',':')).encode()
        encoded+=b' '*((-len(encoded))%4)
        raw+=b'\0'*((-len(raw))%4)
        total=12+8+len(encoded)+8+len(raw)
        OUT.write_bytes(struct.pack('<4sII',b'glTF',2,total)+struct.pack('<I4s',len(encoded),b'JSON')+encoded+struct.pack('<I4s',len(raw),b'BIN\0')+raw)
    print('V3_FALLS_CORE',OUT,OUT.stat().st_size)

if __name__=='__main__':main()
