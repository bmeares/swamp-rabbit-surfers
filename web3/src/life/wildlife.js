// Ambient wildlife (game/world/wildlife.gd), procedural and instanced: songbirds in the tree tops (cardinal / blue jay / mockingbird), mallards on the
// Reedy, great blue herons in the shallows, gray squirrels in the parks, butterflies over the meadows, swamp rabbits on the bank grass at dawn / dusk / night,
// sliders on logs, white-tailed deer at the forest edges far from town at dawn / dusk, red foxes on the trail at night.
// Fixed pools re-targeted around the player once a second; day / night schedules; animals startle at the distances the Godot game uses.
// Indexes (trees, water triangles) are kept per tile in onTile(). `sightable()` feeds the interact module's sightings journal.
import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { U } from '../materials.js';
import { TREE_H } from '../kit.js';
import { WaterIndex } from '../interact/water.js';
import { SPECIES as JOURNAL } from '../interact/spots.js';

export const WILD_TOWN = 1500;   // m from Main St: deer and foxes stay beyond this (Godot 3000; the web map is only ~3 km across)
export const SPECIES = [
  { id: 'cardinal', name: 'Northern Cardinal', fact: 'Both the male and the female sing, and a pair will trade phrases back and forth across a yard.' },
  { id: 'blue_jay', name: 'Blue Jay', fact: 'Jays bury acorns by the thousand and forget plenty of them, which is how a lot of oaks get planted.' },
  { id: 'mockingbird', name: 'Northern Mockingbird', fact: 'A mockingbird can learn the songs of dozens of other birds and string them together for minutes.' },
  { id: 'mallard', name: 'Mallard', fact: 'Only the hen gives the loud classic quack; the green-headed drakes talk in a soft, raspy murmur.' },
  { id: 'heron', name: 'Great Blue Heron', fact: 'It can stand motionless in the shallows for minutes, then strike faster than you can blink.' },
  { id: 'squirrel', name: 'Eastern Gray Squirrel', fact: 'It buries each nut in its own spot and finds most of them again by memory and smell.' },
  { id: 'monarch', name: 'Monarch', fact: 'Monarchs passing through the Upstate in the fall are bound for the mountains of central Mexico.' },
  { id: 'swallowtail', name: 'Eastern Tiger Swallowtail', fact: "It has been South Carolina's state butterfly since 1994." },
  { id: 'swamp_rabbit', name: 'Swamp Rabbit', fact: 'The largest cottontail in North America, it swims well and takes to the water to get away.' },
  { id: 'turtle', name: 'Yellow-bellied Slider', fact: 'Sliders haul out on logs to warm up in the sun and slip into the water at the first footstep.' },
  { id: 'deer', name: 'White-tailed Deer', fact: 'When a deer bolts it flips up its tail to flash the white underside, a signal the rest of the group follows.' },
  { id: 'fox', name: 'Red Fox', fact: 'A fox hears a mouse squeak from across a field and pounces on it through the grass, nose first.' },
];
// the journal page (interact/spots.js) lists these: the interact module's four are superseded (cottontail -> swamp_rabbit)
delete JOURNAL.cottontail;
for (const s of SPECIES) JOURNAL[s.id] = { name: s.name, fact: s.fact };

// ---------------------------------------------------------------- geometry
function wp(geo, o = {}) {
  const g = geo.index ? geo.toNonIndexed() : geo; g.deleteAttribute('uv');
  g.applyMatrix4(new THREE.Matrix4().compose(new THREE.Vector3(o.x || 0, o.y || 0, o.z || 0), new THREE.Quaternion().setFromEuler(new THREE.Euler(o.rx || 0, o.ry || 0, o.rz || 0)), new THREE.Vector3(o.sx ?? 1, o.sy ?? o.sx ?? 1, o.sz ?? o.sx ?? 1)));
  const n = g.attributes.position.count, c = new Float32Array(n * 3), p = g.attributes.position, base = new THREE.Color(o.hex || '#888888'), pv = o.pivot || [0, 0, 0];
  let y0 = 1e9, y1 = -1e9; for (let i = 0; i < n; i++) { y0 = Math.min(y0, p.getY(i)); y1 = Math.max(y1, p.getY(i)); }
  for (let i = 0; i < n; i++) { const t = (p.getY(i) - y0) / Math.max(1e-3, y1 - y0), k = 0.84 + 0.2 * t; c[i * 3] = base.r * k; c[i * 3 + 1] = base.g * k; c[i * 3 + 2] = base.b * k; }
  g.setAttribute('color', new THREE.BufferAttribute(c, 3));
  g.setAttribute('aPart', new THREE.BufferAttribute(new Float32Array(n).fill(o.part || 0), 1));
  const pa = new Float32Array(n * 3); for (let i = 0; i < n; i++) { pa[i * 3] = pv[0]; pa[i * 3 + 1] = pv[1]; pa[i * 3 + 2] = pv[2]; }
  g.setAttribute('aPivot', new THREE.BufferAttribute(pa, 3));
  return g;
}
const E = (hex, x, y, z, sx, sy, sz, o = {}) => wp(new THREE.SphereGeometry(1, o.seg || 7, o.seg ? Math.max(3, o.seg - 2) : 5), { hex, x, y, z, sx, sy, sz, ...o });
const Cn = (hex, x, y, z, r, h, o = {}) => wp(new THREE.ConeGeometry(r, h, 5), { hex, x, y, z, ...o });
const Cy = (hex, x, y, z, r0, r1, h, o = {}) => wp(new THREE.CylinderGeometry(r0, r1, h, 5), { hex, x, y, z, ...o });
const wingPair = (hex, root, y, len, wid, z = 0, o = {}) => [-1, 1].map(s => E(hex, s * (root + len * 0.5), y, z, len * 0.5, 0.008, wid * 0.5, { part: 1, pivot: [s * root, y, z], ...o }));

const BIRD = (body, belly, head, beak, extra = []) => [
  E(body, 0, 0.1, 0, 0.055, 0.06, 0.1), E(belly, 0, 0.085, 0.02, 0.05, 0.045, 0.085),
  E(head, 0, 0.16, 0.075, 0.045, 0.045, 0.048, { part: 2, pivot: [0, 0.14, 0.06] }), Cn(beak, 0, 0.155, 0.125, 0.014, 0.035, { rx: Math.PI / 2, part: 2, pivot: [0, 0.14, 0.06] }),
  E(body, 0, 0.09, -0.14, 0.03, 0.008, 0.11, { rx: 0.25, part: 5, pivot: [0, 0.09, -0.1] }),
  ...wingPair(body, 0.04, 0.115, 0.17, 0.09, 0, { hex: body }),
  Cy('#5a4a3c', -0.02, 0.025, 0.01, 0.004, 0.004, 0.05), Cy('#5a4a3c', 0.02, 0.025, 0.01, 0.004, 0.004, 0.05), ...extra];
