"""Yard and playground props (nb-homes, build 3): driveway pad, and the Ella Mae Logan Park play area.

Blender: +Y front (Godot -Z), Z up, origin = base centre at ground; one visual mesh per glb (multimesh props).
Colliders are placed by world_builder._nb_playground with the SAME numbers as below (keep the two in step).
Run: python3 assets-src/build_neighborhood_yard_textures.py
     blender -b -P assets-src/build_neighborhood_yard_props.py -- driveway_pad playground_slide_tower playground_swing_set \
        playground_spring_rider playground_shade_sail playground_surface
"""
from pathlib import Path
import sys,math,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import Geometry
from build_civic_v2 import quad
from neighborhood_export import finish

STEPS=7            # slide tower stairs: 7 treads of 0.2 m rise, 0.28 m deep, 1.0 m wide, on the +Y side
DECK_Z=1.4
def slide_path():  # (x, z) stations of the wave slide, from the deck edge (+X) to the ground
    pts=[]
    for i in range(13):
        t=i/12;pts.append((1.1+3.3*t,0.30+(DECK_Z-0.30)*(1-t)**1.8))
    return pts

def pyramid(g,c,hw,hd,z0,z1,region):
    x,y=c;a=[(x-hw,y-hd,z0),(x+hw,y-hd,z0),(x+hw,y+hd,z0),(x-hw,y+hd,z0)];apex=(x,y,z1)
    for i in range(4):
        ids=[g.vert(a[i]),g.vert(a[(i+1)%4]),g.vert(apex)];g.face(ids,[g.uv_at(region,0,0),g.uv_at(region,1,0),g.uv_at(region,.5,1)])

