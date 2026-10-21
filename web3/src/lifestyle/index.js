import * as THREE from 'three';
import {poseSit,resetPose} from '../interact/rigpose.js';
import catalog from '../../../game/data/lifestyle.json' with {type:'json'};
import {profile,buyHome,furnish,beatScore,placementClear} from './rules.js';
import {loadGLB} from '../models.js';
import {toast} from '../story/util.js';
const Y=5000;
const clamp=(v,a,b)=>Math.max(a,Math.min(b,v));
export class Lifestyle {
 constructor(S) {
  this.S=S; this.data=catalog; this.inside=false; this.current=null; this.hidden=new Map(); this.concert=null; this.reading=false;
  this.el=document.createElement('div');this.el.className='life-overlay hidden';document.getElementById('ui').append(this.el);
  const originalModeInput=S.player.modeInput.bind(S.player); S.player.modeInput=(...args)=>{if(!this.inside)originalModeInput(...args);};
  const w=S.world; this.original={ground:w.groundAt.bind(w),collide:w.collide.bind(w),inside:w.inside.bind(w)};
  w.groundAt=(x,z,y)=>this.inside?Y:this.original.ground(x,z,y);
  w.collide=(x,z,r,y,out)=>{if(!this.inside)return this.original.collide(x,z,r,y,out);out[0]=clamp(x,-5.8+r,5.8-r);out[1]=clamp(z,-4.8+r,4.8-r);
    const blockers=this.current?.kind==='cafe'?[{x:0,z:-3,w:7,d:1.1},...[-3,0,3].map(x=>({x,z:0,w:1.3,d:1.3}))]:[];
    for(const f of this.state.rooms[this.current?.id]?.furniture||[]){const it=catalog.furniture.find(it=>it.id===f.item);if(it&&it.id!=='rug')blockers.push({...f,w:it.size[0],d:it.size[2]});}
    for(const b of blockers){const angle=b.rotation||0,c=Math.cos(angle),s=Math.sin(angle),dx=out[0]-b.x,dz=out[1]-b.z;
      let lx=c*dx+s*dz,lz=-s*dx+c*dz;const hw=b.w/2+r,hd=b.d/2+r;
      if(Math.abs(lx)>=hw||Math.abs(lz)>=hd)continue;
      if(hw-Math.abs(lx)<hd-Math.abs(lz))lx=Math.sign(lx||1)*hw;else lz=Math.sign(lz||1)*hd;
      out[0]=b.x+c*lx-s*lz;out[1]=b.z+s*lx+c*lz;}
    return out;};
  w.inside=(x,z,y)=>this.inside?(Math.abs(x)>5.8||Math.abs(z)>4.8):this.original.inside(x,z,y);
  S.ui.menus.addSetting({tab:'Game',type:'action',label:'Actions',where:'pause',fn:()=>{S.ui.resume();this.activityMenu();}});
  S.ui.menus.addSetting({tab:'Game',type:'action',label:'Homes & venues',where:'pause',fn:()=>{S.ui.resume();this.guide();}});
  addEventListener('keydown',e=>{if(e.code==='Escape'&&!this.el.classList.contains('hidden')){e.preventDefault();e.stopImmediatePropagation();this.concert=null;this.track?.pause();this.close();}},true);
  const oldTitle=S.ui.toTitle;S.ui.toTitle=()=>{if(this.inside)this.leave();oldTitle();};
 }
 get state(){return profile(this.S.save.mod('lifestyle'));}
 commit(){this.S.save.patch({});this.S.save.flush();}
 scan(p){
  if(this.inside)return {kind:'lifestyle',text:`${this.current.name} · Room actions`};
  for(const id of this.S.quests.active()){
   const sp=this.S.quests.step(id),at=this.S.data.place(sp.place);
   if(['service','concert'].includes(sp.type)&&at&&Math.hypot(at.x-p.pos.x,at.z-p.pos.z)<9)return {kind:'lifestyle',quest:id,text:sp.label};
  }
  if(p.mode!=='walk')return null;
  const v=[...catalog.homes,...catalog.venues].find(v=>Math.hypot(v.x-p.pos.x,v.z-p.pos.z)<5);
  return v?{kind:'lifestyle',venue:v,text:'Enter '+v.name}:null;
 }
 act(t){if(t.quest)return this.civic(t.quest);if(this.inside)return this.actions();const v=t.venue;if(v.kind==='home'&&!this.state.owned.includes(v.id)){this.panel(v.name,`A place to call home · ${v.price} Rabbit Bucks`);this.button('Tour this house',()=>this.enter(v));this.button('Buy this house',()=>this.buy(v));this.button('Back',()=>this.close());}else this.enter(v);}
 civic(id){const sp=this.S.quests.step(id);if(id==='q_mary_parade'&&this.S.st.quests[id].step>0&&this.float&&this.float.position.distanceTo(this.S.player.pos)>20)return toast('Ride with the Bike Walk Greenville float. Wait for it at this stop.');if(sp.type==='concert')return this.startStoryConcert(id);
  if(this.S.player.mode!==sp.mode&&!(sp.mode==='bike'&&['ebike','cargo_bike'].includes(this.S.player.mode)))return toast('Switch to '+sp.mode+' first.');
  this.panel(sp.label,sp.question);sp.choices.forEach((text,i)=>this.button(text,()=>{if(i===sp.correct){this.S.quests.advance(id);this.close();}else toast('Think about the people using this space. Try again.');}));this.button('Come back later',()=>this.close());
 }
 store(){this.panel('Reedy Rides',`${this.S.save.bucks()} Rabbit Bucks · Buy furniture from Interior design at home.`);for(const it of catalog.store){const owned=this.S.save.data.progress.owned.includes(it.id);this.button(`${owned?'Owned ·':'Buy ·'} ${it.name}${owned?'':` · ${it.price} RB`}`,()=>{
  if(!owned){if(this.S.save.bucks()<it.price)return toast('Not enough Rabbit Bucks.');this.S.save.addBucks(-it.price);this.S.save.data.progress.owned.push(it.id);}
  if(it.kind!=='vehicle'){const wardrobe=this.S.ui.wardrobe;const look=this.S.save.data.appearance ||= {};look[it.kind]=it.value;if(wardrobe){wardrobe.look={...wardrobe.look,...look};wardrobe.setSig();wardrobe.persist();}window.dispatchEvent(new CustomEvent('srs:appearance',{detail:{look}}));}
  this.commit();this.store();});}this.button('Back',()=>this.actions());}
 startStoryConcert(id){this.panel('Greenville · Steve Eager','Fall for Greenville: sing when the cue turns gold. Hit at least half of 60 cues.');this.rhythm=document.createElement('p');this.card.append(this.rhythm);this.button('Sing ♪',()=>this.sing());this.button('Cancel rehearsal',()=>{this.track?.pause();this.concert=null;this.close();});
  this.track ||= this.S.audio ? this.S.audio.music(this.S.BASE+'audio/greenville.mp3') : new Audio(this.S.BASE+'audio/greenville.mp3');this.track.currentTime=0;this.track.play().catch(()=>toast('Tap Sing to enable audio.'));this.concert={time:0,hits:[],quest:id};
  if(!this.stage){const at=this.S.data.place('story:festival_stage');this.stage=new THREE.Group();this.stage.position.set(at.x,this.S.groundAt(at.x,at.z),at.z);this.S.scene.add(this.stage);const old=this.room;this.room=this.stage;this.box(0,.12,0,8,.24,5,'#453b32');for(const x of [-3.5,3.5])this.box(x,.6,-1.5,.6,1.2,.5,'#24282d');this.room=old;}
 }
 panel(title,detail=''){
  this.el.replaceChildren();const card=document.createElement('section');card.className='life-card';this.el.append(card);this.card=card;
  const h=document.createElement('h2');h.textContent=title;card.append(h);
  if(detail){const p=document.createElement('p');p.textContent=detail;card.append(p);}
  this.el.classList.remove('hidden');this.S.player.parked=true;this.S.ui.overlay={key:'lifestyle',close:()=>this.close()};
 }
 button(label,fn){const b=document.createElement('button');b.type='button';b.className='btn';b.textContent=label;b.addEventListener('click',fn);this.card.append(b);return b;}
 close(){if(this.reading)resetPose(this.S.player);this.el.classList.add('hidden');if(['lifestyle','reading'].includes(this.S.ui.overlay?.key))this.S.ui.overlay=null;this.S.player.parked=false;this.reading=false;this.S.input.edges.clear();}
 buy(v){const result=buyHome(this.state,v,this.S.save.bucks());if(!result.ok){toast(result.reason);return;}this.S.save.addBucks(-v.price);this.commit();if(this.inside)this.actions();else this.enter(v);toast('Welcome home! F to decorate.');}
 box(x,y,z,w,h,d,color){const mesh=new THREE.Mesh(new THREE.BoxGeometry(w,h,d),new THREE.MeshStandardMaterial({color,roughness:0.8}));mesh.position.set(x,y,z);mesh.castShadow=mesh.receiveShadow=true;this.room.add(mesh);return mesh;}
 enter(v){
  this.close();const S=this.S,p=S.player;
  if(!this.inside){this.outside={...p.sim};for(const child of S.scene.children){if(child===p.group||child.isLight)continue;this.hidden.set(child,child.visible);child.visible=false;}}
  if(this.room)this.disposeRoom();
  this.inside=true;this.current=v;this.room=new THREE.Group();this.room.position.y=Y;S.scene.add(this.room);
  this.box(0,-0.12,0,12,0.24,10,'#ad8b63');
  for(const [x,z] of [[-6,0],[6,0],[0,-5],[0,5]]){const m=this.box(x,1.6,z,x?0.2:12,3.2,x?10:0.2,'#e7dcc8');if(z===-5)this.wall=m;}
  this.box(-5.85,1.8,-1.5,0.04,1.5,2.4,'#9cbfcd');
  for(let i=-5;i<=5;i++)this.box(i,0.006,0,0.018,0.012,10,'#806142');
  this.box(0,0.12,-4.85,12,0.15,0.06,'#f4eee3');
  const light=new THREE.PointLight('#ffe6c6',25,16);light.position.set(0,2.8,0);this.room.add(light);
  if(v.kind==='cafe'){this.box(0,0.55,-3,7,1.1,1.1,'#7c583e');for(const x of [-3,0,3])this.box(x,0.7,0,1.3,0.08,1.3,'#95714d');}
  else if(v.kind==='concert'){this.box(0,0.18,-3,9,0.36,3,'#43352e');this.box(0,1.05,-2.5,0.04,1.7,0.04,'#202024');for(const x of [-4,-2,0,2,4])for(const z of [1,2.4,3.8])this.box(x,0.45,z,0.7,0.9,0.7,'#713749');}
  else this.rebuild();
  p.obst?.begin?.();p.setMode('walk');Object.assign(p.sim,{x:0,y:Y,z:2.8,vx:0,vy:0,vz:0,speed:0,onFloor:true});p.syncPos();p.applyTransform();p.parked=false;
  if(window.__srs?.fcam)window.__srs.fcam.snap();toast(`${v.name} · F for room actions`);
 }
 disposeRoom(){this.room.traverse(o=>{for(let p=o;p&&p!==this.room;p=p.parent)if(p.userData.authored)return;o.geometry?.dispose();if(o.material)(Array.isArray(o.material)?o.material:[o.material]).forEach(m=>m.dispose());});this.room.removeFromParent();}
 leave(){this.concert=null;this.close();this.inside=false;this.disposeRoom();this.room=null;for(const [child,visible] of this.hidden)child.visible=visible;this.hidden.clear();const p=this.S.player;Object.assign(p.sim,this.outside);p.syncPos();p.applyTransform();p.parked=false;window.__srs?.fcam.snap();this.commit();toast('Back outside.');}
 actions(){const v=this.current;this.panel(v.name,this.state.owned.includes(v.id)?'Your home':'Look around');if(v.kind==='home'){if(this.state.owned.includes(v.id))this.button('Interior design',()=>this.decorate());else this.button(`Buy · ${v.price} Rabbit Bucks`,()=>this.buy(v));}else if(v.kind==='cafe'){this.button('Talk to the barista',()=>{this.panel('Your barista',`Welcome to ${v.name}! Coffee and a pastry? Take a seat and enjoy the neighborhood.`);this.button('Order',()=>this.actions());});for(const k of ['coffee','pastry'])this.button(`${catalog[k].item} · ${catalog[k].price} Rabbit Bucks`,()=>this.order(catalog[k]));}else if(v.kind==='store')this.button('Vehicles & accessories',()=>this.store());else if(v.kind==='concert')this.button('Sing a concert',()=>this.startConcert());this.button('Actions',()=>this.activityMenu());this.button('Walk around',()=>this.close());this.button('Leave building',()=>this.leave());}
 rebuild(){for(const o of [...this.room.children])if(o.userData.furniture){if(!o.userData.authored){o.geometry?.dispose();o.material?.dispose();}o.removeFromParent();}const r=this.state.rooms[this.current.id]||{palette:0,furniture:[]};this.wall.material.color.set(catalog.palettes[r.palette%catalog.palettes.length]);for(const f of r.furniture){const it=catalog.furniture.find(it=>it.id===f.item);if(!it)continue;const m=this.box(f.x,it.size[1]/2,f.z,...it.size,it.color);m.rotation.y=f.rotation||0;m.userData.furniture=true;
    const targetRoom=this.room;
    loadGLB('interior_'+it.id).then(g=>{
      if(this.room!==targetRoom||!m.parent)return;
      const model=g.scene.clone(true);model.position.set(f.x,0,f.z);model.rotation.y=f.rotation||0;
      model.userData.furniture=true;model.userData.authored=true;
      model.traverse(o=>{if(o.isMesh)o.castShadow=o.receiveShadow=true;});
      m.removeFromParent();m.geometry.dispose();m.material.dispose();targetRoom.add(model);
    }).catch(()=>{});}}
 decorate(){this.panel('Interior design','Place items near where you stand. Up to 30 pieces per home.');this.button('Paint walls',()=>{const r=this.state.rooms[this.current.id];r.palette=(r.palette+1)%catalog.palettes.length;this.commit();this.rebuild();});for(const it of catalog.furniture)this.button(`${it.name} · ${it.price} Rabbit Bucks`,()=>{const p=this.S.player;const result=furnish(this.state,this.current.id,it,this.S.save.bucks(),p.pos.x,p.pos.z-1.5,0,catalog.furniture);if(!result.ok)return toast('Check your Rabbit Bucks, room limit, and clearance from walls and furniture.');this.S.save.addBucks(-it.price);this.commit();this.rebuild();});this.button('Rotate last item',()=>{const r=this.state.rooms[this.current.id];if(r.furniture.length){const f=r.furniture.at(-1),it=catalog.furniture.find(it=>it.id===f.item),rotation=(f.rotation||0)+Math.PI/2;if(!placementClear(r,it,f.x,f.z,rotation,catalog.furniture,r.furniture.length-1))return toast('Leave clearance from walls and furniture.');f.rotation=rotation;}this.commit();this.rebuild();});this.button('Remove last item (refund)',()=>{const f=this.state.rooms[this.current.id].furniture.pop();if(f){const it=catalog.furniture.find(it=>it.id===f.item);this.S.save.addBucks(it.price);this.commit();this.rebuild();}});this.button('Back',()=>this.actions());}
 order(it){if(this.S.save.bucks()<it.price)return toast('Not enough Rabbit Bucks.');this.S.save.addBucks(-it.price);const s=this.S.player.sim;if(it.buff.stat==='speed')s.speedMult=1+it.buff.amount/100;else s.stamina=Math.min(1,s.stamina+it.buff.amount/100);this.S.eat.buff={until:180,stat:it.buff.stat,item:it.item,rid:'old_europe',doubleRegen:it.buff.stat!=='speed'};this.S.quests.event('eat_at','old_europe');this.S.minigames.notifyPurchase('old_europe',it.item);this.commit();this.close();toast(it.item+' · enjoy!');}
 activityMenu(){this.panel('Actions','Enjoy a quiet moment. Use Stop to return to your adventure.');this.button('Read a book',()=>this.readBook());this.button('Close',()=>this.close());}
 readBook(){this.close();this.reading=true;this.S.player.parked=true;this.S.ui.overlay={key:'reading',close:()=>this.close()};toast('Reading · press Escape to stop');}

