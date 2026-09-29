import * as THREE from 'three';
import { loadGLB, cloneSkinned } from './models.js';

export const MODES = ['walk', 'bike', 'skates', 'jetpack'];
const P = {
  walk: { v: 4.2, sprint: 7.5, acc: 30, r: 0.45, jump: 5.5 },
  bike: { v: 9.5, sprint: 16, acc: 5.5, brake: 14, turn: 1.9, r: 0.7, jump: 5.0 },
  skates: { v: 8, sprint: 12.5, acc: 3.6, brake: 6, turn: 1.7, r: 0.5, jump: 4.5 },
  jetpack: { v: 14, sprint: 28, acc: 14, r: 0.5, jump: 0 },
};
const fwd = (a) => [Math.sin(a), -Math.cos(a)];
const wrap = (a) => { while (a > Math.PI) a -= 2 * Math.PI; while (a < -Math.PI) a += 2 * Math.PI; return a; };

export class Player {
  constructor(scene, world) {
    this.world = world;
    this.pos = new THREE.Vector3(); this.vel = new THREE.Vector3(); this.heading = 0; this.speed = 0;
    this.mode = 'bike'; this.vy = 0; this.grounded = true; this.altTarget = 0; this.stepUp = 0;
    this.group = new THREE.Group(); scene.add(this.group);
    this.group.rotation.order = 'YXZ';
    this.tmp = [0, 0];
    this.rigs = {};            // mode -> {root, mixer, acts, cur, veh, wf, wr}
    this.throttle = 0; this.wheelRot = 0;
    this.flame = new THREE.Mesh(new THREE.ConeGeometry(0.1, 0.5, 6), new THREE.MeshBasicMaterial({ color: 0xffb040 }));
    this.flame.rotation.x = Math.PI; this.flame.position.set(0, 0.42, 0.28); this.flame.visible = false;
  }
  // load the rider + vehicle glbs for one mode (idempotent); resolves when ready
  loadRig(mode) {
    if (this.rigs[mode]) return this.rigs[mode].ready;
    const spec = { walk: ['rider_casual'], bike: ['rider_cycling', 'ebike'], skates: ['rider_skater', 'skates'], jetpack: ['rider_casual', 'jetpack'] }[mode];
    const rig = this.rigs[mode] = { root: new THREE.Group(), mixer: null, acts: {}, cur: null, wf: null, wr: null, crank: null };
    rig.root.visible = false; this.group.add(rig.root);
    rig.ready = Promise.all(spec.map(loadGLB)).then(([rg, vg]) => {
      const body = cloneSkinned(rg); rig.root.add(body);
      if (vg) { const veh = cloneSkinned(vg); rig.root.add(veh); rig.wf = veh.getObjectByName('wheel_front'); rig.wr = veh.getObjectByName('wheel_rear'); rig.crank = veh.getObjectByName('crank'); if (mode === 'jetpack') veh.add(this.flame); }
      body.traverse(o => { if (o.isMesh) { o.castShadow = true; o.frustumCulled = false; } });
      if (vg) rig.root.traverse(o => { if (o.isMesh) { o.castShadow = true; o.frustumCulled = false; } });
      rig.mixer = new THREE.AnimationMixer(body);
      for (const c of rg.animations) { const a = rig.mixer.clipAction(c); a.enabled = true; rig.acts[c.name] = a; }
      if (this.mode === mode) this.setMode(mode);
    });
    return rig.ready;
  }
  play(name, ts = 1, fade = 0.22) {
    const rig = this.rigs[this.mode]; if (!rig || !rig.mixer) return;
    const a = rig.acts[name] || rig.acts.idle; if (!a) return;
    if (rig.cur !== a) { a.reset().fadeIn(fade).play(); if (rig.cur) rig.cur.fadeOut(fade); rig.cur = a; if (name === 'jump') { a.setLoop(THREE.LoopOnce, 1); a.clampWhenFinished = true; } }
    a.timeScale = ts;
  }
  animate(dt, inp) {
    const rig = this.rigs[this.mode]; if (!rig || !rig.mixer) return;
    const sp = this.speed, m = this.mode;
    if (m === 'walk') { if (!this.grounded && this.vy > 1) this.play('jump'); else if (sp < 0.4) this.play('idle'); else if (sp < 5.2) this.play('walk', Math.max(0.6, sp / 1.7)); else this.play('run', Math.min(1.8, sp / 4.6)); }
    else if (m === 'bike') { const pedal = (inp && inp.my > 0.05) || sp > 12; if (sp < 0.3) this.play('idle'); else if (pedal) this.play('pedal', Math.max(0.3, sp / 7.6)); else this.play('coast'); }
    else if (m === 'skates') { if (sp < 0.4) this.play('idle'); else this.play('skate', Math.min(2, sp / 5)); }
    else this.play('fly');
    rig.mixer.update(dt);
    if (rig.wf) { const r = sp * dt / 0.33; this.wheelRot += r; rig.wf.rotation.x = -this.wheelRot; rig.wr.rotation.x = -this.wheelRot; }
  }
  place(x, z, heading) {
    this.pos.set(x, this.world.groundAt(x, z, 1e3), z); this.heading = heading; this.speed = 0; this.vy = 0; this.grounded = true;
  }
  setMode(m) {
    this.mode = m;
    for (const k in this.rigs) this.rigs[k].root.visible = k === m && !!this.rigs[k].mixer;
    if (!this.rigs[m]) this.loadRig(m);
    if (m === 'jetpack') { this.altTarget = this.pos.y + 2.5; this.grounded = false; this.vy = 0; }
    if (m !== 'jetpack') this.grounded = false;
    this.speed = Math.min(this.speed, P[m].v);
    const rig = this.rigs[m]; if (rig) rig.cur = null;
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
