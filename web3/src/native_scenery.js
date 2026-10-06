// Native Godot placements and collision bounds, exported by bake_native_scenery.gd.
import {loadGLB,flatParts} from './models.js';
export class NativeScenery {
 constructor(field,meta){
  this.pending=new Map();this.failures=[];
  const groups=new Map();
  for(const item of meta.native_kits||[]){if(!groups.has(item.id))groups.set(item.id,[]);groups.get(item.id).push(item);}
  const start=meta.start;
  const jobs=[...groups].sort((a,b)=>Math.min(...a[1].map(k=>Math.hypot(k.matrix[12]-start[0],k.matrix[14]-start[1])))-Math.min(...b[1].map(k=>Math.hypot(k.matrix[12]-start[0],k.matrix[14]-start[1]))));
  for(const [id,items] of jobs)this.pending.set(id,items);
  this.ready=Promise.all(Array.from({length:4},async()=>{
   while(jobs.length){const [id,items]=jobs.shift();try{
    const [near,far]=await Promise.all([loadGLB('native_'+id),loadGLB('native_'+id+'_far')]);
    const parts=flatParts(near),farParts=flatParts(far);
    const low=['Basic','Low'].includes(JSON.parse(localStorage.getItem('srs.settings.v1')||'{}').quality);
    field.defineKind('native_'+id,{lods:[{maxD:low?25:65,cap:Math.max(16,items.length),parts,cast:!low},{maxD:low?540:1000,cap:Math.max(16,items.length),parts:farParts,cast:false}]});
    const tiles=new Map();for(const k of items){const key=Math.floor(k.matrix[12]/256)+'_'+Math.floor(k.matrix[14]/256);if(!tiles.has(key))tiles.set(key,[]);tiles.get(key).push(...k.matrix);}
    for(const [tile,mat] of tiles)field.setItems('native_'+id,tile,new Float32Array(mat));
   }catch(error){this.failures.push(id);console.error('Native scenery',id,error);}finally{this.pending.delete(id);}}
  }));
 }
 nearbyReady(x,z){return ![...this.pending.values()].some(items=>items.some(k=>Math.hypot(k.matrix[12]-x,k.matrix[14]-z)<180));}
}
