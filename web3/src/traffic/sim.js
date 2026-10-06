// Ambient road traffic: port of game/crowd/traffic.gd (headless: no THREE / DOM, runs under Node for tools/check_traffic.mjs).
// Every car follows the car ahead in its lane (same road + direction, or the lane of the road it will turn onto) with the Intelligent Driver Model plus a hard
// no-overlap clamp; junctions are reserved (jl): cars of one road (either way) share a junction, a car that turns or crosses has it alone, waiting cars are served in
// turn (jq), a car is granted a junction only if there is room beyond it; downtown cars stop behind the crosswalk (DT_STOP) at every junction, signalised junctions
// (sim.signals, see signals.js) obey red / yellow; nothing waits for ever (a waiter is dropped out of sight after JAM_MAX s, forced through after JAM_FORCE s near
// the player; a car stopped STALL_KILL s is dropped when 45 m from the player, at STALL_HARD s wherever it is). Spawns keep SPAWN_GAP m clear in their lane.
// Density (traffic.gd): a ring budget by hour and place, plus the arterials' own cars ART_PER_KM per km inside the ring (4-8x the other streets).
import { vkey, sample, V, DOWNTOWN } from './net.js';

export const CFG = {
  BUDGET: { High: 78, Low: 24 }, ART_PER_KM: 95, ART_CAP: { High: 170, Low: 52 }, ART_GAP: 18, FAR_R: 170, FAR_HZ: 10, MID_R: 60, MID_HZ: 20,
  DT_STOP: 8, RING: 300, SPAWN_MIN: 150, CAR_BIN: 8, OBS_CELL: 16, IDM_A: 2.2, IDM_B: 3.0, IDM_T: 1.2, IDM_S0: 2.0, MIN_GAP: 0.3, PAD: 0.7, LOOK: 70, JOUT: 7,
  GUARD: false, JAM_MAX: 6, JAM_FORCE: 12, LINE_FORCE: 9, STALL_KILL: 10, STALL_HARD: 25, KEEP_R: 45, SPAWN_GAP: 26, CLEAR_T: 1.8, SIG_KILL: 60,
};
// type: 0 sedan 1 small suv 2 pickup 3 van (kit.js CAR_TYPES)
export const CAR_DIM = [[4.55, 1.82], [4.35, 1.86], [5.4, 1.95], [5.4, 2.0]];
export const PAINT = ['#416089', '#913a2b', '#bec4ca', '#26282c', '#e8e8e2', '#4a5c46', '#c95a4c', '#e2b94a', '#5b9a72', '#7c5aa8'];
const EMPTY = [];
const NOJ = -2147483647;
const idm = (v, gap, dv, s0, T) => { const ss = s0 + Math.max(0, v * T + v * dv / (2 * Math.sqrt(CFG.IDM_A * CFG.IDM_B))); const q = ss / Math.max(gap, 0.1); return CFG.IDM_A * q * q; };
const lowerBound = (a, v) => { let lo = 0, hi = a.length; while (lo < hi) { const m = (lo + hi) >> 1; if (a[m] < v) lo = m + 1; else hi = m; } return lo; };
const upperBound = (a, v) => { let lo = 0, hi = a.length; while (lo < hi) { const m = (lo + hi) >> 1; if (a[m] <= v) lo = m + 1; else hi = m; } return lo; };

// Busy-ness of roads: mornings and evenings, downtown evenings, none 02:00..05:00.
export function busy(h, downtown) {
  if (h >= 2 && h < 5) return 0;
  if ((h >= 7 && h < 9) || (h >= 16 && h < 19)) return 1;
  if (h >= 19 && h < 22) return downtown ? 0.9 : 0.5;
  if (h >= 9 && h < 16) return 0.6;
  return h >= 5 && h < 7 ? 0.3 : 0.15;
}

// SAT overlap of two car footprints (yaw: forward = (cos, -sin)); half = extra clearance
export function obbOverlap(a, b, shrink = 0) {
  const ax = [[Math.cos(a.yaw), -Math.sin(a.yaw)], [Math.sin(a.yaw), Math.cos(a.yaw)], [Math.cos(b.yaw), -Math.sin(b.yaw)], [Math.sin(b.yaw), Math.cos(b.yaw)]];
  const dx = b.x - a.x, dz = b.z - a.z;
  for (const [ux, uz] of ax) {
    let r = 0;
    for (const c of [a, b]) {
      const fx = Math.cos(c.yaw), fz = -Math.sin(c.yaw), rx = -fz, rz = fx;
      r += Math.abs(ux * rx + uz * rz) * (c.wid / 2 - shrink) + Math.abs(ux * fx + uz * fz) * (c.len / 2 - shrink);
    }
    if (Math.abs(dx * ux + dz * uz) >= r) return false;
  }
  return true;
}

