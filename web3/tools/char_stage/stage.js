// Dev harness for the character kit (not shipped): renders contact sheets of the rider (outfits, faces, hair, angles, poses) and a street of pedestrians, using the real kit + wardrobe code.
// ?sheet=outfits|faces|hair|bike|street|walk&angle=front|q|side|back&w=1800&h=1200
import * as THREE from 'three';
import { makeRider } from '../../src/kit.js';
import { buildRig } from '../../src/modes/vehicles.js';
import { applyLook } from '../../src/wardrobe/rider.js';
import { DEFAULT_LOOK, OUTFITS, HAIR, FACES, normalize } from '../../src/wardrobe/catalog.js';
import { PeopleRender, POSE, FLAG, SHAPES, SHAPE_HS, shirtColor } from '../../src/life/people.js';
import { U } from '../../src/materials.js';

const q = new URLSearchParams(location.search), sheet = q.get('sheet') || 'outfits', W = +(q.get('w') || 1800), H = +(q.get('h') || 1200);
const canvas = document.getElementById('c');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, preserveDrawingBuffer: true });
renderer.setPixelRatio(1); renderer.setSize(W, H, false); renderer.shadowMap.enabled = q.get('shadows') !== '0'; renderer.shadowMap.type = THREE.PCFShadowMap; renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.setScissorTest(true);
const scene = new THREE.Scene(); scene.background = new THREE.Color('#a9c4d6');
const sun = new THREE.DirectionalLight(0xffffff, 3); sun.position.set(-3, 6, -4); sun.castShadow = true; sun.shadow.mapSize.set(2048, 2048); const sc = sun.shadow.camera; sc.left = sc.bottom = -3; sc.right = sc.top = 3; sc.near = 1; sc.far = 20; sun.shadow.bias = -0.0005; sun.shadow.normalBias = 0.02;
scene.add(sun, sun.target, new THREE.HemisphereLight(0xbfd8ff, 0x6a6a50, 1.2));
const ground = new THREE.Mesh(new THREE.CircleGeometry(30, 32).rotateX(-Math.PI / 2), new THREE.MeshLambertMaterial({ color: '#7fa858' })); ground.receiveShadow = true; scene.add(ground);
const cam = new THREE.PerspectiveCamera(28, 1, 0.1, 100);
const ANG = { front: 0, q: 38, side: 90, back: 180, q2: -38 };
const cell = (i, n, cols, rows) => { const cw = Math.floor(W / cols), ch = Math.floor(H / rows), x = (i % cols) * cw, y = H - (Math.floor(i / cols) + 1) * ch; return { x, y, cw, ch }; };
function frame(c, target, dist, ang, elev = 0.05, fov = 28) {
  renderer.setViewport(c.x, c.y, c.cw, c.ch); renderer.setScissor(c.x, c.y, c.cw, c.ch);
  cam.fov = fov; cam.aspect = c.cw / c.ch; cam.updateProjectionMatrix(); const a = ang * Math.PI / 180;
  cam.position.set(target.x + Math.sin(a) * dist, target.y + dist * elev, target.z - Math.cos(a) * dist); cam.lookAt(target); renderer.render(scene, cam);
}
function pose(r, kind) {
  const u = r.userData; r.rotation.set(0, 0, 0); r.scale.setScalar(0.93); u.torso.rotation.set(0, 0, 0); u.head.rotation.set(0, 0, 0); for (const k of ['legL', 'legR', 'armL', 'armR']) u[k].rotation.set(0, 0, 0);
  u.hips.position.y = 0.845;
  if (kind === 'walk') { u.legL.rotation.x = 0.45; u.legR.rotation.x = -0.4; u.armL.rotation.x = -0.4; u.armR.rotation.x = 0.4; }
  if (kind === 'skate') { u.hips.position.y = 0.78; u.torso.rotation.x = -0.42; u.head.rotation.x = 0.3; u.legL.rotation.x = 0.5; u.legR.rotation.x = -0.2; u.armL.rotation.x = -0.4; u.armR.rotation.x = 0.4; u.legL.rotation.z = 0.06; u.legR.rotation.z = -0.06; }
  if (kind === 'run') { u.hips.position.y = 0.845; u.torso.rotation.x = -0.2; u.legL.rotation.x = 0.95; u.legR.rotation.x = -0.9; u.armL.rotation.x = -0.75 + 0.6; u.armR.rotation.x = 0.75 + 0.6; }
  if (kind === 'sit') { u.hips.position.y = 0.62; u.legL.rotation.x = u.legR.rotation.x = 1.42; u.armL.rotation.x = u.armR.rotation.x = 0.75; }
}
let loopFn = null; const render2 = (fn) => { fn(); fn(); loopFn = fn; };
let frames = 0;
const grab = () => { const gl = renderer.getContext(), w = renderer.domElement.width, h = renderer.domElement.height, buf = new Uint8Array(w * h * 4); gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, buf);
  const c2 = document.createElement('canvas'); c2.width = w; c2.height = h; const g2 = c2.getContext('2d'), img = g2.createImageData(w, h);
  for (let y = 0; y < h; y++) img.data.set(buf.subarray((h - 1 - y) * w * 4, (h - y) * w * 4), y * w * 4); g2.putImageData(img, 0, 0); return c2.toDataURL('image/png'); };
