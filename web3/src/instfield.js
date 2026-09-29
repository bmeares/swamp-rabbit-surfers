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
    if (!this.dirty && Math.abs(px - this.px) < 14 && Math.abs(pz - this.pz) < 14) return;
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
          const L = k.lods[l], n = cnt[l]; if (n >= L.cap) continue;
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

// upright camera-facing card with the PS2 impostor sheet (8 azimuth x 2 elevation frames), fogged, tinted per instance
export function impostorMaterial(tex, info, light) {
  const u = THREE.UniformsUtils.merge([THREE.UniformsLib.fog, { uMap: { value: tex }, uInfo: { value: new THREE.Vector4(info.fw, info.fh, info.cy, 0) }, uLight: light }]);
  const m = new THREE.ShaderMaterial({
    uniforms: u, fog: true, side: THREE.DoubleSide,
    vertexShader: `
      #include <common>
      #include <fog_pars_vertex>
      uniform vec4 uInfo; varying vec2 vUv; varying vec3 vTint; varying float vFrame;
      void main(){
        vec3 base = instanceMatrix[3].xyz;
        float s = length(instanceMatrix[1].xyz);
        vec3 toCam = cameraPosition - base;
        float az = atan(toCam.x, -toCam.z);                 // sheet convention: camera at (sin az, el, -cos az)
        float col = mod(floor(az / 0.7853982 + 0.5), 8.0); if (col < 0.0) col += 8.0;
        float el = atan(toCam.y, length(toCam.xz));
        float row = el > 0.26 ? 1.0 : 0.0;
        vec3 fwd = normalize(vec3(toCam.x, 0.0, toCam.z) + vec3(1e-4));
        vec3 right = vec3(fwd.z, 0.0, -fwd.x);
        vec3 c = base + vec3(0.0, uInfo.z * s, 0.0);
        vec3 wp = c + right * position.x * uInfo.x * s + vec3(0.0, position.y * uInfo.y * s, 0.0);
        vUv = vec2((col + position.x + 0.5) / 8.0, (row + 0.5 - position.y) / 2.0);
        vTint = instanceColor;
        vec4 mvPosition = viewMatrix * vec4(wp, 1.0);
        gl_Position = projectionMatrix * mvPosition;
        #include <fog_vertex>
      }`,
    fragmentShader: `
      uniform sampler2D uMap; uniform vec3 uLight; varying vec2 vUv; varying vec3 vTint;
      #include <common>
      #include <fog_pars_fragment>
      void main(){
        vec4 t = texture2D(uMap, vUv);
        if (t.a < 0.5) discard;
        gl_FragColor = vec4(t.rgb * vTint * uLight, 1.0);
        #include <colorspace_fragment>
        #include <fog_fragment>
      }`,
  });
  m.uniforms.uMap.value.flipY = false;
  return m;
}
