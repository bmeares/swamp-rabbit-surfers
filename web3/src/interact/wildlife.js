// A few ambient animals for the sightings journal: mallards and a heron on the Reedy, gray squirrels and cottontails by the trees.
// Four InstancedMeshes of merged procedural geometry (vertex colours, one draw each); at most ~10 live near the player and re-seeded when you move away.
import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';

function part(geo, hex, x = 0, y = 0, z = 0, sx = 1, sy = 1, sz = 1, rx = 0) {
  const g = geo.index ? geo.toNonIndexed() : geo; g.deleteAttribute('uv');
  const m = new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), new THREE.Quaternion().setFromEuler(new THREE.Euler(rx, 0, 0)), new THREE.Vector3(sx, sy, sz)); g.applyMatrix4(m);
  const c = new THREE.Color(hex), n = g.attributes.position.count, col = new Float32Array(n * 3); for (let i = 0; i < n; i++) { col[i * 3] = c.r; col[i * 3 + 1] = c.g; col[i * 3 + 2] = c.b; }
  g.setAttribute('color', new THREE.BufferAttribute(col, 3)); return g;
}
const S = () => new THREE.SphereGeometry(1, 8, 6), C = () => new THREE.CylinderGeometry(1, 1, 1, 6), B = () => new THREE.BoxGeometry(1, 1, 1);
export const MODELS = {
  mallard: () => [part(S(), '#8a7a5a', 0, 0.1, 0, 0.13, 0.09, 0.22), part(S(), '#2f6f4a', 0, 0.22, -0.2, 0.06, 0.06, 0.06), part(B(), '#e0a030', 0, 0.21, -0.28, 0.04, 0.015, 0.06), part(S(), '#f2efe8', 0, 0.16, -0.1, 0.11, 0.02, 0.03)],
  heron: () => [part(C(), '#6a6f74', -0.05, 0.4, 0, 0.012, 0.8, 0.012), part(C(), '#6a6f74', 0.05, 0.4, 0, 0.012, 0.8, 0.012), part(S(), '#7b8fa6', 0, 0.95, 0.03, 0.11, 0.22, 0.08, 0.4),
    part(C(), '#8ea1b4', 0, 1.22, -0.08, 0.02, 0.3, 0.02, -0.5), part(S(), '#f2efe8', 0, 1.36, -0.16, 0.05, 0.05, 0.05), part(B(), '#e0b04a', 0, 1.35, -0.28, 0.015, 0.015, 0.2)],
  squirrel: () => [part(S(), '#8b8d90', 0, 0.09, 0, 0.055, 0.065, 0.12), part(S(), '#8b8d90', 0, 0.16, -0.1, 0.045, 0.045, 0.045), part(S(), '#a3a5a8', 0, 0.2, 0.16, 0.05, 0.16, 0.06, 0.3), part(S(), '#f2efe8', 0, 0.08, -0.08, 0.03, 0.035, 0.05)],
  cottontail: () => [part(S(), '#a08768', 0, 0.12, 0, 0.1, 0.11, 0.17), part(S(), '#a08768', 0, 0.2, -0.16, 0.065, 0.065, 0.07), part(S(), '#a08768', -0.03, 0.34, -0.15, 0.018, 0.09, 0.02), part(S(), '#a08768', 0.03, 0.34, -0.15, 0.018, 0.09, 0.02), part(S(), '#f6f3ea', 0, 0.14, 0.17, 0.04, 0.04, 0.04)],
};
const CAP = { mallard: 4, heron: 1, squirrel: 4, cottontail: 3 };

