// Shared style kit: procedural, low-poly, softly shaded assets with a small curated palette. Everything is built in code (no glbs).
// Geometry carries: color (linear vertex colour), aMask (1 = tinted by the instance colour, 0 = fixed colour), aPart (limb id for animation).
import * as THREE from 'three';
import { mergeGeometries, mergeVertices } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { makeCharRider } from './kit/character_rig.js';
import { figureGeom } from './kit/character_people.js';

export const PAL = {
  grass: '#6f9c4a', grassLight: '#8db85a', grassDark: '#557f3c', mulch: '#4c6b3a', dirt: '#b39a72', paved: '#bdb8ac',
  asphalt: '#4b4f56', asphaltLight: '#5c6068', concrete: '#cfcabf', curb: '#e4dfd3', brick: '#b0604a', brickDark: '#8e4a3b',
  cream: '#efe4cb', slate: '#5d6b7a', slateLight: '#8a9aab', teal: '#3f9aa5', tealDeep: '#2e7f8c', white: '#f6f3ea',
  wood: '#a37a52', woodDark: '#6f5238', metal: '#4d545c', trunk: '#7c5e44', trunkLight: '#c9bfae', yellow: '#e9b84a', red: '#cf5548',
  glass: '#7fa6bd', tyre: '#2a2c30',
};
const _c = new THREE.Color();
export const lin = (hex) => { _c.set(hex); return [_c.r, _c.g, _c.b]; };

function hash3(x, y, z) { let h = Math.imul((x * 127.1 + y * 311.7 + z * 74.7) * 1000 | 0, 374761393); h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; }

export function paint(geo, hex, mask = 0, part = 0, grad = 0) {
  if (geo.index === null) geo = mergeVertices(geo);
  geo.deleteAttribute('uv');
  const n = geo.attributes.position.count, c = new Float32Array(n * 3), [r, g, b] = lin(hex);
  const p = geo.attributes.position;
  let y0 = 1e9, y1 = -1e9; if (grad) { for (let i = 0; i < n; i++) { y0 = Math.min(y0, p.getY(i)); y1 = Math.max(y1, p.getY(i)); } }
  for (let i = 0; i < n; i++) {
    const k = grad ? 1 - grad + grad * ((p.getY(i) - y0) / Math.max(1e-3, y1 - y0)) * 1.25 : 1;
    c[i * 3] = r * k; c[i * 3 + 1] = g * k; c[i * 3 + 2] = b * k;
  }
  geo.setAttribute('color', new THREE.BufferAttribute(c, 3));
  geo.setAttribute('aMask', new THREE.BufferAttribute(new Float32Array(n).fill(mask), 1));
  geo.setAttribute('aPart', new THREE.BufferAttribute(new Float32Array(n).fill(part), 1));
  return geo;
}
const M4 = new THREE.Matrix4(), Q = new THREE.Quaternion(), E = new THREE.Euler(), V3 = new THREE.Vector3(), S3 = new THREE.Vector3();
export function xf(geo, x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0, sx = 1, sy = sx, sz = sx) {
  E.set(rx, ry, rz); Q.setFromEuler(E); M4.compose(V3.set(x, y, z), Q, S3.set(sx, sy, sz)); geo.applyMatrix4(M4); return geo;
}
const box = (w, h, d, hex, o = {}) => xf(paint(new THREE.BoxGeometry(w, h, d), hex, o.mask || 0, o.part || 0), o.x || 0, o.y || 0, o.z || 0, o.rx || 0, o.ry || 0, o.rz || 0);
const rbox = (w, h, d, r, hex, o = {}) => xf(paint(new RoundedBoxGeometry(w, h, d, o.seg || 2, r), hex, o.mask || 0, o.part || 0, o.grad || 0), o.x || 0, o.y || 0, o.z || 0, o.rx || 0, o.ry || 0, o.rz || 0);
const cyl = (rt, rb, h, hex, o = {}) => xf(paint(new THREE.CylinderGeometry(rt, rb, h, o.seg || 8), hex, o.mask || 0, o.part || 0), o.x || 0, o.y || 0, o.z || 0, o.rx || 0, o.ry || 0, o.rz || 0);
const merge = (list) => { const g = mergeGeometries(list, false); g.computeBoundingSphere(); g.computeBoundingBox(); return g; };

