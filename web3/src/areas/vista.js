// The far horizon (north_vista.gd's job in the web build): a cheap skyline ring from the REAL relief. Three silhouette bands (Paris Mountain / the Piedmont ridges, the Blue Ridge
// Escarpment, the far crest) are ray-marched from the rider over a coarse 64 m copy of the Godot DEM (data/areas_dem.bin `vista`, with the same stylised Blue Ridge continuation
// beyond the Godot north edge that north_vista.gd draws), then drawn as three ring strips glued to the camera just inside the far plane: one draw call each, no textures.
// The ring is re-marched (a few columns per frame) whenever the rider has moved 250 m; band colours fade to the live fog / horizon colour with distance and dim at night.
import * as THREE from 'three';
import { U } from '../materials.js';

export const COLS = 720, BANDS = [{ r0: 900, r1: 4500, R: 1620, col: '#58706b', haze: 0.32 }, { r0: 4500, r1: 13000, R: 1660, col: '#71909a', haze: 0.55 }, { r0: 13000, r1: 42000, R: 1700, col: '#9ab3ba', haze: 0.78 }];
const EARTH = 2 * 7.3e6;

// height sampler over the coarse DEM (decimetres int16): bilinear inside, edge-extended beyond, plus the Blue Ridge Escarpment continuation north of the Godot extent
export function makeSampler(v) {
  const x1 = v.x0 + (v.w - 1) * v.step, z1 = v.z0 + (v.h - 1) * v.step;
  const at = (x, z) => { let fx = (x - v.x0) / v.step, fz = (z - v.z0) / v.step; fx = Math.min(v.w - 1.001, Math.max(0, fx)); fz = Math.min(v.h - 1.001, Math.max(0, fz)); const i = fx | 0, j = fz | 0, tx = fx - i, tz = fz - j, k = j * v.w + i, a = v.a;
    return ((a[k] * (1 - tx) + a[k + 1] * tx) * (1 - tz) + (a[k + v.w] * (1 - tx) + a[k + v.w + 1] * tx) * tz) / 10; };
  return (x, z) => {
    if (z >= v.z0) return at(x, z);
    // beyond the north edge: the escarpment rises from the last row towards the Blue Ridge crest, with the stepped gaps of north_vista.gd _ridges (Caesars Head / Table Rock side)
    const d = v.z0 - z, e = at(x, v.z0), t = Math.min(1, d / 9000), rise = Math.pow(t, 1.15) * 470 + Math.min(1, Math.max(0, (d - 9000) / 14000)) * 260;
    const ridge = Math.sin(x / 1900 + 0.6) * 42 + Math.sin(x / 730 - 1.1) * 22 + Math.sin(x / 260 + d / 900) * 9, esc = 130 * Math.exp(-(((x + 5520) / 2600) ** 2)) + 90 * Math.exp(-(((x - 3800) / 3400) ** 2));
    return e + rise + (t > 0.25 ? (ridge + esc) * Math.min(1, t * 1.3) : 0);
  };
}
// one column of a band: highest elevation angle (radians, curvature-corrected) of the terrain between r0 and r1 along azimuth az (0 = north, clockwise) seen from (x, z, y)
export function bandTop(sample, x, z, y, az, r0, r1) {
  const sx = Math.sin(az), sz = -Math.cos(az); let best = -1;
  for (let r = r0; r <= r1; r += r < 6000 ? 64 : r < 16000 ? 128 : 320) { const h = sample(x + sx * r, z + sz * r) - r * r / EARTH; const a = Math.atan2(h - y, r); if (a > best) best = a; }
  return best;
}

