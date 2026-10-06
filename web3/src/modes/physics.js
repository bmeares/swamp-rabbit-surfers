// Travel-mode simulation, ported from game/player/player.gd (_drive / _fly / _move_with_curb_step / _push_out).
// Pure JS (no THREE, no DOM) so the node harness web3/tools/check_modes.mjs can drive it headless.
// Frame: x east, z south, y up, heading h: forward = (sin h, -cos h) (Godot rotation.y = -h). steer/roll: right = +1.
export const G = 9.8;
export const MODES = {
  cargo_bike: {speed:12,accel:18,turn:95,r:.5},
  scooter: {speed:16,accel:20,turn:120,r:.5},
  walk:    { speed: 8.0,  accel: 20.0, turn: 200, r: 0.35 },
  bike:    { speed: 14.0, accel: 22.0, turn: 110, r: 0.5 },
  ebike:   { speed: 18.0, accel: 24.0, turn: 100, r: 0.5 },
  skates:  { speed: 7.0,  accel: 5.0,  turn: 150, r: 0.5 },
  trishaw: { speed: 6.0,  accel: 1.8,  turn: 70,  r: 0.8 },
  jetpack: { speed: 21.0, accel: 36.0, turn: 180, r: 0.35 },
  plane:   { speed: 70.0, accel: 6.0,  turn: 0,   r: 2.5 },
};
export const MODE_IDS = ['cargo_bike', 'scooter', 'walk', 'bike', 'ebike', 'skates', 'trishaw', 'jetpack', 'plane'];
export const NAMES = { cargo_bike: 'Cargo bike', scooter: 'E-scooter', walk: 'On foot', bike: 'Bike', ebike: 'E-bike', skates: 'Skates', trishaw: 'Trishaw', jetpack: 'Jetpack', plane: 'Plane' };
export const C = {
  SPRINT: 1.8, SPRINT_WHEELS: 1.35, SPRINT_MODES: ['cargo_bike','scooter','walk', 'bike', 'ebike', 'skates', 'trishaw'],
  STAMINA_DRAIN: 1 / 6, STAMINA_REGEN: 0.25,
  JUMP_H: 1.2, HOP_H: 0.5,
  JET_ACCEL: 15.0, JET_FWD: 6.0, JET_CLIMB: 4.5, JET_DESCEND: 5.0, JET_HOVER_BURN: 0.04, JET_BURN: 0.2, JET_REFUEL: 0.5,
  LIFT_V: 30.0, LAND_VY: 3.0,
  STEP_FOOT: 0.35, STEP_WHEEL: 0.25, STEP_COYOTE: 0.12, OBSTACLE_TOP: 2.2, BUS_TOP: 3.4,
  PITCH_RATE: 40, ROLL_RATE: 80, YAW_RATE: 25,
};
const RAD = Math.PI / 180;
const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
export const moveToward = (a, b, d) => Math.abs(b - a) <= d ? b : a + Math.sign(b - a) * d;
const lerp = (a, b, t) => a + (b - a) * t;
const stepOf = (mode) => (mode === 'walk' || mode === 'jetpack') ? C.STEP_FOOT : C.STEP_WHEEL;

export function createSim() {
  return {
    mode: 'walk', x: 0, y: 0, z: 0, heading: 0, speed: 0, vy: 0, vx: 0, vz: 0,
    throttle: 0, sprinting: false, winded: false, stamina: 1, fuel: 1, freePlay: false, speedMult: 1,
    jetStrafe: 0, jetPush: 0,
    thr: 0, sink: 0, gearDown: true, airborne: false, lastVy: 0, landings: 0, crashes: 0, pitch: 0, roll: 0, floorY: 0,
    onFloor: true, grace: 0, stepSmooth: 0, blockedS: 0, height: 0,
    visPitch: 0, visBank: 0,            // jetpack lean: pitch only from forward input, bank from strafe
    events: { crash: false, stuck: false, land: false },
  };
}