// soft blob (displaced icosphere, smooth normals, vertical light gradient)
function blob(r, hex, detail, x, y, z, sx = 1, sy = 0.9, sz = 1, seed = 0, mask = 1) {
  let g = new THREE.IcosahedronGeometry(1, detail);
  const p = g.attributes.position;
  for (let i = 0; i < p.count; i++) {
    const j = 1 + (hash3(Math.round(p.getX(i) * 50) + seed, Math.round(p.getY(i) * 50), Math.round(p.getZ(i) * 50)) - 0.5) * 0.22;
    p.setXYZ(i, p.getX(i) * j, p.getY(i) * j, p.getZ(i) * j);
  }
  g.deleteAttribute('uv'); g.deleteAttribute('normal'); g = mergeVertices(g); g.computeVertexNormals();
  xf(g, x, y, z, 0, seed * 1.7, 0, r * sx, r * sy, r * sz);
  const n = g.attributes.position.count, c = new Float32Array(n * 3), [cr, cg, cb] = lin(hex), pos = g.attributes.position;
  for (let i = 0; i < n; i++) { const t = (pos.getY(i) - (y - r * sy)) / (2 * r * sy); const k = 0.72 + 0.42 * Math.min(1, Math.max(0, t)); c[i * 3] = cr * k; c[i * 3 + 1] = cg * k; c[i * 3 + 2] = cb * k; }
  g.deleteAttribute('uv');
  g.setAttribute('color', new THREE.BufferAttribute(c, 3));
  g.setAttribute('aMask', new THREE.BufferAttribute(new Float32Array(n).fill(mask), 1));
  g.setAttribute('aPart', new THREE.BufferAttribute(new Float32Array(n), 1));
  return g;
}
function cone(r, h, hex, x, y, z, seg = 9, mask = 1) {
  let g = new THREE.ConeGeometry(r, h, seg, 1, false); g.deleteAttribute('uv'); g.deleteAttribute('normal'); g = mergeVertices(g); g.computeVertexNormals();
  xf(g, x, y + h / 2, z);
  const n = g.attributes.position.count, c = new Float32Array(n * 3), [cr, cg, cb] = lin(hex), pos = g.attributes.position;
  for (let i = 0; i < n; i++) { const t = (pos.getY(i) - y) / h; const k = 0.7 + 0.45 * t; c[i * 3] = cr * k; c[i * 3 + 1] = cg * k; c[i * 3 + 2] = cb * k; }
  g.deleteAttribute('uv'); g.setAttribute('color', new THREE.BufferAttribute(c, 3));
  g.setAttribute('aMask', new THREE.BufferAttribute(new Float32Array(n).fill(mask), 1)); g.setAttribute('aPart', new THREE.BufferAttribute(new Float32Array(n), 1));
  return g;
}
const trunk = (h, r0, r1, hex, x = 0, z = 0, tilt = 0) => xf(paint(new THREE.CylinderGeometry(r1 * .75, r0 * .75, h, 6), hex), x, h / 2, z, 0, 0, tilt);

