import { NodeIO } from '@gltf-transform/core';
const io=new NodeIO();for(const f of process.argv.slice(2)){const d=await io.read(f);console.log(f);for(const n of d.getRoot().listNodes())console.log(' ',n.getName(),n.getTranslation().map(x=>+x.toFixed(2)).join(','),n.getMesh()?'MESH':'',n.getSkin()?'SKIN':'')}
