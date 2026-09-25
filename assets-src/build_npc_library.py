"""Selectable diverse NPC library, based on continuous rider anatomy and compatible joints."""
from pathlib import Path
import sys,math,json,random,bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import pipeline as P
from geometry import Geometry,armature
from build_rider import skeleton
from npc_animation import animate

REGIONS=['paint','dark_paint','rubber','steel','chrome','skin','hair','white','cloth','pants','gold','glass','leather','red','wood','black']
def region(uv):return REGIONS[min(3,int((1-uv[1])*4))*4+min(3,int(uv[0]*4))]
def load(outfit):
    bpy.ops.wm.open_mainfile(filepath=str(P.SOURCE/'rider'/('rider_'+outfit+'.blend')));o=next(o for o in bpy.context.scene.objects if o.type=='MESH');uv=o.data.uv_layers.active.data
    verts=[tuple(v.co) for v in o.data.vertices];weights=[{o.vertex_groups[g.group].name:g.weight for g in v.groups} for v in o.data.vertices];faces=[]
    intersections={}
    def clipped(ids,coords,above):
        result=[]
        for j,vi in enumerate(ids):
            vj=ids[(j+1)%len(ids)];a,b=Vector(verts[vi]),Vector(verts[vj]);ua,ub=Vector(coords[j]),Vector(coords[(j+1)%len(ids)])
            inside=(a.z>=1.530) if above else (a.z<=1.530)
            other=(b.z>=1.530) if above else (b.z<=1.530)
            if inside:result.append((vi,tuple(ua)))
            if inside!=other:
                t=(1.530-a.z)/(b.z-a.z);key=tuple(sorted((vi,vj)))
                if key not in intersections:
                    nv=len(verts);verts.append(tuple(a.lerp(b,t)));intersections[key]=nv
                    keys=set(weights[vi])|set(weights[vj]);weights.append({k:weights[vi].get(k,0)*(1-t)+weights[vj].get(k,0)*t for k in keys})
                nv=intersections[key]
                result.append((nv,tuple(ua.lerp(ub,t))))
        return [i for i,u in result],[u for i,u in result]
    for p in o.data.polygons:
        ids=list(p.vertices);coords=[tuple(uv[li].uv) for li in p.loop_indices];r=region(coords[0]);c=sum((Vector(verts[i]) for i in ids),Vector())/len(ids)
        if r=='hair' and c.z>1.57:part='old_hair'
        elif c.z>1.530:part='face'
        elif c.z>1.48 or c.z<.16 or (r in ('skin','leather') and abs(c.x)>.24 and .70<c.z<.91):part='body'
        else:part='outfit'
        if part!='old_hair' and min(verts[i][2] for i in ids)<1.530<max(verts[i][2] for i in ids):
            for above,label in [(True,'face'),(False,'body')]:
                ci,cu=clipped(ids,coords,above)
                if len(ci)>=3:faces.append((ci,cu,r,label))
        else:faces.append((ids,coords,r,part))
    return verts,weights,faces

def smoothstep(a,b,x):
    t=max(0,min(1,(x-a)/(b-a)));return t*t*(3-2*t)