// ---------------- trees ----------------
// species index order matches the tile worker: 0 crepe_myrtle 1 dogwood 2 loblolly_pine 3 red_maple 4 river_birch 5 southern_magnolia 6 willow_oak
export const TREE_H = [6.5, 6.0, 15, 11, 12, 11, 13];
const G = { oak: '#5f8f3f', maple: '#6a9a3a', mag: '#3d6b40', pine: '#3a6440', birch: '#86ad55', pink: '#e59ab3', white: '#f4d9e2', crepe: '#d9789c' };
export function treeLods(sp) {
  const T = [], A = [], B = [];
  const bl = (list, lod) => list.forEach(([r, c, x, y, z, sx, sy, sz, s]) => {
    (lod === 0 ? T : lod === 1 ? A : B).push(blob(r, c, lod === 0 ? 1 : lod === 1 ? 1 : 0, x, y, z, sx, sy, sz, s));
  });
  const parts = {
    0: { trunk: [3.4, .28, .18, PAL.trunkLight], hi: [[1.7, G.crepe, 0, 5.0, 0, 1, .8, 1, 1], [1.4, G.oak, 1.3, 4.3, .4, 1, .8, 1, 2], [1.4, G.crepe, -1.2, 4.6, -.5, 1, .8, 1, 3], [1.1, G.crepe, .2, 6.0, -.6, 1, .8, 1, 4]] },
    1: { trunk: [2.2, .26, .16, PAL.trunk], hi: [[2.0, G.oak, 0, 3.5, 0, 1.1, .75, 1.1, 1], [1.0, G.white, .9, 4.5, .4, 1, .7, 1, 2], [1.0, G.white, -.9, 4.3, -.4, 1, .7, 1, 3], [.8, G.white, .1, 4.9, .7, 1, .7, 1, 4]] },
    3: { trunk: [4.6, .42, .24, PAL.trunk], hi: [[3.4, G.maple, 0, 7.4, 0, 1, .9, 1, 1], [2.5, G.maple, 2.3, 6.2, .8, 1, .85, 1, 2], [2.4, G.maple, -2.2, 6.4, -.9, 1, .85, 1, 3], [2.0, G.maple, .3, 9.2, .4, 1, .9, 1, 4]] },
    4: { trunk: [5.8, .3, .16, PAL.trunkLight], hi: [[2.3, G.birch, 0, 8.6, 0, 1, 1.1, 1, 1], [1.9, G.birch, 1.2, 6.5, .5, 1, 1, 1, 2], [1.8, G.birch, -1.2, 7.0, -.5, 1, 1, 1, 3]] },
    5: { trunk: [3.0, .42, .28, PAL.trunk], hi: [[3.2, G.mag, 0, 6.2, 0, 1, 1.3, 1, 1], [2.6, G.mag, .7, 3.9, .3, 1, .95, 1, 2], [2.0, G.mag, -.4, 9.0, -.2, 1, 1, 1, 3]] },
    6: { trunk: [5.2, .5, .28, PAL.trunk], hi: [[4.2, G.oak, 0, 9.4, 0, 1.05, .85, 1.05, 1], [3.1, G.oak, 3.0, 7.9, 1.0, 1, .8, 1, 2], [3.0, G.oak, -2.9, 8.1, -1.1, 1, .8, 1, 3], [2.8, G.oak, .5, 11.1, -.4, 1, .8, 1, 4], [2.4, G.oak, 0.6, 7.6, -3.2, 1, .8, 1, 5]] },
  };
  if (sp === 2) {
    const mk = (n, seg) => { const l = [trunk(5.5, .36, .2, PAL.trunk)]; for (let i = 0; i < n; i++) { const t = i / (n - 1 || 1); l.push(cone(3.0 - t * 1.9, 4.2 - t * 1.0, G.pine, 0, 3.0 + t * 8.0, 0, seg)); } return l; };
    return [merge(mk(4, 9)), merge(mk(3, 7)), merge(mk(2, 6))];
  }
  const d = parts[sp];
  const [th, r0, r1, tc] = d.trunk;
  const mk = (n, lod) => { const l = [trunk(th + 1.5, r0, r1, tc)]; d.hi.slice(0, n).forEach(([r, c, x, y, z, sx, sy, sz, s]) => l.push(blob(r, c, lod === 2 ? 0 : 1, x, y, z, sx, sy, sz, s))); return merge(l); };
  return [mk(d.hi.length, 0), mk(Math.min(d.hi.length, 2), 1), mk(1, 2)];
}
export function shrubLods() {
  const mk = (n, det) => { const l = []; [[.9, 0, .55, 0], [.7, .8, .45, .3], [.6, -.6, .4, -.4]].slice(0, n).forEach(([r, x, y, z], i) => l.push(blob(r, i ? '#4f7f3c' : '#5c8c40', det, x, y, z, 1, .8, 1, i + 1))); return merge(l); };
  return [mk(3, 1), mk(2, 0)];
}

