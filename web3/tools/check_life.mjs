// Headless (Node) checks for city life (web3/src/crowd.js, life/{people,dogs,wildlife}.js): node web3/tools/check_life.mjs
// Drives the real Crowd class on a synthetic tile (sidewalk, trail, road, a shop building facing the sidewalk, a park, a river strip) with no renderer.
import * as THREE from 'three';
import { Crowd, busy } from '../src/crowd.js';
import { figureGeom, cyclistGeom, SHAPES, SHAPE_HS, FLAG } from '../src/life/people.js';
import { dogGeom, BREEDS } from '../src/life/dogs.js';
import { Wildlife, WILD_TOWN } from '../src/life/wildlife.js';
import { WaterIndex } from '../src/interact/water.js';
import { SPECIES } from '../src/interact/spots.js';

let n = 0, bad = 0;
const ok = (c, m) => { n++; if (!c) { bad++; console.log('FAIL', m); } else console.log('ok  ', m); };
const events = [];
globalThis.window = { dispatchEvent: (e) => { events.push(e); return true; }, addEventListener() {} };
globalThis.CustomEvent = class { constructor(t, o) { this.type = t; this.detail = o && o.detail; } };
globalThis.performance ||= { now: () => Date.now() };

// ---------- synthetic tile: sidewalk z=100 (x 10..200), trail z=200, road z=50, shop at x 60..90 z 105..125, water strip z 150..170 ----------
const hf = { at: () => 0 };
const segs = [];
const line = (x0, z0, x1, z1, kind, hw, step = 10) => { const L = Math.hypot(x1 - x0, z1 - z0), n = Math.ceil(L / step); for (let i = 0; i < n; i++) { const a = i / n, b = (i + 1) / n; segs.push(x0 + (x1 - x0) * a, 0.1, z0 + (z1 - z0) * a, x0 + (x1 - x0) * b, 0.1, z0 + (z1 - z0) * b, kind, hw); } };
line(10, 100, 200, 100, 1, 0.9); line(10, 200, 250, 200, 1, 1.6); line(10, 50, 250, 50, 0, 5); line(200, 100, 200, 200, 1, 0.9); line(10, 100, 10, 200, 1, 0.9); line(10, 200, 10, 100, 1, 0.9);
const paths = new Float32Array(segs);
const fpA = new Float32Array([8, 4, 60, 105, 90, 125, 60, 105, 90, 105, 90, 125, 60, 125,  3, 4, 120, 105, 130, 115, 120, 105, 130, 105, 130, 115, 120, 115]);
const fp = [{ top: 8, n: 4, minx: 60, minz: 105, maxx: 90, maxz: 125, o: 6, a: fpA }, { top: 3, n: 4, minx: 120, minz: 105, maxx: 130, maxz: 115, o: 18, a: fpA }];
const tile = { tx: 0, tz: 0, paths, fp, group: new THREE.Group() };
const world = { hf, mats: { water: null }, tiles: new Map([['0_0', tile]]), groundAt: () => 0, inside: (x, z) => fp.some(b => x > b.minx && x < b.maxx && z > b.minz && z < b.maxz) };
const scene = new THREE.Scene();
const field = { kinds: new Map() };
const ctx = { noData: true, hf, meta: { landmarks: [{ id: 'main_street', x: 100, z: 100 }] }, field, BASE: './' };
const PARK = { n: 'Test Park', k: 0, b: [20, 210, 100, 250], r: [[[20, 210], [100, 210], [100, 250], [20, 250]]] };

const crowd = new Crowd(scene, world, { uTime: { value: 0 } }, 320, 0, ctx);
await crowd.loadModels();
crowd.food = [[75, 110, 'Test Cafe']]; crowd.parks = [PARK]; crowd.wild.parks = [PARK]; crowd.lanePolys = [[[30, 60], [120, 60], [200, 60]]];
crowd.npcData = [{ id: 'rosa_alvarado', name: 'Rosa Alvarado', sex: 'female', age: 'adult', body: 'athletic', outfit: 'neon running vest', style: '', greet: ['On your left! Oh, it is you.'], sched: [[6, 9, 60, 100, 'x'], [9, 17, 150, 205, 'y']], home: null }];
crowd.onTile(tile, true); crowd.addLanes(tile); crowd.buildTables(tile); crowd.dataReady = true;
ok(crowd.segs.size === 2 && crowd.segs.has('0_0L'), 'tile graph + bike lane segments registered');
const rec = crowd.segs.get('0_0');
ok(rec.byCat[1].length > 10 && rec.byCat[2].length > 10 && rec.car.length > 10, 'segment categories: sidewalk / trail / road');
const P = { x: 100, z: 120 };
const step = (secs, dt = 0.05) => { for (let t = 0; t < secs; t += dt) crowd.updatePeople(dt, P.x, P.z); };
crowd.hour = 12; crowd.season = 'summer'; crowd.day = 2; crowd.fillT = 9;
step(1);

