"""Replace rounded outcrops with granite ledges; append independently shaded whitewater."""
from pathlib import Path
import sys,math,random,json,copy,struct,tempfile,hashlib,bpy
import numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from validate_assets import read_glb,accessor
from build_falls_park import DROPS,lip,river_z,river_width
R=P.ROOT;O=P.OUT/'landmarks';E=P.EVIDENCE;path=O/'falls_park.glb';backup=E/'falls_park-before-falls3.glb'
if not backup.exists():
 current,_=read_glb(path);assert current.get('extras',{}).get('falls_revision')!='3','Rebuild the original 2d + 2e baseline before the first falls-3 patch.'
 backup.write_bytes(path.read_bytes())
d,b=read_glb(backup);original=copy.deepcopy(d);buf=bytearray(b);P.reset();rng=random.Random(3831);vs=[];fs=[];uvs=[]
def tile(k,u,v):return ((k%2+.025+.95*u)/2,1-(k//2+.025+.95*(1-v))/2)
def face(ids,coords):fs.append(ids);uvs.append(coords)
LEDGE_LAYERS=[]
def slab(cx,cy,top,wx,wy,thickness,tilt=(0,0),angle=0):
 # Fractured, non-repeating perimeter. Thin sediment-like ledges remain broad,
 # but upstream edges roll smoothly into their tops from water erosion.
 count=16 if max(wx,wy)<2.1 else 20;layers=max(1,math.ceil(thickness/.90));weights=[rng.uniform(.85,1.15) for _ in range(layers)];heights=[thickness*w/sum(weights) for w in weights];ca=math.cos(angle);sa=math.sin(angle);level_top=top
 for layer,h in enumerate(heights):
  assert .19<=h<=1.2,(h,thickness,layers);LEDGE_LAYERS.append(h);phase=rng.uniform(0,math.tau);outline=[]
  for k in range(count):
   a=k*math.tau/count;rad=1+.12*math.sin(a*3+phase)+.075*math.sin(a*7+phase*.7)+.028*math.sin(a*11+phase*1.3);x=math.copysign(abs(math.cos(a))**.70,math.cos(a))*.5*wx*rad;y=math.copysign(abs(math.sin(a))**.70,math.sin(a))*.5*wy*rad;outline.append((x,y))
  rings=[]
  for j in range(5):
   ring=[]
   for k,(x,y) in enumerate(outline):
    upstream=max(0,min(1,-y/(wy*.5)));rounding=min(h*.35,.025+.16*upstream);radius=max(.1,math.hypot(x,y))
    if j==0:inset=-.035*math.sin(k*2.1+phase);dz=-h*(.90+.10*math.sin(k*.9+phase))
    elif j==1:inset=.04*math.sin(k*1.7+phase);dz=-h*.53+.035*math.sin(k*2+phase)
    else:
     theta=(j-2)*math.pi/4;inset=rounding*(1-math.cos(theta));dz=-rounding*(1-math.sin(theta))
    xx=x*(1-inset/radius);yy=y*(1-inset/radius);zz=level_top+dz+xx*tilt[0]+yy*tilt[1]+.022*math.sin(k*1.7+phase);ring.append(len(vs));vs.append((cx+ca*xx-sa*yy,cy+sa*xx+ca*yy,zz))
   rings.append(ring)
   if j:
    for k in range(count):
     kk=(k+1)%count;ids=[rings[j-1][k],rings[j-1][kk],ring[kk],ring[k]];region=1 if layer or j<3 else 3;length=min(.98,math.dist(vs[ring[k]],vs[ring[kk]])/4);v0=(j-1)*h/16;v1=j*h/16;face(ids,[tile(region,u,v) for u,v in [(0,v0),(length,v0),(length,v1),(0,v1)]])
  face(list(reversed(rings[0])),[tile(1,.5,.5)]*count)
  top_region=2 if layer==0 and rng.random()<.25 else 0
  face(rings[-1],[tile(top_region,max(.01,min(.99,.5+x/wx*.8)),max(.01,min(.99,.5+y/wy*.8))) for x,y in outline])
  level_top-=h*.88
# Upper ledges sit immediately behind each lip, leaving the falling sheets in front.
for index,(start,drop,width) in enumerate(DROPS):
 extent=river_width(start)-.2;segments=6
 for j in range(segments):
  x=-extent+(j+.5)*2*extent/segments;ww=2*extent/segments+.22;front=min(lip(x+q*ww,index) for q in [-.5,0,.5])-.14;depth=2.0+rng.uniform(.1,1.0);top=river_z(front-.7,x)-.025;slab(x,front-depth/2,top,ww,depth,drop+.65,(rng.uniform(-.012,.012),rng.uniform(-.008,.008)),rng.uniform(-.015,.015))
# Broad layered bank shelves and several tilted slabs around the stream.
for sign in [-1,1]:
 for j in range(11):
  y=-36+j*4.5;x=sign*(river_width(y)+2.2);top=river_z(y,x)+.50+rng.uniform(-.08,.32);wx=rng.uniform(6,9);wy=rng.uniform(4.8,7.2);slab(x,y,top,wx,wy,rng.uniform(1,1.8),(rng.uniform(-.070,.070),rng.uniform(-.065,.065)),rng.uniform(-.32,.32))
  if j%3==1:slab(x+sign*2,y+.7,top+.35,wx*.7,wy*.70,.65,(sign*.06,.035),rng.uniform(-.25,.25))
 for j in range(15):
  y=rng.uniform(-36,12);x=sign*(river_width(y)+rng.uniform(2,5));slab(x,y,river_z(y,x)+rng.uniform(.3,.8),rng.uniform(.7,2),rng.uniform(.7,1.8),rng.uniform(.25,.55),(rng.uniform(-.16,.16),rng.uniform(-.1,.1)),rng.uniform(-.8,.8))
# A few tilted exposed slabs break the flat reaches and divide the current naturally.
for x,y,wx,wy,tilt in [(-5.8,-24.3,4.1,2.3,(.04,.10)),(3.7,-22.7,3.6,2.8,(-.08,.04)),(-2.3,-18.2,4.0,2.5,(.05,-.10)),(6.5,-12.2,3.3,2.7,(-.08,.09)),(-7.5,-8.0,3.5,2.4,(.04,.12))]:slab(x,y,river_z(y,x)+.26,wx,wy,.8,tilt,rng.uniform(-.45,.45))
rock=P.mesh('granite_ledges',vs,fs,uvs);rock.data.materials.append(P.material('falls_park_granite',O));[setattr(poly,'use_smooth',True) for poly in rock.data.polygons];rock.data.set_sharp_from_angle(angle=math.radians(35));bpy.context.view_layer.objects.active=rock;rock.select_set(True);tri=rock.modifiers.new('Triangulate_for_tangents','TRIANGULATE');bpy.ops.object.modifier_apply(modifier=tri.name)
# Fine sheet grids follow the accepted water profile; slight lift avoids coplanar artifacts.
wvs=[];wfs=[];wuv=[];mist=[]
def waterheight(x,y):return river_z(y,x)+.06+.018*math.sin(x*1.5+y*.9)*math.sin(y*.4)
def grid_sheet(index,xlo,xhi,reach=False):
 start,drop,width=DROPS[index];nx=18 if not reach else 3;ny=30 if not reach else 14;base=len(wvs)
 for j in range(ny+1):
  t=j/ny
  for k in range(nx+1):
   u=k/nx;spread=1 if reach else .96+.15*t+.055*math.sin(t*9+index);x=(xlo+xhi)/2+(xhi-xlo)*(u-.5)*spread+.055*math.sin(t*17+u*8+index);y=lip(x,index)+(-2.7+2.8*t if reach else -.14+(width+.5)*t);z=waterheight(x,y)+(.045 if reach else .075)+(.012 if reach else .028)*math.sin(u*71+t*18);wvs.append((x,y,z))
 for j in range(ny):
  for k in range(nx):
   a=base+j*(nx+1)+k;wfs.append((a,a+1,a+nx+2,a+nx+1));wuv.append([(.008+.484*u,1-v) for u,v in [(k/nx,j/ny),((k+1)/nx,j/ny),((k+1)/nx,(j+1)/ny),(k/nx,(j+1)/ny)]])
for index,(start,drop,width) in enumerate(DROPS):
 extent=river_width(start)-.45
 # Overlapping broad chutes make a broken white curtain, with narrow exposed dark grooves.
 for j in range(6):
  centre=-extent+(j+.5)*2*extent/6;span=2*extent/6*(1.06+.10*math.sin(j*2+index));span*=2/3 if index in [0,2,4] else 1;grid_sheet(index,centre-span/2,centre+span/2)
 for j in range(18):
  centre=-extent+(j+.5)*2*extent/18;half=.035+.045*(.5+.5*math.sin(j*2.4));grid_sheet(index,centre-half,centre+half,True)
 for j in range(12):
  cx=-extent+(j+.5)*2*extent/12;cy=lip(cx,index)+width+.55+.3*math.sin(j*2);rx=1.35+.40*math.sin(j+index)**2;ry=.55+.45*math.sin(j*2.5+index)**2;centre=len(wvs);wvs.append((cx,cy,waterheight(cx,cy)+.085));count=28
  for k in range(count):
   a=k*math.tau/count;r=1+.10*math.sin(k*2+j);x=cx+rx*math.cos(a)*r;y=cy+ry*math.sin(a)*r;wvs.append((x,y,waterheight(x,y)+.085))
  for k in range(count):
   a=k*math.tau/count;aa=(k+1)*math.tau/count;wfs.append((centre,centre+1+k,centre+1+(k+1)%count));wuv.append([(.75,.5),(.75+.245*math.cos(a),.5+.49*math.sin(a)),(.75+.245*math.cos(aa),.5+.49*math.sin(aa))])
 for k in [-1,0,1]:
  x=k*extent*.65;y=lip(x,index)+width+.7;z=waterheight(x,y)+.30;name='mist_'+str(len(mist));o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.location=(x,y,z);o['drop_index']=index;o['flow_godot']='-Z';mist.append({'name':name,'drop_index':index,'position_godot_m':[x,z,-y]})
water=P.mesh('whitewater',wvs,wfs,wuv);water.data.materials.append(P.material('falls_park_whitewater',O,masked=True))
for poly in water.data.polygons:poly.use_smooth=True
with tempfile.TemporaryDirectory(dir=P.SOURCE,prefix='falls3-') as temp:
 temp=Path(temp);bpy.ops.export_scene.gltf(filepath=str(temp/'new.gltf'),export_format='GLTF_SEPARATE',export_yup=True,export_apply=True,export_tangents=True,export_keep_originals=True,export_animations=False,export_extras=True);nd=json.loads((temp/'new.gltf').read_text());nb=(temp/nd['buffers'][0]['uri']).read_bytes()
# Remove only old rounded outcrop triangle references. All other old data stays exact.
terrain=next(n for n in d['nodes'] if n.get('name')=='falls_park_terrain');pr=d['meshes'][terrain['mesh']]['primitives'][0];uv=np.array(accessor(d,b,pr['attributes']['TEXCOORD_0']));idx=np.array(accessor(d,b,pr['indices'])).reshape(-1,3);cell=(uv[:,0]*4).astype(int)+4*(uv[:,1]*4).astype(int);remove=np.all(cell[idx]==15,axis=1);kept=idx[~remove];buf.extend(b'\0'*(-len(buf)%4));offset=len(buf)
for row in kept:buf.extend(struct.pack('<III',*row))
view=len(d['bufferViews']);d['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':len(buf)-offset,'target':34963});pr['indices']=len(d['accessors']);d['accessors'].append({'bufferView':view,'componentType':5125,'count':len(kept)*3,'type':'SCALAR'})
buf.extend(b'\0'*(-len(buf)%4));offset=len(buf);buf.extend(nb);voff=len(d['bufferViews']);aoff=len(d['accessors'])
for v in nd['bufferViews']:q=copy.deepcopy(v);q['buffer']=0;q['byteOffset']=q.get('byteOffset',0)+offset;d['bufferViews'].append(q)
for a in nd['accessors']:q=copy.deepcopy(a);q['bufferView']+=voff;d['accessors'].append(q)
matmap={}
for i,mat in enumerate(nd['materials']):
 stem=mat['name'];assert stem in ['falls_park_granite','falls_park_whitewater'];texoff=len(d['textures']);d['samplers'].append({'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':10497});sampler=len(d['samplers'])-1
 for suffix in ['albedo','normal','orm']:d['images'].append({'uri':stem+'_'+suffix+'.png'});d['textures'].append({'source':len(d['images'])-1,'sampler':sampler})
 material={'name':stem,'pbrMetallicRoughness':{'baseColorTexture':{'index':texoff},'metallicRoughnessTexture':{'index':texoff+2},'metallicFactor':1,'roughnessFactor':1},'normalTexture':{'index':texoff+1},'occlusionTexture':{'index':texoff+2},'doubleSided':stem.endswith('whitewater')}
 if stem.endswith('whitewater'):material.update(alphaMode='MASK',alphaCutoff=.12)
 matmap[i]=len(d['materials']);d['materials'].append(material)
meshoff=len(d['meshes']);nodeoff=len(d['nodes'])
for mesh in nd['meshes']:
 q=copy.deepcopy(mesh)
 for p in q['primitives']:p['attributes']={k:v+aoff for k,v in p['attributes'].items()};p['indices']+=aoff;p['material']=matmap[p['material']]
 d['meshes'].append(q)
for n in nd['nodes']:
 q=copy.deepcopy(n)
 if 'mesh' in q:q['mesh']+=meshoff
 if 'children' in q:q['children']=[i+nodeoff for i in q['children']]
 d['nodes'].append(q)
d['scenes'][d.get('scene',0)]['nodes'] += [i+nodeoff for i in nd['scenes'][nd.get('scene',0)]['nodes']];d.setdefault('extras',{})['falls_revision']='3b';d['buffers'][0]['byteLength']=len(buf);enc=json.dumps(d,separators=(',',':')).encode();enc+=b' '*(-len(enc)%4);buf.extend(b'\0'*(-len(buf)%4));path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(enc)+len(buf))+struct.pack('<I4s',len(enc),b'JSON')+enc+struct.pack('<I4s',len(buf),b'BIN\0')+buf)
assert buf[:len(b)]==b
for key in ['nodes','materials','images']:
 if key=='nodes':assert d[key][:len(original[key])]==original[key]