class Avatar:
    def __init__(self,name):
        self.name=name;self.age=name if name in ('child','elder') else 'adult';self.sex='female' if name.endswith('_female') else 'male';self.kind=name.split('_')[0] if self.age=='adult' else 'average'
        self.width={'slim':.77,'average':1.,'athletic':1.20,'sturdy':1.45}[self.kind];self.depth={'slim':.84,'average':1.,'athletic':1.13,'sturdy':1.38}[self.kind];self.rest={n:(Vector(h),Vector(t)) for n,(h,t,_) in skeleton().items()}
    def warp(self,p):
        p=Vector(p);z=p.z
        if self.age=='child':
            knots=[(0,0),(.55,.34),(.98,.60),(1.44,.87),(1.55,.96),(1.82,1.20)]
            for (a,za),(b,zb) in zip(knots,knots[1:]):
                if a<=z<=b or b==1.82 and z>b:p.z=za+(zb-za)*(z-a)/(b-a);break
            p.x*=.67+.21*smoothstep(1.48,1.56,z);p.y*=.72+.18*smoothstep(1.48,1.56,z)
        else:
            if self.sex=='female':
                body_width=1.09-.19*smoothstep(1.05,1.35,z);head_blend=smoothstep(1.48,1.60,z);p.x*=body_width*(1-head_blend)+.94*head_blend;p.y*=.96;p.z*=.94
            if self.age=='elder':p.z*=.975;p.y+=.10*smoothstep(.98,1.8,z)
        return p
    def physique(self,p,weights):
        p=Vector(p);anchor=Vector();total=0
        for name,w in weights.items():
            h,t=self.rest[name]
            if name in ('hips','spine','neck','head'):q=Vector((0,0,p.z))
            else:d=t-h;q=h+d*max(0,min(1,(p-h).dot(d)/d.length_squared))
            anchor+=q*w;total+=w
        anchor/=max(total,1e-8);head_blend=smoothstep(1.44,1.63,p.z);factor=self.width*(1-head_blend)+(1+(self.width-1)*.12)*head_blend;depth=self.depth*(1-head_blend)+(1+(self.depth-1)*.10)*head_blend
        p.x=anchor.x+(p.x-anchor.x)*factor;p.y=anchor.y+(p.y-anchor.y)*depth
        shoulder=smoothstep(.07,.12,abs(p.x))*(1-smoothstep(.29,.34,abs(p.x)))*smoothstep(1.425,1.45,p.z)*(1-smoothstep(1.48,1.52,p.z))
        p.z-=max(0,p.z-1.442)*.55*shoulder
        return p

def extract(raw,part,avatar,face_variant=0):
    verts,weights,faces=raw;g=Geometry();remap={}
    for ids,uv,r,label in faces:
        if label!=part:continue
        use=[]
        for vi in ids:
            if vi not in remap:
                p=avatar.physique(verts[vi],weights[vi])
                if part=='face':
                    fade=smoothstep(1.532,1.558,p.z);jaw=fade*(1-smoothstep(1.60,1.69,p.z));p.x*=1+[-.10,.16,.08][face_variant]*jaw
                    if avatar.sex=='female':p.x*=1-.08*jaw
                    chin=fade*math.exp(-((p.z-1.58)/.028)**2)*smoothstep(.02,.07,p.y)
                    p.y+=[-.004,.003,.014][face_variant]*chin
                    p.z+=[-.006,.004,0][face_variant]*chin
                    nose=math.exp(-(p.x/.023)**2-((p.z-1.67)/.043)**2)*max(0,p.y/.09)
                    p.y+=[-.006,.014,.024][face_variant]*nose*fade
                    eye=math.exp(-((abs(p.x)-.038)/.024)**2-((p.z-1.702)/.020)**2)*smoothstep(.03,.07,p.y)
                    p.x+=math.copysign([0,-.004,.006][face_variant]*eye,p.x) if face_variant!=1 else -math.copysign(.004*eye,p.x)
                    p.z+=(p.z-1.702)*[0,.12,-.12][face_variant]*eye
                    if face_variant==2:p.z+=.005*math.exp(-((p.z-1.63)/.025)**2)*fade
                    if avatar.age=='elder':p.y-=.004*math.exp(-((p.z-1.69)/.03)**2)*fade;p.z-=.006*math.exp(-((p.z-1.64)/.03)**2)*fade
                remap[vi]=g.vert(avatar.warp(p),weights[vi])
            use.append(remap[vi])
        g.face(use,uv)
    if part=='face':
        brows=Geometry()
        for sign in [-1,1]:
            x=sign*(.038+[0,-.004,.006][face_variant]);pts=[(x+sign*(j/6-.5)*.036,.089,1.725+.004*math.sin(j/6*math.pi)+[0,.001,-.001][face_variant]) for j in range(7)]
            brows.tube(pts,[.002]*7,'hair','head',8)
        brows.v=[tuple(avatar.warp(avatar.physique(p,w))) for p,w in zip(brows.v,brows.weights)];offset=len(g.v);g.v+=brows.v;g.weights+=brows.weights;g.f+=[tuple(i+offset for i in f) for f in brows.f];g.uv+=brows.uv
    return g

