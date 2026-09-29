// KGMU airport logic (pure, no THREE): taxiway graph, routes, parked stands and the scheduled AI aircraft (port of game/world/airport.gd's cycle:
// parked -> taxi_out -> line_up -> takeoff -> climb -> away -> approach -> landing -> taxi_in), extended with keep-clear rules so it never overlaps the rider,
// a parked plane or a building. Frame: game metres (x east, z south); heading h means forward = (sin h, -cos h).
const hyp = Math.hypot, TAU = Math.PI * 2;
export const hdgOf = (dx, dz) => Math.atan2(dx, -dz);
const angDiff = (a, b) => { let d = (b - a) % TAU; if (d > Math.PI) d -= TAU; if (d < -Math.PI) d += TAU; return d; };

export class Path {
  constructor(pts) { this.p = pts; this.c = [0]; for (let i = 1; i < pts.length; i++) this.c.push(this.c[i - 1] + hyp(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1])); this.len = this.c[this.c.length - 1]; }
  at(s) {
    s = Math.max(0, Math.min(this.len, s)); const c = this.c; let lo = 0, hi = c.length - 1;
    while (hi - lo > 1) { const m = (lo + hi) >> 1; if (c[m] <= s) lo = m; else hi = m; }
    const a = this.p[lo], b = this.p[hi], L = c[hi] - c[lo] || 1, u = (s - c[lo]) / L;
    return { x: a[0] + (b[0] - a[0]) * u, z: a[1] + (b[1] - a[1]) * u, h: hdgOf(b[0] - a[0], b[1] - a[1]) };
  }
  // nearest point: {s, d, x, z}
  project(x, z) {
    let best = { d: 1e12, s: 0, x: 0, z: 0 };
    for (let i = 1; i < this.p.length; i++) {
      const a = this.p[i - 1], b = this.p[i], ex = b[0] - a[0], ez = b[1] - a[1], l2 = ex * ex + ez * ez || 1; let u = ((x - a[0]) * ex + (z - a[1]) * ez) / l2; u = Math.max(0, Math.min(1, u));
      const qx = a[0] + ex * u, qz = a[1] + ez * u, d = hyp(x - qx, z - qz); if (d < best.d) best = { d, s: this.c[i - 1] + u * Math.sqrt(l2), x: qx, z: qz };
    }
    return best;
  }
  reversed() { return new Path(this.p.slice().reverse()); }
  slice(s0, s1) { const out = [], a = Math.min(s0, s1), b = Math.max(s0, s1); const p0 = this.at(a); out.push([p0.x, p0.z]); for (let i = 0; i < this.p.length; i++) if (this.c[i] > a + 1e-3 && this.c[i] < b - 1e-3) out.push(this.p[i]); const p1 = this.at(b); out.push([p1.x, p1.z]); return s0 <= s1 ? out : out.reverse(); }
}
// round the corners of a polyline (quadratic Bezier between points r metres either side of each vertex) so an aircraft can follow it
export function smooth(pts, r = 10, n = 6) {
  if (pts.length < 3) return pts.slice();
  const out = [pts[0]];
  for (let i = 1; i < pts.length - 1; i++) {
    const a = pts[i - 1], b = pts[i], c = pts[i + 1], la = hyp(b[0] - a[0], b[1] - a[1]), lc = hyp(c[0] - b[0], c[1] - b[1]); if (la < 1e-3 || lc < 1e-3) continue;
    const k = Math.min(r, la * 0.45, lc * 0.45), p0 = [b[0] + (a[0] - b[0]) * k / la, b[1] + (a[1] - b[1]) * k / la], p1 = [b[0] + (c[0] - b[0]) * k / lc, b[1] + (c[1] - b[1]) * k / lc];
    for (let j = 0; j <= n; j++) { const t = j / n, u = 1 - t; out.push([u * u * p0[0] + 2 * u * t * b[0] + t * t * p1[0], u * u * p0[1] + 2 * u * t * b[1] + t * t * p1[1]]); }
  }
  out.push(pts[pts.length - 1]); return out;
}