// ---------------- street furniture ----------------
export function lampGeom() {
  return merge([cyl(.09, .13, 4.6, PAL.metal, { y: 2.3, seg: 6 }), cyl(.16, .2, .3, PAL.metal, { y: .15, seg: 6 }), box(1.0, .07, .07, PAL.metal, { x: .5, y: 4.55 }),
    rbox(.42, .16, .28, .05, '#fff2c8', { x: 1.0, y: 4.45, mask: 3 })]);
}
export function lampGeomLow() { return merge([cyl(.1, .12, 4.6, PAL.metal, { y: 2.3, seg: 4 }), box(1.0, .1, .1, PAL.metal, { x: .5, y: 4.55 })]); }
export function benchGeom() {
  return merge([box(1.7, .07, .5, PAL.wood, { y: .46 }), box(1.7, .5, .06, PAL.wood, { y: .75, z: -.22, rx: -.12 }), box(.08, .46, .5, PAL.metal, { x: -.75, y: .23 }), box(.08, .46, .5, PAL.metal, { x: .75, y: .23 })]);
}
export function planterGeom() {
  return merge([rbox(.9, .7, .9, .1, PAL.concrete, { y: .35, seg: 2 }), blob(.55, '#5c8c40', 1, 0, .95, 0, 1, .8, 1, 2, 0), blob(.28, '#e58aa8', 0, .22, 1.2, .1, 1, .8, 1, 3, 0)]);
}
export function hydrantGeom() { return merge([cyl(.15, .17, .6, PAL.red, { y: .3, seg: 7 }), cyl(.19, .19, .08, PAL.red, { y: .62, seg: 7 }), blob(.16, PAL.red, 0, 0, .74, 0, 1, .8, 1, 1, 0)]); }
export function bikeRackGeom() { const l = []; for (let i = 0; i < 3; i++) { l.push(xf(paint(new THREE.TorusGeometry(.3, .03, 5, 10, Math.PI), PAL.metal), (i - 1) * .5, .3, 0)); } return merge(l); }
export function trailSignGeom() { return merge([cyl(.05, .05, 1.8, PAL.metal, { y: .9, seg: 5 }), rbox(.9, .5, .06, .04, '#3f7f6a', { y: 1.65 }), box(.7, .06, .07, PAL.white, { y: 1.65 })]); }
export function fountainGeom() { return merge([cyl(.18, .22, .9, PAL.concrete, { y: .45, seg: 6 }), cyl(.3, .3, .1, PAL.concrete, { y: .95, seg: 8 })]); }
export function trashGeom() { return merge([cyl(.3, .27, .85, '#3f5b52', { y: .43, seg: 8 }), cyl(.32, .32, .07, PAL.metal, { y: .88, seg: 8 })]); }
export function signalGeom() {
  return merge([cyl(.1, .13, 6.0, PAL.metal, { y: 3.0, seg: 6 }), box(.08, .08, 3.2, PAL.metal, { y: 5.7, z: 1.6 }), rbox(.4, 1.1, .35, .06, '#2f3338', { y: 5.4, z: 2.6 }), rbox(.4, 1.1, .35, .06, '#2f3338', { y: 5.4, z: 1.1 }),
    cyl(.11, .11, .05, PAL.red, { y: 5.75, z: 2.6, rx: Math.PI / 2, seg: 8 }), cyl(.11, .11, .05, PAL.red, { y: 5.75, z: 1.1, rx: Math.PI / 2, seg: 8 })]);
}
export function bollardGeom() { return cyl(.12, .12, .8, PAL.metal, { y: .4, seg: 6 }); }