export const GEOS = {
  cardinal: () => BIRD('#c22f2c', '#c8433a', '#c22f2c', '#f0902a', [Cn('#c22f2c', 0, 0.21, 0.06, 0.02, 0.06, { rx: -0.5, part: 2, pivot: [0, 0.14, 0.06] }), E('#1a1a1a', 0, 0.155, 0.11, 0.03, 0.028, 0.02, { part: 2, pivot: [0, 0.14, 0.06] })]),
  blue_jay: () => BIRD('#4a78c2', '#e9eef2', '#4a78c2', '#1f2226', [Cn('#4a78c2', 0, 0.215, 0.05, 0.022, 0.07, { rx: -0.5, part: 2, pivot: [0, 0.14, 0.06] }), E('#1f2226', 0, 0.125, 0.06, 0.05, 0.012, 0.03), E('#f2f4f6', 0, 0.09, -0.15, 0.03, 0.01, 0.03)]),
  mockingbird: () => BIRD('#8e9298', '#dfe0dc', '#7f838a', '#2a2a2a', [E('#f2f2f2', 0, 0.12, -0.02, 0.06, 0.01, 0.03), E('#8e9298', 0, 0.09, -0.17, 0.028, 0.008, 0.08, { rx: 0.2, part: 5, pivot: [0, 0.09, -0.1] })]),
  mallard: () => [E('#8c8f93', 0, 0.09, -0.02, 0.11, 0.09, 0.24), E('#7a4a2b', 0, 0.12, 0.17, 0.09, 0.08, 0.1), E('#2b1e14', 0, 0.12, -0.24, 0.05, 0.05, 0.06), E('#f4f2ea', 0, 0.02, 0, 0.09, 0.02, 0.2),
    E('#2f7a4a', 0, 0.26, 0.24, 0.06, 0.06, 0.065, { part: 2, pivot: [0, 0.2, 0.2] }), E('#f4f2ea', 0, 0.21, 0.22, 0.062, 0.012, 0.062, { part: 2, pivot: [0, 0.2, 0.2] }), Cn('#e4b43a', 0, 0.245, 0.32, 0.026, 0.09, { rx: Math.PI / 2, part: 2, pivot: [0, 0.2, 0.2] }),
    E('#a0a4a8', 0, 0.135, -0.04, 0.1, 0.03, 0.15)],
  hen: () => [E('#8d6b45', 0, 0.09, -0.02, 0.11, 0.09, 0.24), E('#6b4d30', 0, 0.12, 0.17, 0.09, 0.08, 0.1), E('#6b4d30', 0, 0.12, -0.24, 0.05, 0.05, 0.06), E('#f0ece0', 0, 0.02, 0, 0.09, 0.02, 0.2),
    E('#8d6b45', 0, 0.26, 0.24, 0.06, 0.06, 0.065, { part: 2, pivot: [0, 0.2, 0.2] }), Cn('#d9922f', 0, 0.245, 0.32, 0.026, 0.09, { rx: Math.PI / 2, part: 2, pivot: [0, 0.2, 0.2] }), E('#5e4630', 0, 0.135, -0.04, 0.1, 0.03, 0.15)],
  heron: () => [E('#7b8fa6', 0, 1.02, 0, 0.11, 0.17, 0.34), E('#dbe2e8', 0, 0.98, 0.14, 0.08, 0.13, 0.15), Cy('#6a6f74', -0.05, 0.5, 0.02, 0.012, 0.008, 1.0), Cy('#6a6f74', 0.05, 0.5, 0.02, 0.012, 0.008, 1.0, { part: 3, pivot: [0.05, 1.0, 0.02] }),
    Cy('#8ea1b4', 0, 1.2, 0.2, 0.025, 0.03, 0.36, { rx: -0.35, part: 2, pivot: [0, 1.06, 0.14] }), E('#f2efe8', 0, 1.4, 0.3, 0.055, 0.05, 0.08, { part: 2, pivot: [0, 1.06, 0.14] }), E('#1e2226', -0.03, 1.42, 0.27, 0.014, 0.014, 0.05, { rx: -0.3, part: 2, pivot: [0, 1.06, 0.14] }),
    Cn('#e0b04a', 0, 1.4, 0.44, 0.018, 0.22, { rx: Math.PI / 2, part: 2, pivot: [0, 1.06, 0.14] }), E('#7b8fa6', 0, 0.98, -0.32, 0.04, 0.02, 0.12, { rx: 0.4 }),
    ...wingPair('#6b7d92', 0.08, 1.08, 0.78, 0.42, -0.02)],
  squirrel: () => [E('#8b8d90', 0, 0.09, 0, 0.055, 0.065, 0.12), E('#8b8d90', 0, 0.15, 0.11, 0.045, 0.045, 0.05, { part: 2, pivot: [0, 0.12, 0.08] }), E('#f0eee8', 0, 0.075, 0.03, 0.04, 0.04, 0.09),
    E('#a3a5a8', 0, 0.2, -0.13, 0.05, 0.17, 0.065, { rx: 0.3, part: 5, pivot: [0, 0.1, -0.1] }), E('#6f7174', -0.025, 0.2, 0.1, 0.012, 0.03, 0.012, { part: 2, pivot: [0, 0.12, 0.08] }), E('#6f7174', 0.025, 0.2, 0.1, 0.012, 0.03, 0.012, { part: 2, pivot: [0, 0.12, 0.08] }),
    E('#8b8d90', -0.03, 0.03, -0.06, 0.02, 0.03, 0.06), E('#8b8d90', 0.03, 0.03, -0.06, 0.02, 0.03, 0.06)],
  monarch: () => [E('#1b1a19', 0, 0.0, 0, 0.004, 0.004, 0.02), ...[-1, 1].flatMap(s => [E('#e07a1f', s * 0.02, 0, -0.003, 0.02, 0.003, 0.018, { part: 1, pivot: [s * 0.003, 0, 0] }), E('#1b1a19', s * 0.03, -0.0005, 0.0, 0.012, 0.003, 0.012, { part: 1, pivot: [s * 0.003, 0, 0] })])],
  swallowtail: () => [E('#1b1a19', 0, 0.0, 0, 0.004, 0.004, 0.022), ...[-1, 1].flatMap(s => [E('#f0d24a', s * 0.024, 0, -0.003, 0.024, 0.003, 0.02, { part: 1, pivot: [s * 0.003, 0, 0] }), E('#1b1a19', s * 0.036, -0.0005, -0.008, 0.012, 0.003, 0.012, { part: 1, pivot: [s * 0.003, 0, 0] })])],
  swamp_rabbit: () => [E('#8f7657', 0, 0.13, 0, 0.1, 0.11, 0.19), E('#8f7657', 0, 0.2, 0.18, 0.065, 0.065, 0.075, { part: 2, pivot: [0, 0.17, 0.14] }), E('#8f7657', -0.03, 0.31, 0.15, 0.018, 0.09, 0.02, { part: 2, pivot: [0, 0.17, 0.14] }), E('#8f7657', 0.03, 0.31, 0.15, 0.018, 0.09, 0.02, { part: 2, pivot: [0, 0.17, 0.14] }),
    E('#f6f3ea', 0, 0.15, -0.18, 0.04, 0.04, 0.04, { part: 5, pivot: [0, 0.15, -0.16] }), E('#6f5a42', -0.06, 0.05, -0.08, 0.03, 0.05, 0.11), E('#6f5a42', 0.06, 0.05, -0.08, 0.03, 0.05, 0.11), E('#1c1a1a', 0.035, 0.215, 0.235, 0.008, 0.008, 0.008, { part: 2, pivot: [0, 0.17, 0.14] }), E('#1c1a1a', -0.035, 0.215, 0.235, 0.008, 0.008, 0.008, { part: 2, pivot: [0, 0.17, 0.14] })],
  turtle: () => [wp(new THREE.CylinderGeometry(0.16, 0.17, 1.4, 7), { hex: '#6b4b30', x: 0, y: 0.15, z: 0, rz: Math.PI / 2, ry: 0.4 }), E('#3f5a34', 0.1, 0.32, 0.02, 0.17, 0.1, 0.21), E('#c9b84a', 0.1, 0.4, 0.02, 0.05, 0.03, 0.22), E('#4a6b3a', 0.1, 0.33, 0.24, 0.045, 0.04, 0.06, { part: 2, pivot: [0.1, 0.32, 0.18] }), E('#c9b84a', 0.1, 0.34, 0.3, 0.02, 0.02, 0.02, { part: 2, pivot: [0.1, 0.32, 0.18] })],
  doe: () => DEER(false),
  buck: () => DEER(true),
  fox: () => [E('#c9622a', 0, 0.36, 0, 0.13, 0.13, 0.36), E('#f0ece0', 0, 0.3, 0.2, 0.09, 0.09, 0.14), E('#c9622a', 0, 0.44, 0.4, 0.075, 0.07, 0.11, { part: 2, pivot: [0, 0.4, 0.3] }), Cn('#c9622a', 0, 0.42, 0.52, 0.04, 0.11, { rx: Math.PI / 2, part: 2, pivot: [0, 0.4, 0.3] }),
    Cn('#c9622a', -0.045, 0.53, 0.38, 0.03, 0.09, { part: 2, pivot: [0, 0.4, 0.3] }), Cn('#c9622a', 0.045, 0.53, 0.38, 0.03, 0.09, { part: 2, pivot: [0, 0.4, 0.3] }), E('#c9622a', 0, 0.36, -0.55, 0.09, 0.09, 0.32, { rx: -0.2, part: 5, pivot: [0, 0.38, -0.34] }), E('#f6f3ea', 0, 0.33, -0.83, 0.075, 0.075, 0.1, { rx: -0.2, part: 5, pivot: [0, 0.38, -0.34] }),
    ...[[-1, 0.2, 3], [1, 0.2, 4], [-1, -0.22, 4], [1, -0.22, 3]].map(([s, z, pt]) => Cy('#2a2422', s * 0.07, 0.17, z, 0.025, 0.02, 0.34, { part: pt, pivot: [s * 0.07, 0.34, z] }))],
};
function DEER(buck) {
  const c = '#a3754b', l = '#efe3cf';
  const L = [E(c, 0, 0.98, 0, 0.24, 0.26, 0.6), E(l, 0, 0.82, 0.05, 0.17, 0.12, 0.42), Cy(c, 0, 1.28, 0.55, 0.07, 0.1, 0.5, { rx: -0.7, part: 2, pivot: [0, 1.05, 0.5] }), E(c, 0, 1.55, 0.8, 0.085, 0.09, 0.16, { part: 2, pivot: [0, 1.05, 0.5] }), E('#2a2018', 0, 1.53, 0.96, 0.035, 0.03, 0.03, { part: 2, pivot: [0, 1.05, 0.5] }),
    Cn(c, -0.09, 1.7, 0.72, 0.045, 0.17, { rz: 0.5, part: 2, pivot: [0, 1.05, 0.5] }), Cn(c, 0.09, 1.7, 0.72, 0.045, 0.17, { rz: -0.5, part: 2, pivot: [0, 1.05, 0.5] }),
    E(l, 0, 1.05, -0.62, 0.06, 0.13, 0.06, { rx: -0.6, part: 5, pivot: [0, 1.1, -0.58] })];
  for (const [s, z, pt] of [[-1, 0.42, 3], [1, 0.42, 4], [-1, -0.42, 4], [1, -0.42, 3]]) L.push(Cy('#7a5636', s * 0.11, 0.42, z, 0.04, 0.025, 0.84, { part: pt, pivot: [s * 0.11, 0.84, z] }));
  if (buck) for (const s of [-1, 1]) L.push(Cy('#d8cdb0', s * 0.06, 1.85, 0.7, 0.012, 0.015, 0.3, { rz: s * 0.35, part: 2, pivot: [0, 1.05, 0.5] }), Cy('#d8cdb0', s * 0.1, 1.95, 0.74, 0.01, 0.012, 0.22, { rz: s * 0.25, rx: -0.4, part: 2, pivot: [0, 1.05, 0.5] }));
  return L;
}