// ---- taxiway graph ----
export function buildGraph(taxiways, runways) {
  const P = [], adj = [], cells = new Map(), K = 3;
  const ck = (x, z) => Math.floor(x / K) + ',' + Math.floor(z / K);
  const link = (a, b) => { if (a === b) return; const d = hyp(P[a][0] - P[b][0], P[a][1] - P[b][1]); if (!adj[a].some(e => e[0] === b)) { adj[a].push([b, d]); adj[b].push([a, d]); } };
  const node = (x, z) => {
    const cx = Math.floor(x / K), cz = Math.floor(z / K);
    for (let dx = -1; dx <= 1; dx++) for (let dz = -1; dz <= 1; dz++) for (const j of cells.get((cx + dx) + ',' + (cz + dz)) || []) if (hyp(P[j][0] - x, P[j][1] - z) < K) return j;
    const id = P.length; P.push([x, z]); adj.push([]); const k = ck(x, z); if (!cells.has(k)) cells.set(k, []); cells.get(k).push(id); return id;
  };
  const ends = [];
  taxiways.forEach((line, li) => { let prev = -1; line.forEach((q, i) => { const id = node(q[0], q[1]); if (prev >= 0) link(prev, id); prev = id; if (i === 0 || i === line.length - 1) ends.push([id, li]); }); });
  // T-junctions: a way end within 5 m of another way's segment joins it
  const segs = []; taxiways.forEach((line, li) => { for (let i = 1; i < line.length; i++) segs.push([li, line[i - 1], line[i]]); });
  for (const [id, li] of ends) {
    let best = null;
    for (const [sl, a, b] of segs) {
      if (sl === li) continue; const ex = b[0] - a[0], ez = b[1] - a[1], l2 = ex * ex + ez * ez || 1; let u = ((P[id][0] - a[0]) * ex + (P[id][1] - a[1]) * ez) / l2; u = Math.max(0, Math.min(1, u));
      const qx = a[0] + ex * u, qz = a[1] + ez * u, d = hyp(P[id][0] - qx, P[id][1] - qz); if (d < 5 && (!best || d < best.d)) best = { d, qx, qz, a, b };
    }
    if (best) { const q = node(best.qx, best.qz), na = node(best.a[0], best.a[1]), nb = node(best.b[0], best.b[1]); link(id, q); link(q, na); link(q, nb); }
  }
  // runway joins: a taxi vertex within 20 m of a runway centre line gets a node on the line
  const joins = [];
  runways.forEach((rw, ri) => {
    const path = new Path(rw.pts);
    for (let i = 0, n = P.length; i < n; i++) {
      const pr = path.project(P[i][0], P[i][1]); if (pr.d > 20 || pr.d < 0.5) continue;
      const j = P.length; P.push([pr.x, pr.z]); adj.push([]); link(i, j); joins.push({ node: j, rw: ri, s: pr.s, d: pr.d });
    }
  });
  return { P, adj, joins };
}
export function nearestNode(g, x, z, maxD = 1e9) { let b = -1, bd = maxD; for (let i = 0; i < g.P.length; i++) { const d = hyp(g.P[i][0] - x, g.P[i][1] - z); if (d < bd) { bd = d; b = i; } } return b; }
// Dijkstra from `from` to the nearest node of `goals` (Set); returns {ids, dist} or null
export function shortest(g, from, goals) {
  const dist = new Float64Array(g.P.length).fill(Infinity), prev = new Int32Array(g.P.length).fill(-1), done = new Uint8Array(g.P.length); dist[from] = 0;
  for (;;) {
    let u = -1, ud = Infinity; for (let i = 0; i < dist.length; i++) if (!done[i] && dist[i] < ud) { ud = dist[i]; u = i; }
    if (u < 0) return null; if (goals.has(u)) { const ids = []; for (let v = u; v >= 0; v = prev[v]) ids.push(v); return { ids: ids.reverse(), dist: ud }; }
    done[u] = 1; for (const [v, d] of g.adj[u]) if (dist[u] + d < dist[v]) { dist[v] = dist[u] + d; prev[v] = u; }
  }
}

