// Food trucks and Saturday Market stalls (content.gd TRUCK_MENU / MARKET_STALLS / near_restaurant, world_builder food_trucks + market_tents).
//  * four permanent trucks (Falls Park x2, Unity Park, Main St) drawn with the festival kit's truck, on clear ground near their real spot once the tile exists;
//  * while an event is on (the events module owns the calendar: saturday_market days 8-12, festivals), its `tent_market` booths sell the market menu and its `food_tent` /
//    `food_truck` props sell the truck menus - F within 3 m of the counter.
// Purchases go through story/eat.js (same buff rules, meals count for Taste Greenville / eat_at); the menus are registered in `data.rest` under `truck:<n>` / `stall:<n>`.
import * as THREE from 'three';
import { truckGeom } from '../events/festkit.js';

export const TRUCK_MENU = [
  [{ item: 'Brisket taco', price: 7, buff: { stat: 'stamina', amount: 30, minutes: 10 } }, { item: 'Horchata', price: 4, buff: { stat: 'speed', amount: 4, minutes: 10 } }, { item: 'Elote', price: 5, buff: { stat: 'stamina', amount: 20, minutes: 10 } }],
  [{ item: 'Pimento cheese dog', price: 6, buff: { stat: 'stamina', amount: 25, minutes: 10 } }, { item: 'Lemonade', price: 3, buff: { stat: 'speed', amount: 3, minutes: 10 } }, { item: 'Fries', price: 4, buff: { stat: 'stamina', amount: 15, minutes: 10 } }],
  [{ item: 'Peach ice cream', price: 5, buff: { stat: 'speed', amount: 5, minutes: 10 } }, { item: 'Waffle cone', price: 6, buff: { stat: 'stamina', amount: 20, minutes: 10 } }, { item: 'Milkshake', price: 6, buff: { stat: 'stamina', amount: 25, minutes: 10 } }],
  [{ item: 'Ham crepe', price: 7, buff: { stat: 'stamina', amount: 30, minutes: 10 } }, { item: 'Nutella crepe', price: 6, buff: { stat: 'speed', amount: 4, minutes: 10 } }, { item: 'Iced coffee', price: 4, buff: { stat: 'speed', amount: 5, minutes: 10 } }]];
export const MARKET_STALLS = ['Blue Ridge Peaches', 'Upstate Honey', 'Reedy Greens', 'Paris Mountain Bakery', 'Travelers Rest Pickles', 'Mill Village Flowers', 'Foothills Cheese', 'Swamp Rabbit Jams'];
export const STALL_MENU = [{ item: 'Peaches', price: 3, buff: { stat: 'stamina', amount: 15, minutes: 10 } }, { item: 'Boiled peanuts', price: 4, buff: { stat: 'stamina', amount: 20, minutes: 10 } }, { item: 'Sweet tea', price: 2, buff: { stat: 'speed', amount: 3, minutes: 10 } }];
export const TRUCK_VENDORS = ['Reedy Tacos', 'Falls Dog Stand', 'Swamp Rabbit Scoops', 'Mill Village Crepes', 'Liberty Lemonade'];
export const COUNTER_R = 3.0, COUNTER_LOCAL = [0.9, 2.0];   // truck serving window: local (x, z) of the customer spot; festival tents use 2.0 m ahead of the tent
const TINT = ['#e8735a', '#4aa3a2', '#f0b840', '#7aa35c', '#c96a8f'];

// the festival kit's geometry carries aMask = 1 on the parts that take the instance tint (canopy, truck body); bake a colour into those vertices
export function tinted(geo, hex) {
  const g = geo.clone(), m = g.attributes.aMask, c = g.attributes.color, t = new THREE.Color(hex); if (!m || !c) return g;
  for (let i = 0; i < m.count; i++) if (m.getX(i) === 1) c.setXYZ(i, c.getX(i) * t.r, c.getY(i) * t.g, c.getZ(i) * t.b);
  return g;
}
// register a menu with the restaurant system so Eat.open / Eat.buy work on it
export function registerMenu(D, id, name, cuisine, menu) { if (!D.rest[id]) D.rest[id] = { id, name, cuisine, menu, generic: true }; return D.rest[id]; }

// a vendor's customer spot from an events item {x, z, yaw, kind}: tents 2.0 m ahead of the front, trucks at the serving window
export function counterOf(it) {
  const s = Math.sin(it.yaw), c = Math.cos(it.yaw);
  if (it.kind === 'food_truck') return [it.x + COUNTER_LOCAL[0] * c + COUNTER_LOCAL[1] * s, it.z - COUNTER_LOCAL[0] * s + COUNTER_LOCAL[1] * c];
  return [it.x + s * 2.0, it.z + c * 2.0];
}

