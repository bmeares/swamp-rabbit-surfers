"""Hampton Station's brick warehouse, low roof bays and open social court."""
from pathlib import Path
import sys,math,json
import bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_cafe import box,picnic,append_text
from build_civic_v2 import brick_box,brick_face,quad,marker,collision_box
P.EVIDENCE=P.ROOT/'.claude/mailbox/game-v2-polish/evidence';NAME='hampton_station'

def build(low=False):
    P.reset();g=Geometry();walk=Geometry();name=NAME+('_lod1' if low else '')
    def edge(c,s,region='skin'):
        if low:box(g,c,s,region)
        else:g.box(c,s,region,bevel=.018,bevel_segments=1)
    def floor(ps,region='skin',collide=True):
        quad(g,ps,region)
        if collide:quad(walk,ps,region)
    def label(text,p,size):
        if not low:append_text(g,text,p,size,'white');return
        bpy.ops.object.text_add(location=p,rotation=(math.pi/2,0,math.pi));o=bpy.context.object
        o.data.body=text;o.data.align_x='CENTER';o.data.size=size;o.data.resolution_u=2
        bpy.ops.object.convert(target='MESH');start=len(g.v)
        for v in o.data.vertices:g.vert(o.matrix_world@v.co)
        for f in o.data.polygons:g.face([start+i for i in f.vertices],[g.uv_at('white',.5,.5)]*len(f.vertices))
        bpy.data.objects.remove(o,do_unlink=True)
    # Only actual circulation is paved; surrounding terrain remains exposed.
    for xa,xb,ya,yb,region in [(-6.2,12,-80,8,'skin'),(-6.2,-2,8,70,'skin'),(-46,52,70,82,'cloth'),
                              (-58,-46,-82,70,'cloth'),(-2,52,8,70,'cloth')]:
        nx=math.ceil((xb-xa)/4);ny=math.ceil((yb-ya)/4)
        for ix in range(nx):
            for iy in range(ny):
                x0=xa+(xb-xa)*ix/nx;x1=xa+(xb-xa)*(ix+1)/nx
                y0=ya+(yb-ya)*iy/ny;y1=ya+(yb-ya)*(iy+1)/ny
                floor([(x0,y0,0),(x1,y0,0),(x1,y1,0),(x0,y1,0)],region)
    # Long cotton warehouse and separate companion hall frame the courtyard.
    halls=[(-27,-5,34.4,150),(31,-25,38,65)]
    for j,(x,y,w,d) in enumerate(halls):
        brick_box(g,(x,y,2.8),(w,d,5.6));collision_box(f'hall_{j}-colonly',(x,y,3.025),(w,d,6.05))
        # Close only the parapet sides, keeping the brick box top below the membrane.
        for a,b in [((x-w/2,y-d/2,0),(x+w/2,y-d/2,0)),((x+w/2,y-d/2,0),(x+w/2,y+d/2,0)),
                    ((x+w/2,y+d/2,0),(x-w/2,y+d/2,0)),((x-w/2,y+d/2,0),(x-w/2,y-d/2,0))]:brick_face(g,a,b,5.6,6.05)
        bays=12 if j==0 else 5
        for bay in range(bays):
            ya=y-d/2+bay*d/bays;yb=ya+d/bays
            quad(g,[(x-w/2,ya,5.70),(x+w/2,ya,5.70),(x+w/2,yb,6.05),(x-w/2,yb,6.05)],'rubber')
            box(g,(x,yb,6.05),(w+.15,.18,.38),'white')
            for sx in [-1,1]:box(g,(x+sx*(w/2+.04),(ya+yb)/2,5.72),(.16,d/bays,.20),'skin')
            if not low:
                for off in [-w*.24,w*.24]:
                    edge((x+off,(ya+yb)/2,6.15),(1.7,1.3,1.0),'steel')
                    g.rod((x+off,(ya+yb)/2,6.65),(x+off,(ya+yb)/2,6.70),.45,'black',sides=16)
        # Structural brick pilasters and steel warehouse windows along both lengths.
        for side in [-1,1]:
            xx=x+side*(w/2+.06)
            for k in range(bays):
                yy=y-d/2+(k+.5)*d/bays
                edge((xx,yy,2.8),(.28,.46,5.6),'paint')
                if side==1 and j==0:
                    # Soot-stained old lintels and isolated painted repair patches.
                    box(g,(xx+.015,yy,4.92),(.03,9,.35),'black')
                    if k%4==1:box(g,(xx+.02,yy,1.8),(.04,1.35,2.6),'skin')
                for dy in [-2.7,2.7]:
                    box(g,(xx+side*.09,yy+dy,2.85),(.10,3.5,3.7),'glass')
                    for zz in [1.02,2.4,3.6,4.7]:box(g,(xx+side*.16,yy+dy,zz),(.06,3.6,.055),'steel')
                    if not low:
                        for dz in [-1.1,0,1.1]:box(g,(xx+side*.16,yy+dy+dz,2.85),(.06,.045,3.7),'steel')
    # Courtyard-facing raised loading dock with ground-access ramp at its front.
    edge((-7.6,-5,.425),(2.8,150,.85),'skin');collision_box('dock-colonly',(-7.6,-5,.425),(2.8,150,.85))
    floor([(-9,70,.85),(-6.2,70,.85),(-6.2,80,0),(-9,80,0)])
    for x in [-9,-6.2]:
        ids=[g.vert(p) for p in [(x,70,0),(x,70,.85),(x,80,0)]]
        g.face(ids,[g.uv_at('skin',u,v) for u,v in [(0,0),(0,1),(1,0)]])
    for y in range(-73,69,12):
        # Deep thin loading canopy and timber brackets at the old bay rhythm.
        box(g,(-7.4,y,4.60),(3.4,11.7,.16),'steel')
        g.rod((-8.8,y,3.3),(-6.0,y,4.5),.08,'wood',sides=6 if low else 12)
        g.rod((-6.0,y,.85),(-6.0,y,4.55),.055,'steel',sides=6 if low else 12)
        g.rod((-7.2,y,4.40),(-7.2,y,4.44),.14,'gold',sides=8 if low else 16)
        marker('dock_light_'+str(y),(-7.2,y,4.35))
    # Original monochrome painted mural, with a station/tower emblem.
    quad(g,[(-44,70.045,.55),(-10,70.045,.55),(-10,70.045,5.25),(-44,70.045,5.25)],
         'red',[(1,0),(0,0),(0,1),(1,1)])
    # Rounded putting surface with a darker fringe and textured gravel surround.
    ring=[];inner=[];segments=32 if low else 64
    for i in range(segments):
        t=math.tau*i/segments;r=1+.035*math.sin(t*3)
        inner.append((24+20*r*math.cos(t),39+25*r*math.sin(t),.025))
        ring.append((24+22*r*math.cos(t),39+27*r*math.sin(t),.012))
    for i in range(segments):
        j=(i+1)%segments
        quad(g,[inner[i],ring[i],ring[j],inner[j]],'pants')
        ids=[g.vert(p) for p in [(24,39,.025),inner[i],inner[j]]]
        g.face(ids,[g.uv_at('hair',p[0]/50,p[1]/80) for p in [(24,39,.025),inner[i],inner[j]]])
    for x,y in [(15,28),(30,44),(22,56)]:
        g.rod((x,y,.027),(x,y,.035),.09,'black',sides=12)
        g.rod((x,y,.04),(x,y,.95),.012,'steel',sides=4)
        ids=[g.vert(p) for p in [(x,y,.95),(x+.38,y,.85),(x,y,.68)]]
        g.face(ids,[g.uv_at('white',.5,.5)]*3)
    for i,(x,y) in enumerate([(1,18),(1,58),(49,25),(49,52)]):
        floor([(x-1,y-1,.015),(x+1,y-1,.015),(x+1,y+1,.015),(x-1,y+1,.015)],'black',False)
        for dx,dy,sx,sy in [(-1.05,0,.12,2.2),(1.05,0,.12,2.2),(0,-1.05,2.2,.12),(0,1.05,2.2,.12)]:
            box(g,(x+dx,y+dy,.065),(sx,sy,.13),'skin')
        marker(f'tree_{i}',(x,y,0))
    for ix in range(12 if not low else 1):
        for iy in range(42 if not low else 1):
            if low:break
            edge((-4.75+ix*.72,-55+iy*2.85,.018),(.70,2.82,.036),'skin')
    # Reclaimed picnic furnishings and low planters stay outside the ramp aisle.
    for x,y in [(2,-48),(7,-36),(2,-24),(7,-12),(3,2),(6,72),(24,72),(42,72)]:
        if not low:picnic(g,x,y)
        else:
            box(g,(x,y,.79),(2.25,.72,.07),'wood')
            for dy in [-.73,.73]:box(g,(x,y+dy,.46),(2.25,.26,.06),'wood')
            for dx in [-.75,.75]:box(g,(x+dx,y,.4),(.09,1.65,.8),'steel')
    for x,y in [(10,-54),(10,-18),(4,9),(50,15),(50,60)]:
        edge((x,y,.42),(2.5,1.4,.84),'wood')
        for dx in [-.7,0,.7]:g.ellipsoid((x+dx,y,.97),(.55,.5,.38),'hair',segments=8 if low else 16,rings=3 if low else 7)
        collision_box('planter_'+str(x)+'_'+str(y)+'-colonly',(x,y,.42),(2.5,1.4,.84))
    # Festoon canopy over the open court: warm bulbs only, no luminous masonry.
    for y in [-45,-25,-5]:
        for x in [-5,11]:g.rod((x,y,0),(x,y,4.2),.055,'steel',sides=6 if low else 12)
        points=[(-5+i,y,4.15-.6*math.sin(i*math.pi/16)) for i in range(17)]
        g.tube(points,[.014]*17,'black',sides=4)
        for i in range(1,16,2):
            x,yy,z=points[i];g.ellipsoid((x,yy,z-.09),(.065,.065,.095),'gold',segments=6 if low else 10,rings=3 if low else 5)
    # Separate tower hierarchy, across the rail corridor per Fable's site frame.
    main=g;g=Geometry()
    tx,ty=-27+120*.997,-80-120*.073
    for sx,sy in [(-1,-1),(1,-1),(1,1),(-1,1)]:
        a=(tx+sx*4,ty+sy*4,0);b=(tx+sx*2.7,ty+sy*2.7,24)
        g.rod(a,b,.19,'leather',sides=8 if low else 16)
        collision_box('tower_foot_'+str(sx)+'_'+str(sy)+'-colonly',(a[0],a[1],.2),(.8,.8,.4))
    for level in range(4):
        za=level*6;zb=za+6;ra=4-za*1.3/24;rb=4-zb*1.3/24
        for k in range(4):
            signs=[(-1,-1),(1,-1),(1,1),(-1,1)];a=signs[k];b=signs[(k+1)%4]
            for start,end in [(a,b),(b,a)]:g.rod((tx+start[0]*ra,ty+start[1]*ra,za+.3),(tx+end[0]*rb,ty+end[1]*rb,zb-.3),.048,'leather',sides=4 if low else 8)
    g.rod((tx,ty,23),(tx,ty,29),3.5,'leather',sides=20 if low else 64)
    g.rod((tx,ty,29),(tx,ty,31),3.65,'leather',sides=20 if low else 64,radius2=.12)
    for z in [23,26,29]:g.torus((tx,ty,z),3.52,.055,'leather',segments=20 if low else 64,sides=4 if low else 8,axis='Z')
    if not low:
        for z in [i*.35 for i in range(85)]:
            g.rod((tx-.25,ty+3.7,z),(tx+.25,ty+3.7,z),.019,'leather',sides=6)
        for x in [-.25,.25]:g.rod((tx+x,ty+3.7,0),(tx+x,ty+3.7,29.6),.028,'leather',sides=8)
    tower_geometry=g;g=main
    P.mesh('plaza-colonly',walk.v,walk.f)
    marker('entrance',(-7.6,68,.85));marker('ramp_entry',(-7.6,80,0));marker('courtyard',(4,-22,0))
    marker('light',(3,-25,4));marker('tower_base',(tx,ty,0));marker('trail_connection',(-53,70,0))
    mat=P.material(NAME,P.OUT/'landmarks');obj=g.object(name,mat);obj.data.set_sharp_from_angle(angle=math.radians(40))
    tower=tower_geometry.object('water_tower',mat)
    for o in bpy.context.scene.objects:
        if o.name.startswith('tower_foot_') or o.name=='tower_base':o.parent=tower
    layoutpath=P.OUT/'landmarks'/f'{NAME}_layout.json';layout=json.loads(layoutpath.read_text())
    layout.update(revision='b',terrain_flat_pads_godot_m=[
        {'min':[-46,0,-82],'max':[52,0,82],'purpose':'warehouse, dock and courtyard'},
        {'min':[-58,0,-70],'max':[-46,0,82],'purpose':'gravel drive'}],
        water_tower={'node':'water_tower','anchor_godot_m':[tx,0,-ty],
                     'offset_from_rear_hall_end_godot_m':[120*.997,0,120*.073],
                     'removal':'Remove water_tower and descendants; all tower geometry and feet belong to this node.',
                     'placement_status':'Modeled 120m NW offset using Fable supplied local vector and heading220.8.'},
        trees=[{'node':f'tree_{i}','position_godot_m':[x,0,-y]} for i,(x,y) in enumerate([(1,18),(1,58),(49,25),(49,52)])])
    layoutpath.write_text(json.dumps(layout,indent=2)+'\n')
    return P.export('landmarks',name,{'family':NAME,'lod':int(low),'footprint_m':[155,175],
        'entrance_godot_m':[-7.6,.85,-68],'double_sided':True,
        'references':['https://hamptonstation.com/','https://www.collettre.com/images/Properties/Editable_Site_Plan_6.26.25.pdf',
                      'https://unsplash.com/photos/aerial-view-of-a-long-modern-industrial-building-complex-qj1BYDZTtR0'],
        'reference_status':'Photo-informed long brick warehouse, companion hall, shallow roof bays and rusty water tower; dimensions, courtyard furniture and tenant bays modeled.',
        'collision':'Solid halls/dock, flush courtyard plus front ramp to raised loading dock, planter and water-tower foot blocks. No playable building interiors.',
        'roof_note':'Low repeated roof slopes and white membrane follow the aerial reference, not tall sawtooth skylights.',
        'revision':'b: local paving, separate relocated tower, painted mural, putting green and weathering',
        'site_layout':str(layoutpath.relative_to(P.ROOT)),
        'water_tower_godot_m':[tx,0,-ty],
        'emission':'Dock downlights and courtyard festoon bulbs only.'},texture_stem=NAME)

if __name__=='__main__':
    a,b=build(),build(True);p=P.OUT/'landmarks/polish_catalog.json';cat=json.loads(p.read_text())
    cat['modules']=[m for m in cat['modules'] if m['name']!=NAME]
    cat['modules'].append({'name':NAME,'path':a['asset'],'sha256':a['sha256'],'triangles':a['triangles'],
        'lod1':{'path':b['asset'],'sha256':b['sha256'],'triangles':b['triangles']},'textures':a['textures'],'metadata':a['metadata']})
    p.write_text(json.dumps(cat,indent=2)+'\n')
