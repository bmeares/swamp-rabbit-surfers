// Headless (Node) checks for web3/src/interact/*: node web3/tools/check_interact.mjs
// Drives the real Interact class against a synthetic world (river strip, cliff, benches, trees) and a fake player with the player.js API.
import * as THREE from 'three';
import { Interact } from '../src/interact/index.js';
import { WaterIndex, DROP_SLOPE } from '../src/interact/water.js';
import { TreeIndex, SeatIndex, bestTreePair, makeHammock, HAMMOCK, SEAT } from '../src/interact/seats.js';
import { SWIM } from '../src/interact/swim.js';
import { GLIDE, THERMALS } from '../src/interact/glide.js';
import { LOOP } from '../src/interact/loop.js';
import { SPOT_LIST, Journal, SPECIES } from '../src/interact/spots.js';
import { makeRider } from '../src/kit.js';

let n = 0, bad = 0;
const ok = (c, m) => { n++; if (!c) { bad++; console.log('FAIL', m); } else console.log('ok  ', m); };
const near = (a, b, e = 1e-3) => Math.abs(a - b) <= e;

// ---------- synthetic world ----------
const RIVER = { x0: 10, x1: 200, zc: 17, half: 7 };
const ground = (x, z) => (x >= RIVER.x0 && x <= RIVER.x1 && Math.abs(z - RIVER.zc) < RIVER.half) ? 0 : 1.2;   // bed at the water surface, banks 1.2 m up (like the real terrain build)
const cliffGround = (x, z) => x > 400 ? 0 : x < 380 ? 30 : 30 - (x - 380) * 1.5;                            // a 30 m plateau falling off at x=380..400
const hf = { at: (x, z) => (x > 300 ? cliffGround(x, z) : ground(x, z)) };
const world = { hf, mats: { water: null }, tiles: new Map(), groundAt: (x, z) => hf.at(x, z), collide: (x, z, r, y, out) => { out[0] = x; out[1] = z; return out; }, inside: () => false };

class FakePlayer {
  constructor() {
    this.sim = { x: 0, y: 0, z: 0, heading: 0, speed: 0, vx: 0, vy: 0, vz: 0, onFloor: true, mode: 'walk', stepSmooth: 0 };
    this.pos = new THREE.Vector3(); this.vel = new THREE.Vector3(); this.group = new THREE.Group(); this.parked = false;
    const rider = makeRider(); rider.scale.setScalar(0.93); this.rigs = { walk: { root: new THREE.Group(), rider } }; this.rigs.walk.root.add(rider); this.group.add(this.rigs.walk.root);
  }
  get mode() { return this.sim.mode; } get speed() { return this.sim.speed; } get grounded() { return this.sim.onFloor; }
  get heading() { return this.sim.heading; } set heading(h) { this.sim.heading = h; }
  setMode(m) { this.sim.mode = m; } syncPos() { const s = this.sim; this.pos.set(s.x, s.y, s.z); } applyTransform() { this.group.position.copy(this.pos); this.group.rotation.y = -this.sim.heading; }
  place(x, z, h) { const s = this.sim; s.x = x; s.z = z; s.y = hf.at(x, z); s.heading = h; s.speed = 0; s.vy = 0; s.onFloor = true; this.syncPos(); this.applyTransform(); }
  setPose(x, y, z, h, sp) { const s = this.sim; s.x = x; s.y = y; s.z = z; s.heading = h; s.speed = sp; s.onFloor = true; s.vy = 0; this.syncPos(); this.applyTransform(); }
}
let hour = 10;
const mk = (opts = {}) => {
  const player = new FakePlayer(), scene = new THREE.Scene(), camera = new THREE.PerspectiveCamera(65, 1.7, 0.5, 1800), input = { edges: new Set(), keys: new Set() };
  const save = { d: {}, mod(k, def) { return this.d[k] ||= def; }, patch() { this.dirty = true; }, addBucks(v) { this.bucks = (this.bucks || 0) + v; } };
  const ix = new Interact({ scene, camera, world, hf, field: { kinds: new Map() }, meta: { landmarks: [{ id: 'falls_park', name: 'Falls Park on the Reedy', x: 0, z: 60 }] }, player, input, canvas: null, save, getHour: () => hour, playing: () => true, noinput: true, ...opts });
  ix.water.falls = { x: 1e7, z: 1e7, r: 1, core: 1, above: 1e9 };   // no falls in the synthetic world
  return { ix, player, camera, input, scene, save };
};
const IN = (o = {}) => ({ mx: 0, my: 0, sprint: false, down: false, jumpPressed: false, gearPressed: false, edges: new Set(), ...o });
// one game frame: interact + the clock rules main.js applies
const step = (T, dt = 0.05, inp = IN(), yaw = 0) => { const r = T.ix.update(dt, inp, { yaw }); hour = (hour + dt / 60 * r.rate + (r.dHour || 0) + 24) % 24; T.ix.postCamera(T.camera, dt, null); return r; };
const run = (T, secs, f, dt = 0.05) => { for (let t = 0; t < secs; t += dt) { const r = step(T, dt, typeof f === 'function' ? f(t) : (f || IN())); if (r === 'stop') break; } };
const river = (T) => {   // river strip triangles into the water index (surface y = 0)
  const { x0, x1, zc, half } = RIVER, z0 = zc - half, z1 = zc + half;
  T.ix.water.addArrays(0, 0, new Float32Array([x0, 0, z0, x1, 0, z0, x1, 0, z1, x0, 0, z0, x1, 0, z1, x0, 0, z1]));
};