// travel direction of a car at arc length s of `road` (dir +1 / -1): the road's tangent, blended toward the bisector at a way-to-way joint within LM m (net.js endJ)
const LM = 7;
export function travelDir(road, s, dir, tx, tz, out) {
  let fx = tx * dir, fz = tz * dir; const l = road.line;
  for (let e = 0; e < 2; e++) {
    const b = road.endJ[e]; if (!b) continue;
    const d = e === 0 ? s : l.len - s; if (d >= LM) continue;
    const w = 1 - d / LM, sg = (e === 0) === (dir > 0) ? 1 : -1;   // traveling away from the joint (+) or toward it (-)
    fx = fx * (1 - w) + b[0] * sg * w; fz = fz * (1 - w) + b[1] * sg * w;
  }
  const L = Math.hypot(fx, fz) || 1; out.fx = fx / L; out.fz = fz / L; return out;
}

export class TrafficSim {
  constructor(net, opts = {}) {
    this.net = net; this.quality = opts.quality || 'High'; this.hour = opts.hour ?? 12; this.rngS = opts.seed || 7;
    this.cars = []; this.lanes = new Map(); this.bins = new Map(); this.byId = new Map(); this.jl = new Map(); this.jq = new Map();
    this.obs = []; this.obsGrid = new Map(); this.signals = null; this.groundFn = null;
    this.px = 0; this.pz = 0; this.now = 0; this.censusT = 0; this.frame = 0; this.kill = []; this.nextId = 1;
    this.stats = { sigStops: 0, redRuns: 0, stallKill: 0, jamKill: 0, forced: 0, holderKill: 0, spawnRefused: 0, spawned: 0 };
    this.C = null; this.CV = -1; this.honks = 0; this.enabled = true; this.people = null; this.mobile = opts.mobile ? 0.6 : 1;
    this._t = { x: 0, z: 0, fx: 0, fz: 0 }; this._t2 = { x: 0, z: 0, fx: 0, fz: 0 };
  }
  rand() { this.rngS = (Math.imul(this.rngS, 1664525) + 1013904223) >>> 0; return this.rngS / 4294967296; }
  range(a, b) { return a + (b - a) * this.rand(); }

  // ---- festival closures (closures.js): no car drives on, into or spawns inside a closed street; cars caught inside drive off and vanish out of sight ----
  setClosures(C) { this.C = C; }
  isClosed(x, z) { return this.C !== null && this.C.closed.length > 0 && this.C.contains(x, z); }
  evacuate() {
    for (const car of this.cars.slice()) {
      if (!this.isClosed(car.x, car.z)) { car.evac = 0; continue; }
      const d = Math.hypot(car.x - this.px, car.z - this.pz);
      if (d > 60) this.drop(car); else car.evac = this.now + 12;
    }
  }