export function dijkstra(g, from) {
  const dist = new Float64Array(g.P.length).fill(Infinity), prev = new Int32Array(g.P.length).fill(-1), done = new Uint8Array(g.P.length); dist[from] = 0;
  for (;;) {
    let u = -1, ud = Infinity; for (let i = 0; i < dist.length; i++) if (!done[i] && dist[i] < ud) { ud = dist[i]; u = i; }
    if (u < 0) break; done[u] = 1; for (const [v, d] of g.adj[u]) if (dist[u] + d < dist[v]) { dist[v] = dist[u] + d; prev[v] = u; }
  }
  return { dist, prev, ids(to) { const ids = []; for (let v = to; v >= 0; v = prev[v]) ids.push(v); return ids.reverse(); } };
}
// how good a runway join is: take-off run ahead >= 500 m and a landing roll behind >= 260 m in the better direction
export function joinScore(rpLen, s) { const a = (d) => Math.min((d > 0 ? rpLen - s : s) / 500, (d > 0 ? s : rpLen - s) / 260); return Math.max(a(1), a(-1)); }

// ---- geometry helpers ----
export const polyArea = (p) => { let a = 0; for (let i = 0, j = p.length - 1; i < p.length; j = i++) a += (p[j][0] * p[i][1] - p[i][0] * p[j][1]); return a / 2; };
export const centroid = (p) => { let x = 0, z = 0; for (const q of p) { x += q[0]; z += q[1]; } return [x / p.length, z / p.length]; };
export function inPoly(p, x, z) { let ins = false; for (let i = 0, j = p.length - 1; i < p.length; j = i++) if ((p[i][1] > z) !== (p[j][1] > z) && x < (p[j][0] - p[i][0]) * (z - p[i][1]) / (p[j][1] - p[i][1]) + p[i][0]) ins = !ins; return ins; }
export function distToPoly(p, x, z) { let b = 1e12; for (let i = 0; i < p.length; i++) { const a = p[i], c = p[(i + 1) % p.length], ex = c[0] - a[0], ez = c[1] - a[1], l2 = ex * ex + ez * ez || 1; let u = ((x - a[0]) * ex + (z - a[1]) * ez) / l2; u = Math.max(0, Math.min(1, u)); b = Math.min(b, hyp(x - a[0] - ex * u, z - a[1] - ez * u)); } return b; }
// oriented bounding box of a polygon by its longest edge: {cx, cz, yaw (along the long axis), w (along), d (across), fill (area / box area)}
export function obb(p) {
  let best = null;
  for (let i = 0; i < p.length; i++) {
    const a = p[i], b = p[(i + 1) % p.length], L = hyp(b[0] - a[0], b[1] - a[1]); if (L < 0.5) continue; const ux = (b[0] - a[0]) / L, uz = (b[1] - a[1]) / L;
    let u0 = 1e12, u1 = -1e12, v0 = 1e12, v1 = -1e12; for (const q of p) { const u = q[0] * ux + q[1] * uz, v = -q[0] * uz + q[1] * ux; u0 = Math.min(u0, u); u1 = Math.max(u1, u); v0 = Math.min(v0, v); v1 = Math.max(v1, v); }
    const area = (u1 - u0) * (v1 - v0); if (!best || area < best.area) best = { area, ux, uz, u0, u1, v0, v1 };
  }
  const { ux, uz, u0, u1, v0, v1 } = best, cu = (u0 + u1) / 2, cv = (v0 + v1) / 2;
  let w = u1 - u0, d = v1 - v0, yaw = hdgOf(ux, uz); if (d > w) { [w, d] = [d, w]; yaw = hdgOf(-uz, ux); }   // yaw: heading of the long axis
  return { cx: cu * ux - cv * uz, cz: cu * uz + cv * ux, yaw, w, d, fill: Math.abs(polyArea(p)) / Math.max(1, w * d) };
}