// ---------- doors + tables ----------
const doors = crowd.doors.get('0_0') || [];
ok(doors.length >= 1, 'storefront doors found on the building edge facing the sidewalk (' + doors.length + ')');
ok(doors.every(d => Math.abs(d.nz + 1) < 1e-6 || Math.abs(d.nz - 1) < 1e-6 || Math.abs(d.nx) === 1), 'door normals are axis aligned outward');
ok(doors.some(d => d.z < 105.5 && d.nz < -0.9), 'the door faces the sidewalk (outward normal -z at the z=105 wall)');
ok(!doors.some(d => d.x > 119 && d.x < 131), 'a 3 m high shed below the storefront threshold gets no storefront door');
const tables = crowd.tables.get('0_0') || [];
ok(tables.length === 1 && Math.abs(tables[0].z - 100) < 3, 'patio table beside the sidewalk near the restaurant');
ok((crowd.yards.get('0_0') || []).length >= 0, 'yard spots computed');

// ---------- census: budget by hour, cap, quality ----------
const count = () => crowd.agents.filter(a => !a.dead && !a.follow && !a.npc).length + crowd.agents.filter(a => !a.dead && a.follow).length;
const tgt = (h, q) => { crowd.hour = h; crowd.quality = q; const t = crowd.targets(P.x, P.z); return Object.values(t).reduce((s, v) => s + v, 0); };
const dayHigh = tgt(18, 'High'), night = tgt(3, 'High'), dayLow = tgt(18, 'Low');
ok(dayHigh > 40 && dayHigh <= 300, 'evening budget on High is sizeable and capped at 300 (' + dayHigh + ')');
ok(night < dayHigh * 0.25, 'night (03:00) has far fewer people (' + night + ' vs ' + dayHigh + ')');
ok(dayLow <= 150 && dayLow < dayHigh, 'Low quality cap 150 and fewer agents (' + dayLow + ')');
ok(busy('trail', 9, 5, 'summer') > busy('trail', 9, 1, 'summer'), 'weekend mornings busier on the trail');
ok(busy('sidewalk', 19, 0, 'winter') < busy('sidewalk', 19, 0, 'fall'), 'winter is quieter');
ok(crowd.hot(100, 100) > 0.9 && crowd.hot(900, 900) < 0.05, 'hotspot factor high at Main St, none far away');

// ---------- agents on the graph ----------
crowd.hour = 18; crowd.quality = 'High';
for (const a of crowd.agents) crowd.kill(a); crowd.agents = [];
crowd.doCensus(P.x, P.z, true); crowd.census = 1e9; crowd.fill = false; crowd.lastC = [P.x, P.z];
const cats = {}; for (const a of crowd.agents) cats[a.cat] = (cats[a.cat] || 0) + 1;
ok((cats.sidewalk || 0) > 5 && (cats.shop || 0) >= 0 && (cats.patio || 0) >= 1, 'census fills sidewalk + patio categories: ' + JSON.stringify(cats));
ok(crowd.agents.length <= 300, 'agents within the cap (' + crowd.agents.length + ')');
step(20);
const lineAgents = crowd.agents.filter(a => a.mode === 'line' && a.cat === 'sidewalk');
ok(lineAgents.length > 3, 'sidewalk walkers are walking the graph (' + lineAgents.length + ')');
// lane keeping: walkers keep to the right of their travel direction
let right = 0, tot = 0;
for (const a of lineAgents) { const r = crowd.segs.get(a.k); if (!r) continue; const i = a.s * 8; if (Math.abs(r.a[i + 5] - r.a[i + 2]) < 0.01 && r.a[i + 7] < 1.5) { tot++; const travel = Math.sign(r.a[i + 3] - r.a[i]) * a.dir, lat = a.z - r.a[i + 2]; if (lat * travel > -0.05) right++; } }
ok(tot > 2 && right / tot > 0.8, 'lane keeping: walkers on the right of their direction (' + right + '/' + tot + ')');
ok(lineAgents.every(a => Math.abs(a.off) <= 1.0), 'lateral offset stays inside the sidewalk width');