// ---------------- people ----------------
// pedestrians (instanced, shader skeleton) are built by kit/character_people.js; personGeom() is one near-LOD average figure for anything that wants a static person
// static festival / vendor figure in the kit material (color + aMask + aPart): the always-on parts plus the short-crop hair option, with the role colours baked (shirt = aMask 1, tinted by the instance colour)
const ROLE_HEX = { 2: '#3b4a66', 3: '#3a2a20', 4: '#c58c66', 5: '#3b4a66', 6: '#c58c66', 7: '#e8e4d8', 8: '#c58c66' };
let _person = null;
export function personGeom() {
  if (!_person) {
    const src = figureGeom('average', 0), pos = src.attributes.position, col = src.attributes.color, role = src.attributes.aRole, feat = src.attributes.aFeat, ix = src.index, keep = [];
    const use = new Uint8Array(pos.count); for (let i = 0; i < pos.count; i++) { const f = feat.getX(i); use[i] = (f === 0 || f === 2040) ? 1 : 0; }
    for (let i = 0; i < ix.count; i += 3) { const a = ix.getX(i), b = ix.getX(i + 1), c = ix.getX(i + 2); if (use[a] && use[b] && use[c]) keep.push(a, b, c); }
    const remap = new Map(), P = [], C = [], N = [], M = []; const nor = src.attributes.normal, idx = [];
    const lin3 = (h) => { const c = new THREE.Color(h); return [c.r, c.g, c.b]; };   // THREE.Color converts sRGB hex to linear, like kit lin()
    for (const v of keep) {
      let j = remap.get(v);
      if (j === undefined) {
        j = P.length / 3; remap.set(v, j); const r = role.getX(v), tone = col.getX(v), fixed = r === 0, base = fixed ? [1, 1, 1] : r === 1 ? [1, 1, 1] : lin3(ROLE_HEX[r] || '#888888');
        P.push(pos.getX(v), pos.getY(v), pos.getZ(v)); N.push(nor.getX(v), nor.getY(v), nor.getZ(v));
        C.push(fixed ? col.getX(v) : base[0] * tone, fixed ? col.getY(v) : base[1] * tone, fixed ? col.getZ(v) : base[2] * tone); M.push(r === 1 ? 1 : 0);
      }
      idx.push(j);
    }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(N, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(C, 3));
    g.setAttribute('aMask', new THREE.Float32BufferAttribute(M, 1)); g.setAttribute('aPart', new THREE.Float32BufferAttribute(new Float32Array(M.length), 1)); g.setIndex(idx); g.computeBoundingSphere(); g.computeBoundingBox(); _person = g;
  }
  return _person.clone();
}

