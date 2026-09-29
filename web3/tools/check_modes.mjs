// Headless travel-mode checks (node, no browser): node web3/tools/check_modes.mjs
// Drives src/modes/physics.js (the port of game/player/player.gd) on synthetic ground and asserts the Godot numbers.
import { createSim, step, setMode, MODES, C } from '../src/modes/physics.js';
import { FollowCam, CAM } from '../src/modes/camera.js';
import { Obstacles } from '../src/modes/obstacles.js';

let fails = 0, n = 0;
const ok = (name, cond, info = '') => { n++; if (!cond) fails++; console.log((cond ? 'PASS ' : 'FAIL ') + name + (info ? '  ' + info : '')); };
const near = (name, v, want, tol) => ok(name, Math.abs(v - want) <= tol, `got ${v.toFixed(3)} want ${want} +-${tol}`);
const DT = 1 / 120;
const IDLE = { throttle: 0, steer: 0, jump: false, jumpPressed: false, sprint: false, jetDown: false };
const flat = { groundAt: () => 0 };
const mk = (mode, x = 0, z = 0) => { const s = createSim(); s.x = x; s.z = z; s.mode = mode; setMode(s, mode); return s; };
const run = (s, inp, secs, env = flat, fn) => { for (let t = 0; t < secs; t += DT) { step(s, typeof inp === 'function' ? inp(t) : inp, DT, env); fn && fn(t); } };
const fwd = (extra = {}) => ({ ...IDLE, throttle: 1, ...extra });

// 1. top speeds per mode (Godot MODES table) and sprint multipliers
for (const [m, v] of [['walk', 8], ['bike', 14], ['ebike', 18], ['skates', 7], ['trishaw', 6], ['jetpack', 21]]) {
  const s = mk(m); s.freePlay = true;
  if (m === 'jetpack') { s.y = 50; s.onFloor = false; }
  run(s, fwd(), 12, m === 'jetpack' ? { groundAt: () => 0 } : flat);
  near(`${m} top speed`, s.speed, v, 0.01);
}
{ const s = mk('walk'); run(s, fwd({ sprint: true }), 4); near('walk sprint = 1.8x (14.4)', s.speed, 14.4, 0.01); }
{ const s = mk('bike'); run(s, fwd({ sprint: true }), 4); near('bike sprint = 1.35x (18.9)', s.speed, 18.9, 0.01); }
{ const s = mk('ebike'); run(s, fwd({ sprint: true }), 4); near('ebike sprint = 1.35x (24.3)', s.speed, 24.3, 0.01); }
{ const s = mk('walk'); run(s, fwd({ sprint: true }), 8); let sum = 0, cnt = 0; run(s, fwd({ sprint: true }), 6, flat, () => { sum += s.speed; cnt++; }); ok('sprint drains stamina in 6 s, then it cannot be held', s.stamina < 0.2 && sum / cnt < 12, `stam ${s.stamina.toFixed(2)} avg ${(sum / cnt).toFixed(1)}`); }
{ const s = mk('walk'); s.freePlay = true; run(s, fwd({ sprint: true }), 10); ok('free play: sprint never tires', s.stamina === 1 && s.speed > 14); }
// accel / brake
{ const s = mk('trishaw'); run(s, fwd(), 1); near('trishaw accel 1.8 m/s^2', s.speed, 1.8, 0.05); }
{ const s = mk('bike'); run(s, fwd(), 3); const a = s.speed; run(s, IDLE, 0.25); near('release brakes at 2x accel (bike 44 m/s^2)', a - s.speed, Math.min(a, 44 * 0.25), 0.5); }
{ const s = mk('walk'); run(s, { ...IDLE, throttle: -1 }, 3); near('reverse = 0.3x speed', s.speed, -2.4, 0.01); }
// turn rates (deg/s), scaled by speed on wheels
{ const s = mk('walk'); const h0 = s.heading; run(s, { ...IDLE, steer: 1 }, 0.5); near('walk turns 200 deg/s', (s.heading - h0) * 180 / Math.PI, 100, 0.5); }
{ const s = mk('bike'); run(s, fwd(), 3); const h0 = s.heading; run(s, fwd({ steer: 1 }), 0.5); near('bike turns 110 deg/s at speed', (s.heading - h0) * 180 / Math.PI, 55, 0.5); }
{ const s = mk('bike'); const h0 = s.heading; run(s, { ...IDLE, steer: 1 }, 0.5); ok('bike cannot turn when stopped', Math.abs(s.heading - h0) < 1e-6); }

