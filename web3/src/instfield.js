// Distance-tiered instancing: items (matrices [+ tint]) live per tile; every ~14 m of player travel (or when tiles change)
// the visible set is re-binned into LOD meshes (real glb -> low glb -> impostor card) as a handful of InstancedMeshes.
import * as THREE from 'three';

export class InstField {
  constructor(scene) { this.scene = scene; this.kinds = new Map(); this.dirty = true; this.px = 1e9; this.pz = 1e9; this.stat = { items: 0, drawn: 0 }; }
  // lods: [{maxD, parts:[{geometry, material}]}] nearest first
  defineKind(id, { lods, cap = 6000, castShadow = false, tint = false }) {
    const k = { id, lods: [], items: new Map(), tint };
    for (const L of lods) {
      const meshes = [];
      let first = null;
      for (const p of L.parts) {
        const m = new THREE.InstancedMesh(p.geometry, p.material, L.cap ?? cap);
        m.frustumCulled = false; m.castShadow = L.cast ?? castShadow; m.count = 0; m.visible = false; m.matrixAutoUpdate = false;
        if (first) { m.instanceMatrix = first.instanceMatrix; if (tint) m.instanceColor = first.instanceColor; }
        else if (tint) m.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array((L.cap ?? cap) * 3), 3);
        m.instanceMatrix.setUsage(THREE.DynamicDrawUsage); if (m.instanceColor) m.instanceColor.setUsage(THREE.DynamicDrawUsage);
        first = first || m; meshes.push(m); this.scene.add(m);
      }
      k.lods.push({ maxD2: L.maxD * L.maxD, meshes, cap: L.cap ?? cap });
    }
    k.maxD = Math.sqrt(k.lods[k.lods.length - 1].maxD2);
    this.kinds.set(id, k); this.dirty = true;
  }
  replaceLOD(id,index,parts) {
    const k=this.kinds.get(id),L=k?.lods[index];if(!L)return;
    const old=L.meshes,shared=old[0];
    L.meshes=parts.map(p=>{
      const m=new THREE.InstancedMesh(p.geometry,p.material,L.cap);
      m.instanceMatrix=shared.instanceMatrix;if(k.tint)m.instanceColor=shared.instanceColor;
      m.castShadow=shared.castShadow;m.receiveShadow=true;m.frustumCulled=false;
      m.matrixAutoUpdate=false;m.count=shared.count;m.visible=shared.visible;this.scene.add(m);return m;
    });
    for(const m of old){m.removeFromParent();m.dispose();}
    this.dirty=true;
  }
  setItems(id, tile, mat, col) {
    let k = this.kinds.get(id);
    if (!k) { (this.pending ||= []).push([id, tile, mat, col]); return; }
    k.items.set(tile, { mat, col, n: mat.length / 16, cx: 0, cz: 0 });
    this.dirty = true;
  }
  flushPending() { if (!this.pending) return; const p = this.pending; this.pending = null; for (const a of p) this.setItems(...a); }
  delTile(tile) { for (const k of this.kinds.values()) k.items.delete(tile); if (this.pending) this.pending = this.pending.filter(a => a[1] !== tile); this.dirty = true; }
  update(px, pz, tileSize = 256) {
    if (this.pending) this.flushPending();
    if (!this.dirty && Math.abs(px - this.px) < 3 && Math.abs(pz - this.pz) < 3) return;
    this.dirty = false; this.px = px; this.pz = pz;
    let drawn = 0, tot = 0;
    for (const k of this.kinds.values()) {
      const nl = k.lods.length;
      const cnt = new Int32Array(nl);
      const R2 = (k.maxD + tileSize * 0.75) ** 2;
      for (const [key, it] of k.items) {
        tot += it.n;
        const [tx, tz] = key.split('_'); const cx = (+tx + 0.5) * tileSize - px, cz = (+tz + 0.5) * tileSize - pz;
        if (cx * cx + cz * cz > R2) continue;
        const m = it.mat, c = it.col;
        for (let i = 0, o = 0; i < it.n; i++, o += 16) {
          const dx = m[o + 12] - px, dz = m[o + 14] - pz, d2 = dx * dx + dz * dz;
          let l = 0; while (l < nl && d2 > k.lods[l].maxD2) l++;
          if (l >= nl) continue;
          while (l < nl - 1 && cnt[l] >= k.lods[l].cap) l++;
          const L = k.lods[l], n = cnt[l];
          if (n >= L.cap) {
            const capacity = Math.max(n + 1, L.cap * 2);
            const matrix = new THREE.InstancedBufferAttribute(new Float32Array(capacity * 16), 16);
            matrix.array.set(L.meshes[0].instanceMatrix.array); matrix.setUsage(THREE.DynamicDrawUsage);
            let color;
            if (k.tint) { color = new THREE.InstancedBufferAttribute(new Float32Array(capacity * 3), 3); color.array.set(L.meshes[0].instanceColor.array); color.setUsage(THREE.DynamicDrawUsage); }
            for (const mesh of L.meshes) { mesh.instanceMatrix = matrix; if (color) mesh.instanceColor = color; }
            L.cap = capacity;
          }
          const im = L.meshes[0];
          im.instanceMatrix.array.set(m.subarray(o, o + 16), n * 16);
          if (k.tint) { const ca = im.instanceColor.array, q = i * 3, r = n * 3; ca[r] = c[q]; ca[r + 1] = c[q + 1]; ca[r + 2] = c[q + 2]; }
          cnt[l] = n + 1;
        }
      }
      for (let l = 0; l < nl; l++) {
        const L = k.lods[l]; const im0 = L.meshes[0];
        im0.instanceMatrix.clearUpdateRanges(); im0.instanceMatrix.addUpdateRange(0, Math.max(1, cnt[l] * 16)); im0.instanceMatrix.needsUpdate = true;
        if (im0.instanceColor) { im0.instanceColor.clearUpdateRanges(); im0.instanceColor.addUpdateRange(0, Math.max(1, cnt[l] * 3)); im0.instanceColor.needsUpdate = true; }
        for (const m of L.meshes) { m.count = cnt[l]; m.visible = cnt[l] > 0; }
        drawn += cnt[l];
      }
    }
    this.stat.items = tot; this.stat.drawn = drawn;
  }
}