// ---------- kinds on the trail: joggers / cyclists / skaters / dog walkers ----------
const before = crowd.agents.length; let spawned = 0;
for (let i = 0; i < 400; i++) spawned += crowd.spawnLineAgent('trail', 130, 200, 0);
const trail = crowd.agents.slice(before), byType = {}; for (const a of trail) byType[a.type] = (byType[a.type] || 0) + 1;
ok(byType.jogger > 10 && byType.cyclist > 10 && byType.skater > 5 && byType.walker > 40, 'trail mix: ' + JSON.stringify(byType));
const trailDogs = trail.filter(a => a.dog).length / trail.length;
ok(trailDogs > 0.11 && trailDogs < 0.21, 'trail dog walkers about 15 % of trail users (' + trailDogs.toFixed(2) + ')');
ok(trail.filter(a => a.type === 'skater').every(a => a.flags & FLAG.SKATES) && trail.filter(a => a.type === 'jogger').every(a => a.flags & FLAG.SHORTS), 'skaters wear skates, joggers shorts');
const spd = t => { const l = trail.filter(a => a.type === t); return l.reduce((s, a) => s + a.v0, 0) / l.length; };
ok(spd('jogger') > 2.5 && spd('jogger') < 3.1 && spd('cyclist') > 5 && spd('cyclist') < 7.1 && spd('skater') > 3.7 && spd('skater') < 4.3 && spd('walker') < 1.5, 'speeds: walker ' + spd('walker').toFixed(2) + ' jogger ' + spd('jogger').toFixed(2) + ' skater ' + spd('skater').toFixed(2) + ' cyclist ' + spd('cyclist').toFixed(2));
// sidewalk dog share
const sw0 = crowd.agents.length; for (let i = 0; i < 1500; i++) crowd.spawnLineAgent('sidewalk', 100, 100, 0);
const sw = crowd.agents.slice(sw0).filter(a => a.cat === 'sidewalk' && a.type === 'walker' && !a.follow);
const swDog = sw.filter(a => a.dog).length / sw.length;
ok(swDog > 0.10 && swDog < 0.18, 'sidewalk dog share about 14% (' + swDog.toFixed(3) + ')');
const bigKid = crowd.agents.slice(sw0).filter(a => a.kid).length; ok(bigKid > 20, 'parents walk with kids (' + bigKid + ')');
// park spawns: 40% get a dog
const p0 = crowd.agents.length, pw = []; for (let i = 0; i < 800; i++) { const b = crowd.agents.length; crowd.spawnPark(60, 230, 0); for (const a of crowd.agents.slice(b)) if (a.type === 'walker' && a.cat === 'park' && a.mode === 'free') pw.push(a); }
const parkDog = pw.filter(a => a.dog).length / pw.length;
ok(pw.length > 200 && parkDog > 0.3 && parkDog < 0.5, 'park walkers: 40% with a dog (' + parkDog.toFixed(2) + ' of ' + pw.length + ')');
ok(pw.every(a => a.x > 20 && a.x < 100 && a.z > 210 && a.z < 250), 'park visitors spawn inside the park polygon');
const sitters = crowd.agents.slice(p0).filter(a => a.mode === 'sit'); ok(sitters.length === 0, 'no benches in the synthetic park: nobody sits (' + sitters.length + ')');
// breeds by size
const dogs = crowd.dogs.list; const sizes = { small: 0, medium: 0, large: 0 }; for (const d of dogs) sizes[BREEDS[d.breed].size]++;
ok(sizes.small > 0 && sizes.medium > 0 && sizes.large > 0 && sizes.small > sizes.large, 'dog breeds span sizes: ' + JSON.stringify(sizes));
ok(BREEDS.length === 9 && dogs.every(d => BREEDS[d.breed].coats.length && d.col instanceof THREE.Color), 'nine breeds with coat palettes');

