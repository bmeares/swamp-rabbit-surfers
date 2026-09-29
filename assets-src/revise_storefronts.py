"""Split signs/awnings directly in GLB bytes, retaining all unrelated vertex records."""
from pathlib import Path
import json,struct,copy,hashlib,fcntl,sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from validate_assets import read_glb,accessor
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/buildings';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence'
def classify(d,b,name):
 node=next(n for n in d['nodes'] if n.get('name')==name);pr=d['meshes'][node['mesh']]['primitives'][0];v=accessor(d,b,pr['attributes']['POSITION']);uv=accessor(d,b,pr['attributes']['TEXCOORD_0']);ix=[x[0] for x in accessor(d,b,pr['indices'])];depth=8 if name.endswith('corner') else 10;groups={'shell':[],'old_sign':[],'awning':[]};sides={}
 for i in range(0,len(ix),3):
  tri=ix[i:i+3];cells={int(uv[k][1]*4)*4+int(uv[k][0]*4) for k in tri}
  if cells=={13}:groups['old_sign']+=tri;continue
  side=next((side for side in ([False,True] if name.endswith('corner') else [False]) if cells<={7,8} and all(2.20<v[k][1]<2.78 and (v[k][0] if side else -v[k][2])>=depth/2+.239 for k in tri) and max(v[k][0] if side else -v[k][2] for k in tri)>depth/2+.34),None)
  if side is not None:
   groups['awning']+=tri
   for k in tri:sides[k]=side
  else:groups['shell']+=tri
 expected=(168 if name.endswith('narrow') else 336)*(2 if name.endswith('corner') else 1)
 assert len(groups['awning'])//3==expected,(name,'awning selection',len(groups['awning'])//3,expected)
 # New kits have blank boards. Older source GLBs may still contain baked letters;
 # exclude those triangles when converting either form to selectable signs.
 return node,pr,v,groups,sides