// ---------------- vehicles ----------------
export const CAR_TYPES = [
  { l: 4.55, w: 1.82, h: .62, cabL: 2.5, cabH: .56, cabX: -.2, lift: .3, tx: .66, tz: .84 },   // sedan
  { l: 4.35, w: 1.86, h: .72, cabL: 3.0, cabH: .66, cabX: -.32, lift: .36, tx: .8, tz: .86 },   // small suv
  { l: 5.4, w: 1.95, h: .78, cabL: 2.0, cabH: .62, cabX: .55, lift: .4, tx: .7, tz: .86, bed: true },   // pickup
  { l: 5.4, w: 2.0, h: 1.6, cabL: 0, cabH: 0, cabX: 0, lift: .4, van: true },   // delivery van
];
// rounded box whose top face is scaled by (tx, tz): a cheap cabin taper
function taperBox(w, h, d, r, tx, tz, hex, o = {}) {
  const g = new RoundedBoxGeometry(w, h, d, o.seg || 2, r); const p = g.attributes.position;
  for (let i = 0; i < p.count; i++) { const t = (p.getY(i) + h / 2) / h, k = 1 + (tx - 1) * t, kz = 1 + (tz - 1) * t; p.setX(i, p.getX(i) * k); p.setZ(i, p.getZ(i) * kz); }
  g.computeVertexNormals();
  return xf(paint(g, hex, o.mask || 0), o.x || 0, o.y || 0, o.z || 0);
}
export function carGeom(t, lod = 0) {
  const c = CAR_TYPES[t], L = [];
  const low = lod >= 1;
  if (lod >= 2) {   // box-only far LOD
    const tb = (w, h, d, tx, tz, hex, o) => { const g = new THREE.BoxGeometry(w, h, d); const p = g.attributes.position; for (let i = 0; i < p.count; i++) { const u = (p.getY(i) + h / 2) / h; p.setX(i, p.getX(i) * (1 + (tx - 1) * u)); p.setZ(i, p.getZ(i) * (1 + (tz - 1) * u)); } return xf(paint(g, hex, o.mask || 0), o.x || 0, o.y || 0, o.z || 0); };
    if (c.van) { L.push(box(c.l, c.h, c.w, '#fff', { y: c.lift + c.h / 2 + .1, mask: 1 })); L.push(box(1.3, .62, c.w + .02, '#b4ccd9', { x: c.l / 2 - .8, y: c.lift + c.h * .7 + .1 })); }
    else { L.push(box(c.l, c.h, c.w, '#fff', { y: c.lift + c.h / 2, mask: 1 })); L.push(tb(c.cabL, c.cabH, c.w * .92, c.tx, c.tz, '#b4ccd9', { x: c.cabX, y: c.lift + c.h + c.cabH / 2 - .12 })); }
    for (const sx of [-1, 1]) for (const sz of [-1, 1]) L.push(box(.68, .68, .24, PAL.tyre, { x: sx * (c.l / 2 - .9), y: .34, z: sz * (c.w / 2 - .1) }));
    return merge(L);
  }
  const rbox = (w, h, d, r, hex, o = {}) => xf(paint(new RoundedBoxGeometry(w, h, d, low ? 1 : (o.seg || 2), low ? r * 0.7 : r), hex, o.mask || 0, o.part || 0, o.grad || 0), o.x || 0, o.y || 0, o.z || 0, o.rx || 0, o.ry || 0, o.rz || 0);
  const glass = '#b4ccd9';
  if (c.van) {
    L.push(rbox(c.l, c.h, c.w, .3, '#fff', { y: c.lift + c.h / 2 + .1, mask: 1, seg: 3 }));
    L.push(rbox(1.3, .62, c.w + .02, .12, glass, { x: c.l / 2 - .8, y: c.lift + c.h * .7 + .1 }));
  } else {
    L.push(rbox(c.l, c.h, c.w, .24, '#fff', { y: c.lift + c.h / 2, mask: 1, seg: 3 }));
    L.push(taperBox(c.cabL, c.cabH, c.w * .92, .16, c.tx, c.tz, glass, { x: c.cabX, y: c.lift + c.h + c.cabH / 2 - .12, seg: low ? 1 : 2 }));
    L.push(rbox(c.cabL * c.tx * .95, .07, c.w * .92 * c.tz * .95, .03, '#fff', { x: c.cabX, y: c.lift + c.h + c.cabH - .1, mask: 1 }));
    if (c.bed) L.push(rbox(1.7, .1, c.w * .94, .04, '#3a3d44', { x: -1.5, y: c.lift + c.h - .04 }));
  }
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) L.push(cyl(.34, .34, .24, PAL.tyre, { x: sx * (c.l / 2 - .9), y: .34, z: sz * (c.w / 2 - .1), rx: Math.PI / 2, seg: low ? 7 : 10 }));
  L.push(box(.06, .14, c.w * .66, '#fff4c8', { x: c.l / 2 - .01, y: c.lift + c.h * .6 }), box(.06, .12, c.w * .66, '#c23a34', { x: -c.l / 2 + .01, y: c.lift + c.h * .62 }));
  return merge(L);
}
export function busGeom() {
  const L = [rbox(11.6, 3.0, 2.5, .35, '#fff', { y: 1.85, mask: 1 }), rbox(11.0, .95, 2.52, .1, PAL.glass, { y: 2.35 }), box(11.2, .12, 2.54, '#f5f5ee', { y: 1.35 })];
  for (const x of [-3.7, 3.6]) for (const sz of [-1, 1]) L.push(cyl(.5, .5, .3, PAL.tyre, { x, y: .5, z: sz * 1.12, rx: Math.PI / 2, seg: 10 }));
  return merge(L);
}
export function trolleyGeom() {
  const L = [rbox(9.6, 2.6, 2.4, .4, '#7a2e35', { y: 1.9 }), rbox(9.4, .9, 2.42, .1, PAL.glass, { y: 2.35 }), rbox(9.9, .3, 2.6, .12, '#e8c56a', { y: 3.28 }), box(9.6, .12, 2.42, '#e8c56a', { y: 1.28 })];
  for (const x of [-3.0, 3.0]) for (const sz of [-1, 1]) L.push(cyl(.45, .45, .28, PAL.tyre, { x, y: .45, z: sz * 1.05, rx: Math.PI / 2, seg: 10 }));
  return merge(L);
}

