// Greenville Bike Taxi (game/crowd/pedicab.gd), logic only (no THREE): 3 pedicabs roam the Main St loop; C (or the pause menu) opens the phone, pick a landmark, the nearest cab
// pedals to you (never more than REACH m away: 230 / 4.5 = 51 s < 60 s, a further cab starts REACH m out of sight), F boards, it rides you along roads and the trail (A* over the
// roads + trail chains) and charges Rabbit Bucks by distance (20 minimum) at drop-off. F while riding gets off early. Drivers and lines: data/content/rides.json.
import { makeLine, at } from './transit.js';
import { vkey } from './net.js';

export const TAXI = { V_ROAM: 3.5, V_RUN: 4.5, REACH: 230, MIN_FARE: 20, PER_KM: 20, LANE: 1.5, ROAM_LANE: 3.2, BOARD_R: 6, WAIT_S: 90, SEAT: [0, 0.56, 0.85] };

// A* over roads (not the trunk / motorway classes) + cycleways / pedestrian streets / trail chains; node = 0.1 m vertex key
export class Router {
  constructor(net, paths) {
    this.pos = []; this.adj = []; this.ids = new Map();
    const add = (x, z) => { const k = vkey(x, z); let id = this.ids.get(k); if (id === undefined) { id = this.pos.length / 2; this.ids.set(k, id); this.pos.push(x, z); this.adj.push([]); } return id; };
    const chain = (p) => { let prev = -1; for (let i = 0; i < p.length; i += 2) { const id = add(p[i], p[i + 1]); if (prev >= 0 && prev !== id) { const d = Math.hypot(this.pos[2 * id] - this.pos[2 * prev], this.pos[2 * id + 1] - this.pos[2 * prev + 1]); this.adj[prev].push(id, d); this.adj[id].push(prev, d); } prev = id; } };
    for (const r of net.roads) if (r.cls > 2) chain(r.line.pts);
    const nRoad = this.pos.length / 2;
    const ends = [];
    for (const p of paths) { if (p.p.length < 4) continue; ends.push([p.p[0], p.p[1]], [p.p[p.p.length - 2], p.p[p.p.length - 1]]); }
    for (const p of paths) chain(p.p);
    for (const e of ends) { const near = this.nearest(e[0], e[1], nRoad); if (near.d < 40) { const a = add(e[0], e[1]); if (near.id !== a) { this.adj[a].push(near.id, near.d); this.adj[near.id].push(a, near.d); } } }
    this.nRoad = nRoad;
  }
  nearest(x, z, limit = this.pos.length / 2) {
    let best = -1, bd = 1e18; const p = this.pos;
    for (let i = 0; i < limit; i++) { const d = (p[2 * i] - x) ** 2 + (p[2 * i + 1] - z) ** 2; if (d < bd) { bd = d; best = i; } }
    return { id: best, d: Math.sqrt(bd) };
  }
  // returns a flat [x,z,...] point list from a to b (a, then graph points, then b)
  route(ax, az, bx, bz) {
    const s = this.nearest(ax, az).id, t = this.nearest(bx, bz).id, n = this.pos.length / 2, p = this.pos;
    const g = new Float64Array(n).fill(Infinity), from = new Int32Array(n).fill(-1), done = new Uint8Array(n);
    const heap = [[0, s]]; g[s] = 0;
    const h = (i) => Math.hypot(p[2 * i] - p[2 * t], p[2 * i + 1] - p[2 * t + 1]);
    const push = (it) => { heap.push(it); let i = heap.length - 1; while (i > 0) { const q = (i - 1) >> 1; if (heap[q][0] <= heap[i][0]) break; [heap[q], heap[i]] = [heap[i], heap[q]]; i = q; } };
    const pop = () => { const top = heap[0], last = heap.pop(); if (heap.length) { heap[0] = last; let i = 0; for (;;) { let l = 2 * i + 1, r = l + 1, m = i; if (l < heap.length && heap[l][0] < heap[m][0]) m = l; if (r < heap.length && heap[r][0] < heap[m][0]) m = r; if (m === i) break; [heap[m], heap[i]] = [heap[i], heap[m]]; i = m; } } return top; };
    while (heap.length) {
      const [, u] = pop(); if (done[u]) continue; done[u] = 1; if (u === t) break;
      const a = this.adj[u]; for (let k = 0; k < a.length; k += 2) { const v = a[k], nd = g[u] + a[k + 1]; if (nd < g[v]) { g[v] = nd; from[v] = u; push([nd + h(v), v]); } }
    }
    const ids = [];
    if (from[t] >= 0 || s === t) { for (let v = t; v >= 0; v = from[v]) { ids.push(v); if (v === s) break; } ids.reverse(); }
    const out = []; for (const v of ids) out.push(p[2 * v], p[2 * v + 1]);
    return [ax, az].concat(out, [bx, bz]);
  }
}

