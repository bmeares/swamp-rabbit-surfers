// Headless checks for buses, the trolley and the Bike Taxi (traffic/transit.js, traffic/pedicab.js) on the real baked data (public/data/traffic.json).
// Bus: stand at a stop -> the stop info gives an ETA; the bus arrives within that ETA (+ slack) and stops; E boards; the rider is carried with the bus; E while moving asks for the next
// stop and the rider is put off when the bus stands at it, on the kerb side and outside the footprint; no bus stands still (not at a stop) for more than 20 s.
// Taxi: call -> a cab dispatches from < 230 m -> waits -> F boards -> rides the routed path -> arrives -> the fare (min 20) is charged -> the cab returns to roaming.
// Run: node web3/tools/check_transit.mjs
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';
import { Net } from '../src/traffic/net.js';
import { Transit, makeLine, at } from '../src/traffic/transit.js';
import { Router, Taxi, TAXI } from '../src/traffic/pedicab.js';
const here = path.dirname(fileURLToPath(import.meta.url));
const data = JSON.parse(fs.readFileSync(path.join(here, '..', 'public', 'data', 'traffic.json'), 'utf8'));
let bad = 0; const ok = (n, p, info = '') => { console.log(`${String(n).padEnd(24)} ${p ? 'ok  ' : 'FAIL'}  ${info}`); if (!p) bad++; };
const DT = 1 / 30;

// ---------------- buses + trolley ----------------
const T = new Transit(data);
const buses = T.vehicles.filter(v => v.kind === 'bus'), trolleys = T.vehicles.filter(v => v.kind === 'trolley');
ok('vehicles', buses.length >= 8 && trolleys.length === 1, `${buses.length} buses, ${trolleys.length} trolley, ${T.stops.length} stops`);
const player = { x: 0, z: 0, mode: 'walk', busy: false };
function rideTest(label, v) {
  // stand at the stop this vehicle will reach next after ~40 s of driving (so the test runs in a few simulated minutes)
  const stop = T.stops.find(s => s.v === v && s.si === v.next) || T.stops.find(s => s.v === v);
  player.x = stop.x; player.z = stop.z;
  const info = T.key(player);
  const eta0 = T.eta(stop);
  ok(label + ' stop info', !!info && info.action === 'info' && /in about \d+ s/.test(info.text), info && info.text);
  // run until the vehicle stands at the stop
  let t = 0, boarded = null;
  while (t < eta0 + 120 && !boarded) { T.update(DT, [], null); t += DT; const vv = T.vehicleAt(player.x, player.z); if (vv === v) boarded = vv; }
  ok(label + ' arrives', !!boarded, `ETA said ${eta0.toFixed(0)} s, arrived after ${t.toFixed(0)} s`);
  if (!boarded) return;
  ok(label + ' arrival vs ETA', t <= eta0 + 30, `${t.toFixed(0)} s vs ${eta0.toFixed(0)} s`);
  const k = T.key(player);
  ok(label + ' E boards', k && k.action === 'board' && k.v === v, k && k.text);
  T.board(v);
  // the vehicle departs after its dwell; the rider is carried: follow it
  let maxSep = 0, moved = 0, x0 = v.x, z0 = v.z;
  for (let i = 0; i < 20 / DT; i++) { T.update(DT, [], null); player.x = v.x; player.z = v.z; maxSep = Math.max(maxSep, Math.hypot(player.x - v.x, player.z - v.z)); moved = Math.max(moved, Math.hypot(v.x - x0, v.z - z0)); if (moved > 30) break; }
  ok(label + ' carries the rider', moved > 30 && maxSep < 0.01, `vehicle moved ${moved.toFixed(0)} m with the rider aboard`);
  const k2 = T.key({ ...player, mode: 'walk' });
  ok(label + ' E while moving', k2 && k2.action === 'alightNext', k2 && k2.text);
  let off = null, tt = 0;
  while (tt < 400 && !off) { const r = T.update(DT, [], null); tt += DT; if (r && r.alight) off = r; }
  ok(label + ' off at next stop', !!off && v.pause > 0, `after ${tt.toFixed(0)} s, standing=${v.pause > 0}`);
  if (off) {
    const before = { x: v.x, z: v.z }, e = T.exitPoint(v), d = v.dist(e.x, e.z);
    T.alight();
    ok(label + ' exit point', d >= 1.0 && d <= 5, `${d.toFixed(1)} m from the footprint`);
    // kerb side: right of the vehicle's travel direction
    const side = (e.x - before.x) * -v.fz + (e.z - before.z) * v.fx;
    ok(label + ' exit on the kerb side', side > v.spec.HALF[0], `${side.toFixed(1)} m to the right`);
    ok(label + ' riding cleared', T.riding === null);
  }
}
rideTest('bus', buses.find(b => b.stops.length > 6) || buses[0]);
rideTest('trolley', trolleys[0]);
// E at a stop with no bus: ETA text; E beside nothing: null
player.x = 1e6; player.z = 1e6; ok('E far from anything', T.key(player) === null);
// stalls: run all vehicles for 20 simulated minutes with no traffic in the way; none stands (outside its dwell) for > 20 s
{
  const still = new Map(); let worst = 0; let dwell = 0;
  for (let t = 0; t < 1200; t += DT) { T.update(DT, [], null); for (const v of T.vehicles) { let s = still.get(v) || 0; if (v.v < 0.2 && v.pause <= 0) s += DT; else s = 0; still.set(v, s); worst = Math.max(worst, s); } }
  ok('no vehicle stalls', worst < 20, `longest standstill outside a stop dwell ${worst.toFixed(1)} s over 20 min`);
  const stopsServed = T.vehicles.reduce((a, v) => a + (v.arrived || 0), 0);
  ok('vehicles serve stops', stopsServed > 60, `${stopsServed} stop dwells in 20 min`);
}