def tint_and_finish(g,name,mat,rig,target=None):
    o=g.object(name,mat,rig)
    if target:
        o.data.calc_loop_triangles()
        if len(o.data.loop_triangles)>target:
            bpy.context.view_layer.objects.active=o;mod=o.modifiers.new('garment_budget','DECIMATE');mod.ratio=target/len(o.data.loop_triangles);bpy.ops.object.modifier_move_up(modifier=mod.name);bpy.ops.object.modifier_apply(modifier=mod.name)
    sums=[[0.,0.,0.] for _ in o.data.vertices];count=[0]*len(sums);uv=o.data.uv_layers.active.data
    for loop in o.data.loops:
        r=region(uv[loop.index].uv);mask=(int(r in ('cloth','pants')),int(r=='skin'),int(r=='hair'));i=loop.vertex_index
        for c in range(3):sums[i][c]+=mask[c]
        count[i]+=1
    layer=o.data.color_attributes.new(name='PaletteMasks',type='FLOAT_COLOR',domain='POINT')
    for i,entry in enumerate(layer.data):entry.color=tuple(v/max(1,count[i]) for v in sums[i])+(1,)
    o.data.color_attributes.active_color=layer;o['variant_component']=name
    return o

def warp_geometry(g,a):g.v=[tuple(a.warp(p)) for p in g.v];return g

def hair(style,a):
    g=Geometry();rng=random.Random(214)
    if style=='bald':
        # A tiny concealed triangle keeps the selector a mesh without adding visible hair.
        ids=[g.vert(p,'head') for p in [(-.001,-.03,1.75),(.001,-.03,1.75),(0,-.03,1.752)]];g.face(ids,[g.uv_at('skin',.5,.5)]*3)
    else:
        g.ellipsoid((0,-.011,1.770),(.092,.088,.054),'cloth' if style=='cap' else 'hair','head',32,14)
        if style=='curls':
            for i in range(24):
                az=rng.random()*math.tau;phi=rng.uniform(0,1.5);g.ellipsoid((.088*math.sin(phi)*math.cos(az),-.008+.087*math.sin(phi)*math.sin(az),1.77+.048*math.cos(phi)),(.021,.021,.021),'hair','head',10,6)
        elif style=='ponytail':
            g.tube([(0,-.085,1.76),(0,-.145,1.70),(.018,-.16,1.54),(.032,-.14,1.47)],[(.028,.030),(.036,.030),(.029,.023),(.010,.010)],'hair','head',24)
            g.torus((0,-.10,1.73),.03,.006,'cloth','head',24,8,axis='Z')
        elif style in ('bob','long'):
            bottom=1.60 if style=='bob' else 1.28;rows=[]
            for j in range(13):
                t=j/12;row=[]
                for k in range(33):
                    az=math.pi*.35+math.pi*1.30*k/32;x=(.10+.015*t)*math.sin(az);y=.005+(.087+.027*t)*math.cos(az);z=1.77-(1.77-bottom)*t+.012*math.sin(k*.7)*t
                    row.append(g.vert((x,y,z),'head' if t<.45 else {'head':.8,'spine':.2}))
                rows.append(row)
                if j:
                    for k in range(32):g.face((rows[j-1][k],rows[j-1][k+1],row[k+1],row[k]),[g.uv_at('hair',u,v) for u,v in [(k/32,(j-1)/12),((k+1)/32,(j-1)/12),((k+1)/32,j/12),(k/32,j/12)]])
        elif style=='cap':g.ellipsoid((0,.068,1.785),(.117,.117,.010),'cloth','head',32,8)
    return warp_geometry(g,a)

def clothing_extra(g,kind,a):
    e=Geometry()
    if kind in ('business','uniform'):
        for sign in [-1,1]:
            ids=[e.vert(p,'spine') for p in [(sign*.02,.065,1.46),(sign*.086,.07,1.42),(sign*.045,.122,1.36)]];e.face(ids,[e.uv_at('white',.2,.2),e.uv_at('white',.8,.2),e.uv_at('white',.5,.8)])
        if kind=='business':
            ids=[e.vert(p,'spine') for p in [(0,.125,1.39),(-.02,.13,1.34),(-.025,.135,1.14),(0,.138,1.10),(.025,.135,1.14),(.02,.13,1.34)]];e.face(ids,[e.uv_at('dark_paint',.5,.5)]*6)
        else:
            e.box((-.09,.125,1.32),(.07,.012,.033),'gold','spine',.006)
            for x in [-.10,.10]:e.box((x,.13,1.25),(.07,.008,.07),'cloth','spine',.007)
            for j in range(7):e.ellipsoid((0,.127,1.39-j*.039),(.003,.002,.003),'white','spine',8,6)
    if kind=='sundress':
        rows=[]
        for j in range(13):
            t=j/12;row=[]
            for k in range(48):
                az=k*math.tau/48;radius=.18+.095*t+.007*math.sin(az*12)*t;x=radius*math.cos(az);y=radius*.70*math.sin(az);z=1.08-.57*t
                side=.5+.5*math.tanh(x/.06);weights={'hips':1-t*.90,'thigh.L':t*.90*side,'thigh.R':t*.90*(1-side)};row.append(e.vert((x,y,z),weights))
            rows.append(row)
            if j:
                for k in range(48):e.face((rows[j-1][k],rows[j-1][(k+1)%48],row[(k+1)%48],row[k]),[e.uv_at('cloth',u,v) for u,v in [(k/48,(j-1)/12),((k+1)/48,(j-1)/12),((k+1)/48,j/12),(k/48,j/12)]])
    # Extra tailoring follows the same physique warp as the original garments.
    e.v=[tuple(a.warp(a.physique(p,w))) for p,w in zip(e.v,e.weights)];offset=len(g.v);g.v+=e.v;g.weights+=e.weights;g.f += [tuple(i+offset for i in f) for f in e.f];g.uv+=e.uv