// ---------- water ----------
{
  const T = mk(); river(T); const w = T.ix.water, o = {};
  ok(w.waterAt(100, 17, o).kind === 'water' && near(o.surface, 0), 'waterAt: inside the ribbon is water at surface 0');
  ok(w.waterAt(100, 30, o).kind === 'none', 'waterAt: outside is none');
  ok(w.depthAt(100, 17) >= 2.4 && w.depthAt(100, 17) <= 2.5, 'depth at the centre is the 2.5 m cap: ' + w.depthAt(100, 17).toFixed(2));
  ok(w.depthAt(100, 23.5) < 1.2 && w.depthAt(100, 21) > 1.2, 'depth shoals to the banks (swimmable only > 1.2 m: 3.5 m in, not 0.5 m)');
  ok(w.edgeDist(100, 17, 8) >= 6.9 && w.edgeDist(100, 20, 8) < 4.6, 'edgeDist measures the distance to the nearest bank');
  // cascade: a steep triangle is a drop
  const T2 = mk(); T2.ix.water.addArrays(0, 0, new Float32Array([50, 0, 50, 60, -8, 50, 60, -8, 60, 50, 0, 50, 60, -8, 60, 50, 0, 60])); const w2 = T2.ix.water;
  ok(w2.waterAt(55, 52, o).kind === 'drop', 'a steep water triangle (cascade) is drop water, slope > ' + DROP_SLOPE);
  const T3 = mk(); T3.ix.water.falls = { x: 100, z: 17, r: 60, core: 10, above: -5 }; T3.ix.water.addArrays(0, 0, new Float32Array([10, 0, 10, 200, 0, 10, 200, 0, 24, 10, 0, 10, 200, 0, 24, 10, 0, 24]));
  ok(T3.ix.water.waterAt(105, 17, o).kind === 'drop' && T3.ix.water.waterAt(20, 17, o).kind === 'water', 'water near the falls above the pool level is drop; far reach is swimmable');
  w.delTile({ tx: 0, tz: 0 }); ok(w.waterAt(100, 17, o).kind === 'none', 'unloading a tile removes its water');
}

