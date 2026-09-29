// Festival street closures (Bennett: no cars on Main St during a festival, neither driving nor parked, and no buses or trolley on it): the calendar rules match the Godot
// events.gd windows, and with a festival active NO vehicle (moving car, parked car, bus, trolley) is inside the closed footprint over 60 s; after it ends everything is back.
// Run: node web3/tools/check_closures.mjs
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';
import { Net } from '../src/traffic/net.js';
import { TrafficSim } from '../src/traffic/sim.js';
import { Closures, matchWhen } from '../src/traffic/closures.js';
import { Parked } from '../src/traffic/parked.js';
import { Transit } from '../src/traffic/transit.js';
import { dateOf } from '../src/env/solar.js';
const here = path.dirname(fileURLToPath(import.meta.url));
const data = JSON.parse(fs.readFileSync(path.join(here, '..', 'public', 'data', 'traffic.json'), 'utf8'));
let bad = 0; const ok = (n, p, info = '') => { console.log(`${String(n).padEnd(34)} ${p ? 'ok  ' : 'FAIL'}  ${info}`); if (!p) bad++; };

// ---- calendar: the windows of events.gd ----
const at = (y, m, d, hour) => ({ date: (off) => dateOf([y, m], d - 1 + off), hour });
const C0 = new Closures(data.events);
const ids = (y, m, d, h) => { C0.update(at(y, m, d, h)); return C0.active.map(e => e.id).join(','); };
ok('fall for greenville (2nd weekend of Oct)', ids(2026, 10, 10, 12) === 'fall_for_greenville' && ids(2026, 10, 9, 15).includes('fall_for_greenville') && ids(2026, 10, 11, 21) === 'fall_for_greenville', 'Sat Oct 10 12:00, Fri 15:00, Sun 21:00');
ok('...not outside its window', !ids(2026, 10, 10, 10).includes('fall_for') && !ids(2026, 10, 10, 23).includes('fall_for') && !ids(2026, 10, 3, 14).includes('fall_for') && !ids(2026, 10, 17, 14).includes('fall_for') && !ids(2026, 9, 12, 14).includes('fall_for'), '10:00, 23:00, other weekends and months');
ok('artisphere (2nd weekend of May)', ids(2026, 5, 9, 12).includes('artisphere') && !ids(2026, 5, 9, 9).includes('artisphere') && !ids(2026, 5, 2, 12).includes('artisphere'));
ok('christmas parade (1st Sunday of Dec, 18-21)', ids(2026, 12, 6, 19).includes('christmas_parade') && !ids(2026, 12, 13, 19).includes('christmas_parade') && !ids(2026, 12, 6, 12).includes('christmas_parade'));
ok('saturday market (Sat 8-12, May-Oct)', ids(2026, 7, 4, 9).includes('saturday_market') && !ids(2026, 7, 4, 13).includes('saturday_market') && !ids(2026, 7, 5, 9).includes('saturday_market') && !ids(2026, 12, 5, 9).includes('saturday_market'));
ok('an ordinary Tuesday noon has none', ids(2026, 3, 10, 12) === '' && C0.closed.length === 0);
const ev = Object.fromEntries(data.events.map(e => [e.id, e]));
ok('closure footprints baked', ['fall_for_greenville', 'artisphere', 'christmas_parade', 'saturday_market'].every(i => ev[i].path && ev[i].path.length >= 8 && ev[i].closed), Object.values(ev).filter(e => e.closed).map(e => e.id + ' ' + (e.path.length / 2) + ' pts').join(', '));

