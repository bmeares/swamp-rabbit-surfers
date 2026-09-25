"""Reference-informed Hyatt Greenville exterior with explicit authored LOD."""
from pathlib import Path
import json, math, sys, struct, hashlib, fcntl
import bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry
from build_cafe import box
from build_civic_v2 import quad, marker, collision_box

P.EVIDENCE=P.ROOT/'.claude/mailbox/game-v2-polish/evidence'
NAME='hyatt_regency'
REFERENCES=[
    'https://www.mcmillanpazdansmith.com/project/hyatt-regency-greenville/',
    'https://www.hyatt.com/hyatt-regency/en-US/gsprg-hyatt-regency-greenville/rooms/PRES',
    'https://assets.hyatt.com/content/dam/hyatt/hyattdam/documents/2023/11/16/1422/Hyatt-Regency-Greenville-Fact-Sheet-English.pdf',
]

def build(low=False):
    P.reset();g=Geometry();name=NAME+('_lod1' if low else '')
    def edge(c,s,region='skin',radius=.025):
        if low:box(g,c,s,region)
        else:g.box(c,s,region,bevel=radius,bevel_segments=1)
    # Overall footprint centred on origin; plaza stays flush with world grade.
    for ix in range(22):
        for iy in range(19):
            x=-35.2+ix*3.2;y=-30.4+iy*3.2
            quad(g,[(x,y,0),(x+3.2,y,0),(x+3.2,y+3.2,0),(x,y+3.2,0)],'dark_paint')
    P.mesh('plaza-colonly',[(-35.2,-30.4,0),(35.2,-30.4,0),(35.2,30.4,0),(-35.2,30.4,0)],[(0,1,2,3)])
    # Open entrance court, asymmetric horizontal guestroom wings and rear block.
    wings=[(-25, -6, 14,44,28.8),(25,-10,14,36,32.4),(0,-23,36,10,32.4)]
    for j,(x,y,w,d,h) in enumerate(wings):
        edge((x,y,h/2),(w,d,h),'paint',.08)
        collision_box(f'wing_{j}-colonly',(x,y,h/2),(w,d,h))
        edge((x,y,h+.10),(w+.24,d+.24,.20),'skin')
        box(g,(x,y,h+.22),(w-.6,d-.6,.10),'rubber')
        # Bands and recessed panes on all exposed elevations.
        for side in range(4):
            length=w if side%2==0 else d
            nx=max(2,round((length-2.8)/2.2));step=(length-2.8)/nx
            def pt(t,depth,z):
                if side==0:return (x+t,y+d/2+depth,z)
                if side==1:return (x+w/2+depth,y-t,z)
                if side==2:return (x-t,y-d/2-depth,z)
                return (x-w/2-depth,y+t,z)
            def face_box(t,z,width,height,region,depth=.08):
                if low:
                    quad(g,[pt(t-width/2,depth,z-height/2),pt(t+width/2,depth,z-height/2),
                            pt(t+width/2,depth,z+height/2),pt(t-width/2,depth,z+height/2)],region)
                    return
                c=pt(t,depth,z);size=(width,.08,height) if side%2==0 else (.08,width,height)
                box(g,c,size,region)
            for level in range(1,int(h/3.6)):
                z=level*3.6+1.2
                for k in range(nx):
                    t=-length/2+1.4+(k+.5)*step
                    lit=(k*13+level*7+j*3+side)%10<3
                    face_box(t,z,step-.075,1.66,'hair' if lit else 'glass')
                    if not low:
                        face_box(t-step/2,z,.045,1.72,'chrome',.14)
                        # Deep sill/reveal catches the low sun without window decals.
                        face_box(t,z-.88,step,.075,'skin',.20)
                for zz in [z-1.15,z+1.13]:
                    face_box(0,zz,length,.08,'skin',.11)
            for k in range(max(1,round(length/2.4))):
                t=-length/2+(k+.5)*length/max(1,round(length/2.4))
                face_box(t,1.8,2.1,3.15,'hair',.06)
    # Dark interior behind a separate glossy transparent outer glazing shell.
    quad(g,[(-18,19.80,.05),(18,19.80,.05),(18,19.80,36),(-18,19.80,36)],'cloth')
    for ix in range(17):
        x=-18+ix*2.25
        edge((x,20.55,18),(.14,.28,36),'white',.012)
        edge((x,20.05,18),(.10,.14,36),'white',.012)
        box(g,(x+.083,20.71,18),(.022,.024,36),'pants')
    for iz in range(17):
        z=.05+iz*35.95/16
        edge((0,20.55,z),(36.2,.22,.105),'white',.01)
        if iz%2==0:box(g,(0,20.68,z+.065),(36,.022,.02),'pants')
    for z in [4.5,9,13.5,18,22.5,27,31.5]:
        box(g,(0,19.95,z),(35.8,.26,.22),'skin')
        box(g,(0,20.11,z-.13),(35.8,.025,.025),'gold')
    for ix in range(16):
        for iz in range(8):
            x=-18+ix*2.25;z=iz*4.5
            for a,b in [((x,20.36,z+.12),(x+2.25,20.36,z+4.38)),
                        ((x+2.25,20.39,z+.12),(x,20.39,z+4.38))]:
                g.rod(a,b,.038,'white',sides=4 if low else 6)
            if not low:
                for dz in [.12,4.38]:
                    g.rod((x,20.02,z+dz),(x+2.25,20.55,z+dz),.035,'white',sides=6)
    # Projecting return glazing closes the atrium sides, ahead of the guest wings.
    for side in [-1,1]:
        box(g,(side*18.02,1,18),(.04,38,36),'cloth')
        for y in list(range(-18,19,3))+[20]:edge((side*18.12,y,18),(.11,.11,36),'white',.01)
        for z in [i*2.25+.05 for i in range(17)]:box(g,(side*18.13,1,z),(.12,38,.10),'white')
    box(g,(0,-18.02,34.2),(36,.04,3.6),'cloth')
    for x in range(-18,19,3):box(g,(x,-18.12,34.2),(.10,.12,3.6),'white')
    # Palm silhouettes sit in the warm lobby, behind the projecting steel frame.
    for x in [-13,13]:
        g.rod((x,20,.05),(x+.25,20,7.4),.14,'black',sides=6 if low else 12,radius2=.075)
        for i in range(8):
            angle=i*math.tau/8;dx=math.cos(angle)*2.0;dz=math.sin(angle)*1.1
            quad(g,[(x+.25,20.06,7.4),(x+dx*.5,20.06,8+dz),
                    (x+dx,20.06,7.3+dz),(x+dx*.5,20.06,7.65+dz)],'black')
    # Atrium roof and service skyline equipment.
    box(g,(0,1,35.95),(36,38,.16),'glass')
    for x in range(-18,19,3):box(g,(x,1,36.11),(.09,38,.16),'white')
    collision_box('atrium-colonly',(0,1,18),(36,38,36))
    for x,y,z in [(-25,-17,29.05),(25,-18,32.65),(0,-23,32.65)]:
        edge((x,y,z+1),(5.5,3.6,2),'steel',.08)
        for dx in [-1.4,1.4]:
            g.rod((x+dx,y,z+2),(x+dx,y,z+2.08),.9,'black',sides=12 if low else 32)
    # Continuous flat porte-cochere, biased toward the left wing, with round columns.
    edge((-7,23.1,4.50),(50,5.4,.40),'black')
    box(g,(-7,23.1,4.285),(49.7,5.2,.03),'steel')
    for x in [-28,-15,7.5,15]:
        g.rod((x,24,.02),(x,24,4.28),.28,'chrome',sides=12 if low else 32)
        collision_box('column_'+str(x)+'-colonly',(x,24,2.14),(.56,.56,4.28))
        g.rod((x,23,4.255),(x,23,4.275),.18,'gold',sides=12)
        marker('canopy_light_'+str(x),(x,23,4.22))
    for x in [-2.4,0,2.4]:
        edge((x,20.75,1.75),(2.25,.10,3.5),'steel')
        quad(g,[(x-1,20.82,.15),(x+1,20.82,.15),(x+1,20.82,3.3),(x-1,20.82,3.3)],'hair')
        for dx in [-.15,.15]:g.rod((x+dx,20.94,1.1),(x+dx,20.94,1.75),.022,'chrome',sides=6 if low else 12)
    # Name panel positioned beside the entrance, not as a fake roof sign.
    edge((-10,20.76,2.5),(4,.13,2),'black')
    quad(g,[(-12,20.84,1.5),(-8,20.84,1.5),(-8,20.84,3.5),(-12,20.84,3.5)],'red',
         [(1,0),(0,0),(0,1),(1,1)])
    # Plaza paving detail in the foreground; LOD replaces these with the atlas floor.
    if not low:
        for ix in range(66):
            for iy in range(7):
                x=-26+ix*.79;y=25+iy*.78
                edge((x,y,.015),(.775,.765,.03),'skin',.006)
    # Courtyard planters and seats, leaving a broad central route to the doors.
    for x,y in [(-27,28),(-20,28),(20,28),(27,28)]:
        edge((x,y,.40),(3.4,2.2,.8),'skin',.045)
        box(g,(x,y,.805),(3.12,1.92,.03),'wood')
        # Trimmed shrubs read as small articulated crowns, not texture alpha cards.
        for dx in [-1.05,0,1.05]:
            g.ellipsoid((x+dx,y,1.04),(.60,.70,.40),'leather',segments=8 if low else 16,rings=3 if low else 7)
        collision_box('planter_'+str(x)+'-colonly',(x,y,.4),(3.4,2.2,.8))
        for off in [-1,1]:
            edge((x,y+off*1.7,.48),(3.5,.50,.10),'wood')
            for dx in [-1.25,1.25]:box(g,(x+dx,y+off*1.7,.22),(.10,.35,.44),'steel')
    # Plaza café furnishings leave the porte-cochere and doors unambiguous.
    for j,(x,y) in enumerate([(-12,28),(-6,28),(6,28),(12,28)]):
        g.rod((x,y,.05),(x,y,.75),.055,'steel',sides=8)
        g.rod((x,y,.74),(x,y,.79),.68,'wood',sides=12 if low else 32)
        for s in [-1,1]:
            cx=x+s*1.2
            edge((cx,y,.46),(.45,.46,.065),'wood')
            for dx in [-.16,.16]:
                for dy in [-.16,.16]:g.rod((cx+dx,y+dy,.02),(cx+dx,y+dy,.44),.015,'steel',sides=4)
            edge((cx+s*.2,y,.73),(.055,.46,.48),'wood')
    marker('entrance',(0,21.1,0));marker('plaza',(0,28,0));marker('light',(0,23,4.22))
    marker('atrium_light',(0,20.8,18));marker('roof',(0,1,36.2))
    mat=P.material(NAME,P.OUT/'landmarks')
    obj=g.object(name,mat);obj.data.set_sharp_from_angle(angle=math.radians(38))
    glass=bpy.data.materials.new('atrium_glass');glass.use_nodes=True
    shader=glass.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value=(.48,.70,.74,1)
    shader.inputs['Alpha'].default_value=.35
    shader.inputs['Roughness'].default_value=.05
    shader.inputs['Metallic'].default_value=0
    panes=Geometry()
    quad(panes,[(-18,20.84,4.8),(18,20.84,4.8),(18,20.84,36),(-18,20.84,36)],'glass')
    for side in [-1,1]:
        quad(panes,[(side*18.24,-18,0),(side*18.24,20.84,0),
                    (side*18.24,20.84,36),(side*18.24,-18,36)],'glass')
    panes.object('atrium_glass',glass)
    report=P.export('landmarks',name,{
        'family':NAME,'lod':int(low),'footprint_m':[70.4,60.8],
        'building_shell_m':[64,48.94,36.20], 'entrance_godot_m':[0,0,-21.1],
        'double_sided':True,'emission_strength':1,
        'reference_status':'Photo-informed exterior. Dimensions, rear elevations and courtyard furniture layout modeled; not surveyed.',
        'references':REFERENCES,
        'collision':'Flush plaza, solid exterior wings and atrium, canopy columns and planters. No playable interior.',
        'materials':'Original four-map 4K atlas plus alpha-blended atrium glass: roughness .05, metallic 0, alpha .35. Dark opaque backdrop behind actual frame.',
        'revision':'c: transparent glass, dark daytime interior, floor-edge lantern bands',
        'emission':'Floor bands, lobby, violet edges, approximately 30% of guestrooms, sign and canopy fixtures. Runtime scales atlas emission from 0 by day to 1 at night.',
    },texture_stem=NAME)
    # The shared exporter intentionally flattens materials. Restore this explicit
    # glass contract in the delivered bytes, then replace its exact-byte report.
    from validate_assets import read_glb
    path=P.ROOT/report['asset'];doc,binary=read_glb(path)
    doc['materials'].append({'name':'atrium_glass','alphaMode':'BLEND','doubleSided':True,
        'pbrMetallicRoughness':{'baseColorFactor':[.48,.70,.74,.35],'roughnessFactor':.05,'metallicFactor':0}})
    glass_mesh=next(n['mesh'] for n in doc['nodes'] if n.get('name')=='atrium_glass')
    for prim in doc['meshes'][glass_mesh]['primitives']:prim['material']=1
    doc.setdefault('extras',{})['hyatt_revision']='c'
    encoded=json.dumps(doc,separators=(',',':')).encode();encoded+=b' '*((-len(encoded))%4)
    path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(encoded)+len(binary))+
        struct.pack('<I4s',len(encoded),b'JSON')+encoded+struct.pack('<I4s',len(binary),b'BIN\0')+binary)
    report.update(sha256=hashlib.sha256(path.read_bytes()).hexdigest(),bytes=path.stat().st_size)
    (P.EVIDENCE/f'codex-{name}.json').write_text(json.dumps(report,indent=2)+'\n')
    with (P.SOURCE/'asset_manifest.json').open('r+') as f:
        fcntl.flock(f,fcntl.LOCK_EX);items=json.load(f);items['landmarks/'+name]=report
        f.seek(0);f.write(json.dumps(items,indent=2,sort_keys=True)+'\n');f.truncate()
    print('FINAL_GLASS_REPORT '+json.dumps(report))
    return report

if __name__=='__main__':
    reports=[build(),build(True)]
    catpath=P.OUT/'landmarks/polish_catalog.json'
    cat=json.loads(catpath.read_text()) if catpath.exists() else {'schema_version':1,'modules':[]}
    cat['modules']=[m for m in cat['modules'] if m['name']!=NAME]
    a,b=reports
    cat['modules'].append({'name':NAME,'path':a['asset'],'sha256':a['sha256'],'triangles':a['triangles'],
        'lod1':{'path':b['asset'],'sha256':b['sha256'],'triangles':b['triangles']},
        'textures':a['textures'],'metadata':a['metadata']})
    catpath.write_text(json.dumps(cat,indent=2)+'\n')
