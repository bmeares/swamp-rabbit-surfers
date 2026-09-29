import * as THREE from 'three';
import { Heightfield } from './heightfield.js';
import { makeMaterials, U } from './materials.js';
import { Sky } from './sky.js';
import { World } from './world.js';
import { Player, MODES } from './player.js';
import { Crowd } from './crowd.js';
import { InstField } from './instfield.js';
import { setupTrees, setupProps } from './content.js';
import { Landmarks } from './landmarks.js';
import { setBase } from './models.js';
import { Input } from './input.js';
import { Bench } from './bench.js';

const q = new URLSearchParams(location.search);
const BASE = new URL(import.meta.env.BASE_URL, location.href).href;
const benchMode = q.has('bench');
const $ = id => document.getElementById(id);
const t00 = performance.now();

const canvas = $('c');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: q.get('aa') !== '0', powerPreference: 'high-performance', preserveDrawingBuffer: q.has('shot') });
const maxPR = parseFloat(q.get('pr') || '1.5');
renderer.setPixelRatio(Math.min(devicePixelRatio || 1, maxPR));
renderer.shadowMap.enabled = q.get('shadows') !== '0';
renderer.shadowMap.type = THREE.PCFShadowMap;
renderer.outputColorSpace = THREE.SRGBColorSpace;
const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(62, 1, 0.4, 1600);
function resize() { renderer.setSize(innerWidth, innerHeight, false); camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix(); }
addEventListener('resize', resize); resize();

const setLoad = (p, m) => { $('bar').firstChild.style.width = (p * 100) + '%'; if (m) $('lmsg').textContent = m; };
setLoad(0.05, 'Loading map data...');

const loader = new THREE.TextureLoader();
const loadTex = (u) => new Promise((res, rej) => loader.load(u, res, undefined, rej));
setBase(BASE);
const [meta, hf, atlasTex, aerialTex, splatTex] = await Promise.all([
  fetch(BASE + 'data/meta.json').then(r => r.json()),
  Heightfield.load(BASE + 'data/terrain.bin'),
  loadTex(BASE + 'data/atlas.png'), loadTex(BASE + 'data/aerial.jpg'), loadTex(BASE + 'data/landcover.png'),
]);
const gt = {};
for (const [k, n] of [['lawn', 'lawn'], ['forest', 'forest_floor'], ['dirt', 'dirt'], ['rock', 'rock']]) { gt[k] = await loadTex(BASE + 'data/g_' + n + '.webp'); gt[k].colorSpace = THREE.SRGBColorSpace; gt[k].wrapS = gt[k].wrapT = THREE.RepeatWrapping; gt[k].flipY = false; gt[k].anisotropy = 8; gt[k].generateMipmaps = true; gt[k].minFilter = THREE.LinearMipmapLinearFilter; }
splatTex.flipY = false; splatTex.colorSpace = THREE.NoColorSpace; splatTex.generateMipmaps = false; splatTex.minFilter = splatTex.magFilter = THREE.LinearFilter; splatTex.wrapS = splatTex.wrapT = THREE.ClampToEdgeWrapping;
for (const t of [atlasTex, aerialTex]) { t.flipY = false; t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4; t.generateMipmaps = true; t.minFilter = THREE.LinearMipmapLinearFilter; }
aerialTex.wrapS = aerialTex.wrapT = THREE.ClampToEdgeWrapping;
atlasTex.magFilter = THREE.LinearFilter;
setLoad(0.3, 'Building the neighbourhood...');

const mats = makeMaterials(atlasTex, aerialTex, splatTex, meta, gt);
const sky = new Sky(scene, renderer, U.uNight);
const nWorkers = Math.max(1, Math.min(3, (navigator.hardwareConcurrency || 4) - 2));
const field = new InstField(scene);
const treeLight = { value: new THREE.Vector3(0.9, 0.9, 0.9) };
const treeInfo = await (await fetch(BASE + 'models/impostors.json')).json();
meta.treeH = ['crepe_myrtle', 'dogwood', 'loblolly_pine', 'red_maple', 'river_birch', 'southern_magnolia', 'willow_oak'].map(s => treeInfo[s].h);
const world = new World(scene, meta, hf, mats, BASE, field, { workers: nWorkers, radius: parseFloat(q.get('radius') || '760') });
const player = new Player(scene, world);
setLoad(0.4, 'Loading models...');
await Promise.all([world.init(nWorkers), setupTrees(field, BASE, treeLight), setupProps(field), player.loadRig('bike')]);
const landmarks = new Landmarks(scene, meta, hf);
const crowd = new Crowd(scene, world, U, q.has('nocrowd') ? 0 : 320, q.has('nocrowd') ? 0 : 110);
world.onTile = (t, added) => crowd.onTile(t, added);
const input = new Input(canvas);

