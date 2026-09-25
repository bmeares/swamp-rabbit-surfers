"""Seeded species-specific tree architecture and wind-weighted curved cards."""
from pathlib import Path
import sys,math,random,json
import bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
CELLS=json.loads((P.SOURCE/'foliage/atlas-source/layout.json').read_text())['cells_top_left']

class Geometry:
    def __init__(self):self.v=[];self.f=[];self.uv=[];self.c=[]
    def vertex(self,p,w=0):self.v.append(tuple(p));self.c.append((w,0,0,1));return len(self.v)-1
    def face(self,inds,coords):self.f.append(tuple(inds));self.uv.append(coords)
    def atlas(self,cell,u,v):
        x,y=CELLS[cell];return ((x+.012+u*.976)/4,1-(y+.012+(1-v)*.976)/4)
    def tube(self,points,radii,sides=8,cell='bark',wind=0):
        points=[Vector(p) for p in points];rings=[];length=0
        for j,p in enumerate(points):
            d=(points[min(j+1,len(points)-1)]-points[max(0,j-1)]).normalized()
            a=d.cross(Vector((0,1,0)))
            if a.length<.01:a=d.cross(Vector((1,0,0)))
            a.normalize();b=d.cross(a).normalized()
            ring=[self.vertex(p+(a*math.cos(k*math.tau/sides)+b*math.sin(k*math.tau/sides))*radii[j],wind) for k in range(sides)];rings.append(ring)
            if j:
                length+=(p-points[j-1]).length
                v0=((length-(p-points[j-1]).length)/2.2)%1;v1=length/2.2%1
                if v1<v0:v1=1
                for k in range(sides):
                    self.face((rings[j-1][k],rings[j-1][(k+1)%sides],ring[(k+1)%sides],ring[k]),[self.atlas(cell,k/sides,v0),self.atlas(cell,(k+1)/sides,v0),self.atlas(cell,(k+1)/sides,v1),self.atlas(cell,k/sides,v1)])
        for ids in [list(reversed(rings[0])),rings[-1]]:
            self.face(ids,[self.atlas(cell,.5+.45*math.cos(k*math.tau/sides),.5+.45*math.sin(k*math.tau/sides)) for k in range(sides)])
    def card(self,center,width,height,cell,azimuth,tilt,weight=1,cols=2):
        center=Vector(center);right=Vector((math.cos(azimuth),math.sin(azimuth),0))
        up=Vector((-math.sin(azimuth)*math.sin(tilt),math.cos(azimuth)*math.sin(tilt),math.cos(tilt)))
        normal=right.cross(up);rows=[]
        for j in range(3):
            row=[]
            for i in range(cols+1):
                x=(i/cols-.5)*width;y=(j/2-.5)*height;bend=math.sin(j*math.pi/2)*.08*height+math.sin(i/cols*math.pi)*.06*width
                row.append(self.vertex(center+right*x+up*y+normal*bend,weight*(.45+.55*j/2)))
            rows.append(row)
        for j in range(2):
            for i in range(cols):self.face((rows[j][i],rows[j][i+1],rows[j+1][i+1],rows[j+1][i]),[self.atlas(cell,i/cols,j/2),self.atlas(cell,(i+1)/cols,j/2),self.atlas(cell,(i+1)/cols,(j+1)/2),self.atlas(cell,i/cols,(j+1)/2)])
    def object(self,name):
        o=P.mesh(name,self.v,self.f,self.uv,self.c)
        for f in o.data.polygons:f.use_smooth=True
        return o

SPECS={
 'willow_oak':{'height':20,'spread':7.5,'trunk':.42,'cell':'willow','crown':.42,'branch_count':20},
 'southern_magnolia':{'height':13,'spread':4.7,'trunk':.34,'cell':'magnolia','crown':.16,'branch_count':23},
 'loblolly_pine':{'height':28,'spread':5.3,'trunk':.38,'cell':'pine','crown':.70,'branch_count':15},
 'crepe_myrtle':{'height':6.2,'spread':3.8,'trunk':.13,'cell':'myrtle','crown':.32,'branch_count':18},
 'red_maple':{'height':16,'spread':6.2,'trunk':.36,'cell':'maple','crown':.36,'branch_count':21},
}