  // ---- census: spawn / drop cars round the player ----
  census(fill) {
    const { net } = this, pos = [this.px, this.pz], RING = CFG.RING;
    const downtown = Math.hypot(pos[0] - net.ms[0], pos[1] - net.ms[1]) < 1200;
    const area = downtown ? 1 : 0.8;
    const want = Math.round(CFG.BUDGET[this.quality] * this.mobile * busy(this.hour, downtown) * area);
    // the arterials' own cars: their length inside the ring x ART_PER_KM x how busy the hour is
    let artM = 0; const artSegs = [];
    for (const ri of net.artRoads) {
      const l = net.roads[ri].line;
      if (Math.abs(l.pts[0] - pos[0]) > 20000) continue;
      for (let i = 0; i < l.n - 1; i++) {
        const mx = (l.pts[2 * i] + l.pts[2 * i + 2]) / 2, mz = (l.pts[2 * i + 1] + l.pts[2 * i + 3]) / 2;
        if ((mx - pos[0]) ** 2 + (mz - pos[1]) ** 2 < RING * RING) { const d = l.cum[i + 1] - l.cum[i]; artM += d; artSegs.push([ri, l.cum[i], l.cum[i + 1]]); }
      }
    }
    this.artM = artM;
    const wantArt = Math.min(Math.round(CFG.ART_CAP[this.quality] * this.mobile), Math.round(artM / 1000 * CFG.ART_PER_KM * busy(this.hour, true)));
    let nArt = 0; for (const c of this.cars) if (net.roads[c.ri].art) nArt++;
    for (const car of this.cars.slice()) {
      const isArt = net.roads[car.ri].art;
      const over = isArt ? nArt > wantArt : this.cars.length - nArt > want;
      const d = Math.hypot(car.x - pos[0], car.z - pos[1]);
      if (d > RING + 30 || (over && (fill || d > 80))) { if (isArt) nArt--; this.drop(car); }
    }
    let tries = fill ? 800 : 30, total = 0;
    for (const e of artSegs) total += e[2] - e[1];
    const t = this._t;
    while (nArt < wantArt && tries > 0 && artSegs.length) {
      tries--;
      let pick = this.rand() * total, e = artSegs[0];
      for (const sg of artSegs) { e = sg; pick -= sg[2] - sg[1]; if (pick <= 0) break; }
      const road = net.roads[e[0]], s = this.range(e[1], e[2]);
      sample(road.line, s, t);
      const dd = Math.hypot(t.x - pos[0], t.z - pos[1]);
      if (dd > RING || (!fill && dd < CFG.SPAWN_MIN) || road.bad) continue;
      if (this.cars.some(o => Math.hypot(o.x - t.x, o.z - t.z) < 10) || road.tc.some(sx => Math.abs(sx - s) < 8)) continue;
      if (this.spawn(e[0], s)) nArt++;
    }
    // the rest: random road segments in the ring (Main St favoured 35 % of the time)
    const cand = [], mains = [];
    for (const road of net.roads) {
      if (road.bad || road.art) continue;
      const l = road.line;
      for (let i = 0; i < l.n - 1; i++) {
        const mx = (l.pts[2 * i] + l.pts[2 * i + 2]) / 2, mz = (l.pts[2 * i + 1] + l.pts[2 * i + 3]) / 2, d2 = (mx - pos[0]) ** 2 + (mz - pos[1]) ** 2;
        if (d2 < RING * RING && (fill || d2 > 40 * 40)) { const c = [road.ri, i]; cand.push(c); if (road.main) mains.push(c); }
      }
    }
    tries = fill ? 240 : 8;
    let nOther = this.cars.length - nArt;
    while (nOther < want && tries > 0 && cand.length) {
      tries--;
      const c = mains.length && this.rand() < 0.35 ? mains[(this.rand() * mains.length) | 0] : cand[(this.rand() * cand.length) | 0];
      const road = net.roads[c[0]], l = road.line;
      if (road.cls === 7 && this.rand() < 0.6) continue;
      const s = l.cum[c[1]] + this.rand() * (l.cum[c[1] + 1] - l.cum[c[1]]);
      sample(l, s, t);
      const d = Math.hypot(t.x - pos[0], t.z - pos[1]);
      if (d > RING || (!fill && d < CFG.SPAWN_MIN)) continue;
      if (this.cars.some(o => Math.hypot(o.x - t.x, o.z - t.z) < 12)) continue;
      if (road.tc.some(sx => Math.abs(sx - s) < 8)) continue;
      if (this.spawn(c[0], s)) nOther++;
    }
  }
  // needs SPAWN_GAP m of clear lane both ways (same road + direction), room to the end of the road, and to be clear of every junction box of its road
  spawn(ri, s) {
    const road = this.net.roads[ri], l = road.line, dir = this.rand() < 0.5 ? 1 : -1;
    const gap = road.art ? CFG.ART_GAP : CFG.SPAWN_GAP;
    if ((dir > 0 ? l.len - s : s) < gap) { this.stats.spawnRefused++; return false; }
    for (const o of this.cars) if (o.ri === ri && o.dir === dir && Math.abs(o.s - s) < gap) { this.stats.spawnRefused++; return false; }
    for (const sx of this.net.inter[ri]) if (Math.abs(sx - s) < CFG.JOUT + 4) { this.stats.spawnRefused++; return false; }
    if (this.spawnOk) { sample(l, s, this._t); if (!this.spawnOk(this._t.x, this._t.z)) return false; }
    if (this.C !== null && this.C.closed.length) { for (const k of [-30, 0, 30]) { sample(l, Math.max(0, Math.min(l.len, s + k)), this._t); if (this.isClosed(this._t.x, this._t.z)) return false; } }
    const r = this.rand(), type = r < 0.42 ? 0 : r < 0.72 ? 1 : r < 0.9 ? 2 : 3;
    const car = { id: this.nextId++, ri, s, dir, v: 0, tstop: -1, pause: 0, x: 0, z: 0, fx: 1, fz: 0, yaw: 0, type, len: CAR_DIM[type][0], wid: CAR_DIM[type][1],
      paint: (this.rand() * PAINT.length) | 0, blocked: 0, honked: false, target: 0, jsig: -1, ji: 0, holds: [], jdone: NOJ, jwait: 0, nxt: null, stall: 0, sw: 0, lw: 0, gb: 0,
      obsb: false, prox: null, dead: false, force: false, evac: 0, y: 0, gx: 1e9, gz: 1e9, acc: 0, scanT: this.rand() * 0.1, lane: 0, v0: 0, born: this.now };
    this.enter(car, ri); car.v = car.v0;
    const t = sample(l, s, this._t), td = travelDir(road, s, dir, t.fx, t.fz, this._t2), fx = td.fx, fz = td.fz;
    car.fx = fx; car.fz = fz; car.x = t.x + -fz * car.lane; car.z = t.z + fx * car.lane; car.yaw = Math.atan2(-fz, fx);
    if (this.groundFn) { car.y = this.groundFn(car.x, car.z, 0); car.gx = car.x; car.gz = car.z; }
    this.cars.push(car); this.stats.spawned++;
    return true;
  }
  enter(car, ri) {
    const r = this.net.roads[ri];
    car.ri = ri; car.v0 = r.main ? this.range(3, 5) : Math.min(13, V[r.cls]) * this.range(0.85, 1);
    car.lane = r.main ? 1.8 : Math.max(1.6, r.w / 4); car.target = car.v0;   // two opposing cars need 3.2 m between lane centres
  }
  drop(car) { this.release(car); const i = this.cars.indexOf(car); if (i >= 0) this.cars.splice(i, 1); }

