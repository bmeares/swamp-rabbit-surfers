// City people, drawn: procedural figures with distinct body shapes (slim / average / athletic / sturdy / child / elder), clothes, hair and
// small accessories, as GPU-instanced meshes with a vertex-shader skeleton (walk / jog / sit / idle / wave / phone / ride / skate).
// Two levels of detail per shape (near: rounded limbs, hands, shoes, hair styles; far: a handful of blobs), same shader and attributes.
//
// Per-instance data:  instanceMatrix (x, y, z, yaw, scale)   instanceColor = shirt (also jacket / bag / bike frame tint)
//   aAnim = (phase 0..1, cycles per second, pose, amplitude)     aLook = (pants 0..7, hair 0..7, skin 0..5, feature flags)
// Geometry attributes: color (fixed colour, or a shading tone for the role colours), aRole, aPart, aFeat.
import * as THREE from 'three';
import { mergeGeometries, mergeVertices } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { U } from '../materials.js';

// roles: 0 fixed colour, 1 shirt, 2 pants, 3 hair, 4 skin, 5 shin (pants, or skin with the shorts flag), 6 forearm (shirt, or skin with short sleeves), 7 accessory (from the shirt colour)
// parts: 0 body, 1 / 2 left / right thigh, 3 / 4 left / right arm, 5 / 6 left / right shin, 9 head, 10 bike frame, 11 / 12 bike front / rear wheel
// poses: 0 walk / jog (amp: 0 = stand still, 1 = walk, 1.6 = jog), 1 sit (amp > 0.5: phone in hand), 2 idle (looks around), 3 wave, 4 ride (bike), 5 skate, 6 phone (stand)
export const POSE = { WALK: 0, SIT: 1, IDLE: 2, WAVE: 3, RIDE: 4, SKATE: 5, PHONE: 6 };
// feature flag bits (aLook.w)
export const FLAG = { BAG: 1, HAT: 2, LONGHAIR: 4, SKIRT: 8, JACKET: 16, SHORTS: 32, SHORTSLEEVE: 64, SKATES: 128 };

export const PANTS = ['#3f5f8c', '#262d3f', '#b59d76', '#2c2c30', '#6b6e74', '#5b6238', '#8a6a4a', '#43464d'];
export const HAIRS = ['#1e1a18', '#3b2a20', '#5e412c', '#7a3b25', '#c9a35a', '#b8582b', '#8f8f92', '#e6e3dc'];
export const SKINS = ['#f1c8a6', '#e0ac86', '#c98d62', '#a86c47', '#7c4c33', '#573323'];
export const SHIRTS = ['#c0392b', '#2e6f9e', '#e0b13a', '#4c8c5a', '#f2efe6', '#3b3f4a', '#8e5ba6', '#d9793b', '#5ab0a8', '#b5b5b0', '#7a2e3a', '#4b5e9a', '#e58fa0', '#a9c25b'];
const lin = (hex) => new THREE.Color(hex);

