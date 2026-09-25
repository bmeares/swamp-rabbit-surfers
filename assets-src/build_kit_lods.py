"""Simplify only visual shells; append replacement buffers to exact accepted GLBs."""
from pathlib import Path
import sys,json,struct,copy,tempfile,hashlib,fcntl,bpy
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from validate_assets import read_glb,accessor
args=sys.argv[sys.argv.index('--')+1:];kind=args[0];only=set(args[1:]);catalog=P.OUT/'landmarks'/'life_catalog.json' if kind=='trail' else P.OUT/'props'/'street_prop_catalog.json' if kind=='prop' else P.OUT/'buildings'/f'{kind}_catalog.json';cat=json.loads(catalog.read_text());reports=[]
def count(d,b,mesh):return sum(len(accessor(d,b,p['indices']))//3 for p in mesh['primitives'])
for item in cat['modules']:
 if only and item['name'] not in only:continue
 name=item['name'];path=P.ROOT/item['path'];d,b=read_glb(path);original=copy.deepcopy(d);P.reset();bpy.ops.import_scene.gltf(filepath=str(path))
 fixed={n['mesh'] for n in d['nodes'] if 'mesh' in n and (n.get('name','').endswith(('-col','-colonly')) or n.get('name') in ['sign','awning'] or n.get('name') in d.get('extras',{}).get('neighborhood_selectable',{}) or n.get('name','').startswith('door_'))};visual={n['mesh'] for n in d['nodes'] if 'mesh' in n and not n.get('name','').endswith(('-col','-colonly'))};targets=visual-fixed
 target=1000 if kind=='prop' else 2000 if kind=='house' else (4000 if name.startswith('mill_main') else 3000 if name.startswith('mill_wing') else 2500 if name=='mill_tower' else 1500) if kind=='mill' else (3000 if item.get('total_floors',2)==2 else 4000 if item.get('total_floors',2)==3 else 5000)
 target=item.get('metadata',{}).get('lod1_target_triangles',target)
 kept=sum(count(d,b,d['meshes'][i]) for i in visual&fixed);oldtotal=sum(count(d,b,d['meshes'][i]) for i in visual);ratio=max(.01,(target-kept)/(oldtotal-kept));selected=[]
 for n in d['nodes']:
  if n.get('mesh') not in targets:continue
  o=bpy.data.objects[n['name']]
  if name in ['mill_water_tower','mill_smokestack','porch_swing']:
   from kit_lod_shapes import water_tower,smokestack,porch_swing
   mat=o.data.materials[0];bpy.data.objects.remove(o,do_unlink=True);o=({'mill_water_tower':water_tower,'mill_smokestack':smokestack,'porch_swing':porch_swing}[name])(n['name'],mat);selected.append(o);continue
  bpy.ops.object.select_all(action='DESELECT');bpy.context.view_layer.objects.active=o;o.select_set(True);protected=None
  if name=='mill_smokestack' or name.startswith('church_'):
   bpy.context.tool_settings.mesh_select_mode=(False,False,True)
   for v in o.data.vertices:v.select=False
   for e in o.data.edges:e.select=False
   threshold=27.9 if name=='mill_smokestack' else max(v.co.z for v in o.data.vertices)-1.3
   for poly in o.data.polygons:poly.select=any(o.data.vertices[v].co.z>threshold for v in poly.vertices)
   before=set(bpy.context.scene.objects);bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.separate(type='SELECTED');bpy.ops.object.mode_set(mode='OBJECT');protected=next(iter(set(bpy.context.scene.objects)-before));protected.data.calc_loop_triangles();cap=len(protected.data.loop_triangles);ratio=max(.01,(target-kept-cap)/(oldtotal-kept-cap));bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
  mod=o.modifiers.new('LOD1_preserve_silhouette','DECIMATE');mod.ratio=ratio;mod.use_collapse_triangulate=True;mod.delimit={'UV','MATERIAL'};bpy.ops.object.modifier_apply(modifier=mod.name)
  if protected:
   protected.select_set(True);o.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.join()
  selected.append(o)
 bpy.ops.object.select_all(action='DESELECT')
 for o in selected:o.select_set(True)
 with tempfile.TemporaryDirectory(dir=P.SOURCE,prefix='kitlod-') as temp:
  temp=Path(temp);bpy.ops.export_scene.gltf(filepath=str(temp/'lod.gltf'),export_format='GLTF_SEPARATE',use_selection=True,export_yup=True,export_apply=True,export_tangents=True,export_keep_originals=True,export_animations=False,export_extras=True);nd=json.loads((temp/'lod.gltf').read_text());nb=(temp/nd['buffers'][0]['uri']).read_bytes()
 offset=(len(b)+3)//4*4;buf=b+b'\0'*(offset-len(b))+nb;viewoff=len(d['bufferViews']);aoff=len(d['accessors'])
 for view in nd['bufferViews']:q=copy.deepcopy(view);q['byteOffset']=q.get('byteOffset',0)+offset;q['buffer']=0;d['bufferViews'].append(q)
 for a in nd['accessors']:q=copy.deepcopy(a);q['bufferView']+=viewoff;d['accessors'].append(q)
 matmap={i:next(j for j,m in enumerate(d['materials']) if m.get('name')==mat.get('name')) for i,mat in enumerate(nd.get('materials',[]))}
 for n in nd['nodes']:
  if 'mesh' not in n:continue
  oldnode=next(x for x in d['nodes'] if x.get('name')==n.get('name'));assert oldnode['mesh'] in targets
  newmesh=copy.deepcopy(nd['meshes'][n['mesh']])
  for pr in newmesh['primitives']:pr['attributes']={k:v+aoff for k,v in pr['attributes'].items()};pr['indices']+=aoff;pr['material']=matmap[pr.get('material',0)]
  d['meshes'][oldnode['mesh']]=newmesh
 d['buffers']=[{'byteLength':len(buf)}];enc=json.dumps(d,separators=(',',':')).encode();enc+=b' '*(-len(enc)%4);buf+=b'\0'*(-len(buf)%4);lod=path.with_stem(name+'_lod1');lod.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(enc)+len(buf))+struct.pack('<I4s',len(enc),b'JSON')+enc+struct.pack('<I4s',len(buf),b'BIN\0')+buf)
 tris=sum(count(d,buf,d['meshes'][i]) for i in visual);assert tris<=target*1.25,(name,tris,target)
 def bounds(doc,bb):
  pts=[v for i in visual for p in doc['meshes'][i]['primitives'] for v in accessor(doc,bb,p['attributes']['POSITION'])];return [[min(v[j] for v in pts) for j in range(3)],[max(v[j] for v in pts) for j in range(3)]]
 oldbounds=bounds(original,b);newbounds=bounds(d,buf);delta=max(abs(oldbounds[i][j]-newbounds[i][j]) for i in range(2) for j in range(3));assert delta<.12,(name,delta)
 assert d['nodes']==original['nodes'] and buf[:len(b)]==b
 for i in fixed:assert d['meshes'][i]==original['meshes'][i]
 report={'name':name,'lod1':str(lod.relative_to(P.ROOT)),'sha256':hashlib.sha256(lod.read_bytes()).hexdigest(),'triangles':tris,'lod0_triangles':oldtotal,'target_triangles':target,'maximum_bounds_delta_m':delta,'visual_bounds_godot_m':newbounds,'preservation':'Original BIN prefix, nodes/transforms/markers, collision primitives, materials and images exact; storefront sign/awning primitives and UVs exact. Only visual shell mesh primitive references replaced.'};reports.append(report);item['lod1']={'path':report['lod1'],'sha256':report['sha256'],'triangles':tris,'visual_bounds_godot_m':newbounds};print('LOD_REPORT '+json.dumps(report),flush=True)
 # Saved sources represent the final delivered GLB hierarchy, including preserved colliders.
 P.reset();bpy.ops.import_scene.gltf(filepath=str(lod));bpy.ops.wm.save_as_mainfile(filepath=str(P.SOURCE/path.parent.name/(name+'_lod1.blend')))
cat['lod1_note']='Static shell simplification; same pivots and marker/collider records. Engine may use LOD0 colliders. Storefront sign and awning geometry/material/UVs remain exact.';catalog.write_text(json.dumps(cat,indent=2)+'\n');(P.EVIDENCE/f'codex-{kind}-lod1-{"selected-" if only else ""}build.json').write_text(json.dumps(reports,indent=2)+'\n')
