"""Patch explicit selectable materials and keep reports/sources synchronized."""
from pathlib import Path
import json,struct,hashlib,fcntl,bpy
import pipeline as P
from validate_assets import read_glb

def write_glb(path,d,b):
 d['buffers'][0]['byteLength']=len(b);j=json.dumps(d,separators=(',',':')).encode();j+=b' '*(-len(j)%4);b+=b'\0'*(-len(b)%4);path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(j)+len(b))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(b),b'BIN\0')+b)
def selectable_quad(name,w,h,y,z0,mat,grid,atlas_size,cell=0):
 cols,rows=grid;pad=2/atlas_size[0];pady=2/atlas_size[1];u0=cell%cols/cols+pad;u1=(cell%cols+1)/cols-pad;v0=cell//cols/rows+pady;v1=(cell//cols+1)/rows-pady
 o=P.mesh(name,[(w/2,y,z0),(-w/2,y,z0),(-w/2,y,z0+h),(w/2,y,z0+h)],[(0,1,2,3)],[[(u0,1-v1),(u1,1-v1),(u1,1-v0),(u0,1-v0)]]);o.data.materials.append(mat);return o

def finish(category,name,metadata,stem=None,selectable=None):
 report=P.export(category,name,metadata,texture_stem=stem);path=P.OUT/category/(name+'.glb');d,b=read_glb(path)
 if selectable:
  for node_name,spec in selectable.items():
   atlas=spec['atlas'];index=len(d['images']);d['images'].append({'uri':atlas});tex=len(d['textures']);d['textures'].append({'source':index,'sampler':0});mi=len(d['materials']);m={'name':name+'_'+node_name+'_selectable','pbrMetallicRoughness':{'baseColorTexture':{'index':tex},'roughnessFactor':1,'metallicFactor':0},'doubleSided':True}
   if spec.get('alpha'):m['alphaMode']='BLEND'
   if spec.get('default_hidden'):m['alphaMode']='BLEND';m['pbrMetallicRoughness']['baseColorFactor']=[1,1,1,0]
   d['materials'].append(m);node=next(n for n in d['nodes'] if n.get('name')==node_name)
   for pr in d['meshes'][node['mesh']]['primitives']:pr['material']=mi
   p=path.parent/atlas;data=p.read_bytes();report['textures'][node_name+'_atlas']={'file':str(p.relative_to(P.ROOT)),'size':list(struct.unpack('>II',data[16:24])),'sha256':hashlib.sha256(data).hexdigest()}
  d.setdefault('extras',{})['neighborhood_selectable']=selectable;report['metadata']['selectable_meshes']=selectable;write_glb(path,d,b)
 if metadata.get('auxiliary_textures'):
  d.setdefault('extras',{})['auxiliary_textures']=metadata['auxiliary_textures'];write_glb(path,d,b)
  for key,filename in metadata['auxiliary_textures'].items():
   p=path.parent/filename;data=p.read_bytes();report['textures'][key]={'file':str(p.relative_to(P.ROOT)),'size':list(struct.unpack('>II',data[16:24])),'sha256':hashlib.sha256(data).hexdigest()}
 report.update(sha256=hashlib.sha256(path.read_bytes()).hexdigest(),bytes=path.stat().st_size);(P.EVIDENCE/f'codex-{name}.json').write_text(json.dumps(report,indent=2)+'\n')
 with (P.SOURCE/'asset_manifest.json').open('r+') as f:
  fcntl.flock(f,fcntl.LOCK_EX);m=json.load(f);m[category+'/'+name]=report;f.seek(0);json.dump(m,f,indent=2,sort_keys=True);f.write('\n');f.truncate()
 if selectable:
  P.reset();bpy.ops.import_scene.gltf(filepath=str(path));bpy.ops.wm.save_as_mainfile(filepath=str(P.SOURCE/category/(name+'.blend')))
 return report
