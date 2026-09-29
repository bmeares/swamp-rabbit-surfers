// Shops, rentals, visits and storefront signs of the story layer (phase 4c; game/content/content.gd + game/main.gd shop): owned by story/index.js (`S.shops`), data from
// public/shops/shops.json (tools/shops_data.py). Everything is keyed by real Greenville coordinates, so content that is beyond the map today appears when the world grows.
//   Cafe shop        F at the Swamp Rabbit Cafe counter: bike 500, e-bike 2000 (needs the bike), skates 300, trishaw 800 (main.gd PRICES) -> progress.owned; Cafe deliveries row.
//                    The Cafe (z -2700) is north of today's map edge: until the map reaches it, a trailside pop-up on the Swamp Rabbit Trail inside the map sells the same things.
//   BCycle           F within 6 m of a station rents a bike for 5 minutes (bcycle.js); all 14 stations of places.json.
//   Visits           museums +25 / library book return +10, once per game day (visits.js).
//   Vendors          four permanent food trucks + Saturday Market stalls / festival food while an event is on (vendors.js).
//   Deliveries       3 stops x 90 s x +150 from the Cafe (delivery.js).
//   Gating           story mode (after a New Game / Continue, or ?gate=1): only owned / rented rides work; free play and ?unlock=1 unlock all (gating.js).
//   Signs            real business names on the facades (signs.js).
// Hooks used by story/index.js: scan(p) / act(t) (F), update(dt, p), goals(), rows(), obstacles(obst, px, pz), reset(). Events: srs:purchase {item}, srs:visit, srs:delivery, srs:rental.
import * as THREE from 'three';
import { BCycle, USE_R, RENTAL_S } from './bcycle.js';
import { Visits } from './visits.js';
import { Vendors, counterOf, tinted } from './vendors.js';
import { Delivery, BUCKS as DL_BUCKS, TOTAL as DL_TOTAL, TIME as DL_TIME } from './delivery.js';
import { Gating, LOCK_HINT } from './gating.js';
import { ShopMenu } from './menu.js';
import { Signs, paintSign, CW, CH } from './signs.js';
import { toast, emit } from '../story/util.js';

export const SHOP_R = 4.5;
export const ITEMS = [['bike', 'Swamp Rabbit bike', 'Faster than walking, made for the trail'], ['ebike', 'E-bike', 'Motor assist; needs the bike first'], ['skates', 'Skates', 'Glide the trail'], ['trishaw', 'Trishaw', 'A pedal-powered rickshaw, room for a friend']];
const dom = typeof document !== 'undefined';

