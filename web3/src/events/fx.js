// Festival light effects: additive glow points (string-light bulbs, stage / tower / lantern halos that grow with U.uNight) with the wire drawn as line segments,
// and fireworks (fixed pool of bursts, CPU-integrated points; port of events.gd _burst: 180 particles, 24-39 m/s, damping 3-5, gravity -5, 3 s).
import * as THREE from 'three';
import { U } from '../materials.js';

const VS = `attribute vec3 aCol; attribute float aSize; attribute float aPh; varying vec3 vCol; varying float vFade; varying float vPh; uniform float uScale; uniform float uMinPx; uniform float uNight; uniform float uHalo;
void main(){ vec4 mv = modelViewMatrix * vec4(position, 1.0); float d = max(0.5, -mv.z); vCol = aCol; vPh = aPh;
  float g = uHalo > 0.5 ? (0.12 + uNight) : 1.0; vFade = 1.0 - smoothstep(260.0, 520.0, d);
  gl_PointSize = clamp(aSize * g * uScale / d, uMinPx, 90.0); gl_Position = projectionMatrix * mv; }`;
const FS = `varying vec3 vCol; varying float vFade; varying float vPh; uniform float uNight; uniform float uTime; uniform float uHalo; uniform float uAlpha;
void main(){ vec2 q = gl_PointCoord - 0.5; float r = length(q) * 2.0; if (r > 1.0) discard;
  float core = smoothstep(0.5, 0.2, r); float halo = exp(-r * r * 3.2);
  float tw = 0.85 + 0.15 * sin(uTime * 2.3 + vPh * 40.0);
  float g = uHalo > 0.5 ? (0.05 + uNight) : 1.0;
  float a = clamp((core * (0.55 + 0.6 * g) + halo * 0.9 * g) * tw, 0.0, 1.0) * vFade * uAlpha;
  gl_FragColor = vec4(vCol * (0.55 + 0.9 * g) , a); }`;

export function glowMaterial(halo = true, alpha = 1) {
  return new THREE.ShaderMaterial({ vertexShader: VS, fragmentShader: FS, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    uniforms: { uScale: { value: 700 }, uMinPx: { value: halo ? 2.2 : 2.0 }, uNight: U.uNight, uTime: U.uTime, uHalo: { value: halo ? 1 : 0 }, uAlpha: { value: alpha } } });
}

// a batch of glow points + wire segments. add(x,y,z,[r,g,b],size), wire(ax,ay,az,bx,by,bz); build() once, then dispose()
export class LightBatch {
  constructor(scene, halo = true) {
    this.scene = scene; this.halo = halo; this.p = []; this.c = []; this.s = []; this.w = []; this.obj = null; this.wireObj = null;
  }
  add(x, y, z, col, size = 0.5) { this.p.push(x, y, z); this.c.push(col[0], col[1], col[2]); this.s.push(size); }
  wire(ax, ay, az, bx, by, bz) { this.w.push(ax, ay, az, bx, by, bz); }
  // a sagging string of bulbs from a to b (catenary-ish parabola), a bulb every `gap` m
  string(a, b, sag, gap, col, size = 0.42, alt = null) {
    const L = Math.hypot(b[0] - a[0], b[2] - a[2], b[1] - a[1]), n = Math.max(2, Math.round(L / gap));
    let px = a[0], py = a[1], pz = a[2];
    for (let i = 1; i <= n; i++) {
      const u = i / n, x = a[0] + (b[0] - a[0]) * u, z = a[2] + (b[2] - a[2]) * u, y = a[1] + (b[1] - a[1]) * u - sag * 4 * u * (1 - u);
      this.wire(px, py, pz, x, y, z); px = x; py = y; pz = z;
      if (i < n) this.add(x, y - 0.06, z, alt && i % 2 ? alt : col, size);
    }
  }
  build(renderer) {
    if (this.p.length) {
      const g = new THREE.BufferGeometry(), n = this.s.length;
      g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(this.p), 3)); g.setAttribute('aCol', new THREE.BufferAttribute(new Float32Array(this.c), 3));
      g.setAttribute('aSize', new THREE.BufferAttribute(new Float32Array(this.s), 1)); g.setAttribute('aPh', new THREE.BufferAttribute(Float32Array.from({ length: n }, (_, i) => (i * 0.6180339) % 1), 1));
      g.computeBoundingSphere();
      this.mat = glowMaterial(this.halo); this.obj = new THREE.Points(g, this.mat); this.obj.frustumCulled = false; this.obj.renderOrder = 6; this.scene.add(this.obj);
    }
    if (this.w.length) {
      const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(this.w), 3));
      this.wireObj = new THREE.LineSegments(g, new THREE.LineBasicMaterial({ color: 0x2a2620 })); this.wireObj.frustumCulled = false; this.scene.add(this.wireObj);
    }
    return this;
  }
  setScale(px) { if (this.mat) this.mat.uniforms.uScale.value = px; }
  dispose() { for (const o of [this.obj, this.wireObj]) if (o) { this.scene.remove(o); o.geometry.dispose(); o.material.dispose(); } this.obj = this.wireObj = null; }
}

