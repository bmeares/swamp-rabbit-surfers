// BCycle stations (game/content/content.gd near_bcycle / rent, world_builder bcycle_docks) in the procedural style: a blue kiosk with a solar roof, a round B sign on a pole, six dock
// posts and the docked bikes (two instanced draws for all stations). F within 6 m rents a bike for 5 minutes (content.gd RENTAL_S): the rider is put on the bike, one docked bike is
// hidden while it is out, the bike is "returned" when the time runs out (or F at any station) and the rider is back on foot unless they own a bike.
// Stations come from shops.json (all 14 of places.json) keyed by real coordinates; each is built when the rider is within 220 m and its tile exists.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';

export const USE_R = 6.0, RENTAL_S = 300, SLOTS = 6, GAP = 1.15;
const col = (g, hex) => { const c = new THREE.Color(hex), n = g.attributes.position.count, a = new Float32Array(n * 3); for (let i = 0; i < n; i++) a.set([c.r, c.g, c.b], i * 3); g.setAttribute('color', new THREE.BufferAttribute(a, 3)); return g; };
const part = (g, hex, x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0) => { g = g.index ? g.toNonIndexed() : g; g.deleteAttribute('uv'); col(g, hex); g.rotateX(rx); g.rotateY(ry); g.rotateZ(rz); g.translate(x, y, z); return g; };
const B = (w, h, d, ...r) => part(new THREE.BoxGeometry(w, h, d), ...r), C = (rt, rb, h, ...r) => part(new THREE.CylinderGeometry(rt, rb, h, 8), ...r);
const BLUE = '#2f86c6', NAVY = '#20496b', DARK = '#2b2f36', STEEL = '#aeb6bd';
// one docked bike, 1.75 m long along local X, front toward +X
export function bikeGeom() {
  const L = [];
  for (const x of [-0.56, 0.56]) { L.push(part(new THREE.TorusGeometry(0.33, 0.034, 5, 14), DARK, x, 0.34, 0)); L.push(C(0.02, 0.02, 0.62, STEEL, x, 0.34, 0.0, Math.PI / 2, 0, 0)); }
  L.push(C(0.03, 0.03, 0.8, BLUE, 0.12, 0.9, 0, 0, 0, 1.45));            // top tube
  L.push(C(0.03, 0.03, 0.68, BLUE, -0.2, 0.55, 0, 0, 0, 0.32));           // seat tube
  L.push(C(0.028, 0.028, 0.72, BLUE, 0.22, 0.6, 0, 0, 0, -0.85));          // down tube
  L.push(C(0.02, 0.02, 0.66, DARK, 0.52, 0.65, 0, 0, 0, 0.2));              // fork / steerer
  L.push(B(0.34, 0.05, 0.1, DARK, -0.28, 0.9, 0));                          // saddle
  L.push(B(0.06, 0.05, 0.6, DARK, 0.42, 1.0, 0));                           // handlebar
  L.push(B(0.32, 0.22, 0.4, NAVY, 0.72, 0.62, 0));                          // front basket
  L.push(B(0.34, 0.03, 0.42, BLUE, 0.72, 0.74, 0));
  return mergeGeometries(L, false);
}
// kiosk + round sign + six dock posts, local frame: docks along Z, kiosk at +Z end
export function dockGeom() {
  const L = [B(1.4, 0.06, GAP * SLOTS + 1.6, '#c8c3b6', 0.2, 0.03, 0)];
  for (let i = 0; i < SLOTS; i++) { const z = (i - (SLOTS - 1) / 2) * GAP; L.push(B(0.16, 0.86, 0.2, DARK, 0.0, 0.5, z), B(0.18, 0.1, 0.22, BLUE, 0.0, 0.98, z), B(0.05, 0.05, 0.04, '#7be07b', 0.0, 0.88, z + 0.11)); }
  const kz = (SLOTS * GAP) / 2 + 0.55;
  L.push(B(0.6, 1.5, 0.5, BLUE, 0.2, 0.81, kz), B(0.4, 0.55, 0.04, '#d8e6ef', 0.2, 1.15, kz - 0.26), B(0.62, 0.06, 0.62, NAVY, 0.2, 1.6, kz, 0, 0, -0.18), B(0.7, 0.05, 0.9, '#20313f', 0.2, 1.88, kz, 0, 0, -0.42));
  const pz = -(SLOTS * GAP) / 2 - 0.55;
  L.push(C(0.045, 0.05, 3.0, STEEL, 0.2, 1.55, pz), part(new THREE.CylinderGeometry(0.34, 0.34, 0.06, 20), BLUE, 0.2, 3.0, pz, 0, 0, Math.PI / 2), part(new THREE.CylinderGeometry(0.26, 0.26, 0.07, 20), '#f4f0e4', 0.2, 3.0, pz, 0, 0, Math.PI / 2));
  L.push(part(new THREE.TorusGeometry(0.29, 0.02, 4, 18), NAVY, 0.235, 3.0, pz, 0, Math.PI / 2, 0), B(0.03, 0.26, 0.05, NAVY, 0.245, 3.0, pz - 0.05), B(0.03, 0.05, 0.16, NAVY, 0.245, 3.0, pz + 0.03));
  return mergeGeometries(L, false);
}

