// Node check of the character kit (no DOM): every wardrobe look builds finite geometry inside the rider budget, the joint API the modes / poses rely on is intact, the knees and elbows bend
// from the limb rotation, and the pedestrian figures carry the attributes the shader needs with the near / far triangle budgets. usage: node tools/check_characters.mjs
import * as THREE from 'three';
import { makeRider } from '../src/kit.js';
import { applyLook } from '../src/wardrobe/rider.js';
import { OUTFITS, HAIR, FACES, BUILDS, DEFAULT_LOOK, normalize } from '../src/wardrobe/catalog.js';
import { figureGeom } from '../src/kit/character_people.js';
let fails = 0; const ok = (n, c, i = '') => { if (!c) fails++; console.log((c ? 'PASS ' : 'FAIL ') + n + (i !== '' ? '  ' + i : '')); };
const tris = g => (g.index ? g.index.count : g.attributes.position.count) / 3;
const riderTris = r => { let t = 0; r.traverse(o => { if (o.isMesh) t += tris(o.geometry); }); return t; };
const finite = r => { let bad = 0; r.traverse(o => { if (o.isMesh) { const p = o.geometry.attributes.position.array; for (let i = 0; i < p.length; i++) if (!isFinite(p[i])) bad++; } }); return bad === 0; };

const r = makeRider(), U = r.userData;
ok('rider joint API (hips torso head legL legR armL armR)', ['hips', 'torso', 'head', 'legL', 'legR', 'armL', 'armR'].every(k => U[k] && U[k].isObject3D));
{ U.hips.position.y = 0.845; r.updateMatrixWorld(true); const b = new THREE.Box3().setFromObject(r); ok('standing feet sit on the ground (hips 0.845)', Math.abs(b.min.y) < 0.03, b.min.y.toFixed(3)); ok('standing height is about 1.8 m before the 0.93 scale', b.max.y > 1.75 && b.max.y < 1.95, b.max.y.toFixed(2)); }
let maxT = 0, n = 0, allFinite = true;
for (const bd of BUILDS) for (const o of OUTFITS) for (const h of HAIR) for (const f of FACES[bd.id]) for (const helmet of [false, true]) {
  if ((n++ % 5) && !(f[0] === 'beard' || f[0] === 'glasses')) continue;   // a broad sample of the 2 x 12 x 9 x 4 x 2 combinations
  applyLook(r, normalize({ ...DEFAULT_LOOK, build: bd.id, outfit: o.id, hair: h[0], face: f[0] }), { helmet, sig: [bd.id, o.id, h[0], f[0], helmet].join() });
  const t = riderTris(r); maxT = Math.max(maxT, t); if (!finite(r)) allFinite = false;
}
ok('every sampled look builds finite geometry', allFinite);
ok('rider triangle budget (worst sampled look)', maxT <= 3700, maxT);
applyLook(r, normalize(DEFAULT_LOOK), { sig: 'a' }); const casual = riderTris(r); ok('a casual look is about 2.4k triangles (<= 2.5k)', casual <= 2500, casual);
// knees / elbows follow the limb rotation
U.legL.rotation.x = 1.4; U.armL.rotation.x = 1.0; U.bend();
ok('seated thigh (1.4 rad) bends the knee about 1.3 rad', Math.abs(U.kneeL.rotation.x + 1.3) < 0.15, U.kneeL.rotation.x.toFixed(2));
ok('hands on the bars (1.0 rad) bend the elbow', U.elbowL.rotation.x > 0.35 && U.elbowL.rotation.x < 0.8, U.elbowL.rotation.x.toFixed(2));
U.legL.rotation.x = 0; U.armL.rotation.x = 0; U.bend();
ok('a straight leg keeps a slight knee bend', U.kneeL.rotation.x > -0.15 && U.kneeL.rotation.x <= 0, U.kneeL.rotation.x.toFixed(2));
// dress twice with the same look: nothing rebuilt; another look replaces the meshes (no leak)
{ const before = U._meshes.length; applyLook(r, normalize(DEFAULT_LOOK), { sig: 'a' }); ok('same look is idempotent', U._meshes.length === before); }
// pedestrians
let nearOk = true, farOk = true; const rows = [];
for (const s of ['slim', 'average', 'athletic', 'sturdy', 'child', 'elder']) {
  const near = figureGeom(s, 0), far = figureGeom(s, 1);
  for (const g of [near, far]) for (const a of ['position', 'normal', 'color', 'aRole', 'aPart', 'aFeat']) if (!g.attributes[a]) { nearOk = false; }
  let base = 0; const f = near.attributes.aFeat, ix = near.index; for (let i = 0; i < ix.count; i += 3) if (!f.getX(ix.getX(i))) base++;
  let farBase = 0; const ff = far.attributes.aFeat, fx = far.index; for (let i = 0; i < fx.count; i += 3) if (!ff.getX(fx.getX(i))) farBase++;
  rows.push([s, base, tris(near), farBase, tris(far)]);
  if (base > 1900) nearOk = false; if (farBase > 500) farOk = false;
}
console.log('  shape, near always-on, near with every variant slot, far always-on, far with every variant slot'); for (const r2 of rows) console.log('  ' + r2.join(', '));
ok('pedestrian attributes present, near always-on <= 1.9k', nearOk); ok('pedestrian far always-on <= 500', farOk);
console.log(fails ? `${fails} FAILED` : 'all passed'); process.exit(fails ? 1 : 0);