// ---------------------------------------------------------------- geometry
function part(geo, o = {}) {
  let g = geo.index ? geo.toNonIndexed() : geo;
  g.deleteAttribute('uv');
  const M = new THREE.Matrix4().compose(new THREE.Vector3(o.x || 0, o.y || 0, o.z || 0), new THREE.Quaternion().setFromEuler(new THREE.Euler(o.rx || 0, o.ry || 0, o.rz || 0)), new THREE.Vector3(o.sx ?? 1, o.sy ?? o.sx ?? 1, o.sz ?? o.sx ?? 1));
  g.applyMatrix4(M);
  const n = g.attributes.position.count, c = new Float32Array(n * 3), p = g.attributes.position, role = o.role || 0;
  const base = lin(o.hex || '#ffffff');
  let y0 = 1e9, y1 = -1e9; for (let i = 0; i < n; i++) { y0 = Math.min(y0, p.getY(i)); y1 = Math.max(y1, p.getY(i)); }
  for (let i = 0; i < n; i++) {
    const t = (p.getY(i) - y0) / Math.max(1e-3, y1 - y0), k = 0.86 + 0.16 * t;   // soft vertical shade
    if (role === 0) { c[i * 3] = base.r * k; c[i * 3 + 1] = base.g * k; c[i * 3 + 2] = base.b * k; } else { c[i * 3] = c[i * 3 + 1] = c[i * 3 + 2] = k; }
  }
  g.setAttribute('color', new THREE.BufferAttribute(c, 3));
  g.setAttribute('aRole', new THREE.BufferAttribute(new Float32Array(n).fill(role), 1));
  g.setAttribute('aPart', new THREE.BufferAttribute(new Float32Array(n).fill(o.part || 0), 1));
  g.setAttribute('aFeat', new THREE.BufferAttribute(new Float32Array(n).fill(o.feat || 0), 1));
  return g;
}
const cap = (r, h, seg, o) => part(new THREE.CapsuleGeometry(r, h, seg[0], seg[1]), o);
const sph = (r, seg, o) => part(new THREE.SphereGeometry(r, seg[0], seg[1]), { ...o, sx: (o.sx ?? 1) * r / r, });
const rbox = (w, h, d, r, o) => part(o.plain ? new THREE.BoxGeometry(w, h, d) : new RoundedBoxGeometry(w, h, d, 1, r), o);
const cyl = (rt, rb, h, seg, o) => part(new THREE.CylinderGeometry(rt, rb, h, seg, 1), o);
const merge = (list) => { const g = mergeGeometries(list, false); g.computeBoundingSphere(); return g; };

export const SHAPES = ['slim', 'average', 'athletic', 'sturdy', 'child', 'elder'];
export const SHAPE_HS = [1.02, 1, 1.03, 0.98, 0.62, 0.95];   // body scale of each shape (applied per instance so the shader's limb pivots stay put)
const SHAPE = {
  slim: { tr: 0.15, sw: 0.20, lr: 0.068, ar: 0.048, hs: 1.02, head: 1, stoop: 0 },
  average: { tr: 0.185, sw: 0.235, lr: 0.083, ar: 0.058, hs: 1, head: 1, stoop: 0 },
  athletic: { tr: 0.175, sw: 0.275, lr: 0.093, ar: 0.066, hs: 1.03, head: 1, stoop: 0 },
  sturdy: { tr: 0.245, sw: 0.30, lr: 0.104, ar: 0.074, hs: 0.98, head: 1.02, stoop: 0 },
  child: { tr: 0.16, sw: 0.20, lr: 0.075, ar: 0.052, hs: 0.62, head: 1.32, stoop: 0 },
  elder: { tr: 0.19, sw: 0.225, lr: 0.078, ar: 0.055, hs: 0.95, head: 1, stoop: 0.2 },
};