  // ---- per-frame update ----
  update(dt, px, pz, obs) {
    if (!this.enabled || dt <= 0) return;
    this.px = px; this.pz = pz; this.now += dt; this.frame++;
    this.censusT -= dt;
    if (this.censusT <= 0) { this.censusT = 1; this.census(false); this.purge(); }
    if (this.C !== null && this.C.version !== this.CV) { this.CV = this.C.version; this.evacuate(); }
    this.obs = obs || EMPTY; this.rebuild();
    for (const car of this.cars) {
      if (car.dead) continue;
      const d2 = (car.x - px) ** 2 + (car.z - pz) ** 2;
      if (car.evac !== 0 && (d2 > 45 * 45 || this.now > car.evac)) { if (this.isClosed(car.x, car.z)) { car.dead = true; this.kill.push(car); continue; } car.evac = 0; }
      const rate = d2 > CFG.FAR_R ** 2 ? CFG.FAR_HZ : d2 > CFG.MID_R ** 2 ? CFG.MID_HZ : 0;
      car.acc += dt;
      if (rate > 0) { if (car.acc >= 1 / rate) { this.drive(car, car.acc, true); car.acc = 0; } }
      else { this.drive(car, car.acc, false); car.acc = 0; }
    }
    if (this.kill.length) { for (const c of this.kill) this.drop(c); this.kill.length = 0; }
  }
  rebuild() {
    this.obsGrid.clear(); const C = CFG.OBS_CELL;
    for (const o of this.obs) { const k = Math.floor(o.x / C) * 100003 + Math.floor(o.z / C); let a = this.obsGrid.get(k); if (!a) this.obsGrid.set(k, a = []); a.push(o); }
    this.lanes.clear(); this.bins.clear(); this.byId.clear();
    const B = CFG.CAR_BIN;
    for (const c of this.cars) {
      const k = Math.floor(c.x / B) * 100003 + Math.floor(c.z / B); let a = this.bins.get(k); if (!a) this.bins.set(k, a = []); a.push(c);
      const lk = c.ri * 2 + (c.dir > 0 ? 1 : 0); let b = this.lanes.get(lk); if (!b) this.lanes.set(lk, b = []); b.push(c);
      this.byId.set(c.id, c);
    }
  }
  proximity(car, fx, fz) {
    const B = CFG.CAR_BIN, cx = Math.floor(car.x / B), cz = Math.floor(car.z / B), rx = -fz, rz = fx;
    let best = B + 2, hit = null;
    for (let dx = -1; dx <= 1; dx++) for (let dz = -1; dz <= 1; dz++) for (const o of this.bins.get((cx + dx) * 100003 + cz + dz) || EMPTY) {
      if (o.id === car.id) continue;
      const ex = o.x - car.x, ez = o.z - car.z, fwd = ex * fx + ez * fz;
      if (fwd > 0.3 && fwd < best && Math.abs(ex * rx + ez * rz) < 2.4) { best = fwd; hit = o; }
    }
    return hit;
  }
  laneClear(key, s) { for (const o of this.lanes.get(key) || EMPTY) if (Math.abs(o.s - s) < 12) return false; return true; }
  waiting(jx, jz) {
    if (this.people && this.people(jx, jz, 7)) return true;
    return (jx - this.px) ** 2 + (jz - this.pz) ** 2 < 49;
  }

