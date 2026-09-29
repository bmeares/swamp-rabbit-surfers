// Main St cantilever traffic signals (world_builder.gd _main_signal_get_mesh): a steel mast on the kerb, a 5.5 m arm over the carriageway and a signal head at its tip facing
// the oncoming traffic, red / amber / green lamps that cycle (signals.js) and that the cars obey. Also white stop bars painted across each approach lane 8 m before the junction
// centre (downtown cars stop there). Local frame of a mast: +X across the carriageway (left of the traffic served), +Z along the traffic, -Z faces the oncoming cars.
import * as THREE from 'three';
import { box, cyl, merge } from './geo.js';
import { kitMaterial } from '../materials.js';
import { RED, YELLOW, GREEN } from './signals.js';

const LAMP = { off: [new THREE.Color('#3b1512'), new THREE.Color('#3f3512'), new THREE.Color('#123a1e')], on: [new THREE.Color('#ff3a2a'), new THREE.Color('#ffc233'), new THREE.Color('#2fe06b')] };

function mastGeom() {
  return merge([
    cyl(0.12, 0.15, 4.8, '#59646a', { y: 2.4, seg: 8 }),
    box(5.5, 0.16, 0.16, '#59646a', { x: 2.75, y: 4.55 }),
    box(0.9, 0.5, 0.06, '#08734f', { x: 4.7, y: 4.5, z: 0.0 }),         // direction board on the arm
    box(0.5, 1.05, 0.34, '#1e2427', { x: 5.45, y: 3.45 }),               // the head
    box(0.64, 1.17, 0.03, '#d9d6c6', { x: 5.45, y: 3.45, z: -0.17 }),    // backing plate (a light frame round the lamps)
    box(0.05, 0.05, 0.05, '#59646a', { x: 5.45, y: 4.42 }),
  ]);
}

export class SignalsView {
  constructor(scene, list, hf, extra = []) {
    this.list = list; this.extra = extra; this.hf = hf; this.scene = scene; this.arms = []; this.jOf = [];
    for (const sj of list) for (const a of sj.arms) { this.arms.push(a); this.jOf.push(sj); }
    const n = this.arms.length;
    this.masts = new THREE.InstancedMesh(mastGeom(), kitMaterial(), Math.max(1, n));
    this.masts.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(Math.max(1, n) * 3).fill(1), 3);
    this.masts.frustumCulled = false; this.masts.castShadow = false; this.masts.count = n; scene.add(this.masts);
    this.lamps = new THREE.InstancedMesh(new THREE.CircleGeometry(0.115, 10), new THREE.MeshBasicMaterial({ side: THREE.DoubleSide }), Math.max(1, n) * 3);
    this.lamps.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(Math.max(1, n) * 9), 3); this.lamps.instanceColor.setUsage(THREE.DynamicDrawUsage);
    this.lamps.frustumCulled = false; this.lamps.count = n * 3; scene.add(this.lamps);
    const m = new THREE.Matrix4(), l = new THREE.Matrix4(), o = new THREE.Matrix4();
    this.arms.forEach((a, i) => {
      const y = hf.at(a.x, a.z), lx = a.fz, lz = -a.fx;   // left of the traffic direction (fx, fz)
      m.set(lx, 0, a.fx, a.x, 0, 1, 0, y, lz, 0, a.fz, a.z, 0, 0, 0, 1);
      this.masts.setMatrixAt(i, m);
      [3.78, 3.47, 3.16].forEach((h, k) => { l.makeTranslation(5.45, h, -0.2); o.multiplyMatrices(m, l); this.lamps.setMatrixAt(i * 3 + k, o); });
    });
    this.masts.instanceMatrix.needsUpdate = true; this.lamps.instanceMatrix.needsUpdate = true;
    this.stopBars = this.buildStopBars();
    this.last = -1; this.update(0);
  }
  // a white bar across the approach lane, 8 m before the junction centre (DT_STOP), for every arm of a signalised junction (and every downtown junction: see Traffic)
  buildStopBars() {
    const pos = [], idx = [], hf = this.hf;
    const bar = (x, z, fx, fz, w) => {   // centred on the arriving lane: travelling along (fx,fz) toward the junction
      const rx = -fz, rz = fx, a = [x + rx * 0.2, z + rz * 0.2], b = [x + rx * (w + 0.2), z + rz * (w + 0.2)];
      const c = [a[0] + fx * 0.5, a[1] + fz * 0.5], d = [b[0] + fx * 0.5, b[1] + fz * 0.5], v = pos.length / 3;
      for (const [px, pz] of [a, b, c, d]) pos.push(px, hf.at(px, pz) + 0.11, pz);
      const cr = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
      if (cr < 0) idx.push(v, v + 1, v + 2, v + 1, v + 3, v + 2); else idx.push(v, v + 2, v + 1, v + 1, v + 2, v + 3);
    };
    for (const j of this.list.map(sj => sj.j).concat(this.extra)) for (const a of j.arms) {
      const fx = -a.fx, fz = -a.fz, x = a.vx + a.fx * 8.5, z = a.vz + a.fz * 8.5;   // 8.5 m out along the arm, the lane (1.8 / w/4 right of the centre line)
      const lane = a.main ? 1.8 : a.w / 4;
      bar(x + (-fz) * (lane - 1.35), z + fx * (lane - 1.35), fx, fz, 2.7);
    }
    if (!pos.length) return null;
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setIndex(idx); g.computeVertexNormals();
    const m = new THREE.Mesh(g, new THREE.MeshLambertMaterial({ color: 0xf1eee4, polygonOffset: true, polygonOffsetFactor: -3, polygonOffsetUnits: -3 }));
    m.renderOrder = 2; m.frustumCulled = false; this.scene.add(m); return m;
  }
  // lamp colours from the cycle (a few times a second is plenty)
  update(now) {
    const q = Math.floor(now * 4); if (q === this.last) return; this.last = q;
    const ca = this.lamps.instanceColor.array;
    this.arms.forEach((a, i) => {
      const st = this.jOf[i].state(a.main, now);
      for (let k = 0; k < 3; k++) {
        const on = (k === 0 && st === RED) || (k === 1 && st === YELLOW) || (k === 2 && st === GREEN), c = (on ? LAMP.on : LAMP.off)[k], o = (i * 3 + k) * 3;
        ca[o] = c.r; ca[o + 1] = c.g; ca[o + 2] = c.b;
      }
    });
    this.lamps.instanceColor.needsUpdate = true;
  }
}
