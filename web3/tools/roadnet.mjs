// Bakes the traffic / transit data for the web build from the Godot data files (game/ is read-only, only read here):
//   node web3/tools/roadnet.mjs   ->   web3/public/data/traffic.json
// roads    driveable ways (cls 1..8 as tiles: motorway .. living street) clipped to the map, flags m: 1 = Main St, 2 = arterial, bad = runs along the trail / through a park (no cars),
//          tc = arc lengths where the way crosses a trail (cars stop)
// signals  OSM signal points inside the map (Main St cantilevers use them)
// paths    cycleway / pedestrian / trail chains for the Bike Taxi router
// loop     Main St out-and-back line for the trolley + Bike Taxi roaming; stops every 300 m named after the nearest landmark
// routes   Greenlink routes: longest run inside the map + the stops on it (s relative to the run start)
// lots     surface parking lot rings (data/parking_lots.json, not garages) near downtown
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
const here = path.dirname(fileURLToPath(import.meta.url));
const G = path.join(here, '..', '..', 'game', 'data');
const OUT = path.join(here, '..', 'public', 'data');
const rd = (p) => JSON.parse(fs.readFileSync(path.join(G, p), 'utf8'));
const meta = JSON.parse(fs.readFileSync(path.join(OUT, 'meta.json'), 'utf8'));
const [BX0, BZ0, BX1, BZ1] = meta.bbox, M = 40;
const inBB = (x, z) => x >= BX0 - M && x < BX1 + M && z >= BZ0 - M && z < BZ1 + M;
const r1 = (v) => Math.round(v * 10) / 10;
const W = rd('world.json'), P = rd('places.json'), LM = rd('landmarks.json'), lots0 = rd('parking_lots.json');
const MS = LM.find(l => l.id === 'main_street'), ms = [MS.x, MS.z];
const CLS = { motorway: 1, trunk: 2, primary: 3, secondary: 4, tertiary: 5, unclassified: 6, residential: 7, living_street: 8 };
const MAIN = ['North Main Street', 'South Main Street'];
const ARTERIALS = ['Augusta Street', 'Augusta Road', 'Church Street', 'Academy Street', 'Laurens Road', 'Pleasantburg Drive', 'Wade Hampton Boulevard', 'Poinsett Highway'];
const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
function runs(pts) {                       // contiguous runs of points inside the map
  const out = []; let cur = [];
  for (const q of pts) { if (inBB(q[0], q[1])) cur.push(q); else { if (cur.length > 1) out.push(cur); cur = []; } }
  if (cur.length > 1) out.push(cur);
  return out;
}
const cumOf = (pts) => { const c = [0]; for (let i = 1; i < pts.length; i++) c.push(c[i - 1] + dist(pts[i - 1], pts[i])); return c; };
const segD = (p, a, b) => { const dx = b[0] - a[0], dz = b[1] - a[1], l2 = dx * dx + dz * dz || 1e-9; const u = Math.max(0, Math.min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2)); return Math.hypot(a[0] + dx * u - p[0], a[1] + dz * u - p[1]); };
const inPoly = (p, ring) => { let ins = false; for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) { const [xi, zi] = ring[i], [xj, zj] = ring[j]; if ((zi > p[1]) !== (zj > p[1]) && p[0] < (xj - xi) * (p[1] - zi) / (zj - zi) + xi) ins = !ins; } return ins; };
const at = (pts, cum, s) => { let i = 0; while (i < pts.length - 2 && cum[i + 1] < s) i++; const d = cum[i + 1] - cum[i], u = Math.max(0, Math.min(1, (s - cum[i]) / Math.max(d, 0.001))); return [pts[i][0] + (pts[i + 1][0] - pts[i][0]) * u, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * u]; };