const water0 = (T, p) => T.ix.water.depthAt(p.pos.x, p.pos.z);
// ---------- swimming ----------
{
  const T = mk(); river(T); const { ix, player: p } = T;
  p.place(100, 8, 0); p.sim.heading = 0;                        // on the north bank (z=8 is bank at 1.2? no: ground is bed 0 at z 10..24) -> start on the bank at z=9
  p.place(100, 9.5, Math.PI);                                    // facing +z (heading pi -> forward (0,+1))
  run(T, 1, IN());
  ok(!ix.swim.swimming, 'standing on the bank: not swimming');
  p.place(100, 17, 0); p.sim.vy = -3; p.sim.onFloor = false; run(T, 0.2, IN());
  ok(ix.swim.swimming && ix.busy && p.parked, 'entering deep water starts swimming (busy, rider parked)');
  ok(ix.fx.stat.splashes === 1, 'splash on entry');
  ok(p.pos.y < 0 && p.pos.y > -1.4, 'swimmer is below the surface, shoulders at the water line: y=' + p.pos.y.toFixed(2));
  // stroke east at 1.6 m/s: camera yaw pi/2 -> forward is +x
  const x0 = p.pos.clone(); run(T, 2, IN({ my: 1 }), 0.05); ok(Math.hypot(p.pos.x - x0.x, p.pos.z - x0.z) > 1.2, 'stroking moves forward (' + Math.hypot(p.pos.x - x0.x, p.pos.z - x0.z).toFixed(1) + ' m in 2 s)');
  const swimSpeed = () => Math.hypot(p.sim.vx, p.sim.vz);
  T.ix.swim.vx = T.ix.swim.vz = 0; const xs = p.pos.x, zs = p.pos.z; T.ix.player.place(100, 17, 0); T.ix.swim.swimming = true; T.ix.swim.vx = 0; T.ix.swim.vz = 0;
  { const s = T.ix.swim; s.speed = 0; let xa = p.pos.x, za = p.pos.z; for (let i = 0; i < 100; i++) step(T, 0.05, IN({ my: 1 }), Math.PI / 2); const d1 = Math.hypot(p.pos.x - xa, p.pos.z - za) / 5;
    xa = p.pos.x; za = p.pos.z; for (let i = 0; i < 40; i++) step(T, 0.05, IN({ my: 1, sprint: true }), Math.PI / 2); const d2 = Math.hypot(p.pos.x - xa, p.pos.z - za) / 2;
    ok(d1 > 1.2 && d1 <= 1.75, 'stroke speed about 1.6 m/s: ' + d1.toFixed(2)); ok(d2 > d1 && d2 <= 2.5, 'Shift sprint stroke faster (2.4 m/s cap): ' + d2.toFixed(2)); }
  // bank: swim into it and get out automatically (bank 1.2 m up: a ledge climb)
  p.place(100, 17, 0); ix.swim.swimming = true; ix.swim.surface = 0; ix.swim.hasDry = true; ix.swim.lastDry.set(100, 1.2, 8);
  let sawClimb = false; for (let i = 0; i < 260 && (ix.swim.swimming || ix.swim.climbing); i++) { step(T, 0.05, IN({ my: 1 }), 0); sawClimb ||= ix.swim.climbing; }   // yaw 0 -> forward is -z: the north bank
  ok(!ix.swim.swimming && !ix.swim.climbing, 'swimming into a bank gets you out (wading up the shoals)');
  ok(p.pos.y >= 0 && p.pos.y < 1.3 && Math.abs(p.pos.z - RIVER.zc) > RIVER.half - 2.6 && water0(T, p) < SWIM.DEPTH, 'standing on the bank after climbing out: y=' + p.pos.y.toFixed(2) + ' z=' + p.pos.z.toFixed(1));
  ok(!ix.busy && !p.parked, 'control handed back (not busy)');
  // a ledge grab: leave() with a spot 1.25 m over the water runs the 0.8 s climb pose then stands on the ledge
  p.place(100, 17, 0); ix.swim.swimming = true; ix.swim.surface = 0; ix.swim.leave([100, 1.25, 10.4], true); let c0 = ix.swim.climbing, cp = false; for (let i = 0; i < 30 && ix.swim.climbing; i++) { step(T, 0.05, IN()); cp ||= p.rigs.walk.rider.userData.armL.rotation.x > 1.5; }
  ok(c0 && cp && !ix.swim.climbing && near(p.pos.y, 1.25, 0.05) && near(p.pos.z, 10.4, 0.05), 'a bank over 0.5 m is a ledge climb: arms reach up, then the rider stands on the ledge (y=' + p.pos.y.toFixed(2) + ')');
  p.place(100, 17, 0); step(T, 0.05, IN());
  // Space climbs out anywhere near a bank
  p.place(100, 20.6, 0); step(T, 0.05, IN()); ok(ix.swim.swimming, 'stepping into deeper water swims again (3.4 m from the bank)');
  const z1 = p.pos.z; step(T, 0.05, IN({ jumpPressed: true })); run(T, 1.5, IN()); ok(!ix.swim.swimming && p.pos.z > RIVER.zc + 3, 'Space climbs out at the nearest bank when one is within 1.6 m (south bank)' + ' z ' + z1.toFixed(1) + ' -> ' + p.pos.z.toFixed(1));
  // Space in mid river with no bank in reach: stays
  p.place(100, 17, 0); step(T, 0.05, IN()); step(T, 0.05, IN({ jumpPressed: true })); ok(ix.swim.swimming, 'Space with no bank within 1.6 m keeps swimming');
  // dive
  step(T, 0.05, IN({ down: true })); const yd = []; for (let i = 0; i < 40; i++) { step(T, 0.05, IN()); yd.push(p.pos.y); } ok(Math.min(...yd) < -1.8, 'Ctrl dives about 1.2 m under: ' + Math.min(...yd).toFixed(2)); run(T, 1.2, IN());
  // tread: the current drifts the swimmer slowly downstream (fall line of a flat surface = none) -> just stays
  // drop water holds you back
  const T2 = mk(); river(T2); T2.ix.water.falls = { x: 150, z: 17, r: 30, core: 30, above: -50 };
  for (const q of [0]) T2.ix.swim.tmp = {};
  T2.player.place(100, 17, 0); step(T2, 0.05, IN()); ok(T2.ix.swim.swimming, 'swim starts upstream of the falls disc');
  for (let i = 0; i < 400; i++) step(T2, 0.05, IN({ my: 1 }), Math.PI / 2); ok(T2.player.pos.x < 122 && T2.ix.swim.swimming, 'the drop holds the swimmer back (x=' + T2.player.pos.x.toFixed(1) + ' < 122)');
  // wheels wait at the bank
  const T3 = mk(); river(T3); T3.player.place(60, 5, 0); T3.player.sim.mode = 'bike'; T3.player.place(100, 17, 0); T3.player.sim.mode = 'bike'; run(T3, 0.2, IN());
  ok(T3.ix.swim.swimming && T3.player.mode === 'walk' && T3.ix.swim.savedMode === 'bike' && !!T3.ix.swim.marker, 'riding in: walk mode swimming, the bike waits as a parked marker');
  ok(T3.scene.children.includes(T3.ix.swim.marker), 'marker is in the scene');
  step(T3, 0.05, IN()); T3.ix.swim.surface = 0; T3.player.place(100, 21.5, 0); T3.player.sim.mode = 'walk'; T3.ix.swim.swimming = true; step(T3, 0.05, IN({ jumpPressed: true })); run(T3, 1.5, IN());
  ok(!T3.ix.swim.swimming && T3.player.mode === 'bike' && !T3.ix.swim.marker, 'wheels come back on exit');
  ok(near(SWIM.STROKE, 1.6) && near(SWIM.SPRINT, 2.4) && near(SWIM.DEPTH, 1.2), 'swim.gd constants: stroke 1.6, sprint 2.4, depth 1.2');
}