// One figure. Hip pivot y = .92, shoulder pivot y = 1.42 (the shader rotates limbs about those). lod 0 = near, 1 = far.
export function figureGeom(shapeName, lod = 0, opts = {}) {
  const S = SHAPE[shapeName], f = lod === 0;
  const seg = f ? [2, 7] : [1, 4], hseg = f ? [9, 7] : [5, 3], sph2 = f ? [6, 5] : [4, 3];
  const L = [];
  const shoes = '#2a2c30';
  // lower body: pelvis, thighs, shins (+ shoes), skates
  L.push(cap(S.tr * 0.98, 0.06, seg, { role: 2, y: 0.95, sx: 1, sz: 0.85 }));
  for (const [x, pt] of [[-1, 1], [1, 2]]) {
    const px = x * (S.tr * 0.5 + S.lr * 0.55);
    L.push(cap(S.lr, 0.36, seg, { role: 2, part: pt, x: px, y: 0.72 }));
    L.push(cap(S.lr * 0.86, 0.34, seg, { role: 5, part: pt + 4, x: px, y: 0.27 }));
    L.push(rbox(S.lr * 2.1, 0.07, 0.25, 0.03, { plain: 1, hex: shoes, part: pt + 4, x: px, y: 0.04, z: 0.05 }));
    if (f) L.push(rbox(S.lr * 2.3, 0.05, 0.32, 0.02, { plain: 1, hex: '#e9e6dd', part: pt + 4, x: px, y: 0.1, z: 0.08, feat: FLAG.SKATES }), sph(0.035, [4, 3], { hex: '#f4b53a', part: pt + 4, x: px, y: 0.03, z: 0.2, feat: FLAG.SKATES }), sph(0.035, [4, 3], { hex: '#f4b53a', part: pt + 4, x: px, y: 0.03, z: -0.06, feat: FLAG.SKATES }));
  }
  // upper body (stooped for the elder: rotated forward about the hip)
  const up = [];
  up.push(cap(S.tr, 0.2, seg, { role: 1, y: 1.15, sz: 0.82 }));                                       // waist / belly
  up.push(part(new THREE.SphereGeometry(1, hseg[0], hseg[1]), { role: 1, y: 1.36, sx: S.sw, sy: 0.15, sz: S.tr * 0.9 }));   // chest / shoulders
  if (f) up.push(cyl(0.05, 0.055, 0.1, 6, { role: 4, y: 1.52 }));                                    // neck
  up.push(part(new THREE.SphereGeometry(1, hseg[0], hseg[1]), { role: 4, part: 9, y: 1.66, sx: 0.105 * S.head, sy: 0.125 * S.head, sz: 0.115 * S.head }));   // head
  if (f) up.push(sph(0.022, [4, 3], { role: 4, part: 9, y: 1.65, z: 0.117 * S.head }));               // nose
  // hair: short cap, long drape, hat
  up.push(part(new THREE.SphereGeometry(1, hseg[0], hseg[1], 0, 6.3, 0, 1.85), { role: 3, part: 9, y: 1.675, z: -0.012, sx: 0.113 * S.head, sy: 0.125 * S.head, sz: 0.125 * S.head }));
  if (f) up.push(cap(0.085 * S.head, 0.14, [1, 6], { role: 3, part: 9, y: 1.53, z: -0.075, sx: 1.05, sz: 0.75, feat: FLAG.LONGHAIR }));
  else up.push(rbox(0.19, 0.24, 0.08, 0.03, { plain: 1, role: 3, part: 9, y: 1.55, z: -0.09, feat: FLAG.LONGHAIR }));
  up.push(part(new THREE.SphereGeometry(1, hseg[0], Math.max(2, hseg[1] - 2), 0, 6.3, 0, 1.45), { role: 7, part: 9, y: 1.71, z: 0.005, sx: 0.125 * S.head, sy: 0.1 * S.head, sz: 0.135 * S.head, feat: FLAG.HAT }));
  up.push(rbox(0.17 * S.head, 0.012, 0.09, 0.005, { plain: 1, role: 7, part: 9, y: 1.735 * 1, z: 0.13 * S.head, feat: FLAG.HAT }));   // cap brim
  // jacket hem + skirt + backpack
  up.push(cyl(S.tr * 1.02, S.tr * 1.18, 0.26, f ? 8 : 5, { role: 1, y: 0.94, feat: FLAG.JACKET }));
  const sk = cyl(S.tr * 1.05, S.tr * 1.55, 0.3, f ? 8 : 5, { role: 2, y: 0.8, feat: FLAG.SKIRT });
  up.push(rbox(0.3 * (S.sw / 0.235), 0.38, 0.15, 0.05, { plain: !f, role: 7, y: 1.27, z: -S.tr - 0.07, feat: FLAG.BAG }));
  // arms: upper (shirt) + forearm (shirt / skin) + hand, hanging from the shoulder pivot
  for (const [x, pt] of [[-1, 3], [1, 4]]) {
    const ax = x * (S.sw + S.ar * 0.7);
    up.push(cap(S.ar, 0.24, seg, { role: 1, part: pt, x: ax, y: 1.26 }));
    up.push(cap(S.ar * 0.9, 0.22, seg, { role: 6, part: pt, x: ax, y: 1.0 }));
    up.push(sph(S.ar * 0.95, sph2, { role: 4, part: pt, x: ax, y: 0.83 }));
  }
  if (S.stoop) for (const g of up) g.applyMatrix4(new THREE.Matrix4().makeTranslation(0, -0.92, 0).premultiply(new THREE.Matrix4().makeRotationX(S.stoop)).premultiply(new THREE.Matrix4().makeTranslation(0, 0.92, 0)));
  L.push(...up, sk);
  const g = merge(L);
  g.userData.shape = shapeName; g.userData.hs = S.hs;
  return g;
}