// ---- layout: the runway pair, the taxi route from the home stand, parked stands (no overlaps), the terminal ----
export const PLANE_R = 6.5, STAND_GAP = 17, STAND_ROUTE_CLEAR = 15, STAND_BLD_CLEAR = 13;
export function layoutAirport(data) {
  const A = data.airport, rw01 = A.runways.find(r => r.ref === '01/19') || A.runways[0], rwp = new Path(rw01.pts), rw2p = A.runways[1] ? new Path(A.runways.find(r => r !== rw01).pts) : null;
  const g = buildGraph(A.taxiways, A.runways), c = A.c;
  const aprons = A.aprons.map((p, i) => ({ i, p, c: centroid(p), area: Math.abs(polyArea(p)) })).sort((a, b) => hyp(a.c[0] - c[0], a.c[1] - c[1]) - hyp(b.c[0] - c[0], b.c[1] - c[1]));
  const main = aprons.find(a => a.area > 15000) || aprons[0];
  const hangars = A.hangars.map(h => ({ ...h, box: obb(h.pts), c: centroid(h.pts) }));
  // terminal: on the main apron edge nearest the airport landmark, facing the apron (game/world/world_builder.gd _kgmu), pushed along the edge until clear of hangars
  const term = placeTerminal(main, c, hangars, rwp);
  // stands: a grid in the main apron's frame, kept clear of every taxi line, the terminal, hangars and each other
  const lines = A.taxiways.map(t => new Path(t)), ob = obb(main.p);
  const cand = [], ux = Math.sin(ob.yaw), uz = -Math.cos(ob.yaw), vx = -uz, vz = ux;
  for (let u = -ob.w / 2 + 12; u <= ob.w / 2 - 12; u += 4) for (let v = -ob.d / 2 + 12; v <= ob.d / 2 - 12; v += 4) cand.push([ob.cx + ux * u + vx * v, ob.cz + uz * u + vz * v]);
  const okBase = (x, z) => inPoly(main.p, x, z) && distToPoly(main.p, x, z) > 11 && !hangars.some(h => inPoly(h.pts, x, z) || distToPoly(h.pts, x, z) < STAND_BLD_CLEAR) && hyp(x - term.x, z - term.z) > 30 && lines.every(l => l.project(x, z).d > STAND_ROUTE_CLEAR) && rwp.project(x, z).d > 60 && (!rw2p || rw2p.project(x, z).d > 60);
  const free = cand.filter(q => okBase(q[0], q[1]));
  // the home stand of the AI plane: the free candidate nearest a taxi node (short link), with a straight clear link to it
  let home = null;
  for (const q of free.slice().sort((a, b) => nearestD(g, a) - nearestD(g, b))) { const ni = nearestNode(g, q[0], q[1]); const lk = [[q[0], q[1]], g.P[ni]]; if (linkClear(lk, hangars, term)) { home = { x: q[0], z: q[1], node: ni }; break; } }
  if (!home) return { ok: false, why: 'no home stand', g };
  // taxi route home -> a runway join with a long enough run both ways (prefer runway 01/19, then the shortest route)
  const dj = dijkstra(g, home.node); let bestJ = null;
  for (const j of g.joins) {
    const d = dj.dist[j.node]; if (!isFinite(d)) continue; const len = j.rw === 0 ? rwp.len : rw2p.len, sc = Math.min(1, joinScore(len, j.s)), cost = d - sc * 900 - (j.rw === 0 ? 400 : 0);
    if (!bestJ || cost < bestJ.cost) bestJ = { j, cost, d };
  }
  if (!bestJ) return { ok: false, why: 'no taxi route to a runway', g };
  const join = bestJ.j, res = { ids: dj.ids(join.node), dist: bestJ.d }, runway = join.rw === 0 ? rw01 : A.runways.find(r => r !== rw01) || rw01;
  const rp = join.rw === 0 ? rwp : rw2p, routePts = [[home.x, home.z], ...res.ids.map(i => g.P[i])];
  const route = new Path(smooth(routePts, 12, 6));
  // stands (planes) from the free candidates, farthest-apart greedy from a seed, avoiding the home link + taxi route
  const chosen = [], want = 12, avoidLine = [route, new Path([[home.x, home.z], g.P[home.node]])];
  const nearest = (x, z) => { let b = null, bd = 1e12; for (const l of lines) { const p = l.project(x, z); if (p.d < bd) { bd = p.d; b = p; } } return b; };
  for (const q of free) {
    if (chosen.length >= want) break; if (hyp(q[0] - home.x, q[1] - home.z) < STAND_GAP + 4) continue;
    if (avoidLine.some(l => l.project(q[0], q[1]).d < STAND_ROUTE_CLEAR)) continue;
    if (chosen.some(s => hyp(s.x - q[0], s.z - q[1]) < STAND_GAP)) continue;
    const t = nearest(q[0], q[1]), h = hdgOf(q[0] - t.x, q[1] - t.z) + Math.PI;   // nose toward the nearest taxiway
    chosen.push({ x: q[0], z: q[1], h: Math.round(h * 20) / 20 });
  }
  // player stands (apron), two planes like Godot's apron spawn, then parked planes
  const stands = chosen;
  return { ok: true, g, main, aprons, hangars, term, home, route, join, runway, rp, stands, lines, rw01, rw2p, routeLen: route.len, ob };
}
// the baked layout (data.airport.layout, written by tools/bake_areas.mjs from layoutAirport) -> the pieces the runtime needs, without the graph search
export function restoreLayout(data) {
  const A = data.airport, B = A.layout, rw = A.runways.find(r => r.ref === B.runwayRef) || A.runways[0], rw01 = A.runways.find(r => r.ref === '01/19') || A.runways[0];
  return { ok: true, home: B.home, route: new Path(B.route), join: B.join, runway: rw, rp: new Path(rw.pts), rw01, rwp01: new Path(rw01.pts), stands: B.stands, term: B.term, mainIdx: B.main, hangars: A.hangars.map(h => ({ ...h, box: obb(h.pts), c: centroid(h.pts) })) };
}
export function bakeLayout(data) {
  const L = layoutAirport(data); if (!L.ok) throw new Error('airport layout: ' + L.why);
  const r = (n) => Math.round(n * 10) / 10;
  return { home: { x: r(L.home.x), z: r(L.home.z) }, route: L.route.p.map(p => [r(p[0]), r(p[1])]), join: { s: r(L.join.s), rw: L.join.rw, d: r(L.join.d) }, runwayRef: L.runway.ref, main: L.main.i,
    stands: L.stands.map(s => ({ x: r(s.x), z: r(s.z), h: s.h })), term: { x: r(L.term.x), z: r(L.term.z), yaw: Math.round(L.term.yaw * 1000) / 1000, w: L.term.w, d: L.term.d } };
}
const nearestD = (g, q) => { let b = 1e12; for (const p of g.P) b = Math.min(b, hyp(p[0] - q[0], p[1] - q[1])); return b; };
function linkClear(seg, hangars, term) { const a = seg[0], b = seg[1], n = Math.max(2, Math.ceil(hyp(b[0] - a[0], b[1] - a[1]) / 3)); for (let i = 0; i <= n; i++) { const x = a[0] + (b[0] - a[0]) * i / n, z = a[1] + (b[1] - a[1]) * i / n; if (hangars.some(h => inPoly(h.pts, x, z) || distToPoly(h.pts, x, z) < 8)) return false; if (term && hyp(x - term.x, z - term.z) < 26) return false; } return true; }
function placeTerminal(apron, c, hangars, rwp) {
  const p = apron.p; let edge = p[0]; for (const q of p) if (hyp(q[0] - c[0], q[1] - c[1]) < hyp(edge[0] - c[0], edge[1] - c[1])) edge = q;
  let fx = apron.c[0] - edge[0], fz = apron.c[1] - edge[1]; const fl = hyp(fx, fz) || 1; fx /= fl; fz /= fl;
  // snap the facing to the apron's own axes (the long edge nearest the direction)
  const ob = obb(p), axes = [[Math.sin(ob.yaw), -Math.cos(ob.yaw)]]; axes.push([-axes[0][0], -axes[0][1]], [-axes[0][1], axes[0][0]], [axes[0][1], -axes[0][0]]);
  axes.sort((a, b) => (b[0] * fx + b[1] * fz) - (a[0] * fx + a[1] * fz)); const [ax, az] = axes[0];
  let best = null;
  for (let k = 0; k < 60 && !best; k++) for (const sgn of k ? [-1, 1] : [1]) {
    const x = edge[0] - ax * 6 + (-az) * k * 3 * sgn, z = edge[1] - az * 6 + ax * k * 3 * sgn;   // 6 m back from the edge point along the facing, slid along the edge
    const yaw = hdgOf(ax, az);
    if (hangars.some(h => rectHit(x, z, 22, 16, yaw, h))) continue; if (rwp.project(x, z).d < 80) continue;
    best = { x, z, yaw, w: 38, d: 26 }; break;
  }
  return best || { x: edge[0], z: edge[1], yaw: hdgOf(ax, az), w: 38, d: 26 };
}
function rectHit(x, z, hw, hd, yaw, h) { const s = Math.sin(yaw), c = Math.cos(yaw), P = [[-hw, -hd], [hw, -hd], [hw, hd], [-hw, hd]]; for (const [a, b] of P) { const px = x + a * c + b * s, pz = z - a * s + b * c; if (inPoly(h.pts, px, pz) || distToPoly(h.pts, px, pz) < 3) return true; } return inPoly(P.map(([a, b]) => [x + a * c + b * s, z - a * s + b * c]), h.c[0], h.c[1]); }