  drive(car, dt, far) {
    const net = this.net, r = net.roads[car.ri]; let l = r.line, dir = car.dir;
    let sig = car.ri * 2 + (dir > 0 ? 1 : 0);
    const t = this._t;
    car.scanT -= dt;
    if (far || car.scanT <= 0) {           // obstacle scan at 10 Hz per near car
      car.scanT = 0.1;
      sample(l, car.s, t);
      const fx = t.fx * dir, fz = t.fz * dir, rx = -fz, rz = fx;
      let target = car.v0, byPlayer = false;
      const C = CFG.OBS_CELL, cx = Math.floor(car.x / C), cz = Math.floor(car.z / C);
      for (let ox = -1; ox <= 1; ox++) for (let oz = -1; oz <= 1; oz++) for (const o of this.obsGrid.get((cx + ox) * 100003 + cz + oz) || EMPTY) {
        const dx = o.x - car.x, dz = o.z - car.z, fwd = dx * fx + dz * fz;
        if (fwd > 0.5 && fwd < 14 && Math.abs(dx * rx + dz * rz) < 1.7) { const lim = fwd < 6 ? 0 : car.v0 * (fwd - 6) / 8; if (lim < target) { target = lim; byPlayer = !!o.player; } }
      }
      car.target = target; car.prox = this.proximity(car, fx, fz); car.obsb = target < 0.5;
      if (this.C !== null && this.C.closed.length && car.evac === 0 && this.isClosed(car.x + fx * 16, car.z + fz * 16) && !this.isClosed(car.x, car.z)) {   // the street ahead is closed: turn round if the lane is clear, else wait
        if (this.laneClear(car.ri * 2 + (dir > 0 ? 0 : 1), car.s) && car.v < 9) { this.release(car); car.dir = -dir; dir = car.dir; sig = car.ri * 2 + (dir > 0 ? 1 : 0); car.nxt = null; car.jsig = -1; car.tstop = -1; }
        else target = 0;
        car.target = target; car.obsb = false;
      }
      car.blocked = byPlayer && target === 0 ? car.blocked + dt * 6 : 0;
      if (car.blocked > 3 && !car.honked) { car.honked = true; this.honks++; }
    }
    let v = car.v, s = car.s;
    let rem = dir > 0 ? l.len - s : s;
    if (car.nxt === null && rem < CFG.LOOK) this.plan(car);
    // --- leader: nearest car ahead in this lane, else in the lane of the road we turn onto
    let lead = null, leadD = Infinity;
    for (const o of this.lanes.get(sig) || EMPTY) {
      if (o.id === car.id) continue;
      const d = (o.s - s) * dir;
      if ((d > 0 || (d === 0 && o.id < car.id)) && d < leadD) { leadD = d; lead = o; }
    }
    const nx = car.nxt;
    if (lead === null && nx !== null && nx.ri >= 0 && rem < CFG.LOOK) {
      for (const o of this.lanes.get(nx.ri * 2 + (nx.dir > 0 ? 1 : 0)) || EMPTY) {
        const d = (o.s - nx.s0) * nx.dir;
        if (d > -car.len * 0.5 && rem + Math.max(d, 0) < leadD) { leadD = rem + Math.max(d, 0); lead = o; }
      }
    }
    const px = car.prox;   // the nearest car physically in front (any lane or road), found at 10 Hz: roads meeting at an angle, hairpins
    if (px !== null && !px.dead) {
      sample(l, s, t); const fwx = t.fx * dir, fwz = t.fz * dir, dx = px.x - car.x, dz = px.z - car.z, pf = dx * fwx + dz * fwz;
      if (pf > 0.3 && pf < leadD && pf < CFG.CAR_BIN + 2 && Math.abs(dx * -fwz + dz * fwx) < 2.4) { leadD = pf; lead = px; }
    }
    // --- junction reservation and stop lines
    let stopGap = Infinity, sigWait = false, sigLine = NaN, sigRed = false;
    const interR = net.inter[car.ri], n = interR.length;
    if (car.jsig !== sig) { car.jsig = sig; car.ji = dir > 0 ? lowerBound(interR, s - CFG.JOUT) : upperBound(interR, s + CFG.JOUT) - 1; }
    let ji = car.ji;
    if (dir > 0) { while (ji < n && interR[ji] < s - CFG.JOUT) ji++; } else { while (ji >= 0 && interR[ji] > s + CFG.JOUT) ji--; }
    car.ji = ji;
    let waiting = false;
    const holds = car.holds;
    for (let i = holds.length - 1; i >= 0; i--) {   // release the boxes this car has cleared
      const h = holds[i];
      const past = h.ri === car.ri ? (h.sx - s) * dir < -CFG.JOUT : (car.x - h.x) ** 2 + (car.z - h.z) ** 2 > CFG.JOUT ** 2;
      if (past) this.release(car, i);
    }
    let k = ji;
    while (k >= 0 && k < n) {   // boxes behind / at the car (hold them), then the first one ahead (stop line, reservation)
      const sx = interR[k], ahead = (sx - s) * dir, jk = net.interK[car.ri][k];
      if (this.holdsBox(car, jk)) {
        if (ahead > 0 && ahead < 30) for (const h of holds) if (h.k === jk) { h.ri = car.ri; h.sx = sx; const q = sample(l, sx, this._t2); h.x = q.x; h.z = q.z; }
        k += dir; continue;
      }
      let group = car.ri;   // through traffic of one road shares its junction, either way
      if (sx <= 0.05 || sx >= l.len - 0.05) {   // the end of the road: straight on into the next way (and back) shares, a turn is alone
        const ng = car.nxt;
        group = ng !== null && ng.ri >= 0 && ng.straight ? 1000000 + Math.min(car.ri, ng.ri) * 5000 + Math.max(car.ri, ng.ri) : -1 - (car.id & 0x3fffffff);
      }
      if (ahead <= 0) { k += dir; continue; }   // behind or at the centre and not held: cleared this box
      const lineGap = ahead - r.stopD[k * 2 + (dir > 0 ? 0 : 1)] - car.len / 2;   // the front bumper stops 8.9 m from the junction centre (further on a shallow arm: net.js stopD)
      const sg = this.signals ? this.signals.get(jk) : null;
      let stopSig = false;
      if (sg) {
        const st = sg.state(r.main, this.now);   // 0 red, 1 yellow, 2 green
        if (st === 0 && lineGap > -1.5) stopSig = true;
        else if (st === 1 && lineGap > v * v / 6 + 0.5) stopSig = true;
      }
      if (sg) { sigLine = lineGap; sigRed = sg.state(r.main, this.now) === 0; }
      if (stopSig) { stopGap = lineGap; sigWait = true; if (v < 0.3 && !car.sigCounted) { car.sigCounted = true; this.stats.sigStops++; } }
      else if (!sg && r.down && car.jdone !== jk) {   // downtown: a full stop behind the crosswalk, 2-4 s (more while people wait), then ask for the box
        stopGap = lineGap;
        if (lineGap < 1.2 && v < 1 && car.pause <= 0) {
          car.jdone = jk;
          const q = sample(l, sx, this._t2);
          car.pause = this.range(2, 4) + (this.waiting(q.x, q.z) ? 2 : 0);
        }
      } else if (lineGap < v * v / 10 + 1.5) {   // decide while a firm stop (5 m/s2) is still possible
        const exitOk = lead === null || lead.v > 3 || leadD - (car.len + lead.len) / 2 > ahead + CFG.JOUT + 1;
        if (car.force || this.tryLock(car, jk, group, exitOk, l, sx)) { car.jwait = 0; car.lw = 0; }
        else {
          stopGap = lineGap; waiting = true;
          if (v < 0.5) { car.lw += dt; if (car.lw > CFG.LINE_FORCE && (car.x - this.px) ** 2 + (car.z - this.pz) ** 2 < CFG.KEEP_R ** 2 && !car.force) { car.force = true; this.stats.forced++; } }   // starved at a busy node: near the player it is let through
          const jh = this.jl.get(jk);
          if (jh && this.now - jh.t < CFG.JAM_MAX * 0.5) car.jwait = 0;   // the box is still turning over: a queue, not a jam
          else if (v < 0.5) { car.jwait += dt; if (car.jwait > CFG.JAM_MAX) this.jam(car, jk); }
        }
      }
      break;
    }
    if (!waiting) { car.jwait = 0; if (car.v > 1) car.lw = 0; }
    // trail crossings: stop 6 m short of the corridor, 2 s, then go
    if (r.tc.length > 0 && car.pause <= 0) {
      for (const sx of r.tc) {
        const ahead = (sx - s) * dir;
        if (ahead > 0 && ahead < 60 && Math.abs(car.tstop - sx) > 0.1) {
          const tg = ahead - 6;
          if (tg < 1.2 && v < 1) { car.tstop = sx; car.pause = 2; } else if (tg < stopGap) stopGap = tg;
        }
      }
    }
    // --- longitudinal control (IDM), then the hard limits
    let vt = car.target;
    if (nx !== null && nx.ri >= 0 && nx.slow && rem < 60) vt = Math.min(vt, Math.sqrt(36 + 4 * Math.max(0, rem - 2)));
    let paused = false, acc;
    if (car.pause > 0) { car.pause -= dt; paused = true; acc = v > 0 ? -6 : 0; }
    else if (vt < 0.3) acc = v > 0 ? -6 : 0;
    else acc = Math.max(-6, CFG.IDM_A * (1 - Math.pow(v / vt, 4)));
    let brake = 0;
    if (lead !== null) brake = idm(v, leadD - (car.len + lead.len) / 2 - CFG.PAD, v - lead.v, CFG.IDM_S0, CFG.IDM_T);
    if (stopGap < Infinity) brake = Math.max(brake, idm(v, stopGap, v, 0.3, 0));
    acc = Math.min(CFG.IDM_A, Math.max(-9, acc - brake));
    let vn = Math.max(0, v + acc * dt), ds = 0.5 * (v + vn) * dt;
    if (lead !== null) {   // never closer than MIN_GAP bumper to bumper, whatever the model asked for
      const room = Math.max(0, leadD - (car.len + lead.len) / 2 - CFG.MIN_GAP - CFG.PAD);   // PAD: a bend in the road cuts the corner between two long cars
      if (ds > room) { ds = room; vn = Math.min(vn, ds / dt); }
    }
    if (stopGap < Infinity && ds > stopGap + 1.5) { ds = Math.max(0, stopGap + 1.5); vn = Math.min(vn, ds / dt); }
    // physical backstop: never drive into the footprint of a standing car (roads meeting at odd angles, kinks): hold until it moves (a car held 8 s squeezes by)
    if (CFG.GUARD && ds > 0.01 && car.gb < 8) {
      const nx = car.x + car.fx * ds, nz = car.z + car.fz * ds, B = CFG.CAR_BIN, cx = Math.floor(nx / B), cz = Math.floor(nz / B);
      let held = false;
      for (let a = -1; a <= 1 && !held; a++) for (let b = -1; b <= 1 && !held; b++) for (const o of this.bins.get((cx + a) * 100003 + cz + b) || EMPTY) {
        if (o.id === car.id || o.v > 0.5 || o.dead || Math.abs(o.x - nx) > 6.2 || Math.abs(o.z - nz) > 6.2) continue;
        if (obbOverlap({ x: nx, z: nz, yaw: car.yaw, len: car.len, wid: car.wid }, o, 0.1) && !obbOverlap(car, o, 0.1)) { held = true; break; }
      }
      if (held) { ds = 0; vn = 0; car.gb += dt; } else car.gb = Math.max(0, car.gb - dt * 0.5);
    } else if (car.gb >= 8) car.gb = Math.max(0, car.gb - dt * 0.25);
    if (sigRed && sigLine > -1.5 && sigLine - ds < -1.6) this.stats.redRuns++;   // (check_traffic: a car crossing its stop line on red)
    car.v = vn;
    // --- stalled cars: never for ever (a car waiting at a red light is not stalled, but not forever either)
    const far2 = (car.x - this.px) ** 2 + (car.z - this.pz) ** 2 > CFG.KEEP_R ** 2;
    if (vn < 0.3 && !paused && !car.obsb) {
      if (sigWait) { car.sw += dt; car.stall = 0; if (car.sw > CFG.SIG_KILL && far2 && !car.dead) { car.dead = true; this.stats.stallKill++; this.kill.push(car); } }
      else {
        car.stall += dt;
        if (car.stall > CFG.STALL_KILL && !car.dead && (car.stall > CFG.STALL_HARD || far2)) { car.dead = true; this.stats.stallKill++; this.kill.push(car); }
      }
    } else { car.stall = 0; car.sw = 0; }
    car.s += ds * dir;
    if (car.s < 0 || car.s > l.len) { this.nextRoad(car); l = net.roads[car.ri].line; }
    const q = sample(l, car.s, this._t), td = travelDir(net.roads[car.ri], car.s, car.dir, q.fx, q.fz, this._t2), fx = td.fx, fz = td.fz;
    car.fx = fx; car.fz = fz; car.x = q.x + -fz * car.lane; car.z = q.z + fx * car.lane; car.yaw = Math.atan2(-fz, fx);
    if (this.groundFn && ((car.x - car.gx) ** 2 + (car.z - car.gz) ** 2 > (far ? 36 : 1))) { car.gx = car.x; car.gz = car.z; car.y = this.groundFn(car.x, car.z, car.y); }
  }