// bike: two wheels (parts 11 / 12 spin), frame (part 10) tinted by the rider's shirt colour, saddle, bars; the rider (seated pose) is merged in.
export function cyclistGeom(lod = 0) {
  const f = lod === 0, L = [];
  const tire = '#25272b';
  for (const [z, pt] of [[0.55, 11], [-0.55, 12]]) {
    L.push(part(new THREE.TorusGeometry(0.33, 0.028, f ? 5 : 3, f ? 16 : 9), { hex: tire, part: pt, y: 0.36, z, ry: Math.PI / 2 }));
    if (f) L.push(cyl(0.008, 0.008, 0.62, 4, { hex: '#c9ccd0', part: pt, y: 0.36, z, rx: 0.8 }), cyl(0.008, 0.008, 0.62, 4, { hex: '#c9ccd0', part: pt, y: 0.36, z, rx: -0.8 }));
  }
  const tube = (x1, y1, z1, x2, y2, z2, r = 0.02) => {
    const dx = x2 - x1, dy = y2 - y1, dz = z2 - z1, l = Math.hypot(dx, dy, dz);
    const q = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), new THREE.Vector3(dx, dy, dz).normalize());
    const e = new THREE.Euler().setFromQuaternion(q);
    return cyl(r, r, l, f ? 5 : 3, { role: 7, part: 10, x: (x1 + x2) / 2, y: (y1 + y2) / 2, z: (z1 + z2) / 2, rx: e.x, ry: e.y, rz: e.z });
  };
  L.push(tube(0, 0.36, -0.55, 0, 0.62, -0.18), tube(0, 0.62, -0.18, 0, 0.82, 0.32), tube(0, 0.36, -0.55, 0, 0.36, 0.0), tube(0, 0.36, 0.0, 0, 0.82, 0.32), tube(0, 0.36, 0.55, 0, 0.8, 0.36), tube(0, 0.62, -0.18, 0, 0.36, 0.0));
  L.push(rbox(0.09, 0.03, 0.2, 0.012, { hex: '#25272b', part: 10, y: 0.75, z: -0.28 }));
  L.push(cyl(0.012, 0.012, 0.5, 4, { hex: '#25272b', part: 10, x: 0, y: 0.84, z: 0.35, rz: Math.PI / 2 }));
  const rider = figureGeom('average', lod);
  const parts = [rider];
  const g = merge([...L, ...parts]);
  g.userData.bike = true;
  return g;
}