export class Wildlife {
  constructor(scene, ix) {
    this.ix = ix; this.animals = []; this.meshes = {}; this.seedAt = [1e9, 1e9]; this.t = 0; this.seed = 1;
    const mat = new THREE.MeshLambertMaterial({ vertexColors: true });
    for (const k of Object.keys(MODELS)) {
      const im = new THREE.InstancedMesh(mergeGeometries(MODELS[k]()), mat, CAP[k]); im.count = 0; im.frustumCulled = false; im.castShadow = true; im.matrixAutoUpdate = false; scene.add(im); this.meshes[k] = im;
    }
    this.m = new THREE.Matrix4(); this.q = new THREE.Quaternion(); this.e = new THREE.Euler(); this.p = new THREE.Vector3(); this.s = new THREE.Vector3(1, 1, 1);
  }
  rnd() { this.seed = (this.seed * 16807) % 2147483647; return this.seed / 2147483647; }
  // (re)seed around the player: water animals on random water triangles, land animals near trees
  reseed(px, pz) {
    this.seedAt = [px, pz]; this.animals.length = 0;
    const { water, seats } = this.ix, R = 220;
    const wp = [];
    for (const t of water.tiles.values()) { const cx = t.x0 + 128, cz = t.z0 + 128; if (Math.hypot(cx - px, cz - pz) > R + 180) continue; for (const q of t.tris) { const x = (q.ax + q.bx + q.cx) / 3, z = (q.az + q.bz + q.cz) / 3; if (Math.hypot(x - px, z - pz) < R) wp.push([x, z]); } }
    const place = (sp, n, pool, fn) => { for (let i = 0; i < n && pool.length; i++) { const [x, z] = pool[Math.floor(this.rnd() * pool.length)]; fn(sp, x, z); } };
    const pick = (arr, k) => { if (arr.length <= k) return arr; const o = []; for (let i = 0; i < k; i++) o.push(arr[Math.floor(this.rnd() * arr.length)]); return o; };   // keep the reseed cheap: test a random subset only
    const goodWater = pick(wp, 120).filter(([x, z]) => water.waterAt(x, z).kind === 'water');
    place('mallard', 3, goodWater, (sp, x, z) => this.add(sp, x, water.waterAt(x, z).surface, z));
    place('heron', 1, goodWater, (sp, x, z) => this.add(sp, x, water.waterAt(x, z).surface, z));
    const tp = pick(seats.trees.near(px, pz, R), 40).filter(t => !water.surfaceAt(t[0], t[1]));
    place('squirrel', 3, tp, (sp, x, z) => this.add(sp, x + 0.5, this.ix.world.hf.at(x + 0.5, z), z));
    place('cottontail', 2, tp, (sp, x, z) => { const a = this.rnd() * 6.28, r = 3 + this.rnd() * 3, xx = x + Math.cos(a) * r, zz = z + Math.sin(a) * r; if (!water.surfaceAt(xx, zz)) this.add(sp, xx, this.ix.world.hf.at(xx, zz), zz); });
    for (const k in this.meshes) this.meshes[k].count = 0;
  }
  add(species, x, y, z) { this.animals.push({ species, x, y, z, x0: x, z0: z, yaw: this.rnd() * 6.28, ph: this.rnd() * 6.28, kind: species }); }
  sightable() { return this.animals; }
  update(dt, px, pz) {
    this.t += dt;
    if (Math.hypot(px - this.seedAt[0], pz - this.seedAt[1]) > 140) this.reseed(px, pz);
    const cnt = {};
    for (const a of this.animals) {
      const d = Math.hypot(a.x - px, a.z - pz); if (d > 260) continue;
      let y = a.y, yaw = a.yaw, s = 1, roll = 0;
      if (a.species === 'mallard') { const w = this.t * 0.25 + a.ph; a.x = a.x0 + Math.cos(w) * 3; a.z = a.z0 + Math.sin(w) * 3; yaw = -w + Math.PI; y = this.ix.water.surfaceAt(a.x, a.z)?.y ?? a.y; y += Math.sin(this.t * 1.7 + a.ph) * 0.02; a.y = y; }
      else if (a.species === 'squirrel') { const tw = Math.sin(this.t * 2.2 + a.ph); yaw = a.yaw + (tw > 0.93 ? 0.6 : 0); s = 1 + (tw > 0.95 ? 0.05 : 0); }
      else if (a.species === 'cottontail') { s = 1 + Math.max(0, Math.sin(this.t * 0.9 + a.ph) - 0.9) * 0.4; }
      const im = this.meshes[a.species], i = cnt[a.species] || 0; if (i >= CAP[a.species]) continue; cnt[a.species] = i + 1;
      this.e.set(0, yaw, roll); this.q.setFromEuler(this.e); this.p.set(a.x, y, a.z); this.s.setScalar(s); this.m.compose(this.p, this.q, this.s); im.setMatrixAt(i, this.m);
    }
    for (const k in this.meshes) { const im = this.meshes[k]; im.count = cnt[k] || 0; im.instanceMatrix.needsUpdate = true; im.visible = im.count > 0; }
  }
}
