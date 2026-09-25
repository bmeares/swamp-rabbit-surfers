"""Append discrete lighting fixtures without changing accepted geometry or rigs."""
from pathlib import Path
import math,struct,json,hashlib,copy,fcntl,sys
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from validate_assets import read_glb,accessor,validate
ROOT=Path(__file__).resolve().parents[1];E=ROOT/'.claude/mailbox/game-v2-unreal/evidence';OUT=ROOT/'game/assets/v2'
NAMES=['liberty_bridge','unity_park_bridge','unity_park_bridge_west','unity_park_observation_tower','unity_park_playground','unity_park_splash_pad','greenlink_bus']
def retrofit(name):
 path=next(OUT.rglob(name+'.glb'));backup=E/(name+'-before-emission.glb')
 if not backup.exists():backup.write_bytes(path.read_bytes())
 d,b=read_glb(backup);original=copy.deepcopy(d);buf=bytearray(b);bus=name=='greenlink_bus';used=set()
 for node in d['nodes']:
  if 'mesh' in node and not node.get('name','').endswith(('-col','-colonly')):
   for pr in d['meshes'][node['mesh']]['primitives']:used.update(int(u[0]*4)+4*int(u[1]*4) for u in accessor(d,b,pr['attributes']['TEXCOORD_0']))
 free=sorted(set(range(16))-used);cells=free[:4] if bus else free[:1];colors=[(255,231,197),(255,246,229),(255,29,14),(0,0,0)] if bus else [(255,223,169)]
 # Own maps, with modifications confined to previously unused full cells.
 for suffix in ['albedo','normal','orm']:
  src=path.parent/original['images'][['albedo','normal','orm'].index(suffix)]['uri'];a=np.array(Image.open(src).convert('RGB'));size=a.shape[0];n=size//4
  for cell in cells:
   x=cell%4*n;y=cell//4*n;a[y:y+n,x:x+n]={'albedo':(240,238,222),'normal':(128,128,255),'orm':(255,94,0)}[suffix]
  Image.fromarray(a).save(path.parent/(name+'_'+suffix+'.png'))
 em=np.zeros((size,size,3),np.uint8)
 for cell,color in zip(cells,colors):x=cell%4*n;y=cell//4*n;em[y:y+n,x:x+n]=color
 if bus:
  cell=cells[3];x=cell%4*n;y=cell//4*n;tile=Image.new('RGB',(n,n),(0,0,0));draw=ImageDraw.Draw(tile);font=ImageFont.truetype('/usr/share/fonts/liberation-sans-fonts/LiberationSans-Bold.ttf',int(n*.125));draw.text((n/2,n/2),'GREENLINK',font=font,anchor='mm',fill=(246,207,82));tile=tile.crop((0,int(n*.4),n,int(n*.6))).resize((n,n),Image.Resampling.LANCZOS);em[y:y+n,x:x+n]=np.array(tile)
  ap=path.parent/(name+'_albedo.png');aa=Image.open(ap).convert('RGB');aa.paste(tile,(x,y));aa.save(ap)
 Image.fromarray(em).save(path.parent/(name+'_emissive.png'))
 d['images']=[{'uri':name+'_'+s+'.png'} for s in ['albedo','normal','orm','emissive']];d['textures']=[{'source':i,'sampler':0} for i in range(4)];d['materials'][0].update(name=name,emissiveTexture={'index':3},emissiveFactor=[1,1,1])
 positions=[];normals=[];uv=[];indices=[];anchors=[]
 def add(rows,kind='VEC3',component=5126,target=34962):
  nonlocal buf
  buf+=b'\0'*(-len(buf)%4);offset=len(buf);dims={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[kind];fmt='<'+{5126:'f',5125:'I',5123:'H'}[component]*dims
  for row in rows:buf.extend(struct.pack(fmt,*row))
  vi=len(d['bufferViews']);d['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':len(buf)-offset,'target':target});a={'bufferView':vi,'componentType':component,'count':len(rows),'type':kind}
  if kind=='VEC3':a.update(min=[min(v[i] for v in rows) for i in range(3)],max=[max(v[i] for v in rows) for i in range(3)])
  d['accessors'].append(a);return len(d['accessors'])-1
 def box(center,extent,cell,angle=0):
  # Horizontal rotation with local X=(cos a,0,sin a).
  def rot(v):return (v[0]*math.cos(angle)-v[2]*math.sin(angle),v[1],v[0]*math.sin(angle)+v[2]*math.cos(angle))
  v=[(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]
  for face,norm in [((0,3,2,1),(0,0,-1)),((4,5,6,7),(0,0,1)),((0,4,7,3),(-1,0,0)),((1,2,6,5),(1,0,0)),((0,1,5,4),(0,-1,0)),((3,7,6,2),(0,1,0))]:
   start=len(positions)
   for i in face:
    q=rot(tuple(v[i][k]*extent[k]/2 for k in range(3)));positions.append(tuple(center[k]+q[k] for k in range(3)));normals.append(rot(norm));uv.append(((cell%4+.5)/4,(cell//4+.5)/4))
   indices.extend([(start,),(start+1,),(start+2,),(start,),(start+2,),(start+3,)])
 def mark(key,p):anchors.append({'name':key,'translation':list(p)})
 warm=cells[0]
 if name=='liberty_bridge':
  for i in range(23):
   t=-.55+i*1.1/22
   for side in [-1,1]:
    r=90+side*1.80;p=(r*math.sin(t),1.07,90-r*math.cos(t));box(p,(.42,.065,.085),3,t);lens=(p[0],p[1]-.038,p[2]);box(lens,(.34,.018,.058),warm,t)
    if i%3==0:mark('deck_light_'+str(i)+'_'+str(side),(p[0],.98,p[2]))
 elif name in ['unity_park_bridge','unity_park_bridge_west']:
  length=34 if name.endswith('west') else 51;nlights=9 if name.endswith('west') else 13
  for i in range(nlights):
   x=-length/2+1+i*(length-2)/(nlights-1);y=-.35*(x/(length/2))**2+1.19
   for side in [-1,1]:
    box((x,y,side*2.025),(.40,.06,.11),3);box((x,y-.035,side*2.025),(.32,.016,.075),warm)
    if i%2==0:mark('deck_light_'+str(i)+'_'+str(side),(x,y-.12,side*1.92))
 elif name=='unity_park_observation_tower':
  for j,y in enumerate([35.9,36.8,37.7]):
   radius=3.70+.40*math.sin(math.pi*y/38.1);twist=y/38.1*math.pi*.6
   for k in range(6):
    a=k*math.pi/3+twist;bb=a+math.pi/3;p=np.array([radius*math.cos(a),y,-radius*math.sin(a)]);q=np.array([radius*math.cos(bb),y,-radius*math.sin(bb)]);delta=q-p;length=float(np.linalg.norm(delta));angle=math.atan2(delta[2],delta[0]);box(tuple((p+q)/2),(length-.12,.055,.085),warm,angle)
    if j==1:mark('crown_light_'+str(k),tuple((p+q)/2))
 elif name in ['unity_park_playground','unity_park_splash_pad']:
  radius=10.4 if name.endswith('splash_pad') else 0
  points=[(radius*math.cos(i*math.tau/8),radius*math.sin(i*math.tau/8)) for i in range(8)] if radius else [(-16,-11),(-8,-12),(0,-12),(8,-12),(16,-11),(-16,11),(0,12),(16,11)]
  for i,(x,z) in enumerate(points):
   box((x,.035,z),(.25,.07,.25),3);box((x,.40,z),(.12,.70,.12),3);box((x,.77,z),(.18,.16,.18),warm);box((x,.865,z),(.24,.04,.24),3);mark('path_light_'+str(i),(x,.77,z))
 elif bus:
  # Tiny lens overlays keep the original white/red trim and rig byte-identical.
  for side in [-1,1]:
   box((side*.93,1,-6.052),(.27,.145,.014),cells[1]);box((side*1.068,1.04,6.045),(.105,.31,.012),cells[2]);mark('headlight_'+str(side),(side*.93,1,-6.065));mark('taillight_'+str(side),(side*1.068,1.04,6.055))
  # A single opaque destination panel overlays the accepted raised text without
  # duplicating hundreds of glyph triangles or emitting unrelated gold trim.
  start=len(positions);cell=cells[3]
  for x,y,u,v in [(-1.08,2.605,1,1),(1.08,2.605,0,1),(1.08,2.88,0,0),(-1.08,2.88,1,0)]:
   positions.append((x,y,-6.10));normals.append((0,0,-1));uv.append(((cell%4+.01+.98*u)/4,(cell//4+.01+.98*v)/4))
  indices.extend([(start,),(start+2,),(start+1,),(start,),(start+3,),(start+2,)])
  for z in [-4,-1,2,4]:box((0,2.69,z),(.07,.025,1.25),warm);mark('interior_light_'+str(z),(0,2.62,z))
 assert positions
 attrs={'POSITION':add(positions),'NORMAL':add(normals),'TEXCOORD_0':add(uv,'VEC2')}
 if bus:
  chassis=next(i for i,n in enumerate(d['nodes']) if n.get('name')=='chassis');joint=d['skins'][0]['joints'].index(chassis);attrs.update(JOINTS_0=add([(joint,0,0,0)]*len(positions),'VEC4',5123),WEIGHTS_0=add([(1,0,0,0)]*len(positions),'VEC4'))
 mesh=len(d['meshes']);d['meshes'].append({'name':'lighting_fixtures','primitives':[{'attributes':attrs,'indices':add(indices,'SCALAR',5125,34963),'material':0}]});node={'name':'lighting_fixtures','mesh':mesh}
 if bus:node['skin']=0
 ni=len(d['nodes']);d['nodes'].append(node);d['scenes'][d.get('scene',0)]['nodes'].append(ni)
 for a in anchors:
  ni=len(d['nodes']);d['nodes'].append(a)
  if bus:
   # Chassis local bind is identity, so these follow any root chassis animation.
   d['nodes'][chassis].setdefault('children',[]).append(ni)
  else:d['scenes'][d.get('scene',0)]['nodes'].append(ni)
 d.setdefault('extras',{})['emissive_revision']='a';d['buffers'][0]['byteLength']=len(buf);encoded=json.dumps(d,separators=(',',':')).encode();encoded+=b' '*(-len(encoded)%4);buf+=b'\0'*(-len(buf)%4)
 path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(encoded)+len(buf))+struct.pack('<I4s',len(encoded),b'JSON')+encoded+struct.pack('<I4s',len(buf),b'BIN\0')+buf)
 check=validate(path);rp=E/f'codex-{name}.json';report=json.loads(rp.read_text());report.update(sha256=check['sha256'],bytes=path.stat().st_size,triangles=check['triangles']);report['metadata'].update(emissive_revision='a',lighting_fixture_triangles=len(indices)//3,light_markers=len(anchors),preservation='Original geometry, collision, rig and animation accessors unchanged; added fixtures/anchors only.',emission_cells=cells)
 report['textures']={s:{'file':str((path.parent/(name+'_'+s+'.png')).relative_to(ROOT)),'size':[size,size],'sha256':hashlib.sha256((path.parent/(name+'_'+s+'.png')).read_bytes()).hexdigest()} for s in ['albedo','normal','orm','emissive']};rp.write_text(json.dumps(report,indent=2)+'\n')
 with (ROOT/'assets-src/asset_manifest.json').open('r+') as f:
  fcntl.flock(f,fcntl.LOCK_EX);items=json.load(f);items[path.parent.name+'/'+name]=report;f.seek(0);f.write(json.dumps(items,indent=2,sort_keys=True)+'\n');f.truncate()
 return {'name':name,'sha256':check['sha256'],'triangles':check['triangles'],'added_triangles':len(indices)//3,'light_markers':len(anchors),'unused_cells':cells}
if __name__=='__main__':
 reports=[retrofit(n) for n in (sys.argv[1:] or NAMES)];(E/'codex-emissive-retrofit-report.json').write_text(json.dumps(reports,indent=2)+'\n');print(json.dumps(reports))
