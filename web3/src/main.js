import * as THREE from 'three';
import { Heightfield } from './heightfield.js';
import { makeMaterials, U } from './materials.js';
import { Env } from './env/index.js';   // clock, calendar, sky, seasons, weather, night lamps (env/index.js)
import { World } from './world.js';
import { Player, MODES } from './player.js';
import { Crowd } from './crowd.js';
import { InstField } from './instfield.js';
import { setupTrees, setupProps, TREE_HEIGHTS } from './content.js';
import { Landmarks } from './landmarks.js';
import { setBase } from './models.js';
import { Input } from './input.js';
import { FollowCam } from './modes/camera.js';
import { Bench } from './bench.js';
import { Traffic } from './traffic/index.js';   // road traffic, parked cars, Main St signals, Greenlink buses + trolley, Bike Taxi (traffic/index.js)
import { Events } from './events/index.js';   // events calendar, festivals (props, crowds, fireworks, lights), group rides, park cards, time trial (events/index.js)
import { Interact } from './interact/index.js';   // swim / glide / sit / hammock / spots / loop (interact/index.js)
import { createUI } from './ui/ui.js';
import { Areas } from './areas/index.js';   // areas/: KGMU airport, zoo, skyline ring, Unity Park / Paris Mountain / Furman / Travelers Rest set pieces (areas/index.js)
import { Story } from './story/index.js';   // story/: NPC dialogue, quests, restaurants, lore markers, activities, journal (story/index.js)   // title / pause / settings / HUD / touch controls / save (ui/ui.js)

const q = new URLSearchParams(location.search);
const BASE = new URL(import.meta.env.BASE_URL, location.href).href;
const benchMode = q.has('bench');
const $ = id => document.getElementById(id);
const t00 = performance.now();
const ui = createUI({ q, benchMode, BASE });

const canvas = $('c');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: q.get('aa') !== '0', powerPreference: 'high-performance', preserveDrawingBuffer: q.has('shot') });
const maxPR = parseFloat(q.get('pr') || '1.5');
renderer.setPixelRatio(Math.min(devicePixelRatio || 1, maxPR));
renderer.shadowMap.enabled = q.get('shadows') !== '0';
renderer.shadowMap.type = THREE.PCFShadowMap;
renderer.outputColorSpace = THREE.SRGBColorSpace;
const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(60, 1, 0.5, 1800);
function resize() { renderer.setSize(innerWidth, innerHeight, false); camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix(); }
addEventListener('resize', resize); resize();

const setLoad = (p, m) => { $('bar').firstChild.style.width = (p * 100) + '%'; if (m) $('lmsg').textContent = m; };
setLoad(0.05, 'Loading map data...');

const loader = new THREE.TextureLoader();
const loadTex = (u) => new Promise((res, rej) => loader.load(u, res, undefined, rej));
setBase(BASE);
const [meta, hf, splatTex] = await Promise.all([
  fetch(BASE + 'data/meta.json').then(r => r.json()),
  Heightfield.load(BASE + 'data/terrain.bin'),
  loadTex(BASE + 'data/landcover.png'),
]);
splatTex.flipY = false; splatTex.colorSpace = THREE.NoColorSpace; splatTex.generateMipmaps = false; splatTex.minFilter = splatTex.magFilter = THREE.LinearFilter; splatTex.wrapS = splatTex.wrapT = THREE.ClampToEdgeWrapping;
setLoad(0.3, 'Building the neighbourhood...');

const mats = makeMaterials(splatTex, meta);
const nWorkers = Math.max(1, Math.min(3, (navigator.hardwareConcurrency || 4) - 2));
const field = new InstField(scene);
meta.treeH = TREE_HEIGHTS;
const world = new World(scene, meta, hf, mats, BASE, field, { workers: nWorkers, radius: parseFloat(q.get('radius') || '760') });
const player = new Player(scene, world);
setLoad(0.4, 'Loading models...');
setupTrees(field); setupProps(field);
await Promise.all([world.init(nWorkers), player.loadRig('bike')]);
const landmarks = new Landmarks(scene, meta, hf);
const useTraffic = !q.has('notraffic');   // traffic/ supersedes the crowd's ambient cars
const crowd = new Crowd(scene, world, U, q.has('nocrowd') ? 0 : 320, q.has('nocrowd') || useTraffic ? 0 : 110, { hf, meta, field, BASE });   // crowd.js: people, dogs, wildlife (life/), ambient cars
world.onTile = (t, added) => crowd.onTile(t, added);
const input = new Input(canvas);