// 2. jump / bunny hop height (peak above ground)
const peak = (mode, expect) => {
  const s = mk(mode); s.speed = 0; let hi = 0, first = true;
  run(s, () => { const j = first; first = false; return { ...IDLE, jump: j, jumpPressed: j }; }, 1.5, flat, () => { hi = Math.max(hi, s.y); });
  near(`${mode} jump peak`, hi, expect, 0.03);
  ok(`${mode} lands`, s.onFloor && s.y === 0);
};
peak('walk', C.JUMP_H); peak('bike', C.HOP_H); peak('ebike', C.HOP_H); peak('skates', C.HOP_H); peak('trishaw', C.HOP_H);
{ const s = mk('jetpack'); s.freePlay = true; let hi = 0, first = true;
  run(s, () => { const j = first; first = false; return { ...IDLE, jump: j, jumpPressed: j }; }, 1.5, flat, () => { hi = Math.max(hi, s.y); });
  near('jetpack ground jump peak (JUMP_H)', hi, C.JUMP_H, 0.03); }

// 3. curb step-up: walk 0.35, wheels 0.25; blocked above; eased visual
const curb = (h, x0 = 4) => ({ groundAt: (x) => (x > x0 ? h : 0) });
const cross = (mode, h, opt = {}) => {
  const s = mk(mode); s.heading = Math.PI / 2; s.x = 0; const env = curb(h);   // facing +x
  let minSmooth = 0; run(s, fwd(), 3, env, () => { minSmooth = Math.min(minSmooth, s.stepSmooth); });
  return { s, minSmooth };
};
{ const r = cross('walk', 0.30); ok('walk steps up a 0.30 m curb', r.s.x > 6 && Math.abs(r.s.y - 0.30) < 1e-6, `x ${r.s.x.toFixed(2)}`); ok('step-up visual is eased (offset < 0 then decays)', r.minSmooth < -0.1 && r.s.stepSmooth === 0, `min ${r.minSmooth.toFixed(2)}`); }
{ const r = cross('walk', 0.40); ok('walk blocked by a 0.40 m ledge', r.s.x < 4.01 && r.s.y === 0, `x ${r.s.x.toFixed(2)}`); }
for (const m of ['bike', 'ebike', 'skates', 'trishaw']) {
  const a = cross(m, 0.20), b = cross(m, 0.30);
  ok(`${m} steps up 0.20 m, blocked by 0.30 m`, a.s.x > 6 && Math.abs(a.s.y - 0.2) < 1e-6 && b.s.x < 4.01, `x ${a.s.x.toFixed(2)} / ${b.s.x.toFixed(2)}`);
}
{ // hop clears a 0.4 m ledge that plain riding cannot (HOP_H 0.5 vs step 0.25)
  const s = mk('bike'); s.heading = Math.PI / 2; const env = curb(0.4, 12); run(s, fwd(), 2, env, () => {});
  ok('bike stops at 0.4 m ledge without hopping', s.x < 12.01, `x ${s.x.toFixed(2)}`);
  const s2 = mk('bike'); s2.heading = Math.PI / 2; run(s2, fwd(), 1.6, env); let done = false;
  run(s2, (t) => { const j = !done && s2.x > 10.7; if (j) done = true; return fwd({ jump: j, jumpPressed: j }); }, 1.0, env);
  ok('bike bunny-hop clears a 0.4 m ledge', s2.x > 13 && Math.abs(s2.y - 0.4) < 1e-6, `x ${s2.x.toFixed(2)} y ${s2.y.toFixed(2)}`);
}
{ // smooth 20 degree hill is not a wall
  const s = mk('bike'); s.heading = Math.PI / 2; const env = { groundAt: (x) => Math.max(0, x - 5) * 0.36 }; run(s, fwd(), 3, env);
  ok('bike rides a 20 deg slope (no false wall)', s.x > 20 && s.onFloor, `x ${s.x.toFixed(1)}`);
}
{ // walking off a big drop leaves the ground
  const s = mk('walk'); s.heading = Math.PI / 2; s.y = 0; const env = { groundAt: (x) => (x > 3 ? -3 : 0) }; let air = false;
  run(s, fwd(), 1.5, env, () => { if (!s.onFloor) air = true; }); ok('walk off a 3 m drop: airborne then lands', air && s.onFloor && Math.abs(s.y + 3) < 1e-6);
}
{ // push-out from people/cars/buses; skipped when > 2.2 m above ground
  const env = { groundAt: () => 0, pushOut: (x, z, r, y, o) => { const d = Math.hypot(x - 5, z), pen = r + 0.3 - d; o[0] = pen > 0 ? (x - 5) / (d || 1) * pen : 0; o[1] = pen > 0 ? z / (d || 1) * pen : 0; return o; } };
  const s = mk('walk'); s.heading = Math.PI / 2; run(s, fwd(), 3, env); ok('walk is pushed out of a person and slowed', s.x < 5 - 0.5 && s.speed <= 8, `x ${s.x.toFixed(2)}`);
  const j = mk('jetpack'); j.freePlay = true; j.heading = Math.PI / 2; j.y = 6; j.onFloor = false; j.speed = 8;
  run(j, fwd(), 1.5, { ...env, groundAt: () => 0 }); ok('push-out skipped > 2.2 m above ground', j.x > 5);
}

