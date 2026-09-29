// Swimming (game/interact/swim.gd). Enter where the water is deeper than SWIM_DEPTH (synthetic shoaling, see water.js), stroke 1.6 m/s (Shift 2.4),
// tread when idle, Ctrl dives, drift with the current, climb out at any bank with Space (or by swimming into it). Wheels wait at the bank.
// Never through a drop: the cascade / upstream reach is 'drop' water and simply holds you back.
import * as THREE from 'three';
import { buildRig } from '../modes/vehicles.js';
import { put, settle, vyOf, vxz } from './pl.js';
import { poseSwim, poseClimb, resetPose } from './rigpose.js';

export const SWIM = { DEPTH: 1.2, STROKE: 1.6, SPRINT: 2.4, TURN: 12, BANK_MAX: 1.0, LEDGE_MAX: 2.6, EXIT_REACH: 1.6, DIVE_S: 1.4, DIVE_M: 1.2, SUBMERGE: 1.25, CLIMB_S: 0.8 };

export class Swim {
  constructor(ix) {
    this.ix = ix; this.swimming = false; this.climbing = false; this.entries = 0; this.exits = 0; this.surface = 0; this.speed = 0; this.heading = 0;
    this.lastDry = new THREE.Vector3(); this.savedMode = ''; this.marker = null; this.t = 0; this.dive = 0; this.clim = null; this.tmp = {}; this.out = [0, 0];
    this.vx = 0; this.vz = 0; this.mv = 0; this.hasDry = false;
  }
  // free-state watcher: are we walking/riding into deep water?
  watch(dt) {
    const { player: p, water } = this.ix;
    const s = water.surfaceAt(p.pos.x, p.pos.z);
    if (!s) { if (p.grounded) { this.lastDry.copy(p.pos); this.hasDry = true; } return false; }
    const q = water.waterAt(p.pos.x, p.pos.z, this.tmp);
    if (q.kind === 'water' && p.pos.y < q.surface + 0.4 && water.depthAt(p.pos.x, p.pos.z) > SWIM.DEPTH) { this.enter(q); return true; }
    if (p.grounded && q.kind === 'none') { this.lastDry.copy(p.pos); this.hasDry = true; }
    return false;
  }
  enter(q) {
    const { player: p, fx } = this.ix;
    const vy = vyOf(p), fall = Math.max(0, -vy), v = vxz(p);
    this.swimming = true; this.entries++; this.surface = q.surface; this.t = 0; this.dive = vy < -6 ? SWIM.DIVE_S * 0.6 : 0;
    this.speed = Math.min(Math.abs(p.speed), SWIM.STROKE); this.heading = p.heading; this.vx = v[0] * 0.3; this.vz = v[1] * 0.3; this.mv = 0;
    if (p.mode !== 'walk') {           // wheels stay at the bank
      this.savedMode = p.mode; this.marker = this.parkedMarker(p.mode, this.hasDry ? this.lastDry : p.pos); p.setMode('walk');
    }
    settle(p);
    fx.splash(p.pos.x, q.surface, p.pos.z, Math.min(1.6, 0.7 + fall * 0.08));
    this.ix.ui.toast('Swimming. Space climbs out at the bank, Ctrl dives.', 3.5);
  }
  parkedMarker(mode, at) {
    const g = new THREE.Group();
    const rig = buildRig(mode); rig.rider.visible = false; const m = rig.root;
    g.add(m); g.position.set(at.x, this.ix.world.groundAt(at.x, at.z, at.y + 1), at.z); g.rotation.y = -this.ix.player.heading;
    g.userData.mode = mode; this.ix.scene.add(g); return g;
  }
  wheelsBack() {
    const p = this.ix.player;
    if (this.savedMode) { p.setMode(this.savedMode); this.savedMode = ''; }
    if (this.marker) { this.ix.scene.remove(this.marker); this.marker.traverse(o => { if (o.geometry) o.geometry.dispose?.(); }); this.marker = null; }
  }
  // first dry, walkable spot ahead (dir) or all round (dir null) within EXIT_REACH: -> [x,y,z] or null
  exitSpot(x, z, surf, dx, dz) {
    const { water, world } = this.ix;
    const dirs = []; if (dx || dz) dirs.push([dx, dz]); else for (let k = 0; k < 16; k++) dirs.push([Math.cos(k * Math.PI / 8), Math.sin(k * Math.PI / 8)]);
    let best = null, bd = 1e9;
    for (const [ux, uz] of dirs) {
      for (const r of [0.5, 0.9, 1.3, SWIM.EXIT_REACH]) {
        const ax = x + ux * r, az = z + uz * r;
        if (water.depthAt(ax, az) >= SWIM.DEPTH * 0.8) continue;
        const wq = water.waterAt(ax, az, this.tmp); if (wq.kind === 'drop') break;
        const g = world.groundAt(ax, az, surf + SWIM.LEDGE_MAX + 1.5);
        if (g - surf > SWIM.LEDGE_MAX || g < surf - 1.0) break;
        const sx = ax + ux * 0.35, sz = az + uz * 0.35, sy = world.groundAt(sx, sz, g + 1);
        if (world.inside(sx, sz, sy + 0.5)) continue;
        const c = world.collide(sx, sz, 0.4, sy + 0.4, this.out); if (Math.abs(c[0] - sx) > 0.02 || Math.abs(c[1] - sz) > 0.02) continue;
        const d = Math.hypot(sx - x, sz - z); if (d < bd) { bd = d; best = [sx, sy + 0.05, sz]; }
        break;
      }
      if (best && (dx || dz)) break;
    }
    return best;
  }
  leave(spot, climb) {
    const { player: p } = this.ix;
    this.swimming = false; this.exits++; this.speed = 0; this.dive = 0;
    if (climb) { this.climbing = true; this.clim = { t: 0, from: p.pos.clone(), to: new THREE.Vector3(spot[0], spot[1], spot[2]) }; return; }
    this.finish(spot);
  }
  finish(spot) {
    const { player: p } = this.ix;
    put(p, spot[0], spot[1], spot[2]); settle(p); this.climbing = false; this.clim = null;
    resetPose(p); this.wheelsBack();
    p.group.position.copy(p.pos); p.group.rotation.y = -p.heading;
  }
  // returns true while it owns the player (swimming or climbing out)
  tick(dt, inp, camYaw, jumpEdge, sprintHeld) {
    const { player: p, water, fx } = this.ix; this.t += dt;
    if (this.climbing) {
      const c = this.clim; c.t += dt; const u = Math.min(1, c.t / SWIM.CLIMB_S), e = u * u * (3 - 2 * u);
      const y = c.from.y + (c.to.y - c.from.y) * e + Math.sin(u * Math.PI) * 0.35;
      p.setPose(c.from.x + (c.to.x - c.from.x) * e, y, c.from.z + (c.to.z - c.from.z) * e, this.heading, 0, dt); poseClimb(p, u);
      if (u >= 1) this.finish([c.to.x, c.to.y, c.to.z]);
      return this.climbing;
    }
    const x = p.pos.x, z = p.pos.z;
    let q = water.waterAt(x, z, this.tmp);
    if (q.kind !== 'water') {              // teleported out, or drifted onto a drop: get out at the nearest dry spot
      const sp = this.exitSpot(x, z, this.surface, 0, 0) || [x, water.hf.at(x, z) + 0.05, z]; this.leave(sp, false); return false;
    }
    this.surface = q.surface;
    // camera-relative stroke, like walking
    const fx_ = Math.sin(camYaw), fz_ = -Math.cos(camYaw), rx = Math.cos(camYaw), rz = Math.sin(camYaw);
    const wx = fx_ * inp.my + rx * inp.mx, wz = fz_ * inp.my + rz * inp.mx, l = Math.min(1, Math.hypot(wx, wz));
    const top = (sprintHeld ? SWIM.SPRINT : SWIM.STROKE) * l, k = 1 - Math.exp(-3 * dt);
    const tx = l > 0.01 ? wx / Math.hypot(wx, wz) * top : 0, tz = l > 0.01 ? wz / Math.hypot(wx, wz) * top : 0;
    this.vx += (tx - this.vx) * k; this.vz += (tz - this.vz) * k;
    if (l > 0.1) { let d = Math.atan2(wx, -wz) - this.heading; while (d > Math.PI) d -= 2 * Math.PI; while (d < -Math.PI) d += 2 * Math.PI; this.heading += d * (1 - Math.exp(-SWIM.TURN * 0.6 * dt)); }
    if (inp.down && this.dive <= 0) this.dive = SWIM.DIVE_S;
    this.dive = Math.max(0, this.dive - dt);
    if (jumpEdge) {
      const sp = this.exitSpot(x, z, q.surface, 0, 0);
      if (sp) { this.leave(sp, sp[1] - q.surface > SWIM.BANK_MAX * 0.5); return this.climbing; }
    }
    const sx = this.vx + q.cx, sz = this.vz + q.cz, sp0 = Math.hypot(this.vx, this.vz);
    let nx = x + sx * dt, nz = z + sz * dt;
    const qn = water.waterAt(nx, nz, this.tmp), depthN = qn.kind === 'water' ? water.depthAt(nx, nz) : 0;
    if (qn.kind === 'drop') { nx = x + q.cx * dt; nz = z + q.cz * dt; this.vx = this.vz = 0; }       // the lip: only the current moves you, back downstream
    else if (depthN < SWIM.DEPTH) {
      const dl = Math.hypot(sx, sz) || 1, sp = sp0 > 0.3 ? this.exitSpot(x, z, q.surface, sx / dl, sz / dl) : null;
      if (sp) { this.leave(sp, sp[1] - q.surface > SWIM.BANK_MAX * 0.5); return this.climbing; }
      if (!(depthN < SWIM.DEPTH * 0.5 && sp0 > 0.3)) { nx = x; nz = z; this.vx = this.vz = 0; }   // a wall / backing into the shallows: hold on
    }
    // building walls hold you in the water
    const c = this.ix.world.collide(nx, nz, 0.4, q.surface, this.out); nx = c[0]; nz = c[1];
    this.speed = sp0;
    const bob = Math.sin(this.t * 3) * 0.04, dv = this.dive > 0 ? Math.sin(Math.PI * (1 - this.dive / SWIM.DIVE_S)) : 0;
    const mv = Math.min(1, sp0 / 0.8); this.mv += (mv - this.mv) * (1 - Math.exp(-6 * dt));
    const y = q.surface - (SWIM.SUBMERGE - 0.5 * this.mv) + bob - dv * SWIM.DIVE_M;
    p.setPose(nx, y, nz, this.heading, sp0, dt); poseSwim(p, this.t, sp0, dv);
    if (sp0 > 0.6 && Math.random() < dt * 3) fx.ring(nx, q.surface, nz, 1.6, 1.0, 0.45);
    return true;
  }
  // camera hints (target height over the player origin, spring arm length)
  camera(p) { return { arm: 5.2, eyeY: this.surface + 0.8 - p.pos.y }; }
}
