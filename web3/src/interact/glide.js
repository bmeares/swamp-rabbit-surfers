// Paraglider (game/interact/glide.js): G while falling more than 6 m, or Space at a launch point / anywhere with a 20 m drop within 30 m.
// Arcade glide: 9 m/s forward (W faster and sinkier, S brakes), 1.5 m/s sink, A/D bank into turns, auto-flare in the last 3 m, land anywhere;
// touchdown faster than 3 m/s down is a hard landing. Thermals over the big parks in the afternoon add lift. Wing: a 10 m arc of orange/green panels.
import * as THREE from 'three';
import { poseGlide, resetPose } from './rigpose.js';
import { put, settle, vyOf } from './pl.js';

export const GLIDE = { FWD: 9, SINK: 1.5, TURN: 40, FLARE_H: 3, LAND_VY: 3, LAUNCH_R: 8, DROP_M: 20, DROP_R: 30, FALL_M: 6, THERMAL_R: 40, THERMAL_V: 2.4, THERMAL_TOP: 450 };
// launch points (x,z): Liberty Bridge mid-span (the mast), the Falls Park overlook rim
export const LAUNCH_POINTS = [['Liberty Bridge', -21.7, 87.1], ['Falls Park overlook', -60, 60]];
// park thermals (x,z): Falls Park lawn, Unity Park, Cleveland Park
export const THERMALS = [[-97.9, 83.2], [-1088.7, -736.1], [1257.9, -100.8]];

export function makeWing() {
  const g = new THREE.Group(), pos = [], col = [], n = 12, c = [0, 1.5, 0];
  const O = new THREE.Color('#C07A45'), G = new THREE.Color('#4E7A3A');
  for (let i = 0; i < n; i++) {
    const a0 = (-56 + 112 * i / n) * Math.PI / 180, a1 = (-56 + 112 * (i + 1) / n) * Math.PI / 180;
    const p0 = [c[0] + Math.sin(a0) * 6, c[1] + Math.cos(a0) * 6], p1 = [c[0] + Math.sin(a1) * 6, c[1] + Math.cos(a1) * 6];
    const k = i % 2 ? G : O;
    // slightly domed chord: trailing edge lower than the leading edge
    const v = [[p0[0], p0[1], -1.7], [p1[0], p1[1], -1.7], [p1[0], p1[1] - 0.45, 1.5], [p0[0], p0[1], -1.7], [p1[0], p1[1] - 0.45, 1.5], [p0[0], p0[1] - 0.45, 1.5]];
    for (const q of v) { pos.push(q[0], q[1], q[2]); col.push(k.r, k.g, k.b); }
  }
  const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); geo.setAttribute('color', new THREE.Float32BufferAttribute(col, 3)); geo.computeVertexNormals();
  const wing = new THREE.Mesh(geo, new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide })); wing.castShadow = true; wing.frustumCulled = false; g.add(wing);
  const lp = []; for (const a of [-56, -28, 28, 56]) { const r = a * Math.PI / 180; lp.push(0, 1.0, 0, c[0] + Math.sin(r) * 6, c[1] + Math.cos(r) * 6, -0.2); }
  const lg = new THREE.BufferGeometry(); lg.setAttribute('position', new THREE.Float32BufferAttribute(lp, 3));
  g.add(new THREE.LineSegments(lg, new THREE.LineBasicMaterial({ color: 0x2b2b2b }))); g.userData.wing = wing;
  g.traverse(o => { o.frustumCulled = false; });
  return g;
}

