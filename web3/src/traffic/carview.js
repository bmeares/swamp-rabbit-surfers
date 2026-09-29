// Instanced car drawing (moving + parked cars share it): 4 kit body types x 3 detail levels (lod0 < 70 m casts shadows, lod1 < 170 m, lod2 = box-only far cars), painted by
// the instance colour (mask 1 in the kit material). One draw call per used (type, lod); matrices are written straight into the instance buffer.
import * as THREE from 'three';
import { carGeom } from '../kit.js';
import { kitMaterial } from '../materials.js';
import { PAINT } from './sim.js';

const LOD_R = [70, 170];
export const PAINT_COL = PAINT.map(h => new THREE.Color(h));

export class CarInstances {
  constructor(scene, cap = 240, shadows = true) {
    this.scene = scene; this.cap = cap; this.mat = kitMaterial(); this.meshes = [];   // [type][lod]
    for (let t = 0; t < 4; t++) {
      const row = [];
      for (let lod = 0; lod < 3; lod++) {
        const m = new THREE.InstancedMesh(carGeom(t, lod), this.mat, cap);
        m.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(cap * 3), 3);
        m.instanceMatrix.setUsage(THREE.DynamicDrawUsage); m.instanceColor.setUsage(THREE.DynamicDrawUsage);
        m.frustumCulled = false; m.castShadow = shadows && lod === 0; m.count = 0; m.visible = false; m.renderOrder = 0;
        scene.add(m); row.push(m);
      }
      this.meshes.push(row);
    }
    this.n = new Int32Array(12); this.drawn = 0;
  }
  begin() { this.n.fill(0); }
  // x,y,z ground point, yaw (rotation about +Y; forward = +X), paint index, squared distance to the camera / player, optional xz scale (angled bays)
  add(type, x, y, z, yaw, paint, d2, sx = 1, sz = 1) {
    const lod = d2 < LOD_R[0] * LOD_R[0] ? 0 : d2 < LOD_R[1] * LOD_R[1] ? 1 : 2, k = type * 3 + lod, i = this.n[k];
    const m = this.meshes[type][lod]; if (i >= this.cap) return;
    const a = m.instanceMatrix.array, o = i * 16, c = Math.cos(yaw), s = Math.sin(yaw);
    a[o] = c * sx; a[o + 1] = 0; a[o + 2] = -s * sx; a[o + 3] = 0; a[o + 4] = 0; a[o + 5] = 1; a[o + 6] = 0; a[o + 7] = 0; a[o + 8] = s * sz; a[o + 9] = 0; a[o + 10] = c * sz; a[o + 11] = 0;
    a[o + 12] = x; a[o + 13] = y; a[o + 14] = z; a[o + 15] = 1;
    const col = PAINT_COL[paint % PAINT_COL.length], ca = m.instanceColor.array; ca[i * 3] = col.r; ca[i * 3 + 1] = col.g; ca[i * 3 + 2] = col.b;
    this.n[k] = i + 1;
  }
  end() {
    let d = 0;
    for (let t = 0; t < 4; t++) for (let lod = 0; lod < 3; lod++) {
      const m = this.meshes[t][lod], n = this.n[t * 3 + lod];
      m.count = n; m.visible = n > 0; d += n;
      if (n > 0) { m.instanceMatrix.needsUpdate = true; m.instanceColor.needsUpdate = true; }
    }
    this.drawn = d;
  }
}