def tree(species,age):
    P.reset();s=SPECS[species];R=random.Random(list(SPECS).index(species)*307+age*73+209)
    scale=[.38,.68,1][age];h=s['height']*scale;spread=s['spread']*scale;radius=s['trunk']*scale
    g=Geometry();smooth=species=='crepe_myrtle';bark='smooth_bark' if smooth else 'bark'
    ntrunks=4 if smooth else 1;tips=[]
    for stem in range(ntrunks):
        angle=stem*math.tau/ntrunks
        path=[Vector((math.cos(angle)*.22*scale*(j/10)**1.2+math.sin(j*.8)*.055*scale,
                      math.sin(angle)*.22*scale*(j/10)**1.2+math.sin(j*.55)*.045*scale,h*j/10)) for j in range(11)]
        if smooth:path=[p+Vector((math.cos(angle)*(.16*scale+spread*.43*(j/10)),math.sin(angle)*(.16*scale+spread*.43*(j/10)),0)) for j,p in enumerate(path)]
        radii=[radius*(1-.89*j/10)*(1.28 if j==0 else 1) for j in range(11)]
        g.tube(path,radii,14 if not smooth else 10,bark)
    branch_count=s['branch_count']
    for j in range(branch_count):
        t=s['crown']+(j+.4)/(branch_count+1)*(1-s['crown'])*.92
        az=j*2.39996+R.uniform(-.24,.24)
        crown_t=(t-s['crown'])/(1-s['crown']);profile=math.sin((crown_t*.80+.12)*math.pi)**.60
        if species=='southern_magnolia':profile=(1-crown_t)**.65*.9+.12
        if species=='loblolly_pine':profile=.85-.30*crown_t
        reach=spread*profile*R.uniform(.85,1.12)
        start=Vector((0,0,h*t))
        if smooth:start+=Vector((math.cos(j*math.pi/2),math.sin(j*math.pi/2),0))*(.16*scale+spread*.43*t)
        direction=Vector((math.cos(az),math.sin(az),0))
        rise=h*.035 if species=='loblolly_pine' else h*.18
        end=start+direction*reach+Vector((0,0,rise))
        branch=[start.lerp(end,k/5)+Vector((0,0,-math.sin(k/5*math.pi)*h*.03)) for k in range(6)]
        br=radius*(1-t)*.47+.014*scale
        g.tube(branch,[br*(1-.92*k/5) for k in range(6)],8,bark)
        for k in range(5):
            t2=.34+k*.135;origin=branch[min(4,int(t2*5))].lerp(branch[min(5,int(t2*5)+1)],t2*5%1)
            side=-1 if k%2 else 1;a=az+side*R.uniform(.48,1.15)
            e=origin+Vector((math.cos(a),math.sin(a),.35))*reach*R.uniform(.26,.45)
            e.z+=h*.045
            g.tube([origin,origin.lerp(e,.5)+Vector((0,0,-.04*h)),e],[br*.38,br*.22,.004*scale],6,bark,.05)
            tips.append((origin.lerp(e,.7),e,a))
        tips.append((branch[-2],end,az))
    # Many small sprays distributed along real twig endpoints, with individual
    # card roll/tilt/size variation instead of intersecting canopy billboards.
    count=[2100,2800,3400][age]
    if smooth:count=[2100,2700,3300][age]
    if species=='loblolly_pine':count=[1800,2300,2800][age]
    for i in range(count):
        a,b,az=tips[i%len(tips)];center=a.lerp(b,R.uniform(-.15,1))
        if species=='willow_oak' and i%3==0:center.x*=.65;center.y*=.65
        cloud=.40*scale if smooth else .60*scale
        center+=Vector((R.gauss(0,cloud),R.gauss(0,cloud),R.gauss(0,cloud*.75)))
        cardscale=scale**.35
        size=R.uniform(.90,1.35)*cardscale
        if species=='southern_magnolia':size*=1.2
        if species=='loblolly_pine':size*=.68
        if smooth:size*=.80
        cell='blossom' if smooth and i%4==0 else s['cell']
        if species=='southern_magnolia' and i%11==0:cell='magnolia_back'
        g.card(center,size*(.58 if species=='loblolly_pine' else 1),size*R.uniform(.82,1.12),cell,az+R.uniform(-1.6,1.6),R.uniform(-1.25,1.25),R.uniform(.75,1),cols=1)
    zscale=h/max(v[2] for v in g.v)
    radial=max(math.hypot(v[0],v[1]) for v in g.v)
    xy_scale=(7.5*scale/radial) if species=='willow_oak' else 1
    g.v=[(x*xy_scale,y*xy_scale,max(0,z*zscale)) for x,y,z in g.v]
    name=species+'_'+['young','medium','mature'][age];obj=g.object(name)
    obj.data.materials.append(P.material('foliage_atlas',P.OUT/'foliage','foliage_atlas',True))
    # Dedicated trunk collision only, independent of the canopy and sway.
    collision=Geometry();collision.tube([(0,0,0),(0,0,h*s['crown'])],[radius*1.25,radius*.75],8,bark)
    collision.object('trunk-col')
    return P.export('foliage',name,{'species':species,'age':['young','medium','mature'][age],
        'nominal_height_m':h,'revision':'Dense 4-triangle cards, corrected oak/pine proportions and opened myrtle stems','wind':'COLOR_0.r; disable vertex_color_use_as_albedo in Godot',
        'atlas':'Shared 4096x4096 botanical albedo/normal/ORM','geometry':'Single joined visual tree, real branch tubes and curved masked sprays; separate trunk-col',
        'references':['https://plants.ces.ncsu.edu/plants/'+{'willow_oak':'quercus-phellos','southern_magnolia':'magnolia-grandiflora','loblolly_pine':'pinus-taeda','crepe_myrtle':'lagerstroemia-indica','red_maple':'acer-rubrum'}[species]+'/']},texture_stem='foliage_atlas',masked=True)