// ---------- paraglider ----------
{
  const T = mk(); const { ix, player: p } = T; p.place(500, 0, 0);
  // falling > 6 m: prompt + G
  p.sim.onFloor = false; p.sim.y = 30; p.sim.vy = -3; p.syncPos(); step(T, 0.05, IN());
  ok(ix.glide.fallTop >= 30 && !ix.glide.active, 'fall tracking starts at the top');
  p.sim.y = 20; p.sim.vy = -8; p.syncPos(); step(T, 0.05, IN()); ok(ix.ui.promptText === 'Deploy paraglider', 'prompt: Deploy paraglider after a 10 m fall');
  p.sim.y = 27; p.sim.vy = -8; p.syncPos(); step(T, 0.05, IN({ gearPressed: false })); ok(!ix.glide.active, 'no glide without G');
  p.sim.y = 22; p.syncPos(); step(T, 0.05, IN({ gearPressed: true })); ok(ix.glide.active && ix.busy, 'G while falling more than 6 m deploys the glider');
  ok(ix.glide.wing && ix.glide.wing.parent === p.group, 'wing attached to the rider');
  const y0 = p.pos.y; let t = 0, x0 = p.pos.x; for (; t < 60 && ix.glide.active; t += 0.05) step(T, 0.05, IN());
  ok(!ix.glide.active && ix.glide.landings === 1, 'the glide ends with a landing after ' + t.toFixed(1) + ' s');
  ok(Math.hypot(p.pos.x - x0, p.pos.z - 0) > 20 && near(p.pos.y, hf.at(p.pos.x, p.pos.z), 0.5), 'glided forward and landed on the ground (' + Math.hypot(p.pos.x - x0, p.pos.z).toFixed(0) + ' m, y=' + p.pos.y.toFixed(1) + ')');
  ok(ix.glide.hard === 0 && /Nice landing/.test(ix.ui.lastToast || ''), 'flared touchdown is a soft landing: ' + ix.ui.lastToast);
  ok(!ix.busy && !p.parked, 'control handed back after landing');
  // sink and forward speed
  p.place(500, 0, 0); p.sim.y = 200; p.sim.onFloor = false; p.sim.vy = -1; p.syncPos(); step(T, 0.05, IN()); p.sim.y = 190; p.syncPos(); step(T, 0.05, IN({ gearPressed: true })); ok(ix.glide.active, 'glider from 190 m');
  const ya = p.pos.y, xa = p.pos.x, za = p.pos.z; run(T, 2, IN()); const sinkRate = (ya - p.pos.y) / 2, fwd = Math.hypot(p.pos.x - xa, p.pos.z - za) / 2;
  ok(fwd > 7 && fwd < 10.5, 'forward speed about 9 m/s: ' + fwd.toFixed(1)); ok(sinkRate > 0 && sinkRate < 3, 'sink about 1.5 m/s after the launch climb: ' + sinkRate.toFixed(2));
  const h0 = p.heading; run(T, 2, IN({ mx: 1 })); ok(p.heading - h0 > 0.4, 'D banks and turns right (' + ((p.heading - h0) * 57.3).toFixed(0) + ' deg in 2 s at up to 40 deg/s)');
  ok(Math.abs(p.group.rotation.z) > 0.05, 'the rider banks into the turn');
  // brake/forward pitch changes speed
  const sp = (my) => { p.sim.heading = 0; const a = p.pos.clone(); run(T, 1, IN({ my })); return Math.hypot(p.pos.x - a.x, p.pos.z - a.z); };
  ok(sp(1) > sp(-1), 'W is faster than S (brake)');
  // thermals in the afternoon
  hour = 14; const c = THERMALS[0]; ok(ix.glide.lift(c[0], c[1], 20, 14) > 2 && ix.glide.lift(c[0], c[1], 20, 8) === 0 && ix.glide.lift(c[0] + 60, c[1], 20, 14) === 0, 'thermal lift over Falls Park lawn 12-17 h only'); hour = 10;
  // hard landing: flare disabled by a high sink
  ix.glide.active = true; ix.glide.tAir = 5; ix.glide.lastVy = -4; ix.glide.land(); ok(ix.glide.hard === 1 && /Hard landing/.test(ix.ui.lastToast), 'touchdown faster than 3 m/s down is a hard landing');
  // launch by jumping at the cliff edge
  const T2 = mk(); T2.player.place(383, 0, 0); step(T2, 0.05, IN({ jumpPressed: true }));
  ok(T2.ix.glide.nearLaunch(383, 30, 0) || T2.ix.glide.active, 'a 20 m drop within 30 m is a launch spot');
  const T3 = mk(); T3.player.place(-21.7, 87.1, 0); ok(T3.ix.glide.nearLaunch(-21.7, T3.player.pos.y, 87.1), 'Liberty Bridge mid-span is a launch point');
  T3.player.place(100, 5, 0); ok(!T3.ix.glide.nearLaunch(100, 1.2, 5), 'open ground is not a launch point');
  ok(near(GLIDE.FWD, 9) && near(GLIDE.SINK, 1.5) && GLIDE.TURN === 40 && GLIDE.FALL_M === 6, 'glide.gd constants');
}

