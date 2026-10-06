// Merge the filtered native city by tile; retain native geometry, elevation and materials.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import {Document,NodeIO,Logger} from '@gltf-transform/core';
import {ALL_EXTENSIONS} from '@gltf-transform/extensions';
import {copyToDocument,flatten,join,dedup,prune,meshopt,unpartition} from '@gltf-transform/functions';
import {MeshoptEncoder,MeshoptDecoder} from 'meshoptimizer';
const root=path.resolve(import.meta.dirname,'../..'),out=path.join(root,'web3/public/models');
await MeshoptEncoder.ready;await MeshoptDecoder.ready;
const io=new NodeIO().setLogger(new Logger(Logger.Verbosity.WARN)).registerExtensions(ALL_EXTENSIONS).registerDependencies({'meshopt.encoder':MeshoptEncoder,'meshopt.decoder':MeshoptDecoder});
const data=JSON.parse(fs.readFileSync(path.join(root,'web3/public/data/native_scenery.json')));
const tiles=new Map();for(const b of data.city){const key=b.tile.join('_');if(!tiles.has(key))tiles.set(key,[]);tiles.get(key).push(b);}
const manifest=[];
for(const [key,buildings] of tiles){
 const file=path.join(out,`native_city_${key}.glb`),stamp=file+'.sha256';
 const hash=crypto.createHash('sha256').update(JSON.stringify(buildings)).update(fs.readFileSync(import.meta.filename));
 for(const b of buildings)hash.update(fs.readFileSync(path.join(root,'game',b.lod1.replace('res://',''))));
 const signature=hash.digest('hex');
 if(!fs.existsSync(file)||!fs.existsSync(stamp)||fs.readFileSync(stamp,'utf8')!==signature){
  const doc=new Document(),scene=doc.createScene();
  for(const b of buildings){
   const source=await io.read(path.join(root,'game',b.lod1.replace('res://','')));
   const props=copyToDocument(doc,source,source.getRoot().listScenes());
   for(const s of source.getRoot().listScenes()){
    const copied=props.get(s);
    for(const node of copied.listChildren()){const p=node.getTranslation();node.setTranslation(p.map((v,i)=>v+b.position[i]));scene.addChild(node);}
    copied.dispose();
   }
  }
  for(const m of doc.getRoot().listMaterials())m.setMetallicFactor(0).setRoughnessFactor(.85);
  await doc.transform(flatten(),join(),dedup(),prune(),unpartition(),meshopt({encoder:MeshoptEncoder}));
  await io.write(file,doc);fs.writeFileSync(stamp,signature);
 }
 const [x,z]=key.split('_').map(Number);manifest.push({id:`native_city_${key}`,model:`native_city_${key}`,x:(x+.5)*256,z:(z+.5)*256,h:0,fixed_y:0,world_space:true});
}
fs.writeFileSync(path.join(root,'web3/public/data/native_city_tiles.json'),JSON.stringify(manifest));
console.log('Shared native city tiles',manifest.length);