// ---- world ----
const net = new Net(data), hf = { at: () => 0 }, scene = { add() {}, remove() {} };
const C = new Closures(data.events);
function build(player, festival) {
  const sim = new TrafficSim(net, { hour: 12 }); sim.setClosures(C); sim.px = player[0]; sim.pz = player[1];
  const P = new Parked({ scene, net, hf, mats: null, lots: data.lots });
  for (let tx = -5; tx <= 5; tx++) for (let tz = -9; tz <= 5; tz++) P.onTile({ tx, tz, decks: new Float32Array(0), fp: [] }, true);
  const T = new Transit(data);
  C.cbs = [];
  C.onChange(() => { P.setClosed(C.closed.length ? (x, z) => C.contains(x, z) : null); T.applyClosures(C.closed.length ? (x, z) => C.contains(x, z) : null); });
  C.setForced(null); C._key = ''; C.active = []; C.closed = [];
  sim.census(true);
  return { sim, P, T };
}
function drawnInside(P, px, pz, Cref = C) {   // parked cars the renderer would draw (or collide with) that sit inside the closure (Cref: the footprint to test against)
  P.px = 1e9; P.update(px, pz, null);
  let inside = 0, total = 0;
  for (const rec of P.tiles.values()) for (const c of rec.cars) { const d2 = (c.x - px) ** 2 + (c.z - pz) ** 2; if (d2 > 230 * 230) continue; total++; if (Cref.contains(c.x, c.z) && !(P.closed && c.cl)) inside++; }
  return { inside, total, drawn: P.stat.drawn };
}
function farPoint(id, lo, hi) {   // a spot lo..hi metres from the closure path
  const Cx = new Closures(data.events); Cx.setForced([id]);
  for (let r = 60; r < 900; r += 20) for (let a = 0; a < 40; a++) { const x = data.ms[0] + Math.cos(a * 0.157) * r, z = data.ms[1] + Math.sin(a * 0.157) * r, d = Cx.distance(x, z); if (d >= lo && d <= hi && net.nearRoad(x, z, 30) > 12) return [x, z]; }
  return [data.ms[0] + 600, data.ms[1]];
}
const DT = 1 / 30;
for (const [label, player, festival] of [['player 110 m off the street', farPoint('fall_for_greenville', 95, 130), 'fall_for_greenville'], ['player on Main St', [140, -495], 'fall_for_greenville'], ['artisphere, player at the Peace Center', [-53, -230], 'artisphere']]) {
  const { sim, P, T } = build(player, festival);
  // before: cars and parked cars sit on Main St
  const nearBefore = sim.cars.filter(c => Math.hypot(c.x - 140, c.z + 495) < 300).length;
  const carsOnMainBefore = sim.cars.filter(c => net.roads[c.ri].main).length;
  for (let t = 0; t < 10; t += DT) { sim.update(DT, player[0], player[1], [{ x: player[0], z: player[1], player: true }]); T.update(DT, sim.cars, null); }
  const Cf = new Closures(data.events); Cf.setForced([festival]);
  const before = drawnInside(P, player[0], player[1], Cf);
  C.setForced([festival]);      // the festival starts
  const cl = C.closed[0];
  let moveIn = 0, parkedIn = 0, busIn = 0, worst = 0, sampled = 0, grace = label === 'player on Main St' ? 16 : 0.01;
  const busStops = () => T.stops.filter(s => s.detour).length;
  for (let t = 0; t < 60 + grace; t += DT) {
    sim.update(DT, player[0], player[1], [{ x: player[0], z: player[1], player: true }]); T.update(DT, sim.cars, null);
    if (t < grace) continue;
    if (Math.round(t / DT) % 3) continue; sampled++;
    for (const c of sim.cars) if (C.contains(c.x, c.z)) moveIn++;
    for (const v of T.vehicles) if (!v.suspended && C.contains(v.x, v.z)) busIn++;
  }
  const after = drawnInside(P, player[0], player[1]);
  ok(`[${label}] no moving car inside`, moveIn === 0, `${moveIn} car samples inside the ${cl.id} footprint in 60 s (${sim.cars.length} cars running, ${carsOnMainBefore} were on Main St before)`);
  ok(`[${label}] no parked car inside`, after.inside === 0 && before.inside > 0, `${before.inside} inside before -> ${after.inside} after (${after.total} parked cars in range, ${after.drawn} drawn)`);
  ok(`[${label}] no bus / trolley inside`, busIn === 0, `${busIn} samples; suspended: ${T.vehicles.filter(v => v.suspended).map(v => v.id).join(',') || 'none'}; on a shorter run: ${T.vehicles.filter(v => v.restricted && !v.suspended).map(v => v.id).join(',') || 'none'}`);
  ok(`[${label}] stops inside show detour`, busStops() > 0 && T.stops.filter(s => s.detour).every(s => s.si === -1) && T.stops.filter(s => !s.detour).every(s => s.si >= 0), `${busStops()} of ${T.stops.length} stops on detour`);
  const st = T.stops.find(s => s.detour); const info = st && T.key({ x: st.x, z: st.z, mode: 'walk', busy: false });
  ok(`[${label}] detour message at a closed stop`, !!info && /festival|detour/i.test(info.text), info && info.text);
  // cars spawned / turned away: none of the cars drove into the closure while it lasted (checked above); the festival ends -> everything is back
  C.setForced([]);
  for (let t = 0; t < 40; t += DT) { sim.update(DT, player[0], player[1], [{ x: player[0], z: player[1], player: true }]); T.update(DT, sim.cars, null); }
  const back = drawnInside(P, player[0], player[1], Cf);
  ok(`[${label}] service and parking return`, T.vehicles.every(v => !v.suspended && !v.restricted) && T.stops.every(s => !s.detour) && back.inside > 0, `${T.vehicles.length} vehicles on their full routes, ${back.inside} parked cars back inside`);
}
// riding a bus that a closure cuts off is ended by the caller; the sim itself: cars never spawn inside a closure
{
  const { sim } = build([140, -495], 'fall_for_greenville'); C.setForced(['fall_for_greenville']);
  let bad2 = 0; for (let i = 0; i < 3000; i++) { const roads = net.roads.filter(r => r.main); const r = roads[i % roads.length], s = (i * 37.3) % r.line.len; const n0 = sim.cars.length; sim.spawn(r.ri, s); if (sim.cars.length > n0) { const c = sim.cars[sim.cars.length - 1]; if (C.contains(c.x, c.z, 1)) bad2++; } }
  ok('cars never spawn inside a closure', bad2 === 0, `${bad2} of ${sim.stats.spawned} spawned attempts on Main St landed inside the closure`);
}
console.log(bad ? `${bad} FAILED` : 'ALL OK'); process.exit(bad ? 1 : 0);
