"""Unity's turf-mound playscape and ground-jet splash pad, original game interpretations."""
from pathlib import Path
import sys,math,bpy,random
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_unity import beam

def marker(name,p):
    o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.location=p

def playground():
    P.reset();g=Geometry();nx=80;ny=64
    def height(x,y):
        edge=max(0,min(1,(18-abs(x))/3,(14-abs(y))/3));return edge*(3.7*math.exp(-((x+5)/5.8)**2-(y/6.5)**2)+2.25*math.exp(-((x-7)/4.5)**2-((y+4)/5.0)**2))
    def ground(step,name=None):
        xx=nx//step;yy=ny//step;vs=[(-18+36*i/xx,-14+28*j/yy,height(-18+36*i/xx,-14+28*j/yy)) for j in range(yy+1) for i in range(xx+1)]
        fs=[];uv=[]
        for j in range(yy):
            for i in range(xx):
                a=j*(xx+1)+i;fs.append((a,a+1,a+xx+2,a+xx+1));region='wood' if vs[a][0]<-7 and vs[a][1]>3 else 'pants' if abs(vs[a][0]+4)<12 and abs(vs[a][1])<10 else 'cloth'
                uv.append([g.uv_at(region,(vs[k][0]/5)%1,(vs[k][1]/5)%1) for k in fs[-1]])
        if name:P.mesh(name,vs,fs,uv)
        else:
            offset=len(g.v)
            for p in vs:g.vert(p)
            for f,u in zip(fs,uv):g.face([i+offset for i in f],u)
    ground(1);ground(2,'playscape-colonly')
    # Timber clubhouses on two mound tops, with slatted walls and open entries.
    for index,(cx,cy) in enumerate([(-5,0),(7,-4)]):
        base=height(cx,cy);floor=base+1.05
        for sx in [-1,1]:
            for sy in [-1,1]:g.rod((cx+sx*1.2,cy+sy*1.2,base-.1),(cx+sx*1.2,cy+sy*1.2,floor+2.0),.085,'wood',None,16,segments=6)
        for j in range(16):g.box((cx-1.16+j*.155,cy,floor),(.149,2.5,.10),'wood',None,.006)
        for side in [-1,1]:
            for j in range(14):g.box((cx+side*1.22,cy-1.08+j*.165,floor+.75),(.07,.13,1.40),'wood',None,.009)
            beam(g,(cx+side*1.22,cy-1.2,floor+1.50),(cx+side*1.22,cy+1.2,floor+1.50),.09,.09,'wood')
        for j in range(14):g.box((cx-1.08+j*.165,cy-1.22,floor+.75),(.13,.07,1.40),'wood',None,.009)
        verts=[(cx-1.6,cy-1.6,floor+1.8),(cx+1.6,cy-1.6,floor+1.8),(cx+1.6,cy+1.6,floor+1.8),(cx-1.6,cy+1.6,floor+1.8),(cx,cy,floor+2.65)]
        ids=[g.vert(p) for p in verts]
        for f in [(0,1,4),(1,2,4),(2,3,4),(3,0,4)]:g.face([ids[i] for i in f],[g.uv_at('wood',.1,.1),g.uv_at('wood',.9,.1),g.uv_at('wood',.5,.9)])
        # Wide open chute hugs the front slope with raised edges.
        rows=[];sv=[];sf=[];su=[]
        for j in range(81):
            t=j/80;y=cy+1.3+t*8;x=cx+(.8*math.sin(t*math.pi) if index else 0);z0=floor+.04;z1=height(cx,cy+9.3)+.07;z=z1+(z0-z1)*(1-t)**2
            row=[]
            for k in range(13):
                u=-1+2*k/12;point=(x+u*.62,y,z+.22*abs(u)**6);row.append(g.vert(point));sv.append(point)
            rows.append(row)
            if j:
                for k in range(12):
                    f=(rows[j-1][k],rows[j-1][k+1],row[k+1],row[k]);g.face(f,[g.uv_at('pants',0,0),g.uv_at('pants',1,0),g.uv_at('pants',1,1),g.uv_at('pants',0,1)])
                    a=(j-1)*13+k;sf.append((a,a+1,a+14,a+13));su.append([(0,0),(1,0),(1,1),(0,1)])
        P.mesh('slide_'+str(index)+'-colonly',sv,sf,su)
        for edge in [0,12]:g.tube([g.v[row[edge]] for row in rows],[.035]*len(rows),'pants',None,12)
        marker('slide_'+str(index)+'_top',(cx,cy+1.3,floor+.2));marker('slide_'+str(index)+'_bottom',(cx,cy+9.3,z1+.1))
    # Rope climbing net and timber stepping posts on the broad mound slope.
    def net(x,t):
        y=-9+t*7.6;return (x,y,height(x,y)+.18)
    for i in range(9):
        x=-7+i*.5;g.tube([net(x,j/24) for j in range(25)],[.014]*25,'rubber',None,8)
    for j in range(17):
        t=j/16;g.tube([net(-7+i*.5,t) for i in range(9)],[.014]*9,'rubber',None,8)
    for i in range(15):
        x=-13+i*.45;y=-2+math.sin(i*.55)*1.5;z=height(x,y);g.rod((x,y,z),(x,y,z+.4+.25*math.sin(i*.4)),.13,'wood',None,24,segments=6)
    # Low balance logs and a small rope arch, as neighborhood play details.
    for i in range(6):
        a=(-1+i*1.6,-11+math.sin(i),.35);b=(.6+i*1.6,-11+math.sin(i+1),.4);g.rod(a,b,.13,'wood',None,24,segments=4)
    from playground_program import add_program
    add_program(g,height,marker)
    g.v=[(x,y,max(0,z)) for x,y,z in g.v]  # Ground-level angled post ends cannot protrude below origin.
    mat=P.material('unity_atlas',P.OUT/'landmarks');g.object('unity_park_playground',mat)
    P.export('landmarks','unity_park_playground',{'footprint_m':[36,28],'revision':'2b','style':'Complete tower cluster with twin tube/open slides, third mound slide, net pyramid and rope tunnel, three swing seat types, spinners, sensory music wall, benches, shade sails, mulch and blue safety zones, fencing, stepping logs and boulders',
        'references':['https://www.greenvillesc.gov/1876/Playgrounds-Splash-Pad','https://www.asla.org/news-insights/the-field/unity-park-playscape-site-visit'],
        'collision':'Reduced continuous mound grid plus three continuous slide chutes; clubhouse and equipment details decorative. Slide top/bottom empties supplied.',
        'limit':'Authored playscape interpretation, not a surveyed site or a playground construction design.'},texture_stem='unity_atlas')