// start: on the SRT at Falls Park (Liberty Bridge)
const route = meta.route;
let sx = meta.start[0], sz = meta.start[1], sh = Math.atan2(route[1][0] - sx, -(route[1][1] - sz));
if (q.has('at')) { const a = q.get('at').split(',').map(Number); sx = a[0]; sz = a[1]; if (a.length > 2) sh = a[2] * Math.PI / 180; }
const fcam = new FollowCam();   // modes/camera.js: player.gd _follow_cam (per-mode distance, pitch 12 deg, FOV 65, spring arm)
if (q.has('pitch')) fcam.pitch = +q.get('pitch') * Math.PI / 180;
if (q.has('camoff')) fcam.yaw = +q.get('camoff') * Math.PI / 180;
camera.fov = fcam.fov; camera.updateProjectionMatrix();
const camEnv = { ground: (x, z) => hf.at(x, z), blocked: (x, y, z) => world.inside(x, z, y) };
let hour = parseFloat(q.get('hour') || (benchMode ? '12' : '10'));
const fixedHour = benchMode || q.has('hour');
const env = new Env({ scene, renderer, camera, field, ui, save: ui.save, getHour: () => hour, setHour: (h) => { hour = h; }, q, benchMode });   // env/: owns the day / season / weather
const sky = env.sky;
const ix = new Interact({ scene, camera, renderer, world, hf, field, meta, player, input, canvas, save: ui.save, enabled: !benchMode && !q.has('nointeract'), getHour: () => hour, playing: () => ui.playing, nowildlife: !q.has('nocrowd') });   // wildlife: life/wildlife.js (crowd.wild) feeds the sightings journal
if (ix.enabled && !q.has('nocrowd')) ix.wildlife = { update() {}, sightable: () => (crowd.wild ? crowd.wild.sightable() : []) };
const bell0 = player.onBell; player.onBell = () => { if (bell0) bell0(); crowd.bell(player.pos.x, player.pos.z, player.heading); };   // life/: pedestrians step aside for the bell
const traffic = new Traffic({ scene, world, hf, meta, player, input, save: ui.save, ui, BASE, env, event: q.get('event'), enabled: useTraffic, noCars: q.has('nocars'), getHour: () => hour, playing: () => ui.playing, busy: () => ix.busy, ixWantsF: () => ix.wantsF });
traffic.load().catch(e => console.warn('traffic', e));
const events = new Events({ scene, world, hf, meta, player, crowd, traffic, input, env, save: ui.save, ui, camera, renderer, BASE, event: q.get('event'), ride: q.get('ride'), enabled: !q.has('noevents'), getHour: () => hour, playing: () => ui.playing, busy: () => ix.busy, ixWantsF: () => ix.wantsF });   // events/
events.load().catch(e => console.warn('events', e));
const story = new Story({ scene, camera, world, hf, meta, player, input, crowd, ix, traffic, save: ui.save, ui, env, getHour: () => hour, BASE, enabled: (!benchMode || q.has('story')) && !q.has('nostory') });   // ?bench=1&story=1 keeps it on for the perf run   // story/: the F key for residents / menus / plaques (before ix.update), ix.ext shows its prompt
ix.ext = story; story.load().catch(e => console.warn('story', e));
const areas = new Areas({ scene, world, hf, meta, BASE, env, player, ui, camera, crowd, save: ui.save, q }); areas.load().catch(e => console.warn('areas', e)); player.areas = areas; player.onTeleport = (x, z, hd) => { if (ui.ctx && ui.ctx.teleport) ui.ctx.teleport(x, z, hd); };   // areas/: special areas by real coordinates, built lazily by distance
world.onTile = (t, added) => { crowd.onTile(t, added); ix.onTile(t, added); traffic.onTile(t, added); areas.onTile(t, added); };
world.update(sx, sz, 0);
player.place(sx, sz, sh);
if (q.has('mode')) player.setMode(q.get('mode')); else player.setMode(benchMode ? 'ebike' : 'bike');   // bench route speed 24.3 m/s = ebike sprint
crowd.obst = player.obst;
if (q.has('alt')) { player.pos.y += +q.get('alt'); player.altTarget = player.pos.y; }
fcam.snap();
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