export class Glide {
  constructor(ix) {
    this.ix = ix; this.active = false; this.launches = 0; this.landings = 0; this.hard = 0; this.lastVy = 0; this.tAir = 0; this.bank = 0; this.fallTop = -Infinity;
    this.wing = null; this.tmp = [0, 0]; this.spd = 0;
  }
  thermalHours(hour) { return hour >= 12 && hour <= 17; }
  lift(x, z, agl, hour) {
    let up = 0;
    if (this.thermalHours(hour) && agl < GLIDE.THERMAL_TOP) for (const [cx, cz] of THERMALS) { const d = Math.hypot(x - cx, z - cz); if (d < GLIDE.THERMAL_R) up = Math.max(up, GLIDE.THERMAL_V * (1 - d / GLIDE.THERMAL_R)); }
    return up;
  }
  nearLaunch(x, y, z) {
    for (const [, lx, lz] of LAUNCH_POINTS) if (Math.hypot(lx - x, lz - z) < GLIDE.LAUNCH_R) return true;
    const w = this.ix.world;
    for (let i = 0; i < 8; i++) { const a = i * Math.PI / 4; if (w.groundAt(x + Math.cos(a) * GLIDE.DROP_R, z + Math.sin(a) * GLIDE.DROP_R, y + 2) < y - GLIDE.DROP_M) return true; }
    return false;
  }
  // free-state watcher (walk mode only): true when a glide starts this frame
  watch(dt, gPressed, jumpPressed) {
    const p = this.ix.player;
    if (p.mode !== 'walk') { this.fallTop = -Infinity; return false; }
    if (p.grounded) this.fallTop = p.pos.y; else this.fallTop = Math.max(this.fallTop, p.pos.y);
    const falling = !p.grounded && vyOf(p) < 0 && this.fallTop - p.pos.y > GLIDE.FALL_M;
    if ((jumpPressed && p.grounded && this.nearLaunch(p.pos.x, p.pos.y, p.pos.z)) || (falling && gPressed)) { this.start(); return true; }
    return false;
  }
  start() {
    const { player: p, scene } = this.ix;
    this.active = true; this.launches++; this.tAir = 0; this.bank = 0; this.spd = GLIDE.FWD;
    const s = p.sim; s.vx = s.vz = 0; s.vy = 0; s.onFloor = false;
    if (!this.wing) this.wing = makeWing();
    p.group.add(this.wing); this.wing.visible = true;
    this.ix.ui.toast('Gliding! A/D bank, W speed up, S brake. Land anywhere.', 4);
  }
  land() {
    const { player: p } = this.ix, hard = -this.lastVy > GLIDE.LAND_VY;
    this.active = false; this.landings++; if (hard) this.hard++;
    put(p, p.pos.x, this.ix.world.groundAt(p.pos.x, p.pos.z, p.pos.y + 1), p.pos.z); settle(p);
    if (this.wing) p.group.remove(this.wing);
    resetPose(p);
    p.group.position.copy(p.pos);
    this.ix.ui.toast(hard ? 'Hard landing!' : `Nice landing (${(-this.lastVy).toFixed(1)} m/s down, ${Math.round(this.tAir)} s aloft).`, 3.5);
  }
  // returns true while gliding
  tick(dt, inp, hour) {
    const { player: p, world } = this.ix; this.tAir += dt;
    this.bank += Math.sign(inp.mx - this.bank) * Math.min(Math.abs(inp.mx - this.bank), dt * 1.5);
    p.heading += GLIDE.TURN * Math.PI / 180 * this.bank * dt;
    const x = p.pos.x, y = p.pos.y, z = p.pos.z, gy = world.groundAt(x, z, y + 1), agl = y - gy, pitch = inp.my;
    let spd = GLIDE.FWD + pitch * 2, sink = GLIDE.SINK + Math.max(pitch, 0) * 0.6 - Math.max(-pitch, 0) * 0.3 - this.lift(x, z, agl, hour) + Math.abs(this.bank) * 0.4;
    if (this.tAir < 0.8) sink = -2;                    // the launch run: climb off the edge
    else if (agl < GLIDE.FLARE_H) { const k = 1 - Math.min(1, Math.max(0, agl / GLIDE.FLARE_H)); spd = spd + (4 - spd) * k; sink = Math.min(sink, sink + (0.6 - sink) * k); }
    const fx = Math.sin(p.heading), fz = -Math.cos(p.heading);
    let nx = x + fx * spd * dt, nz = z + fz * spd * dt; const ny = y - sink * dt;
    const c = world.collide(nx, nz, 0.7, ny, this.tmp); const hit = this.tAir > 0.8 && (Math.abs(c[0] - nx) > 0.01 || Math.abs(c[1] - nz) > 0.01);
    if (hit) { nx = x; nz = z; }
    this.lastVy = -sink; this.spd = spd;
    const g2 = world.groundAt(nx, nz, ny + 1), agl2 = ny - g2;
    p.setPose(nx, ny, nz, p.heading, spd, dt); p.sim.onFloor = false; p.sim.vy = -sink;
    poseGlide(p, this.bank, Math.max(-this.bank, 0), Math.max(this.bank, 0));
    p.group.rotation.z = -this.bank * 0.3;
    if (this.wing) this.wing.rotation.z = 0;
    if (this.tAir > 0.8 && (agl2 < 0.05 || hit)) { if (hit) this.lastVy = 0; this.land(); return false; }
    return true;
  }
  camera() { return { arm: 15, eyeY: 4.6 }; }
}