const GLSL = `
attribute float aPart; attribute vec3 aPivot; attribute vec4 aAnim; uniform float uTime;
vec3 rotX(vec3 p, vec3 pv, float a){ float c = cos(a), s = sin(a); float y = p.y - pv.y, z = p.z - pv.z; return vec3(p.x, pv.y + y * c - z * s, pv.z + y * s + z * c); }
vec3 rotY(vec3 p, vec3 pv, float a){ float c = cos(a), s = sin(a); float x = p.x - pv.x, z = p.z - pv.z; return vec3(pv.x + x * c + z * s, p.y, pv.z - x * s + z * c); }
vec3 rotZ(vec3 p, vec3 pv, float a){ float c = cos(a), s = sin(a); float x = p.x - pv.x, y = p.y - pv.y; return vec3(pv.x + x * c - y * s, pv.y + x * s + y * c, p.z); }
// poses: 0 idle, 1 graze / peck (head down), 2 alert (head up), 3 fly / flutter, 4 walk, 5 run / bound, 6 swim
vec3 wildPose(vec3 p){
  float pose = aAnim.z, amp = aAnim.w, part = aPart;
  float ph = (uTime * aAnim.y + aAnim.x) * 6.2831853;
  float sd = aPivot.x < 0.0 ? -1.0 : 1.0;
  if (part < 0.5) {
    if (pose > 4.5 && pose < 5.5) p.y += abs(sin(ph)) * 0.3 * amp;
    return p;
  }
  if (part < 1.5) {                                   // wings
    float a = pose > 2.5 && pose < 3.5 ? 0.15 + 0.85 * sin(ph) * amp : -1.35 * step(0.001, abs(aPivot.x) - 0.004) ;
    return rotZ(p, aPivot, sd * a);
  }
  if (part < 2.5) {                                   // head / neck
    if (pose > 0.5 && pose < 1.5) { p = rotX(p, aPivot, 0.55 + 0.35 * max(0.0, sin(ph * 0.5 + aAnim.x * 20.0))); }
    else if (pose > 1.5 && pose < 2.5) { p = rotX(p, aPivot, -0.12); }
    else if (pose > 2.5 && pose < 3.5) { p = rotX(p, aPivot, -0.1); }
    else { p = rotY(p, aPivot, 0.5 * sin(uTime * 0.7 + aAnim.x * 20.0) * sin(uTime * 0.31 + aAnim.x * 7.0)); }
    if (pose > 3.5 && pose < 5.5) p = rotX(p, aPivot, 0.06 * sin(ph * 2.0));
    return p;
  }
  if (part < 4.5) {                                   // legs (3 / 4 opposite)
    float o = part < 3.5 ? 0.0 : 3.1415927;
    if (pose > 3.5 && pose < 4.5) p = rotX(p, aPivot, sin(ph + o) * 0.6 * amp);
    else if (pose > 4.5 && pose < 5.5) p = rotX(p, aPivot, sin(ph + (part < 3.5 ? 0.0 : 0.8)) * 1.0 * amp);
    return p;
  }
  return rotY(p, aPivot, 0.5 * sin(uTime * (pose > 4.5 ? 3.0 : 5.0) + aAnim.x * 9.0));   // tail
}`;