ui.attach({ player, world, hf, meta, camera, renderer, scene, input, canvas,
  getHour: () => hour, setHour: (h) => { hour = h; },
  camYaw: () => Math.atan2(fcam.pivot[0] - fcam.pos[0], -(fcam.pivot[2] - fcam.pos[2])), fov: () => fcam.fov,
  // move the rider (Continue / title): streams the ring first when far, the loading veil covers it (returns true when it must wait)
  teleport(x, z, hd) {
    const far = Math.hypot(x - player.pos.x, z - player.pos.z) > 250;
    sx = x; sz = z; if (hd != null) sh = hd;
    world.update(x, z, 12); player.place(x, z, sh); fcam.snap(); fcam.heading = sh;
    if (far && !nearReady()) ready = false;
    return !ready;
  } });

function frame(now) {
  requestAnimationFrame(frame);
  const t0 = performance.now();
  const rawDt = (now - last) / 1000; last = now;
  const dt = ui.paused ? 0 : Math.min(rawDt, 0.1);   // pause / map: the world stands still
  time += dt;
  world.update(player.pos.x, player.pos.z, ready ? 2.5 : 12);
  if (!ready) {
    setLoad(0.3 + 0.7 * Math.min(1, world.tiles.size / 9), 'Streaming tiles ' + world.tiles.size + '...');
    if (nearReady()) { ready = true; player.place(sx, sz, sh); fcam.snap(); fcam.heading = sh; ui.onReady(); if (!window.__loadMs) window.__loadMs = performance.now() - t00; if (!window.__kicked) window.__kicked = setTimeout(() => { crowd.loadModels().catch(e => console.warn('crowd', e)); for (const m of ['walk', 'skates', 'jetpack']) player.loadRig(m); }, 400); }
  }
  const inp = input.poll();
  let ixr = ix.neutral();
  if (!ui.playing) { input.edges.clear(); ui.mute(inp); }   // menus / title own the keyboard and touch
  if (ready) {
    if (input.edge('KeyN')) env.advance(1);
  }
  // camera: look input + the game's follow camera
  const look = [inp.lookX * 0.0055, inp.lookY * 0.004];
  if (bench && bench.state === 'run') {
    const p = bench.at(bench.d);
    const y = world.groundAt(p.x, p.z, 1e3);
    player.setPose(p.x, y, p.z, p.heading, bench.speed, dt);
    if (story.ready) story.update(dt, inp);   // ?bench=1&story=1: the story layer's per-frame cost on the bench route
  } else if (ready && ui.playing) {
    if (story.ready) story.update(dt, inp);
    ixr = ix.update(dt, inp, { yaw: Math.atan2(fcam.pivot[0] - fcam.pos[0], -(fcam.pivot[2] - fcam.pos[2])) });
    if (!(bench && bench.state === 'warm') && !ixr.drive && !traffic.drive) player.update(dt, inp);
  }
  if (!ui.paused && ui.state !== 'title') fcam.update(dt, player.sim, look, camEnv, player.mode === 'plane' ? 0 : inp.orbit);
  camera.position.set(fcam.pos[0], fcam.pos[1], fcam.pos[2]);
  camera.lookAt(fcam.pivot[0], fcam.pivot[1], fcam.pivot[2]);
  if (!ix.postCamera(camera, dt, fcam)) traffic.postCamera(camera, dt, fcam);   // sit-and-watch camera, glider chase distance; riding a bus / Bike Taxi (traffic/)
  if (ui.state === 'title') ui.titleCam(camera, time); else if (ui.titleFov) ui.leaveTitleCam(camera);   // the menu vista drifts over the falls
  // time of day + sky
  const cx = Math.round(player.pos.x / 4) * 4, cz = Math.round(player.pos.z / 4) * 4;
  env.update(dt, new THREE.Vector3(cx, player.pos.y, cz), camera, { rate: ixr.rate, frozen: fixedHour || ui.clockFrozen, dHour: ixr.dHour });   // clock (a day lasts 20 min, long dusk), sky, weather, seasons
  U.uTime.value = time;
  landmarks.update(player.pos.x, player.pos.z);
  if (ready) { player.obst.begin(); if (story.ready) story.obstacles(player.obst, player.pos.x, player.pos.z); traffic.update(dt); events.update(dt); areas.update(dt, time); crowd.quality = ui.save.settings.quality; crowd.update(dt, player.pos.x, player.pos.z, time, hour); }
  const jsMs = performance.now() - t0;
  renderer.render(scene, camera);
  const cpu = performance.now() - t0;
  ui.frame(rawDt, dt);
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
window.__srs = { areas, story, traffic, events, interact: ix, ui, landmarks, field, renderer, scene, camera, world, player, crowd, sky, env, get ready() { return ready; }, setCam(y, p) { fcam.yaw = y - player.heading; fcam.heading = y; fcam.pitch = p; }, fcam, setHour(h) { hour = h; } };
requestAnimationFrame(frame);