const tick = () => { if (loopFn) { loopFn(); window.__fr = ++frames; if (frames === 3) { const gl = renderer.getContext(), p = new Uint8Array(4); gl.readPixels(10, 10, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, p); window.__px2 = [...p]; window.__png = grab(); } } requestAnimationFrame(tick); }; requestAnimationFrame(tick);
const look = (o) => normalize({ ...DEFAULT_LOOK, ...o });
const angles = (q.get('angle') || 'q').split(',');

if (sheet === 'outfits') {   // every outfit, alternating builds, at the chosen angle
  const rider = makeRider(); scene.add(rider); const cols = 4, rows = 3, an = ANG[angles[0]];
  render2(() => OUTFITS.forEach((o, i) => {
    const fem = i % 2 === 1, l = look({ outfit: o.id, build: fem ? 'female' : 'male', hair: fem ? ['ponytail', 'bob', 'long', 'bun', 'curls', 'long'][i >> 1 & 5] : ['crop', 'curls', 'afro', 'crop', 'crop', 'cap'][i >> 1 & 5], face: ['oval', 'round', 'glasses', 'beard', 'freckles', 'oval'][i % 5], skin_tone: [1, 3, 5, 2, 4, 0][i % 6], hair_colour: i % 6, helmet_colour: i % 6 });
    pose(rider, 'stand'); applyLook(rider, l, {}); const c = cell(i, 12, cols, rows); frame(c, new THREE.Vector3(0, 0.86, 0), 3.9, an, 0.04, 30);
  }));
} else if (sheet === 'one') {   // one look, several angles, big
  const rider = makeRider(); scene.add(rider); const l = look({ outfit: q.get('outfit') || 'casual', build: q.get('build') || 'male', hair: q.get('hair') || 'crop', face: q.get('face') || 'oval', skin_tone: +(q.get('skin') || 3), hair_colour: +(q.get('hc') || 1), helmet_colour: +(q.get('helm') || 0) });
  const zoom = +(q.get('zoom') || 1), n = angles.length;
  render2(() => angles.forEach((a, i) => { pose(rider, q.get('pose') || 'stand'); applyLook(rider, l, { helmet: q.get('helmet') === '1' }); frame(cell(i, n, n, 1), new THREE.Vector3(0, +(q.get('cy') || (zoom > 1.5 ? 1.35 : 0.86)), 0), 3.9 / zoom, ANG[a], 0.04, 30); }));
} else if (sheet === 'faces') {   // close-ups: each face preset x build x skin
  const rider = makeRider(); scene.add(rider); const list = [];
  for (const b of ['male', 'female']) for (const f of FACES[b]) for (const s of [1, 5]) list.push([b, f[0], s]);
  const cols = 4, rows = Math.ceil(list.length / cols), an = ANG[angles[0]] ?? 0;
  render2(() => list.forEach(([b, f, s], i) => { pose(rider, 'stand'); applyLook(rider, look({ build: b, face: f, skin_tone: s, hair: b === 'male' ? 'crop' : 'bob', outfit: 'casual' }), {}); const p = rider.userData.head.getWorldPosition(new THREE.Vector3()); frame(cell(i, list.length, cols, rows), p, 1.15, an, 0.02, 24); }));
} else if (sheet === 'hair') {
  const rider = makeRider(); scene.add(rider); const cols = 6, rows = 3, list = [];
  for (const h of HAIR) list.push([h[0], 'q'], [h[0], 'back']);
  render2(() => list.forEach(([h, a], i) => { pose(rider, 'stand'); applyLook(rider, look({ hair: h, build: i % 4 < 2 ? 'female' : 'male', hair_colour: (i >> 1) % 6, skin_tone: (i >> 1) % 7, outfit: 'casual' }), {}); const p = rider.userData.head.getWorldPosition(new THREE.Vector3()); frame(cell(i, list.length, cols, rows), p.setY(p.y - 0.1), 1.9, ANG[a], 0.02, 24); }));
} else if (sheet === 'helmet') {
  const rider = makeRider(); scene.add(rider); const list = ['front', 'q', 'side', 'back'], hs = ['crop', 'ponytail', 'long', 'bun'];
  render2(() => { let i = 0; for (const h of hs) for (const a of list) { pose(rider, 'stand'); applyLook(rider, look({ hair: h, outfit: 'cycling', build: h === 'crop' ? 'male' : 'female', hair_colour: 2, helmet_colour: 2 }), { helmet: true }); const p = rider.userData.head.getWorldPosition(new THREE.Vector3()); frame(cell(i++, 16, 4, 4), p.setY(p.y - 0.1), 1.9, ANG[a], 0.02, 24); } });
} else if (sheet === 'bike') {
  const rig = buildRig('bike'); scene.add(rig.root); const list = ['front', 'q', 'side', 'back'];
  const u = rig.rider.userData; render2(() => list.forEach((a, i) => {
    applyLook(rig.rider, look({ outfit: 'cycling', hair: 'ponytail', build: 'female', helmet_colour: 2, skin_tone: 2 }), { helmet: true });
    u.hips.position.y = 1.03; u.torso.rotation.x = -0.72; u.head.rotation.x = 0.55; u.legL.rotation.x = 0.34 + 0.5 * 0.7; u.legR.rotation.x = 0.34 - 0.5 * 0.7; u.armL.rotation.x = 1.25; u.armR.rotation.x = 1.25;
    frame(cell(i, 4, 4, 1), new THREE.Vector3(0, 0.9, 0), 5.2, ANG[a], 0.05);
  }));
} else if (sheet === 'poses') {
  const rider = makeRider(); scene.add(rider); const list = ['stand', 'walk', 'run', 'sit', 'skate'], oo = (q.get('outfit') || 'flannel');
  render2(() => list.forEach((k, i) => { pose(rider, k); applyLook(rider, look({ outfit: oo, hair: q.get('hair') || 'curls', face: q.get('face') || 'beard', build: q.get('build') || 'male' }), {}); frame(cell(i, 5, 5, 1), new THREE.Vector3(0, 0.85, 0), 4.6, ANG[angles[0]], 0.06); }));
} else if (sheet === 'pone') {   // pedestrians: each shape at the given angle(s), close
  const R = new PeopleRender(scene, 60, 60), flags = +(q.get('flags') || 0), pose0 = +(q.get('pose') || 0), an = angles[0];
  const draw = () => { U.uTime.value = 1.3; R.begin(); SHAPES.forEach((_, i) => { R.set(i, true, false).add((i - 2.5) * 1.1, 0, 0, Math.PI + (ANG[an] || 0) * Math.PI / 180 * 0 , SHAPE_HS[i], shirtColor(i * 5 + 2), 0.13 + i * 0.17, 1.4, pose0, 1, i % 8, (i * 3) % 8, i % 6, flags); }); R.end(); };
  render2(() => { draw(); frame(cell(0, 1, 1, 1), new THREE.Vector3(0, 0.95, 0), 6.2 / +(q.get('zoom') || 1), ANG[an] || 0, 0.04, 30); });
} else if (sheet === 'street' || sheet === 'streetnear') {
  const R = new PeopleRender(scene, 60, 60); const near = sheet === 'streetnear';
  const N = 24; const draw = (t) => {
    U.uTime.value = t; R.begin();
    for (let i = 0; i < N; i++) {
      const row = i < 12 ? 0 : 1, col = i % 12, shape = [1, 0, 2, 3, 4, 5][i % 6], flags = [0, FLAG.LONGHAIR, FLAG.HAT | FLAG.BAG, FLAG.SHORTS | FLAG.SHORTSLEEVE, FLAG.JACKET, FLAG.LONGHAIR | FLAG.SKIRT, FLAG.BAG, FLAG.LONGHAIR | FLAG.JACKET][i % 8];
      const set = R.set(shape, !near ? row === 0 : true, false);
      set.add((col - 5.5) * 1.5, 0, row * 1.9, ((i * 0.37) % 1) * 0.6 + Math.PI * 0.85 + (row ? 0.3 : 0), SHAPE_HS[shape], shirtColor(i * 3), (i * 0.173) % 1, 1.4, i % 7 === 3 ? POSE.IDLE : POSE.WALK, i % 5 === 0 ? 0 : 1, (i * 3) % 8, (i * 5) % 8, i % 6, flags);
    }
    R.end();
  };
  render2(() => { draw(1.3); frame(cell(0, 1, 1, 1), new THREE.Vector3(0, 1.0, 1.0), near ? 10 : 15, +(q.get('a') || 12), 0.12, 30); });
}
{ const gl = renderer.getContext(); const px = new Uint8Array(4), pts = []; for (const [x, y] of [[10, 10], [300, 200], [W / 2, H / 2], [200, 500]]) { gl.readPixels(x | 0, y | 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px); pts.push([...px]); }
  window.__dbg = { px: pts, err: gl.getError(), lost: gl.isContextLost(), calls: renderer.info.render.calls, tris: renderer.info.render.triangles, gpu: (gl.getExtension('WEBGL_debug_renderer_info') ? gl.getParameter(gl.getExtension('WEBGL_debug_renderer_info').UNMASKED_RENDERER_WEBGL) : '?') }; }
window.__ready = true;
