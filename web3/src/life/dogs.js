// Dogs: nine procedural breeds in three sizes (instanced, shader trot / sit / sniff / tail wag), leashes as one line mesh.
// Leashed dogs follow their walker (offset beside and a little ahead, sit when the walker stops); yard dogs putter about a home point.
import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { U } from '../materials.js';

// roles: 0 fixed, 1 coat (instance colour), 2 light (belly / muzzle / socks), 3 dark (ears / saddle)
// parts: 0 body, 1 front-left leg, 2 front-right, 3 back-left, 4 back-right, 5 tail, 6 head
export const BREEDS = [
  { name: 'Terrier', size: 'small', l: 0.42, h: 0.30, w: 0.15, leg: 0.16, snout: 0.09, ears: 'fold', tail: 'up', coats: ['#e8e2d4', '#c9a26b', '#8a5a3a'] },
  { name: 'Corgi', size: 'small', l: 0.5, h: 0.30, w: 0.17, leg: 0.11, snout: 0.11, ears: 'point', tail: 'stub', coats: ['#d99a4e', '#c9873c'] },
  { name: 'Dachshund', size: 'small', l: 0.66, h: 0.26, w: 0.12, leg: 0.1, snout: 0.13, ears: 'flop', tail: 'straight', coats: ['#7a4527', '#3a2e28', '#a8703a'] },
  { name: 'Beagle', size: 'medium', l: 0.6, h: 0.42, w: 0.17, leg: 0.2, snout: 0.13, ears: 'flop', tail: 'up', coats: ['#c9a26b', '#a8703a'], saddle: true },
  { name: 'Shiba', size: 'medium', l: 0.6, h: 0.45, w: 0.18, leg: 0.22, snout: 0.12, ears: 'point', tail: 'curl', coats: ['#d8994b', '#c9873c', '#e8e2d4'] },
  { name: 'Labrador', size: 'medium', l: 0.78, h: 0.55, w: 0.2, leg: 0.27, snout: 0.16, ears: 'flop', tail: 'straight', coats: ['#d8b45a', '#3a2e28', '#5a3a26'] },
  { name: 'Husky', size: 'large', l: 0.82, h: 0.58, w: 0.2, leg: 0.29, snout: 0.15, ears: 'point', tail: 'curl', coats: ['#7c8087', '#5c6068', '#9aa0a8'] },
  { name: 'German Shepherd', size: 'large', l: 0.88, h: 0.62, w: 0.2, leg: 0.3, snout: 0.17, ears: 'point', tail: 'plume', coats: ['#b98a4e', '#a8703a'], saddle: true },
  { name: 'Golden Retriever', size: 'large', l: 0.85, h: 0.6, w: 0.21, leg: 0.29, snout: 0.16, ears: 'flop', tail: 'plume', coats: ['#d4a84c', '#e0bb6a', '#c08a35'] },
];
export const SIZE_W = { small: 0.44, medium: 0.34, large: 0.22 };   // share of leashed dogs by size (small dogs are the most common)

function part(geo, o = {}) {
  const g = geo.index ? geo.toNonIndexed() : geo; g.deleteAttribute('uv');
  g.applyMatrix4(new THREE.Matrix4().compose(new THREE.Vector3(o.x || 0, o.y || 0, o.z || 0), new THREE.Quaternion().setFromEuler(new THREE.Euler(o.rx || 0, o.ry || 0, o.rz || 0)), new THREE.Vector3(o.sx ?? 1, o.sy ?? o.sx ?? 1, o.sz ?? o.sx ?? 1)));
  const n = g.attributes.position.count, c = new Float32Array(n * 3), p = g.attributes.position, role = o.role || 0, base = new THREE.Color(o.hex || '#ffffff');
  let y0 = 1e9, y1 = -1e9; for (let i = 0; i < n; i++) { y0 = Math.min(y0, p.getY(i)); y1 = Math.max(y1, p.getY(i)); }
  for (let i = 0; i < n; i++) { const t = (p.getY(i) - y0) / Math.max(1e-3, y1 - y0), k = 0.85 + 0.17 * t; if (role === 0) { c[i * 3] = base.r * k; c[i * 3 + 1] = base.g * k; c[i * 3 + 2] = base.b * k; } else c[i * 3] = c[i * 3 + 1] = c[i * 3 + 2] = k; }
  g.setAttribute('color', new THREE.BufferAttribute(c, 3));
  g.setAttribute('aRole', new THREE.BufferAttribute(new Float32Array(n).fill(role), 1));
  g.setAttribute('aPart', new THREE.BufferAttribute(new Float32Array(n).fill(o.part || 0), 1));
  return g;
}
const S = (seg = [8, 6]) => new THREE.SphereGeometry(1, seg[0], seg[1]);

