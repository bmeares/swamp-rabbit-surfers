import * as THREE from 'three';
import { makeRider, makeBike, makeSkates, makeJetpack } from './kit.js';

export const MODES = ['walk', 'bike', 'skates', 'jetpack'];
const P = {
  walk: { v: 4.2, sprint: 7.5, acc: 30, r: 0.45, jump: 5.5 },
  bike: { v: 9.5, sprint: 16, acc: 5.5, brake: 14, turn: 1.9, r: 0.7, jump: 5.0 },
  skates: { v: 8, sprint: 12.5, acc: 3.6, brake: 6, turn: 1.7, r: 0.5, jump: 4.5 },
  jetpack: { v: 14, sprint: 28, acc: 14, r: 0.5, jump: 0 },
};
const fwd = (a) => [Math.sin(a), -Math.cos(a)];
const wrap = (a) => { while (a > Math.PI) a -= 2 * Math.PI; while (a < -Math.PI) a += 2 * Math.PI; return a; };
const lerp = (a, b, t) => a + (b - a) * t;

export class Player {
  constructor(scene, world) {
    this.world = world;
    this.pos = new THREE.Vector3(); this.vel = new THREE.Vector3(); this.heading = 0; this.speed = 0;
    this.mode = 'bike'; this.vy = 0; this.grounded = true; this.altTarget = 0; this.stepUp = 0;
    this.group = new THREE.Group(); scene.add(this.group);
    this.group.rotation.order = 'YXZ';
    this.tmp = [0, 0];
    this.rigs = {};            // mode -> {root, rider, wf, wr, crank}
    this.throttle = 0; this.wheelRot = 0; this.phase = 0;
    this.flame = new THREE.Mesh(new THREE.ConeGeometry(0.1, 0.5, 6), new THREE.MeshBasicMaterial({ color: 0xffb040 }));
    this.flame.rotation.x = Math.PI; this.flame.position.set(0.12, 0.85, 0.27); this.flame.visible = false;
  }
  // procedural rider + vehicle for one mode (idempotent, synchronous)
  loadRig(mode) {
    if (this.rigs[mode]) return Promise.resolve();
    const rig = this.rigs[mode] = { root: new THREE.Group(), rider: makeRider(), wf: null, wr: null, crank: null };
    rig.root.visible = false; this.group.add(rig.root);
    rig.rider.scale.setScalar(0.93);
    rig.root.add(rig.rider);
    if (mode === 'bike') { const b = makeBike(true); rig.root.add(b); rig.wf = b.userData.wf; rig.wr = b.userData.wr; rig.crank = b.userData.crank; rig.rider.position.set(0, 0, 0.3); }
    else if (mode === 'skates') { rig.root.add(makeSkates()); rig.skates = true; }
    else if (mode === 'jetpack') { const j = makeJetpack(); j.add(this.flame); rig.root.add(j); }
    rig.root.traverse(o => { if (o.isMesh) { o.frustumCulled = false; } });
    if (this.mode === mode) this.setMode(mode);
    return Promise.resolve();
  }
  animate(dt, inp) {
    const rig = this.rigs[this.mode]; if (!rig) return;
    const sp = this.speed, m = this.mode, U = rig.rider.userData;
    const hz = m === 'walk' ? (sp < 5.2 ? Math.max(0.6, sp / 1.7) : Math.min(2.6, sp / 2.6)) : m === 'bike' ? Math.max(0.3, sp / 7.6) : m === 'skates' ? Math.min(2, sp / 6) : 1;
    this.phase += dt * hz * 2 * Math.PI * (m === 'walk' ? 0.6 : 0.5);
    const s = Math.sin(this.phase);
    const moving = sp > 0.4;
    if (m === 'walk') {
      const run = sp > 5.2, a = moving ? (run ? 0.95 : 0.6) : 0;
      U.hips.position.y = 0.845 + (moving ? Math.abs(Math.cos(this.phase)) * (run ? 0.06 : 0.03) : 0);
      U.legL.rotation.x = s * a; U.legR.rotation.x = -s * a;
      U.armL.rotation.x = -s * a * 0.8 + (run ? 0.6 : 0); U.armR.rotation.x = s * a * 0.8 + (run ? 0.6 : 0);
      U.torso.rotation.x = run ? -0.22 : -0.03; rig.rider.position.y = 0;
      if (!this.grounded && this.vy > 1) { U.legL.rotation.x = 0.7; U.legR.rotation.x = -0.4; U.armL.rotation.x = 2.2; U.armR.rotation.x = 2.2; }
    } else if (m === 'bike') {
      const pedal = (inp && inp.my > 0.05) || sp > 12, sw = pedal ? s : 0.0;
      U.hips.position.y = 1.03; U.torso.rotation.x = -0.72; U.head.rotation.x = 0.55;
      U.legL.rotation.x = 0.34 + 0.5 * sw; U.legR.rotation.x = 0.34 - 0.5 * sw;
      U.armL.rotation.x = 1.25; U.armR.rotation.x = 1.25;
      if (rig.crank) rig.crank.rotation.x = -this.phase;
      if (rig.wf) { const r = sp * dt / 0.36; this.wheelRot += r; rig.wf.rotation.x = -this.wheelRot; rig.wr.rotation.x = -this.wheelRot; }
    } else if (m === 'skates') {
      const a = moving ? 0.38 : 0;
      U.hips.position.y = 0.78; U.torso.rotation.x = -0.42; U.head.rotation.x = 0.3;
      U.legL.rotation.x = s * a + 0.12; U.legR.rotation.x = -s * a + 0.12; U.legL.rotation.z = 0.06; U.legR.rotation.z = -0.06;
      U.armL.rotation.x = -s * a * 1.1; U.armR.rotation.x = s * a * 1.1;
    } else {
      U.hips.position.y = 0.9; U.torso.rotation.x = -0.12 - Math.min(0.5, sp / 40);
      U.legL.rotation.x = 0.16 + s * 0.06; U.legR.rotation.x = 0.1 - s * 0.06; U.armL.rotation.x = -0.15; U.armR.rotation.x = -0.15;
    }
  }
  place(x, z, heading) {
    this.pos.set(x, this.world.groundAt(x, z, 1e3), z); this.heading = heading; this.speed = 0; this.vy = 0; this.grounded = true;
  }
  setMode(m) {
    this.mode = m;
    for (const k in this.rigs) this.rigs[k].root.visible = k === m;
    if (!this.rigs[m]) this.loadRig(m);
    if (m === 'jetpack') { this.altTarget = this.pos.y + 2.5; this.grounded = false; this.vy = 0; }
    if (m !== 'jetpack') this.grounded = false;
    this.speed = Math.min(this.speed, P[m].v);
  }
  setPose(x, y, z, heading, speed, dt) {
    this.pos.set(x, y, z); this.heading = heading; this.speed = speed; this.grounded = true;
    this.group.position.copy(this.pos); this.group.rotation.y = -heading;
    this.animate(dt, { my: 1 });
  }
  cycleMode() { this.setMode(MODES[(MODES.indexOf(this.mode) + 1) % 4]); }
  update(dt, inp, camYaw, time) {
    const p = P[this.mode], v = this.vel;
    const sp = inp.sprint ? p.sprint : p.v;
    let dx = 0, dz = 0;
    if (this.mode === 'walk' || this.mode === 'jetpack') {
      const f = fwd(camYaw), r = [Math.cos(camYaw), Math.sin(camYaw)];
      const wx = f[0] * inp.my + r[0] * inp.mx, wz = f[1] * inp.my + r[1] * inp.mx;
      const l = Math.hypot(wx, wz);
      const tx = wx * sp, tz = wz * sp;
      const a = 1 - Math.exp(-p.acc * dt / Math.max(sp, 1));
      const k = this.mode === 'jetpack' ? 1 - Math.exp(-2.2 * dt) : a;
      v.x += (tx - v.x) * k; v.z += (tz - v.z) * k;
      if (l > 0.1) { const target = Math.atan2(wx, -wz); this.heading += wrap(target - this.heading) * (1 - Math.exp(-12 * dt)); }
      this.speed = Math.hypot(v.x, v.z);
    } else {
      // steered: A/D turn, W accelerate, S brake
      const turn = p.turn * inp.mx * Math.min(1, 0.35 + this.speed / 4) * dt;
      this.heading += turn;
      if (inp.my > 0.05) this.speed += (sp - this.speed) * (1 - Math.exp(-p.acc * inp.my * dt / 4));
      else if (inp.my < -0.05) this.speed = Math.max(0, this.speed - p.brake * -inp.my * dt);
      else this.speed *= Math.exp(-(this.mode === 'bike' ? 0.22 : 0.12) * dt);
      if (this.speed > sp && !inp.sprint) this.speed = Math.max(sp, this.speed - 6 * dt);
      const f = fwd(this.heading); v.x = f[0] * this.speed; v.z = f[1] * this.speed;
    }
    // move + collide
    let nx = this.pos.x + v.x * dt, nz = this.pos.z + v.z * dt;
    const c = this.world.collide(nx, nz, p.r, this.pos.y + 0.3, this.tmp);
    if (c[0] !== nx || c[1] !== nz) {
      const px = c[0] - nx, pz = c[1] - nz;
      // remove the velocity component into the wall
      const l = Math.hypot(px, pz) || 1, ux = px / l, uz = pz / l, dn = v.x * ux + v.z * uz;
      if (dn < 0) { v.x -= dn * ux; v.z -= dn * uz; this.speed *= 0.6; }
      nx = c[0]; nz = c[1];
    }
    this.pos.x = nx; this.pos.z = nz;
    // vertical
    const g = this.world.groundAt(nx, nz, this.pos.y);
    if (this.mode === 'jetpack') {
      if (inp.up) this.altTarget += 9 * dt;
      if (inp.down) this.altTarget -= 9 * dt;
      this.altTarget = Math.max(this.altTarget, g + 0.6);
      const want = THREE.MathUtils.clamp((this.altTarget - this.pos.y) * 4, -9, 9);
      this.vy += (want - this.vy) * (1 - Math.exp(-8 * dt));
      this.pos.y += this.vy * dt;
      if (this.pos.y < g + 0.05) { this.pos.y = g + 0.05; this.vy = Math.max(0, this.vy); }
      this.flame.visible = inp.up || Math.abs(this.vy) > 0.5;
      this.flame.scale.y = 0.7 + Math.random() * 0.5;
      this.grounded = false;
    } else {
      if (this.grounded) {
        const d = g - this.pos.y;
        if (d > 0) this.pos.y += Math.min(d, 14 * dt + 0.5 * Math.min(d, 0.55)) ; // curb step-up (steps up to ~0.6 m)
        else if (d > -0.45) this.pos.y += d;   // stay glued on descents / curbs
        else { this.grounded = false; this.vy = 0; }
        if (inp.up && p.jump && this.grounded && this.canJump) { this.vy = p.jump; this.grounded = false; }
      }
      if (!this.grounded) {
        this.vy -= 18 * dt; this.pos.y += this.vy * dt;
        if (this.pos.y <= g && this.vy <= 0) { this.pos.y = g; this.vy = 0; this.grounded = true; }
      }
      this.canJump = !inp.up;
      this.flame.visible = false;
    }
    // visuals
    this.group.position.copy(this.pos);
    this.group.rotation.y = -this.heading;
    this.animate(dt, inp);
    this.group.rotation.z = this.mode === 'bike' || this.mode === 'skates' ? -inp.mx * Math.min(0.35, this.speed / 25) : 0;
    this.group.rotation.x = this.mode === 'jetpack' ? -Math.min(0.5, this.speed / 40) : 0;
  }
}