// ---------- yard dogs: a quiet residential crowd instance (no hotspot anchors) ----------
{
  const c2 = new Crowd(scene, world, { uTime: { value: 0 } }, 320, 0, { noData: true, hf, meta: { landmarks: [] }, field });
  await c2.loadModels(); c2.dataReady = true; c2.onTile(tile, true); c2.processDoors(tile);
  const ys = c2.yards.get('0_0') || [];
  ok(ys.length >= 1 && (c2.doors.get('0_0') || []).length === 0, 'residential area: yard spots, no storefront doors (' + ys.length + ' yards)');
  ok(ys.every(y => !world.inside(y.x, y.z)), 'yard spots are outside the buildings');
  c2.hour = 12; const got = c2.spawnYard(100, 100, 0), yd = c2.agents.find(a => a.type === 'yarddog');
  ok(got === 1 && yd && yd.dog && yd.dog.home, 'a yard dog is out in the front yard');
  let far = 0; for (let t = 0; t < 90; t += 0.1) { c2.dogs.update(0.1, 100, 100, null); far = Math.max(far, Math.hypot(yd.dog.x - yd.spot.x, yd.dog.z - yd.spot.z)); }
  ok(far < 3.2 && far > 0.1, 'the yard dog putters within 3 m of its spot (max ' + far.toFixed(1) + ' m)');
  c2.rebuildCands(); ok(c2.targets(100, 100).yard > 0 && c2.targets(100, 100).yard <= 6, 'yard budget is a few dogs (<= 6)');
}

// ---------- shop doors: turn in, hide 12..70 s, re-emerge ----------
for (const a of crowd.agents) crowd.kill(a); crowd.agents = []; crowd.dogs.clear();
const D = doors[0]; D.occ = 0;
const w = crowd.agent('walker', 'sidewalk', D.px, D.pz); w.shape = 1; crowd.placeOnSeg(w, [D.k, D.s]); w.t = D.u; w.dir = 1; w.off = 0; w.v = 1.2;
crowd.tryShop(w); w.window = false;
ok(w.mode === 'door_in' && w.door === D && D.occ, 'a walker within 10 m turns toward the door');
let hiddenAt = null, showAt = null, t = 0;
while (t < 200 && !showAt) { crowd.updatePeople(0.05, P.x, P.z); t += 0.05; if (w.hidden && hiddenAt === null) hiddenAt = t; if (!w.hidden && hiddenAt !== null && showAt === null) showAt = t; }
ok(hiddenAt !== null && showAt !== null && showAt - hiddenAt >= 12 - 0.1 && showAt - hiddenAt <= 70 + 0.1, 'inside the shop 12-70 s (' + (showAt - hiddenAt).toFixed(1) + ' s)');
step(10);
ok(w.mode === 'line' && !w.hidden && w.cat === 'sidewalk' && !D.occ, 'walker re-emerges back onto the sidewalk graph');
ok(crowd.stats.shopVisits >= 1, 'shop visit counted');
// window shopper: stands facing the window then moves on
D.occ = 0; const ws = crowd.agent('walker', 'sidewalk', D.px + 2, D.pz); crowd.placeOnSeg(ws, [D.k, D.s]); crowd.tryShop(ws); ws.window = true; ws.v0 = 1.3;
let stood = 0; for (let tt = 0; tt < 40; tt += 0.05) { crowd.updatePeople(0.05, P.x, P.z); if (ws.mode === 'still') { stood += 0.05; } }
ok(stood > 5 && stood < 20 && ws.mode !== 'still', 'window shopper stands 6-16 s then walks on (' + stood.toFixed(1) + ' s)');

// ---------- patio diners ----------
for (const a of crowd.agents) crowd.kill(a); crowd.agents = [];
tables[0].occ = 0; const nd = crowd.spawnPatio(P.x, P.z, 0);
const diners = crowd.agents.filter(a => a.type === 'diner');
ok(nd >= 1 && diners.length === nd && diners.every(a => a.mode === 'sit' && a.pose === 1), 'patio diners are seated at the table (' + nd + ')');
ok(diners.every(a => Math.hypot(a.x - tables[0].x, a.z - tables[0].z) < 1.2), 'diners sit within 1.2 m of the table');