export function dogGeom(b) {
  const L = [], H = b.h, l = b.l, w = b.w, lh = b.leg;   // lh: leg length; body sits on top of it
  const by = lh + (H - lh) * 0.5;                          // body centre height
  L.push(part(S([10, 7]), { role: 1, y: by, z: 0, sx: w, sy: (H - lh) * 0.62 + 0.03, sz: l * 0.5 }));              // torso
  L.push(part(S([8, 6]), { role: 1, y: by + 0.02, z: l * 0.3, sx: w * 1.02, sy: (H - lh) * 0.66 + 0.035, sz: l * 0.22 }));   // chest
  L.push(part(S([7, 5]), { role: 2, y: by - (H - lh) * 0.3, z: l * 0.18, sx: w * 0.8, sy: 0.05, sz: l * 0.32 }));      // belly (light)
  if (b.saddle) L.push(part(S([8, 5]), { role: 3, y: by + (H - lh) * 0.22, z: -l * 0.02, sx: w * 0.9, sy: (H - lh) * 0.5, sz: l * 0.4 }));
  const neckY = by + (H - lh) * 0.35, headZ = l * 0.5 + 0.05, headY = neckY + 0.06;
  L.push(part(new THREE.CylinderGeometry(0.06 + w * 0.15, 0.08 + w * 0.2, 0.2, 7), { role: 1, y: neckY, z: l * 0.42, rx: 0.9 }));   // neck
  // head (part 6): skull, snout, nose, eyes, ears
  const hs = 0.05 + w * 0.32;
  L.push(part(S([8, 6]), { role: 1, part: 6, y: headY, z: headZ, sx: hs, sy: hs * 0.95, sz: hs * 1.05 }));
  L.push(part(S([7, 5]), { role: 2, part: 6, y: headY - hs * 0.2, z: headZ + hs * 0.9 + b.snout * 0.35, sx: hs * 0.55, sy: hs * 0.45, sz: b.snout * 0.7 }));
  L.push(part(S([5, 4]), { hex: '#1c1a1a', part: 6, y: headY - hs * 0.1, z: headZ + hs * 0.9 + b.snout * 1.05, sx: hs * 0.24, sy: hs * 0.2, sz: hs * 0.2 }));
  for (const x of [-1, 1]) L.push(part(S([4, 3]), { hex: '#1c1a1a', part: 6, x: x * hs * 0.55, y: headY + hs * 0.2, z: headZ + hs * 0.72, sx: hs * 0.13, sy: hs * 0.13, sz: hs * 0.1 }));
  for (const x of [-1, 1]) {
    if (b.ears === 'point') L.push(part(new THREE.ConeGeometry(hs * 0.42, hs * 1.1, 5), { role: 3, part: 6, x: x * hs * 0.55, y: headY + hs * 1.0, z: headZ - hs * 0.15, rz: -x * 0.18 }));
    else if (b.ears === 'fold') L.push(part(S([5, 4]), { role: 3, part: 6, x: x * hs * 0.85, y: headY + hs * 0.6, z: headZ - hs * 0.05, sx: hs * 0.3, sy: hs * 0.5, sz: hs * 0.5, rz: -x * 0.6 }));
    else L.push(part(S([5, 4]), { role: 3, part: 6, x: x * hs * 0.98, y: headY - hs * 0.1, z: headZ - hs * 0.1, sx: hs * 0.2, sy: hs * 0.85, sz: hs * 0.5, rz: -x * 0.2 }));
  }
  // legs: pivot at shoulder / hip (top of the leg)
  for (const [x, z, pt] of [[-1, 0.3, 1], [1, 0.3, 2], [-1, -0.3, 3], [1, -0.3, 4]]) {
    L.push(part(new THREE.CylinderGeometry(w * 0.2, w * 0.15, lh, 6), { role: 1, part: pt, x: x * w * 0.62, y: lh / 2 + 0.02, z: z * l }));
    L.push(part(S([5, 4]), { role: 2, part: pt, x: x * w * 0.62, y: 0.03, z: z * l + 0.03, sx: w * 0.22, sy: 0.035, sz: w * 0.32 }));
  }
  // tail (part 5)
  const tz = -l * 0.5 - 0.01, ty = by + (H - lh) * 0.2;
  if (b.tail === 'stub') L.push(part(S([5, 4]), { role: 1, part: 5, y: ty, z: tz, sx: 0.035, sy: 0.035, sz: 0.04 }));
  else if (b.tail === 'straight') L.push(part(new THREE.CylinderGeometry(0.022, 0.03, l * 0.5, 5), { role: 1, part: 5, y: ty - 0.06, z: tz - l * 0.2, rx: 1.15 }));
  else if (b.tail === 'up') L.push(part(new THREE.CylinderGeometry(0.018, 0.028, l * 0.45, 5), { role: 1, part: 5, y: ty + 0.1, z: tz - 0.05, rx: -0.5 }));
  else if (b.tail === 'curl') { L.push(part(S([6, 5]), { role: 1, part: 5, y: ty + 0.1, z: tz - 0.02, sx: 0.06, sy: 0.09, sz: 0.06 })); L.push(part(S([5, 4]), { role: 2, part: 5, y: ty + 0.2, z: tz + 0.03, sx: 0.045, sy: 0.05, sz: 0.045 })); }
  else L.push(part(S([6, 5]), { role: 1, part: 5, y: ty - 0.02, z: tz - l * 0.22, sx: 0.06, sy: 0.07, sz: l * 0.26, rx: -0.3 }), part(S([6, 5]), { role: 2, part: 5, y: ty - 0.09, z: tz - l * 0.34, sx: 0.05, sy: 0.05, sz: l * 0.14 }));
  const g = mergeGeometries(L, false); g.computeBoundingSphere(); g.userData.breed = b;
  return g;
}