export class Shops {
  constructor(S, data) {
    this.S = S; this.data = data; this.time = 0; this.rented = false; this.until = 0; this.applyT = 0; this.labelT = 0; this.target = null;
    this.gating = new Gating(S, dom && /[?&]unlock=1/.test(location.search), dom && /[?&]gate=1/.test(location.search)); this.gating.rental = () => this.rented;
    this.visits = new Visits(S, data.visits); this.delivery = new Delivery(S);
    this.bcycle = new BCycle(S, data.bcycle); this.vendors = new Vendors(S, data.trucks);
    if (dom) {
      this.menu = new ShopMenu(S); this.signs = new Signs(S, data.signs); this.initLabels(); this.initCart();
      S.player && (S.player.onLocked = (id) => toast(LOCK_HINT[id] || 'That ride is locked.'));
    }
    this.gating.apply(true);
  }
  // ---- where the shop is: the real Cafe when the map reaches it, else the trailside pop-up on the SRT inside the map
  cafePoint() {
    const c = this.data.cafe, bb = this.S.meta && this.S.meta.bbox, x = c.counter[0], z = c.counter[1];
    if (!bb || (x > bb[0] + 30 && x < bb[2] - 30 && z > bb[1] + 30 && z < bb[3] - 30)) return { x, z, real: true, name: c.name };
    return { x: c.fallback[0], z: c.fallback[1], real: false, name: 'Swamp Rabbit Cafe (trail stand)' };
  }
  owned(item) { return this.S.save.data.progress.owned.includes(item); }
  free() { return !!this.S.save.settings.freePlay; }
  // ---- Cafe shop
  buy(item) {
    const S = this.S, price = this.data.cafe.prices[item]; if (price == null) return false;
    if (this.free()) { toast('Free play: every ride is already unlocked.'); return false; }
    if (this.owned(item)) { toast('Already owned.'); return false; }
    if (item === 'ebike' && !this.owned('bike')) { toast('Buy the bike first.'); return false; }
    if (S.save.bucks() < price) { toast(`Need ${price} Rabbit Bucks.`); return false; }
    S.save.addBucks(-price); S.save.data.progress.owned.push(item); S.commit(`Bought ${item}! Tab / Y / Mode to switch.`);
    this.gating.apply(true); emit('srs:purchase', { item, price }); return true;
  }
  shopCard() {
    const S = this.S, fp = this.free(), P = this.data.cafe.prices, cp = this.cafePoint();
    const rows = ITEMS.map(([id, name, note]) => {
      const st = fp || this.owned(id) ? 'owned' : id === 'ebike' && !this.owned('bike') ? 'locked' : S.save.bucks() < P[id] ? 'poor' : 'ok';
      return { name, note, price: P[id], state: st, act: () => { this.buy(id); } };
    });
    if (this.delivery.active) rows.push({ name: 'Cancel the deliveries', note: this.delivery.line().s, state: 'info', act: () => { this.delivery.cancel(); return 'close'; } });
    else rows.push({ name: 'Cafe deliveries', note: `${DL_TOTAL} stops, ${DL_TIME} s a stop, +${DL_BUCKS} each`, state: 'info', price: 'Go', act: () => { const cpn = this.cafePoint(); if (this.delivery.start(cpn.x, cpn.z)) return 'close'; } });
    return { title: cp.real ? 'Swamp Rabbit Cafe' : 'Swamp Rabbit Cafe (trail stand)', sub: cp.real ? 'Cafe and grocery on the trail' : 'The Cafe itself is up the trail; the stand sells the same rides', note: fp ? 'Free play: every ride is unlocked.' : '', rows };
  }
  // ---- BCycle
  get rentalLeft() { return this.rented ? Math.max(0, this.until - this.time) : 0; }
  rent(st) {
    const p = this.S.player;
    if (this.rented) { this.endRental('BCycle returned.'); return true; }
    if (this.free() || this.owned('bike') || this.gating.open) { toast('You already have a bike of your own.'); return false; }
    this.rented = true; this.until = this.time + RENTAL_S; this.bcycle.takeBike && this.bcycle.takeBike(st); this.gating.apply(true);
    if (p.mode !== 'bike' && p.setMode) p.setMode('bike'); toast('BCycle rented for 5 minutes. Return it anywhere (F at a station).'); emit('srs:rental', { on: true }); return true;
  }
  endRental(msg) {
    if (!this.rented) return; this.rented = false; this.bcycle.giveBack && this.bcycle.giveBack(); this.gating.apply(true); if (msg) toast(msg); emit('srs:rental', { on: false });
  }
  // ---- F
  scan(p) {
    const px = p.pos.x, pz = p.pos.z;
    const v = this.vendors.nearest(px, pz); if (v) return { kind: 'shop', sub: 'vendor', id: v.id, text: `Buy from ${v.name}` };
    const cp = this.cafePoint(); if (Math.hypot(cp.x - px, cp.z - pz) < SHOP_R) return { kind: 'shop', sub: 'cafe', text: 'Shop at the ' + cp.name };
    const s = this.bcycle.nearest(px, pz); if (s) return { kind: 'shop', sub: 'bcycle', s, text: this.rented ? 'Return the BCycle' : `Rent a BCycle  (5 min)` };
    const vi = this.visits.nearest(px, pz); if (vi) return { kind: 'shop', sub: 'visit', v: vi, text: this.visits.prompt(vi) };
    return null;
  }
  act(t) {
    switch (t.sub) {
      case 'vendor': this.S.eat.open(t.id); { const ev = this.vendors.events(); if (ev && ev.ready) ev.tasteNow = true; } break;   // F on a festival tent: the menu opens and the event's tent tasting counts
      case 'cafe': this.menu.open(() => this.shopCard()); break;
      case 'bcycle': this.rent(t.s); break;
      case 'visit': this.visits.visit(t.v); break;
    }
  }
  // ---- per frame (played frames only)
  update(dt, p) {
    this.time += dt; const px = p.pos.x, pz = p.pos.z;
    if (this.rented && this.time >= this.until) this.endRental('BCycle time is up: returned.');
    this.delivery.update(dt, px, pz);
    const dk = this.delivery.active ? this.delivery.run.n : -1; if (dk !== this.dk) { this.dk = dk; const S = this.S; S.computeGoals && S.computeGoals(); S.computeMarks && S.computeMarks(); S.journal && S.journal.tracker.update(); }   // beacon + minimap follow the current stop at once
    this.bcycle.update(dt, px, pz); this.vendors.update(dt, px, pz); this.vendors.tick(dt, px, pz);
    if ((this.applyT -= dt) <= 0) { this.applyT = 0.5; this.gating.apply(); }
    if (dom) { this.signs.update(dt, px, pz, this.S.env ? this.S.env.night || 0 : 0); this.labels(dt, px, pz); this.cart(px, pz); }
  }
  obstacles(obst, px, pz) { this.vendors.obstacles(obst, px, pz); }
  goals() { return this.delivery.goals(); }
  // tracker rows (ui/journal.js)
  rows() {
    const out = [], d = this.delivery.line(); if (d) out.push({ k: 'b', t: d.t, s: d.s, w: '' });
    if (this.rented) { const t = Math.ceil(this.rentalLeft); out.push({ k: 'b', t: 'BCycle rental', s: `${Math.floor(t / 60)}:${String(t % 60).padStart(2, '0')} left`, w: '' }); }
    return out;
  }
  reset() { this.gating.armed = true; this.delivery.cancel(''); if (this.rented) this.endRental(''); this.gating.last = ''; this.gating.apply(true); }
  status() { return { rented: this.rented, left: this.rentalLeft, delivery: this.delivery.line(), cafe: this.cafePoint(), signs: this.signs ? this.signs.drawn : 0, bcycle: this.bcycle.nd || 0, allowed: this.gating.allowedList() }; }