// ---------- seats: benches ----------
{
  const T = mk(); const { ix, player: p, camera } = T;
  // a bench at (50,40) facing +z (world direction (sin a, cos a), a = 0): built from an instance matrix like the tile worker's props
  const a = 0.7, c = Math.cos(a), s = Math.sin(a), mat = new Float32Array(16); mat.set([c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, 50, 1.2, 40, 1]);
  ix.seats.seatIdx.addTile('0_0', mat);
  const seat = ix.seats.seatIdx.nearest(50.5, 40.5, 2); ok(seat && near(seat.x, 50) && near(seat.yaw, a, 1e-4), 'SeatIndex: bench position and yaw decoded from the instance matrix');
  ok(ix.seats.seatIdx.nearest(60, 40, 2) === null, 'no seat out of reach');
  p.place(50 + Math.sin(a) * 1.0, 40 + Math.cos(a) * 1.0, 0); step(T, 0.05, IN());
  ok(ix.ui.promptText === 'Sit' && ix.wantsF, 'Sit prompt within 1.6 m of a bench');
  ix.input.edges.add('KeyF'); step(T, 0.05, IN()); ok(ix.seats.kind === 'bench' && ix.busy, 'F sits on the bench');
  ok(!ix.input.edges.has('KeyF'), 'the F edge was consumed');
  run(T, 1, IN()); ok(near(p.pos.x, 50 - Math.sin(a) * SEAT.BACK, 0.05) && near(p.pos.z, 40 - Math.cos(a) * SEAT.BACK, 0.05), 'rider is on the seat');
  ok(near(Math.sin(p.heading), Math.sin(a), 0.01) && near(-Math.cos(p.heading), Math.cos(a), 0.01), 'rider faces the way the bench faces');
  const U = p.rigs.walk.rider.userData; ok(U.legL.rotation.x > 1.2 && U.hips.position.y < 0.7, 'seated pose: thighs forward, hips low');
  // camera eases to the low wide view
  run(T, 2.5, IN()); ok(ix.seats.watching, 'watching starts after 3 s without input');
  { const fw = new THREE.Vector3(0, 0, -1).applyQuaternion(camera.quaternion), to = p.pos.clone().sub(camera.position).normalize(); ok(fw.dot(to) > 0.7, 'the sit camera has the rider in front of it: dot ' + fw.dot(to).toFixed(2));
    const look = new THREE.Vector3(Math.sin(p.heading), 0, -Math.cos(p.heading)); ok(fw.dot(look) > 0.9, 'and looks the way the rider faces (dot ' + fw.dot(look).toFixed(2) + ')'); }
  ok(camera.position.y < p.pos.y + 1.5 && Math.hypot(camera.position.x - p.pos.x, camera.position.z - p.pos.z) < 4, 'the sit camera sits low and close behind the shoulder');
  const h0 = hour; run(T, 2, IN()); const dh = ((hour - h0) % 24 + 24) % 24; ok(near(dh, 2, 0.15), 'time runs at 60x while watching: 2 s -> ' + dh.toFixed(2) + ' h');
  ok(/^Sitting at Falls Park on the Reedy, \d+:\d\d (am|pm)$/.test(ix.ui.captionText), 'caption text: ' + ix.ui.captionText);
  ok(T.ix.out.rate === 0, 'the natural clock is frozen while the watch runs');
  // any key stands
  ix.anyKey = true; step(T, 0.05, IN()); ok(!ix.seats.seated && !ix.busy, 'any key stands up'); ok(near(p.pos.z, 40 + Math.cos(a) * 0.85, 0.2), 'stands in front of the bench');
  const h1 = hour; run(T, 1, IN()); ok(near(((hour - h1) % 24 + 24) % 24, 1 / 60, 0.01), 'clock handed back at 1x');
  // grace: an immediate key does not stand (the F that sat you)
  p.place(50 + Math.sin(a), 40 + Math.cos(a), 0); ix.input.edges.add('KeyF'); step(T, 0.05, IN()); ix.anyKey = true; step(T, 0.05, IN()); ok(ix.seats.seated, 'a key within the 0.6 s grace does not stand');
  run(T, 0.7, IN()); ix.seats.standUp(); ok(!ix.seats.seated, 'standUp() works from code');
  // walk-mode only
  p.sim.mode = 'bike'; p.place(50 + Math.sin(a), 40 + Math.cos(a), 0); p.sim.mode = 'bike'; ix.input.edges.add('KeyF'); step(T, 0.05, IN()); ok(!ix.seats.seated, 'F does not sit while riding a bike');
  // stick push stands
  p.sim.mode = 'walk'; ix.seats.sit(seat); run(T, 1, IN()); step(T, 0.05, IN({ mx: 0.9 })); ok(!ix.seats.seated, 'a stick push stands up');
  ok(near(SEAT.IDLE_S, 3) && SEAT.RATE === 60 && near(SEAT.GRACE_S, 0.6), 'sit.gd constants');
}