export function setMode(s, mode) {
  s.mode = mode;
  if (mode === 'plane') { s.thr = 0; s.sink = 0; s.gearDown = true; s.pitch = 0; s.roll = 0; s.speed = 0; s.airborne = false; s.floorY = s.y; }
  else { s.pitch = 0; s.roll = 0; s.thr = 0; s.jetPush = 0; s.jetStrafe = 0; }
}

// Nudge (x,z) out of any obstacle and damp speed when driving into it (player.gd _push_out / _bus_push).
function applyPush(s, env, r) {
  if (!env.pushOut || s.mode === 'plane') return;
  if (s.height > C.OBSTACLE_TOP) return;
  const o = env.pushOut(s.x, s.z, r, s.y, s._po || (s._po = [0, 0]));
  if (!o || (o[0] === 0 && o[1] === 0)) return;
  s.x += o[0]; s.z += o[1];
  const l = Math.hypot(o[0], o[1]) || 1, fx = Math.sin(s.heading), fz = -Math.cos(s.heading), d = (fx * o[0] + fz * o[1]) / l;
  if (d < -0.3 && s.speed > 0) s.speed = Math.min(s.speed, 0.6);
  else if (d > 0.3 && s.speed < 0) s.speed = Math.max(s.speed, -0.6);
}

// One physics tick. inp: {throttle, steer, jump, jumpPressed, sprint, jetDown, gearPressed, pitch, yaw, roll}
// env:  {groundAt(x,z,y), collide?(x,z,r,y,out), pushOut?(x,z,r,y,out)}
export function step(s, inp, dt, env) {
  s.events.crash = s.events.stuck = s.events.land = false;
  if (s.mode === 'plane') return fly(s, inp, dt, env);
  const m = MODES[s.mode], mode = s.mode, foot = mode === 'walk';
  const wasFloor = s.onFloor;
  const throttle = s.throttle = inp.throttle, steer = inp.steer;
  const fp = s.freePlay;
  if (s.stamina <= 0) s.winded = true; else if (s.stamina >= 0.5) s.winded = false;   // latch: Godot flickers at 0 and sustains sprint
  s.sprinting = C.SPRINT_MODES.includes(mode) && !!inp.sprint && throttle > 0.1 && (fp || (s.stamina > 0 && !s.winded));
  const drain = C.STAMINA_DRAIN * (foot ? 1 : 0.75) * (fp ? 0 : 1);
  s.stamina = clamp(s.stamina + (s.sprinting ? -drain : C.STAMINA_REGEN) * dt, 0, 1);
  const top = m.speed * (s.sprinting ? (foot ? C.SPRINT : C.SPRINT_WHEELS) : 1) * s.speedMult;
  const target = throttle * top * (throttle >= 0 ? 1 : 0.3);
  s.speed = moveToward(s.speed, target, m.accel * dt * (Math.abs(target) < Math.abs(s.speed) ? 2 : 1));
  s.heading += m.turn * RAD * steer * dt * (foot ? 1 : mode === 'jetpack' ? 0.7 : clamp(Math.abs(s.speed) / 2, 0, 1));
  let vy = s.vy - G * dt;
  if (wasFloor && inp.jumpPressed) vy = Math.sqrt(2 * G * ((foot || mode === 'jetpack') ? C.JUMP_H : C.HOP_H));
  let pushX = 0, pushZ = 0;
  if (mode === 'jetpack') {
    s.jetStrafe = lerp(s.jetStrafe, steer * m.speed, 1 - Math.exp(-5 * dt));
    const canFly = s.fuel > 0 || fp;
    const thrusting = !!inp.jump && canFly && !(wasFloor && inp.jumpPressed);
    const fwdIn = throttle > 0.1 && canFly && !wasFloor;
    s.jetPush = moveToward(s.jetPush, fwdIn ? C.JET_FWD : 0, m.accel * dt);
    const descend = !!inp.jetDown && !wasFloor;
    if (thrusting) { vy = moveToward(s.vy, C.JET_CLIMB, C.JET_ACCEL * dt); if (!fp) s.fuel = Math.max(0, s.fuel - C.JET_BURN * dt); }
    else if (wasFloor) s.fuel = Math.min(1, s.fuel + C.JET_REFUEL * dt);
    else if (descend && canFly) vy = moveToward(s.vy, -C.JET_DESCEND, C.JET_ACCEL * dt);
    else if (fwdIn) { vy = moveToward(s.vy, 0, C.JET_ACCEL * dt); if (!fp) s.fuel = Math.max(0, s.fuel - C.JET_HOVER_BURN * dt); }
    // else: gravity (vy already carries -G*dt)
    const rx = Math.cos(s.heading), rz = Math.sin(s.heading), fx = Math.sin(s.heading), fz = -Math.cos(s.heading);
    pushX = rx * s.jetStrafe + fx * s.jetPush; pushZ = rz * s.jetStrafe + fz * s.jetPush;
    // lean: forward input only (never from climbing), banking from strafe
    const kk = clamp(dt * 5, 0, 1);
    s.visPitch = lerp(s.visPitch, -clamp(s.jetPush / C.JET_FWD, 0, 1) * 78 * RAD, kk);
    s.visBank = lerp(s.visBank, -clamp(s.jetStrafe / 7, -1, 1) * 0.22, kk);
  } else { s.jetStrafe = 0; s.jetPush = 0; s.visPitch = s.visBank = 0; }
  const fx = Math.sin(s.heading), fz = -Math.cos(s.heading);
  const hvx = fx * s.speed + pushX, hvz = fz * s.speed + pushZ;
  const ox = s.x, oz = s.z, oy = s.y;
  s.vx = hvx; s.vz = hvz;
  moveWithCurbStep(s, hvx, hvz, vy, dt, env, m.r, wasFloor);
  applyPush(s, env, m.r);
  // block detection -> recover_stuck
  const moved = Math.hypot(s.x - ox, s.z - oz) / Math.max(dt, 1e-3);
  if (mode !== 'jetpack' && Math.abs(throttle) > 0.35 && Math.abs(s.speed) > 0.5 && s.onFloor && moved < Math.max(0.15, Math.abs(s.speed) * 0.08)) s.blockedS += dt; else s.blockedS = 0;
  if (s.blockedS >= 2) { s.blockedS = 0; s.events.stuck = true; }
  s.stepSmooth = moveToward(s.stepSmooth, 0, dt * 1.5);   // eased visual for step-ups
  void oy;
}