// ---------------------------------------------------------------- material (shared by every people mesh)
const GLSL_ANIM = `
attribute float aPart; attribute float aRole; attribute float aFeat; attribute vec4 aAnim; attribute vec4 aLook;
uniform float uTime;
vec3 rotX(vec3 p, vec3 pv, float a){ float c = cos(a), s = sin(a); float y = p.y - pv.y, z = p.z - pv.z; return vec3(p.x, pv.y + y * c - z * s, pv.z + y * s + z * c); }
vec3 rotY(vec3 p, vec3 pv, float a){ float c = cos(a), s = sin(a); float x = p.x - pv.x, z = p.z - pv.z; return vec3(pv.x + x * c + z * s, p.y, pv.z - x * s + z * c); }
vec3 rotZ(vec3 p, vec3 pv, float a){ float c = cos(a), s = sin(a); float x = p.x - pv.x, y = p.y - pv.y; return vec3(pv.x + x * c - y * s, pv.y + x * s + y * c, p.z); }
vec3 poseVertex(vec3 p){
  float flags = aLook.w;
  if (aFeat > 0.5 && mod(floor(flags / aFeat), 2.0) < 0.5) return vec3(0.0);
  float pose = aAnim.z, amp = aAnim.w, part = aPart;
  float ph = (uTime * aAnim.y + aAnim.x) * 6.2831853;
  bool isL = (part == 1.0 || part == 5.0 || part == 3.0), leg = (part == 1.0 || part == 2.0 || part == 5.0 || part == 6.0), shin = (part == 5.0 || part == 6.0), arm = (part == 3.0 || part == 4.0);
  float pl = isL ? ph : ph + 3.1415927;                       // limb phase (left leg / right arm together)
  vec3 hip = vec3(p.x, 0.92, 0.0), knee = vec3(p.x, 0.5, 0.0), sh = vec3(p.x, 1.42, 0.0), neck = vec3(0.0, 1.55, 0.0);
  float sitDrop = 0.0;
  if (part >= 10.0) {                                          // bike
    if (part > 10.5) { float sp = ph * 2.4; p = rotX(p, vec3(0.0, 0.36, part < 11.5 ? 0.55 : -0.55), sp); }
    return p;
  }
  if (pose < 0.5) {                                           // walk / jog
    float s = sin(pl), c = cos(pl);
    if (leg) {
      float th = s * 0.55 * amp;                              // forward swing
      if (shin) { p = rotX(p, knee, 0.95 * amp * max(0.0, c) + 0.05 * amp); }
      p = rotX(p, hip, -th);
    } else if (arm) {
      float as = -s * 0.5 * amp;
      p = rotX(p, sh, -as - 0.05 - max(0.0, amp - 1.0) * 0.55);
    } else if (part == 9.0) { p = rotY(p, neck, 0.05 * sin(ph * 0.5)); }
    if (amp > 1.2) p = rotX(p, vec3(0.0, 0.92, 0.0), 0.16 * (amp - 1.0));
    p.y += abs(sin(ph)) * 0.035 * amp;
  } else if (pose < 1.5) {                                     // sit (hip 0.46 above the seat)
    if (leg) { if (shin) p = rotX(p, knee, 1.45 + 0.1 * sin(uTime * 0.7 + aAnim.x * 9.0) * step(0.5, amp)); p = rotX(p, hip, -1.5); }
    else if (arm) { p = rotX(p, sh, amp > 0.5 ? -1.15 : -0.55); }
    else if (part == 9.0) { p = rotX(p, neck, amp > 0.5 ? 0.3 : 0.0); p = rotY(p, neck, amp > 0.5 ? 0.0 : 0.45 * sin(uTime * 0.4 + aAnim.x * 20.0)); }
    p.y -= 0.44; p.z += 0.02;
  } else if (pose < 2.5) {                                     // idle: breathing, weight shift, glancing around
    float t = uTime * 1.3 + aAnim.x * 30.0;
    if (arm) p = rotX(p, sh, 0.04 * sin(t + (isL ? 0.0 : 1.7)) + 0.05);
    else if (part == 9.0) p = rotY(p, neck, 0.7 * sin(uTime * 0.45 + aAnim.x * 40.0) * sin(uTime * 0.19 + aAnim.x * 7.0));
    else if (leg) p = rotX(p, hip, (isL ? 1.0 : -1.0) * 0.03 * sin(uTime * 0.6 + aAnim.x * 5.0));
    p.y += 0.006 * sin(t);
  } else if (pose < 3.5) {                                     // wave (right arm)
    if (part == 4.0) { p = rotX(p, sh, -2.7); p = rotZ(p, vec3(p.x, 1.42, 0.0), 0.4 * sin(uTime * 9.0)); }
    else if (arm) p = rotX(p, sh, 0.05);
    else if (part == 9.0) p = rotY(p, neck, 0.25 * sin(uTime * 1.5));
  } else if (pose < 4.5) {                                     // ride a bike (seated, forward lean, pedalling)
    float s = sin(pl);
    if (leg) { p = rotX(p, knee, 1.05 + 0.6 * sin(pl + 1.9)); p = rotX(p, hip, -(0.95 + 0.45 * s)); }
    else if (arm) p = rotX(p, sh, -1.0);
    p = rotX(p, vec3(0.0, 0.92, 0.0), 0.32);
    if (part == 9.0) p = rotX(p, neck, -0.2);
    p.y -= 0.16; p.z -= 0.1;
  } else if (pose < 5.5) {                                     // skate: knees soft, alternating glide, arms swing
    float s = sin(pl);
    if (leg) { p = rotX(p, knee, 0.55 + 0.25 * max(0.0, cos(pl))); p = rotX(p, hip, -(0.35 + 0.4 * s)); }
    else if (arm) p = rotX(p, sh, -(-sin(pl + 3.1415927)) * 0.5 - 0.1);
    p = rotX(p, vec3(0.0, 0.92, 0.0), 0.22);
    p.y -= 0.1;
  } else {                                                     // looking at a phone
    if (part == 4.0) p = rotX(p, sh, -1.25);
    else if (part == 3.0) p = rotX(p, sh, 0.05);
    else if (part == 9.0) p = rotX(p, neck, 0.32);
    p.y += 0.004 * sin(uTime * 1.3 + aAnim.x * 30.0);
  }
  return p;
}`;
const PAL_UNI = () => ({ pants: { value: PANTS.map(lin) }, hairs: { value: HAIRS.map(lin) }, skins: { value: SKINS.map(lin) } });