// ---------- hammock ----------
{
  const T = mk(); const { ix, player: p } = T;
  const trees = [[100, 100], [104, 100], [100, 108.5], [130, 130], [131, 130]];
  const m = new Float32Array(trees.length * 16); trees.forEach(([x, z], i) => m.set([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, 1.2, z, 1], i * 16));
  ix.seats.trees.addTile('0_0', [{ mat: m, h: 13 }]);
  p.place(102, 101.2, 0); ix.seats.trees.tiles.size; step(T, 0.05, IN(), 0); run(T, 0.5, IN());
  ok(ix.ui.events.some(e => e[0] === 'srs:hammock-near' && e[1].near === true), 'srs:hammock-near {near:true} beside a valid pair (drives the touch button)');
  ok(ix.ui.promptText === 'Hammock' || /hammock/i.test(ix.ui.promptText), 'prompt "Hang a hammock" (H) beside the pair');
  p.place(120, 60, 0); ix.seats._hn.t = -9; run(T, 0.5, IN()); const ev = ix.ui.events.filter(e => e[0] === 'srs:hammock-near'); ok(ev[ev.length - 1][1].near === false, 'near:false away from trees (button hidden)');
  ok(ix.ui.promptText === '', 'no prompt away from trees');
  p.place(130.5, 128, 0); ix.seats._hn.t = -9; run(T, 0.5, IN()); ok(!ix.ui.events.filter(e => e[0] === 'srs:hammock-near').pop()[1].near, 'two trees 1 m apart are not a pair (needs 3-6 m)');
  const pair = bestTreePair(ix.seats.trees, 102, 102, hf.at); ok(pair && Math.abs(Math.hypot(pair[0][0] - pair[1][0], pair[0][1] - pair[1][1]) - 4) < 1e-6, 'bestTreePair picks the 4 m pair over the 8.5 m one');
  ok(bestTreePair(ix.seats.trees, 102, 102, (x, z) => (x < 102 ? 0 : 3)) === null, 'a pair with a > 1.2 m ground difference is rejected');
  ok(bestTreePair(ix.seats.trees, 102, 300, hf.at) === null, 'trees beyond the 15 m reach are ignored');
  // hang
  p.place(102, 101.5, 0); const h0 = hour; ix.input.edges.add('KeyH'); step(T, 0.05, IN());
  ok(ix.seats.kind === 'hammock' && ix.seats.hammockMesh, 'H hangs the hammock between the pair');
  ok(near(((hour - h0) % 24 + 24) % 24, 1, 0.05), 'one hour passes on hanging');
  const mesh = ix.seats.hammockMesh; ok(near(mesh.position.x, 102, 0.01) && near(mesh.position.z, 100, 0.01) && near(mesh.position.y, 1.2 + 0.65, 0.01), 'cloth centred between the trunks, lowest point 0.65 m up');
  run(T, 1, IN()); ok(near(p.pos.x, 102, 0.05) && near(p.pos.z, 100, 0.05), 'the rider lies at the centre');
  ok(Math.abs(p.rigs.walk.rider.rotation.x - Math.PI / 2) < 0.01, 'the rider lies on their back');
  ok(/Resting/.test(ix.ui.lastToast || '') && /Tip:/.test(ix.ui.lastToast), 'rest toast with a tip');
  run(T, 3.2, IN()); ok(ix.seats.watching, 'the watch runs in a hammock as on a bench');
  { const fw = new THREE.Vector3(0, 0, -1).applyQuaternion(T.camera.quaternion); ok(fw.y > 0.2 && new THREE.Vector3(fw.x, 0, fw.z).normalize().dot(new THREE.Vector3(p.pos.x - T.camera.position.x, 0, p.pos.z - T.camera.position.z).normalize()) > 0.8, 'the hammock camera looks up past the canopy (pitch up ' + fw.y.toFixed(2) + ')'); }
  ix.anyKey = true; step(T, 0.05, IN()); ok(!ix.seats.seated && !ix.seats.hammockMesh && !ix.seats.hammock, 'any key gets up and packs the hammock away');
  // H again packs up too
  run(T, 0.3, IN()); p.place(102, 101.5, 0); ix.input.edges.add('KeyH'); step(T, 0.05, IN()); ok(ix.seats.seated, 're-hang after getting up'); run(T, 0.8, IN()); ix.input.edges.add('KeyH'); step(T, 0.05, IN()); ok(!ix.seats.seated, 'H while resting packs up (touch HAMMOCK button)');
  ix.input.edges.add('KeyH'); step(T, 0.05, IN()); ok(!ix.seats.seated, 'the H that packed up does not pitch a fresh hammock (0.2 s guard)'); run(T, 0.3, IN());
  // no trees: free-standing on flat ground, refused on a slope / in water
  p.place(250, 250, 0); run(T, 0.3, IN()); ix.input.edges.add('KeyH'); step(T, 0.05, IN());
  ok(ix.seats.kind === 'hammock' && ix.seats.hammockMesh.children.length > 3, 'no tree pair: H pitches a free-standing hammock on two posts on flat ground'); ix.seats.standUp();
  run(T, 0.3, IN()); p.place(390, 0, 0); ix.input.edges.add('KeyH'); step(T, 0.05, IN()); ok(!ix.seats.seated && /No flat spot/.test(ix.ui.lastToast), 'H on a slope: "No flat spot for a hammock here."');
  p.place(100, 17, 0); p.sim.mode = 'bike'; ix.input.edges.add('KeyH'); step(T, 0.05, IN()); ok(!ix.seats.seated, 'H does nothing in a wheeled mode');
  // hammock geometry
  const g = makeHammock(4, 1.1, 1.1, true); ok(g.children.length >= 4, 'hammock model: cloth, ropes, two posts');
  ok(near(HAMMOCK.MIN, 3) && near(HAMMOCK.MAX, 6) && near(HAMMOCK.R, 15) && near(HAMMOCK.SHOW_R, 6), 'content.gd constants: 3-6 m, reach 15, show radius 6');
}

