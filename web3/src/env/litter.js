// Fall leaf litter: flat leaf-scatter quads under the deciduous trees near the player (game/world_builder.gd _leaf_litter puts 2 m quads under half the
// deciduous trees and along the trail shoulders). One InstancedMesh, rebuilt as the player travels; a threshold uniform dissolves it in and out.
import * as THREE from 'three';
import { DECIDUOUS } from './solar.js';

const LEAF = { 0: '#e8752a', 1: '#9a3a3c', 3: '#c9391e', 4: '#dcb63e', 6: '#a9772f' };
const CAP = 3200, R = 75, TILE = 256;
function leafTexture() {
  const N = 256, cv = document.createElement('canvas'); cv.width = cv.height = N; const g = cv.getContext('2d');
  let a = 91; const r = () => (a = (a * 16807) % 2147483647) / 2147483647;
  g.clearRect(0, 0, N, N);
  for (let i = 0; i < 170; i++) {
    const x = r() * N, y = r() * N, ang = r() * 6.283, l = 11 + r() * 12, w = l * (0.4 + r() * 0.15);
    // denser toward the middle: soft radial fade of the scatter
    const d = Math.hypot(x - N / 2, y - N / 2) / (N / 2); if (r() < d * d * 0.9) continue;
    const v = 150 + Math.floor(r() * 105);
    g.save(); g.translate(x, y); g.rotate(ang); g.fillStyle = `rgb(${v},${v - 10 - Math.floor(r() * 25)},${v - 50})`;
    g.beginPath(); g.ellipse(0, 0, l, w, 0, 0, 6.283); g.fill(); g.restore();
  }
  const t = new THREE.CanvasTexture(cv); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4; return t;
}
export class Litter {
  constructor(scene, field) {
    this.field = field; this.px = 1e9; this.pz = 1e9; this.sig = -1; this.k = 0;
    this.thr = { value: 1 };
    const mat = new THREE.MeshLambertMaterial({ map: leafTexture(), side: THREE.DoubleSide });
    mat.polygonOffset = true; mat.polygonOffsetFactor = -2; mat.polygonOffsetUnits = -2;
    mat.onBeforeCompile = (sh) => {
      sh.uniforms.uThr = this.thr;
      sh.fragmentShader = sh.fragmentShader.replace('#include <common>', 'uniform float uThr;\n#include <common>').replace('#include <map_fragment>', '#include <map_fragment>\nif (sampledDiffuseColor.a < uThr) discard;');
    };
    const geo = new THREE.PlaneGeometry(1, 1); geo.rotateX(-Math.PI / 2);
    this.mesh = new THREE.InstancedMesh(geo, mat, CAP);
    this.mesh.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(CAP * 3), 3);
    this.mesh.frustumCulled = false; this.mesh.count = 0; this.mesh.visible = false; this.mesh.receiveShadow = false;
    scene.add(this.mesh);
  }
  // k: fall amount 0..1
  update(px, pz, k) {
    this.k = k; this.thr.value = 1.02 - 0.6 * k; this.mesh.visible = k > 0.03;
    if (k <= 0.03) return;
    let sig = 0; for (const sp of DECIDUOUS) { const kd = this.field.kinds.get('tree' + sp); if (kd) sig += kd.items.size; }
    if (sig === this.sig && Math.abs(px - this.px) < 18 && Math.abs(pz - this.pz) < 18) return;
    this.sig = sig; this.px = px; this.pz = pz;
    const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), p = new THREE.Vector3(), s = new THREE.Vector3(), up = new THREE.Vector3(0, 1, 0), col = new THREE.Color();
    const cols = {}; for (const sp of DECIDUOUS) cols[sp] = new THREE.Color(LEAF[sp]);
    let n = 0; const R2 = R * R;
    for (const sp of DECIDUOUS) {
      const kd = this.field.kinds.get('tree' + sp); if (!kd) continue;
      for (const [key, it] of kd.items) {
        const [tx, tz] = key.split('_'); const cx = (+tx + 0.5) * TILE - px, cz = (+tz + 0.5) * TILE - pz;
        if (Math.abs(cx) > R + TILE * 0.75 || Math.abs(cz) > R + TILE * 0.75) continue;
        const m = it.mat;
        for (let i = 0; i < it.n && n < CAP; i++) {
          const o = i * 16, x = m[o + 12], y = m[o + 13], z = m[o + 14], dx = x - px, dz = z - pz;
          if (dx * dx + dz * dz > R2) continue;
          const h = Math.sin(x * 12.9898 + z * 78.233) * 43758.5453, f = h - Math.floor(h);
          if (f > 0.7) continue;                                        // about 70 % of the trees drop litter
          const sc = (m[o] ** 2 + m[o + 1] ** 2 + m[o + 2] ** 2) ** 0.5;
          const rr = 1.0 + f * 2.4 * sc, a = f * 60.0;
          p.set(x + Math.cos(a) * rr, y + 0.07, z + Math.sin(a) * rr); q.setFromAxisAngle(up, f * 25); const size = (3.4 + f * 3.0) * Math.max(0.7, sc);
          s.set(size, 1, size); this.mesh.setMatrixAt(n, m4.compose(p, q, s));
          col.copy(cols[sp]).multiplyScalar(0.8 + f * 0.5); this.mesh.setColorAt(n, col); n++;
        }
      }
    }
    this.mesh.count = n; this.mesh.instanceMatrix.needsUpdate = true; this.mesh.instanceColor.needsUpdate = true;
  }
}