export function peopleMaterials() {
  const pal = PAL_UNI();
  const m = new THREE.MeshLambertMaterial({ vertexColors: true });
  m.onBeforeCompile = (sh) => {
    sh.uniforms.uTime = U.uTime; sh.uniforms.uPants = pal.pants; sh.uniforms.uHair = pal.hairs; sh.uniforms.uSkin = pal.skins;
    sh.vertexShader = sh.vertexShader
      .replace('#include <common>', GLSL_ANIM + '\nuniform vec3 uPants[8]; uniform vec3 uHair[8]; uniform vec3 uSkin[6];\n#include <common>')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\ntransformed = poseVertex(transformed);\n')
      .replace('#include <beginnormal_vertex>', '#include <beginnormal_vertex>\n')
      .replace('#include <color_vertex>', `
        vec3 shirt = instanceColor.xyz; vec3 rc = color.xyz;
        vec3 skin = uSkin[int(aLook.z + 0.5)];
        float sflag = aLook.w;
        if (aRole > 0.5) {
          if (aRole < 1.5) rc = shirt * color.x;
          else if (aRole < 2.5) rc = uPants[int(aLook.x + 0.5)] * color.x;
          else if (aRole < 3.5) rc = uHair[int(aLook.y + 0.5)] * color.x;
          else if (aRole < 4.5) rc = skin * color.x;
          else if (aRole < 5.5) rc = (mod(floor(sflag / 32.0), 2.0) > 0.5 ? skin : uPants[int(aLook.x + 0.5)]) * color.x;
          else if (aRole < 6.5) rc = (mod(floor(sflag / 64.0), 2.0) > 0.5 ? skin : shirt) * color.x;
          else rc = (shirt.zxy * 0.6 + 0.08) * color.x;
        }
        vColor = vec4(rc, 1.0);`);
  };
  m.customProgramCacheKey = () => 'people2';
  const depth = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking });
  depth.onBeforeCompile = (sh) => {
    sh.uniforms.uTime = U.uTime;
    sh.vertexShader = sh.vertexShader
      .replace('#include <common>', GLSL_ANIM + '\n#include <common>')
      .replace('#include <begin_vertex>', '#include <begin_vertex>\ntransformed = poseVertex(transformed);\n');
  };
  depth.customProgramCacheKey = () => 'peopledepth2';
  return { mat: m, depth };
}