// trail chains inside the map (bad-road test + trail crossings)
const trail = W.trail.flatMap(runs);
const trailSegs = []; for (const l of trail) for (let i = 0; i < l.length - 1; i++) trailSegs.push([l[i], l[i + 1]]);
const parks = P.parks.filter(pk => pk.rings && pk.rings.length && dist(pk.c, ms) < 6000);
function segInter(a, b, c, d) { const r = [b[0] - a[0], b[1] - a[1]], s = [d[0] - c[0], d[1] - c[1]], den = r[0] * s[1] - r[1] * s[0]; if (Math.abs(den) < 1e-9) return null; const t = ((c[0] - a[0]) * s[1] - (c[1] - a[1]) * s[0]) / den, u = ((c[0] - a[0]) * r[1] - (c[1] - a[1]) * r[0]) / den; return t >= 0 && t <= 1 && u >= 0 && u <= 1 ? [a[0] + r[0] * t, a[1] + r[1] * t] : null; }
const SRT_UNDERPASS = [-38.4, -27.0];

const roads = [], mainLines = [];
for (const r of W.roads) {
  const cls = CLS[r.class]; if (!cls) continue;
  const nm = r.name || '';
  const isMain = MAIN.includes(nm) && dist(r.pts[0], ms) < 1500;
  const art = cls <= 2 || ((cls === 3 || cls === 4) && ARTERIALS.some(a => nm.endsWith(a)));
  for (const run of runs(r.pts)) {
    const pts = run.map(q => [r1(q[0]), r1(q[1])]);
    const cum = cumOf(pts), len = cum[cum.length - 1]; if (len < 3) continue;
    // bad: samples every 5 m within 5 m of a trail chain, or its middle inside a park
    let near = 0, n = 0;
    for (let s = 0; s <= len; s += 5) { const p = at(pts, cum, s); n++; if (trailSegs.some(t => Math.abs(t[0][0] - p[0]) < 60 && Math.abs(t[0][1] - p[1]) < 60 && segD(p, t[0], t[1]) < 5)) near++; }
    const mid = at(pts, cum, len / 2);
    const inPark = parks.some(pk => dist(pk.c, mid) < 2500 && inPoly(mid, pk.rings[0]));
    const bad = inPark || near > Math.max(2, Math.floor(n / 4));
    const tc = [];
    for (let i = 0; i < pts.length - 1; i++) for (const t of trailSegs) {
      if (Math.abs(t[0][0] - pts[i][0]) > 200 || Math.abs(t[0][1] - pts[i][1]) > 200) continue;
      const x = segInter(pts[i], pts[i + 1], t[0], t[1]);
      if (x && dist(x, SRT_UNDERPASS) > 15) tc.push(r1(cum[i] + dist(pts[i], x)));
    }
    tc.sort((a, b) => a - b);
    const o = { c: cls, m: (isMain ? 1 : 0) | (art ? 2 : 0), p: pts.flat() };
    if (bad) o.bad = 1; if (tc.length) o.tc = tc;
    roads.push(o);
    if (isMain) mainLines.push(pts);
  }
}
// OSM signals
const signals = W.signals.filter(q => inBB(q[0], q[1])).map(q => [r1(q[0]), r1(q[1])]);
// cycleway / pedestrian / trail chains for the router
const paths = [];
for (const r of W.roads) if (r.class === 'cycleway' || r.class === 'pedestrian') for (const run of runs(r.pts)) paths.push({ p: run.flatMap(q => [r1(q[0]), r1(q[1])]) });
for (const l of trail) paths.push({ p: l.flatMap(q => [r1(q[0]), r1(q[1])]) });

