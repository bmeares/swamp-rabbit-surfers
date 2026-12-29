"""Poinsett Plaza, 104 S Main. See Commons Greenville - Poinsett Plaza 01,
02 (courtyard), 1 (garage side), and TDBankGreenville (mullions and fins).
Geometry is in metres relative to dt_p0072_m0447. Its two ridge endpoints
are (-17.65, 60.06, 2.90) and (11.39, 60.07, 13.78). The gable is over the
court, almost 9 m south of the centre of the long wall.
"""
import math

from historic import Face, STONE, OFFICE, METAL, SHOP, FRET, LAMP, room_id


LIME = "eee6d6"
LIGHT = "fff6df"
JOINT = "bda98f"
SILVER = "e2eef4"
PEWTER = "8393a0"
INK = "1e3049"
BASE = "343440"
EAVE = 45.16
RIDGE = 60.35
MAST = 67.25


def glazing(f, a, b, y, h, depth, columns, rows, seed):
    """Aluminium grid over blue office glass. One reflection per room."""
    f.pane(a-.08,b+.08,y-.08,h+.08,depth+.04,INK)
    f.pane(a,b,y,h,depth+.08,INK,OFFICE,seed)
    for i in range(1,columns):
        x = a + (b-a)*i/columns
        f.pane(x-.051,x+.051,y,h,depth+.13,SILVER,METAL)
    for i in range(1,rows):
        v = y + (h-y)*i/rows
        f.pane(a,b,v-.049,v+.049,depth+.17,SILVER,METAL)
    f.box(a-.09,b+.09,y-.115,y-.02,depth,depth+.23,LIGHT,ends=False)


def fin(f, x, y, depth, height):
    """Three polished blades over each parapet joint."""
    f.box(x-.17,x+.17,y-height,y+.23,depth-.04,depth+.27,PEWTER,METAL)
    f.box(x-.075,x+.075,y-height-.17,y+.37,depth+.26,depth+.39,SILVER,METAL)


def wing(f, side, a, b, bays, ground):
    """Two-storey lights, then narrower paired openings at the attic."""
    pitch = (b-a)/bays
    for i in range(bays):
        x = a + pitch*(i+.5)
        left, right = x-pitch/2+.54, x+pitch/2-.54
        if ground:
            if side == 0 and i in (2,3):
                f.pane(left,right,2.58,6.35,.15,INK,SHOP,room_id(side,i,0))
                for at in (left,x,right):
                    f.box(at-.065,at+.065,2.58,6.35,.07,.25,BASE)
                for at in (x-.18,x+.18):
                    f.billet((at,3.3,.29),(at,3.97,.29),.031,SILVER,6,METAL)
                f.pane(left,right,2.58,2.85,.22,BASE)
                f.pane(left,right,5.55,5.63,.22,SILVER,METAL)
            else:
                f.pane(left,right,1.5,6.65,.15,INK,SHOP,room_id(side,i,0))
            f.pane(left,right,7.35,9.87,.11,BASE,FRET,1.)
        for j in range(3):
            y = 10.7+8.12*j
            bottom = y if ground else max(y,13.85)
            glazing(f,left,right,bottom,y+6.91,0.,4,4 if y==bottom else 2,room_id(side,i,j+1))
        for k,(lo,hi) in enumerate(((left,x-.38),(x+.38,right))):
            glazing(f,lo,hi,35.06,43.03,0.,2,4,room_id(side,i*2+k,4))
        f.pane(left,right,43.26,44.79,.08,"d6c7b0",FRET,1.)
        if i:
            c = a+pitch*i
            f.box(c-.32,c+.32,10.22 if ground else 13.54,EAVE-.19,-.02,.31,LIME,STONE)
            f.box(c-.22,c+.22,33.58,35.41,.29,.51,SILVER,METAL)
            f.box(c-.31,c+.31,35.39,35.64,.28,.68,PEWTER,METAL)
            fin(f,c,EAVE,.31,1.76)
    f.box(a,b,44.82,EAVE,0,.38,LIGHT,ends=False)
    if ground:
        f.box(a,b,6.88,7.17,0,.39,LIGHT,ends=False)
        f.box(a,b,10.14,10.42,0,.45,LIME,ends=False)


