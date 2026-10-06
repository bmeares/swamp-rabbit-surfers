// Journal activities (game/interact/minigames.gd + data/content/minigames.json): pick one adventure in the journal; the selected activity alone collects progress and
// completion is durable (Save.mod('story').mg). Community harvests and permanent litter count without selection. Kinds: mouse (Mice on Main: nine bronze mice along Main St), walk (Main Street Walk, on foot), trolley (ride the free trolley
// end to end), flyball (Fly Ball at Fluor Field), food (three meals at three businesses), coffee (coffee at named cafes), architecture (dwell at three landmarks and learn a fact),
// festival (be at each calendar event), zoo (needs the zoo habitats, not in the web map yet).
import { toast, pathLen, pathAt, distToPath, dist2 } from './util.js';
import { FlyBall } from './flyball.js';

export const MOUSE_NAMES = ['Father Marvin', 'Mother Maggie', 'Marvin Jr.', 'Marcley', 'Millie', 'Mitch', 'Melissa', 'Aunt Mifflin', 'Uncle Miles'];
// Godot puts them 5.5 m off the centre line; the web's Main St has its 60 degree parking bays on 3.4..8.6 m (traffic/parked.js), so they would sit under the cars: on the sidewalk instead
export const MICE_SIDE = 9.8;
const COFFEE_WORDS = ['coffee', 'latte', 'cold brew', 'cappuccino', 'espresso'];