def chute(g,path,width,wall,bed,side):
    prof=[(-width/2-.05,wall),(-width/2,wall),(-width/2,0),(width/2,0),(width/2,wall),(width/2+.05,wall)]
    rows=[[g.vert((x,y,z+dz)) for y,dz in prof] for x,z in path]
    for j in range(len(path)-1):
        for k in range(len(prof)-1):
            region=bed if k==2 else side
            g.face((rows[j][k],rows[j][k+1],rows[j+1][k+1],rows[j+1][k]),[g.uv_at(region,u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])

def slide_tower(g):
    g.box((0,0,DECK_Z),(2.2,2.2,.10),'wood',bevel=.01,bevel_segments=1)
    for sx in (-1,1):
        for sy in (-1,1):g.box((sx*1.05,sy*1.05,1.55),(.13,.13,3.1),'paint',bevel=.012,bevel_segments=1)
    pyramid(g,(0,0),1.42,1.42,2.85,3.6,'red');g.ellipsoid((0,0,3.64),(.07,.07,.07),'cloth',segments=10,rings=5)
    g.box((0,-1.05,1.80),(2.0,.05,.72),'skin');g.box((0,-1.05,2.20),(2.05,.07,.06),'chrome')      # back panel
    g.box((-1.05,0,1.80),(.05,2.0,.72),'skin');g.box((-1.05,0,2.20),(.07,2.05,.06),'chrome')      # side panel (climbing wall below)
    for sx in (-1,1):g.box((1.05,sx*.78,1.80),(.05,.45,.72),'skin')                                # guards either side of the slide gap
    for sx in (-1,1):g.box((sx*.72,1.05,1.80),(.45,.05,.72),'skin')                                 # guards either side of the stair gap
    for j in range(STEPS):
        top=.2*(j+1);g.box((0,2.92-.28*j,top/2),(1.0,.28,top),'wood',bevel=.006,bevel_segments=1)
    # climbing wall: a 46 degree board from the deck edge (x -1.1, z 1.4) to the ground (x -2.4, z .05), coloured holds
    quad(g,[(-1.1,-.95,DECK_Z),(-1.1,.95,DECK_Z),(-2.4,.95,.05),(-2.4,-.95,.05)],'dark_paint')
    for s_,y_,r in [(.15,-.6,'cloth'),(.30,.5,'pants'),(.45,.1,'red'),(.55,-.55,'paint'),(.68,.6,'cloth'),(.80,-.1,'pants'),(.90,.55,'red'),(.25,.05,'cloth')]:
        g.box((-1.1-1.3*s_-.05,y_,DECK_Z-1.35*s_+.04),(.14,.16,.14),r)
    path=slide_path();chute(g,path,.6,.17,'pants','cloth')
    g.rod((1.05,-.4,DECK_Z+.02),(1.05,.4,DECK_Z+.02),.03,'chrome',sides=8)

def swing_set(g):
    g.box((0,0,2.45),(4.6,.13,.13),'paint',bevel=.015,bevel_segments=1)
    for sx in (-1,1):
        for sy in (-1,1):g.rod((sx*2.2,sy*.8,0),(sx*2.2,0,2.45),.05,'paint',sides=8)
        g.rod((sx*2.2,-.4,1.3),(sx*2.2,.4,1.3),.03,'steel',sides=6)
    for x,kind in [(-1.3,'belt'),(0.0,'belt'),(1.3,'bucket')]:
        w=.21 if kind=='belt' else .19
        for s in (-1,1):g.rod((x+s*w,0,2.4),(x+s*w,0,.62 if kind=='belt' else .72),.012,'chrome',sides=4)
        if kind=='belt':g.box((x,0,.55),(.50,.19,.05),'black',bevel=.015,bevel_segments=1)
        else:
            g.box((x,0,.55),(.42,.38,.10),'red');g.box((x,.19,.72),(.42,.03,.26),'red');g.box((x,-.19,.72),(.42,.03,.26),'red')
            for s in (-1,1):g.box((x+s*.21,0,.72),(.03,.38,.26),'red')

def spring_rider(g):
    g.box((0,0,.02),(.55,.45,.04),'steel')
    pts=[]
    for i in range(49):
        t=i/48;a=t*math.tau*5;pts.append((.075*math.cos(a),.075*math.sin(a),.05+.40*t))
    g.tube(pts,[.014]*49,'steel',sides=6)
    g.box((0,0,.47),(.30,.30,.04),'steel')
    g.ellipsoid((0,0,.72),(.17,.36,.22),'pants',segments=14,rings=8)            # body
    g.ellipsoid((0,.36,.98),(.12,.15,.13),'pants',segments=12,rings=7)         # head
    for s in (-1,1):
        g.ellipsoid((s*.055,.31,1.22),(.032,.055,.17),'pants',segments=8,rings=5)
        g.ellipsoid((s*.055,.315,1.20),(.018,.03,.13),'red',segments=6,rings=4)
        g.ellipsoid((s*.07,.47,1.02),(.02,.02,.02),'black',segments=6,rings=3)  # eyes
        g.box((s*.24,.06,.50),(.10,.16,.03),'red')                              # foot rests
    g.ellipsoid((0,-.38,.82),(.075,.075,.075),'white',segments=8,rings=5)      # tail
    g.ellipsoid((0,.49,.95),(.03,.02,.02),'red',segments=6,rings=3)            # nose
    g.rod((-.17,.20,1.02),(.17,.20,1.02),.014,'chrome',sides=6)

SAIL=[(-3.0,-2.0,4.2),(3.2,-1.5,3.4),(0.2,3.2,3.8)]
def shade_sail(g):
    for x,y,h in SAIL:g.rod((x,y,-.3),(x,y,h),.07,'steel',sides=10);g.ellipsoid((x,y,h+.03),(.09,.09,.06),'chrome',segments=8,rings=4)
    n=8
    def pt(i,j,scale=1.0,dz=0.0):  # barycentric grid, sagging between the corners
        a,b,c=[Vector3 for Vector3 in SAIL];u=i/n;v=j/n;w=1-u-v
        cx=sum(p[0] for p in SAIL)/3;cy=sum(p[1] for p in SAIL)/3;cz=sum(p[2] for p in SAIL)/3
        x=w*a[0]+u*b[0]+v*c[0];y=w*a[1]+u*b[1]+v*c[1];z=w*a[2]+u*b[2]+v*c[2]
        sag=-1.2*u*v*w*3.0-.15*math.sin(math.pi*u)*math.sin(math.pi*v)
        x=cx+(x-cx)*scale;y=cy+(y-cy)*scale
        return (x,y,z-.35+sag+dz)
    for i in range(n):
        for j in range(n-i):
            tri=[(i,j),(i+1,j),(i,j+1)];g.face([g.vert(pt(*t)) for t in tri],[g.uv_at('paint',.5,.5)]*3)
            if i+j<n-1:
                tri=[(i+1,j),(i+1,j+1),(i,j+1)];g.face([g.vert(pt(*t)) for t in tri],[g.uv_at('paint',.5,.5)]*3)

def surface(g):
    g.box((0,0,-.57),(5,5,1.2),'rubber')   # 1.2 m deep skirt: world_builder seats the pad on the slope (buries the downhill side)
    quad(g,[(-2.5,-.4,.034),(2.5,-1.2,.034),(2.5,-.6,.034),(-2.5,.2,.034)],'paint')
    g.ellipsoid((1.3,1.3,.03),(.85,.85,.004),'cloth',segments=16,rings=3)
    g.ellipsoid((-1.4,-1.5,.03),(.6,.6,.004),'dark_paint',segments=14,rings=3)

def driveway(g):
    g.box((0,0,-.11),(2.7,3.0,.26),'white')

BUILD={'driveway_pad':driveway,'playground_slide_tower':slide_tower,'playground_swing_set':swing_set,'playground_spring_rider':spring_rider,
       'playground_shade_sail':shade_sail,'playground_surface':surface}

def main(name):
    P.reset();mat=P.material(name,P.OUT/'props','playground_atlas');g=Geometry();BUILD[name](g);g.object(name,mat)
    meta={'family':'yard and playground','origin':'base centre at ground','double_sided':True,'authored':'original; Ella Mae Logan Park 2024 play area (slide tower, swings, spring riders, shade sail, rubber surfacing)',
          'collision':'placed in world_builder._nb_playground (same dimensions); no collision meshes in the glb'}
    finish('props',name,meta,'playground_atlas')

if __name__=='__main__':
    for name in sys.argv[sys.argv.index('--')+1:]:main(name)