// ---------------- Bike Taxi ----------------
const net = new Net(data);
const t0 = performance.now(); const router = new Router(net, data.paths); const tRouter = performance.now() - t0;
const loop = makeLine(data.loop.pts);
const msgs = []; let bucks = 100, dropped = null; const pl = { x: -100, z: -300 };
const lms = [{ id: 'a', name: 'Falls Park', x: 0, z: 95 }, { id: 'b', name: 'Peace Center', x: 60, z: -120 }, { id: 'c', name: 'Fluor Field', x: -737, z: 303 }];
const taxi = new Taxi({ router, loop, drivers: data.rides.drivers, landmarks: lms, bucks: () => bucks, spend: n => { bucks -= n; }, say: t => msgs.push(t), msg: t => msgs.push(t), player: () => pl,
  exitSpot: () => ({ x: 1, z: 2 }), dropRider: e => { dropped = e; }, event: () => {} });
ok('router built', router.pos.length > 6000, `${router.pos.length / 2} nodes in ${tRouter.toFixed(0)} ms`);
ok('3 cabs roam', taxi.cabs.length === 3 && taxi.cabs.every(c => c.state === 'roam'));
const dests = taxi.destinations(pl.x, pl.z);
ok('phone destinations', dests.length >= 2 && dests.every(d => d.fare >= 20 && d.d >= 150), dests.map(d => d.name + ' ~' + d.fare).join(', '));
ok('call refused without bucks', (bucks = 5, taxi.call('c')) !== '' && (bucks = 100, true));
const why = taxi.call('c'); ok('call accepted', why === '', why);
const cab = taxi.job.cab; ok('cab dispatched from < REACH', cab.line.len <= TAXI.REACH + 1, `${cab.line.len.toFixed(0)} m to run`);
let t = 0; while (taxi.job && taxi.job.state === 'dispatch' && t < 90) { taxi.update(DT); t += DT; }
ok('cab arrives within 60 s', taxi.job && taxi.job.state === 'wait' && t <= 60, `${t.toFixed(0)} s`);
ok('cab waits at the pickup', Math.hypot(cab.x - pl.x, cab.z - pl.z) < 3, `${Math.hypot(cab.x - pl.x, cab.z - pl.z).toFixed(1)} m from the rider`);
pl.x = cab.x + 30; ok('F too far does not board', taxi.use() === false); pl.x = cab.x + 2;
ok('F boards', taxi.use() === true && taxi.riding);
const fare = taxi.job.fare; ok('fare >= 20', fare >= 20, `${fare} bucks for ${(cab.line.len / 1000).toFixed(2)} km`);
t = 0; while (taxi.job && t < 900) { taxi.update(DT); t += DT; }
ok('ride completes', !taxi.job && dropped && taxi.ridesDone === 1, `${t.toFixed(0)} s`);
ok('fare charged', bucks === 100 - fare, `bucks ${bucks}`);
t = 0; while (cab.state !== 'roam' && t < 600) { taxi.update(DT); t += DT; }
ok('cab returns to roaming', cab.state === 'roam', `${t.toFixed(0)} s`);
// early exit + no-show
bucks = 100; pl.x = -100; pl.z = -300; taxi.call('a'); t = 0; while (taxi.job.state === 'dispatch' && t < 90) { taxi.update(DT); t += DT; }
taxi.use(); for (let i = 0; i < 300; i++) taxi.update(DT);
ok('early exit charges the distance so far (min 20)', taxi.use() === true && !taxi.job && bucks <= 80, `bucks ${bucks}`);
bucks = 100; taxi.call('b'); t = 0; while (taxi.job && taxi.job.state === 'dispatch') { taxi.update(DT); t += DT; }
for (let i = 0; i < 95 / DT; i++) taxi.update(DT);
ok('no-show goes home', !taxi.job, msgs[msgs.length - 1]);
console.log(bad ? `${bad} FAILED` : 'ALL OK'); process.exit(bad ? 1 : 0);