export function makeVista(data, ctx0) {
  if (!data.dem || !data.dem.vista) return null;
  return {
    id: 'vista', name: 'Skyline ring', c: [0, 0], load: 1e9, hyst: 0,
    build(ctx) {
      const v = ctx.areas.dem.vista, sample = makeSampler(v), group = new THREE.Group(); group.name = 'vista'; group.frustumCulled = false;
      const N = COLS, meshes = [], ang = new Float32Array(BANDS.length * N);
      const mats = BANDS.map(b => new THREE.ShaderMaterial({
        uniforms: { uBand: { value: new THREE.Color(b.col) }, uFog: { value: new THREE.Color(0xaec8e0) }, uHaze: { value: b.haze }, uNight: U.uNight, uDim: { value: 1 } },
        vertexShader: 'attribute float aT; varying float vT; void main(){ vT = aT; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
        fragmentShader: 'varying float vT; uniform vec3 uBand, uFog; uniform float uHaze, uNight, uDim; void main(){ vec3 c = mix(uBand, uFog, uHaze) * (1.0 - 0.72 * uNight) * uDim; c = mix(uFog, c, smoothstep(0.0, 0.62, vT)); gl_FragColor = vec4(c, 1.0);\n#include <colorspace_fragment>\n}',
        depthWrite: true, side: THREE.DoubleSide, fog: false }));
      BANDS.forEach((b, bi) => {
        const pos = new Float32Array((N + 1) * 3 * 3), aT = new Float32Array((N + 1) * 3), idx = [];
        for (let i = 0; i <= N; i++) { const t = i / N * Math.PI * 2, k = i * 9, sx = Math.sin(t) * b.R, sz = -Math.cos(t) * b.R; pos[k] = sx; pos[k + 1] = -b.R * 0.07; pos[k + 2] = sz; pos[k + 3] = sx; pos[k + 4] = 0; pos[k + 5] = sz; pos[k + 6] = sx; pos[k + 7] = 0.5; pos[k + 8] = sz; aT[i * 3] = 0; aT[i * 3 + 1] = 0; aT[i * 3 + 2] = 1;
          if (i < N) { const a = i * 3, c = a + 3; idx.push(a, a + 1, c, a + 1, c + 1, c, a + 1, a + 2, c + 1, a + 2, c + 2, c + 1); } }
        const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('aT', new THREE.BufferAttribute(aT, 1)); g.setIndex(idx); g.boundingSphere = new THREE.Sphere(new THREE.Vector3(), b.R * 1.5);
        const m = new THREE.Mesh(g, mats[bi]); m.frustumCulled = false; m.renderOrder = -3 + bi * 0; group.add(m); meshes.push(m);
      });
      let cx = 1e9, cz = 1e9, cy = 1e9, col = 0, running = false, cur = new Float32Array(BANDS.length * N), stat = { marches: 0 }, fogT = 0;
      const apply = () => {
        BANDS.forEach((b, bi) => { const p = meshes[bi].geometry.attributes.position; for (let i = 0; i <= N; i++) { const a = cur[bi * N + (i % N)]; const top = Math.max(0.5, b.R * Math.tan(Math.max(0, a))); p.setY(i * 3 + 2, top); p.setY(i * 3 + 1, 0); }
          p.needsUpdate = true; });
      };
      return {
        group, stat, sample, cols() { return cur; },
        update(dt, t, c) {
          const cam = c.camera.position; group.position.copy(cam);
          if (!running && (Math.hypot(cam.x - cx, cam.z - cz) > 250 || Math.abs(cam.y - cy) > 80)) { running = true; col = 0; cx = cam.x; cz = cam.z; cy = cam.y; }
          if (running) {
            const step = 240;   // columns per frame (the whole ring in three frames)
            for (let k = 0; k < step && col < N; k++, col++) { const az = col / N * Math.PI * 2; BANDS.forEach((b, bi) => { const a = bandTop(sample, cx, cz, cy - 0 + 0, az, b.r0, b.r1); cur[bi * N + col] = Math.max(0, a); }); }
            if (col >= N) { running = false; stat.marches++; // light 3-tap smooth so the 64 m cells read as ridges, then upload
              BANDS.forEach((b, bi) => { const o = bi * N, s = cur.slice(o, o + N); for (let i = 0; i < N; i++) cur[o + i] = (s[(i + N - 1) % N] + s[i] * 2 + s[(i + 1) % N]) / 4; }); apply(); }
          }
          if ((fogT -= dt) <= 0) { fogT = 0.4; const fc = c.scene.fog ? c.scene.fog.color : null; if (fc) for (const m of mats) m.uniforms.uFog.value.copy(fc); }
        },
        dispose() { for (const m of mats) m.dispose(); },
      };
    },
  };
}