for n in original['nodes']:
 if n.get('name')=='water' or n.get('name','').endswith(('-col','-colonly')):assert d['meshes'][n['mesh']]==original['meshes'][n['mesh']]
report={'revision':'3b','ledge_layers':len(LEDGE_LAYERS),'ledge_layer_thickness_range_m':[min(LEDGE_LAYERS),max(LEDGE_LAYERS)],'minor_drop_sheet_span_ratio':2/3,'full_main_drop_indices':[1,3],'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'removed_rounded_rock_triangles':int(remove.sum()),'preserved_terrain_triangles':len(kept),'new_nodes':['granite_ledges','whitewater']+[x['name'] for x in mist],'mist':mist,'preservation':'Exact original BIN prefix, all original node transforms/markers, bank/bed/landscape triangles except old black-cell rocks, water primitives/UVs and collider records. Only original terrain index accessor reference changes; new geometry is appended. Original albedo changes only water cell11.','whitewater_contract':'Own RGBA/normal/ORM; MASK cutoff .12, double sided. Atlas U0..0.5=fall sheets/current lines; U0.5..1=pool foam. For sheets GLTF V increases downstream; scroll source UV.y -= speed*TIME. Clamp/wrap within the half-tile. Pool UVs centered on each raft. Runtime mist emitters use mist_N.drop_index,15total.','maps':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in O.glob('falls_park*.png')}};(E/'codex-falls3-build.json').write_text(json.dumps(report,indent=2)+'\n');(O/'falls_park_whitewater.json').write_text(json.dumps({k:report[k] for k in ['revision','whitewater_contract','mist','maps']},indent=2)+'\n');print('FALLS3_BUILD '+json.dumps(report))