// start: on the SRT at Falls Park (Liberty Bridge)
const route = meta.route;
let sx = meta.start[0], sz = meta.start[1], sh = Math.atan2(route[1][0] - sx, -(route[1][1] - sz));
if (q.has('at')) { const a = q.get('at').split(',').map(Number); sx = a[0]; sz = a[1]; if (a.length > 2) sh = a[2] * Math.PI / 180; }
let camYaw = sh, camPitch = q.has('pitch') ? +q.get('pitch') * Math.PI / 180 : 0.3, armLen = 7, tgt = new THREE.Vector3();
let hour = parseFloat(q.get('hour') || (benchMode ? '12' : '10'));
const fixedHour = benchMode || q.has('hour');
world.update(sx, sz, 0);
player.place(sx, sz, sh);
if (q.has('mode')) player.setMode(q.get('mode')); else player.setMode(benchMode ? 'bike' : 'bike');
tgt.copy(player.pos);
const bench = benchMode ? new Bench(route, parseFloat(q.get('secs') || '120')) : null;
let benchResult = null;

const hud = $('hud'), modeEl = $('mode');
let showHud = true, acc = 0, nfr = 0, fpsShown = 0, msShown = 0;
addEventListener('keydown', e => { if (e.code === 'F3') { showHud = !showHud; hud.style.display = showHud ? '' : 'none'; e.preventDefault(); } });
setTimeout(() => { $('hint').style.opacity = 0; }, 14000);

let ready = false, last = performance.now(), time = 0;
const info = renderer.info;
const dirv = new THREE.Vector3(), want = new THREE.Vector3();

function nearReady() {
  const px = player.pos.x, pz = player.pos.z;
  for (let dx = -1; dx <= 1; dx++) for (let dz = -1; dz <= 1; dz++) {
    const tx = Math.floor(px / 256) + dx, tz = Math.floor(pz / 256) + dz;
    if (tx < meta.tx[0] || tx > meta.tx[1] || tz < meta.tz[0] || tz > meta.tz[1]) continue;
    if (!world.tiles.has(tx + '_' + tz)) return false;
  }
  return true;
}