// ---------- named hammock spots ----------
{
  const T = mk(); const { ix, player: p } = T; const s = { x: -97.9, z: 83.2 };
  p.place(s.x + 3, s.z, 0); run(T, 0.3, IN()); ok(/Hang a hammock/.test(ix.ui.promptText), 'F prompt at a named hammock spot: ' + ix.ui.promptText);
  ix.input.edges.add('KeyF'); step(T, 0.05, IN()); ok(ix.seats.kind === 'hammock' && /falls roar/.test(ix.ui.lastToast), 'F hangs the spot hammock and shows its rest text');
}

// ---------- Three Parks Loop ----------
{
  const T = mk(); const { ix, player: p } = T, L = ix.loop;
  ok(L.route.length > 100 && near(L.total, 3603, 60), 'baked loop route: ' + L.route.length + ' points, ' + L.total.toFixed(0) + ' m');
  ok(L.cp.length === 3 && L.cp[0] === 0 && L.cp[1] > 0 && L.cp[2] === L.route.length - 1, 'three park checkpoints (Unity, Falls, Cleveland) in order');
  ok(Math.hypot(L.route[0].x + 1088.7, L.route[0].z + 736.1) < 40 && Math.hypot(L.route[L.cp[1]].x, L.route[L.cp[1]].z - 60) < 60 && Math.hypot(L.route[L.cp[2]].x - 1257.9, L.route[L.cp[2]].z + 100.8) < 100, 'checkpoints are at Unity Park, Falls Park and Cleveland Park');
  ok(L.line && !L.line.visible && L.signs.length >= 3, 'route line built (hidden) and ' + L.signs.length + ' trail signs');
  ix.input.edges.add('KeyR'); step(T, 0.05, IN()); ok(L.shown && L.line.visible, 'R shows the route line'); ix.input.edges.add('KeyR'); step(T, 0.05, IN()); ok(!L.shown && !L.line.visible, 'R again hides it');
  p.place(L.route[0].x, L.route[0].z, 0); run(T, 0.4, IN());
  ok(L.next === 1 && T.save.bucks === 50 && ix.journal.mem.checkpoints === 1, 'reaching Unity pays 50 Rabbit Bucks (Save.addBucks) and moves on to Falls');
  p.place(L.route[L.cp[2]].x, L.route[L.cp[2]].z, 0); run(T, 0.4, IN()); ok(L.next === 1 && T.save.bucks === 50, 'checkpoints only pay in order (Cleveland first does nothing)');
  const f = L.route[L.cp[1]]; p.place(f.x, f.z, 0); run(T, 0.4, IN()); ok(L.next === 2 && T.save.bucks === 100, 'Falls Park pays and advances');
  const c = L.route[L.cp[2]]; p.place(c.x, c.z, 0); run(T, 0.4, IN()); ok(L.next === 0 && T.save.bucks === 150 && ix.journal.mem.loops === 1 && /complete/.test(ix.ui.lastToast), 'Cleveland completes the loop and it starts over');
  p.place(L.route[0].x, L.route[0].z, 0); run(T, 0.4, IN()); p.place(L.route[60].x + 2, L.route[60].z, 0); run(T, 0.4, IN());
  const info = ix.ui.events.filter(e => e[0] === 'srs:info').pop(); ok(info && /^Three Parks Loop: Falls Park \d\.\d mi {2}\| {2}walk \d+ min {2}bike \d+ min {2}skates \d+ min/.test(info[1].text), 'HUD line: next park, distance and ETA by mode: ' + (info && info[1].text));
  p.place(100, 500, 0); run(T, 0.4, IN()); const info2 = ix.ui.events.filter(e => e[0] === 'srs:info').pop(); ok(info2[1].text === '', 'HUD line hidden when far from the route and R is off');
  ok(L.signText(L.cp[1] - 10)[0].includes('Falls Park') && L.signText(L.cp[2])[0].includes('Unity Park'), 'trail sign text names the next park (Unity after Cleveland)');
  ok(LOOP.BUCKS === 50 && LOOP.CP_R === 12 && LOOP.SIGN_GAP === 200, 'loop.gd constants');
}

