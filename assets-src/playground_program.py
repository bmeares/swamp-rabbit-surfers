"""Complete Unity playscape program: authored structures and play equipment."""
import math,random
from mathutils import Vector
from build_unity import beam

def add_program(g,height,marker):
    def post(x,y,h=2.8,r=.07,region='wood'):
        z=height(x,y);g.rod((x,y,z),(x,y,z+h),r,region,None,12);return z+h
    # A third timber lookout joins the tall paired-slide tower to the low mound.
    cx,cy=-1,0;base=height(cx,cy);floor=height(-5,0)+1.05
    for x in [cx-1.1,cx+1.1]:
        for y in [-1.1,1.1]:g.rod((x,y,height(x,y)),(x,y,floor+2.2),.10,'wood',None,12)
    for j in range(15):beam(g,(cx-1.15+j*.16,-1.2,floor),(cx-1.15+j*.16,1.2,floor),.15,.10,'wood')
    for x in [cx-1.15,cx+1.15]:
        for j in range(11):beam(g,(x,-1+j*.2,floor+.06),(x,-1+j*.2,floor+1.15),.055,.055,'wood')
        beam(g,(x,-1.2,floor+1.2),(x,1.2,floor+1.2),.10,.10,'wood')
    for a,b in [((-2.45,-1.45,floor+2.0),(-1,0,floor+2.85)),((.45,-1.45,floor+2.0),(-1,0,floor+2.85)),((.45,1.45,floor+2),(-1,0,floor+2.85)),((-2.45,1.45,floor+2),(-1,0,floor+2.85))]:beam(g,a,b,.16,.16,'wood')
    roof=[(-2.5,-1.5,floor+2),(.5,-1.5,floor+2),(.5,1.5,floor+2),(-2.5,1.5,floor+2),(-1,0,floor+2.85)]
    ri=[g.vert(p) for p in roof]
    for i in range(4):g.face([ri[i],ri[(i+1)%4],ri[4]],[g.uv_at('wood',0,0),g.uv_at('wood',1,0),g.uv_at('wood',.5,1)])
    # Suspended plank bridge connects the two tall towers.
    for j in range(12):
        x=-3.8+j*.15;beam(g,(x,-.85,floor),(x,.85,floor),.145,.09,'wood')
    for y in [-.82,.82]:
        g.rod((-3.8,y,floor+1.15),(-2.2,y,floor+1.15),.032,'rubber',None,8)
        for j in range(9):g.rod((-3.8+j*.20,y,floor+.03),(-3.8+j*.20,y,floor+1.15),.018,'rubber',None,6)
    # Full tube over the original tall chute, with open mouths and segmented ribs.
    rows=[]
    for j in range(65):
        t=j/64;y=1.3+t*8;z1=height(-5,9.3)+.07;z=z1+(floor+.04-z1)*(1-t)**2+.60
        row=[g.vert((-5+.61*math.cos(k*math.tau/32),y,z+.61*math.sin(k*math.tau/32))) for k in range(32)];rows.append(row)
        if j:
            for k in range(32):g.face((rows[j-1][k],rows[j-1][(k+1)%32],row[(k+1)%32],row[k]),[g.uv_at('pants',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
        if j%8==0:
            pts=[(-5+.63*math.cos(k*math.tau/24),y,z+.63*math.sin(k*math.tau/24)) for k in range(25)];g.tube(pts,[.028]*25,'paint',None,6)
    # Parallel open slide from the new lookout; broad molded chute and edge rails.
    rows=[];sv=[];sf=[];su=[]
    for j in range(49):
        t=j/48;x=-1+.7*math.sin(t*math.pi);y=1.3+t*9;z1=height(-1,10.3)+.08;z=z1+(floor+.04-z1)*(1-t)**2
        row=[]
        for k in range(13):
            u=-1+k/6;p=(x+u*.68,y,z+.30*abs(u)**6);row.append(g.vert(p));sv.append(p)
        rows.append(row)
        if j:
            for k in range(12):
                f=(rows[j-1][k],rows[j-1][k+1],row[k+1],row[k]);g.face(f,[g.uv_at('pants',u,v) for u,v in [(0,0),(1,0),(1,1),(0,1)]])
                a=(j-1)*13+k;sf.append((a,a+1,a+14,a+13));su.append([(0,0),(1,0),(1,1),(0,1)])
    import pipeline as P
    P.mesh('slide_2-colonly',sv,sf,su)
    for edge in [0,12]:g.tube([g.v[r[edge]] for r in rows],[.035]*len(rows),'pants',None,8)
    marker('slide_2_top',(-1,1.3,floor+.2));marker('slide_2_bottom',(-1,10.3,z1+.1))
    # Ground stair access to tall tower, with handrails on both sides.
    for j in range(19):
        y=-7.3+j*.32;z=floor*(j+1)/19
        beam(g,(-5.65,y,z),(-4.35,y,z),.31,.10,'wood')
    for x in [-5.7,-4.3]:g.rod((x,-7.5,1.0),(x,-1.2,floor+1.0),.035,'wood',None,10)
    # Freestanding pyramid net climber fills the west-front activity zone.
    cx,cy=-12,0;z=height(cx,cy);post(cx,cy,3.4,.09,'steel')
    for a in [i*math.tau/4+math.pi/4 for i in range(4)]:
        end=Vector((cx+2.1*math.cos(a),cy+2.1*math.sin(a),height(cx+2.1*math.cos(a),cy+2.1*math.sin(a))+.08));top=Vector((cx,cy,z+3.4))
        g.rod(end,top,.025,'rubber',None,8)
    for level in range(1,8):
        t=level/8;rad=2.1*(1-t);zz=z+.1+3.3*t;pts=[(cx+rad*math.cos(a),cy+rad*math.sin(a),zz) for a in [i*math.tau/4+math.pi/4 for i in range(5)]];g.tube(pts,[.020]*5,'rubber',None,6)
    # Elevated rope tunnel between the two mound neighborhoods, hoop-and-net cage.
    def tunnel(t,a):
        x=-2+t*8;y=-4.8;z=height(x,y)+1.3
        return (x,y+.75*math.cos(a),z+.75*math.sin(a))
    for j in range(13):
        pts=[tunnel(j/12,k*math.tau/24) for k in range(25)];g.tube(pts,[.022]*25,'rubber',None,6)
    for k in range(12):g.tube([tunnel(j/24,k*math.tau/12) for j in range(25)],[.016]*25,'rubber',None,6)
    for x in [-2,6]:
        for y in [-5.7,-3.9]:post(x,y,2.8,.085)
    # Three-seat swing bay: belt, bucket, and accessible high-backed seat.
    cx,cy=-12,7;z=height(cx,cy);top=z+3.4
    for x in [-16,-8]:
        for y in [5.6,8.4]:g.rod((x,y,height(x,y)),(x,cy,top),.095,'wood',None,12)
    g.rod((-16.2,cy,top),(-7.8,cy,top),.11,'wood',None,16)
    for idx,x in enumerate([-14.5,-12,-9.5]):
        seat=z+.58;w=.48 if idx<2 else .68
        for sign in [-1,1]:
            g.rod((x+sign*w/2,cy,seat),(x+sign*w/2,cy,top-.08),.012,'steel',None,8)
        g.box((x,cy,seat),(w,.42,.085),'rubber' if idx==0 else 'paint',None,.035)
        if idx==1:
            g.box((x,cy-.19,seat+.19),(w,.045,.32),'paint',None,.025)
            for sign in [-1,1]:g.box((x+sign*w/2,cy,seat+.18),(.045,.40,.30),'paint',None,.02)
            g.rod((x-w/2,cy+.17,seat+.22),(x+w/2,cy+.17,seat+.22),.028,'paint',None,8)
        if idx==2:
            g.box((x,cy-.18,seat+.39),(w,.09,.78),'red',None,.06)
            for sign in [-1,1]:g.rod((x+sign*.26,cy-.08,seat+.67),(x+sign*.26,cy+.2,seat+.17),.025,'rubber',None,8)
    # Two social spinners, with molded seats and curved grab rails.
    for x,y,r in [(12,3,1.2),(13,7,.7)]:
        z=height(x,y);g.rod((x,y,z),(x,y,z+.12),r,'paint',None,40)
        g.rod((x,y,z+.1),(x,y,z+.95),.07,'steel',None,12)
        for k in range(3):
            a=k*math.tau/3;p=(x+.60*r*math.cos(a),y+.60*r*math.sin(a),z+.45)
            g.ellipsoid(p,(.30,.30,.06),'red',None,16,6);g.rod((p[0],p[1],z+.10),p,.045,'steel',None,10)
            g.rod((x,y,z+.8),(p[0],p[1],z+.8),.027,'steel',None,10)
    # Sensory panels, turning colored cylinders, chimes and hand drums.
    for x in [10,12,14,16]:post(x,-8,1.7,.07)
    for x in [11,13,15]:g.box((x,-8,1.1+height(x,-8)),(1.8,.12,.9),'wood',None,.025)
    for i in range(7):
        x=10.35+i*.21;z=height(x,-8)+.68;g.rod((x,-7.87,z),(x,-7.87,z+.38+.24*math.sin(i)),.045,'steel',None,12)
    for i in range(6):
        x=12.3+i*.28;z=height(x,-8)+1.15;g.rod((x,-7.75,z-.28),(x,-7.75,z+.28),.09,['paint','red','gold'][i%3],None,12)
    for i in range(3):
        x=14.5+i*.46;z=height(x,-7.5)+.9;g.rod((x,-7.5,z-.3),(x,-7.5,z),.17,'paint',None,20);g.rod((x,-7.5,z),(x,-7.5,z+.02),.17,'white',None,20)
    # Perimeter seating and triangular fabric shade sails leave clear entrances.
    for cx,cy in [(-11,-11),(9,11),(13,-11)]:
        z=height(cx,cy)
        for j in range(4):beam(g,(cx-1.4,cy-.24+j*.16,z+.47),(cx+1.4,cy-.24+j*.16,z+.47),.14,.07,'wood')
        for x in [cx-1,cx+1]:
            g.rod((x,cy,z),(x,cy,z+.45),.045,'steel',None,8)
            g.rod((x,cy-.3,z),(x,cy-.3,z+1.0),.04,'steel',None,8)
        for j in range(3):beam(g,(cx-1.4,cy-.3,z+.70+j*.14),(cx+1.4,cy-.3,z+.70+j*.14),.10,.055,'wood')
    for corners in [[(-16,-12,3.8),(-7,-12,4.2),(-14,-7,3.5)],[(8,10,4),(16,11,4.4),(15,4,3.8)]]:
        ps=[]
        for x,y,h in corners:ps.append((x,y,post(x,y,h,.07,'steel')))
        center=sum((Vector(p) for p in ps),Vector())/3;center.z-=.45;ci=g.vert(center);ids=[g.vert(p) for p in ps]
        for j in range(3):g.face((ids[j],ids[(j+1)%3],ci),[g.uv_at('white',0,0),g.uv_at('white',1,0),g.uv_at('white',.5,1)])
    # Low perimeter pickets with broad access gaps; safety zones remain visible.
    for side in [-1,1]:
        y=side*13.5
        for start,end in [(-17,-3),(3,17)]:
            for j in range(int((end-start)/.5)+1):post(start+j*.5,y,.85,.035)
            for h in [.28,.70]:g.rod((start,y,h),(end,y,h),.025,'wood',None,8)
    for x in [-17.5,17.5]:
        for j in range(51):post(x,-12.5+j*.5,.85,.035)
        for h in [.28,.7]:g.rod((x,-12.5,h),(x,12.5,h),.025,'wood',None,8)
    rng=random.Random(772)
    for i in range(12):
        x=3+i*.68;y=8.7+math.sin(i*.6);z=height(x,y);r=rng.uniform(.25,.48)
        g.ellipsoid((x,y,z+r*.32),(r,r*.8,r*.5),'white',None,12,6)
    # Scattered bark chips give the swing safety bed a mulch surface at close range.
    for i in range(520):
        x=rng.uniform(-16.5,-7.5);y=rng.uniform(3.3,12.8);z=height(x,y)+.025;a=rng.uniform(0,math.tau);length=rng.uniform(.07,.20)
        beam(g,(x,y,z),(x+length*math.cos(a),y+length*math.sin(a),z+.01),rng.uniform(.025,.055),.018,'wood' if i%3 else 'hair')
