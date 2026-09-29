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
sys.path.insert(0, str(Path(__file__).resolve().parent))
import pipeline as P
import v3_falls_bank as BANK
from geometry import Geometry

OUT = ROOT / "game/assets/v3/falls_core.glb"
SOURCE = ROOT / "assets-src/landmarks/v3_falls_core.blend"
RNG = random.Random(1005)


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def center(y):
    # OSM Reedy centerline in the corrected bridge frame (world origin 0,95).
    # Blender +Y exports to Godot -Z, flowing south across the rock shelves.
    points=[(-50,-13),(-46.4,-11.9),(-27.1,-11.3),(-11.6,-6.1),
            (5,-6.2),(24.8,-6.5),(34.4,-7.0),(44,-8.6),(50,-12.3)]
    for (y0,x0),(y1,x1) in zip(points,points[1:]):
        if y<=y1:
            return x0+(x1-x0)*(y-y0)/(y1-y0)
    return points[-1][1]


def half_width(y):
    # Upstream of the shelves the shaded Reedy is 12–18 m across (D07/W01).
    # It fans across exposed granite at the falls, then gathers below them.
    return (8.0 + 10.2 * smooth(-36, -25, y) - 10.5 * smooth(-8, 13, y)
            + .7 * math.sin(y*.16) + .35 * math.sin(y*.39))


WATER_PROFILE = [
    # The DEM thalweg falls from -5.1 to -11.2 m along these 80 m. Three
    # short granite lips condense that measured drop into visible cascades;
    # the intervening reaches stay dark. Heights are relative to MODEL_Y.
    (-40,-4.90), (-36,-5.30), (-33,-6.70), (-30,-7.05),
    (-26,-7.35), (-23,-8.40), (-20,-8.72), (-14,-9.06),
    (-11,-9.22), (-8,-9.90), (-5,-10.10), (0,-10.15),
    (5,-10.40), (10,-10.55), (20,-10.80), (40,-10.94),
]


def ripple(x, y):
    # Coherent low-amplitude strata, no tile teeth or triangular bank walls.
    return (0.12 * math.sin(x * .28 + y * .09) + 0.07 * math.sin(x * .71 - y * .22)
            + 0.05 * math.cos(x * .49 + y * .37))


def ground_z(x, y):
    c = center(y)
    r = abs(x - c)
    w = half_width(y)
    dem = BANK.sample(x, y)
    # The large granite middle shelf splits the water at low flow. Smaller
    # ledges step toward two deep pools; these are part of the terrain collider.
    shelf = (1.05 * math.exp(-abs((x-c+4.0)/10.5)**4 - abs((y+22)/8.5)**4)
             + .80 * math.exp(-abs((x-c+10)/5.5)**4 - abs((y+29)/5.2)**4)
             + .60 * math.exp(-abs((x-c-7.5)/5.0)**4 - abs((y+13)/5.0)**4)
             + .18 * math.exp(-((x-c+2)/15.0)**2 - ((y+22)/13.0)**2))
    shelf *= .72*(1+.10*math.sin(x*.45+y*.32)+.06*math.sin(x*.91-y*.28))
    # Keep the surveyed banks, but cut the water channel to the authored water
    # grade wherever the 4 m DEM smears a rock bank across it. The short
    # granite shelves rise through that broad sheet rather than replacing the
    # river with dry gray slabs.
    river = min(dem, water_z(x,y)-.38) + shelf + ripple(x,y) * .18
    bank = smooth(w-.5, w+20, r)
    z = river*(1-bank) + dem*bank
    perimeter = 1-smooth(0, 5, min(62-abs(x),40-abs(y)))
    z += (dem-z)*perimeter
    return z


def water_z(x,y):
    # The ledges are fractured granite, not three straight weirs. Bend each
    # physical lip across the channel with two broad, smooth lateral waves.
    # Terrain and swim support both sample this same function/mesh.
    u = x-center(y)
    bend = (2.7*math.sin(u*.19+.4) + 1.1*math.sin(u*.43-1.2)
            + .45*math.sin(u*.77+.8))
    bend *= smooth(-40,-34,y) * (1-smooth(-7,1,y))
    y += bend
    for (y0,z0),(y1,z1) in zip(WATER_PROFILE,WATER_PROFILE[1:]):
        if y <= y1:
            return z0 + (z1-z0)*((y-y0)/(y1-y0))
    return WATER_PROFILE[-1][1]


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
            rock = r < w+9 and -36 < y < 0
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
    for x,y,rx,ry,h in [(center(-19)-2,-19,6,7,.16),(center(-29)-11,-29,4.5,3,.12),(center(-19)+8,-19,4,4,.14),
                        (center(-12)+2,-12,5,3,.12),(center(-7)-5,-7,3,4,.13),(center(1)+11,1,3.4,2.4,.12)]:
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