const _m = new THREE.Matrix4(), _q = new THREE.Quaternion(), _s = new THREE.Vector3(1, 1, 1), _p = new THREE.Vector3(), _up = new THREE.Vector3(0, 1, 0), _z = new THREE.Matrix4().makeScale(0, 0, 0);
export class BCycle {
  constructor(S, list) {
    this.S = S; this.list = list.map((b, i) => ({ ...b, i, placed: false, b0: -1, docked: [], y: 0 })); this.t = 0; this.out = null; this.until = 0; this.hidden = null;
    const n = this.list.length; this.stations = n; this.nd = 0; this.nb = 0; this.docks = this.bikes = null;
    if (typeof document === 'undefined') return;   // Node checks: the rental logic needs no meshes
    const mat = new THREE.MeshLambertMaterial({ vertexColors: true });
    this.docks = new THREE.InstancedMesh(dockGeom(), mat, Math.max(1, n)); this.docks.count = 0; this.docks.frustumCulled = false; this.docks.castShadow = true;
    this.bikes = new THREE.InstancedMesh(bikeGeom(), mat, Math.max(1, n * SLOTS)); this.bikes.count = 0; this.bikes.frustumCulled = false; this.bikes.castShadow = true;
    S.scene.add(this.docks, this.bikes);
  }
  place(s) {
    const S = this.S, y = S.world.groundAt(s.x, s.z, S.hf.at(s.x, s.z) + 3); s.y = y; s.placed = true;
    _q.setFromAxisAngle(_up, s.yaw); _p.set(s.x, y, s.z); _m.compose(_p, _q, _s); this.docks.setMatrixAt(this.nd++, _m); this.docks.count = this.nd; this.docks.instanceMatrix.needsUpdate = true;
    // 2-3 bikes out on the street: a fixed pattern per station so the docks look used
    s.b0 = this.nb; const q = new THREE.Quaternion();
    for (let i = 0; i < SLOTS; i++) {
      const lz = (i - (SLOTS - 1) / 2) * GAP, full = ((s.i * 7 + i * 3) % 5) !== 0 && ((s.i + i) % 4 !== 3);
      const c = Math.cos(s.yaw), sn = Math.sin(s.yaw); _p.set(s.x + sn * lz + c * 0.55, y + 0.05, s.z + c * lz - sn * 0.55);
      q.setFromAxisAngle(_up, s.yaw + Math.PI / 2); _m.compose(_p, q, _s);
      if (full) { this.bikes.setMatrixAt(this.nb, _m); s.docked.push(this.nb); } else this.bikes.setMatrixAt(this.nb, _z);
      s.mats = s.mats || []; s.mats.push(_m.clone()); this.nb++;
    }
    this.bikes.count = this.nb; this.bikes.instanceMatrix.needsUpdate = true;
  }
  // build the stations near the rider once their tile exists (0.5 s cadence)
  update(dt, px, pz) {
    this.t -= dt; if (this.t > 0) return; this.t = 0.5;
    if (!this.docks) return;
    for (const s of this.list) if (!s.placed && Math.abs(s.x - px) < 220 && Math.abs(s.z - pz) < 220 && this.S.world.tileAt(s.x, s.z)) this.place(s);
  }
  nearest(px, pz, R = USE_R) {
    let best = null, bd = R; for (const s of this.list) { const dx = s.x - px; if (dx > R || dx < -R) continue; const d = Math.hypot(dx, s.z - pz); if (d < bd) { bd = d; best = s; } } return best;
  }
  // hide the docked bike nearest the rider (it is out on the street); showAgain() puts it back
  takeBike(s) {
    if (!this.bikes || !s.placed || !s.docked.length) return; const k = s.docked.pop(); this.bikes.setMatrixAt(k, _z); this.bikes.instanceMatrix.needsUpdate = true; this.hidden = { s, k };
  }
  giveBack() {
    const h = this.hidden; this.hidden = null; if (!h || !this.bikes) return; this.bikes.setMatrixAt(h.k, h.s.mats[h.k - h.s.b0]); h.s.docked.push(h.k); this.bikes.instanceMatrix.needsUpdate = true;
  }
}
