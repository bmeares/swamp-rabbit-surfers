// Character kit, pedestrians: one merged, indexed geometry per body shape and level of detail (near: faces, hair styles, hands, shaped shoes; far: a few blobs) for the instanced
// people renderer (life/people.js). Vertex attributes: color (shade tone, or the fixed colour), aRole (shader colour role), aPart (skeleton part), aFeat (feature switch).
//   aFeat < 999: flag bit of aLook.w (1 bag, 2 hat, 4 long hair, 8 skirt, 16 jacket, 128 skates)   1000 + g * 100 + p: shown for p % of the people (hash of the instance phase, group g)
//   2000 + g * 100 + n * 10 + i: option i of n (group 0 = hair style, hidden with long hair)   3000 + g * 100 + p: like 1xxx but never with long hair or a skirt (beards)
import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { loft, ellipsoid, tube, place, mk, lin } from './character_geo.js';
import { bodyParts } from './character_body.js';
import { headBase, hairParts, wearParts } from './character_head.js';

const ROLE = { fixed: 0, top: 1, bottom: 2, hair: 3, skin: 4, shin: 5, forearm: 6, accent: 7, helmet: 7, blush: 8, shoe: 0 };
const HEADK = { slim: 1, average: 1, athletic: 1, sturdy: 1.02, child: 1.32, elder: 1 };
const STOOP = { elder: 0.2 };
const FEAT = { BAG: 1, HAT: 2, LONGHAIR: 4, SKIRT: 8, JACKET: 16, SKATES: 128 };