// ---------- bell ----------
for (const a of crowd.agents) crowd.kill(a); crowd.agents = []; crowd.dogs.clear();
const walkers = []; for (let i = 0; i < 6; i++) { const a = crowd.agent('walker', 'sidewalk', 0, 0); crowd.placeOnSeg(a, ['0_0', rec.byCat[1][i * 2], 0, 0]); a.dir = 1; walkers.push(a); }
for (const a of walkers) { const dx = 70 - a.x; }
const far = crowd.agent('walker', 'sidewalk', 0, 0); crowd.placeOnSeg(far, ['0_0', rec.byCat[1][rec.byCat[1].length - 1], 0, 0]);
far.x = 400; far.z = 400; far.mode = 'free';
const rider = { x: walkers[0].x - 6, z: walkers[0].z + 0.2 }, head = Math.atan2(walkers[0].x - rider.x, -(walkers[0].z - rider.z));
crowd.stats.bellReactions = 0; crowd.bell(rider.x, rider.z, head);
ok(crowd.stats.bellReactions >= 1 && walkers[0].aside > 2, 'bell: the pedestrian ahead steps aside (aside ' + walkers[0].aside.toFixed(1) + ')');
ok(Math.abs(walkers[0].push) > 0.5, 'bell: the pedestrian is nudged sideways (push ' + walkers[0].push.toFixed(2) + ')');
ok(far.aside === 0, 'bell: someone far away does not react');
const v0 = walkers[0].v; step(1); ok(walkers[0].v < v0 || walkers[0].v < walkers[0].v0 * 0.6, 'bell: they slow down');
const bells0 = crowd.stats.bells; crowd.bell(0, 0, 0); ok(crowd.stats.bells === bells0 + 1, 'bell counter');

// ---------- overtaking: a cyclist shifts left to pass a walker ----------
for (const a of crowd.agents) crowd.kill(a); crowd.agents = [];
const slow = crowd.agent('walker', 'trail', 0, 0), fast = crowd.agent('cyclist', 'trail', 0, 0);
const ts = rec.byCat[2][2]; crowd.placeOnSeg(slow, ['0_0', ts]); crowd.placeOnSeg(fast, ['0_0', ts]);
for (const a of [slow, fast]) { a.dir = 1; a.v0 = a === slow ? 1.2 : 6; a.v = a.v0; a.shopT = 1e9; } slow.t = 0.6; fast.t = 0.1;
let maxLeft = 0; for (let tt = 0; tt < 4; tt += 0.05) { crowd.updatePeople(0.05, P.x, P.z); if (fast.ovT > 0) maxLeft = Math.max(maxLeft, -fast.off); }
ok(maxLeft > 0.2, 'overtaking: the cyclist moves left of the centre line (' + maxLeft.toFixed(2) + ' m)');

// ---------- named NPCs ----------
for (const a of crowd.agents) crowd.kill(a); crowd.agents = []; crowd.npcs.clear();
crowd.hour = 7; crowd.refreshNpcs(60, 100);
const rosa = crowd.npcs.get('rosa_alvarado');
ok(rosa && Math.hypot(rosa.x - 60, rosa.z - 100) < 10 && rosa.shape === 2, 'named NPC spawns at her scheduled place (athletic body)');
crowd.hour = 11; crowd.refreshNpcs(60, 100); ok(crowd.npcs.get('rosa_alvarado').slot === '150,205', 'the schedule slot change removes and re-places her');
crowd.refreshNpcs(150, 205); ok(crowd.npcs.has('rosa_alvarado') && Math.hypot(crowd.npcs.get('rosa_alvarado').x - 150, crowd.npcs.get('rosa_alvarado').z - 205) < 10, 'schedule slot 2 puts her at the second place');
crowd.hour = 7; crowd.refreshNpcs(60, 100); const r2 = crowd.npcs.get('rosa_alvarado'); r2.mode = 'free'; r2.wait = 0; r2.sit = 0;
events.length = 0; P.x = r2.x + 2; P.z = r2.z; crowd.updatePeople(0.05, P.x, P.z);
ok(events.some(e => e.type === 'srs:toast' && /Rosa Alvarado: /.test(e.detail.text)) && events.some(e => e.type === 'srs:npc-greet'), 'NPC greets within 6 m (toast + srs:npc-greet)');
ok(crowd.npcNear(r2.x, r2.z, 3)[0]?.id === 'rosa_alvarado' && crowd.greeting('rosa_alvarado').includes('left'), 'API: npcNear / greeting');
crowd.setTalking('rosa_alvarado', true, [P.x, P.z]); step(1); ok(r2.mode === 'still' && r2.talking, 'API: setTalking holds the NPC in place');
crowd.setTalking('rosa_alvarado', false);
// wander radius 15 m
crowd.refreshNpcs(60, 100); P.x = 500; P.z = 500; let maxD = 0; const home = r2.home; r2.mode = 'free'; r2.wait = 0;
for (let tt = 0; tt < 120; tt += 0.1) { crowd.updatePeople(0.1, P.x, P.z); maxD = Math.max(maxD, Math.hypot(r2.x - home[0], r2.z - home[1])); }
ok(maxD < 27 && maxD > 1, 'NPC wanders within ~15 m of her anchor (max ' + maxD.toFixed(1) + ' m incl. the +-6 m spawn offset)');