// Horizontal move with building collision, curb step-up (rise <= step height) and ground contact.
function moveWithCurbStep(s, hvx, hvz, vy, dt, env, r, wasFloor) {
  const H = stepOf(s.mode);
  let nx = s.x + hvx * dt, nz = s.z + hvz * dt;
  if (env.collide) {
    const o = s._c || (s._c = [0, 0]);
    env.collide(nx, nz, r, s.y + 0.3, o);
    if (o[0] !== nx || o[1] !== nz) {
      const px = o[0] - nx, pz = o[1] - nz, l = Math.hypot(px, pz) || 1, ux = px / l, uz = pz / l, dn = hvx * ux + hvz * uz;
      if (dn < 0) { s.speed *= 0.6; }
      nx = o[0]; nz = o[1];
    }
  }
  s.grace = wasFloor ? C.STEP_COYOTE : Math.max(0, s.grace - dt);
  let g = env.groundAt(nx, nz, s.y);
  const hd = Math.hypot(nx - s.x, nz - s.z);
  // feet-level reference: on the floor (or coyote) use the current y, in the air the y we would reach
  const inAir = !wasFloor && s.grace <= 0;
  const yRef = inAir ? s.y + vy * dt : s.y;
  const rise = g - yRef;
  if (rise > H && rise > 0.9 * hd) {
    // a wall: too tall to step. Slide: keep the old position (a full engine would slide along it)
    nx = s.x; nz = s.z; g = env.groundAt(nx, nz, s.y);
    if (s.speed > 0) s.speed *= 0.6;
  }
  s.x = nx; s.z = nz;
  const oldY = s.y;
  let y = s.y + vy * dt;
  let floor = false;
  const snap = 0.3 + hd * 1.0;               // stay glued on descents and small drops
  if (vy <= 0 && y <= g + 1e-6) { y = g; floor = true; vy = 0; }
  else if (wasFloor && vy <= 0 && s.y - g <= snap && s.y >= g) { y = g; floor = true; vy = 0; }
  else if (vy > 0 && wasFloor && y < g) { y = g; }      // rising slope
  if (floor && y - oldY > 0.03) s.stepSmooth = clamp(s.stepSmooth - (y - oldY), -H, 0);
  if (floor && !wasFloor && s.vy < -1) s.events.land = true;
  s.y = y; s.vy = vy; s.onFloor = floor; s.height = y - g;
}