// trolley loop: Main St chain within 1300 m of the landmark, out and back
const REACH = 1300;
const mains = W.roads.filter(r => MAIN.includes(r.name || '') && r.pts.some(q => dist(q, ms) < REACH));
let south = mains[0].pts[0]; for (const r of mains) for (const q of r.pts) if (q[1] > south[1]) south = q;
function chain(lines, start) {
  let left = lines.map(l => l.slice()); left.sort((a, b) => Math.min(dist(a[0], start), dist(a[a.length - 1], start)) - Math.min(dist(b[0], start), dist(b[b.length - 1], start)));
  let out = left.shift(); if (dist(out[out.length - 1], start) < dist(out[0], start)) out.reverse();
  let grew = true;
  while (grew) { grew = false; for (let i = 0; i < left.length; i++) { const l = left[i]; if (dist(l[0], out[out.length - 1]) < 1) { out = out.concat(l.slice(1)); left.splice(i, 1); grew = true; break; } else if (dist(l[l.length - 1], out[out.length - 1]) < 1) { out = out.concat(l.slice().reverse().slice(1)); left.splice(i, 1); grew = true; break; } } }
  return out;
}
let ch = chain(mains.map(r => r.pts), south).filter(q => dist(q, ms) < REACH && inBB(q[0], q[1]));
const back = ch.slice().reverse();
const loopPts = ch.concat(back.slice(1)).map(q => [r1(q[0]), r1(q[1])]);
const lcum = cumOf(loopPts), lstops = [];
for (let s = 150; s < lcum[lcum.length - 1]; s += 300) {
  const a = at(loopPts, lcum, s); let best = 'Main St', bd = 250;
  for (const l of LM) { const d = dist(a, [l.x, l.z]); if (d < bd) { bd = d; best = l.name; } }
  lstops.push([r1(s), best]);
}
// Greenlink routes: the longest run inside the map
const routes = [];
for (const r of P.routes) {
  const cum = cumOf(r.pts); let best = null, cur = null;
  r.pts.forEach((q, i) => { if (inBB(q[0], q[1])) { if (!cur) cur = { i0: i, pts: [] }; cur.pts.push(q); } else { if (cur && (!best || cur.pts.length > best.pts.length)) best = cur; cur = null; } });
  if (cur && (!best || cur.pts.length > best.pts.length)) best = cur;
  if (!best || best.pts.length < 6) continue;
  const s0 = cum[best.i0], s1 = cum[best.i0 + best.pts.length - 1];
  if (s1 - s0 < 400) continue;
  const stops = r.stops.filter(st => st[0] >= s0 && st[0] <= s1).map(st => [r1(st[0] - s0), st[1]]);
  routes.push({ id: r.id, name: r.name, color: r.color, pts: best.pts.map(q => [r1(q[0]), r1(q[1])]), stops });
}
// surface lots
const lots = [];
for (const l of lots0) {
  if (l.k === 'garage') continue;
  let ring = l.ring.map(q => [r1(q[0]), r1(q[1])]); if (ring.length > 1 && ring[0][0] === ring[ring.length - 1][0] && ring[0][1] === ring[ring.length - 1][1]) ring.pop();
  if (ring.length < 3) continue;
  const c = ring.reduce((a, q) => [a[0] + q[0] / ring.length, a[1] + q[1] / ring.length], [0, 0]);
  if (dist(c, ms) > 1500 || !inBB(c[0], c[1])) continue;
  lots.push({ p: ring.flat() });
}