// ---------------- rider rigs (group of pivots) ----------------
const mat = (hex, o = {}) => new THREE.MeshLambertMaterial({ color: new THREE.Color(hex), ...o });
const mesh = (geo, m) => { const o = new THREE.Mesh(geo, m); o.castShadow = true; return o; };
// the rider rig (hips / torso / head / legL / legR / armL / armR pivots + auto-bending knees and elbows) comes from the character kit: kit/character_*.js
export const makeRider = makeCharRider;
export function makeBike(e = false) {
  const g = new THREE.Group();
  const frame = mat(e ? '#2f8f8c' : '#c9503f'), dark = mat('#2a2c30'), rim = mat('#dddad0');
  const wheelGeo = new THREE.TorusGeometry(.34, .035, 6, 20), tyreMat = dark;
  const mkWheel = (z) => { const w = new THREE.Group(); w.position.set(0, .36, z); const t = mesh(wheelGeo, tyreMat); t.rotation.y = Math.PI / 2; w.add(t); const hub = mesh(new THREE.CylinderGeometry(.05, .05, .06, 8), rim); hub.rotation.z = Math.PI / 2; w.add(hub);
    for (let i = 0; i < 3; i++) { const s = mesh(new THREE.BoxGeometry(.012, .66, .012), rim); s.rotation.x = i * Math.PI / 3; w.add(s); } return w; };
  const wf = mkW(-.62), wr = mkW(.62);
  function mkW(z) { return mkWheel(z); }
  g.add(wf, wr);
  const tube = (a, b, r = .028, m = frame) => { const d = new THREE.Vector3().subVectors(b, a), c = mesh(new THREE.CylinderGeometry(r, r, d.length(), 6), m); c.position.copy(a).addScaledVector(d, .5); c.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), d.clone().normalize()); return c; };
  const bb = new THREE.Vector3(0, .32, .1), seat = new THREE.Vector3(0, .88, .3), head = new THREE.Vector3(0, .84, -.42), rh = new THREE.Vector3(0, .36, .62), fh = new THREE.Vector3(0, .36, -.62);
  g.add(tube(bb, seat), tube(bb, head), tube(seat, head), tube(seat, rh), tube(bb, rh), tube(head, fh, .024, dark));
  g.add(tube(new THREE.Vector3(-.28, .93, -.46), new THREE.Vector3(.28, .93, -.46), .02, dark));
  const sd = mesh(new THREE.BoxGeometry(.14, .05, .26), dark); sd.position.set(0, .92, .32); g.add(sd);
  if (e) { const bat = mesh(new THREE.BoxGeometry(.1, .1, .36), dark); bat.position.set(0, .56, .16); bat.rotation.x = -.5; g.add(bat); }
  const crank = new THREE.Group(); crank.position.copy(bb); g.add(crank);
  g.userData = { wf, wr, crank };
  return g;
}
export function makeSkates() { const g = new THREE.Group(); const m = mat('#3f4a5a'), w = mat('#e8b64a'); for (const x of [-.11, .11]) { const s = mesh(new THREE.BoxGeometry(.11, .1, .3), m); s.position.set(x, .12, .03); g.add(s); for (const z of [-.08, .14]) { const c = mesh(new THREE.CylinderGeometry(.04, .04, .1, 8), w); c.rotation.z = Math.PI / 2; c.position.set(x, .04, z); g.add(c); } } return g; }
export function makeJetpack() { const g = new THREE.Group(); const m = mat('#8a949e'), t = mat('#e7734f'); for (const x of [-.12, .12]) { const c = mesh(new THREE.CylinderGeometry(.09, .09, .5, 10), m); c.position.set(x, 1.2, .26); g.add(c); const cap = mesh(new THREE.ConeGeometry(.09, .12, 10), t); cap.position.set(x, .89, .26); cap.rotation.x = Math.PI; g.add(cap); } return g; }