export class Cab {
  constructor(i, driver, loop) {
    this.i = i; this.name = driver.name; this.lines = driver; this.state = 'roam'; this.line = loop; this.s = (i + 0.5) * loop.len / 3; this.v = TAXI.V_ROAM; this.lane = TAXI.ROAM_LANE;
    this.x = 0; this.z = 0; this.fx = 1; this.fz = 0; this.wheel = 0; this.moving = true; this.t = {}; this.pose();
  }
  pose() { at(this.line, this.s, this.t); this.fx = this.t.fx; this.fz = this.t.fz; this.x = this.t.x - this.fz * this.lane; this.z = this.t.z + this.fx * this.lane; }
  heading() { return Math.atan2(this.fx, -this.fz); }
}

const tail = (pts, keep) => {   // the last `keep` metres of a point list
  const l = makeLine(pts), from = Math.max(0, l.len - keep), o = {}; at(l, from, o);
  const out = [o.x, o.z]; for (let i = 0; i < l.n; i++) if (l.cum[i] > from) out.push(l.pts[2 * i], l.pts[2 * i + 1]); return out;
};

export class Taxi {
  // env: { router, loop: makeLine, drivers, landmarks: [{id,name,x,z}], bucks(): number, spend(n), say(text), msg(text), player() -> {x,z}, exitSpot(cab) -> {x,z} | null, dropRider({x,z}), event(type) }
  constructor(env) {
    this.env = env; this.router = env.router; this.loop = env.loop; this.cabs = env.drivers.slice(0, 3).map((d, i) => new Cab(i, d, env.loop));
    this.job = null; this.ridesDone = 0; this.lastFare = 0; this.rng = 5; this.state = 'idle';
  }
  rand() { this.rng = (Math.imul(this.rng, 1664525) + 1013904223) >>> 0; return this.rng / 4294967296; }
  get riding() { return !!this.job && this.job.state === 'ride'; }
  destinations(px, pz) {
    const seen = new Set(), out = [];
    for (const l of this.env.landmarks) { const d = Math.hypot(l.x - px, l.z - pz); if (d > 150 && d < 5000 && !seen.has(l.name)) { seen.add(l.name); out.push({ id: l.id, name: l.name, d, fare: Math.max(TAXI.MIN_FARE, Math.round(d * 1.3 / 1000 * TAXI.PER_KM)) }); } }
    return out.sort((a, b) => a.d - b.d).slice(0, 10);
  }
  // "" when a cab is on its way, else why not
  call(destId) {
    const e = this.env, p = e.player(), dest = e.landmarks.find(l => l.id === destId);
    if (!dest) return 'No such place.';
    if (this.job) return 'A Bike Taxi is already on its way.';
    if (e.bucks() >= 0 && e.bucks() < TAXI.MIN_FARE) return `A Bike Taxi ride is at least ${TAXI.MIN_FARE} Rabbit Bucks.`;
    const free = this.cabs.filter(c => c.state === 'roam');
    if (!free.length) return 'All Bike Taxis are busy.';
    free.sort((a, b) => Math.hypot(a.x - p.x, a.z - p.z) - Math.hypot(b.x - p.x, b.z - p.z));
    const cab = free[0];
    let pts = this.router.route(cab.x, cab.z, p.x, p.z);
    if (makeLine(pts).len > TAXI.REACH) pts = tail(pts, TAXI.REACH);   // start out of sight, REACH m before the pickup
    const line = makeLine(pts);
    Object.assign(cab, { state: 'dispatch', line, s: 0, v: TAXI.V_RUN, lane: TAXI.LANE });
    this.job = { cab, dest, state: 'dispatch', t: 0, fare: 0 };
    e.msg(`${cab.name} from Greenville Bike Taxi is on the way (about ${Math.ceil(line.len / TAXI.V_RUN)} s).`); this.state = 'dispatch'; e.event && e.event('dispatch');
    return '';
  }
  // F: board the waiting cab (within BOARD_R), or get off early while riding
  use() {
    const e = this.env, p = e.player(), j = this.job;
    if (j && j.state === 'ride') { this.finish(j.cab, true); return true; }
    if (!j || j.state !== 'wait' || Math.hypot(p.x - j.cab.x, p.z - j.cab.z) > TAXI.BOARD_R) return false;
    const cab = j.cab, pts = this.router.route(cab.x, cab.z, j.dest.x, j.dest.z), line = makeLine(pts);
    Object.assign(cab, { line, s: 0, v: TAXI.V_RUN, state: 'ride', lane: TAXI.LANE });
    j.fare = Math.max(TAXI.MIN_FARE, Math.round(line.len / 1000 * TAXI.PER_KM)); j.state = 'ride'; j.t = 0; this.state = 'ride';
    e.msg(`Riding to ${j.dest.name} with ${cab.name} (${j.fare} Rabbit Bucks). F to get off.`); e.event && e.event('ride');
    return true;
  }
  // near a waiting cab: for the prompt
  waitingNear() { const j = this.job, p = this.env.player(); return !!j && j.state === 'wait' && Math.hypot(p.x - j.cab.x, p.z - j.cab.z) <= TAXI.BOARD_R + 4; }
  say(cab, kind) { const ls = cab.lines[kind] || []; if (ls.length) { const t = ls[(this.rand() * ls.length) | 0]; this.env.say(`${cab.name}: ${t}`); } }
  finish(cab, early) {
    const e = this.env, j = this.job; if (!j) return;
    const exit = e.exitSpot ? e.exitSpot(cab) : { x: cab.x + 4, z: cab.z };
    if (!exit) { e.msg('Bike Taxi needs a safe roadside stop before you can exit.'); return; }
    let fare = early ? Math.max(TAXI.MIN_FARE, Math.round(cab.s / 1000 * TAXI.PER_KM)) : j.fare;
    if (e.bucks() >= 0) fare = Math.min(fare, e.bucks());
    e.spend(fare); this.lastFare = fare; this.ridesDone++;
    e.dropRider(exit);
    this.say(cab, 'dropoff');
    e.msg(early ? `Exited Bike Taxi on foot beside the road (-${fare} Rabbit Bucks).` : `Arrived at ${j.dest.name}. Fare ${fare} Rabbit Bucks.`);
    this.job = null; this.state = 'done'; e.event && e.event('done');
    this.home(cab);
  }
  home(cab) {   // head back to Main St, then roam
    const loop = this.loop, o = {}; at(loop, loop.len * 0.25, o);
    const line = makeLine(this.router.route(cab.x, cab.z, o.x, o.z));
    Object.assign(cab, { state: 'return', line, s: 0, v: TAXI.V_RUN, lane: TAXI.LANE });
  }
  arrive(cab) {
    const e = this.env;
    if (cab.state === 'return') {
      const loop = this.loop; let best = 0, bd = 1e18;
      for (let i = 0; i < loop.n; i++) { const d = (loop.pts[2 * i] - cab.x) ** 2 + (loop.pts[2 * i + 1] - cab.z) ** 2; if (d < bd) { bd = d; best = loop.cum[i]; } }
      Object.assign(cab, { state: 'roam', line: loop, lane: TAXI.ROAM_LANE, v: TAXI.V_ROAM, s: best }); return;
    }
    const j = this.job; if (!j || j.cab !== cab) return;
    if (j.state === 'dispatch') { cab.state = 'wait'; j.state = 'wait'; j.t = 0; this.say(cab, 'pickup'); e.msg(`Your Bike Taxi is here (F to board, to ${j.dest.name}).`); this.state = 'wait'; e.event && e.event('wait'); }
    else if (j.state === 'ride') this.finish(cab, false);
  }
  update(dt) {
    for (const cab of this.cabs) {
      cab.moving = true;
      if (cab.state === 'roam') cab.s = (cab.s + TAXI.V_ROAM * dt) % cab.line.len;
      else if (cab.state === 'dispatch' || cab.state === 'ride' || cab.state === 'return') { cab.s = Math.min(cab.s + cab.v * dt, cab.line.len); if (cab.s >= cab.line.len) this.arrive(cab); }
      else cab.moving = false;
      cab.pose();
      cab.wheel += (cab.moving ? (cab.state === 'roam' ? TAXI.V_ROAM : cab.v) : 0) * dt;
    }
    const j = this.job;
    if (j) { j.t += dt; if (j.state === 'wait' && j.t > TAXI.WAIT_S) { this.env.msg("The Bike Taxi couldn't wait any longer."); this.home(j.cab); this.job = null; this.state = 'idle'; } }
  }
}