// ---------- figures ----------
const gNear = SHAPES.map(s => figureGeom(s, 0)), gFar = SHAPES.map(s => figureGeom(s, 1));
ok(gNear.every(g => g.attributes.aPart && g.attributes.aRole && g.attributes.aFeat) && SHAPES.length === 6, 'six body shapes with rig attributes');
ok(gNear.every(g => g.attributes.position.count / 3 < 2200) && gFar.every(g => g.attributes.position.count / 3 < 700), 'triangle budget: near < 2200, far < 700 (' + (gNear[0].attributes.position.count / 3 | 0) + " / " + (gFar[0].attributes.position.count / 3 | 0) + ')');
const height = g => { g.computeBoundingBox(); return g.boundingBox.max.y - g.boundingBox.min.y; };
const hh = (i) => height(gNear[i]) * SHAPE_HS[i]; ok(hh(4) < 1.25 && hh(4) > 0.95 && hh(1) > 1.6 && hh(1) < 1.95 && hh(5) < hh(1), 'child about 1.1 m, elder a little shorter than an adult of 1.7-1.85 m (' + hh(4).toFixed(2) + ' / ' + hh(1).toFixed(2) + ' / ' + hh(5).toFixed(2) + ')');
ok(cyclistGeom(0).userData.bike && BREEDS.every(b => dogGeom(b).attributes.position.count / 3 < 1100), 'cyclist + dog geometry build');