const GLSL = `
attribute float aPart; attribute float aRole; attribute vec4 aAnim;
uniform float uTime; uniform float uL; uniform float uLeg;
vec3 rotX(vec3 p, vec3 pv, float a){ float c = cos(a), s = sin(a); float y = p.y - pv.y, z = p.z - pv.z; return vec3(p.x, pv.y + y * c - z * s, pv.z + y * s + z * c); }
vec3 rotY(vec3 p, vec3 pv, float a){ float c = cos(a), s = sin(a); float x = p.x - pv.x, z = p.z - pv.z; return vec3(pv.x + x * c + z * s, p.y, pv.z - x * s + z * c); }
vec3 dogPose(vec3 p){
  float pose = aAnim.z, amp = aAnim.w, part = aPart;
  float ph = (uTime * aAnim.y + aAnim.x) * 6.2831853;
  bool front = part == 1.0 || part == 2.0, leg = part >= 0.5 && part <= 4.5;
  if (pose < 0.5) {                                              // trot: diagonal pairs
    float s = sin(ph + ((part == 1.0 || part == 4.0) ? 0.0 : 3.1415927));
    if (leg) p = rotX(p, vec3(p.x, uLeg, p.z > 0.0 ? uL * 0.3 : -uL * 0.3), -s * 0.7 * amp);
    p.y += abs(sin(ph)) * 0.02 * amp;
    if (part == 5.0) p = rotY(p, vec3(0.0, p.y, -uL * 0.5), 0.5 * sin(uTime * 7.0 + aAnim.x * 9.0));
    if (part == 6.0) p = rotX(p, vec3(0.0, p.y, uL * 0.3), 0.06 * sin(ph * 2.0));
  } else if (pose < 1.5) {                                       // sit: rear down, chest up, front legs straight
    if (!front) p = rotX(p, vec3(0.0, 0.0, uL * 0.3), -0.85);
    if (part == 5.0) p = rotY(p, vec3(0.0, p.y, -uL * 0.5), 0.5 * sin(uTime * 6.0 + aAnim.x * 9.0));
    if (part == 6.0) p = rotX(p, vec3(0.0, p.y, uL * 0.3), 0.15 * sin(uTime * 0.7 + aAnim.x * 20.0) - 0.05);
  } else if (pose < 2.5) {                                       // stand
    if (part == 5.0) p = rotY(p, vec3(0.0, p.y, -uL * 0.5), 0.45 * sin(uTime * 5.0 + aAnim.x * 9.0));
    if (part == 6.0) p = rotY(p, vec3(0.0, p.y, uL * 0.3), 0.4 * sin(uTime * 0.6 + aAnim.x * 20.0) * sin(uTime * 0.23 + aAnim.x * 3.0));
  } else {                                                       // sniff: nose down, snuffling
    if (part == 6.0) p = rotX(p, vec3(0.0, p.y, uL * 0.3), 0.6 + 0.08 * sin(uTime * 9.0 + aAnim.x * 9.0));
    if (part == 5.0) p = rotY(p, vec3(0.0, p.y, -uL * 0.5), 0.3 * sin(uTime * 6.0));
  }
  return p;
}`;

