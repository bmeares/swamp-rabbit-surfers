// Character kit, rider rig: the player's rigid-part skeleton (same joint names / API the modes, interact poses and the pedicab use: root.userData = { hips, torso, head,
// legL, legR, armL, armR }, model faces -z, +x rotation of a limb swings it forward) built from the shared character generator. Extra joints (kneeL/R, elbowL/R) bend
// automatically from the limb rotation, so seated / pedalling / walking poses get bent knees and elbows without any pose code changing.
// dressRider(rider, look, wear) rebuilds the body layers for a wardrobe look (build, skin, hair, face, outfit, helmet).
import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { smooth } from './character_geo.js';
import { bodyParts } from './character_body.js';
import { headParts } from './character_head.js';

// outfit id -> garment recipe (colours come from the wardrobe catalogue: shirt / pants; accent + shoe are set here)
export const OUTFIT_STYLE = {
  casual: { top: 'tee', sleeve: 'short', bottom: 'jeans', shoe: 'sneaker', shoeCol: '#f1ede2', accent: '#efe9dc', collar: 'top' },
  cycling: { top: 'jersey', sleeve: 'short', bottom: 'tights', shoe: 'sneaker', shoeCol: '#f4f2ee', accent: '#f6f3ea', extras: ['stripe'], hemAccent: true, socks: true, glove: true },
  furman: { top: 'hoodie', sleeve: 'long', bottom: 'joggers', shoe: 'sneaker', shoeCol: '#e9e6de', accent: '#e8e4d8', extras: ['hood', 'pocket'], cuff: 'top' },
  jogger: { top: 'tank', sleeve: 'none', bottom: 'shorts', shoe: 'sneaker', shoeCol: '#f5f3ee', accent: '#f6f3ea', headwear: 'headband' },
  skater: { top: 'jersey', sleeve: 'short', bottom: 'jeans', shoe: 'sneaker', shoeCol: '#3a3d44', accent: '#2a2c30', pads: true, extras: ['elbowpads'], hemAccent: true },
  sundress: { top: 'dress', sleeve: 'none', bottom: 'skirt', shoe: 'sneaker', shoeCol: '#efe4cd', accent: '#f3e6c8', extras: ['straps'] },
  hoodie: { top: 'hoodie', sleeve: 'long', bottom: 'joggers', shoe: 'sneaker', shoeCol: '#e9e6de', accent: '#e8e4d8', extras: ['hood', 'pocket'], cuff: 'top' },
  business: { top: 'suit', sleeve: 'long', bottom: 'suit', shoe: 'dress', shoeCol: '#211c1a', accent: '#b4322f', extras: ['tie'], collar: 'white', cuff: 'top' },
  flannel: { top: 'flannel', sleeve: 'long', bottom: 'jeans', shoe: 'boot', shoeCol: '#6b4a32', accent: '#5a1d18', extras: ['checks'], collar: 'accent', cuff: 'top' },
  rainshell: { top: 'shell', sleeve: 'long', bottom: 'joggers', shoe: 'boot', shoeCol: '#2f3b52', accent: '#f0d34a', extras: ['pocket'], headwear: 'rainhood', cuff: 'top' },
  volunteer: { top: 'long', sleeve: 'long', bottom: 'jeans', shoe: 'boot', shoeCol: '#6b4a32', accent: '#f28c28', extras: ['vest'], cuff: 'top', collar: 'top' },
  wintercoat: { top: 'coat', sleeve: 'long', bottom: 'jeans', shoe: 'boot', shoeCol: '#2a2622', accent: '#b03a3a', extras: ['scarf'], glove: true, cuff: 'top' },
};
const BODY_H = 0.83, UPPER = 1.06;
const ROLE_MAT = ['skin', 'top', 'bottom', 'hair', 'helmet', 'accent', 'shoe', 'blush', 'fixed'];
const flexLeg = x => 0.06 + Math.max(0, -x) * 0.9 + smooth(0.35, 1.0, x) * Math.max(0, x - 0.05) * 0.92;
const flexArm = x => Math.min(1.7, 0.12 + 0.5 * smooth(0.3, 1.1, x) * (1 - smooth(1.7, 2.5, x)) + Math.max(0, -x) * 0.25);

function group(name, x = 0, y = 0, z = 0) { const g = new THREE.Group(); g.name = name; g.position.set(x, y, z); return g; }
export function makeCharRider() {
  const root = new THREE.Group();
  const hips = group('hips', 0, 0.98); root.add(hips);
  const torso = group('torso'); hips.add(torso);
  const head = group('head', 0, 0.82); torso.add(head);
  const legL = group('legL', -0.13, 0), legR = group('legR', 0.13, 0); hips.add(legL, legR);
  const kneeL = group('kneeL', 0, -0.4), kneeR = group('kneeR', 0, -0.4); legL.add(kneeL); legR.add(kneeR);
  const armL = group('armL', -0.27, 0.53), armR = group('armR', 0.27, 0.53); torso.add(armL, armR);
  const elbowL = group('elbowL', 0, -0.29), elbowR = group('elbowR', 0, -0.29); armL.add(elbowL); armR.add(elbowR);
  const mats = {}; for (const r of ROLE_MAT) mats[r] = new THREE.MeshLambertMaterial({ vertexColors: true, color: r === 'fixed' ? 0xffffff : 0xcccccc });
  root.userData = { hips, torso, head, legL, legR, armL, armR, kneeL, kneeR, elbowL, elbowR, mats, _meshes: [] };
  const fl = (k, l) => { k.rotation.x = -flexLeg(l.rotation.x); };
  const fa = (e, a) => { e.rotation.x = flexArm(a.rotation.x); };
  root.userData.bend = () => { fl(kneeL, legL); fl(kneeR, legR); fa(elbowL, armL); fa(elbowR, armR); };
  dressRider(root, null, {});
  return root;
}

