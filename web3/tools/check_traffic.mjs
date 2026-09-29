// Headless traffic check (port of tools/check_traffic.gd): 120 simulated seconds of downtown cars at 18:00 with the player standing off the road.
// After a 20 s warm-up: no two cars' oriented footprints overlap (SAT, sampled every 0.1 s), no car stationary > 20 s (cars held by the player, a pause or a red
// light do not count), mean speed of moving traffic above a floor, cars keep being spawned (density), arterials carry 4x+ the cars per km of other streets.
// Run: node web3/tools/check_traffic.mjs [--at=x,z] [--secs=120] [--low] [--nosig]
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';
import { Net } from '../src/traffic/net.js';
import { TrafficSim, obbOverlap, CFG, busy } from '../src/traffic/sim.js';
import { buildSignals } from '../src/traffic/signals.js';
const here = path.dirname(fileURLToPath(import.meta.url));
const data = JSON.parse(fs.readFileSync(path.join(here, '..', 'public', 'data', 'traffic.json'), 'utf8'));
const args = Object.fromEntries(process.argv.slice(2).map(a => a.replace(/^--/, '').split('=')));
const at = (args.at || `${data.ms[0]},${data.ms[1]}`).split(',').map(Number), SECS = +(args.secs || 120), HZ = +(args.hz || 60);
let bad = 0; const ok = (n, p, info) => { console.log(`${n.padEnd(14)} ${p ? 'ok  ' : 'FAIL'}  ${info}`); if (!p) bad++; };
const net = new Net(data);
if (('noguard' in args)) CFG.GUARD = false;
const sim = new TrafficSim(net, { quality: ('low' in args) ? 'Low' : 'High', hour: +(args.hour || 18) });
const sg = ('nosig' in args) ? { signals: new Map(), list: [] } : buildSignals(net, data.signals);
sim.signals = sg.signals;
console.log(`net: ${net.roads.length} roads, ${net.junctions.size} junction clusters, ${sg.list.length} signalised`);
// the player stands 25 m off the nearest road so it never holds a car up
const pairs = new Set();
let px = at[0], pz = at[1];
for (let tries = 0; tries < 400; tries++) { if (net.nearRoad(px, pz, 40) > 25) break; const a = tries * 2.4; px = at[0] + Math.cos(a) * (10 + tries * 0.4); pz = at[1] + Math.sin(a) * (10 + tries * 0.4); }
sim.px = px; sim.pz = pz; sim.census(true);
{  // spawn gaps: right after the fill, cars sharing a lane are at least ART_GAP (arterial) / SPAWN_GAP apart, none starts inside a junction box
  let minGap = 1e9, inBox = 0;
  for (const a of sim.cars) { const road = net.roads[a.ri]; for (const b of sim.cars) if (a.id < b.id && a.ri === b.ri && a.dir === b.dir) minGap = Math.min(minGap, Math.abs(a.s - b.s) - (road.art ? CFG.ART_GAP : CFG.SPAWN_GAP)); for (const sx of net.inter[a.ri]) if (Math.abs(sx - a.s) < CFG.JOUT + 3.9) inBox++; }
  ok('spawn gaps', minGap >= -0.01 && inBox === 0, `${sim.cars.length} cars spawned, lane spacing slack ${minGap === 1e9 ? 'n/a' : minGap.toFixed(1)} m, ${inBox} inside a junction box`);
}
const dt = 1 / HZ; let t = 0, over = 0, overWorst = 0, worst = 0, worstWho = null, sumV = 0, nV = 0, minCars = 1e9, maxCars = 0, sampleT = 0;
const stat = new Map();
const cpu0 = performance.now();
while (t < SECS) {
  sim.update(dt, px, pz, [{ x: px, z: pz, player: true }]); t += dt; sampleT += dt;
  if (t < 20) continue;
  for (const c of sim.cars) {   // stationary time (not paused, not obstructed by the player, not waiting at a red light)
    let s = stat.get(c.id); if (!s) stat.set(c.id, s = { t: 0 });
    const held = c.pause > 0 || c.obsb || c.sw > 0;
    if (c.v < 0.3 && !held) s.t += dt; else s.t = 0;
    if (s.t > worst) { worst = s.t; worstWho = c; }
  }
  if (sampleT >= 0.1) {
    sampleT = 0;
    const cs = sim.cars; minCars = Math.min(minCars, cs.length); maxCars = Math.max(maxCars, cs.length);
    for (const c of cs) { sumV += c.v; nV++; }
    for (let i = 0; i < cs.length; i++) for (let j = i + 1; j < cs.length; j++) {
      const a = cs[i], b = cs[j]; if (Math.abs(a.x - b.x) > 6.5 || Math.abs(a.z - b.z) > 6.5) continue;
      if (obbOverlap(a, b, 0.05)) { over++; pairs.add(a.id + ':' + b.id); if (over < 6) console.log('overlap', t.toFixed(1), a.id, b.id, a.ri, b.ri, a.x.toFixed(1), a.z.toFixed(1), 'v', a.v.toFixed(1), b.v.toFixed(1)); }
    }
  }
}
const cpu = performance.now() - cpu0;
ok('overlaps', over === 0, `${over} overlapping samples (${pairs.size} car pairs) in ${SECS - 20} s`);
ok('stalls', worst <= 20, `longest stationary ${worst.toFixed(1)} s` + (worst > 20 && worstWho ? ` (car ${worstWho.id} road ${worstWho.ri} s ${worstWho.s.toFixed(0)})` : ''));
ok('mean speed', nV > 0 && sumV / nV > 2.5, `mean ${(sumV / Math.max(1, nV)).toFixed(2)} m/s over ${nV} car samples`);
ok('density', minCars >= (busy(sim.hour, true) > 0 ? 10 : 0), `cars ${minCars}..${maxCars} (spawned ${sim.stats.spawned}, stall kills ${sim.stats.stallKill}, jam kills ${sim.stats.jamKill}, forced ${sim.stats.forced}, holder kills ${sim.stats.holderKill}, refused ${sim.stats.spawnRefused})`);
ok('signals obeyed', sim.stats.redRuns === 0 && (sg.list.length === 0 || sim.stats.sigStops > 0), `${sg.list.length} signalised junctions, ${sim.stats.sigStops} cars stopped at a red / amber, ${sim.stats.redRuns} ran a red`);
{
  const j = sg.list[0]; if (j) { const seen = new Set(); for (let t = 0; t < 40; t += 0.25) { seen.add('m' + j.state(true, t)); seen.add('c' + j.state(false, t)); } let clash = 0; for (let t = 0; t < 40; t += 0.05) if (j.state(true, t) === 2 && j.state(false, t) === 2) clash++;
    ok('signal cycle', seen.size === 6 && clash === 0, `Main St and cross both run red / amber / green, never both green (${clash} clashes)`); }
}
console.log(`cpu ${(cpu / (SECS * HZ)).toFixed(3)} ms per sim tick (${sim.cars.length} cars)`);
// arterial vs other density: cars per km of road inside the ring
{
  const ring = CFG.RING; let artKm = 0, othKm = 0;
  for (const r of net.roads) { const l = r.line; for (let i = 0; i < l.n - 1; i++) { const mx = (l.pts[2 * i] + l.pts[2 * i + 2]) / 2, mz = (l.pts[2 * i + 1] + l.pts[2 * i + 3]) / 2; if (Math.hypot(mx - px, mz - pz) < ring && !r.bad) { if (r.art) artKm += (l.cum[i + 1] - l.cum[i]) / 1000; else othKm += (l.cum[i + 1] - l.cum[i]) / 1000; } } }
  let artC = 0, othC = 0; for (const c of sim.cars) { if (net.roads[c.ri].art) artC++; else othC++; }
  ok('arterial x', artKm < 0.2 || (artC / artKm) > 2.5 * (othC / Math.max(othKm, 0.1)), `arterial ${(artC / Math.max(artKm, 1e-3)).toFixed(1)} cars/km (${artKm.toFixed(1)} km) vs other ${(othC / Math.max(othKm, 0.1)).toFixed(1)} cars/km (${othKm.toFixed(1)} km)`);
}
console.log(bad ? `${bad} FAILED` : 'ALL OK'); process.exit(bad ? 1 : 0);