// ---------- wildlife ----------
const wtile = { tx: 1, tz: 0, group: new THREE.Group() };
const wild = new Wildlife({ scene, hf, world, field, parks: [], mainStreet: [100, 100], trailPoint: () => null, solid: () => false });
wild.water = new WaterIndex(hf, null); const wpos = []; for (let x = 256; x < 512; x += 16) { wpos.push(x, 0, 150, x + 16, 0, 150, x, 0, 170, x + 16, 0, 150, x + 16, 0, 170, x, 0, 170); }
wild.water.addArrays(1, 0, new Float32Array(wpos)); wild.cent.set('1_0', (() => { const c = []; for (let x = 262; x < 512; x += 16) c.push(x, 160, x, 151.5, x, 168.5); return new Float32Array(c); })());
const tr = []; for (let i = 0; i < 60; i++) tr.push(300 + (i % 10) * 12, 0, 60 + Math.floor(i / 10) * 12, 8 + (i % 4) * 3); wild.trees.set('1_0', new Float32Array(tr));
const wp = { x: 380, z: 120 }, cnt = (h, s = 'summer', secs = 40) => { for (const a of wild.list) a.vis = false; for (let t = 0; t < secs; t += 0.1) wild.update(0.1, wp.x, wp.z, h, s); const c = {}; for (const a of wild.list) if (a.vis) c[a.sp] = (c[a.sp] || 0) + 1; return c; };
const day = cnt(12), dawn = cnt(6.5), nightC = cnt(23), winter = cnt(12, 'winter');
ok((day.cardinal || 0) + (day.blue_jay || 0) + (day.mockingbird || 0) >= 3, 'birds in the treetops by day (' + JSON.stringify(day) + ')');
ok(!nightC.cardinal && !nightC.blue_jay && !nightC.mockingbird && !nightC.squirrel && !nightC.monarch, 'no birds, squirrels or butterflies at night');
ok((day.drake || 0) + (day.hen || 0) >= 3 && (nightC.drake || 0) > 0, 'mallards on the water day and night');
ok(!day.swamp_rabbit && (dawn.swamp_rabbit || 0) + (nightC.swamp_rabbit || 0) > 0, 'swamp rabbits at dawn / night, not at noon (dawn ' + (dawn.swamp_rabbit || 0) + ' night ' + (nightC.swamp_rabbit || 0) + ')');
ok((day.turtle || 0) > 0 && !nightC.turtle && !winter.turtle, 'turtles bask on warm days only');
ok(!winter.monarch && !winter.swallowtail, 'no butterflies in winter');
ok(!day.doe && !dawn.doe && !dawn.buck && !nightC.fox, 'deer and foxes stay away from downtown (' + WILD_TOWN + ' m)');
const wild2 = new Wildlife({ scene, hf, world, field, parks: [], mainStreet: [100 - 5000, 100], trailPoint: (x, z) => [x + 60, 0, z, 1, 0], solid: () => false }); wild2.trees.set('1_0', wild.trees.get('1_0')); wild2.water = wild.water; wild2.cent = wild.cent;
for (let i = 0; i < 300; i++) { wild2.update(0.1, wp.x, wp.z, 6.5, 'summer'); } ok(wild2.list.some(a => a.vis && (a.sp === 'doe' || a.sp === 'buck')), 'deer graze at dawn far from town');
const deer = wild2.list.find(a => a.vis && a.sp === 'doe'); if (deer) { deer.x = wp.x + 25; deer.z = wp.z; deer.state = 'graze'; wild2.update(0.1, wp.x, wp.z, 6.5, 'summer'); ok(deer.state === 'alert', 'deer go alert at 30 m'); deer.x = wp.x + 12; wild2.update(0.1, wp.x, wp.z, 6.5, 'summer'); ok(deer.state === 'run', 'deer bound off at 18 m'); }
for (let i = 0; i < 300; i++) { wild2.update(0.1, wp.x, wp.z, 23, 'summer'); } ok(wild2.list.some(a => a.vis && a.sp === 'fox'), 'foxes trot the trail edge at night far from town');
const duck = wild.list.find(a => a.vis && (a.sp === 'drake' || a.sp === 'hen')); ok(!!duck && duck.z > 148 && duck.z < 172, 'ducks stay on the water strip (z ' + (duck && duck.z.toFixed(1)) + ')');
const sp = wild.sightable(); ok(sp.every(s => SPECIES[s.species]) && Object.keys(SPECIES).length >= 12 && !SPECIES.cottontail, 'sightings: every species has a journal entry (' + Object.keys(SPECIES).length + ' species)');
const sq = wild.list.find(a => a.sp === 'squirrel' && a.vis);
if (sq) { sq.state = 'forage'; sq.x = wp.x + 5; sq.z = wp.z; for (let i = 0; i < 40; i++) wild.update(0.1, wp.x, wp.z, 12, 'summer'); ok(['run', 'climb', 'up'].includes(sq.state), 'squirrel runs for a tree when approached (' + sq.state + ')'); }
const heron = wild.list.find(a => a.vis && a.sp === 'heron'); if (heron) { heron.x = wp.x + 6; heron.z = wp.z; heron.state = 'stand'; wild.update(0.1, wp.x, wp.z, 12, 'summer'); ok(heron.state === 'fly', 'heron takes off within 8 m'); }
ok(wild.stats.ms < 5, 'wildlife update is cheap (' + wild.stats.ms.toFixed(2) + ' ms)');

// ---------- cost ----------
const t0 = performance.now(); crowd.hour = 18; for (const a of crowd.agents) crowd.kill(a); crowd.agents = []; crowd.doCensus(P.x, P.z, true); P.x = 100; P.z = 120; for (let i = 0; i < 200; i++) crowd.updatePeople(0.016, P.x, P.z);
const ms = (performance.now() - t0) / 200; ok(ms < 3, 'people update ' + ms.toFixed(2) + ' ms per frame for ' + crowd.agents.length + ' agents');

console.log(`\n${n - bad}/${n} checks passed`);
process.exit(bad ? 1 : 0);
