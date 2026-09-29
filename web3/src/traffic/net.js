// Road network for the traffic sim (port of game/crowd/traffic.gd setup / _cluster + crowd/geo.gd helpers). Pure: no THREE, no DOM, runs under Node.
// Data: public/data/traffic.json (tools/roadnet.mjs) -> roads {c: class 1..8, m: 1 Main St | 2 arterial, bad, tc: trail crossings, p: [x,z,...]}.
// Directions: a lane is one road in one direction; travel direction f = tangent * dir, right-hand lane offset = right(f) = (-fz, fx) (facing north (0,-1) -> east).

export const V = { 1: 22, 2: 13, 3: 13, 4: 13, 5: 13, 6: 10, 7: 11, 8: 5 };                 // m/s by class (traffic.gd V, capped 13 off the motorway)
export const ROAD_W = { 1: 12, 2: 11, 3: 10, 4: 9, 5: 8, 6: 6.5, 7: 6, 8: 5 };               // the tile builder's carriageway widths (tileworker WID)
export const CLUSTER_R = 22;
export const DOWNTOWN = 1500;

export const vkey = (x, z) => (Math.round(x * 10) + 60000) * 200000 + (Math.round(z * 10) + 60000);

export function makeLine(pts) {                   // pts: flat [x,z,...]
  const n = pts.length / 2, cum = new Float64Array(n);
  for (let i = 1; i < n; i++) cum[i] = cum[i - 1] + Math.hypot(pts[2 * i] - pts[2 * i - 2], pts[2 * i + 1] - pts[2 * i - 1]);
  return { pts: Float64Array.from(pts), cum, len: cum[n - 1], n };
}
export function segAt(l, s) {                     // segment index containing arc length s
  const c = l.cum; let lo = 0, hi = l.n - 1;
  while (hi - lo > 1) { const m = (lo + hi) >> 1; if (c[m] < s) lo = m; else hi = m; }
  return lo;
}
// position and unit tangent at arc length s -> out {x,z,fx,fz}
export function sample(l, s, out) {
  const i = Math.min(l.n - 2, Math.max(0, segAt(l, s))), p = l.pts, d = l.cum[i + 1] - l.cum[i] || 1e-3;
  const u = Math.min(1, Math.max(0, (s - l.cum[i]) / d));
  const dx = p[2 * i + 2] - p[2 * i], dz = p[2 * i + 3] - p[2 * i + 1], L = Math.hypot(dx, dz) || 1;
  out.x = p[2 * i] + dx * u; out.z = p[2 * i + 1] + dz * u; out.fx = dx / L; out.fz = dz / L;
  return out;
}