function wildMaterial() {
  const m = new THREE.MeshLambertMaterial({ vertexColors: true });
  m.onBeforeCompile = (sh) => { sh.uniforms.uTime = U.uTime; sh.vertexShader = sh.vertexShader.replace('#include <common>', GLSL + '\n#include <common>').replace('#include <begin_vertex>', '#include <begin_vertex>\ntransformed = wildPose(transformed);\n'); };
  m.customProgramCacheKey = () => 'wild';
  const depth = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking });
  depth.onBeforeCompile = (sh) => { sh.uniforms.uTime = U.uTime; sh.vertexShader = sh.vertexShader.replace('#include <common>', GLSL + '\n#include <common>').replace('#include <begin_vertex>', '#include <begin_vertex>\ntransformed = wildPose(transformed);\n'); };
  depth.customProgramCacheKey = () => 'wilddepth';
  return { mat: m, depth };
}

class WSet {
  constructor(scene, geo, mat, depth, cap, cast = true) {
    this.cap = cap; this.n = 0;
    this.aAnim = new THREE.InstancedBufferAttribute(new Float32Array(cap * 4), 4); this.aAnim.setUsage(THREE.DynamicDrawUsage); geo.setAttribute('aAnim', this.aAnim);
    const im = new THREE.InstancedMesh(geo, mat, cap); im.instanceMatrix.setUsage(THREE.DynamicDrawUsage); im.frustumCulled = false; im.count = 0; im.visible = false; im.matrixAutoUpdate = false;
    if (cast) { im.castShadow = true; im.customDepthMaterial = depth; }
    scene.add(im); this.im = im;
  }
  begin() { this.n = 0; }
  add(x, y, z, yaw, sc, phase, speed, pose, amp, pitch = 0) {
    if (this.n >= this.cap) return; const i = this.n++, m = this.im.instanceMatrix.array, o = i * 16, cy = Math.cos(yaw) * sc, sy = Math.sin(yaw) * sc, cp = Math.cos(pitch), sp = Math.sin(pitch);
    // R = Ry(yaw) * Rx(pitch), scaled
    m[o] = cy; m[o + 1] = 0; m[o + 2] = -sy; m[o + 3] = 0;
    m[o + 4] = sy * sp; m[o + 5] = sc * cp; m[o + 6] = cy * sp; m[o + 7] = 0;
    m[o + 8] = sy * cp; m[o + 9] = -sc * sp; m[o + 10] = cy * cp; m[o + 11] = 0; m[o + 12] = x; m[o + 13] = y; m[o + 14] = z; m[o + 15] = 1;
    const a = this.aAnim.array, k = i * 4; a[k] = phase; a[k + 1] = speed; a[k + 2] = pose; a[k + 3] = amp;
  }
  end() { const im = this.im, n = this.n; im.count = n; im.visible = n > 0; if (!n) return; im.instanceMatrix.clearUpdateRanges(); im.instanceMatrix.addUpdateRange(0, n * 16); im.instanceMatrix.needsUpdate = true; this.aAnim.clearUpdateRanges(); this.aAnim.addUpdateRange(0, n * 4); this.aAnim.needsUpdate = true; }
}

const POOLS = { cardinal: 8, blue_jay: 8, mockingbird: 8, drake: 5, hen: 5, heron: 3, squirrel: 6, monarch: 8, swallowtail: 8, swamp_rabbit: 4, turtle: 4, doe: 2, buck: 1, fox: 1 };
const SIGHT = { cardinal: 'cardinal', blue_jay: 'blue_jay', mockingbird: 'mockingbird', drake: 'mallard', hen: 'mallard', heron: 'heron', squirrel: 'squirrel', monarch: 'monarch', swallowtail: 'swallowtail', swamp_rabbit: 'swamp_rabbit', turtle: 'turtle', doe: 'deer', buck: 'deer', fox: 'fox' };
const sm = (a, b) => { let d = b - a; d = Math.atan2(Math.sin(d), Math.cos(d)); return d; };
const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));