function fly(s, inp, dt, env) {
  const m = MODES.plane, onGround = s.onFloor;
  s.thr = clamp(s.thr + (inp.throttle || 0) * 0.5 * dt, 0, 1);
  const brake = onGround && (inp.throttle || 0) < 0 && s.thr === 0;
  s.speed = moveToward(s.speed, s.thr * m.speed, (brake ? 10 : m.accel) * dt);
  const pitchIn = inp.pitch || 0, rollIn = -(inp.steer || 0), yawIn = inp.yaw || 0;   // left-positive like Godot
  if (inp.gearPressed) s.gearDown = !s.gearDown;
  s.pitch = clamp(s.pitch + C.PITCH_RATE * RAD * pitchIn * dt, -35 * RAD, 35 * RAD);
  if (onGround) {
    s.pitch = Math.max(s.speed > C.LIFT_V * 0.8 ? s.pitch : 0, 0);
    s.roll = moveToward(s.roll, 0, dt);
    s.heading -= C.YAW_RATE * 1.5 * RAD * (yawIn + rollIn) * dt * clamp(s.speed / 5, 0, 1);
  } else {
    s.roll = clamp(s.roll + C.ROLL_RATE * RAD * rollIn * dt, -60 * RAD, 60 * RAD);
    if (rollIn === 0) s.roll = moveToward(s.roll, 0, 0.5 * dt);
    s.heading -= (C.YAW_RATE * RAD * yawIn + Math.sin(s.roll) * 0.6) * dt;
  }
  const lift = clamp(s.speed / C.LIFT_V, 0, 1);
  s.sink = moveToward(s.sink, (1 - lift) * 15, G * dt);
  const cp = Math.cos(s.pitch);
  const vx = Math.sin(s.heading) * cp * s.speed, vz = -Math.cos(s.heading) * cp * s.speed;
  let vy = Math.sin(s.pitch) * s.speed - s.sink;
  if (onGround && vy < 0) vy = -0.5;
  s.lastVy = vy;
  let nx = s.x + vx * dt, nz = s.z + vz * dt;
  if (env.collide) {
    const o = s._c || (s._c = [0, 0]);
    env.collide(nx, nz, m.r, s.y + 1, o);
    nx = o[0]; nz = o[1];
  }
  const g = env.groundAt(nx, nz, s.y + 1e3);
  let y = s.y + vy * dt, floor = false;
  if (y <= g + 1e-6 && vy <= 0) { y = g; floor = true; }
  s.x = nx; s.z = nz; s.y = y; s.vy = floor ? 0 : vy; s.onFloor = floor; s.height = y - g; s.vx = vx; s.vz = vz;
  if (s.airborne && floor) {
    s.airborne = false;
    if (s.lastVy < -C.LAND_VY || !s.gearDown) { s.crashes++; s.speed = 0; s.thr = 0; s.events.crash = true; }
    else { s.landings++; s.events.land = true; }
  } else if (!floor && s.y > s.floorY + 3) s.airborne = true;
  if (floor) s.floorY = s.y;
  s.visPitch = s.visBank = 0;
}