def bow(f, ground):
    """Three groups of glazing on a shallow arc, flanked by stone ribs."""
    start = 10.24 if ground else 13.67
    # Each facet has its own normal, so sky reflections track a moving camera.
    def arc(x):
        return .94 + 1.38*(1.-(x/4.56)**2)

    for i in range(-4,4):
        a, b = i*1.14, (i+1)*1.14
        def strip(y, h, d, tint, kind, seed=0.):
            u, v = arc(a)+d, arc(b)+d
            f.poly(((a,y,u),(b,y,v),(b,h,v),(a,h,u)),tint,kind,seed)

        f.poly(((a,start,.82),(b,start,.82),(b,start,arc(b)),(a,start,arc(a))),JOINT)
        for j in range(5):
            bottom = max(start,10.24+8.12*j)
            top = 10.24+8.12*(j+1)
            strip(bottom,top,0.,INK,OFFICE,room_id(1,i//2,j))
            for row in range(4):
                y = 10.24+8.12*j+row*2.03
                if y>=bottom:
                    strip(y,y+.105,.055,SILVER,METAL)
        strip(50.84,51.49,.02,LIGHT,STONE)
        f.poly(((a,51.49,arc(a)+.02),(b,51.49,arc(b)+.02),
                (b,51.49,.82),(a,51.49,.82)),LIME)
        if i not in (-4,-2,2):
            f.pane(a-.055,a+.055,start,50.84,arc(a)+.11,SILVER,METAL)
    for x in (-4.56,-2.28,2.28,4.56):
        z = arc(x)+.26
        f.box(x-.34,x+.34,start-.1,51.6,.77,z,LIME,STONE)
        f.box(x-.21,x+.21,start,51.68,z-.02,z+.13,LIGHT)
        fin(f,x,51.74,z+.13,2.04)


def gable(f, side):
    """The Main and garage elevations share the same asymmetric roof."""
    front = side == 1
    bottom = 13.54 if front else 10.16
    # A projecting central slab, with the vertical reveals on its returns.
    f.pane(-12.94,12.94,bottom,49.40,.82,LIME,STONE)
    f.poly(((-12.94,bottom,0),(12.94,bottom,0),(12.94,bottom,.82),(-12.94,bottom,.82)),JOINT)
    for x in (-12.94,12.94):
        z0,z1 = (0,.82) if x<0 else (.82,0)
        f.poly(((x,bottom,z0),(x,bottom,z1),(x,EAVE,z1),(x,EAVE,z0)),LIME)
    f.pane(-9.42,9.42,49.40,53.46,.82,LIME,STONE)
    f.pane(-6.28,6.28,53.46,54.61,.82,LIME,STONE)
    f.poly(((-6.28,54.61,.82),(6.28,54.61,.82),(0,RIDGE,.82)),LIME,STONE)
    for sign in (-1,1):
        for i in range(2):
            x = sign*(6.85+3.81*i)
            for j in range(3):
                y = 10.7+8.12*j
                lo = max(y,bottom+.31)
                glazing(f,x-1.31,x+1.31,lo,y+6.91,.82,2,4 if y==lo else 2,
                        room_id(side,sign*(i+1),j))
            glazing(f,x-1.31,x+1.31,35.06,47.28,.82,2,6,room_id(side,sign*(i+1),4))
        x = sign*12.72
        f.box(x-.27,x+.27,bottom+.04,49.55,.78,1.13,LIGHT,STONE)
        for x,y in ((12.72,49.55),(9.18,53.46),(5.98,54.85),(2.98,57.65)):
            fin(f,sign*x,y,1.13 if x==12.72 else .82,1.22)
        # Sloped coping and its return to the ridge.
        a = sign*6.28
        f.poly(((a,54.32,.89),(0,RIDGE-.29,.89),(0,RIDGE,.89),(a,54.61,.89)),LIGHT)
    bow(f,not front)
    fin(f,0,RIDGE,.82,2.64)
    f.billet((0,RIDGE-.35,1.02),(0,MAST,1.02),(.125,.066),SILVER,8,METAL)


def tower(mesh, pos, ring):
    # OSM 45091921 clipped to the City wall. +x along Main towards McBee,
    # +z out to the courtyard. The garage looks west. The only street canopy
    # on this mesh is at McBee. The 104 S Main podium has its own frontage.
    corners = [(66.96,-478.54),(96.46,-467.07),(76.76,-415.91),(47.,-427.48)]
    if len(ring)!=4 or any(math.dist(a,b)>.35 for a,b in zip(ring,corners)):
        raise ValueError("Recheck Poinsett Plaza roof against City and OSM")
    scale = math.hypot(.9323,.3617)
    east, south = .9323/scale, .3617/scale

    def point(x,z):
        return pos[0]+east*z+south*(x-8.9), pos[2]+south*z-east*(x-8.9)

    # The backing closes at shared corners. The courtyard-side glass begins
    # above the low roof of main_st_block, clear of the adjacent lobby.
    depth = 16.38
    low, high = -19.,37.
    for side in range(4):
        if side in (0,2):
            sign = 1 if side==0 else -1
            x = high if side==0 else low
            wall = Face(mesh,point(x,-sign*depth),point(x,sign*depth),pos)
            wall.pane(0,wall.width,-.5,EAVE,0,LIME,STONE)
            wing(wall,side,0,wall.width,6,True)
            if side==0:
                x = wall.width/2
                wall.box(x-5.51,x+5.51,6.42,6.81,0.,2.60,BASE)
                wall.box(x-5.59,x+5.59,6.77,6.87,0.,2.70,PEWTER,METAL)
                wall.text("POINSETT PLAZA",x,6.49,2.64,3.25,.217,LIGHT,LAMP)
                for at in (x-5.16,x+5.16):
                    wall.billet((at,6.84,2.43),(at,8.30,0.),.043,PEWTER,6,METAL)
            continue
        sign = 1 if side==1 else -1
        wall = Face(mesh,point(sign,sign*depth),point(0,sign*depth),pos)
        a,b = (low,high) if side==1 else (-high,-low)
        wall.pane(a,b,-.5,EAVE,0,LIME,STONE)
        wing(wall,side,a,-12.94,1 if side==1 else 4,side==3)
        wing(wall,side,12.94,b,4 if side==1 else 1,side==3)
        gable(wall,side)
        if side==1:
            # The last bay north of the podium turns onto McBee.
            wall.pane(31.6,36.46,1.5,6.65,.15,INK,SHOP,room_id(side,4,0))
            wall.pane(31.6,36.46,7.35,9.87,.11,BASE,FRET,1.)
            wall.box(31.16,37.,6.88,7.17,0,.39,LIGHT)
            glazing(wall,31.6,36.46,10.7,13.42,0,4,2,room_id(side,4,1))
        else:
            for i in range(4):
                x = (i-1.5)*6.24
                wall.pane(x-2.5,x+2.5,1.5,9.78,.12,INK,SHOP,room_id(side,i,0))

    # Join the stepped end walls over the City core. The ends and roof share
    # the same vertices so the seams stay shut in an oblique skyline view.
    f = Face(mesh,point(1,0),point(0,0),pos)
    d = depth+.82
    for sign in (-1,1):
        x = sign*12.94
        edge = low if sign<0 else high
        f.poly(((min(edge,x),EAVE,depth),(max(edge,x),EAVE,depth),
                (max(edge,x),EAVE,-depth),(min(edge,x),EAVE,-depth)),"939197",METAL)
        profile = [(12.94,EAVE,d),(12.94,49.4,d),(9.42,49.4,d),(9.42,53.46,d),
                   (6.28,53.46,d),(6.28,54.61,d),(0,RIDGE,d)]
        for (x,y,u),(a,h,v) in zip(profile,profile[1:]):
            pts = ((sign*x,y,u),(sign*a,h,v),(sign*a,h,-v),(sign*x,y,-u))
            if sign>0:
                pts = pts[::-1]
            f.poly(pts,LIME if x==a else "939197",STONE if x==a else METAL)
        # Narrow standing seams pick up light along the sloping metal roof.
        for i in range(-8,9):
            z = i*2.
            f.billet((sign*6.28,54.61,z),(0,RIDGE,z),.053,"babac1",4,METAL)
