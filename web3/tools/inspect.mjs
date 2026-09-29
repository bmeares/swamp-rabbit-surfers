import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
for (const f of process.argv.slice(2)) {
  const d = await io.read(f); const r = d.getRoot();
  let v = 0, t = 0, prims = 0;
  for (const m of r.listMeshes()) for (const p of m.listPrimitives()) { prims++; v += p.getAttribute('POSITION').getCount(); t += (p.getIndices()?.getCount() ?? p.getAttribute('POSITION').getCount()) / 3; }
  const b = d.getRoot().listScenes()[0]; 
  console.log(f.split('/').slice(-2).join('/'), `meshes ${r.listMeshes().length} prims ${prims} verts ${v} tris ${t} nodes ${r.listNodes().length} skins ${r.listSkins().length} mats ${r.listMaterials().length}`);
  console.log('  anims:', r.listAnimations().map(a => a.getName() + ':' + (Math.max(...a.listSamplers().map(s => { const i = s.getInput().getArray(); return i[i.length-1]; })).toFixed(2))).join(' '));
  console.log('  tex:', r.listTextures().map(x => x.getName() + ' ' + x.getMimeType() + ' ' + (x.getImage()?.length / 1024 | 0) + 'KB ' + (x.getSize()||[]).join('x')).join(' | '));
  console.log('  mats:', r.listMaterials().map(m => m.getName() + (m.getBaseColorTexture() ? '[tex]' : '') + (m.getAlphaMode()!=='OPAQUE'?'[' + m.getAlphaMode() + ']':'')).join(' , '));
}