DATA={}
def main(name):
    a=Avatar(name);P.reset();bpy.context.scene.render.fps=24
    bones={n:(a.warp(h),a.warp(t),parent) for n,(h,t,parent) in skeleton().items()};rig=armature('npc_rig',bones);mat=P.material('npc_atlas',P.OUT/'npc')
    tint_and_finish(extract(DATA['casual'],'body',a),'body',mat,rig)
    for i,shape in enumerate(['oval','round','angular']):tint_and_finish(extract(DATA['casual'],'face',a,i),'face_'+shape,mat,rig)
    for style in ['crop','curls','ponytail','bob','long','bald','cap']:tint_and_finish(hair(style,a),'hair_'+style,mat,rig)
    for outfit in ['casual','cycling','hoodie','business','sundress','uniform']:
        source='cycling' if outfit in ('cycling','sundress') else 'furman' if outfit=='hoodie' else 'casual';g=extract(DATA[source],'outfit',a)
        if outfit=='sundress':
            for i,coords in enumerate(g.uv):
                if region(coords[0])=='pants':g.uv[i]=[g.uv_at('skin',.5,.5) for _ in coords]
        clothing_extra(g,outfit,a);tint_and_finish(g,'outfit_'+outfit,mat,rig,target=20500)
    animate(rig,a.age)
    selected={'face':'face_round' if a.age=='child' else 'face_angular' if a.age=='elder' else 'face_oval','hair':'hair_bob' if a.sex=='female' else 'hair_bald' if a.age=='elder' else 'hair_crop','outfit':'outfit_casual'}
    report=P.export('npc',name,{'revision':'NPC-c','sex':a.sex,'age':a.age,'body_type':a.kind,'variant_library':True,'visible_components':'body plus exactly one face_*, hair_*, outfit_*; hide all alternatives before display','defaults':selected,'palette_masks':'COLOR_0.R clothing, G skin, B hair; multiply three masked palette tints','animations':['idle','walk','talk','sit','wave'],'double_sided':True},rig=rig,texture_stem='npc_atlas')
    info={'defaults':selected,'face_variants':['face_'+x for x in ['oval','round','angular']],'hair_variants':['hair_'+x for x in ['crop','curls','ponytail','bob','long','bald','cap']],'outfit_variants':['outfit_'+x for x in ['casual','cycling','hoodie','business','sundress','uniform']],'stored_triangles':report['triangles'],'height_m':max(v.co.z for o in bpy.context.scene.objects if o.type=='MESH' for v in o.data.vertices),'skin_palette_srgb':['#F0C4A4','#DDAA82','#B57D55','#8D5B3A','#59351F'],'hair_palette_srgb':['#211810','#56341E','#A57740','#D8C391','#A9A49A'],'tint_shader':'ALBEDO *= mix(vec3(1), outfit_tint, COLOR.r) * mix(vec3(1), skin_tint, COLOR.g) * mix(vec3(1), hair_tint, COLOR.b);'}
    (P.OUT/'npc'/(name+'.json')).write_text(json.dumps(info,indent=2))
    from refresh_npc_sidecars import refresh
    refresh(name)
if __name__=='__main__':
    DATA={outfit:load(outfit) for outfit in ['casual','cycling','furman']}
    for name in sys.argv[sys.argv.index('--')+1:]:main(name)