export function dogMaterials(b) {
  const m = new THREE.MeshLambertMaterial({ vertexColors: true });
  const uL = { value: b.l }, uLeg = { value: b.leg };
  m.onBeforeCompile = (sh) => {
    sh.uniforms.uTime = U.uTime; sh.uniforms.uL = uL; sh.uniforms.uLeg = uLeg;
    sh.vertexShader = sh.vertexShader.replace('#include <common>', GLSL + '\n#include <common>')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\ntransformed = dogPose(transformed);\n')
      .replace('#include <color_vertex>', `
        vec3 coat = instanceColor.xyz; vec3 rc = color.xyz;
        if (aRole > 0.5) { if (aRole < 1.5) rc = coat * color.x; else if (aRole < 2.5) rc = (coat * 0.35 + vec3(0.62)) * color.x; else rc = coat * 0.5 * color.x; }
        vColor = vec4(rc, 1.0);`);
  };
  m.customProgramCacheKey = () => 'dog:' + b.name;
  const depth = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking });
  depth.onBeforeCompile = (sh) => { sh.uniforms.uTime = U.uTime; sh.uniforms.uL = uL; sh.uniforms.uLeg = uLeg; sh.vertexShader = sh.vertexShader.replace('#include <common>', GLSL + '\n#include <common>').replace('#include <begin_vertex>', '#include <begin_vertex>\ntransformed = dogPose(transformed);\n'); };
  depth.customProgramCacheKey = () => 'dogdepth:' + b.name;
  return { mat: m, depth };
}

export const DOG_POSE = { TROT: 0, SIT: 1, STAND: 2, SNIFF: 3 };

