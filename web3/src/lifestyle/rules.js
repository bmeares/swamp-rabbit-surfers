export function profile(s = {}) { s.owned ||= []; s.rooms ||= {}; s.booksRead ||= []; s.concerts ||= {}; return s; }
export function buyHome(state, home, bucks) {
 profile(state); if (state.owned.includes(home.id)) return { ok:false, reason:'Already yours.', bucks };
 if (bucks < home.price) return {ok:false, reason:`Save ${home.price} Rabbit Bucks to buy this house.`, bucks};
 state.owned.push(home.id); state.rooms[home.id] ||= {palette:0, furniture:[]};
 return {ok:true,bucks:bucks-home.price};
}
export function placementClear(room, item, x, z, rotation, catalog, omit = -1) {
 const bounds=(it,f)=>{const c=Math.abs(Math.cos(f.rotation||0)),s=Math.abs(Math.sin(f.rotation||0));return {x:f.x,z:f.z,w:(it.size[0]*c+it.size[2]*s)/2,d:(it.size[2]*c+it.size[0]*s)/2};};
 const a=bounds(item,{x,z,rotation});
 if(Math.abs(x)+a.w>5.4 || Math.abs(z)+a.d>4.4)return false;
 if(item.id==='rug')return true;
 return room.furniture.every((f,i)=>{const it=catalog.find(it=>it.id===f.item);if(i===omit || !it || it.id==='rug')return true;const b=bounds(it,f);return Math.abs(a.x-b.x)>=a.w+b.w+.08 || Math.abs(a.z-b.z)>=a.d+b.d+.08;});
}
export function furnish(state, home, item, bucks, x, z, rotation = 0, catalog = [item]) {
 profile(state); if (!state.owned.includes(home) || bucks < item.price) return {ok:false,bucks};
 const room=state.rooms[home] ||= {palette:0,furniture:[]};
 if (room.furniture.length >= 30 || !placementClear(room,item,x,z,rotation,catalog)) return {ok:false,bucks};
 room.furniture.push({item:item.id,x,z,rotation});
 return {ok:true,bucks:bucks-item.price};
}
export function beatScore(time, beats, used, window) {
 const i=beats.findIndex((b,i)=>!used.includes(i) && Math.abs(time-b)<=window);
 if(i>=0)used.push(i); return i;
}