// fireworks: a pool of bursts; launch(x,y,z) starts one (owner tag so an ended event can clear its own)
const NB = 8, NP = 220;
export class Fireworks {
  constructor(scene) {
    this.scene = scene; this.n = 0; this.bursts = [];
    const cap = NB * NP + NB;
    this.pos = new Float32Array(cap * 3); this.col = new Float32Array(cap * 3); this.size = new Float32Array(cap); this.ph = new Float32Array(cap);
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(this.pos, 3).setUsage(THREE.DynamicDrawUsage)); g.setAttribute('aCol', new THREE.BufferAttribute(this.col, 3).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('aSize', new THREE.BufferAttribute(this.size, 1).setUsage(THREE.DynamicDrawUsage)); g.setAttribute('aPh', new THREE.BufferAttribute(this.ph, 1));
    g.setDrawRange(0, 0);
    this.mat = glowMaterial(false, 1); this.pts = new THREE.Points(g, this.mat); this.pts.frustumCulled = false; this.pts.renderOrder = 7; scene.add(this.pts);
    this.count = 0; this.launched = 0; this.onBurst = null;
  }
  launch(x, y, z, owner = '') {
    if (this.bursts.length >= NB) this.bursts.shift();
    const c = new THREE.Color().setHSL(Math.random(), 0.75, 0.62), dirs = new Float32Array(NP * 4);
    for (let i = 0; i < NP; i++) {   // uniform on the sphere; speed 24-39 m/s, damping 3-5 m/s2
      const u = Math.random() * 2 - 1, a = Math.random() * 6.2832, r = Math.sqrt(1 - u * u);
      dirs[i * 4] = r * Math.cos(a); dirs[i * 4 + 1] = u; dirs[i * 4 + 2] = r * Math.sin(a); dirs[i * 4 + 3] = 24 + Math.random() * 15;
    }
    this.bursts.push({ x, y, z, t: 0, life: 3.0, c, dirs, owner, damp: 3 + Math.random() * 2 });
    this.launched++; if (this.onBurst) this.onBurst(x, y, z, owner);
  }
  clear(owner) { this.bursts = owner ? this.bursts.filter(b => b.owner !== owner) : []; }
  update(dt, scale) {
    this.mat.uniforms.uScale.value = scale;
    let k = 0; const P = this.pos, C = this.col, S = this.size, H = this.ph;
    for (const b of this.bursts) b.t += dt;
    this.bursts = this.bursts.filter(b => b.t < b.life + 0.1);
    for (const b of this.bursts) {
      const t = b.t, f = Math.max(0, 1 - t / b.life), fl = Math.max(0, 1 - t / 0.35);
      if (fl > 0) { P[k * 3] = b.x; P[k * 3 + 1] = b.y; P[k * 3 + 2] = b.z; C[k * 3] = C[k * 3 + 1] = C[k * 3 + 2] = fl * 1.4; S[k] = 46 * (1 + (1 - fl)); H[k] = 0; k++; }
      const g = 0.5 * 5 * t * t;
      for (let i = 0; i < NP; i++) {
        const v = b.dirs[i * 4 + 3], d = Math.max(0, v * t - 0.5 * b.damp * t * t);
        P[k * 3] = b.x + b.dirs[i * 4] * d; P[k * 3 + 1] = b.y + b.dirs[i * 4 + 1] * d - g; P[k * 3 + 2] = b.z + b.dirs[i * 4 + 2] * d;
        const a = Math.min(1, f * 1.25) * (0.75 + 0.25 * Math.sin(t * 22 + i)); C[k * 3] = b.c.r * a * 2.2; C[k * 3 + 1] = b.c.g * a * 2.2; C[k * 3 + 2] = b.c.b * a * 2.2; S[k] = 2.6 + 1.6 * f; H[k] = i / NP; k++;
      }
    }
    this.count = k; const g = this.pts.geometry; g.setDrawRange(0, k);
    if (k) for (const a of ['position', 'aCol', 'aSize', 'aPh']) g.attributes[a].needsUpdate = true;
    this.pts.visible = k > 0;
  }
  dispose() { this.scene.remove(this.pts); this.pts.geometry.dispose(); this.mat.dispose(); }
}