export class Dogs {
  constructor(scene, hf, cap = 48) {
    this.hf = hf; this.list = []; this.cap = cap; this.rng = 777;
    this.sets = BREEDS.map(b => {
      const g = dogGeom(b), { mat, depth } = dogMaterials(b);
      const aAnim = new THREE.InstancedBufferAttribute(new Float32Array(cap * 4), 4); aAnim.setUsage(THREE.DynamicDrawUsage); g.setAttribute('aAnim', aAnim);
      const im = new THREE.InstancedMesh(g, mat, cap);
      im.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(cap * 3), 3); im.instanceColor.setUsage(THREE.DynamicDrawUsage); im.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      im.frustumCulled = false; im.count = 0; im.visible = false; im.matrixAutoUpdate = false; im.castShadow = true; im.customDepthMaterial = depth;
      scene.add(im); return { im, aAnim, n: 0 };
    });
    // leashes: hand -> sag -> collar, one LineSegments
    this.lp = new Float32Array(cap * 4 * 3); this.leashGeo = new THREE.BufferGeometry(); this.leashGeo.setAttribute('position', new THREE.BufferAttribute(this.lp, 3).setUsage(THREE.DynamicDrawUsage));
    this.leash = new THREE.LineSegments(this.leashGeo, new THREE.LineBasicMaterial({ color: 0xb8432f })); this.leash.frustumCulled = false; this.leash.visible = false; scene.add(this.leash);
    this.stats = { dogs: 0, leashed: 0 };
  }
  rand() { this.rng = (this.rng * 1664525 + 1013904223) >>> 0; return this.rng / 4294967296; }
  // breed by size share, coat from the breed's palette
  pickBreed() {
    let r = this.rand(); const size = r < SIZE_W.small ? 'small' : r < SIZE_W.small + SIZE_W.medium ? 'medium' : 'large';
    const cand = BREEDS.map((b, i) => [b, i]).filter(([b]) => b.size === size);
    return cand[(this.rand() * cand.length) | 0][1];
  }
  spawn(o) {
    const bi = o.breed ?? this.pickBreed(), b = BREEDS[bi];
    const d = { breed: bi, col: new THREE.Color(b.coats[(this.rand() * b.coats.length) | 0]), x: o.x, y: o.y || 0, z: o.z, yaw: o.yaw || 0, owner: o.owner || null, home: o.home || null, side: this.rand() < 0.5 ? -1 : 1,
      ph: this.rand(), spd: 0, pose: DOG_POSE.STAND, t: 1 + this.rand() * 3, still: 0, sc: b.size === 'small' ? 1 : 1, hx: 0, hz: 0, alive: true, hidden: false };
    d.col.multiplyScalar(0.94 + this.rand() * 0.12);
    this.list.push(d); return d;
  }
  kill(d) { d.alive = false; }
  clear() { this.list.length = 0; }
  update(dt, px, pz, gy) {
    for (const s of this.sets) s.n = 0;
    let lp = 0, leashed = 0; const P = this.lp;
    if (this.list.some(d => !d.alive)) this.list = this.list.filter(d => d.alive);
    for (const d of this.list) {
      const o = d.owner;
      if (o) {
        if (o.hidden || !o.active) continue;
        // target beside the walker, a little ahead when moving
        const fx = Math.sin(o.yaw), fz = Math.cos(o.yaw), rx = fz, rz = -fx;
        const mv = Math.min(1, o.v / 1.0), tx = o.x + fx * (0.35 + 0.35 * mv) + rx * d.side * 0.8, tz = o.z + fz * (0.35 + 0.35 * mv) + rz * d.side * 0.8;
        let dx = tx - d.x, dz = tz - d.z; const dist = Math.hypot(dx, dz);
        if (dist > 6) { d.x = tx; d.z = tz; d.y = o.y; dx = dz = 0; }
        const sp = Math.min(3.2, dist * 2.2 + o.v * 0.9);
        if (dist > 0.12) { const k = Math.min(dist, sp * dt) / dist; d.x += dx * k; d.z += dz * k; d.spd = sp; const ty = Math.atan2(dx, dz); let dy = ty - d.yaw; dy = Math.atan2(Math.sin(dy), Math.cos(dy)); d.yaw += dy * Math.min(1, dt * 7); }
        else { d.spd = 0; let dy = o.yaw - d.yaw; dy = Math.atan2(Math.sin(dy), Math.cos(dy)); d.yaw += dy * Math.min(1, dt * 2); }
        d.y += (o.y - d.y) * Math.min(1, dt * 8);
        if (d.spd < 0.15) { d.still += dt; d.t -= dt; if (d.t <= 0) { d.t = 3 + this.rand() * 5; d.pose = d.pose === DOG_POSE.SIT ? DOG_POSE.SNIFF : this.rand() < 0.5 ? DOG_POSE.SIT : DOG_POSE.SNIFF; if (d.still < 1.5) d.pose = DOG_POSE.STAND; } if (d.still < 1.2) d.pose = DOG_POSE.STAND; }
        else { d.still = 0; d.pose = DOG_POSE.TROT; }
      } else if (d.home) {   // yard dog: wander about home
        d.t -= dt;
        if (d.t <= 0) { const r = this.rand(); if (r < 0.45) { d.pose = DOG_POSE.STAND; d.t = 2 + this.rand() * 5; d.hx = 0; } else if (r < 0.6) { d.pose = DOG_POSE.SIT; d.t = 4 + this.rand() * 8; } else if (r < 0.75) { d.pose = DOG_POSE.SNIFF; d.t = 2 + this.rand() * 4; } else { d.pose = DOG_POSE.TROT; d.t = 2 + this.rand() * 3; const a = this.rand() * 6.28, rr = this.rand() * 2.6; d.hx = d.home.x + Math.cos(a) * rr; d.hz = d.home.z + Math.sin(a) * rr; } }
        if (d.pose === DOG_POSE.TROT) { const dx = d.hx - d.x, dz = d.hz - d.z, dist = Math.hypot(dx, dz); if (dist > 0.15) { const sp = 0.9, k = Math.min(dist, sp * dt) / dist; d.x += dx * k; d.z += dz * k; d.spd = sp; const ty = Math.atan2(dx, dz); let dy = ty - d.yaw; dy = Math.atan2(Math.sin(dy), Math.cos(dy)); d.yaw += dy * Math.min(1, dt * 5); } else { d.pose = DOG_POSE.STAND; d.spd = 0; } } else d.spd = 0;
        d.y = gy ? gy(d.x, d.z, d.y) : this.hf.at(d.x, d.z);
      }
      const dd = Math.hypot(d.x - px, d.z - pz); if (dd > 150) continue;
      const S = this.sets[d.breed]; if (S.n >= this.cap) continue;
      const i = S.n++, m = S.im.instanceMatrix.array, o16 = i * 16, cs = Math.cos(d.yaw), sn = Math.sin(d.yaw);
      m[o16] = cs; m[o16 + 1] = 0; m[o16 + 2] = -sn; m[o16 + 3] = 0; m[o16 + 4] = 0; m[o16 + 5] = 1; m[o16 + 6] = 0; m[o16 + 7] = 0; m[o16 + 8] = sn; m[o16 + 9] = 0; m[o16 + 10] = cs; m[o16 + 11] = 0; m[o16 + 12] = d.x; m[o16 + 13] = d.y; m[o16 + 14] = d.z; m[o16 + 15] = 1;
      const c = S.im.instanceColor.array; c[i * 3] = d.col.r; c[i * 3 + 1] = d.col.g; c[i * 3 + 2] = d.col.b;
      const a = S.aAnim.array; a[i * 4] = d.ph; a[i * 4 + 1] = Math.max(0.5, d.spd / (0.55 + BREEDS[d.breed].leg)) * 0.85; a[i * 4 + 2] = d.pose; a[i * 4 + 3] = Math.min(1.25, 0.4 + d.spd * 0.45);
      if (o && dd < 70 && lp < this.cap * 4 - 4 && d.pose !== 99) {   // leash: hand (right hand of the walker) -> collar
        const fx = Math.sin(o.yaw), fz = Math.cos(o.yaw), hx = o.x + fz * 0.28 * (d.side > 0 ? -1 : 1) * (o.hs || 1), hz = o.z - fx * 0.28 * (d.side > 0 ? -1 : 1) * (o.hs || 1), hy = o.y + 0.82 * (o.hs || 1);
        const b = BREEDS[d.breed], cx = d.x + Math.sin(d.yaw) * b.l * 0.42, cz = d.z + Math.cos(d.yaw) * b.l * 0.42, cy = d.y + b.h * 0.85;
        const mx = (hx + cx) / 2, mz = (hz + cz) / 2, sag = Math.max(0.05, Math.hypot(hx - cx, hz - cz) * 0.18), my = (hy + cy) / 2 - sag;
        P[lp++] = hx; P[lp++] = hy; P[lp++] = hz; P[lp++] = mx; P[lp++] = my; P[lp++] = mz; P[lp++] = mx; P[lp++] = my; P[lp++] = mz; P[lp++] = cx; P[lp++] = cy; P[lp++] = cz; leashed++;
      }
    }
    let total = 0;
    for (const S of this.sets) {
      const im = S.im, n = S.n; im.count = n; im.visible = n > 0; total += n; if (!n) continue;
      im.instanceMatrix.clearUpdateRanges(); im.instanceMatrix.addUpdateRange(0, n * 16); im.instanceMatrix.needsUpdate = true;
      im.instanceColor.clearUpdateRanges(); im.instanceColor.addUpdateRange(0, n * 3); im.instanceColor.needsUpdate = true;
      S.aAnim.clearUpdateRanges(); S.aAnim.addUpdateRange(0, n * 4); S.aAnim.needsUpdate = true;
    }
    this.leashGeo.setDrawRange(0, lp / 3); this.leash.visible = lp > 0; this.leashGeo.attributes.position.needsUpdate = true;
    this.stats.dogs = total; this.stats.leashed = leashed;
  }
}