export class Wildlife {
  // deps: { scene, hf, world, field, parks: [{n, b, r}] (ui/places.json entries with k = 0), mainStreet: [x, z], trailPoint(px, pz, rmin, rmax) -> [x, y, z, dx, dz] | null, solid(x, z) -> bool }
  constructor(d) {
    Object.assign(this, { scene: d.scene, hf: d.hf, world: d.world, field: d.field, parks: (d.parks || []).filter(p => p.k === 0), main: d.mainStreet || [140, -495], trailPoint: d.trailPoint || (() => null), solid: d.solid || (() => false) });
    this.water = new WaterIndex(this.hf, this.world.mats ? this.world.mats.water : null);
    this.trees = new Map(); this.cent = new Map();      // tile -> Float32Array [x, y, z, h] / water triangle centroids [x, z]
    this.rng = 424242; this.t = 0; this.retarget = 0; this.season = 'summer'; this.hour = 12; this.list = []; this.sets = {}; this.stats = { animals: 0, visible: 0, ms: 0 };
    const { mat, depth } = wildMaterial();
    for (const k of Object.keys(POOLS)) {
      const g = mergeGeometries(GEOS[k === 'drake' ? 'mallard' : k === 'hen' ? 'hen' : k](), false); g.computeBoundingSphere();
      this.sets[k] = new WSet(this.scene, g, mat, depth, POOLS[k], !(k === 'monarch' || k === 'swallowtail'));
      for (let i = 0; i < POOLS[k]; i++) this.list.push({ sp: k, state: 'off', t: 0, x: 0, y: 0, z: 0, yaw: 0, ph: Math.random(), vis: false });
    }
    this.tmp = {};
  }
  rand() { this.rng = (this.rng * 1664525 + 1013904223) >>> 0; return this.rng / 4294967296; }
  ground(x, z) { return this.hf.at(x, z); }
  // ---- tile indexes ----
  onTile(t, added) {
    const k = t.tx + '_' + t.tz;
    if (!added) { this.trees.delete(k); this.cent.delete(k); this.water.delTile(t); return; }
    const out = [];
    for (let sp = 0; sp < 7; sp++) {
      const it = this.field.kinds.get('tree' + sp)?.items.get(k); if (!it) continue;
      const m = it.mat; for (let o = 0; o + 15 < m.length; o += 16) { const h = TREE_H[sp] * m[o + 5]; if (h >= 5) out.push(m[o + 12], m[o + 13], m[o + 14], h); }
    }
    this.trees.set(k, new Float32Array(out));
    this.water.addTile(t);
    const wt = this.water.tiles.get(k);
    if (wt && wt.tris.length) { const step = Math.max(1, Math.floor(wt.tris.length / 220)), c = []; for (let i = 0; i < wt.tris.length; i += step) { const q = wt.tris[i]; if (q.slope > 0.06) continue; c.push((q.ax + q.bx + q.cx) / 3, (q.az + q.bz + q.cz) / 3); } this.cent.set(k, new Float32Array(c)); }
  }
  treesNear(x, z, r, out = []) {
    const T = 256, r2 = r * r;
    for (let tx = Math.floor((x - r) / T); tx <= Math.floor((x + r) / T); tx++) for (let tz = Math.floor((z - r) / T); tz <= Math.floor((z + r) / T); tz++) {
      const a = this.trees.get(tx + '_' + tz); if (!a) continue;
      for (let i = 0; i < a.length; i += 4) { const dx = a[i] - x, dz = a[i + 2] - z; if (dx * dx + dz * dz < r2) out.push(i, a); }
    }
    return out;   // flat pairs [index, array]
  }
  treeAt(pair, i) { const a = pair[i + 1], o = pair[i]; return [a[o], a[o + 1], a[o + 2], a[o + 3]]; }
  waterPoint(px, pz, rmin, rmax) {
    const R = rmax + 256, cand = [];
    for (const [k, c] of this.cent) { const [tx, tz] = k.split('_'); const cx = (+tx + 0.5) * 256 - px, cz = (+tz + 0.5) * 256 - pz; if (Math.hypot(cx, cz) > R) continue; for (let i = 0; i < c.length; i += 2) { const d = Math.hypot(c[i] - px, c[i + 1] - pz); if (d >= rmin && d <= rmax) cand.push(c[i], c[i + 1]); } }
    if (!cand.length) return null; const i = ((this.rand() * cand.length / 2) | 0) * 2; return [cand[i], cand[i + 1]];
  }
  inPark(x, z) {
    for (const p of this.parks) { const b = p.b; if (x < b[0] || x > b[2] || z < b[1] || z > b[3]) continue; for (const r of p.r) { let ins = false; for (let i = 0, j = r.length - 1; i < r.length; j = i++) { if ((r[i][1] > z) !== (r[j][1] > z) && x < (r[j][0] - r[i][0]) * (z - r[i][1]) / (r[j][1] - r[i][1]) + r[i][0]) ins = !ins; } if (ins) return true; } }
    return false;
  }
  parkPoint(px, pz, rmin, rmax) {
    const near = this.parks.filter(p => p.b[0] < px + rmax + 60 && p.b[2] > px - rmax - 60 && p.b[1] < pz + rmax + 60 && p.b[3] > pz - rmax - 60); if (!near.length) return null;
    for (let i = 0; i < 24; i++) { const a = this.rand() * 6.283, r = rmin + this.rand() * (rmax - rmin), x = px + Math.cos(a) * r, z = pz + Math.sin(a) * r; if (this.inPark(x, z) && this.walkable(x, z)) return [x, z]; }
    return null;
  }
  walkable(x, z) { return !this.solid(x, z) && this.water.waterAt(x, z, this.tmp).kind === 'none'; }
  townDist(x, z) { return Math.hypot(x - this.main[0], z - this.main[1]); }