// ---------------------------------------------------------------- instanced sets
// A set = one InstancedMesh (+ its per-instance attributes). begin() / add() / end() per frame.
export class InstSet {
  constructor(scene, geo, mat, depth, cap, cast) {
    this.cap = cap; this.n = 0;
    this.aAnim = new THREE.InstancedBufferAttribute(new Float32Array(cap * 4), 4); this.aAnim.setUsage(THREE.DynamicDrawUsage);
    this.aLook = new THREE.InstancedBufferAttribute(new Float32Array(cap * 4), 4); this.aLook.setUsage(THREE.DynamicDrawUsage);
    geo.setAttribute('aAnim', this.aAnim); geo.setAttribute('aLook', this.aLook);
    const im = new THREE.InstancedMesh(geo, mat, cap);
    im.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(cap * 3), 3); im.instanceColor.setUsage(THREE.DynamicDrawUsage);
    im.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    im.frustumCulled = false; im.count = 0; im.visible = false; im.matrixAutoUpdate = false;
    if (cast) { im.castShadow = true; im.customDepthMaterial = depth; }
    scene.add(im); this.mesh = im; this.m = im.instanceMatrix.array; this.c = im.instanceColor.array;
  }
  begin() { this.n = 0; }
  // (x, y, z, yaw, scale) + colour + anim + look
  add(x, y, z, yaw, sc, col, phase, speed, pose, amp, pants, hair, skin, flags) {
    if (this.n >= this.cap) return false;
    const i = this.n++, o = i * 16, cs = Math.cos(yaw) * sc, sn = Math.sin(yaw) * sc, m = this.m;
    m[o] = cs; m[o + 1] = 0; m[o + 2] = -sn; m[o + 3] = 0; m[o + 4] = 0; m[o + 5] = sc; m[o + 6] = 0; m[o + 7] = 0; m[o + 8] = sn; m[o + 9] = 0; m[o + 10] = cs; m[o + 11] = 0; m[o + 12] = x; m[o + 13] = y; m[o + 14] = z; m[o + 15] = 1;
    const c = this.c, q = i * 3; c[q] = col.r; c[q + 1] = col.g; c[q + 2] = col.b;
    const a = this.aAnim.array, l = this.aLook.array, k = i * 4;
    a[k] = phase; a[k + 1] = speed; a[k + 2] = pose; a[k + 3] = amp; l[k] = pants; l[k + 1] = hair; l[k + 2] = skin; l[k + 3] = flags;
    return true;
  }
  end() {
    const im = this.mesh, n = this.n; im.count = n; im.visible = n > 0;
    if (!n) return;
    im.instanceMatrix.clearUpdateRanges(); im.instanceMatrix.addUpdateRange(0, n * 16); im.instanceMatrix.needsUpdate = true;
    im.instanceColor.clearUpdateRanges(); im.instanceColor.addUpdateRange(0, n * 3); im.instanceColor.needsUpdate = true;
    this.aAnim.clearUpdateRanges(); this.aAnim.addUpdateRange(0, n * 4); this.aAnim.needsUpdate = true;
    this.aLook.clearUpdateRanges(); this.aLook.addUpdateRange(0, n * 4); this.aLook.needsUpdate = true;
  }
}

// All people meshes: near + far per shape, plus the cyclist. `draw(kind, near, ...)` picks the set.
export class PeopleRender {
  constructor(scene, capNear = 140, capFar = 260) {
    const { mat, depth } = peopleMaterials(); this.mat = mat; this.depth = depth;
    this.near = SHAPES.map(s => new InstSet(scene, figureGeom(s, 0), mat, depth, capNear, true));
    this.far = SHAPES.map(s => new InstSet(scene, figureGeom(s, 1), mat, depth, capFar, false));
    this.cycN = new InstSet(scene, cyclistGeom(0), mat, depth, 80, true);
    this.cycF = new InstSet(scene, cyclistGeom(1), mat, depth, 120, false);
    this.sets = [...this.near, ...this.far, this.cycN, this.cycF];
    this.tris = 0;
  }
  begin() { for (const s of this.sets) s.begin(); }
  end() { let t = 0; for (const s of this.sets) { s.end(); t += s.n; } this.count = t; }
  set(shape, near, cyc) { return cyc ? (near ? this.cycN : this.cycF) : (near ? this.near[shape] : this.far[shape]); }
}

export const shirtColor = (i) => lin(SHIRTS[i % SHIRTS.length]);