// ---- the scheduled aircraft ----
export const STATES = ['parked', 'taxi_out', 'line_up', 'takeoff', 'climb', 'away', 'approach', 'landing', 'taxi_in'];
export class AirTraffic {
  // L = layout (route Path home -> join, join {s along the runway path}, rp runway Path); opts.parkedT seconds waiting at the stand
  constructor(L, opts = {}) {
    this.L = L; this.rp = L.rp; this.route = L.route; this.back = L.route.reversed(); this.mJ = L.join.s; this.parkedT = opts.parkedT ?? 24;
    // direction: along +s (A -> B) or -s, whichever leaves >= 700 m ahead of the join for take-off and >= 300 m behind it for the landing roll
    const sc = (d) => Math.min((d > 0 ? this.rp.len - this.mJ : this.mJ) / 500, (d > 0 ? this.mJ : this.rp.len - this.mJ) / 260);
    this.dir = sc(1) >= sc(-1) ? 1 : -1; if (opts.dir) this.dir = opts.dir;
    this.touch = this.mJ - this.dir * Math.min(260, Math.max(120, (this.dir > 0 ? this.mJ : this.rp.len - this.mJ) - 40));   // touch-down point before the join
    this.state = 'parked'; this.t = 0; this.s = 0; this.v = 0; this.y = 0; this.x = L.home.x; this.z = L.home.z; this.h = hdgOf(...dirOf(L.route, 1));
    this.visible = true; this.pitch = 0; this.roll = 0; this.gear = true; this.awayT = 0; this.cycles = 0; this.goAround = false; this.holdT = 0;
    this.flightLen = 1800;   // metres of departure / arrival flown in view before the plane leaves / after it arrives
    this.speed = 0;
  }
  // p on the runway path at s, extended along its end tangents beyond the ends
  rwAt(s) {
    const rp = this.rp; if (s >= 0 && s <= rp.len) return rp.at(s);
    if (s < 0) { const q = rp.at(0), a = rp.at(1), dx = q.x - a.x, dz = q.z - a.z, l = hyp(dx, dz) || 1; const k = -s; return { x: q.x + dx / l * k, z: q.z + dz / l * k, h: hdgOf(-(a.x - q.x), -(a.z - q.z)) }; }
    const q = rp.at(rp.len), a = rp.at(rp.len - 1), dx = q.x - a.x, dz = q.z - a.z, l = hyp(dx, dz) || 1, k = s - rp.len; return { x: q.x + dx / l * k, z: q.z + dz / l * k, h: hdgOf(dx, dz) };
  }
  hd(s) { const p = this.rwAt(s); return this.dir > 0 ? p.h : p.h + Math.PI; }
  // hazards: [{x, z, r, alt}] (rider / other aircraft): alt = height above ground (>= 14 m does not count on the runway)
  runwayBusy(sA, sB, hz) {   // any hazard low over the runway strip between s = sA and sB
    const lo = Math.min(sA, sB), hi = Math.max(sA, sB), w = (this.L.runway.width || 30) / 2 + 8;
    for (const q of hz) { if (q.alt > 14) continue; const pr = this.rp.project(q.x, q.z); if (pr.d < w + q.r && pr.s >= lo - 10 && pr.s <= hi + 10) return true; }
    return false;
  }
  groundBlocked(x, z, h, hz, look = 14) { for (const q of hz) { if (q.alt > 6) continue; const fx = x + Math.sin(h) * look * 0.6, fz = z - Math.cos(h) * look * 0.6; if (hyp(q.x - fx, q.z - fz) < 9 + q.r || hyp(q.x - x, q.z - z) < 8 + q.r) return true; } return false; }
  place(p, h, y = 0) { this.x = p.x; this.z = p.z; this.h = h; this.y = y; }
  update(dt, hz = []) {
    this.t += dt; const S = this.state;
    const turn = (want, rate) => { const d = angDiff(this.h, want); this.h += Math.max(-rate * dt, Math.min(rate * dt, d)); return Math.abs(d); };
    if (S === 'parked') { this.speed = 0; this.gear = true; this.visible = true; if (this.t >= this.parkedT && !this.groundBlocked(this.x, this.z, this.h, hz, 24)) this.go('taxi_out'); }
    else if (S === 'taxi_out' || S === 'taxi_in') {
      const path = S === 'taxi_out' ? this.route : this.back;
      const q = path.at(this.s + 6), tgt = q.h, dh = turn(tgt, 0.9), vmax = dh > 0.35 ? 2.5 : 7.2;
      const blocked = this.groundBlocked(this.x, this.z, this.h, hz), want = blocked ? 0 : Math.min(vmax, S === 'taxi_in' ? Math.max(1.5, (path.len - this.s) * 0.5) : 99);
      this.v += Math.max(-4 * dt, Math.min(2 * dt, want - this.v)); this.s = Math.min(path.len, this.s + this.v * dt); const p = path.at(this.s); this.x = p.x; this.z = p.z; this.speed = this.v;
      if (this.s >= path.len - 0.5) { this.v = 0; this.speed = 0; this.go(S === 'taxi_out' ? 'line_up' : 'parked'); if (S === 'taxi_in') this.cycles++; }
    } else if (S === 'line_up') {
      const want = this.hd(this.mJ), dh = turn(want, 0.7); this.speed = 0;
      if (dh < 0.03 && this.t > 3 && !this.runwayBusy(this.mJ - this.dir * 60, this.mJ + this.dir * 1200, hz) && !this.inbound(hz)) { this.s = this.mJ; this.go('takeoff'); }
    } else if (S === 'takeoff') {
      const ahead = this.runwayBusy(this.s, this.s + this.dir * 260, hz), brake = ahead && this.v < 30;
      this.v = Math.max(0, this.v + (brake ? -8 : 2.6) * dt); this.s += this.dir * this.v * dt; const p = this.rwAt(this.s); this.x = p.x; this.z = p.z; this.h = this.hd(this.s); this.speed = this.v;
      if (this.v >= 31) { this.y = 0.05; this.go('climb'); }
    } else if (S === 'climb') {
      this.v = Math.min(44, this.v + 1.2 * dt); this.s += this.dir * this.v * dt; const p = this.rwAt(this.s); this.x = p.x; this.z = p.z; this.h = this.hd(this.s); this.y += Math.min(8, 2 + this.t * 1.8) * dt; this.pitch = 0.16; this.speed = this.v;
      if (this.y > 6) this.gear = false;
      if (Math.abs(this.s - this.mJ) > this.flightLen) { this.visible = false; this.go('away'); }
    } else if (S === 'away') { this.visible = false; this.speed = 0; if (this.t > (this.awayT || 50) && (this.goAround ? true : !this.runwayBusy(0, this.rp.len, hz))) this.go('approach'); }
    else if (S === 'approach') {
      // fly in along the extended centre line, 3.4 degree slope to the touch-down point
      const total = this.flightLen * 0.62; this.v = 42; this.a = (this.a ?? -total) + this.v * dt;   // metres flown; touch-down at a = 0
      this.visible = true; this.gear = this.a > -total * 0.7 ? this.gear : true;
      const s = this.touch + this.dir * this.a, p = this.rwAt(s); this.x = p.x; this.z = p.z; this.h = this.hd(s); this.y = Math.max(0, -this.a * 0.06); this.pitch = -0.05; this.speed = this.v;
      if (this.a > -520 && !this.goAround && (this.runwayBusy(this.touch - this.dir * 100, this.mJ + this.dir * 200, hz))) { this.goAround = true; }   // rider on the runway: go around
      if (this.goAround) { this.y += (this.a > -60 ? 9 : 4) * dt; this.pitch = 0.14; if (this.a > 900) { this.visible = false; this.a = undefined; this.goAround = false; this.awayT = 25; this.go('away'); } }
      else if (this.a >= 0) { this.a = undefined; this.y = 0; this.s = this.touch; this.gear = true; this.go('landing'); }
    } else if (S === 'landing') {
      const rem = Math.abs(this.mJ - this.s), busy = this.runwayBusy(this.s, this.s + this.dir * 120, hz), want = busy ? 0 : Math.max(6.5, Math.min(this.v, Math.sqrt(2 * 3.4 * Math.max(0, rem - 8)) + 6.5));
      this.v = Math.max(0, this.v + Math.max(-(busy ? 9 : 4) * dt, Math.min(0, want - this.v))); this.s += this.dir * this.v * dt; const p = this.rwAt(this.s); this.x = p.x; this.z = p.z; this.h = this.hd(this.s); this.y = 0; this.pitch = 0; this.speed = this.v;
      if ((this.mJ - this.s) * this.dir <= 0.5) { this.s = this.mJ; this.v = Math.min(this.v, 7); this.s = 0; this.go('taxi_in'); }
    }
    if (this.state === 'taxi_in' && this.t === 0) this.s = 0;
    return this;
  }
  // another aircraft on final within 25 s of the runway (there is none: the schedule has one plane; the rider's plane counts as a hazard)
  inbound(hz) { return false; }
  go(st) {
    this.state = st; this.t = 0;
    if (st === 'taxi_out') { this.s = 0; this.v = 0; this.visible = true; this.gear = true; this.y = 0; this.pitch = 0; }
    if (st === 'taxi_in') { this.s = 0; this.gear = true; }
    if (st === 'approach') this.a = undefined;
    if (st === 'parked') { const p = this.route.at(0); this.x = p.x; this.z = p.z; this.h = this.route.at(2).h; this.y = 0; this.v = 0; this.pitch = 0; }
  }
  // interpolated pose for the view
  pose() { return { x: this.x, z: this.z, h: this.h, y: this.y, pitch: this.pitch, roll: this.roll, visible: this.visible, gear: this.gear, spin: this.state === 'parked' ? 0 : 1, state: this.state }; }
}
const dirOf = (path, s) => { const a = path.at(0), b = path.at(s); return [b.x - a.x, b.z - a.z]; };