// 4. jetpack (Bennett's spec): gravity with no input; level with forward input; pitch only from forward; Space = climb
const air = () => { const s = mk('jetpack'); s.freePlay = false; s.y = 30; s.onFloor = false; s.fuel = 1; return s; };
{ const s = air(); run(s, IDLE, 1.0); near('no input: falls under gravity (vy = -9.8 after 1 s)', s.vy, -9.8, 0.2); ok('falling: y decreased ~4.9 m', Math.abs(30 - s.y - 4.9) < 0.3, s.y.toFixed(2)); ok('no lean when just falling', Math.abs(s.visPitch) < 1e-6);
  run(s, IDLE, 4); ok('it lands', s.onFloor && s.y === 0); }
{ const s = air(); s.vy = -6; run(s, fwd(), 2); near('forward, no power: holds altitude (vy -> 0)', s.vy, 0, 0.01); ok('level flight keeps y', Math.abs(s.y - 30) < 3.0, s.y.toFixed(2));
  const y1 = s.y; run(s, fwd(), 3); near('  ...and stays level', s.y, y1, 0.01); ok('forward lean ~78 deg from forward input', Math.abs(s.visPitch * 180 / Math.PI + 78) < 3, (s.visPitch * 180 / Math.PI).toFixed(1)); ok('fuel burns slowly in level flight', Math.abs(s.fuel - 0.8) < 0.02, s.fuel.toFixed(3)); }
{ const s = air(); run(s, { ...IDLE, jump: true }, 3); near('Space alone climbs at 4.5 m/s max', s.vy, C.JET_CLIMB, 0.01); ok('climbing does NOT pitch forward', Math.abs(s.visPitch) < 1e-6 && s.jetPush === 0);
  ok('power burns fuel 0.2/s', Math.abs((1 - s.fuel) - 0.6) < 0.02, s.fuel.toFixed(3)); }
{ const s = air(); run(s, fwd({ jump: true }), 3); ok('forward + power: climbs and pitches', s.vy > 4 && s.visPitch < -1.2); }
{ const s = air(); run(s, { ...IDLE, jump: true }, 1); run(s, IDLE, 1); ok('releasing power with no forward input: gravity applies', s.vy < 0); }
{ const s = air(); s.fuel = 0; run(s, fwd({ jump: true }), 1); ok('no fuel: no power, no level flight (falls)', s.vy < -8 && s.y < 30); }
{ const s = air(); s.freePlay = true; s.fuel = 0; run(s, { ...IDLE, jump: true }, 2); near('free play: unlimited fuel', s.vy, C.JET_CLIMB, 0.01); }
{ const s = mk('jetpack'); s.fuel = 0.5; run(s, IDLE, 1); near('refuel 0.5/s on the ground', s.fuel, 1, 0.01); }
{ const s = air(); s.jetStrafe = 0; run(s, { ...IDLE, steer: 1 }, 2); ok('strafe banks the rider, no pitch', s.visBank < -0.1 && Math.abs(s.visPitch) < 1e-6); }
{ const s = air(); run(s, fwd(), 3); near('jetpack forward speed = 21 + push 6 in the air', Math.hypot(s.x, s.z) > 0 ? s.speed : 0, 21, 0.01); }