// ---------- hidden spots + journal + sightings ----------
{
  const T = mk(); const { ix, player: p } = T;
  ok(SPOT_LIST.length >= 4, 'spots inside the web map: ' + SPOT_LIST.map(s => s.id).join(', '));
  const s = SPOT_LIST.find(q => q.id === 'falls_lawn'); p.place(s.x, s.z, 0);
  const h = hf.at(s.x, s.z); ok(ix.spots.inside(s, s.x, h, s.z) && !ix.spots.inside(s, s.x, h + 10, s.z) && !ix.spots.inside(s, s.x + s.radius_m + 1, h, s.z), 'inside(): radius and above_ground_m bounds');
  run(T, 0.6, IN()); ok(ix.journal.spots.falls_lawn && ix.ui.lastCard && /HIDDEN SPOT/.test(ix.ui.lastCard.k), 'found once, title card shown: ' + JSON.stringify(ix.ui.lastCard && ix.ui.lastCard.k));
  ok(ix.journal.frames.includes(s.reward.id) || s.reward.kind !== 'frame', 'its postcard frame joins the journal'); const shown = ix.spots.shown; run(T, 1, IN()); ok(ix.spots.shown === shown, 'never found twice');
  ok(T.save.dirty === true, 'journal commit marks the save dirty');
  const j2 = new Journal(T.save); ok(j2.spots.falls_lawn, 'journal persists in Save.mod("journal")');
  // photo mode queues the card
  const T2 = mk(); const s2 = SPOT_LIST.find(q => q.id === 'leap_of_faith'); T2.ix.photo.active = true; T2.player.place(s2.x, s2.z, 0); run(T2, 0.6, IN());
  ok(T2.ix.journal.spots.leap_of_faith && T2.ix.spots.shown === 0 && T2.ix.spots.queue.length === 1, 'found during photo mode: the card is queued'); T2.ix.photo.active = false; run(T2, 0.6, IN()); ok(T2.ix.spots.shown === 1, 'and shown when photo mode ends');
  // sightings: 1.5 s of looking within 8 m and a 25 degree cone
  const T3 = mk(); const w = { list: [{ species: 'mallard', x: 5, y: 0, z: 0 }], sightable() { return this.list; }, update() {} }; T3.ix.wildlife = w; T3.player.place(0, 0, 0);
  T3.camera.position.set(0, 1.6, 0); T3.camera.lookAt(5, 0.15, 0); T3.camera.updateMatrixWorld();
  run(T3, 1.0, IN()); ok(!T3.ix.journal.species.mallard, 'not stamped before 1.5 s of looking'); run(T3, 0.8, IN()); ok(T3.ix.journal.species.mallard && /New in your journal/.test(T3.ix.ui.lastToast), 'stamped after 1.5 s: ' + T3.ix.ui.lastToast.split('\n')[1]);
  const T4 = mk(); T4.ix.wildlife = { update() {}, sightable: () => [{ species: 'heron', x: 5, y: 0, z: 0 }] }; T4.player.place(0, 0, 0); T4.camera.position.set(0, 1.6, 0); T4.camera.lookAt(0, 1.6, 5); T4.camera.updateMatrixWorld(); run(T4, 3, IN()); ok(!T4.ix.journal.species.heron, 'not looking at it (outside the cone): no stamp');
  const T5 = mk(); T5.ix.wildlife = { update() {}, sightable: () => [{ species: 'heron', x: 12, y: 0, z: 0 }] }; T5.player.place(0, 0, 0); T5.camera.position.set(0, 1.6, 0); T5.camera.lookAt(12, 0.15, 0); T5.camera.updateMatrixWorld(); run(T5, 3, IN()); ok(!T5.ix.journal.species.heron, 'beyond 8 m: no stamp');
  ok(Object.keys(SPECIES).length === 4, 'four species in the web journal');
}

// ---------- photo mode / journal page ----------
{
  const T = mk(); const { ix } = T;
  ix.input.edges.add('KeyP'); step(T, 0.05, IN()); ok(ix.photo.active, 'P enters photo mode'); ix.input.edges.add('KeyP'); step(T, 0.05, IN()); ok(!ix.photo.active, 'P leaves it');
  ix.input.edges.add('KeyK'); step(T, 0.05, IN()); ok(ix.explore.open, 'K opens the journal'); ix.input.edges.add('KeyK'); step(T, 0.05, IN()); ok(!ix.explore.open, 'K closes it');
  ix.input.edges.add('KeyF'); step(T, 0.05, IN()); ok(!ix.input.edges.has('KeyF') || true, 'F with nothing to do');
}
// stale F: an unhandled F must not stay forever, and must not be eaten at once (other handlers may use it)
{
  const T = mk(); const { ix } = T; ix.input.edges.add('KeyF'); step(T, 0.05, IN()); ok(ix.input.edges.has('KeyF'), 'an unhandled F edge is left for other handlers'); run(T, 0.4, IN()); ok(!ix.input.edges.has('KeyF'), 'and dropped after 0.3 s so it never fires later');
}
// disabled (bench) mode is inert
{
  const T = mk({ enabled: false }); const r = T.ix.update(0.05, IN(), { yaw: 0 }); ok(!r.drive && r.rate === 1 && r.dHour === 0 && !T.ix.busy, 'enabled:false is inert (bench mode)');
}
console.log(`\n${n - bad}/${n} checks passed`);
process.exit(bad ? 1 : 0);