export class Minigames {
  constructor(S) {
    this.S = S; this.mice = []; this.blocks = []; this.dwell = {}; this.tAboard = false; this.tLast = -1; this.tDist = 0; this.fest = { id: '', t: 0 };
    const D = S.data; this.list = D.minigames.map(a => ({ ...a, targets: this.filterTargets(a) }));
    this.by = {}; for (const a of this.list) this.by[a.id] = a;
    this.street(); this.fly = new FlyBall(S);
  }
  // targets that cannot be reached inside the web map are dropped (architecture: a house outside it; coffee: cafes outside it)
  filterTargets(a) {
    const D = this.S.data;
    if (a.kind === 'architecture') return a.targets.filter(k => D.place(k) && D.place(k).on);
    if (a.kind === 'coffee') return a.targets.filter(k => D.rest[k]);
    return a.targets.slice();
  }
  get st() { const s = this.S.st; const g = s.mg ||= {}; g.progress ||= {}; g.completed ||= {}; if (typeof g.selected !== 'string') g.selected = ''; g.food ||= {}; return g; }
  available(id) {
    const a = this.by[id]; if (!a) return false; if (this.S.save.settings.freePlay) return true;
    const req = a.requires; if (!req) return true; const q = this.S.data.quest[req];
    return this.S.quests.isDone(req) || !q || !q.reach;
  }
  select(id) {
    if (!this.available(id) || !this.by[id].targets.length) return false;
    const g = this.st; g.selected = id; this.tAboard = false; this.tDist = 0; this.fest = { id: '', t: 0 }; this.S.commit(); return true;
  }
  entries() {
    const g = this.st;
    return this.list.map(a => ({ ...a, locked: !this.available(a.id), selected: g.selected === a.id, done: !!g.completed[a.id], found: Object.keys(g.progress[a.id] || {}).length, total: a.targets.length }));
  }
  selected() { const g = this.st; return g.selected && this.by[g.selected] && !g.completed[g.selected] ? this.by[g.selected] : null; }
  note(kind, key) {
    const g = this.st, id = kind === 'garden' ? 'community_garden' : kind === 'litter' ? 'mchan_cleanup' : g.selected;
    if (!id || !this.by[id] || !this.available(id) || g.completed[id]) return false;
    const a = this.by[id]; if (a.kind !== kind || !a.targets.includes(key)) return false;
    const found = g.progress[id] ||= {}; if (found[key]) return false; found[key] = true;
    const n = Object.keys(found).length;
    if (n >= a.targets.length && a.targets.length) { g.completed[id] = true; toast(`Activity complete: ${a.name}. Find another adventure in your journal.`); }
    else toast(`${a.name}: ${n} / ${a.targets.length}${kind === 'mouse' ? '  (' + MOUSE_NAMES[+key.slice(6) - 1] + ')' : ''}${kind === 'architecture' && a.facts && a.facts[key] ? '  ' + a.facts[key] : ''}`);
    this.S.commit(); return true;
  }
  notifyPurchase(rid, item) {
    const drink = String(item).toLowerCase(), isCoffee = COFFEE_WORDS.some(w => drink.includes(w)), cc = this.by.coffee_circuit;
    if (cc && cc.targets.includes(rid) && isCoffee) return this.note('coffee', rid);
    if (isCoffee) return false;
    const g = this.st; if (g.food[rid]) return false;
    const found = g.progress.food_tour || {}, key = 'meal_' + (Object.keys(found).length + 1);
    if (this.note('food', key)) { g.food[rid] = true; this.S.commit(); return true; }
    return false;
  }
  notifyFlyCatch() { const found = this.st.progress.drive_game || {}; this.note('flyball', 'catch_' + (Object.keys(found).length + 1)); }
  onEvent() { /* activities are position / purchase driven */ }
  // the nine public-art mice sit along the first stretch of Main St up to the Westin Poinsett, on alternating sidewalks; nine blocks for the walk
  street() {
    const D = this.S.data, path = D.mainSt; if (!path || path.length < 4) return;
    const wx = D.westin[0], wz = D.westin[1]; let best = 1e18, westinS = 0, walked = 0;
    for (let i = 0; i + 3 < path.length; i += 2) {
      const ax = path[i], az = path[i + 1], bx = path[i + 2], bz = path[i + 3], dx = bx - ax, dz = bz - az, l2 = dx * dx + dz * dz || 1e-9, u = Math.max(0, Math.min(1, ((wx - ax) * dx + (wz - az) * dz) / l2));
      const cx = ax + dx * u, cz = az + dz * u, d2 = (cx - wx) ** 2 + (cz - wz) ** 2;
      if (d2 < best) { best = d2; westinS = walked + Math.hypot(cx - ax, cz - az); }
      walked += Math.sqrt(l2);
    }
    if (westinS < 100) return;
    for (let i = 0; i < 9; i++) {
      const b = pathAt(path, (i + 0.5) * walked / 9); this.blocks.push({ x: b.x, z: b.z });
      const m = pathAt(path, (i + 0.5) * westinS / 9), side = i % 2 === 0 ? MICE_SIDE : -MICE_SIDE; this.mice.push({ x: m.x - m.dz * side, z: m.z + m.dx * side, name: MOUSE_NAMES[i] });
    }
  }
  update(dt, p) {
    this.fly.update(dt, p);
    const g = this.st, id = g.selected; if (!id || g.completed[id] || !this.available(id)) return;
    const a = this.by[id];
    switch (a.kind) {
      case 'mouse': for (let i = 0; i < this.mice.length; i++) if (dist2(p.pos.x, p.pos.z, this.mice[i].x, this.mice[i].z) < 2.5) this.note('mouse', 'mouse_' + (i + 1)); break;
      case 'walk': if (p.mode === 'walk') for (let i = 0; i < this.blocks.length; i++) if (dist2(p.pos.x, p.pos.z, this.blocks[i].x, this.blocks[i].z) < 12) this.note('walk', 'block_' + (i + 1)); break;
      case 'architecture':
        for (const k of a.targets) { const pl = this.S.data.place(k); if (!pl) continue; const near = dist2(p.pos.x, p.pos.z, pl.x, pl.z) < 22; this.dwell[k] = near ? Math.min((this.dwell[k] || 0) + dt, 2) : 0; if (this.dwell[k] >= 2) this.note('architecture', k); }
        break;
      case 'festival': this.festival(dt, p, a); break;
      case 'trolley': this.trolley(a); break;
    }
  }
  festival(dt, p, a) {
    const cl = this.S.traffic && this.S.traffic.closures; if (!cl) return; let nearby = '';
    for (const h of cl.hints()) {
      const d = h.path && h.path.length > 3 ? distToPath(h.path, p.pos.x, p.pos.z) - (h.width_m || 20) / 2 : h.center ? dist2(p.pos.x, p.pos.z, h.center[0], h.center[1]) - 50 : 1e9;
      if (d < 24) { nearby = h.id; break; }
    }
    if (nearby !== this.fest.id) this.fest = { id: nearby, t: 0 };
    if (nearby) { this.fest.t += dt; if (this.fest.t >= 2 && a.targets.includes(nearby)) this.note('festival', nearby); }
  }
  trolley() {
    const r = this.S.traffic && this.S.traffic.ride, v = r && r.kind === 'bus' && r.v.kind === 'trolley' ? r.v : null;
    if (!v) { this.tAboard = false; this.tDist = 0; return; }
    const len = v.line.len; if (!this.tAboard) { this.tAboard = true; this.tLast = v.s; return; }
    let d = ((v.s - this.tLast) % len + len) % len; this.tLast = v.s; if (d < 30) this.tDist += d;
    if (this.tDist >= len * 0.5) this.note('trolley', 'end_to_end');
  }
}