  // ---- the trail stand (a tent + counter where the Cafe is not yet on the map) and name labels for what F does here
  initCart() {
    this.cartMesh = null;
  }
  cart(px, pz) {
    const cp = this.cafePoint(); if (cp.real || this.cartMesh === false) return;
    if (!this.cartMesh) {
      if (Math.hypot(cp.x - px, cp.z - pz) > 260 || !this.S.world.tileAt(cp.x, cp.z)) return;
      this.cartMesh = false; import('../events/festkit.js').then(K => {
        const S = this.S, y = S.world.groundAt(cp.x, cp.z, S.hf.at(cp.x, cp.z) + 3), g = new THREE.Group(), mat = new THREE.MeshLambertMaterial({ vertexColors: true });
        const tent = new THREE.Mesh(tinted(K.tentGeom('market'), '#3f9a92'), mat); tent.castShadow = true; g.add(tent);
        const cv = document.createElement('canvas'); cv.width = CW; cv.height = CH; paintSign(cv.getContext('2d'), 'Swamp Rabbit Cafe', 0, 0);
        const tex = new THREE.CanvasTexture(cv); tex.colorSpace = THREE.SRGBColorSpace; const sg = new THREE.Mesh(new THREE.PlaneGeometry(2.6, 2.6 * CH / CW), new THREE.MeshBasicMaterial({ map: tex, fog: true }));
        sg.position.set(0, 2.72, 1.83); sg.rotation.x = -0.12; g.add(sg); const back = sg.clone(); back.position.z = -1.83; back.rotation.set(0.12, Math.PI, 0); g.add(back);
        g.position.set(cp.x, y, cp.z); g.rotation.y = Math.atan2(cp.x - this.data.cafe.x, cp.z - this.data.cafe.z) + Math.PI; S.scene.add(g); this.cartMesh = g;
      }).catch(() => { this.cartMesh = false; });
    }
  }
  initLabels() {
    this.ls = []; this.labelSprite = null;
    import('../story/markers.js').then(M => { this.labelSprite = M.labelSprite; for (let i = 0; i < 4; i++) { const s = M.makeSprite(); this.S.scene.add(s); this.ls.push(s); } });
  }
  labels(dt, px, pz) {
    this.labelT -= dt; if (this.labelT > 0 || !this.labelSprite) return; this.labelT = 0.2; const near = [], R = 24;
    const add = (x, z, text, d0 = 0) => { const dx = x - px; if (dx > R || dx < -R) return; const d = Math.hypot(dx, z - pz); if (d < R) near.push([d, x, z, text, d < d0]); };
    const cp = this.cafePoint(); add(cp.x, cp.z, cp.name, SHOP_R);
    for (const s of this.bcycle.list) add(s.x, s.z, 'BCycle: ' + s.name, USE_R);
    for (const v of this.visits.list) add(v.x, v.z, v.name, v.r || 9);
    for (const v of this.vendors.cand) add(v.x, v.z, v.name, 3.0);
    near.sort((a, b) => a[0] - b[0]); const cam = this.S.camera.position;
    this.ls.forEach((s, i) => {
      const n = near[i]; if (!n) { s.visible = false; return; }
      const [d, x, z, name, close] = n, text = name + (close ? '  (F)' : ''), tone = close ? 'gold' : 'cream';
      if (s.userData.k !== text + tone) { s.userData.k = text + tone; s.material.map = this.labelSprite(text, tone); s.material.needsUpdate = true; }
      s.position.set(x, this.S.world.groundAt(x, z, this.S.hf.at(x, z) + 3) + 3.6, z); const cd = Math.hypot(x - cam.x, this.S.hf.at(x, z) + 3.6 - cam.y, z - cam.z), w = Math.max(2.4, Math.min(6.4, cd * 0.2)); s.scale.set(w, w * 0.14, 1);   // steady size on screen
      s.material.opacity = Math.max(0, Math.min(1, (R - d) / 8)); s.visible = true;
    });
  }
}
export { counterOf };
