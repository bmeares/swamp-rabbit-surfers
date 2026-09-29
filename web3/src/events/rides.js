// Group rides and the Unity Park time trial (pure logic, no THREE).
//  GroupRide: a no-drop pack of cyclists rolling round the Three Parks Loop (the baked SRT route). `update(dt, rider)` moves the pack (slower when the rider is behind it, so
//   nobody is dropped; a little faster when the rider is ahead so it does not get left), `slots()` gives each member's place, and while the rider stays within 14 m of a member
//   on wheels the distance ridden together accumulates (`together`, pays `bucks` at `meters`). The pack is virtual: agents exist only while the rider is within 210 m
//   (`agents` are crowd agents in mode 'zone' with zone = this; the crowd calls `stepAgent`). Web-native: the Godot game has no group ride.
//  Trial: main.gd time trial, three checkpoints (8 m ring); the first starts the clock, the third pays clamp(400 - 2 * secs, 50, 400) Rabbit Bucks.
import { prepareZone, pathAt, nearestOnPath } from './zone.js';
import { POSE } from '../life/people.js';

const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));
export class GroupRide {
  constructor(def, loopPts) {
    this.def = def; this.route = prepareZone({ path: Float64Array.from(loopPts) }); this.L = this.route.len; this.kind = 'pack';
    this.active = false; this.S = 0; this.speed = def.pace; this.v = 0; this.together = 0; this.claimed = false; this.agents = []; this.n = def.riders; this.near = 1e9; this.nearAgent = null; this.mat = false; this.rider = null; this.gap = 0;
  }
  at(s) { const p = pathAt(this.route, ((s % this.L) + this.L) % this.L); return p; }
  start(rider) {
    this.active = true; this.together = 0; this.claimed = false; this.v = 0; this.S = 0;
    if (rider) { const [s, d] = nearestOnPath(this.route, rider.x, rider.z); if (d < 700) this.S = s + 55; }   // rolls out just ahead of a rider who is near the loop
  }
  stop() { this.active = false; }
  slots() {
    const out = [];
    for (let j = 0; j < this.n; j++) {
      const row = Math.floor((j + 1) / 2), side = j === 0 ? 0 : (j % 2 ? -1 : 1), s = this.S - row * 2.6 - (j === 0 ? 0 : 0.4 * (j % 3)), [x, z, dx, dz] = this.at(s), lat = 0.75 + side * 0.85 + (j * 0.37 % 0.3 - 0.15);
      out.push({ x: x - dz * lat, z: z + dx * lat, yaw: Math.atan2(dx, dz), dx, dz, j });
    }
    return out;
  }
  center() { return this.at(this.S - 5); }
  update(dt, rider) {
    this.rider = rider; if (!this.active) return;
    const [cx, cz, dx, dz] = this.at(this.S - 5); let f = 1;
    if (rider) {
      const rx = rider.x - cx, rz = rider.z - cz, d = Math.hypot(rx, rz), ahead = rx * dx + rz * dz;
      this.gap = d;
      if (d < 260) f = ahead < -20 && d > 25 ? 0.55 : ahead > 25 ? 1.12 : 1;   // no-drop
    }
    this.v += (this.speed * f - this.v) * Math.min(1, dt * 1.2); this.S += this.v * dt; if (this.S > this.L * 4) this.S -= this.L * 4;
    // riding together
    if (rider && ['bike', 'ebike'].includes(rider.mode) && rider.speed > 2) {
      let best = 1e9; for (const m of this.slots()) best = Math.min(best, Math.hypot(m.x - rider.x, m.z - rider.z));
      this.near = best; if (best < 14) this.together += rider.speed * dt;
    } else this.near = rider ? Math.hypot(rider.x - cx, rider.z - cz) : 1e9;
  }
  // crowd hook: keep the agents (only near the rider)
  ensure(crowd, rider) {
    const want = this.active && rider && Math.hypot(rider.x - this.center()[0], rider.z - this.center()[1]) < 210;
    this.agents = this.agents.filter(a => !a.dead);
    if (!want) { for (const a of this.agents) crowd.kill(a); this.agents = []; return; }
    if (this.agents.length >= this.n) return;
    const have = new Set(this.agents.map(a => a.slot)), sl = this.slots();
    for (const s of sl) if (!have.has(s.j)) {
      const ag = crowd.agent(s.j % 5 === 4 ? 'ebike' : 'cyclist', 'ride', s.x, s.z); ag.mode = 'zone'; ag.zone = this; ag.slot = s.j; ag.x = s.x; ag.z = s.z; ag.yaw = s.yaw; ag.gy = 0; ag.gInit = 0; ag.gt = 0; ag.v = this.v; ag.pose = POSE.RIDE; this.agents.push(ag);
    }
  }
  stepAgent(crowd, ag, dt) {
    const s = this.slots()[ag.slot]; if (!s || !this.active) { crowd.kill(ag); return; }
    ag.x += (s.x - ag.x) * Math.min(1, dt * 6); ag.z += (s.z - ag.z) * Math.min(1, dt * 6); ag.yaw += wrap(s.yaw - ag.yaw) * Math.min(1, dt * 6);
    ag.v = Math.max(0.2, this.v); ag.moving = true; ag.amp = 1; ag.pose = POSE.RIDE; crowd.groundY(ag, dt);
  }
}

export class Trial {
  constructor(pts, r = 8) { this.pts = pts; this.r = r; this.next = 0; this.t0 = 0; this.t = 0; this.best = null; this.running = false; }
  // returns an event or null: {type:'start'|'checkpoint'|'finish', n, secs, bucks}
  update(dt, x, z) {
    this.t += dt; if (this.running) this.secs = this.t - this.t0;
    const p = this.pts[this.next]; if (!p || Math.hypot(x - p[0], z - p[1]) > this.r) return null;
    if (this.next === 0) { this.t0 = this.t; this.running = true; this.secs = 0; this.next = 1; return { type: 'start', n: 1 }; }
    if (this.next === 1) { this.next = 2; return { type: 'checkpoint', n: 2, secs: this.t - this.t0 }; }
    const secs = this.t - this.t0; this.next = 0; this.running = false; this.best = this.best == null ? secs : Math.min(this.best, secs);
    return { type: 'finish', n: 3, secs, bucks: Math.max(50, Math.min(400, Math.floor(400 - secs * 2))) };
  }
  reset() { this.next = 0; this.running = false; }
}