// 5. plane: takeoff, throttle, pitch/roll, landing / crash counters
const rwy = { groundAt: () => 0 };
const planeStart = () => { const s = mk('plane'); s.y = 0; s.heading = Math.PI / 2; s.onFloor = true; return s; };
{ const s = planeStart(); run(s, { ...IDLE, throttle: 1 }, 1); near('throttle +0.5/s', s.thr, 0.5, 0.01); run(s, { ...IDLE, throttle: 1 }, 3); near('throttle caps at 1', s.thr, 1, 1e-9); }
{ const s = planeStart(); let liftT = -1;
  run(s, { ...IDLE, throttle: 1 }, 25, rwy, (t) => { if (liftT < 0 && !s.onFloor) liftT = t; });
  ok('stays on the ground while accelerating (no rotate without pitch)', s.onFloor && s.speed > 30, `speed ${s.speed.toFixed(1)}`); near('airspeed climbs toward 70 (accel 6)', s.speed, 70, 0.01);
  run(s, { ...IDLE, throttle: 0, pitch: 1 }, 1.2, rwy); ok('pitch up at speed: lifts off', !s.onFloor && s.y > 3 && s.pitch > 0.6, `y ${s.y.toFixed(1)} pitch ${(s.pitch * 57.3).toFixed(0)}`);
  ok('pitch limit 35 deg', s.pitch <= 35 * Math.PI / 180 + 1e-9);
  run(s, { ...IDLE, steer: 1 }, 1.0, rwy); ok('roll right banks and turns right', s.roll < -0.5 * 0 - 0.5 && s.heading > Math.PI / 2 + 0.05, `roll ${(s.roll * 57.3).toFixed(0)} heading ${s.heading.toFixed(2)}`);
  ok('roll limit 60 deg', Math.abs(s.roll) <= 60 * Math.PI / 180 + 1e-9);
  run(s, IDLE, 8, rwy); ok('wings self-level with no roll input', Math.abs(s.roll) < 0.05, (s.roll * 57.3).toFixed(1)); }
{ // slow flight sinks (no stall spin) and hard touchdown crashes, gear-up touchdown crashes, soft touchdown counts a landing
  const s = mk('plane'); s.y = 100; s.onFloor = false; s.airborne = true; s.floorY = 0; s.speed = 10; s.thr = 0.14; s.gearDown = true;
  let ev = false; run(s, IDLE, 20, rwy, () => { if (s.events.crash) ev = true; }); ok('slow: sinks to the ground, hard touchdown = crash', s.crashes === 1 && ev && s.speed === 0, `crashes ${s.crashes}`);
  const t = mk('plane'); t.y = 1.5; t.onFloor = false; t.airborne = true; t.floorY = 0; t.speed = 25; t.thr = 0.357; t.pitch = 0; t.sink = 2.5;
  run(t, IDLE, 4, rwy);
  ok('soft touchdown (< 3 m/s) counts a landing', t.landings === 1 && t.crashes === 0, `landings ${t.landings} crashes ${t.crashes}`);
  const u = mk('plane'); u.y = 20; u.onFloor = false; u.airborne = true; u.floorY = 0; u.speed = 25; u.thr = 0.357; u.gearDown = false; u.sink = 2.5; u.y = 1.5; run(u, IDLE, 3, rwy);
  ok('gear-up touchdown = crash', u.crashes === 1, `crashes ${u.crashes}`);
  const g = planeStart(); step(g, { ...IDLE, gearPressed: true }, DT, rwy); ok('G toggles the gear', g.gearDown === false); }