const R = new THREE.Matrix4().makeRotationY(Math.PI);
// merge (part, role) lists into meshes on the right pivot; geometry is turned to face -z and moved into pivot space
function assemble(rider, list, pv, headOff) {
  const U = rider.userData;
  for (const [par, m] of U._meshes) { par.remove(m); m.geometry.dispose(); } U._meshes = [];
  const H = pv.hipY, kneeRel = pv.kneeY - H, shRel = pv.shoulderY - H, elbowRel = -0.27 * pv.U;
  // pivot positions for this build
  U.legL.position.set(-pv.legX, 0, 0); U.legR.position.set(pv.legX, 0, 0); U.kneeL.position.y = U.kneeR.position.y = kneeRel;
  U.armL.position.set(-pv.armX, shRel, 0); U.armR.position.set(pv.armX, shRel, 0); U.elbowL.position.y = U.elbowR.position.y = elbowRel;
  U.head.position.y = headOff; U.head.userData.headY = headOff;
  const dest = {
    0: [U.hips], 7: [U.torso], 9: [U.head], 1: [U.legR], 2: [U.legL], 5: [U.kneeR], 6: [U.kneeL], 3: [U.armR], 4: [U.armL], 13: [U.elbowR], 14: [U.elbowL],
  };
  const off = { 1: [pv.legX, 0], 2: [-pv.legX, 0], 5: [pv.legX, kneeRel], 6: [-pv.legX, kneeRel], 3: [pv.armX, shRel], 4: [-pv.armX, shRel], 13: [pv.armX, shRel + elbowRel], 14: [-pv.armX, shRel + elbowRel] };
  const buckets = new Map();
  for (const p of list) {
    const g = p.geo, part = p.part, isHead = part === 9;
    if (!isHead) g.translate(0, -H, 0);
    g.applyMatrix4(R);
    const o = off[part]; if (o) g.translate(-o[0], -o[1], 0);
    const key = part + ':' + p.role; let b = buckets.get(key); if (!b) buckets.set(key, b = { part, role: p.role, geos: [] }); b.geos.push(g);
  }
  let first = null;
  for (const b of buckets.values()) {
    const geos = b.geos.map(g => { g.deleteAttribute('uv'); return g.index ? g.toNonIndexed() : g; });
    const merged = geos.length > 1 ? mergeGeometries(geos, false) : geos[0];
    const mesh = new THREE.Mesh(merged, U.mats[b.role] || U.mats.fixed); mesh.castShadow = true; mesh.frustumCulled = false;
    dest[b.part][0].add(mesh); U._meshes.push([dest[b.part][0], mesh]); if (b.part === 7 && !first) first = mesh;
  }
  if (first) first.onBeforeRender = U.bend;
}

const DEF = { build: 'male', outfit: 'casual', hair: 'crop', face: 'oval' };
const DEFC = { skin: '#BC7F55', hair: '#3F2A1D', helm: '#F2EFE8', shirt: '#5B8FB9', pants: '#34456A' };
// look: normalised wardrobe look (or null for the default); wear: { helmet } ; colours come in already resolved by wardrobe/rider.js (c = { skin, hair, helm, shirt, pants })
export function dressRider(rider, look, wear = {}, c = DEFC) {
  const U = rider.userData, lk = look || DEF, st = OUTFIT_STYLE[lk.outfit] || OUTFIT_STYLE.casual;
  const helmet = !!(wear.helmet || wear.helm), fem = lk.build === 'female';
  const key = [lk.build, lk.outfit, lk.hair, lk.face, helmet ? 1 : 0].join('|');
  const M = U.mats, set = (m, hex) => M[m].color.set(hex);
  const skin = new THREE.Color(c.skin || DEFC.skin), blush = skin.clone().lerp(new THREE.Color('#d8605c'), skin.getHSL({}).l > 0.4 ? 0.3 : 0.2);
  M.skin.color.copy(skin); M.blush.color.copy(blush); set('hair', c.hair || DEFC.hair); set('helmet', c.helm || DEFC.helm);
  set('top', c.shirt || DEFC.shirt); set('bottom', c.pants === 'skin' ? (c.skin || DEFC.skin) : (c.pants || DEFC.pants)); set('accent', st.accent); set('shoe', st.shoeCol);
  if (U._key === key) return false; U._key = key;
  const headwear = helmet ? 'helmet' : lk.hair === 'cap' ? 'cap' : st.headwear || 'none';
  const hairStyle = lk.hair === 'cap' ? 'crop' : lk.hair;
  const shape = fem ? 'female' : 'male';
  const outfit = { top: st.top, sleeve: st.sleeve, bottom: st.bottom, shoe: st.shoe, collar: st.collar, cuff: st.cuff, extras: st.extras, hemAccent: st.hemAccent, socks: st.socks, glove: st.glove, pads: st.pads };
  const B = bodyParts({ shape, H: BODY_H, U: UPPER, q: 'rider', outfit });
  const headOff = B.piv.headY - B.piv.hipY;
  const Hd = headParts({ face: lk.face, fem, lod: 0, hair: hairStyle, headwear, k: 1.02 * (fem ? 0.98 : 1) * UPPER });
  // the head group is scaled with the upper body already (k); the extras (headband over hair) need to sit above the hair
  assemble(rider, [...B.parts, ...Hd], B.piv, headOff);
  rider.userData._piv = B.piv;
  return true;
}