def groundcover(name):
    P.reset();g=Geometry();R=random.Random(sum(map(ord,name)))
    if name.startswith('grass_cluster'):
        density=int(name[-1]);count=[12,28,52][density-1]
        for j in range(count):
            a=R.random()*math.tau;r=math.sqrt(R.random())*.45;h=R.uniform(.32,.65)
            g.card((r*math.cos(a),r*math.sin(a),h/2),R.uniform(.18,.35),h,'grass',R.random()*math.tau,R.uniform(-.2,.2))
    elif name in ('wildflowers_black_eyed_susan','wildflowers_coneflower'):
        cell='susan' if name.endswith('susan') else 'coneflower'
        for j in range(24):
            a=R.random()*math.tau;r=math.sqrt(R.random())*.65;h=R.uniform(.45,.95)
            g.card((r*math.cos(a),r*math.sin(a),h/2),h*.60,h,cell,R.random()*math.tau,R.uniform(-.20,.20))
    elif name=='fern_cluster':
        for j in range(36):
            a=j*2.4;r=R.uniform(.12,.35);h=R.uniform(.35,.7)
            g.card((r*math.cos(a),r*math.sin(a),h*.45),.25,h,'fern',a,R.uniform(.35,.8))
    elif name=='kudzu_drape':
        for j in range(60):
            x=R.uniform(-1.15,1.15);z=R.uniform(.10,1.6)
            g.card((x,R.uniform(-.2,.2),z),.45,.55,'kudzu',R.uniform(-.4,.4),R.uniform(-.3,.3))
    elif name=='river_cane':
        for j in range(15):
            a=R.random()*math.tau;r=R.uniform(0,.6);h=R.uniform(1.3,2.4)
            for k in range(3):g.card((r*math.cos(a),r*math.sin(a),h*(k+.5)/3),.6,h/3,'cane',a,R.uniform(-.1,.1))
    else:raise ValueError(name)
    # All soft-cover objects use ground level as pivot despite bowed cards.
    floor=min(v[2] for v in g.v);g.v=[(x,y,z-floor) for x,y,z in g.v]
    obj=g.object(name);obj.data.materials.append(P.material('foliage_atlas',P.OUT/'foliage','foliage_atlas',True))
    return P.export('foliage',name,{'wind':'COLOR_0.r','collision':'None','usage':'Groundcover MultiMesh; authored meter scale'},texture_stem='foliage_atlas',masked=True)

if __name__=='__main__':
    args=sys.argv[sys.argv.index('--')+1:]
    for arg in args:
        if arg in SPECS:
            for age in range(3):tree(arg,age)
        elif arg=='groundcover':
            for name in ['grass_cluster_1','grass_cluster_2','grass_cluster_3','wildflowers_black_eyed_susan','wildflowers_coneflower','fern_cluster','kudzu_drape','river_cane']:groundcover(name)
        else:groundcover(arg)
