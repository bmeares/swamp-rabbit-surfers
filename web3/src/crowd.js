// Pedestrians and traffic on the tiles' path graph, all procedural: instanced rounded-capsule people with a shader walk cycle,
// instanced rounded-silhouette cars (sedan / SUV / pickup / van), Greenlink bus and the trolley.
import * as THREE from 'three';
import { personGeom, carGeom, busGeom, trolleyGeom } from './kit.js';
import { kitMaterial, personMaterial } from './materials.js';

export class Crowd {
  constructor(scene, world, U, nPed = 320, nCar = 110) {
    this.scene = scene; this.world = world; this.U = U; this.nPed = nPed; this.nCar = nCar;
    this.segs = new Map(); this.nodes = new Map(); this.agents = [];
    this.tmpM = new THREE.Matrix4(); this.q = new THREE.Quaternion(); this.s = new THREE.Vector3(1, 1, 1); this.p = new THREE.Vector3(); this.up = new THREE.Vector3(0, 1, 0);
    this.rng = 12345; this.ready = false;
    this.cars = []; this.obst = null; this.stats = { pedFar: 0, pedNear: 0, cars: 0 };
    this.time = 0;
  }
  rand() { this.rng = (this.rng * 1664525 + 1013904223) >>> 0; return this.rng / 4294967296; }
  // built lazily after the first frame
  async loadModels() {
    const cap = 400;
    const g = personGeom();
    const { mat, depth } = personMaterial();
    this.aAnim = new THREE.InstancedBufferAttribute(new Float32Array(cap * 2), 2); this.aAnim.setUsage(THREE.DynamicDrawUsage);
    g.setAttribute('aAnim', this.aAnim);
    const im = new THREE.InstancedMesh(g, mat, cap);
    im.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(cap * 3), 3);
    im.customDepthMaterial = depth; im.castShadow = true; im.frustumCulled = false; im.count = 0; im.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    this.scene.add(im); this.ped = im; this.pedN = 0;
    const km = kitMaterial();
    const mk = (geo, n) => { const m = new THREE.InstancedMesh(geo, km, n); m.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(n * 3), 3); m.frustumCulled = false; m.castShadow = true; m.count = 0; m.instanceMatrix.setUsage(THREE.DynamicDrawUsage); this.scene.add(m); return m; };
    for (let t = 0; t < 4; t++) this.cars.push({ im: mk(carGeom(t), 90), n: 0 });
    this.cars.push({ im: mk(busGeom(), 14), n: 0 });
    this.cars.push({ im: mk(trolleyGeom(), 4), n: 0 });
    this.ready = true;
  }
  nk(x, z) { return Math.round(x * 2) + ',' + Math.round(z * 2); }
  onTile(t, added) {
    const k = t.tx + '_' + t.tz;
    if (added) {
      const a = t.paths, rec = { a, ped: [], car: [], keys: [] };
      for (let i = 0, s = 0; i < a.length; i += 8, s++) {
        (a[i + 6] === 0 ? rec.car : rec.ped).push(s);
        for (let e = 0; e < 2; e++) {
          const nk = this.nk(a[i + e * 3], a[i + e * 3 + 2]);
          let l = this.nodes.get(nk); if (!l) this.nodes.set(nk, l = []);
          l.push([k, s, e]); rec.keys.push(nk);
        }
      }
      this.segs.set(k, rec);
    } else {
      const rec = this.segs.get(k); if (!rec) return;
      for (const nk of new Set(rec.keys)) {
        const l = this.nodes.get(nk); if (!l) continue;
        const f = l.filter(e => e[0] !== k); if (f.length) this.nodes.set(nk, f); else this.nodes.delete(nk);
      }
      this.segs.delete(k);
    }
  }
  spawn(ag, kind, px, pz, minD, maxD) {
    const keys = [...this.segs.keys()];
    for (let tries = 0; tries < 12; tries++) {
      const k = keys[(this.rand() * keys.length) | 0]; if (!k) return false;
      const rec = this.segs.get(k), list = kind === 0 ? rec.car : rec.ped; if (!list.length) continue;
      const s = list[(this.rand() * list.length) | 0], a = rec.a, i = s * 8;
      const x = (a[i] + a[i + 3]) / 2, z = (a[i + 2] + a[i + 5]) / 2, d = Math.hypot(x - px, z - pz);
      if (d < minD || d > maxD) continue;
      ag.k = k; ag.s = s; ag.t = this.rand(); ag.dir = this.rand() < 0.5 ? 1 : -1; ag.kind = kind;
      const r = this.rand(); ag.hue = this.rand(); ag.ph = this.rand();
      if (kind === 0) {
        ag.type = r < 0.42 ? 0 : r < 0.68 ? 1 : r < 0.86 ? 2 : r < 0.96 ? 3 : (r < 0.985 ? 4 : 5);
        ag.spd = ag.type >= 4 ? 5.5 + this.rand() * 2 : 7 + this.rand() * 5;
        ag.off = Math.min(1.9, Math.max(1.1, a[i + 7] * 0.5));
        const c = ['#c95a4c', '#4f78b8', '#e2b94a', '#f1eee4', '#454a52', '#5b9a72', '#aab2ba', '#d98a4a', '#7c5aa8'][(ag.hue * 9) | 0];
        ag.col = ag.type === 4 ? new THREE.Color('#fbfaf2') : ag.type === 5 ? new THREE.Color('#ffffff') : new THREE.Color(c);
      } else {
        const trail = a[i + 6] === 1 && a[i + 7] > 1.5;
        ag.jog = r < 0.16 && trail;
        ag.spd = ag.jog ? 2.8 + this.rand() * 1.0 : 1.1 + this.rand() * 0.9; ag.off = (this.rand() - 0.5) * (a[i + 7] > 1.5 ? 1.2 : 0.5);
        ag.col = new THREE.Color().setHSL(this.rand(), 0.42 + this.rand() * 0.2, 0.5 + this.rand() * 0.14);
        ag.sc = 0.9 + this.rand() * 0.16;
      }
      return true;
    }
    return false;
  }
  update(dt, px, pz, time) {
    if (!this.ready) return;
    this.time = time;
    if (!this.segs.size) return;
    if (this.agents.length < this.nPed + this.nCar) {
      for (let n = 0; n < 8 && this.agents.length < this.nPed + this.nCar; n++) {
        const nc = this.agents.reduce((a, b) => a + (b.kind === 0 ? 1 : 0), 0);
        this.agents.push({ active: false, kind: nc < this.nCar && this.agents.length % 4 === 0 ? 0 : 1 });
      }
    }
    this.pedN = 0;
    for (const c of this.cars) c.n = 0;
    const aa = this.aAnim.array;
    for (const ag of this.agents) {
      if (!ag.active) { if (this.spawn(ag, ag.kind, px, pz, 15, 380)) ag.active = true; else continue; }
      const rec = this.segs.get(ag.k);
      if (!rec) { ag.active = false; continue; }
      const a = rec.a, i = ag.s * 8;
      const dx = a[i + 3] - a[i], dz = a[i + 5] - a[i + 2], L = Math.hypot(dx, dz) || 0.01;
      ag.t += ag.dir * ag.spd * dt / L;
      if (ag.t > 1 || ag.t < 0) {
        const atEnd = ag.t > 1 ? 1 : 0;
        const nk = this.nk(a[i + atEnd * 3], a[i + atEnd * 3 + 2]);
        const opts = (this.nodes.get(nk) || []).filter(e => !(e[0] === ag.k && e[1] === ag.s)).filter(e => { const r = this.segs.get(e[0]); return r && (ag.kind === 0 ? r.a[e[1] * 8 + 6] === 0 : r.a[e[1] * 8 + 6] !== 0); });
        if (opts.length) { const e = opts[(this.rand() * opts.length) | 0]; ag.k = e[0]; ag.s = e[1]; ag.dir = e[2] === 0 ? 1 : -1; ag.t = e[2] === 0 ? 0.001 : 0.999; }
        else { ag.dir = -ag.dir; ag.t = Math.min(1, Math.max(0, ag.t)); }
        continue;
      }
      const t = ag.t, fx = dx / L * ag.dir, fz = dz / L * ag.dir;
      const x = a[i] + dx * t + -fz * ag.off, z = a[i + 2] + dz * t + fx * ag.off;
      const y = a[i + 1] + (a[i + 4] - a[i + 1]) * t;
      const ddx = x - px, ddz = z - pz, d2 = ddx * ddx + ddz * ddz;
      if (Math.abs(ddx) > 420 || Math.abs(ddz) > 420) { ag.active = false; continue; }
      if (this.obst && d2 < 144) { if (ag.kind === 0) this.obst.add(x, z, y, ag.type >= 4 ? 1.3 : 0.95, ag.type >= 4 ? 6.2 : 2.2, fx, fz, ag.type >= 4 ? 3.4 : 1.6); else this.obst.add(x, z, y, 0.22, 0.22, fx, fz, 1.8); }   // rider push-out (modes/obstacles.js)
      if (ag.kind === 0) {
        if (d2 > 330 * 330) continue;
        this.q.setFromAxisAngle(this.up, Math.atan2(-fz, fx)); this.p.set(x, y, z); this.tmpM.compose(this.p, this.q, this.s);
        const c = this.cars[ag.type]; if (c.n >= c.im.instanceMatrix.count) continue;
        c.im.setMatrixAt(c.n, this.tmpM); c.im.setColorAt(c.n, ag.col); c.n++;
      } else {
        if (d2 > 170 * 170 || this.pedN >= this.ped.instanceMatrix.count) continue;
        this.q.setFromAxisAngle(this.up, Math.atan2(fx, fz)); this.p.set(x, y, z); this.s.set(ag.sc, ag.sc, ag.sc); this.tmpM.compose(this.p, this.q, this.s); this.s.set(1, 1, 1);
        this.ped.setMatrixAt(this.pedN, this.tmpM); this.ped.setColorAt(this.pedN, ag.col);
        aa[this.pedN * 2] = ag.ph; aa[this.pedN * 2 + 1] = ag.jog ? ag.spd / 2.6 : ag.spd / 1.35; this.pedN++;
      }
    }
    const P = this.ped; P.count = this.pedN; P.visible = this.pedN > 0; P.instanceMatrix.needsUpdate = true; P.instanceColor.needsUpdate = true; this.aAnim.needsUpdate = true;
    for (const c of this.cars) { c.im.count = c.n; c.im.visible = c.n > 0; c.im.instanceMatrix.needsUpdate = true; c.im.instanceColor.needsUpdate = true; }
    this.stats.pedFar = this.pedN; this.stats.pedNear = 0; this.stats.cars = this.cars.reduce((a, c) => a + c.n, 0);
  }
}