export class Vendors {
  constructor(S, trucks) {
    this.S = S; this.D = S.data; this.trucks = trucks.map((t, i) => ({ ...t, i, placed: false, yaw: 0, cx: t.x, cz: t.z })); this.t = 0; this.cand = []; this.candT = 0; this.mesh = null;
    for (const t of this.trucks) registerMenu(this.D, 'truck:perm' + t.i, t.name, 'food truck', TRUCK_MENU[t.menu % 4]);
    this.meshes = [];
  }
  events() { return typeof window !== 'undefined' && window.__srs ? window.__srs.events : null; }
  // clear ground near the baked spot: level, dry, off the road and out of the buildings; face the road so the serving window is toward the walkway
  spot(t) {
    const S = this.S, W = S.world, ref = S.hf.at(t.x, t.z), net = S.traffic && S.traffic.net, water = S.ix && S.ix.water;
    let best = null;
    for (let r = 0; r <= 34 && !best; r += 3) for (let k = 0; k < (r ? 14 : 1) && !best; k++) {
      const a = k / 14 * Math.PI * 2 + r * 0.4, x = t.x + Math.cos(a) * r, z = t.z + Math.sin(a) * r, g = W.groundAt(x, z, ref + 2);
      if (Math.abs(g - ref) > 1.0 || (water && water.surfaceAt(x, z))) continue;
      if (net && net.nearRoad(x, z, 10) < 6.2) continue;
      let ok = true; for (const [dx, dz] of [[0, 0], [3, 0], [-3, 0], [0, 1.5], [0, -1.5], [3, 1.5], [-3, -1.5]]) if (W.inside(x + dx, z + dz, g + 1) || Math.abs(W.groundAt(x + dx, z + dz, g + 1) - g) > 0.5) { ok = false; break; }
      if (ok) best = [x, z, g];
    }
    if (!best) return false;
    // the serving window (+Z) faces the nearest road, so it opens on the street side
    let yaw = 0; if (net) { let bd = 1e9; for (let k = 0; k < 16; k++) { const a = k / 16 * Math.PI * 2, d = net.nearRoad(best[0] + Math.sin(a) * 6, best[1] + Math.cos(a) * 6, 14); if (d < bd) { bd = d; yaw = a; } } }
    t.x2 = best[0]; t.z2 = best[1]; t.y = best[2]; t.yaw = yaw; const c = counterOf({ x: t.x2, z: t.z2, yaw, kind: 'food_truck' }); t.cx = c[0]; t.cz = c[1]; t.placed = true; return true;
  }
  update(dt, px, pz) {
    this.t -= dt; if (this.t > 0) return; this.t = 0.5; let dirty = false;
    for (const t of this.trucks) if (!t.placed && Math.abs(t.x - px) < 260 && Math.abs(t.z - pz) < 260 && this.S.world.tileAt(t.x, t.z) && this.spot(t)) {
      if (typeof document !== 'undefined') { const m = new THREE.Mesh(tinted(truckGeom(), TINT[t.i % TINT.length]), new THREE.MeshLambertMaterial({ vertexColors: true })); m.position.set(t.x2, t.y, t.z2); m.rotation.y = t.yaw; m.castShadow = true; this.S.scene.add(m); this.meshes.push(m); }
      dirty = true;
    }
    void dirty;
  }
  // collision boxes (called after player.obst.begin()): the permanent trucks near the rider
  obstacles(obst, px, pz) {
    for (const t of this.trucks) if (t.placed && Math.abs(t.x2 - px) < 20 && Math.abs(t.z2 - pz) < 20) obst.add(t.x2, t.z2, t.y, 3.2, 1.45, Math.sin(t.yaw), Math.cos(t.yaw), 2.8);
  }
  // vendors the rider can buy from right now: permanent trucks + the live event props within ~12 m (rebuilt at 4 Hz)
  refresh(px, pz) {
    const out = []; for (const t of this.trucks) if (t.placed && Math.hypot(t.cx - px, t.cz - pz) < 14) out.push({ id: 'truck:perm' + t.i, name: t.name, x: t.cx, z: t.cz });
    const ev = this.events();
    if (ev && ev.ready && ev.placed && ev.props) {
      let mi = 0, ti = 0;
      for (const [eid, pl] of ev.placed) for (const it of pl.items) {
        const isMarket = it.kind === 'tent_market', isFood = it.kind === 'food_tent' || it.kind === 'tent_food', isTruck = it.kind === 'food_truck';
        if (!(isMarket || isFood || isTruck)) continue;
        const idx = isMarket ? mi++ : ti++; if (Math.abs(it.x - px) > 14 || Math.abs(it.z - pz) > 14) continue;
        if (ev.props.isOn && !ev.props.isOn(it)) continue;
        const c = counterOf(it), id = (isMarket ? 'stall:' : 'ftruck:') + eid + ':' + idx;
        if (isMarket) registerMenu(this.D, id, MARKET_STALLS[idx % MARKET_STALLS.length], 'Saturday Market', STALL_MENU);
        else registerMenu(this.D, id, TRUCK_VENDORS[idx % TRUCK_VENDORS.length], isTruck ? 'food truck' : 'festival food', TRUCK_MENU[idx % 4]);
        out.push({ id, name: this.D.rest[id].name, x: c[0], z: c[1] });
      }
    }
    this.cand = out;
  }
  tick(dt, px, pz) { this.candT -= dt; if (this.candT <= 0) { this.candT = 0.25; this.refresh(px, pz); } }
  nearest(px, pz) {
    let best = null, bd = COUNTER_R; for (const v of this.cand) { const d = Math.hypot(v.x - px, v.z - pz); if (d < bd) { bd = d; best = v; } } return best;
  }
}