  // ---- schedules ----
  dayOf(h) { return h >= 5.5 && h < 20.5; }
  wants(sp, h, season, x, z) {
    switch (sp) {
      case 'cardinal': case 'blue_jay': case 'mockingbird': return h >= 5 && h < 20 ? (h < 9 ? 1 : 0.55) : 0;
      case 'drake': case 'hen': return 1;
      case 'heron': return h >= 4.5 && h < 21 ? 1 : 0.3;
      case 'squirrel': return h >= 6.5 && h < 19.5 ? 1 : 0;
      case 'monarch': case 'swallowtail': return (season === 'spring' || season === 'summer') && h >= 8.5 && h < 19 ? 1 : 0;
      case 'swamp_rabbit': return h < 8.5 || h >= 17 ? 1 : 0;
      case 'turtle': return season !== 'winter' && h >= 10 && h < 17.5 ? 1 : 0;
      case 'doe': case 'buck': return (h >= 5 && h < 8.5) || (h >= 16.5 && h < 20.5) ? 1 : 0;
      case 'fox': return h < 5.5 || h >= 20 ? 1 : 0;
    }
    return 1;
  }
  // ---- spawning: place an 'off' animal near the player; returns true when it found a spot ----
  place(a, px, pz) {
    const sp = a.sp, T = this.tmp;
    a.vis = true; a.t = this.rand() * 4; a.ph = this.rand();
    if (sp === 'cardinal' || sp === 'blue_jay' || sp === 'mockingbird') {
      const ts = this.treesNear(px, pz, 60); if (!ts.length) return false;
      const tr = this.treeAt(ts, ((this.rand() * ts.length / 2) | 0) * 2); this.perch(a, tr); a.state = 'perch'; a.t = 3 + this.rand() * 10; return true;
    }
    if (sp === 'drake' || sp === 'hen') {
      const p = this.waterPoint(px, pz, 12, 130); if (!p) return false; const w = this.water.waterAt(p[0], p[1], T); if (w.kind !== 'water') return false;
      a.x = p[0]; a.z = p[1]; a.y = w.surface; a.yaw = this.rand() * 6.28; a.state = 'swim'; return true;
    }
    if (sp === 'heron') {
      for (let i = 0; i < 8; i++) {
        const p = this.waterPoint(px, pz, 14, 230); if (!p) return false;
        const cell = Math.floor(p[0] / 200) + ',' + Math.floor(p[1] / 200); if (this.list.some(o => o !== a && o.sp === 'heron' && o.vis && o.cell === cell)) continue;
        if (this.water.waterAt(p[0], p[1], T).kind !== 'water' || this.water.edgeDist(p[0], p[1], 5) > 3.6) continue;
        a.x = p[0]; a.z = p[1]; a.y = this.water.waterAt(p[0], p[1], T).surface; a.cell = cell; a.yaw = this.rand() * 6.28; a.state = 'stand'; a.home = [a.x, a.z]; return true;
      }
      return false;
    }
    if (sp === 'squirrel') {
      const p = this.parkPoint(px, pz, 15, 140) || null; const ts = this.treesNear(p ? p[0] : px, p ? p[1] : pz, 40); if (!ts.length) return false;
      const tr = this.treeAt(ts, ((this.rand() * ts.length / 2) | 0) * 2), an = this.rand() * 6.28, r = 2 + this.rand() * 6; const x = tr[0] + Math.cos(an) * r, z = tr[2] + Math.sin(an) * r;
      if (!this.walkable(x, z) || Math.hypot(x - px, z - pz) < 12) return false;
      a.x = x; a.z = z; a.y = this.ground(x, z); a.tree = tr; a.state = 'forage'; a.yaw = this.rand() * 6.28; a.hx = x; a.hz = z; return true;
    }
    if (sp === 'monarch' || sp === 'swallowtail') {
      const p = this.parkPoint(px, pz, 8, 70); if (!p) return false; a.cx = p[0]; a.cz = p[1]; a.x = a.cx; a.z = a.cz; a.state = 'flutter'; a.r = 1.2 + this.rand() * 2.8; a.hgt = 0.6 + this.rand() * 1.1; a.w = this.rand() * 6.28; return true;
    }
    if (sp === 'swamp_rabbit') {
      const p = this.waterPoint(px, pz, 20, 150); if (!p) return false; const an = this.rand() * 6.28, r = 6 + this.rand() * 6, x = p[0] + Math.cos(an) * r, z = p[1] + Math.sin(an) * r;
      if (!this.walkable(x, z) || Math.hypot(x - px, z - pz) < 20) return false; a.x = x; a.z = z; a.y = this.ground(x, z); a.yaw = this.rand() * 6.28; a.state = 'nibble'; a.hops = 0; return true;
    }
    if (sp === 'turtle') {
      for (let i = 0; i < 6; i++) { const p = this.waterPoint(px, pz, 12, 120); if (!p) return false; if (this.water.waterAt(p[0], p[1], T).kind !== 'water' || this.water.edgeDist(p[0], p[1], 5) > 3.2) continue; a.x = p[0]; a.z = p[1]; a.y = this.water.waterAt(p[0], p[1], T).surface - 0.06; a.yaw = this.rand() * 6.28; a.state = 'bask'; a.dive = 0; return true; }
      return false;
    }
    if (sp === 'doe' || sp === 'buck') {
      const ts = this.treesNear(px, pz, 130); if (ts.length < 12) return false;
      for (let i = 0; i < 20; i++) {
        const tr = this.treeAt(ts, ((this.rand() * ts.length / 2) | 0) * 2), an = this.rand() * 6.28, r = 9 + this.rand() * 8, x = tr[0] + Math.cos(an) * r, z = tr[2] + Math.sin(an) * r;
        if (this.townDist(x, z) < WILD_TOWN || Math.hypot(x - px, z - pz) < 45 || !this.walkable(x, z)) continue;
        let n = 0; for (let j = 0; j < ts.length; j += 2) { const q = this.treeAt(ts, j); if (Math.abs(q[0] - x) < 8 && Math.abs(q[2] - z) < 8) n++; } if (n > 1) continue;   // open ground beside the wood
        a.x = x; a.z = z; a.y = this.ground(x, z); a.yaw = this.rand() * 6.28; a.state = 'graze'; a.away = 0; return true;
      }
      return false;
    }
    if (sp === 'fox') {
      const p = this.trailPoint(px, pz, 40, 200); if (!p || this.townDist(p[0], p[2]) < WILD_TOWN) return false;
      const side = this.rand() < 0.5 ? -1 : 1; a.x = p[0] - p[4] * side * 3.6; a.z = p[2] + p[3] * side * 3.6; a.y = this.ground(a.x, a.z); a.dx = p[3]; a.dz = p[4]; a.yaw = Math.atan2(a.dx, a.dz); a.state = 'trot'; return true;
    }
    return false;
  }
  perch(a, tr) {
    const an = this.rand() * 6.28, r = tr[3] * 0.11 * this.rand();
    a.x = tr[0] + Math.cos(an) * r; a.z = tr[2] + Math.sin(an) * r; a.y = tr[1] + tr[3] * (0.62 + this.rand() * 0.25); a.yaw = this.rand() * 6.28;
  }

