// Swamp Rabbit Cafe deliveries (game/main.gd _dlv_tick): start at the Cafe, three stops one after another, 90 s each, +150 Rabbit Bucks a stop. The stops are real storefronts within
// 600 m of the start (the business list of story.json, so they carry names); when fewer than three are that close, the three nearest, and the clock grows with the distance.
import { toast, emit } from '../story/util.js';

export const BUCKS = 150, TIME = 90, RANGE = 600, TOTAL = 3, REACH = 9;
export class Delivery {
  constructor(S) { this.S = S; this.run = null; }
  get active() { return !!this.run; }
  pool(x, z) {
    const all = this.S.data.restaurants.map(r => ({ r, d: Math.hypot(r.x - x, r.z - z) })).filter(o => o.d > 60).sort((a, b) => a.d - b.d);
    const near = all.filter(o => o.d < RANGE); return (near.length >= TOTAL ? near : all.slice(0, Math.max(TOTAL, 6))).map(o => o.r);
  }
  limit(from, r) { return Math.max(TIME, Math.round(Math.hypot(r.x - from.x, r.z - from.z) / 4.5 + 30)); }
  start(x, z, rnd = Math.random) {
    const pool = this.pool(x, z); if (pool.length < TOTAL) { toast('No storefronts to deliver to yet.'); return false; }
    const pick = []; const bag = pool.slice(); while (pick.length < TOTAL && bag.length) pick.push(bag.splice((rnd() * bag.length) | 0, 1)[0]);
    this.run = { n: 0, targets: pick, from: { x, z }, left: 0, limit: 0 }; this.next(x, z);
    toast(`Delivery 1/${TOTAL}: ${pick[0].name}, ${this.run.limit} s`); emit('srs:delivery', { kind: 'start' }); return true;
  }
  next(x, z) { const R = this.run, t = R.targets[R.n]; R.limit = R.left = this.limit({ x, z }, t); }
  cancel(msg = 'Deliveries cancelled.') { if (!this.run) return; this.run = null; if (msg) toast(msg); emit('srs:delivery', { kind: 'end' }); }
  target() { return this.run ? this.run.targets[this.run.n] : null; }
  goals() { const t = this.target(); return t ? [{ x: t.x, z: t.z, label: `Deliver to ${t.name}`, delivery: true }] : []; }
  line() { const R = this.run; if (!R) return null; const t = Math.max(0, Math.ceil(R.left)); return { t: 'Cafe delivery', s: `${R.n + 1} / ${TOTAL}: ${R.targets[R.n].name}  ${Math.floor(t / 60)}:${String(t % 60).padStart(2, '0')}` }; }
  update(dt, px, pz) {
    const R = this.run; if (!R) return; R.left -= dt; const t = R.targets[R.n];
    if (Math.hypot(t.x - px, t.z - pz) < REACH) {
      R.n++; this.S.save.addBucks(BUCKS);
      if (R.n >= TOTAL) { this.run = null; this.S.commit(`Delivered ${TOTAL}/${TOTAL}! +${BUCKS} Rabbit Bucks. All deliveries done.`); emit('srs:delivery', { kind: 'done' }); }
      else { this.next(px, pz); this.S.commit(`Delivered ${R.n}/${TOTAL}! +${BUCKS} Rabbit Bucks. Next: ${R.targets[R.n].name}`); }
    } else if (R.left <= 0) this.cancel('Delivery failed: out of time.');
  }
}