// 6. follow camera (player.gd _follow_cam): per-mode distance, pivot height, pitch 12 deg, spring arm, never under the ground
const camRun = (mode, ground = () => 0, blocked = () => false, secs = 4, mut) => {
  const s = mk(mode); s.y = 0; s.speed = 0; const c = new FollowCam(); const env = { ground, blocked };
  for (let t = 0; t < secs; t += DT) { mut && mut(s, t); c.update(DT, s, [0, 0], env); }
  return { s, c };
};
for (const [m, d] of Object.entries(CAM.DIST)) {
  const { s, c } = camRun(m); const p = c.pos, P = c.pivot, dist = Math.hypot(p[0] - P[0], p[1] - P[1], p[2] - P[2]);
  near(`camera distance ${m}`, dist, d, 0.05);
  near(`camera pivot height ${m}`, P[1], m === 'plane' ? 2.2 : 2.35, 0.01);
  if (m === 'walk') near('camera default pitch 12 deg', Math.asin((p[1] - P[1]) / dist) * 180 / Math.PI, 12, 0.1);
  const behind = (p[0] - s.x) * Math.sin(s.heading) + (p[2] - s.z) * -Math.cos(s.heading); if (m === 'walk') ok('camera sits behind the rider', behind < -4);
}
{ const c = new FollowCam(); ok('camera FOV 65', c.fov === 65);
  const s = mk('bike'); for (let i = 0; i < 400; i++) c.update(DT, s, [0, 5], { ground: () => 0, blocked: () => false }); near('pitch clamps at +55', c.pitch * 180 / Math.PI, 55, 0.01);
  for (let i = 0; i < 400; i++) c.update(DT, s, [0, -5], { ground: () => 0, blocked: () => false }); near('pitch clamps at -25', c.pitch * 180 / Math.PI, -25, 0.01);
  for (let i = 0; i < 400; i++) c.update(DT, s, [0, 0], { ground: () => 0, blocked: () => false }); ok('  camera stays >= 0.35 m above the ground at -25 deg', c.pos[1] >= 0.349, c.pos[1].toFixed(2));
  const c2 = new FollowCam(); c2.update(DT, s, [1.0, 0], { ground: () => 0, blocked: () => false }); const y0 = c2.yaw; s.speed = 5;
  for (let i = 0; i < 400; i++) c2.update(DT, s, [0, 0], { ground: () => 0, blocked: () => false }); ok('look offset recentres after 1.5 s of moving', y0 > 0.9 && Math.abs(c2.yaw) < 0.1, c2.yaw.toFixed(3)); }
{ const { c } = camRun('bike', () => 0, (x, y, z) => z > 2.5 || Math.hypot(0, 0) > 1 && false); const P = c.pivot; const d = Math.hypot(c.pos[0] - P[0], c.pos[1] - P[1], c.pos[2] - P[2]);
  ok('spring arm pulls in when a building is behind', d < 6 - 1.5 && d >= 0.5, `arm ${d.toFixed(2)}`); }
{ const { c } = camRun('bike', (x, z) => (z > 2 ? 5 : 0)); ok('camera never below terrain', c.pos[1] >= 5.34 || c.pos[2] <= 2, `y ${c.pos[1].toFixed(2)}`); }

// 7. obstacles: people / cars / buses push the rider out unless it is high above them
{ const o = new Obstacles(); o.begin(); o.add(0, 0, 0, 0.22, 0.22, 0, -1, 1.8); const out = [0, 0];
  o.pushOut(0.3, 0, 0.35, 0, out); ok('person pushes a walker out along +x', out[0] > 0.25 && Math.abs(out[1]) < 1e-6, out.map(v => v.toFixed(2)).join(','));
  o.pushOut(0.3, 0, 0.35, 2.5, out); ok('skipped above the obstacle top (2.2 m rule)', out[0] === 0 && out[1] === 0);
  o.begin(); o.add(0, 0, 0, 1.3, 6.2, 0, -1, 3.4); o.pushOut(1.6, 1, 0.5, 3.0, out); const bx = out[0]; o.pushOut(1.6, 1, 0.5, 3.6, out); ok('bus box pushes out sideways, clears a rider above 3.4 m', bx > 0.1 && out[0] === 0, bx.toFixed(2)); }

console.log(`\n${n - fails}/${n} passed`);
process.exit(fails ? 1 : 0);