// Events with road closures (events.gd main_st_path / _end_xz): the Main St polyline between the two ends of the event's place (landmark ids or cross street names), baked so the
// web build can close it without the world graph. Also every event's rules (`when`), banner, crowd hints and props summary for the calendar (traffic/closures.js).
const EV = rd('content/events.json').events, LMX = Object.fromEntries(LM.map(l => [l.id, [l.x, l.z]]));
const MAINSTR = W.roads.filter(r => MAIN.includes(r.name || '') && dist(r.pts[0], ms) < 3000);
const gk = (q) => Math.round(q[0] * 2) + ',' + Math.round(q[1] * 2), gnodes = new Map(), gadj = new Map(), mainSegs = [];
for (const r of MAINSTR) { let prev = null; for (const q of r.pts) { const k = gk(q); if (!gnodes.has(k)) { gnodes.set(k, q); gadj.set(k, []); } if (prev && prev !== k) { const d = dist(gnodes.get(prev), gnodes.get(k)); gadj.get(prev).push([k, d]); gadj.get(k).push([prev, d]); mainSegs.push([gnodes.get(prev), gnodes.get(k)]); } prev = k; } }
const cross = {}; for (const r of W.roads) { const nm = r.name || ''; if (!nm || MAIN.includes(nm)) continue; for (let i = 0; i < r.pts.length - 1; i++) (cross[nm] ||= []).push([r.pts[i], r.pts[i + 1]]); }
const closestNode = (q) => { let best = null, bd = 1e18; for (const [k, p] of gnodes) { const d = (p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2; if (d < bd) { bd = d; best = k; } } return best; };
function endXZ(e) {
  if (LMX[e]) return LMX[e];
  let best = null;
  for (const n of Object.keys(cross)) { if (!n.endsWith(e)) continue; for (const b of cross[n]) for (const a of mainSegs) { const h = segInter(a[0], a[1], b[0], b[1]); if (h && (!best || dist(h, ms) < dist(best, ms))) best = h; } }
  return best || ms;
}
function mainStPath(ends) {
  const a = closestNode(endXZ(ends[0])), b = closestNode(endXZ(ends[1])), D = new Map([[a, 0]]), from = new Map(), done = new Set(), heap = [[0, a]];
  while (heap.length) { heap.sort((x, y) => x[0] - y[0]); const [d, u] = heap.shift(); if (done.has(u)) continue; done.add(u); if (u === b) break; for (const [v, w] of gadj.get(u)) if (d + w < (D.get(v) ?? 1e18)) { D.set(v, d + w); from.set(v, u); heap.push([d + w, v]); } }
  const out = []; for (let v = b; v !== undefined; v = from.get(v)) { out.push(gnodes.get(v)); if (v === a) break; } return out.reverse();
}
const events = EV.map(e => {
  const o = { id: e.id, banner: e.banner || '', when: e.when, closed: !!e.road_closed, crowd: e.crowd || null };
  if (e.place.main_st) { const p = mainStPath(e.place.main_st); o.path = p.flatMap(q => [r1(q[0]), r1(q[1])]); }
  if (e.place.point) { const c = LMX[e.place.point] || ms, of = e.place.offset || [0, 0]; o.point = [r1(c[0] + of[0]), r1(c[1] + of[1])]; }
  return o;
});
// Bike Taxi drivers + trolley lines (data/content/rides.json, npcs.json names)
const RIDES = rd('content/rides.json'), NPCS = Object.fromEntries(rd('content/npcs.json').npcs.map(n => [n.id, n.name]));
const rides = { drivers: RIDES.pedicab.drivers.map(d => ({ name: NPCS[d.npc] || 'Bike Taxi', pickup: d.pickup, dropoff: d.dropoff })), trolley: { driver: NPCS[RIDES.trolley.npc] || 'Driver', ...RIDES.trolley } };
const makeLen = (f) => { let l = 0; for (let i = 2; i < f.length; i += 2) l += Math.hypot(f[i] - f[i - 2], f[i + 1] - f[i - 1]); return l; };
const out = { ms, roads, signals, paths, loop: { pts: loopPts.flat(), stops: lstops }, routes, lots, rides, events };
fs.writeFileSync(path.join(OUT, 'traffic.json'), JSON.stringify(out));
const cc = {}; for (const r of roads) cc[r.c] = (cc[r.c] || 0) + 1;
console.log('roads', roads.length, cc, 'bad', roads.filter(r => r.bad).length, 'main', roads.filter(r => r.m & 1).length, 'art', roads.filter(r => r.m & 2).length,
  'signals', signals.length, 'paths', paths.length, 'loop', Math.round(lcum[lcum.length - 1]), 'm', lstops.length, 'stops', 'routes', routes.map(r => r.id + ':' + r.stops.length).join(' '), 'lots', lots.length, 'events', events.map(e => e.id + (e.path ? ':' + Math.round(makeLen(e.path)) + 'm' : '')).join(' '),
  'bytes', fs.statSync(path.join(OUT, 'traffic.json')).size);