const cache = new Map();
export function figureGeom(shapeName, lod = 0, opts = {}) {
  const key = shapeName + lod + (opts.helmet ? 'h' : ''); if (cache.has(key)) return cache.get(key).clone();
  const far = lod > 0, q = far ? 'far' : 'near', P = [];
  const B = bodyParts({ shape: shapeName, H: 0.92, U: 1, q, people: true, outfit: { top: 'tee', sleeve: 'short', bottom: 'jeans', shoe: 'sneaker' } });
  const hk = HEADK[shapeName] || 1, child = shapeName === 'child', hy = B.piv.headY, sh = B.sh;
  const tag = (list, feat = 0, dy = 0) => { for (const p of list) { p.feat = feat; if (dy) p.geo.translate(0, dy, 0); } return list; };
  P.push(...B.parts);
  const ho = { lod: far ? 1 : 0, q, k: hk, face: 'oval', fem: false };
  // head + hair variants (position: the head centre)
  P.push(...tag(headBase({ ...ho, hair: 'bald' }), 0, hy));
  const hopt = { ...ho };
  if (far) P.push(...tag(hairParts('crop', 'none', hopt), 4004, hy));           // far: the crop shell shows for everyone without long hair
  else {
    P.push(...tag(hairParts('crop', 'none', hopt), 2040, hy));                   // option 0: short crop (not with long hair)
    P.push(...tag(hairParts('wave', 'none', hopt), 2041, hy));                   // option 1: side-swept quiff
    P.push(...tag(hairParts('curls', 'none', hopt), 2042, hy));                  // option 2: curls
    P.push(...tag(hairParts('bun', 'none', hopt), 2043, hy));                    // option 3: top bun
  }
  P.push(...tag(hairParts('long', 'none', hopt), FEAT.LONGHAIR, hy));
  P.push(...tag(wearParts(opts.helmet ? 'helmet' : 'cap', hopt), FEAT.HAT, hy));
  if (!far && !child) {
    P.push(...tag(headBase({ ...ho, hair: 'bald', face: 'glasses' }).filter(p => p.tag === 'glasses'), 1000 + 100 + 14, hy));
    if (shapeName !== 'slim') P.push(...tag(headBase({ ...ho, hair: 'bald', face: 'beard' }).filter(p => p.tag === 'beard'), 3000 + 200 + 20, hy));
  }
  // accessories: backpack, jacket, skirt, skates
  const zc = sh.zc, ch = sh.sw - sh.ar * 1.05, Y = B.Y;
  P.push(...tag([
    mk(place(ellipsoid(0.15 * (sh.sw / 0.235), 0.2, 0.085, { seg: far ? 5 : 7, rings: far ? 3 : 4 }), { y: Y(0.3), z: -(zc + 0.075) }), 'accent', 0, { tone: [0.7, 1.05] }),
    ...(far ? [] : [mk(place(ellipsoid(0.11 * (sh.sw / 0.235), 0.045, 0.07, { seg: 8, rings: 3 }), { y: Y(0.44), z: -(zc + 0.06) }), 'accent', 0, { tone: [0.6, 0.9] }),
      ...[-1, 1].map(s => mk(tube([[s * ch * 0.5, Y(0.5), zc * 0.7], [s * ch * 0.55, Y(0.42), zc + 0.02], [s * ch * 0.5, Y(0.22), zc * 0.85], [s * ch * 0.55, Y(0.3), -zc - 0.02]], 0.011, { seg: 4, flat: 0.5 }), 'accent', 0, { tone: [0.5, 0.8] }))])], FEAT.BAG));
  P.push(...tag([mk(loft(B.torsoSecs(-0.1, 0.5, 0.024, true), { seg: far ? 5 : 7, capTop: 0.01, caps: 2 }), 'top', 0, { tone: [0.72, 1.0] })], FEAT.JACKET));
  { const b0 = B.torsoSecs(-0.03, -0.03, 0.02, true)[0], k = B.k, hemY = 0.92 - 0.4 * k;   // the skirt starts just outside the tee hem and flares to the knee
    P.push(...tag([mk(loft([{ y: hemY, rx: b0.rx + 0.15, rz: b0.rz + 0.14 }, { y: 0.92 - 0.3 * k, rx: b0.rx + 0.1, rz: b0.rz + 0.1 }, { y: b0.y - 0.08, rx: b0.rx + 0.04, rz: b0.rz + 0.04 }, { y: b0.y + 0.03, rx: b0.rx, rz: b0.rz, cz: b0.cz }], { seg: far ? 6 : 9 }), 'bottom', 0, { tone: [0.8, 1.03] })], FEAT.SKIRT)); }
  if (!far) for (const s of [-1, 1]) {
    const x = s * B.legX, part = s < 0 ? 5 : 6, sk = [];
    sk.push(mk(place(ellipsoid(0.05, 0.02, 0.135, { seg: 6, rings: 3 }), { x, y: 0.03, z: 0.06 }), 'fixed', part, { hex: '#eeeae0', tone: [0.9, 1] }));
    for (const z of [-0.04, 0.16]) for (const t of [-1, 1]) sk.push(mk(place(ellipsoid(0.022, 0.03, 0.03, { seg: 4, rings: 2 }), { x: x + t * 0.056, y: 0.03, z }), 'fixed', part, { hex: '#f4b53a', tone: [1, 1] }));
    P.push(...tag(sk, FEAT.SKATES));
  }
  // stoop (elders): rotate the upper body about the hip
  const stoop = STOOP[shapeName];
  if (stoop) { const m = new THREE.Matrix4().makeTranslation(0, -0.92, 0).premultiply(new THREE.Matrix4().makeRotationX(stoop)).premultiply(new THREE.Matrix4().makeTranslation(0, 0.92, 0)); for (const p of P) if ([0, 3, 4, 7, 9].includes(p.part)) p.geo.applyMatrix4(m); }
  // to attributes
  const geos = P.map(p => {
    const g = p.geo, n = g.attributes.position.count, role = ROLE[p.role] ?? 0;
    if (p.role === 'shoe') { const c = g.attributes.color, b = lin('#2c2c30'); for (let i = 0; i < n; i++) { c.setXYZ(i, c.getX(i) * b[0], c.getY(i) * b[1], c.getZ(i) * b[2]); } }
    g.deleteAttribute('uv');
    g.setAttribute('aRole', new THREE.BufferAttribute(new Float32Array(n).fill(role), 1));
    g.setAttribute('aPart', new THREE.BufferAttribute(new Float32Array(n).fill(p.part === 7 ? 0 : p.part === 13 ? 3 : p.part === 14 ? 4 : p.part), 1));
    g.setAttribute('aFeat', new THREE.BufferAttribute(new Float32Array(n).fill(p.feat || 0), 1));
    return g;
  });
  const g = mergeGeometries(geos, false); g.computeBoundingSphere(); g.userData.shape = shapeName;
  cache.set(key, g); return g.clone();
}