  // may this car have the box at cluster jk? Cars of one road (either way) share it, a car that turns (or ends its road there) has it alone;
  // the longest waiter is served before newcomers of another group
  tryLock(car, jk, group, exitOk, l, sx) {
    const q = this.jq.get(jk);
    if (!exitOk) { if (q && q.id === car.id) this.jq.delete(jk); return false; }   // no room beyond the box: not a reason to make others wait
    const h = this.jl.get(jk);
    let free = !h || h.c.length === 0 || (h.g === group && group >= 0);
    if (!free && h && this.clearing(h, jk)) { free = true; h.g = group; }   // the holders are leaving the box before this car could reach it
    const conflict = !free;
    if (free && q && q.id !== car.id && q.g !== group && this.now - q.t > 1.5 && this.now - q.t < 9 && this.byId.has(q.id)) free = false;
    if (free) { this.grant(car, jk, group, l, sx); if (q && q.id === car.id) this.jq.delete(jk); }
    else if (conflict && (!q || q.id === car.id || this.now - q.t >= 9 || !this.byId.has(q.id))) this.jq.set(jk, { g: group, id: car.id, t: q && q.id === car.id ? q.t : this.now });
    return free;
  }
  clearing(h, jk) {
    const net = this.net;
    for (const id of h.c) {
      const o = this.byId.get(id); if (!o) continue;
      let rec = null; for (const x of o.holds) if (x.k === jk) rec = x;
      if (!rec) return false;
      const pastd = rec.ri === o.ri ? (o.s - rec.sx) * o.dir : Math.hypot(o.x - rec.x, o.z - rec.z);
      if (pastd < 1 || (CFG.JOUT - pastd) / Math.max(o.v, 0.5) > CFG.CLEAR_T) return false;
      const ir = net.inter[o.ri], ik = net.interK[o.ri];   // about to cross another box of this cluster: not leaving
      for (let i = 0; i < ir.length; i++) if (ik[i] === jk && (ir[i] - o.s) * o.dir > 0.5 && (ir[i] - o.s) * o.dir < 30) return false;
    }
    return true;
  }
  holdsBox(car, jk) { for (const h of car.holds) if (h.k === jk) return true; return false; }
  grant(car, jk, group, l, sx) {
    let h = this.jl.get(jk);
    if (!h) { h = { g: group, c: [], t: this.now }; this.jl.set(jk, h); } else if (h.c.length === 0) h.g = group;
    h.t = this.now; h.c.push(car.id);
    const q = sample(l, sx, this._t2);
    car.holds.push({ k: jk, ri: car.ri, sx, x: q.x, z: q.z });
  }
  release(car, i = -1) {
    const hs = car.holds;
    for (let j = hs.length - 1; j >= 0; j--) if (i < 0 || j === i) { const h = this.jl.get(hs[j].k); if (h) { const p = h.c.indexOf(car.id); if (p >= 0) h.c.splice(p, 1); } hs.splice(j, 1); }
  }
  // a car has waited JAM_MAX s at a junction line: out of sight it just goes away (and takes a long-stalled holder with it); near the player it is let through after JAM_FORCE s
  jam(car, jk) {
    const h = this.jl.get(jk), K2 = CFG.KEEP_R ** 2;
    if (h) for (const id of h.c.slice()) { const o = this.byId.get(id); if (o && !o.dead && o.v < 0.3 && o.stall > 3 && (o.x - this.px) ** 2 + (o.z - this.pz) ** 2 > K2) { o.dead = true; this.stats.holderKill++; this.kill.push(o); } }
    if (car.dead) return;
    if ((car.x - this.px) ** 2 + (car.z - this.pz) ** 2 > K2) { car.dead = true; this.stats.jamKill++; this.kill.push(car); }
    else if (car.jwait > CFG.JAM_FORCE) { car.force = true; this.stats.forced++; }
  }
  purge() {
    for (const [k, h] of this.jl) if (h.c.length === 0) this.jl.delete(k);
    for (const [k, q] of this.jq) if (this.now - q.t > 9) this.jq.delete(k);
  }
  // does the way leave vertex vi toward a closed street (its next 20 m are closed)?
  closedRoadStart(l, vi) { const o = {}; for (const k of [10, 20]) { const s = vi === 0 ? k : vi === l.n - 1 ? l.len - k : l.cum[vi] + k; sample(l, Math.max(0, Math.min(l.len, s)), o); if (this.isClosed(o.x, o.z)) return true; } return false; }
  // pick the road this car turns onto at the end of its own, ahead of time: its lane then has a leader across the joint
  plan(car) {
    const net = this.net, road = net.roads[car.ri], l = road.line;
    const ex = car.dir > 0 ? l.pts[2 * l.n - 2] : l.pts[0], ez = car.dir > 0 ? l.pts[2 * l.n - 1] : l.pts[1];
    const opts = (net.adj.get(vkey(ex, ez)) || EMPTY).filter(x => x[0] !== car.ri && !net.roads[x[0]].bad && !(this.C !== null && this.C.closed.length && this.isClosed(ex, ez) === false && this.closedRoadStart(net.roads[x[0]].line, x[1])));
    if (!opts.length) { car.nxt = { ri: -1 }; return; }
    const o = opts[(this.rand() * opts.length) | 0], nl = net.roads[o[0]].line;
    const ndir = o[1] === 0 ? 1 : (o[1] === nl.n - 1 ? -1 : (this.rand() < 0.5 ? 1 : -1));
    const a = sample(l, car.dir > 0 ? l.len : 0, this._t), toX = a.fx * car.dir, toZ = a.fz * car.dir;
    const b = sample(nl, nl.cum[o[1]], this._t2), inX = b.fx * ndir, inZ = b.fz * ndir, dot = toX * inX + toZ * inZ;
    car.nxt = { ri: o[0], dir: ndir, s0: nl.cum[o[1]], slow: dot < 0.8, straight: dot > 0.94 };
  }
  nextRoad(car) {
    if (car.nxt === null) this.plan(car);
    const nx = car.nxt; car.nxt = null;
    if (nx.ri < 0) { const l = this.net.roads[car.ri].line; car.dir = -car.dir; car.s = Math.min(l.len, Math.max(0, car.s)); return; }   // dead end: U-turn
    const okey = car.ri * 2 + (car.dir > 0 ? 1 : 0), ol = this.lanes.get(okey);
    if (ol) { const i = ol.indexOf(car); if (i >= 0) ol.splice(i, 1); }
    this.enter(car, nx.ri); car.dir = nx.dir;
    const nkey = car.ri * 2 + (car.dir > 0 ? 1 : 0); let nl = this.lanes.get(nkey); if (!nl) this.lanes.set(nkey, nl = []); nl.push(car);
    car.s = nx.s0; car.tstop = car.s; car.force = false; car.stall = 0;
  }
}