export class Net {
  constructor(data) {
    this.ms = data.ms; this.roads = []; this.adj = new Map(); this.artRoads = [];
    for (const r of data.roads) {
      const l = makeLine(r.p);
      if (l.n < 2 || l.len < 2) continue;
      const mid = sample(l, l.len / 2, {});
      const road = { line: l, cls: r.c, main: !!(r.m & 1), art: !!(r.m & 2), bad: !!r.bad, tc: r.tc || [], w: ROAD_W[r.c] || 6,
        down: r.c !== 1 && Math.hypot(mid.x - this.ms[0], mid.z - this.ms[1]) < DOWNTOWN };
      if (l.len > 30 && Math.hypot(l.pts[0] - l.pts[2 * l.n - 2], l.pts[1] - l.pts[2 * l.n - 1]) < 20) road.bad = true;   // a loop / cul-de-sac ring: its ends overlap (no cars)
      road.ri = this.roads.length; this.roads.push(road);
      if (road.art) this.artRoads.push(road.ri);
    }
    for (const road of this.roads) {
      const l = road.line;
      for (let vi = 0; vi < l.n; vi++) {
        const k = vkey(l.pts[2 * vi], l.pts[2 * vi + 1]);
        let e = this.adj.get(k); if (!e) this.adj.set(k, e = []);
        e.push([road.ri, vi]);
      }
    }
    // way-to-way joins (two road ends meeting): the lane direction near the joint is the bisector of both ways so both lanes meet at one point (no jump at a 30 degree kink)
    const tmp = {};
    for (const road of this.roads) {
      road.endJ = [null, null];
      const l = road.line;
      for (const e of [0, 1]) {
        const vi = e ? l.n - 1 : 0, ent = this.adj.get(vkey(l.pts[2 * vi], l.pts[2 * vi + 1]));
        if (!ent || ent.length !== 2) continue;
        const o = ent.find(x => x[0] !== road.ri); if (!o) continue;
        const nb = this.roads[o[0]], nl = nb.line; if (o[1] !== 0 && o[1] !== nl.n - 1) continue;
        const jx = l.pts[2 * vi], jz = l.pts[2 * vi + 1];
        const away = (line, atEnd) => { const t = sample(line, atEnd ? Math.max(0, line.len - 6) : Math.min(line.len, 6), tmp); const dx = t.x - jx, dz = t.z - jz, L = Math.hypot(dx, dz) || 1; return [dx / L, dz / L]; };
        const as = away(l, e === 1), an = away(nl, o[1] !== 0);
        const bx = as[0] - an[0], bz = as[1] - an[1], L = Math.hypot(bx, bz);
        if (L > 0.05) road.endJ[e] = [bx / L, bz / L];
      }
    }
    // junction vertices: 3+ ways meet, or 2 where at least one passes through (a T or a crossing); joins of two road ends are not junctions
    this.inter = []; this.interK = []; this.junctions = new Map();
    for (const road of this.roads) {
      const l = road.line, out = [], keys = [], verts = [];
      for (let vi = 0; vi < l.n; vi++) {
        const e = this.adj.get(vkey(l.pts[2 * vi], l.pts[2 * vi + 1]));
        const interior = vi > 0 && vi < l.n - 1;
        if (e.length >= 3 || (e.length === 2 && (interior || e.some(x => x[1] > 0 && x[1] < this.roads[x[0]].line.n - 1)))) { out.push(l.cum[vi]); keys.push(vkey(l.pts[2 * vi], l.pts[2 * vi + 1])); verts.push(vi); }
      }
      this.inter.push(Float64Array.from(out)); this.interK.push(keys); road.iv = verts;
    }
    this.cluster();
    this.buildJunctions();
  }
  // junctions within CLUSTER_R of each other (transitively) share one reservation key (two boxes 12 m apart deadlock otherwise)
  cluster() {
    const pts = new Map();
    for (const road of this.roads) { const ks = this.interK[road.ri], l = road.line; ks.forEach((k, i) => { if (!pts.has(k)) { const vi = road.iv[i]; pts.set(k, [l.pts[2 * vi], l.pts[2 * vi + 1]]); } }); }
    const grid = new Map(), cell = (x, z) => Math.floor(x / CLUSTER_R) * 100003 + Math.floor(z / CLUSTER_R);
    for (const [k, p] of pts) { const c = cell(p[0], p[1]); let a = grid.get(c); if (!a) grid.set(c, a = []); a.push(k); }
    const parent = new Map(); for (const k of pts.keys()) parent.set(k, k);
    const find = (a) => { while (parent.get(a) !== a) { parent.set(a, parent.get(parent.get(a))); a = parent.get(a); } return a; };
    for (const [k, p] of pts) {
      const cx = Math.floor(p[0] / CLUSTER_R), cz = Math.floor(p[1] / CLUSTER_R);
      for (let dx = -1; dx <= 1; dx++) for (let dz = -1; dz <= 1; dz++) for (const o of grid.get((cx + dx) * 100003 + cz + dz) || []) {
        if (o === k) continue; const q = pts.get(o);
        if ((q[0] - p[0]) ** 2 + (q[1] - p[1]) ** 2 < CLUSTER_R * CLUSTER_R) { const a = find(k), b = find(o); if (a !== b) parent.set(a, b); }
      }
    }
    for (const ks of this.interK) for (let i = 0; i < ks.length; i++) ks[i] = find(ks[i]);
    this.ptsOf = pts;
  }
  // per cluster: centre, and arms {ri, s (junction vertex), fx, fz (unit vector pointing AWAY from the junction along the way), main, cls, w}
  buildJunctions() {
    const J = this.junctions, tmp = {};
    for (const road of this.roads) {
      const l = road.line;
      this.interK[road.ri].forEach((ck, i) => {
        const vi = road.iv[i], s = l.cum[vi], x = l.pts[2 * vi], z = l.pts[2 * vi + 1];
        let j = J.get(ck); if (!j) J.set(ck, j = { k: ck, x: 0, z: 0, n: 0, arms: [], verts: new Set() });
        const vk = vkey(x, z); if (!j.verts.has(vk)) { j.verts.add(vk); j.x += x; j.z += z; j.n++; }
        const add = (ds) => { const t = sample(l, Math.min(l.len, Math.max(0, s + ds * 6)), tmp); const dx = t.x - x, dz = t.z - z; const L = Math.hypot(dx, dz) || 1; j.arms.push({ ri: road.ri, s, vx: x, vz: z, fx: dx / L, fz: dz / L, main: road.main, cls: road.cls, w: road.w, ds }); };
        if (s > 1) add(-1);
        if (s < l.len - 1) add(1);
      });
    }
    for (const j of J.values()) { j.x /= j.n; j.z /= j.n; }
    // stop line for a car approaching along a way to its junction vertex: the front bumper stops DT_STOP + 0.9 m out, further when another arm leaves at a shallow angle
    // (a waiting car would sit in that arm's lane): d = 3.6 / sin(angle), capped at 24 m
    for (const road of this.roads) road.stopD = new Float64Array(road.iv.length * 2).fill(8.9);
    for (const j of J.values()) for (const a of j.arms) {
      let min = Math.PI;
      for (const b of j.arms) { if (b === a || b.ri === a.ri) continue; min = Math.min(min, Math.acos(Math.max(-1, Math.min(1, a.fx * b.fx + a.fz * b.fz)))); }
      if (min > 1.2) continue;
      const road = this.roads[a.ri], i = road.iv.findIndex(v => road.line.cum[v] === a.s);
      if (i >= 0) { const k = i * 2 + (a.ds > 0 ? 1 : 0); road.stopD[k] = Math.max(road.stopD[k], Math.min(24, 3.6 / Math.sin(Math.max(min, 0.15)))); }
    }
  }
  // nearest road distance from a point (cars, lots): brute grid built lazily
  nearRoad(x, z, r) {
    if (!this._g) { this._g = new Map(); for (const road of this.roads) { const l = road.line; for (let i = 0; i < l.n - 1; i++) { const cx0 = Math.floor(Math.min(l.pts[2 * i], l.pts[2 * i + 2]) / 32), cx1 = Math.floor(Math.max(l.pts[2 * i], l.pts[2 * i + 2]) / 32), cz0 = Math.floor(Math.min(l.pts[2 * i + 1], l.pts[2 * i + 3]) / 32), cz1 = Math.floor(Math.max(l.pts[2 * i + 1], l.pts[2 * i + 3]) / 32); for (let a = cx0; a <= cx1; a++) for (let b = cz0; b <= cz1; b++) { const k = a * 100003 + b; let e = this._g.get(k); if (!e) this._g.set(k, e = []); e.push(road.ri, i); } } } }
    const cx = Math.floor(x / 32), cz = Math.floor(z / 32); let best = 1e9;
    for (let a = -1; a <= 1; a++) for (let b = -1; b <= 1; b++) { const e = this._g.get((cx + a) * 100003 + cz + b); if (!e) continue; for (let k = 0; k < e.length; k += 2) { const l = this.roads[e[k]].line, i = e[k + 1]; const ax = l.pts[2 * i], az = l.pts[2 * i + 1], dx = l.pts[2 * i + 2] - ax, dz = l.pts[2 * i + 3] - az, l2 = dx * dx + dz * dz || 1e-9; const u = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / l2)); const d = Math.hypot(ax + dx * u - x, az + dz * u - z) - this.roads[e[k]].w / 2; if (d < best) best = d; } }
    return best;
  }
}
