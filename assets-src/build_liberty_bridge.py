"""Curved one-sided suspension bridge based on the structural engineer's reference."""
from pathlib import Path
import sys,math,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry

def main():
    P.reset();g=Geometry();radius=90;length=106;half=length/(2*radius);n=160
    def point(t,s=0,z=0):return Vector(((radius+s)*math.sin(t),(radius+s)*math.cos(t)-radius,z))
    # Continuous concrete ribbon with properly open under-deck space.
    verts=[];faces=[];uv=[]
    for i in range(n+1):
        t=-half+2*half*i/n
        for s in [-1.85,1.85]:verts.append(tuple(point(t,s,0)))
    for i in range(n):
        faces.append((2*i,2*i+2,2*i+3,2*i+1));uv.append([(i/n,0),((i+1)/n,0),((i+1)/n,1),(i/n,1)])
        t0=-half+2*half*i/n;t1=-half+2*half*(i+1)/n
        vs=[point(t,s,z) for z in [-.18,0] for t in [t0,t1] for s in [-1.85,1.85]];ids=[g.vert(v) for v in vs]
        for face in [(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)]:g.face([ids[j] for j in face],[g.uv_at('white',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
        for s in [-1.85,1.85]:
            g.rod(point(t0,s,1.13),point(t1,s,1.13),.041,'steel',None,12)
            g.rod(point(t0,s,.10),point(t1,s,.10),.018,'steel',None,8)
            # Horizontal woven railing wires, together with vertical wire rods below.
            for j in range(1,11):g.rod(point(t0,s,.10+j*.090),point(t1,s,.10+j*.090),.0035,'steel',None,4)
        if i%3==0:
            for s in [-1.85,1.85]:g.rod(point(t0,s,0),point(t0,s,1.13),.024,'paint',None,12)
        if i%4==0:
            # Arcuate triangular outriggers and under-deck ring-cable links.
            t=t0;outer=point(t,1.82,-.20);low=point(t,1.4,-1.15);inner=point(t,-1.82,-.20)
            g.rod(outer,low,.065,'paint',None,12);g.rod(low,inner,.05,'paint',None,12)
            g.rod(point(t,-1.82,-.17),point(t,1.82,-.17),.045,'paint',None,12)
        for s,z in [(1.6,-1.16),(1.42,-1.11),(1.24,-1.06)]:g.rod(point(t0,s,z),point(t1,s,z),.04,'steel',None,8)
    for i in range(1061):
        t=-half+2*half*i/1060
        for s in [-1.85,1.85]:g.rod(point(t,s,.10),point(t,s,1.00),.0035,'steel',None,4)
    tower_t=math.asin(30.5/94.5);tops=[]
    for sign in [-1,1]:
        base=point(sign*tower_t,4.5,-8);top=base+Vector((0,7.1,27.4));tops.append(top)
        g.rod(base,top,.58,'paint',None,48,radius2=.16,segments=28)
        g.box(base+Vector((0,0,-.15)),(1.5,1.5,.3),'white',None,.05)
        anchor=point(sign*half,10,0);g.rod(top-Vector((0,0,.8)),anchor,.060,'steel',None,16,segments=24)
        g.box(anchor,(1.4,2.0,.6),'white',None,.07)
        g.ellipsoid(top-Vector((0,0,.8)),(.28,.24,.23),'steel',None,24,12)
    def cable(t):
        q=t/tower_t;return Vector((30.5*q,tops[0].y+2.6*(1-q*q),3.5+(tops[0].z-.8-3.5)*q*q))
    for i in range(120):
        t0=-tower_t+2*tower_t*i/120;t1=-tower_t+2*tower_t*(i+1)/120
        g.rod(cable(t0),cable(t1),.064,'steel',None,12)
        if i%6==0:
            g.rod(cable(t0),point(t0,1.85,.08),.023,'steel',None,12,segments=6)
            g.ellipsoid(cable(t0),(.10,.11,.10),'steel',None,12,8)
    for sign in [-1,1]:
        # Outer cable continues beyond the towers toward the bridge-end anchors.
        a=tops[0 if sign<0 else 1]-Vector((0,0,.8));b=point(sign*half,1.85,.2)
        ps=[a.lerp(b,i/30)+Vector((0,0,-1.8*math.sin(math.pi*i/30))) for i in range(31)]
        g.tube(ps,[.064]*31,'steel',None,12)
    g.object('liberty_bridge',P.material('liberty_bridge',P.OUT/'landmarks'))
    P.mesh('deck-colonly',verts,faces,uv)
    P.export('landmarks','liberty_bridge',{'deck_arc_length_m':length,'deck_width_m':3.7,'mast_spacing_m':61,'deck_thickness_m':.18,
        'origin':'Deck midpoint Y=0; span along X; ends bend toward Godot +Z. Masts/cables only on convex Godot -Z side.',
        'collision':'Continuous deck-colonly; under-bridge volume remains open. Add simple railing collision in world.',
        'reference':'https://www.sbp.de/en/project/liberty-bridge-greenville/',
        'reference_limit':'Authored 106 m deck per requested game footprint. Engineer lists 116 m total length; these measures are not asserted equivalent. Approximate game interpretation, not a survey.'})
if __name__=='__main__':main()