 guide(){this.panel('Homes & venues','Find these destinations using the map.');for(const v of [...catalog.homes,...catalog.venues])this.button(v.name,()=>{if(this.inside)this.leave();else this.close();this.S.ui.ctx.teleport(v.x,v.z,0);});this.button('Back',()=>this.close());}
 startConcert(){const v=this.current,prev=this.state.concerts[v.id]||0;if(Date.now()/1000-prev<catalog.concert.repeat_cooldown)return toast('Take a short break before your next concert.');this.panel('Sing at '+v.name,'Press Sing when the cue turns gold. Eight beats; earn tips for good timing.');this.rhythm=document.createElement('p');this.card.append(this.rhythm);this.button('Sing ♪',()=>this.sing());this.button('Cancel',()=>{this.concert=null;this.close();});this.concert={time:0,hits:[]};}
 sing(){const c=this.concert;if(!c)return;const cfg=c.quest?catalog.steve_concert:catalog.concert;if(c.quest&&this.track.paused)this.track.play();const i=beatScore(c.time,cfg.beats,c.hits,cfg.window);if(i<0||c.quest)return;const vol=this.S.ui?.settings?.volume||{},peak=0.18*(vol.master??1)*(vol.sfx??1);if(peak<0.001)return;try{const a=this.audio ||= new AudioContext(),o=a.createOscillator(),g=a.createGain(),t=a.currentTime;o.frequency.value=220*2**([0,2,4,7,9,7,4,0][i]/12);o.type='triangle';o.connect(g);g.connect(a.destination);g.gain.setValueAtTime(0.0001,t);g.gain.exponentialRampToValueAtTime(peak,t+0.04);g.gain.exponentialRampToValueAtTime(0.0001,t+0.3);o.start(t);o.stop(t+0.32);}catch{}}
 paradeTick(dt){
  const qs=this.S.st.quests.q_mary_parade;if(!qs){if(this.float)this.float.visible=false;return;}if(this.inside)return;
  const steps=this.S.data.quest.q_mary_parade.steps,index=qs.step|0;
  if(!this.float){const start=this.S.data.place('story:parade_start');this.float=new THREE.Group();this.float.position.set(start.x+4,this.S.groundAt(start.x+4,start.z),start.z);this.S.scene.add(this.float);const old=this.room;this.room=this.float;this.box(0,.45,0,2.2,.5,4,'#4c8b6b');for(const x of [-.9,.9])for(const z of [-1.4,1.4])this.box(x,.25,z,.3,.5,.5,'#272a2d');this.room=old;const c=document.createElement('canvas');c.width=512;c.height=128;const ctx=c.getContext('2d');ctx.fillStyle='#f2ecd7';ctx.fillRect(0,0,512,128);ctx.textAlign='center';ctx.fillStyle='#1b5c42';ctx.font='bold 30px sans-serif';ctx.fillText('BIKE WALK GREENVILLE',256,50);ctx.font='24px sans-serif';ctx.fillText('Christmas Parade',256,96);const sign=new THREE.Mesh(new THREE.PlaneGeometry(3,.75),new THREE.MeshBasicMaterial({map:new THREE.CanvasTexture(c),side:THREE.DoubleSide}));sign.position.set(0,1.5,0);this.float.add(sign);}
  this.float.visible=this.S.player.pos.distanceTo(this.float.position)<180;
  if(index<=0||index>2)return;
  const start=this.S.data.place(steps[index-1].place),end=this.S.data.place(steps[index].place),dx=end.x-start.x,dz=end.z-start.z,len=Math.hypot(dx,dz),p=this.S.player.pos;
  const f=clamp(((p.x-start.x)*dx+(p.z-start.z)*dz)/(len*len)+8/len,0,1),tx=start.x+dx*f+4,tz=start.z+dz*f,dist=Math.hypot(tx-this.float.position.x,tz-this.float.position.z),rate=Math.min(1,dt*5/Math.max(dist,.01));
  this.float.position.x+=(tx-this.float.position.x)*rate;this.float.position.z+=(tz-this.float.position.z)*rate;this.float.position.y=this.S.groundAt(this.float.position.x,this.float.position.z);this.float.rotation.y=Math.atan2(dx,dz)+Math.PI;
 }
 update(dt){if(this.reading)poseSit(this.S.player,0.5);this.paradeTick(dt);if(this.stage)this.stage.visible=this.S.player.pos.distanceTo(this.stage.position)<180;if(!this.concert)return;const c=this.concert;if(c.quest){c.time=this.track.currentTime;const cfg=catalog.steve_concert,near=cfg.beats.some(b=>Math.abs(c.time-b)<=cfg.window);this.rhythm.textContent=`${near?'SING ♪':'Wait for the next beat'} · ${c.hits.length} / ${cfg.beats.length}`;this.rhythm.style.color=near?'#e4bc75':'';if(this.track.ended||c.time>=cfg.duration){const passed=c.hits.length>=cfg.minimum_hits;if(passed)this.S.quests.advance(c.quest);this.track.pause();this.concert=null;this.panel(passed?'Encore!':'Let’s rehearse again',`${c.hits.length} / ${cfg.beats.length} cues. ${passed?'Go talk to Steve.':'Hit at least half to finish.'}`);this.button('Back outside',()=>this.close());}return;}c.time+=dt;const near=catalog.concert.beats.some(b=>Math.abs(c.time-b)<=catalog.concert.window);this.rhythm.textContent=near?`SING ♪ · ${c.hits.length} / 8`:`Wait for the next beat · ${c.hits.length} / 8`;this.rhythm.style.color=near?'#e4bc75':'';if(c.time>catalog.concert.beats.at(-1)+1){const reward=c.hits.length*catalog.concert.reward_per_hit;this.S.save.addBucks(reward);this.state.concerts[this.current.id]=Date.now()/1000;this.commit();this.concert=null;this.panel('Encore!',`${c.hits.length} / 8 notes · ${reward} Rabbit Bucks in tips`);this.button('Back',()=>this.actions());}}
}