  update(dt, px, pz, hour = 12, season = 'summer') {
    const t0 = performance.now(); this.t += dt; this.hour = hour; this.season = season; this.lastP = [px, pz];
    this.retarget -= dt;
    if (this.retarget <= 0) { this.retarget = 1; this.refill(px, pz); }
    for (const k in this.sets) this.sets[k].begin();
    let vis = 0;
    for (const a of this.list) { if (!a.vis) continue; this.step(a, dt, px, pz); if (a.vis) vis++; }
    for (const k in this.sets) this.sets[k].end();
    this.stats.visible = vis; this.stats.ms = performance.now() - t0; this.stats.animals = this.list.length;
  }
  // once a second: hide animals that are out of range or out of season / hour, place idle ones (one placement attempt per animal per second, capped at 3)
  refill(px, pz) {
    let placed = 0;
    for (const a of this.list) {
      const w = this.wants(a.sp, this.hour, this.season);
      if (a.vis) {
        const d = Math.hypot(a.x - px, a.z - pz), lim = a.sp === 'turtle' || a.sp === 'swamp_rabbit' ? 190 : a.sp === 'squirrel' ? 180 : a.sp.startsWith('cardinal') || a.sp === 'blue_jay' || a.sp === 'mockingbird' ? 90 : a.sp === 'monarch' || a.sp === 'swallowtail' ? 100 : 260;
        if (w === 0 || d > lim || (a.state === 'gone')) { if (w === 0 || d > lim || a.gone <= this.t) a.vis = false; }
        continue;
      }
      if (w === 0 || placed >= 3 || (w < 1 && this.rand() > w)) continue;
      if (this.rand() < 0.35 && (a.sp === 'heron' || a.sp === 'doe' || a.sp === 'buck' || a.sp === 'fox')) continue;
      if (this.place(a, px, pz)) placed++; else a.vis = false;
    }
  }
  step(a, dt, px, pz) {
    const S = this.sets[a.sp], T = this.tmp, dx = a.x - px, dz = a.z - pz, d = Math.hypot(dx, dz), t = this.t;
    let y = a.y, yaw = a.yaw, pose = 0, spd = 1, amp = 1, pitch = 0, sc = 1;
    switch (a.sp) {
      case 'cardinal': case 'blue_jay': case 'mockingbird': {
        if (a.state === 'perch') {
          pose = 0; spd = 0.5; amp = 0; a.t -= dt;
          if (a.t <= 0 || d < 4) { const ts = this.treesNear(a.x, a.z, 45); if (ts.length) { let tr = this.treeAt(ts, ((this.rand() * ts.length / 2) | 0) * 2); if (d < 4) { tr = null; for (let i = 0; i < 6 && !tr; i++) { const c = this.treeAt(ts, ((this.rand() * ts.length / 2) | 0) * 2); if (Math.hypot(c[0] - px, c[2] - pz) > 22) tr = c; } } if (tr) { const q = { x: 0, y: 0, z: 0, yaw: 0 }; this.perch(q, tr); a.fx = a.x; a.fy = a.y; a.fz = a.z; a.tx = q.x; a.ty = q.y; a.tz = q.z; a.fl = 0; a.fd = Math.max(0.8, Math.hypot(q.x - a.x, q.z - a.z) / 7); a.state = 'fly'; a.yaw = Math.atan2(q.x - a.x, q.z - a.z); } else a.t = 2; } else a.t = 4; }
          y = a.y; if (a.state === 'perch') { const bob = Math.sin(t * 2.3 + a.ph * 9); yaw = a.yaw + (bob > 0.95 ? 0.4 : 0); }
        }
        if (a.state === 'fly') {
          a.fl += dt / a.fd; const u = Math.min(1, a.fl);
          a.x = a.fx + (a.tx - a.fx) * u; a.z = a.fz + (a.tz - a.fz) * u; y = a.fy + (a.ty - a.fy) * u + Math.sin(u * Math.PI) * 2.2; yaw = a.yaw; pose = 3; spd = 4.2; amp = 1; pitch = -0.3 * (1 - u * 0.5);
          if (u >= 1) { a.state = 'perch'; a.y = a.ty; a.t = 3 + this.rand() * 9; }
        }
        break;
      }
      case 'drake': case 'hen': {
        const w = this.water.waterAt(a.x, a.z, T);
        if (w.kind !== 'water') { a.vis = false; return; }
        a.t -= dt; if (a.t <= 0) { a.t = 3 + this.rand() * 6; a.turn = (this.rand() - 0.5) * 1.2; a.sp2 = this.rand() < 0.3 ? 0 : 0.25 + this.rand() * 0.25; }
        const flee = d < 6 ? 1.6 : 1, tgt = d < 6 ? Math.atan2(dx, dz) : a.yaw + (a.turn || 0) * dt * 0.6;
        a.yaw = d < 6 ? a.yaw + sm(a.yaw, tgt) * Math.min(1, dt * 3) : tgt;
        const s = ((a.sp2 ?? 0.3) * flee) + Math.hypot(w.cx, w.cz);
        const nx = a.x + Math.sin(a.yaw) * (a.sp2 ?? 0.3) * flee * dt + w.cx * dt, nz = a.z + Math.cos(a.yaw) * (a.sp2 ?? 0.3) * flee * dt + w.cz * dt;
        const nw = this.water.waterAt(nx, nz, T);
        if (nw.kind === 'water' && this.water.waterAt(nx + Math.sin(a.yaw) * 0.6, nz + Math.cos(a.yaw) * 0.6, T).kind === 'water') { a.x = nx; a.z = nz; a.y = nw.surface; } else { a.yaw += 2.2 * dt * 3; a.turn = 1; }
        y = a.y - 0.03 + Math.sin(t * 1.7 + a.ph * 9) * 0.012; yaw = a.yaw; pose = 6; spd = 0.6; amp = Math.min(1, s * 1.5); yaw = a.yaw;
        break;
      }
      case 'heron': {
        if (a.state === 'stand') {
          a.t -= dt; pose = a.t < 0.6 && a.t > 0 && a.strike ? 1 : 0; spd = 0.4; amp = 0; if (a.t <= 0) { a.t = 6 + this.rand() * 10; a.strike = this.rand() < 0.5; a.yaw += (this.rand() - 0.5) * 1.2; }
          if (d < 8) { a.state = 'fly'; a.fl = 0; a.yaw = Math.atan2(dx, dz) + (this.rand() - 0.5) * 0.6; }
        }
        if (a.state === 'fly') {
          a.fl += dt; pose = 3; spd = 1.1; amp = 1.1; a.x += Math.sin(a.yaw) * 6.5 * dt; a.z += Math.cos(a.yaw) * 6.5 * dt; y = a.y + Math.min(7, a.fl * 2.4); pitch = -0.2;
          if (a.fl > 8) { a.state = 'gone'; a.gone = this.t + 40; a.vis = false; return; }
        }
        yaw = a.yaw; break;
      }
      case 'squirrel': {
        if (a.state === 'forage') {
          a.t -= dt; if (a.t <= 0) { a.t = 1 + this.rand() * 3; const an = this.rand() * 6.28; a.gx = a.hx + Math.cos(an) * this.rand() * 5; a.gz = a.hz + Math.sin(an) * this.rand() * 5; a.mv = this.rand() < 0.6; }
          if (a.mv) { const gx = a.gx - a.x, gz = a.gz - a.z, gd = Math.hypot(gx, gz); if (gd > 0.2) { const sp = 2.4 * dt, nx = a.x + gx / gd * Math.min(sp, gd), nz = a.z + gz / gd * Math.min(sp, gd); if (this.walkable(nx, nz)) { a.x = nx; a.z = nz; } a.yaw += sm(a.yaw, Math.atan2(gx, gz)) * Math.min(1, dt * 8); pose = 4; spd = 2.4; amp = 0.8; } else a.mv = false; }
          a.y = this.ground(a.x, a.z); y = a.y + (a.mv ? Math.abs(Math.sin(t * 9 + a.ph * 9)) * 0.05 : 0);
          if (d < 7) { a.state = 'run'; a.tree = a.tree || null; if (!a.tree) { a.state = 'forage'; } }
        } else if (a.state === 'run') {
          const tx = a.tree[0] - a.x, tz = a.tree[2] - a.z, td = Math.hypot(tx, tz);
          if (td > 0.5) { a.x += tx / td * 5.5 * dt; a.z += tz / td * 5.5 * dt; a.yaw += sm(a.yaw, Math.atan2(tx, tz)) * Math.min(1, dt * 12); pose = 5; spd = 4; amp = 0.5; y = this.ground(a.x, a.z) + Math.abs(Math.sin(t * 12)) * 0.05; a.y = y; }
          else { a.state = 'climb'; a.cy = a.y; a.yaw = Math.atan2(a.x - a.tree[0], a.z - a.tree[2]) + Math.PI; }
        } else if (a.state === 'climb') {
          a.cy += 3.2 * dt; y = a.cy; a.y = y; pitch = -1.5; pose = 4; spd = 4; amp = 0.4; yaw = a.yaw; a.x = a.tree[0] + Math.sin(a.yaw + Math.PI) * 0.2; a.z = a.tree[2] + Math.cos(a.yaw + Math.PI) * 0.2;
          if (a.cy > a.tree[1] + 3.6) { a.state = 'up'; a.t = 8; }
        } else if (a.state === 'up') {
          y = a.y; pitch = -1.5; yaw = a.yaw; a.t -= dt; if (d > 16 && a.t <= 0) { a.state = 'forage'; a.x = a.tree[0] + 1.5; a.z = a.tree[2]; a.hx = a.x; a.hz = a.z; a.y = this.ground(a.x, a.z); }
        }
        if (a.state === 'forage' || a.state === 'run') yaw = a.yaw; break;
      }
      case 'monarch': case 'swallowtail': {
        a.w += dt * (0.7 + a.ph); const q = a.w;
        a.x = a.cx + Math.cos(q) * a.r + Math.sin(q * 2.7 + a.ph * 9) * 0.6; a.z = a.cz + Math.sin(q * 1.3) * a.r + Math.cos(q * 3.1) * 0.5;
        y = this.ground(a.x, a.z) + a.hgt + Math.sin(q * 3.3 + a.ph * 6) * 0.35; yaw = Math.atan2(-Math.sin(q) * a.r, Math.cos(q * 1.3) * a.r * 1.3); pose = 3; spd = 2.6; amp = 1.3; sc = 1.6;
        break;
      }
      case 'swamp_rabbit': {
        a.t -= dt;
        if (a.state === 'nibble') { pose = a.t < 0 ? 0 : 1; spd = 0.7; amp = 0; if (a.t <= 0) { a.t = 2 + this.rand() * 4; pose = 0; } if (d < 6) { a.state = 'hop'; a.hops = 3 + ((this.rand() * 3) | 0); a.yaw = Math.atan2(dx, dz) + (this.rand() - 0.5) * 0.8; a.u = 0; } y = a.y; }
        else if (a.state === 'hop') { a.u += dt * 2.4; const hopS = 3.4; if (a.u >= 1) { a.u = 0; a.hops--; if (a.hops <= 0) { a.state = 'nibble'; a.t = 3; } } const nx = a.x + Math.sin(a.yaw) * hopS * dt * 1.2, nz = a.z + Math.cos(a.yaw) * hopS * dt * 1.2; if (this.walkable(nx, nz)) { a.x = nx; a.z = nz; } else a.yaw += 1.4; a.y = this.ground(a.x, a.z); y = a.y + Math.sin(a.u * Math.PI) * 0.28; pitch = -0.45 * Math.cos(a.u * Math.PI); pose = 0; }
        yaw = a.yaw; break;
      }
      case 'turtle': {
        if (a.state === 'bask') { if (d < 5.5) { a.state = 'dive'; a.dive = 0; } y = a.y; }
        else if (a.state === 'dive') { a.dive += dt * 2; y = a.y - a.dive * 0.4; sc = Math.max(0.01, 1 - a.dive); if (a.dive >= 1) { a.state = 'under'; a.t = 25; a.vis = true; sc = 0.01; } }
        else if (a.state === 'under') { a.t -= dt; sc = 0.01; if (a.t <= 0 && d > 12) { a.state = 'bask'; } }
        yaw = a.yaw; pose = 2; amp = 0; spd = 0.3; break;
      }
      case 'doe': case 'buck': {
        const dd = d;
        if (a.state === 'graze') { pose = 1; spd = 0.3; amp = 0; a.t -= dt; if (a.t <= 0) { a.t = 6 + this.rand() * 8; a.yaw += (this.rand() - 0.5) * 2; } if (dd < 30) { a.state = 'alert'; a.t = 5; a.yaw = Math.atan2(-dx, -dz); } }
        else if (a.state === 'alert') { pose = 2; amp = 0; spd = 0.3; a.yaw += sm(a.yaw, Math.atan2(-dx, -dz)) * Math.min(1, dt * 3); a.t -= dt; if (dd < 18) { a.state = 'run'; a.away = 0; a.yaw = Math.atan2(dx, dz); } else if (dd > 50 || a.t < 0 && dd > 34) { a.state = 'graze'; a.t = 4; } }
        else if (a.state === 'run') { pose = 5; spd = 1.6; amp = 1; a.x += Math.sin(a.yaw) * 9 * dt; a.z += Math.cos(a.yaw) * 9 * dt; a.away += dt; a.y = this.ground(a.x, a.z); if (a.away > 5) { a.vis = false; return; } }
        y = a.y; yaw = a.yaw; if (a.state !== 'graze' && a.state !== 'alert' && a.state !== 'run') { pose = 4; amp = 1; }
        break;
      }
      case 'fox': {
        if (a.state === 'trot') {
          pose = 4; spd = 2; amp = 0.95; a.x += a.dx * 2.2 * dt; a.z += a.dz * 2.2 * dt; a.y = this.ground(a.x, a.z); a.yaw += sm(a.yaw, Math.atan2(a.dx, a.dz)) * Math.min(1, dt * 4);
          if (d < 15) { a.state = 'flee'; a.away = 0; a.yaw = Math.atan2(dx, dz); }
        } else { pose = 5; spd = 2.2; amp = 1; a.x += Math.sin(a.yaw) * 6.5 * dt; a.z += Math.cos(a.yaw) * 6.5 * dt; a.y = this.ground(a.x, a.z); a.away += dt; if (a.away > 3.5) { a.vis = false; return; } }
        y = a.y; yaw = a.yaw; break;
      }
    }
    if (d > 260) { a.vis = false; return; }
    S.add(a.x, y, a.z, yaw, sc, a.ph, spd, pose, amp, pitch);
  }
  // animals that can be looked at: [{species, x, y, z}] (interact/spots.js Sightings: 8 m, 25 degree cone, 1.5 s). The skittish ones (heron, deer, fox) are gone
  // long before 8 m, so within 40 m their reported position is pulled in to 7 m along the line of sight: looking straight at one for 1.5 s counts.
  sightable() {
    const out = [], P = this.lastP || [0, 0];
    for (const a of this.list) {
      if (!a.vis || a.state === 'gone' || a.state === 'under') continue;
      let x = a.x, z = a.z; const skittish = a.sp === 'heron' || a.sp === 'doe' || a.sp === 'buck' || a.sp === 'fox', d = Math.hypot(x - P[0], z - P[1]);
      if (skittish && d > 7 && d < 40) { x = P[0] + (x - P[0]) / d * 7; z = P[1] + (z - P[1]) / d * 7; }
      out.push({ species: SIGHT[a.sp], x, y: a.y + (a.sp === 'heron' ? 0.9 : a.sp === 'doe' || a.sp === 'buck' ? 0.8 : 0.1), z, state: a.state });
    }
    return out;
  }
}