def revise(path,source=None):
 name=path.stem;d,b=read_glb(source or path)
 if d.get('extras',{}).get('storefront_revision')=='b':return
 original=copy.deepcopy(d);node,pr,v,groups,sides=classify(d,b,name);buf=bytearray(b);w=4 if name.endswith('narrow') else 8;dep=8 if name.endswith('corner') else 10
 def add(rows,kind='VEC3',component=5126,target=34962):
  nonlocal buf
  buf+=b'\0'*((-len(buf))%4);offset=len(buf);fmt='<'+('f' if component==5126 else 'I')*({'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[kind])
  for row in rows:buf.extend(struct.pack(fmt,*row))
  view=len(d['bufferViews']);d['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':len(buf)-offset,'target':target});a={'bufferView':view,'componentType':component,'count':len(rows),'type':kind}
  if kind=='VEC3':a.update(min=[min(r[i] for r in rows) for i in range(3)],max=[max(r[i] for r in rows) for i in range(3)])
  index=len(d['accessors']);d['accessors'].append(a);return index
 pr['indices']=add([(k,) for k in groups['shell']],'SCALAR',5125,34963)
 # Retain every original attribute record; only fabric UVs differ on the new mesh.
 auv=[(.125,.8125)]*len(v);pad=.5/4096
 for k,side in sides.items():
  x,y,z=v[k];u=((z if side else x)+(w-.28)/2)/(w-.28);t=(2.77-y)/.34*.8 if y>2.43 else .8+(2.43-y)/.22*.2
  auv[k]=(pad+max(0,min(1,u))*(.25-2*pad),.75+pad+max(0,min(1,t))*(.125-2*pad))
 ap=copy.deepcopy(pr);ap['indices']=add([(k,) for k in groups['awning']],'SCALAR',5125,34963);ap['attributes']['TEXCOORD_0']=add(auv,'VEC2');ap['attributes'].pop('TANGENT',None);ap['material']=2
 mesh_index=len(d['meshes']);d['meshes'].append({'name':'awning','primitives':[ap]});ni=len(d['nodes']);d['nodes'].append({'name':'awning','mesh':mesh_index});d['scenes'][d.get('scene',0)]['nodes'].append(ni)
 # The existing sign anchor becomes the sign mesh node, preserving its transform.
 sn=next(n for n in d['nodes'] if n.get('name')=='sign');translation=sn.get('translation',[0,0,0]);sv=[];normals=[];suv=[];sidx=[]
 for side in ([False,True] if name.endswith('corner') else [False]):
  start=len(sv)
  for x,h in [(-(w-.46)/2,2.765),((w-.46)/2,2.765),((w-.46)/2,3.215),(-(w-.46)/2,3.215)]:
   world=(dep/2+.302,h,x) if side else (x,h,-dep/2-.302);sv.append(tuple(world[i]-translation[i] for i in range(3)));normals.append((1,0,0) if side else (0,0,-1))
  suv += [(.25-pad,.125-pad),(pad,.125-pad),(pad,pad),(.25-pad,pad)];sidx += [(start,),(start+2,),(start+1,),(start,),(start+3,),(start+2,)]
 sm=len(d['meshes']);d['meshes'].append({'name':'sign','primitives':[{'attributes':{'POSITION':add(sv),'NORMAL':add(normals),'TEXCOORD_0':add(suv,'VEC2')},'indices':add(sidx,'SCALAR',5125,34963),'material':1}]});sn['mesh']=sm
 im=len(d['images']);d['images'] += [{'uri':'storefront_signs_atlas.png'},{'uri':'storefront_signs_atlas_emissive.png'}];tx=len(d['textures']);d['textures'] += [{'source':im,'sampler':0},{'source':im+1,'sampler':0}]
 d['materials'] += [{'name':'storefront_sign_selectable','pbrMetallicRoughness':{'baseColorTexture':{'index':tx},'metallicFactor':0,'roughnessFactor':1},'emissiveTexture':{'index':tx+1},'emissiveFactor':[1,1,1],'extensions':{'KHR_materials_unlit':{}},'doubleSided':True},{'name':'storefront_awning_selectable','pbrMetallicRoughness':{'baseColorTexture':{'index':tx},'metallicFactor':0,'roughnessFactor':.88},'doubleSided':True}]
 d['extensionsUsed']=sorted(set(d.get('extensionsUsed',[])+['KHR_materials_unlit']));d.setdefault('extras',{})['storefront_revision']='b';d['buffers'][0]['byteLength']=len(buf);encoded=json.dumps(d,separators=(',',':')).encode();encoded+=b' '*((-len(encoded))%4);buf+=b'\0'*((-len(buf))%4)
 path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(encoded)+len(buf))+struct.pack('<I4s',len(encoded),b'JSON')+encoded+struct.pack('<I4s',len(buf),b'BIN\0')+buf)
 report_path=E/f'codex-{name}.json';report=json.loads(report_path.read_text());report['sha256']=hashlib.sha256(path.read_bytes()).hexdigest();report['bytes']=path.stat().st_size;report['triangles']=len(groups['shell'])//3+len(groups['awning'])//3+len(sidx)//3
 report['metadata'].update(storefront_revision='b',selectable_meshes=['sign','awning'],sign_atlas='storefront_signs_atlas.json',emission='Original windows/fixtures plus blank selectable sign board; sign marker is now also the sign mesh node.')
 for label,filename in [('sign_atlas','storefront_signs_atlas.png'),('sign_emission','storefront_signs_atlas_emissive.png')]:
  data=(OUT/filename).read_bytes();report['textures'][label]={'file':str((OUT/filename).relative_to(ROOT)),'size':list(struct.unpack('>II',data[16:24])),'sha256':hashlib.sha256(data).hexdigest()}
 report_path.write_text(json.dumps(report,indent=2)+'\n')
 with (ROOT/'assets-src/asset_manifest.json').open('r+') as f:
  fcntl.flock(f,fcntl.LOCK_EX);items=json.load(f);items['buildings/'+name]=report;f.seek(0);f.write(json.dumps(items,indent=2,sort_keys=True)+'\n');f.truncate()
 return report
if __name__=='__main__':
 names=sys.argv[1:]
 if names==['all']:names=[p.stem for p in OUT.glob('storefront_*.glb')]
 for name in names:
  result=revise(OUT/(name+'.glb'));print(name,result['sha256'] if result else 'already b')