function frame(now) {
  requestAnimationFrame(frame);
  const t0 = performance.now();
  const rawDt = (now - last) / 1000; last = now;
  const dt = Math.min(rawDt, 0.1);
  time += dt;
  world.update(player.pos.x, player.pos.z, ready ? 2.5 : 12);
  if (!ready) {
    setLoad(0.3 + 0.7 * Math.min(1, world.tiles.size / 9), 'Streaming tiles ' + world.tiles.size + '...');
    if (nearReady()) { ready = true; player.place(sx, sz, sh); tgt.copy(player.pos); camYaw = sh; $('load').style.opacity = 0; setTimeout(() => $('load').remove(), 700); window.__loadMs = performance.now() - t00; setTimeout(() => { crowd.loadModels().catch(e => console.warn('crowd', e)); for (const m of ['walk', 'skates', 'jetpack']) player.loadRig(m); }, 400); }
  }
  const inp = input.poll();
  if (ready) {
    if (input.edge('Tab')) player.cycleMode();
    if (input.edge('KeyN')) hour = (hour + 1) % 24;
    if (input.edge('Digit1')) player.setMode('walk'); if (input.edge('Digit2')) player.setMode('bike');
    if (input.edge('Digit3')) player.setMode('skates'); if (input.edge('Digit4')) player.setMode('jetpack');
  }
  // camera look
  camYaw += inp.lookX * 0.0055 + inp.orbit * 1.8 * dt; camPitch = THREE.MathUtils.clamp(camPitch + inp.lookY * 0.004, -0.15, 1.25);
  const freeLook = performance.now() - inp.lastLook < 1800 || inp.orbit;
  const steered = player.mode === 'bike' || player.mode === 'skates';
  if (bench && bench.state === 'run') {
    const p = bench.at(bench.d);
    const y = world.groundAt(p.x, p.z, 1e3);
    player.setPose(p.x, y, p.z, p.heading, bench.speed, dt);
    let dy = p.heading - camYaw; while (dy > Math.PI) dy -= 2 * Math.PI; while (dy < -Math.PI) dy += 2 * Math.PI;
    camYaw += dy * (1 - Math.exp(-3 * dt));
  } else if (ready && !(bench && bench.state !== 'wait' && bench.state !== 'done' && false)) {
    if (!(bench && bench.state === 'warm')) player.update(dt, inp, camYaw, time);
    if (!freeLook && (steered) && player.speed > 1) {
      let dy = player.heading - camYaw; while (dy > Math.PI) dy -= 2 * Math.PI; while (dy < -Math.PI) dy += 2 * Math.PI;
      camYaw += dy * (1 - Math.exp(-2.2 * dt));
    }
  }
  // spring-arm follow camera
  const eye = player.mode === 'jetpack' ? 1.3 : 1.55;
  tgt.x += (player.pos.x - tgt.x) * (1 - Math.exp(-14 * dt)); tgt.z += (player.pos.z - tgt.z) * (1 - Math.exp(-14 * dt));
  tgt.y += (player.pos.y + eye - tgt.y) * (1 - Math.exp(-9 * dt));
  const cp = Math.cos(camPitch), sp = Math.sin(camPitch);
  dirv.set(-Math.sin(camYaw) * cp, sp, Math.cos(camYaw) * cp);
  const maxArm = { walk: 5.5, bike: 7, skates: 6.5, jetpack: 9 }[player.mode] + player.speed * 0.06;
  let allowed = maxArm;
  for (let i = 1; i <= 10; i++) {
    const f = i / 10 * maxArm, x = tgt.x + dirv.x * f, y = tgt.y + dirv.y * f, z = tgt.z + dirv.z * f;
    if (hf.at(x, z) + 0.45 > y || world.inside(x, z, y)) { allowed = Math.max(1.6, (i - 1) / 10 * maxArm); break; }
  }
  armLen = allowed < armLen ? allowed : armLen + (allowed - armLen) * (1 - Math.exp(-3 * dt));
  camera.position.set(tgt.x + dirv.x * armLen, tgt.y + dirv.y * armLen, tgt.z + dirv.z * armLen);
  camera.lookAt(tgt.x, tgt.y + 0.25, tgt.z);
  // time of day + sky
  if (!fixedHour) hour = (hour + dt / 60) % 24;   // a day lasts 24 minutes
  const cx = Math.round(player.pos.x / 4) * 4, cz = Math.round(player.pos.z / 4) * 4;
  sky.update(hour, new THREE.Vector3(cx, player.pos.y, cz));
  sky.mesh.position.copy(camera.position);
  U.uTime.value = time;
  landmarks.update(player.pos.x, player.pos.z);
  if (ready) crowd.update(dt, player.pos.x, player.pos.z, time);
  { const sun = sky.sun, hm = sky.hemi; treeLight.value.set((hm.color.r * hm.intensity + sun.color.r * sun.intensity * 0.55) / Math.PI, (hm.color.g * hm.intensity + sun.color.g * sun.intensity * 0.55) / Math.PI, (hm.color.b * hm.intensity + sun.color.b * sun.intensity * 0.55) / Math.PI); }
  const jsMs = performance.now() - t0;
  renderer.render(scene, camera);
  const cpu = performance.now() - t0;
  // hud
  acc += rawDt; nfr++;
  if (acc > 0.5) {
    fpsShown = nfr / acc; msShown = acc / nfr * 1000; acc = 0; nfr = 0;
    if (showHud) hud.textContent = `${fpsShown.toFixed(0)} fps  ${msShown.toFixed(1)} ms  (cpu ${cpu.toFixed(1)})\n` +
      `draws ${info.render.calls}  tris ${(info.render.triangles / 1000).toFixed(0)}k  tiles ${world.tiles.size}\n` +
      `geo ${info.memory.geometries}  tex ${info.memory.textures}  ped ${crowd.stats.pedFar}+${crowd.stats.pedNear} car ${crowd.stats.cars} inst ${field.stat.drawn}/${field.stat.items}\n` +
      `x ${player.pos.x.toFixed(0)} z ${player.pos.z.toFixed(0)} y ${player.pos.y.toFixed(1)}  ${hour.toFixed(1)}h` + (bench ? `\nbench ${bench.state} ${bench.t.toFixed(0)}s` : '');
    modeEl.textContent = player.mode.toUpperCase() + '  (Tab)';
  }
  if (bench && !benchResult) {
    const r = bench.frame(rawDt, cpu, info, ready, {
      viewport: `${renderer.domElement.width}x${renderer.domElement.height}`, pixel_ratio: renderer.getPixelRatio(), shadows: renderer.shadowMap.enabled,
      tiles_built: world.stat.built, tile_build_ms_avg: +(world.stat.msSum / Math.max(1, world.stat.built)).toFixed(1), tile_build_ms_max: +world.stat.msMax.toFixed(1),
      tile_radius_m: world.radius, workers: nWorkers, ua: navigator.userAgent, gpu: gpuName(),
    }, jsMs);
    if (r) {
      benchResult = r; window.__benchResult = r;
      const out = $('benchout'); out.style.display = 'block';
      out.textContent = JSON.stringify(r, null, 2) + '\n\n(also in window.__benchResult; click to download)';
      out.style.cursor = 'pointer';
      out.onclick = () => { const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([JSON.stringify(r, null, 2)], { type: 'application/json' })); a.download = 'bench_three_' + Date.now() + '.json'; a.click(); };
      console.log('BENCH_RESULT ' + JSON.stringify(r)); if (q.get('post')) fetch(q.get('post'), { method: 'POST', body: JSON.stringify(r) }).catch(() => {});
    }
  }
}
function gpuName() {
  try { const gl = renderer.getContext(); const e = gl.getExtension('WEBGL_debug_renderer_info'); return e ? gl.getParameter(e.UNMASKED_RENDERER_WEBGL) : 'unknown'; } catch { return 'unknown'; }
}
window.__srs = { landmarks, field, renderer, scene, camera, world, player, crowd, sky, get ready() { return ready; }, setCam(y, p) { camYaw = y; camPitch = p; }, setHour(h) { hour = h; } };
requestAnimationFrame(frame);
