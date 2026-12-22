"""Court Plaza's four-faced street clock and two surveyed fountain basins.

Authored in the same metric coordinates as the city's pedestrian mesh. The
centre of each pool is the centroid of its OSM water polygon (ways 45268921
and 45268868). Faces are oriented to the Main Street curb, refs-downtown/B01.
"""
import math
from historic import Face, PAINT, METAL, BRONZE, BISQUE, CREAM, GILT

CLOCK, WATER, SPRAY = 14, 15, 16
IRON = "29312d"
BRASS = "c38c49"
RIM = "dac8ac"


def turned(f, base, profile, count=16):
    """Lathe a stepped pedestal with closed ledges."""
    x,y,z=base
    def at(r,h,i):
        a=math.tau*i/count
        return (x+r*math.cos(a),y+h,z-r*math.sin(a))
    for (h,r,_),(top,outer,col) in zip(profile,profile[1:]):
        for i in range(count):
            f.poly((at(r,h,i),at(r,h,i+1),at(outer,top,i+1),at(outer,top,i)),col,METAL)


def dial(f,h):
    # The glass and each gilt index are set in a deep cast bezel.
    f.billet((0,h,.28),(0,h,.56),(.551,.524),IRON,24,METAL)
    f.ring(0,h,.41,.523,.562,BRONZE,32)
    f.ring(0,h,.46,.493,.568,BRASS,32)
    f.ring(0,h,.419,.443,.572,GILT,32)
    for i in range(24):
        a,b=math.tau*i/24,math.tau*(i+1)/24
        pts=[(0,h,.566),(.432*math.cos(a),h+.432*math.sin(a),.566),
             (.432*math.cos(b),h+.432*math.sin(b),.566)]
        f.poly(pts,"fbeaca",CLOCK,mapping=tuple((.5+x/.864,.5-(y-h)/.864) for x,y,_ in pts))
        a=(i+.5)*math.tau/24
        if i%2==0:
            x,y=.504*math.cos(a),h+.504*math.sin(a)
            f.ring(x,y,0,.014,.581,GILT,5)


def horizontal_face(mesh,origin,centre,angle=0.):
    x,z=centre
    dx,dz=math.cos(angle),math.sin(angle)
    return Face(mesh,(x+dx,z+dz),(x,z),origin)


def clock(mesh,origin):
    # Clear both the road and the two surveyed tree wells.
    centre=(118.36,-350.34)
    y=17.279-origin[1]
    f=horizontal_face(mesh,origin,centre)
    turned(f,(0,y,0),[
        (-.26,.449,IRON),(.08,.45,IRON),(.13,.4,IRON),(.19,.4,BRASS),
        (.26,.315,IRON),(.84,.272,IRON),(.91,.325,IRON),(.97,.32,BRASS),
        (1.04,.234,IRON),(1.2,.17,IRON),(2.43,.137,IRON),(2.47,.18,BRASS),
        (2.53,.182,IRON),(2.76,.375,IRON),(2.87,.43,BRASS),(3.02,.442,IRON),
        (3.81,.442,IRON),(3.93,.49,BRASS),(4.03,.51,IRON),(4.21,.17,IRON),
        (4.27,.16,BRASS),(4.36,.09,IRON),(4.47,.135,BRASS),(4.56,.075,GILT),
        (4.64,.004,BRASS)],12)
    for i in range(4):
        f=horizontal_face(mesh,origin,centre,.358+math.pi*.5*i)
        dial(f,y+3.451)
        f.box(-.12,.12,y+.373,y+.728,.272,.31,BRASS,METAL)
        f.pane(-.097,.097,y+.397,y+.706,.318,IRON)
        f.ring(0,y+.566,.044,.064,.325,GILT,10)


def basin(mesh,origin,centre,ground):
    f=horizontal_face(mesh,origin,centre)
    y=ground-origin[1]
    # Broad concentric coping above the shallow water. The jets share the
    # basin material and follow short parabolic arcs from a bronze nozzle.
    turned(f,(0,y,0),[
        (-.86,3.085,"92806e"),(.19,3.085,"b19983"),(.224,3.163,"917b62"),
        (.26,3.16,RIM),(.29,3.11,CREAM),(.291,2.786,RIM),
        (.252,2.74,BISQUE),(.10,2.74,"987255")],36)
    for i in range(36):
        def point(a,r=2.78):
            return (r*math.cos(a),y+.172,-r*math.sin(a))
        a,b=math.tau*i/36,math.tau*(i+1)/36
        p=((0,y+.172,0),point(a),point(b))
        f.poly(p,"437c79",WATER,mapping=tuple((.5+x/5.56,.5+z/5.56)for x,_,z in p))
        f.poly(((2.782*math.cos(a),y+.296,-2.782*math.sin(a)),
                (3.107*math.cos(a),y+.296,-3.107*math.sin(a)),
                (3.107*math.cos(a+.007),y+.296,-3.107*math.sin(a+.007)),
                (2.782*math.cos(a+.007),y+.296,-2.782*math.sin(a+.007))),"ab9173",PAINT)
    turned(f,(0,y,0),[
        (.14,.69,BRONZE),(.25,.68,"9a8060"),(.32,.62,BRASS),(.38,.31,IRON),
        (.58,.244,IRON),(.632,.295,BRASS),(.70,.185,"366861"),(.72,.028,BRASS)],12)
    for i in range(8):
        a=math.tau*i/8.
        direction=(math.cos(a), math.sin(a))
        radius=1.34+.12*(i%2)
        def at(t,s):
            r=.17+radius*t
            h=.7-.533*t+2.05*t*(1.-t)
            return (r*direction[0]+s*direction[1],y+h,r*direction[1]-s*direction[0])
        for j in range(7):
            t,u=j/7,(j+1)/7
            f.poly((at(t,-.027),at(u,-.028),at(u,.028),at(t,.027)),
                   "9ee3e6",SPRAY,i/8.,mapping=((t,0),(u,0),(u,1),(t,1)))
    f.billet((0,y+.571,0),(0,y+1.54,0),(.078,.032),"b9eeea",6,SPRAY)


def garden(factory,origin):
    mesh=factory()
    clock(mesh,origin)
    basin(mesh,origin,(96.00,-370.67),17.109)
    basin(mesh,origin,(82.34,-333.99),17.044)
    return mesh.glb_mesh("Court_Square_clock_and_pools")
