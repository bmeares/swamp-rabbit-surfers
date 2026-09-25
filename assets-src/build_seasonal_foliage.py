"""Copy exact summer geometry and compact only bare-winter visual primitives."""
from pathlib import Path
import json,struct,copy,hashlib
from validate_assets import read_glb,accessor,validate
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'game/assets/v2/foliage';E=ROOT/'.claude/mailbox/game-v2-unreal/evidence'
SPECIES=['willow_oak','southern_magnolia','loblolly_pine','crepe_myrtle','red_maple','dogwood'];EVERGREEN=['southern_magnolia','loblolly_pine'];AGES=['young','medium','mature'];SEASONS=['spring','summer','fall','winter']
COVER=['grass_cluster_1','grass_cluster_2','grass_cluster_3','wildflowers_black_eyed_susan','wildflowers_coneflower','fern_cluster','kudzu_drape','river_cane']
def write_glb(path,d,b):
 raw=json.dumps(d,separators=(',',':')).encode();raw+=b' '*(-len(raw)%4);b+=b'\0'*(-len(b)%4);d['buffers'][0]['byteLength']=len(b)
 path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(raw)+len(b))+struct.pack('<I4s',len(raw),b'JSON')+raw+struct.pack('<I4s',len(b),b'BIN\0')+b)
def compact(d,b,pr):
 uv=accessor(d,b,pr['attributes']['TEXCOORD_0']);idx=[x[0] for x in accessor(d,b,pr['indices'])]
 # glTF UV origin is top-left. Only opaque bark cells (0,3) and (1,3) survive.
 keep=[i for j in range(0,len(idx),3) if all(int(uv[idx[j+k]][1]*4)==3 and int(uv[idx[j+k]][0]*4) in (0,1) for k in range(3)) for i in idx[j:j+3]]
 used=sorted(set(keep));remap={old:new for new,old in enumerate(used)};assert used
 for semantic,ai in list(pr['attributes'].items()):
  a=copy.deepcopy(d['accessors'][ai]);view=d['bufferViews'][a['bufferView']];dims={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']];size={5120:1,5121:1,5122:2,5123:2,5125:4,5126:4}[a['componentType']]*dims;stride=view.get('byteStride',size);start=view.get('byteOffset',0)+a.get('byteOffset',0)
  raw=b''.join(b[start+i*stride:start+i*stride+size] for i in used);offset=len(b);b+=raw;b+=b'\0'*(-len(b)%4)
  d['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':len(raw),'target':34962});a.update(bufferView=len(d['bufferViews'])-1,byteOffset=0,count=len(used));a.pop('min',None);a.pop('max',None)
  if semantic=='POSITION':
   pos=accessor(d,b,ai);a['min']=[min(pos[i][c] for i in used) for c in range(3)];a['max']=[max(pos[i][c] for i in used) for c in range(3)]
  d['accessors'].append(a);pr['attributes'][semantic]=len(d['accessors'])-1
 raw=struct.pack('<'+'I'*len(keep),*[remap[i] for i in keep]);offset=len(b);b+=raw
 d['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':len(raw),'target':34963});d['accessors'].append({'bufferView':len(d['bufferViews'])-1,'componentType':5125,'count':len(keep),'type':'SCALAR'});pr['indices']=len(d['accessors'])-1
 return b,len(keep)//3

def main():
 modules=[]
 for base in [f'{sp}_{age}'+lod for sp in SPECIES for age in AGES for lod in ['', '_lod1']]+COVER:
  source=OUT/(base+'.glb');original,buf=read_glb(source);sp=next((s for s in SPECIES if base.startswith(s+'_')),None)
  for season in SEASONS:
   low=base.endswith('_lod1');name=base.removesuffix('_lod1')+'_'+season+('_lod1' if low else '');d=copy.deepcopy(original);b=buf;bare=season=='winter' and sp and sp not in EVERGREEN;stem=('dogwood_atlas_' if sp=='dogwood' else 'foliage_atlas_')+season
   for im in d['images']:
    suffix=im['uri'].rsplit('_',1)[-1];im['uri']=stem+'_'+suffix
   d['materials'][0]['name']=stem
   for node in d['nodes']:
    if node.get('name')==base:node['name']=name
   if bare:
    drawpos=[]
    for node in d['nodes']:
     if 'mesh' not in node or node.get('name','').endswith(('-col','-colonly')):continue
     for pr in d['meshes'][node['mesh']]['primitives']:
      b,n=compact(d,b,pr);drawpos.extend(accessor(d,b,pr['attributes']['POSITION']))
    ref=next(n for n in d['nodes'] if n.get('name')=='front_reference');ref['translation']=[0,0,min(v[2] for v in drawpos)]
   d.setdefault('extras',{}).update(season=season,source_geometry=base,winter_bare=bool(bare));d['buffers'][0]['byteLength']=len(b)
   path=OUT/(name+'.glb');write_glb(path,d,b);r=validate(path)
   modules.append({'name':name,'source':base,'season':season,'species':sp,'lod':1 if low else 0,'bare':bool(bare),'geometry_bin_identical':b==buf,'sha256':r['sha256'],'triangles':r['triangles'],'bounds_godot_m':r['bounds_m'],'atlas':stem,'colliders':r['colliders']})
 catalog={'schema_version':1,'lod_pattern':'<species>_<age>_<season>_lod1','neutral_tint_required':True,'modules':modules};(OUT/'seasonal_catalog.json').write_text(json.dumps(catalog,indent=2)+'\n');(E/'codex-seasonal-geometry-check.json').write_text(json.dumps({'status':'PASS','modules':len(modules),'exact_geometry_copies':sum(m['geometry_bin_identical'] for m in modules),'bare_winter_meshes':sum(m['bare'] for m in modules),'colliders':'Inherited unchanged from accepted base; winter removes only visual non-bark triangles'},indent=2)+'\n');print('SEASONAL_GEOMETRY_PASS',len(modules))
if __name__=='__main__':main()