def splash():
    P.reset();g=Geometry();rng=random.Random(916);radius=11
    g.rod((0,0,0),(0,0,.10),radius,'skin',None,192,segments=2)
    for r in [3.5,6.8,10.6]:g.torus((0,0,.106),r,.025,'white',None,192,10,axis='Z')
    water=Geometry();jets=[]
    for ring,count in [(2.8,8),(5.5,14),(8.2,20)]:
        for i in range(count):
            a=i*math.tau/count;x,y=ring*math.cos(a),ring*math.sin(a);g.rod((x,y,.10),(x,y,.125),.14,'steel',None,32)
            for j in range(7):
                dx=(j-3)*.033;chord=math.sqrt(max(0,.125**2-dx**2));beam(g,(x+dx,y-chord,.132),(x+dx,y+chord,.132),.012,.008,'dark_paint')
            index=len(jets);jets.append((x,y,.135));marker('jet_'+str(index).zfill(2),(x,y,.135));h=rng.uniform(.65,2.1)
            points=[(x+.035*math.sin(j*.4),y+.025*math.cos(j*.5),.135+h*j/32) for j in range(33)];water.tube(points,[.018*(1-.50*j/32) for j in range(33)],'glass',None,10)
            for j in range(4):
                z=.135+h*(.6+j*.13);water.ellipsoid((x+rng.uniform(-.09,.09),y+rng.uniform(-.09,.09),z),(.012,.012,.022),'glass',None,8,6)
    # Low irregular perimeter sitting stones leave entry gaps on four sides.
    for i in range(32):
        if i%8 in [0,1]:continue
        a=i*math.tau/32;x,y=12.0*math.cos(a),12.0*math.sin(a);g.ellipsoid((x,y,.35),(.75,.6,.35),'white',None,16,8)
    mat=P.material('unity_atlas',P.OUT/'landmarks');g.object('unity_park_splash_pad',mat);w=water.object('water_jets',mat);w['replace_with_particles']=True
    verts=[(radius*math.cos(i*math.tau/96),radius*math.sin(i*math.tau/96),.10) for i in range(96)];P.mesh('splash_surface-colonly',verts,[tuple(range(96))],[[((p[0]/radius+1)/2,(p[1]/radius+1)/2) for p in verts]])
    P.export('landmarks','unity_park_splash_pad',{'diameter_m':22,'area_m2':math.pi*radius*radius,'jet_count':len(jets),'style':'Ground jets, inset grates, pale paved pad, concentric inlays and sitting stones',
        'reference':'https://www.greenvillesc.gov/1876/Playgrounds-Splash-Pad','water':'Hide or replace water_jets with runtime particles using jet_00..41 anchors. Static jets are fallback preview geometry, not an animation.',
        'collision':'Continuous flat splash_surface-colonly; water has none. Authored interpretation.'},texture_stem='unity_atlas')
if __name__=='__main__':
    for name in sys.argv[sys.argv.index('--')+1:]:
        if name=='playground':playground()
        elif name=='splash':splash()
