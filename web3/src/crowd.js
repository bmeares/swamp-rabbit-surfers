// City life on the tiles' path graph (port of game/crowd/crowd.gd, Build 3): pedestrians on sidewalks, trail users (walkers, joggers, cyclists, skaters, dog walkers) with lane
// keeping and overtaking, window shoppers and door visitors (front edges of buildings that face a sidewalk), patio diners, park visitors and named residents,
// plus the ambient road cars / buses (the traffic module supersedes those) and the wildlife (life/wildlife.js). People are drawn by life/people.js and dogs by life/dogs.js.
// Agents are plain objects recycled inside a ring around the rider; the census (twice a second) targets a per-category budget by hour, weather and hotspot.
import * as THREE from 'three';
import { carGeom, busGeom, trolleyGeom } from './kit.js';
import { kitMaterial } from './materials.js';
import { PeopleRender, POSE, FLAG, SHIRTS, SHAPES, SHAPE_HS } from './life/people.js';
import { Dogs, BREEDS } from './life/dogs.js';
import { Wildlife } from './life/wildlife.js';
import { zoneCensus, stepZone, prepareZone, endZone } from './events/zone.js';   // festival crowds (events/zone.js): crowd.setZone / clearZone, agents with mode 'zone'

const RING = 250, NEAR = 46, SPAWN_MIN = 130;
const BUDGET = {Ultra:128,High:96,Low:48,Basic:20}, MAX_AGENTS = {Ultra:360,High:300,Low:150,Basic:50};
const HOT_MULT = 3.6;
const HOT_ANCHORS = { main_street: 380, falls_park: 420, peace_center: 300, joel_poinsett_statue: 260, unity_park: 480, unity_park_playground: 260 };
const SHARE = { trail: 0.36, sidewalk: 0.30, bike: 0.08, patio: 0.09, park: 0.08, shop: 0.04, yard: 0.05 };
const MIX = [['walker', 33], ['jogger', 18], ['cyclist', 15], ['ebike', 7], ['skater', 7], ['dog', 15]];   // trail users (strollers / trishaws: pedicab module)
const DOG_SIDEWALK = 0.14, DOG_PARK = 0.40;
const SPEED = { walker: [1.2, 1.45], senior: [0.85, 1.05], jogger: [2.6, 3.0], cyclist: [5, 7], ebike: [7, 7.4], skater: [3.8, 4.2], dog: [1.1, 1.3], parent: [0.8, 1.0], kid: [1.0, 1.6], park: [0.7, 1.15] };
const SHOP_DOOR_R = 10;
const CAT = { ROAD: 0, WALK: 1, TRAIL: 2, PLAZA: 3, LANE: 4 };
const LANE = { [CAT.WALK]: 0.34, [CAT.TRAIL]: 0.85, [CAT.PLAZA]: 0.7, [CAT.LANE]: 0.5 };
const WILD_ROLES = { hotAnchors: HOT_ANCHORS };
const rr = (a, b, r) => a + (b - a) * r;
const wrapA = (a) => Math.atan2(Math.sin(a), Math.cos(a));
const hash = (s) => { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return (h >>> 0) / 4294967296; };
const isMobile = () => typeof matchMedia !== 'undefined' && (matchMedia('(pointer: coarse)').matches || /[?&]touch=1/.test(location.search));

const inPoly = (ring, x, z) => { let ins = false; for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) { if ((ring[i][1] > z) !== (ring[j][1] > z) && x < (ring[j][0] - ring[i][0]) * (z - ring[i][1]) / (ring[j][1] - ring[i][1]) + ring[i][0]) ins = !ins; } return ins; };

// busy-ness 0..1 of a category at hour h on day d (crowd.gd busy())
const inH = (h, a, b) => h >= a && h < b;
export function busy(cat, h, d, season, downtown = true) {
  const wk = d % 7 === 5 || d % 7 === 6; let v = 0;
  if (inH(h, 1, 5)) v = 0.03;
  else if (cat === 'trail') v = wk && inH(h, 7, 11) ? 1 : inH(h, 17, 20) ? 0.9 : inH(h, 7, 11) ? 0.6 : wk && inH(h, 11, 17) ? 0.65 : inH(h, 11, 17) ? 0.5 : inH(h, 5, 7) || inH(h, 20, 22) ? 0.3 : 0.1;
  else if (cat === 'sidewalk') v = (inH(h, 17, 22) ? 1 : inH(h, 11, 14) ? 0.7 : inH(h, 7, 17) ? 0.5 : 0.25) * (downtown ? 1 : 0.5);
  else if (cat === 'patio') v = inH(h, 17, 21.5) ? 1 : inH(h, 11.5, 14) ? 0.8 : wk && inH(h, 9, 11.5) ? 0.4 : inH(h, 8, 22.5) ? 0.25 : 0;
  else if (cat === 'park') v = inH(h, 9, 19) ? (wk ? 1 : 0.8) : inH(h, 7, 9) || inH(h, 19, 20.5) ? 0.3 : 0;
  else if (cat === 'shop') v = inH(h, 11, 19) ? 1 : inH(h, 8, 11) || inH(h, 19, 21) ? 0.55 : 0.05;
  else if (cat === 'yard') v = inH(h, 8, 20) ? 1 : 0.15;
  else if (cat === 'bike') v = inH(h, 7, 9) || inH(h, 16.5, 19) ? 0.8 : inH(h, 9, 16.5) ? 0.5 : inH(h, 19, 22) ? 0.3 : 0.05;
  return v * ({ winter: 0.55, summer: 0.85 }[season] ?? 1);
}

export class Crowd {
  // ctx: { hf, meta, field, BASE, save } (life data: BASE + life/life.json, ui/places.json, ui/map.json)
  constructor(scene, world, U, nPed = 320, nCar = 110, ctx = {}) {
    this.scene = scene; this.world = world; this.U = U; this.nPed = nPed; this.nCar = nCar; this.ctx = ctx; this.hf = ctx.hf || world.hf;
    this.segs = new Map(); this.nodes = new Map();
    this.tmpM = new THREE.Matrix4(); this.q = new THREE.Quaternion(); this.s = new THREE.Vector3(1, 1, 1); this.p = new THREE.Vector3(); this.up = new THREE.Vector3(0, 1, 0);
    this.rng = 12345; this.ready = false; this.dataReady = false;
    this.cars = []; this.carAgents = []; this.obst = null; this.zones = new Map();
    this.stats = { pedFar: 0, pedNear: 0, cars: 0, dogs: 0, agents: 0, hidden: 0, doors: 0, tables: 0, bells: 0, bellReactions: 0, npcs: 0, shopVisits: 0, ms: 0 };
    this.time = 0; this.hour = 12; this.day = 0; this.season = 'summer'; this.weatherCrowd = 1; this.quality = 'High'; this.enabled = nPed > 0;
    // people
    this.agents = []; this.uid = 0; this.cand = { trail: [], walk: [], lane: [] }; this.candDirty = true; this.doors = new Map(); this.doorGrid = new Map(); this.yards = new Map(); this.benches = new Map();
    this.tables = new Map(); this.doorQueue = []; this.census = 0; this.classify = 0; this.hotCache = new Map(); this.food = []; this.parks = []; this.npcData = []; this.npcs = new Map(); this.npcT = 0; this.npcSlot = '';
    this.segAgents = new Map(); this.grid4 = 0; this.fill = true; this.lanesLoaded = false; this.lanePolys = []; this.hidden = 0; this.bubbles = []; this.labelPool = []; this.mobile = isMobile();
    this.anchors = {}; for (const l of (ctx.meta?.landmarks || [])) if (HOT_ANCHORS[l.id]) this.anchors[l.id] = [l.x, l.z, HOT_ANCHORS[l.id]];
    if (typeof window !== 'undefined') {
      window.addEventListener('srs:env', e => { const d = e.detail || {}; if (d.season) this.season = d.season; if (d.day != null) this.day = d.day; });
      window.addEventListener('srs:weather', e => { const d = e.detail || {}; if (d.crowd != null) this.weatherCrowd = d.crowd; });
    }
  }
  // festival crowd hook (events/zone.js): an area where extra pedestrians gather while an event is on; see the header of events/zone.js for the zone fields
  setZone(id, zone) { zone.id = id; zone.agents = new Set(); const old = this.zones.get(id); if (old) endZone(this, id); this.zones.set(id, prepareZone(zone)); return zone; }
  clearZone(id) { endZone(this, id); }   // the zone's people wander off and are retired
  rand() { this.rng = (this.rng * 1664525 + 1013904223) >>> 0; return this.rng / 4294967296; }
  pick(a) { return a[(this.rand() * a.length) | 0]; }

  // built lazily after the first frames
  async loadModels() {
    const km = kitMaterial();
    const mk = (geo, n) => { const m = new THREE.InstancedMesh(geo, km, n); m.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(n * 3), 3); m.frustumCulled = false; m.castShadow = true; m.count = 0; m.instanceMatrix.setUsage(THREE.DynamicDrawUsage); this.scene.add(m); return m; };
    if (this.nCar > 0) {
      for (let t = 0; t < 4; t++) this.cars.push({ im: mk(carGeom(t), 90), n: 0 });
      this.cars.push({ im: mk(busGeom(), 14), n: 0 });
      this.cars.push({ im: mk(trolleyGeom(), 4), n: 0 });
    }
    if (this.nPed > 0) {
      this.render = new PeopleRender(this.scene);
      this.dogs = new Dogs(this.scene, this.hf);
      this.wild = new Wildlife({ scene: this.scene, hf: this.hf, world: this.world, field: this.ctx.field, parks: this.parks, mainStreet: this.anchors.main_street || [140, -495], trailPoint: (px, pz, a, b) => this.trailPoint(px, pz, a, b), solid: (x, z) => this.world.inside(x, z, this.hf.at(x, z) + 1.2) });
      this.buildProps();
      for (const t of this.world.tiles.values()) this.wild.onTile(t, true);
      if (!this.ctx.noData) this.loadData().catch(e => console.warn('life data', e));
    }
    if (this.nPed > 0 && typeof window !== 'undefined') window.dispatchEvent(new CustomEvent('srs:feature', { detail: { bell: true } }));   // pedestrians answer the bell: show the touch bell button on wheels
    this.ready = true;
  }
  async loadData() {
    const B = this.ctx.BASE || './';
    const [life, places, map] = await Promise.all([fetch(B + 'life/life.json').then(r => r.json()), fetch(B + 'ui/places.json').then(r => r.json()), fetch(B + 'ui/map.json').then(r => r.json())]);
    this.food = life.food; this.npcData = life.npcs; this.parks = places.filter(p => p.k === 0); this.wild.parks = this.parks;
    this.lanePolys = map.lanes || [];
    for (const [k, t] of this.world.tiles) { this.addLanes(t); this.buildTables(t); }
    this.hotCache.clear(); this.dataReady = true; this.candDirty = true; this.npcT = 0;
    window.__lifeReady = true;
  }
  // static dressing: patio tables (with stools and an umbrella), instanced
  buildProps() {
    const parts = [], col = (hex) => new THREE.Color(hex);
    const add = (g, hex, x = 0, y = 0, z = 0) => { g.translate(x, y, z); const n = g.attributes.position.count, c = new Float32Array(n * 3), k = col(hex); for (let i = 0; i < n; i++) { c[i * 3] = k.r; c[i * 3 + 1] = k.g; c[i * 3 + 2] = k.b; } g.setAttribute('color', new THREE.BufferAttribute(c, 3)); g.deleteAttribute('uv'); parts.push(g.index ? g.toNonIndexed() : g); };
    add(new THREE.CylinderGeometry(0.46, 0.46, 0.04, 14), '#d8d2c4', 0, 0.74); add(new THREE.CylinderGeometry(0.04, 0.05, 0.72, 6), '#4d545c', 0, 0.37); add(new THREE.CylinderGeometry(0.26, 0.28, 0.03, 10), '#4d545c', 0, 0.015);
    for (const s of [-1, 1]) { add(new THREE.CylinderGeometry(0.2, 0.2, 0.05, 10), '#8a5a3a', s * 0.95, 0.47); add(new THREE.CylinderGeometry(0.03, 0.03, 0.46, 5), '#4d545c', s * 0.95, 0.23); }
    add(new THREE.CylinderGeometry(0.025, 0.025, 1.4, 5), '#6f5238', 0, 1.42);
    const g = mergeSimple(parts); this.tableMesh = new THREE.InstancedMesh(g, new THREE.MeshLambertMaterial({ vertexColors: true }), 300); this.tableMesh.count = 0; this.tableMesh.frustumCulled = false; this.tableMesh.castShadow = true; this.scene.add(this.tableMesh);
    const um = new THREE.ConeGeometry(1.05, 0.34, 10); um.translate(0, 2.25, 0); um.deleteAttribute('uv');
    this.umbMesh = new THREE.InstancedMesh(um, new THREE.MeshLambertMaterial({ side: THREE.DoubleSide }), 300); this.umbMesh.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(900), 3); this.umbMesh.count = 0; this.umbMesh.frustumCulled = false; this.umbMesh.castShadow = true; this.scene.add(this.umbMesh);
    this.tableDirty = true;
  }

  // ------------------------------------------------------------------------------------------ tiles
  nk(x, z) { return Math.round(x * 2) + ',' + Math.round(z * 2); }
  addRec(k, a, kindOf) {
    const n = a.length / 8, cat = new Uint8Array(n), rec = { a, cat, ped: [], car: [], keys: [], byCat: [[], [], [], [], []], n, cand: { trail: [], walk: [], lane: [] }, cx: 0, cz: 0 };
    for (let i = 0, s = 0; i < a.length; i += 8, s++) {
      const kd = a[i + 6], hw = a[i + 7];
      let c = kd === 0 ? CAT.ROAD : kd === 2 ? CAT.LANE : hw >= 1.55 && hw < 1.75 ? CAT.TRAIL : hw >= 1.45 ? CAT.PLAZA : CAT.WALK;
      cat[s] = c; rec.byCat[c].push(s); (kd === 0 ? rec.car : rec.ped).push(s);
      if (c !== CAT.ROAD) { const e = [s, (a[i] + a[i + 3]) / 2, (a[i + 2] + a[i + 5]) / 2]; (c === CAT.TRAIL ? rec.cand.trail : c === CAT.LANE ? rec.cand.lane : rec.cand.walk).push(e); rec.cx = e[1]; rec.cz = e[2]; }
      for (let e = 0; e < 2; e++) { const nk = this.nk(a[i + e * 3], a[i + e * 3 + 2]); let l = this.nodes.get(nk); if (!l) this.nodes.set(nk, l = []); l.push([k, s, e]); rec.keys.push(nk); }
    }
    this.segs.set(k, rec); this.candDirty = true; return rec;
  }
  dropRec(k) {
    const rec = this.segs.get(k); if (!rec) return;
    for (const nk of new Set(rec.keys)) { const l = this.nodes.get(nk); if (!l) continue; const f = l.filter(e => e[0] !== k); if (f.length) this.nodes.set(nk, f); else this.nodes.delete(nk); }
    this.segs.delete(k); this.candDirty = true;
  }
  onTile(t, added) {
    const k = t.tx + '_' + t.tz;
    if (this.wild) this.wild.onTile(t, added);
    if (added) {
      this.addRec(k, t.paths);
      if (this.nPed > 0) { this.doorQueue.push(t); this.indexBenches(k); if (this.dataReady) { this.addLanes(t); this.buildTables(t); } }
    } else {
      this.dropRec(k); this.dropRec(k + 'L');
      for (const d of this.doors.get(k) || []) { const c = d.cell, l = this.doorGrid.get(c); if (l) { const f = l.filter(e => e !== d); if (f.length) this.doorGrid.set(c, f); else this.doorGrid.delete(c); } }
      this.doors.delete(k); this.yards.delete(k); this.benches.delete(k); if (this.tables.delete(k)) this.tableDirty = true;
      for (const ag of this.agents) if (ag.k === k || ag.k === k + 'L') ag.lost = true;
    }
  }
  // bike lane centre lines (ui/map.json) become extra graph segments (kind 2) keyed 'tx_tzL'
  addLanes(t) {
    if (!this.lanePolys.length || this.segs.has(t.tx + '_' + t.tz + 'L')) return;
    const x0 = t.tx * 256, z0 = t.tz * 256, seg = [];
    for (const pl of this.lanePolys) {
      for (let i = 0; i + 1 < pl.length; i++) {
        const ax = pl[i][0], az = pl[i][1], bx = pl[i + 1][0], bz = pl[i + 1][1], mx = (ax + bx) / 2, mz = (az + bz) / 2;
        if (mx < x0 || mx >= x0 + 256 || mz < z0 || mz >= z0 + 256 || Math.hypot(bx - ax, bz - az) < 0.5) continue;
        seg.push(ax, this.hf.at(ax, az) + 0.12, az, bx, this.hf.at(bx, bz) + 0.12, bz, 2, 1.0);
      }
    }
    if (seg.length) this.addRec(t.tx + '_' + t.tz + 'L', new Float32Array(seg));
  }
  indexBenches(k) {
    const it = this.ctx.field?.kinds.get('prop0')?.items.get(k); if (!it) return;
    const m = it.mat, a = []; for (let o = 0; o + 15 < m.length; o += 16) a.push(m[o + 12], m[o + 13], m[o + 14], Math.atan2(-m[o + 2], m[o]), 0);
    this.benches.set(k, new Float32Array(a));
  }
  // storefront doors and yard spots from the tile's building footprints: an edge >= 5.5 m long that faces a sidewalk within 9 m (see processDoors)
  processDoors(t) {
    const k = t.tx + '_' + t.tz, rec = this.segs.get(k); if (!rec || this.world.tiles.get(k) !== t) return;
    const a = rec.a, G = 16, grid = new Map();
    for (const s of rec.byCat[CAT.WALK].concat(rec.byCat[CAT.PLAZA])) { const i = s * 8; for (let e = 0; e <= 1; e += 0.5) { const c = Math.floor((a[i] + (a[i + 3] - a[i]) * e) / G) + ',' + Math.floor((a[i + 2] + (a[i + 5] - a[i + 2]) * e) / G); let l = grid.get(c); if (!l) grid.set(c, l = []); if (l[l.length - 1] !== s) l.push(s); } }
    const doors = [], yards = [], seen = new Set(), ys = new Set();
    for (const b of t.fp) {
      const P = b.a, o = b.o, n = b.n; if (n < 3 || b.top < 2.5) continue;
      const poly = []; for (let i = 0; i < n; i++) poly.push([P[o + 2 * i], P[o + 2 * i + 1]]);
      for (let i = 0; i < n; i++) {
        const p = poly[i], q = poly[(i + 1) % n], ex = q[0] - p[0], ez = q[1] - p[1], L = Math.hypot(ex, ez); if (L < 5.5) continue;
        const mx = (p[0] + q[0]) / 2, mz = (p[1] + q[1]) / 2; let nx = ez / L, nz = -ex / L;
        if (inPoly(poly, mx + nx * 0.5, mz + nz * 0.5)) { nx = -nx; nz = -nz; }
        const cx0 = Math.floor((mx + nx * 3) / G), cz0 = Math.floor((mz + nz * 3) / G);
        let best = null, bd = 9.5;
        for (let cx = cx0 - 1; cx <= cx0 + 1; cx++) for (let cz = cz0 - 1; cz <= cz0 + 1; cz++) for (const s of grid.get(cx + ',' + cz) || []) {
          const i8 = s * 8, sx = a[i8], sz = a[i8 + 2], dx = a[i8 + 3] - sx, dz = a[i8 + 5] - sz, ll = dx * dx + dz * dz || 1e-6;
          let u = ((mx - sx) * dx + (mz - sz) * dz) / ll; u = u < 0 ? 0 : u > 1 ? 1 : u; const px = sx + dx * u, pz = sz + dz * u, d = Math.hypot(px - mx, pz - mz);
          if (d < bd && d > 1.2 && ((px - mx) * nx + (pz - mz) * nz) / d > 0.6) { bd = d; best = { s, u, px, pz }; }
        }
        if (!best) continue;
        const h = this.hot(mx, mz), cell = Math.floor(mx / 7) + ',' + Math.floor(mz / 7);
        if (h > 0.12 && b.top >= 3.5 && !seen.has(cell) && doors.length < 500) { seen.add(cell); const d = { x: mx + nx * 0.15, z: mz + nz * 0.15, nx, nz, k, s: best.s, u: best.u, px: best.px, pz: best.pz, h, top: b.top, occ: 0 }; d.cell = Math.floor(d.x / 32) + ',' + Math.floor(d.z / 32); doors.push(d); }
        else if (h < 0.4 && b.top < 9 && bd < 15) { const yc = Math.floor(mx / 25) + ',' + Math.floor(mz / 25); if (!ys.has(yc) && yards.length < 14) { ys.add(yc); const dd = Math.min(3.5, bd * 0.6); yards.push({ x: mx + nx * dd, z: mz + nz * dd, occ: 0 }); } }
      }
    }
    this.doors.set(k, doors); this.yards.set(k, yards);
    for (const d of doors) { let l = this.doorGrid.get(d.cell); if (!l) this.doorGrid.set(d.cell, l = []); l.push(d); }
    this.stats.doors = [...this.doors.values()].reduce((s, l) => s + l.length, 0);
  }
  doorsNear(x, z, r) {
    const out = [], cx = Math.floor(x / 32), cz = Math.floor(z / 32), n = Math.ceil(r / 32);
    for (let i = cx - n; i <= cx + n; i++) for (let j = cz - n; j <= cz + n; j++) for (const d of this.doorGrid.get(i + ',' + j) || []) if (Math.hypot(d.x - x, d.z - z) < r) out.push(d);
    return out;
  }
  // patio tables: beside the nearest sidewalk (>= 4 m straight) to each food spot inside this tile
  buildTables(t) {
    const k = t.tx + '_' + t.tz, rec = this.segs.get(k); if (!rec || !this.food.length || this.tables.has(k)) return;
    const x0 = t.tx * 256, z0 = t.tz * 256, out = [], a = rec.a, list = rec.byCat[CAT.WALK].concat(rec.byCat[CAT.PLAZA]);
    for (const f of this.food) {
      const fx = f[0], fz = f[1]; if (fx < x0 || fx >= x0 + 256 || fz < z0 || fz >= z0 + 256) continue;
      let best = null, bd = 14;
      for (const s of list) { const i = s * 8, sx = a[i], sz = a[i + 2], dx = a[i + 3] - sx, dz = a[i + 5] - sz, ll = dx * dx + dz * dz; if (ll < 2.25) continue; let u = ((fx - sx) * dx + (fz - sz) * dz) / ll; u = u < 0 ? 0 : u > 1 ? 1 : u; const px = sx + dx * u, pz = sz + dz * u, d = Math.hypot(px - fx, pz - fz); if (d < bd) { bd = d; best = { px, pz, tx: dx / Math.sqrt(ll), tz: dz / Math.sqrt(ll), s, u }; } }
      if (!best) continue;
      let vx = fx - best.px, vz = fz - best.pz; const vl = Math.hypot(vx, vz); if (vl < 0.5) { vx = -best.tz; vz = best.tx; } else { vx /= vl; vz /= vl; }
      const x = best.px + vx * 1.9, z = best.pz + vz * 1.9, y = this.hf.at(x, z);
      if (this.world.inside(x, z, y + 1.2) || out.some(o => Math.hypot(o.x - x, o.z - z) < 4)) continue;
      out.push({ x, y, z, yaw: Math.atan2(best.tx, best.tz), name: f[2], occ: 0, umb: (hash(f[2] + x) * 6) | 0 });
    }
    this.tables.set(k, out); this.tableDirty = true; this.stats.tables = [...this.tables.values()].reduce((s, l) => s + l.length, 0);
  }
  updateProps(px, pz) {
    if (!this.tableMesh) return;
    if (!this.tableDirty && Math.abs(px - (this._tpx ?? 1e9)) < 20 && Math.abs(pz - (this._tpz ?? 1e9)) < 20) return;
    this._tpx = px; this._tpz = pz; this.tableDirty = false;
    const UMB = ['#c95a4c', '#2e6f9e', '#e0b13a', '#4c8c5a', '#f2efe6', '#3b8f9a'].map(h => new THREE.Color(h)); let n = 0;
    for (const l of this.tables.values()) for (const tb of l) {
      if (Math.hypot(tb.x - px, tb.z - pz) > 260 || n >= 300) continue;
      const c = Math.cos(tb.yaw), s = Math.sin(tb.yaw), m = this.tableMesh.instanceMatrix.array, o = n * 16;
      m[o] = c; m[o + 1] = 0; m[o + 2] = -s; m[o + 3] = 0; m[o + 4] = 0; m[o + 5] = 1; m[o + 6] = 0; m[o + 7] = 0; m[o + 8] = s; m[o + 9] = 0; m[o + 10] = c; m[o + 11] = 0; m[o + 12] = tb.x; m[o + 13] = tb.y; m[o + 14] = tb.z; m[o + 15] = 1;
      this.umbMesh.instanceMatrix.array.set(m.subarray(o, o + 16), o); const u = UMB[tb.umb % UMB.length]; this.umbMesh.instanceColor.array.set([u.r, u.g, u.b], n * 3); n++;
    }
    for (const mm of [this.tableMesh, this.umbMesh]) { mm.count = n; mm.visible = n > 0; mm.instanceMatrix.needsUpdate = true; } this.umbMesh.instanceColor.needsUpdate = true;
  }
  rebuildCands() {
    this.candDirty = false; const c = { trail: [], walk: [], lane: [] };
    for (const [k, rec] of this.segs) for (const t in c) if (rec.cand[t].length) c[t].push([k, rec]);
    for (const t in c) c[t].t = t; this.cand = c;
  }
  // 0..1 hotspot factor (Main St, Falls Park, Peace Center, Unity Park ... and any dense restaurant cluster)
  hot(x, z) {
    const key = Math.floor(x / 32) + ',' + Math.floor(z / 32); let h = this.hotCache.get(key); if (h !== undefined) return h;
    h = 0; const cx = (Math.floor(x / 32) + 0.5) * 32, cz = (Math.floor(z / 32) + 0.5) * 32;
    for (const id in this.anchors) { const [ax, az, r] = this.anchors[id]; h = Math.max(h, 1 - Math.min(1, Math.max(0, (Math.hypot(cx - ax, cz - az) - 0.7 * r) / (0.8 * r)))); }
    let n = 0; for (const f of this.food) if ((f[0] - cx) ** 2 + (f[1] - cz) ** 2 < 32400) n++;
    h = Math.max(h, Math.min(1, n / 9) * 0.85); this.hotCache.set(key, h); return h;
  }
  trailPoint(px, pz, rmin, rmax) {
    if (this.candDirty) this.rebuildCands();
    const l = this.cand.trail; if (!l.length) return null;
    for (let i = 0; i < 24; i++) { const [k, rec] = l[(this.rand() * l.length) | 0], e = rec.cand.trail[(this.rand() * rec.cand.trail.length) | 0], d = Math.hypot(e[1] - px, e[2] - pz); if (d < rmin || d > rmax) continue; const a = rec.a, j = e[0] * 8, dx = a[j + 3] - a[j], dz = a[j + 5] - a[j + 2], L = Math.hypot(dx, dz) || 1; return [e[1], a[j + 1], e[2], dx / L, dz / L]; }
    return null;
  }
  walkable(x, z) { return this.wild ? this.wild.walkable(x, z) : true; }

  // ------------------------------------------------------------------------------------------ people
  look(ag, type) {
    const r = () => this.rand();
    let shape = r() < 0.5 ? 1 : r() < 0.4 ? 0 : r() < 0.5 ? 3 : 2; if (type === 'jogger' || type === 'skater') shape = r() < 0.6 ? 2 : r() < 0.5 ? 0 : 1;
    let elder = (type === 'walker' || type === 'dog' || type === 'parent' || type === 'browser' || type === 'diner') && r() < 0.13;
    if (type === 'kid') shape = 4; else if (elder) shape = 5;
    ag.shape = shape; ag.pants = (r() * 8) | 0; ag.skin = r() < 0.5 ? (r() * 2) | 0 : (r() * 6) | 0;
    ag.hair = elder ? (r() < 0.7 ? 6 + ((r() * 2) | 0) : (r() * 6) | 0) : r() < 0.55 ? (r() * 3) | 0 : (r() * 6) | 0;
    const summer = this.season === 'summer', winter = this.season === 'winter'; let f = 0;
    const longhair = r() < 0.4 && shape !== 4 ? 1 : (shape === 4 && r() < 0.4 ? 1 : 0); if (longhair) f |= FLAG.LONGHAIR;
    if (type === 'cyclist' || type === 'ebike') { if (r() < 0.8) f |= FLAG.HAT; if (r() < 0.55) f |= FLAG.SHORTS; if (r() < 0.5) f |= FLAG.SHORTSLEEVE; }
    else if (type === 'skater') { f |= FLAG.SKATES; if (r() < 0.7) f |= FLAG.HAT; if (r() < 0.4) f |= FLAG.SHORTS; f |= FLAG.SHORTSLEEVE; }
    else if (type === 'jogger') { if (r() < 0.35) f |= FLAG.HAT; f |= FLAG.SHORTS | FLAG.SHORTSLEEVE; }
    else {
      if (r() < 0.16 && !elder) f |= FLAG.HAT; if (r() < 0.24) f |= FLAG.BAG; if (r() < (winter ? 0.7 : 0.18)) f |= FLAG.JACKET; if (longhair && r() < 0.25 && !winter) f |= FLAG.SKIRT;
      if (summer && r() < 0.45) f |= FLAG.SHORTSLEEVE; if (summer && r() < 0.3 && !(f & FLAG.SKIRT)) f |= FLAG.SHORTS; if (this.season === 'fall' && r() < 0.25) f |= FLAG.JACKET;
    }
    ag.flags = f; ag.hs = SHAPE_HS[shape] * (type === 'kid' ? 0.96 + r() * 0.1 : 0.95 + r() * 0.1);
    const c = new THREE.Color(SHIRTS[(r() * SHIRTS.length) | 0]); if (type === 'jogger') c.setHSL(r(), 0.75, 0.55); ag.col = c;
  }
  agent(type, cat, x, z) {
    const sp = SPEED[type] || [1.1, 1.3];
    const ag = { id: ++this.uid, type, cat, mode: 'line', x, z, y: 0, yaw: this.rand() * 6.28, v: 0, v0: rr(sp[0], sp[1], this.rand()), active: true, hidden: false, dead: false, near: false, ph: this.rand(),
      pose: POSE.WALK, amp: 0, k: '', s: 0, t: 0, dir: 1, off: 0, lane: 0, ovT: 0, push: 0, aside: 0, wave: 0, shopT: 4 + this.rand() * 21, dog: null, follow: null, gy: 0, gt: 0, lost: false, hs: 1, sit: 0, door: null };
    this.look(ag, type); this.agents.push(ag); return ag;
  }
  // pick a graph segment of a category list within [minD, RING] of the rider
  pickSeg(list, px, pz, minD, hotBias = false) {
    if (!list.length) return null;
    for (let i = 0; i < 24; i++) {
      const [k, rec] = list[(this.rand() * list.length) | 0], e = rec.cand[list.t][(this.rand() * rec.cand[list.t].length) | 0], d = Math.hypot(e[1] - px, e[2] - pz); if (d < minD || d > RING) continue;
      if (hotBias && this.rand() > 0.18 + 0.82 * this.hot(e[1], e[2])) continue;
      return [k, e[0], e[1], e[2]];
    }
    return null;
  }
  placeOnSeg(ag, c) {
    const rec = this.segs.get(c[0]); if (!rec) return false;
    ag.mode = 'line'; ag.k = c[0]; ag.s = c[1]; ag.t = this.rand(); ag.dir = this.rand() < 0.5 ? 1 : -1;
    const cat = rec.cat[c[1]], hw = rec.a[c[1] * 8 + 7];
    const base = ag.type === 'skater' || ag.type === 'cyclist' || ag.type === 'ebike' ? 0.55 : ag.type === 'jogger' ? 0.95 : 1;
    ag.lane = Math.min(hw - 0.2, (LANE[cat] ?? 0.4) * base + (this.rand() - 0.5) * 0.25); ag.off = ag.lane;
    this.posLine(ag, rec, 0, 0);
    return true;
  }
  spawnDog(ag, breed) { ag.dog = this.dogs.spawn({ x: ag.x, z: ag.z, y: ag.y, yaw: ag.yaw, owner: ag, breed }); }
  spawnLineAgent(cat, px, pz, minD) {
    if (this.candDirty) this.rebuildCands();
    if (cat === 'trail') {
      const c = this.pickSeg(this.cand.trail, px, pz, minD); if (!c) return 0;
      let r = this.rand() * MIX.reduce((s, m) => s + m[1], 0), type = 'walker'; for (const [t, w] of MIX) { if ((r -= w) < 0) { type = t; break; } }
      const ag = this.agent(type === 'dog' ? 'walker' : type, 'trail', 0, 0); if (!this.placeOnSeg(ag, c)) { this.kill(ag); return 0; }
      if (type === 'dog') this.spawnDog(ag);
      if (ag.shape === 5) ag.v0 = rr(SPEED.senior[0], SPEED.senior[1], this.rand());
      return 1;
    }
    if (cat === 'bike') {
      const c = this.rand() < 0.75 && this.cand.lane.length ? this.pickSeg(this.cand.lane, px, pz, minD) : this.pickSeg(this.cand.trail, px, pz, minD); if (!c) return 0;
      const ag = this.agent(this.rand() < 0.3 ? 'ebike' : 'cyclist', 'bike', 0, 0); if (!this.placeOnSeg(ag, c)) { this.kill(ag); return 0; } return 1;
    }
    // sidewalk
    const c = this.pickSeg(this.cand.walk, px, pz, minD, true); if (!c) return 0;
    const r = this.rand(), ag = this.agent('walker', 'sidewalk', 0, 0); if (!this.placeOnSeg(ag, c)) { this.kill(ag); return 0; }
    if (ag.shape === 5) ag.v0 = rr(SPEED.senior[0], SPEED.senior[1], this.rand());
    let n = 1;
    if (r < DOG_SIDEWALK) this.spawnDog(ag); else if (r < DOG_SIDEWALK + 0.08 && c) n += this.addKid(ag);
    return n;
  }
  addKid(parent) {
    const kid = this.agent('kid', parent.cat, parent.x, parent.z); kid.follow = parent; kid.mode = 'follow'; kid.v0 = parent.v0; kid.side = this.rand() < 0.5 ? -1 : 1; kid.x = parent.x; kid.z = parent.z; kid.y = parent.y; parent.kid = kid; parent.v0 = Math.min(parent.v0, 1.0); return 1;
  }
  spawnPark(px, pz, minD) {
    const near = this.parks.filter(p => p.b[0] < px + RING && p.b[2] > px - RING && p.b[1] < pz + RING && p.b[3] > pz - RING); if (!near.length) return 0;
    for (let i = 0; i < 12; i++) {
      const p = this.pick(near), a = this.rand() * 6.283, r = minD + this.rand() * (RING - minD), x = px + Math.cos(a) * r, z = pz + Math.sin(a) * r;
      if (!p.r.length || !inPoly(p.r[0], x, z) || !this.walkable(x, z) || !this.world.tiles.has(Math.floor(x / 256) + '_' + Math.floor(z / 256))) continue;
      const roll = this.rand(); let type = 'walker';
      if (roll > 0.85) type = 'sitter'; else if (roll > 0.7) type = 'phone'; else if (roll > 0.55) type = 'parent';
      const ag = this.agent(type === 'sitter' || type === 'phone' ? 'walker' : type, 'park', x, z); ag.cat = 'park'; ag.park = p; ag.mode = 'free'; ag.v0 = rr(SPEED.park[0], SPEED.park[1], this.rand()); ag.wait = this.rand() * 5; ag.gx = x; ag.gz = z; ag.gy = 0; ag.gt = 0;
      if (type === 'sitter') { const b = this.benchNear(x, z, 40); if (!b) { ag.mode = 'free'; ag.wait = 4; } else { this.sitAt(ag, b, POSE.SIT, this.rand() < 0.4 ? 1 : 0); } }
      else if (type === 'phone') { ag.mode = 'still'; ag.pose = POSE.PHONE; ag.wait = 20 + this.rand() * 40; ag.yaw = this.rand() * 6.28; }
      let n = 1;
      if (type === 'parent') { ag.type = 'parent'; ag.v0 = rr(SPEED.parent[0], SPEED.parent[1], this.rand()); n += this.addKid(ag); ag.kid.mode = 'follow'; }
      if (ag.mode === 'free' && ag.type === 'walker' && this.rand() < DOG_PARK) this.spawnDog(ag);   // 40 % of park visitors walk a dog
      return n;
    }
    return 0;
  }
  benchNear(x, z, r, free = true) {
    let best = null, bd = r * r;
    for (const a of this.benches.values()) for (let i = 0; i < a.length; i += 5) { const dx = a[i] - x, dz = a[i + 2] - z, d = dx * dx + dz * dz; if (d < bd && (!free || !a[i + 4])) { bd = d; best = [a, i]; } }
    return best;
  }
  sitAt(ag, b, pose, amp) { const [a, i] = b; a[i + 4] = 1; ag.bench = b; ag.mode = 'sit'; ag.x = a[i]; ag.z = a[i + 2]; ag.y = a[i + 1] + 0.02; ag.yaw = a[i + 3]; ag.pose = pose; ag.amp = amp; ag.wait = 40 + this.rand() * 120; ag.gy = ag.y; }
  spawnPatio(px, pz, minD) {
    const free = []; for (const l of this.tables.values()) for (const t of l) if (!t.occ) { const d = Math.hypot(t.x - px, t.z - pz); if (d >= minD && d < RING) free.push(t); }
    if (!free.length) return 0;
    const tb = this.pick(free); tb.occ = 1; let n = 0; const two = this.rand() < 0.75;
    for (const s of two ? [-1, 1] : [this.rand() < 0.5 ? -1 : 1]) {
      const ag = this.agent('diner', 'patio', 0, 0), tx = Math.cos(tb.yaw) * 0.95 * s, tz = -Math.sin(tb.yaw) * 0.95 * s; ag.mode = 'sit'; ag.table = tb;
      ag.x = tb.x + tx; ag.z = tb.z + tz; ag.y = tb.y + 0.03; ag.gy = ag.y; ag.yaw = Math.atan2(-tx, -tz); ag.pose = POSE.SIT; ag.amp = this.rand() < 0.3 ? 1 : 0; ag.wait = 1e9; n++;
    }
    return n;
  }
  spawnShop(px, pz, minD) {
    const ds = this.doorsNear(px, pz, RING).filter(d => !d.occ && Math.hypot(d.x - px, d.z - pz) >= minD); if (!ds.length) return 0;
    const d = this.pick(ds), ag = this.agent('walker', 'shop', d.x + d.nx * 1.0, d.z + d.nz * 1.0); d.occ = 1; ag.door = d; ag.mode = 'still'; ag.pose = this.rand() < 0.3 ? POSE.PHONE : POSE.IDLE; ag.yaw = Math.atan2(-d.nx, -d.nz); ag.wait = 25 + this.rand() * 55; ag.gy = 0; ag.gt = 0; ag.browser = true; return 1;
  }
  spawnYard(px, pz, minD) {
    const ys = []; for (const l of this.yards.values()) for (const y of l) if (!y.occ) { const d = Math.hypot(y.x - px, y.z - pz); if (d >= minD && d < RING) ys.push(y); }
    if (!ys.length) return 0; const y = this.pick(ys); y.occ = 1;
    const ag = this.agent('yarddog', 'yard', y.x, y.z); ag.mode = 'yard'; ag.spot = y; ag.dog = this.dogs.spawn({ x: y.x, z: y.z, y: this.hf.at(y.x, y.z), yaw: this.rand() * 6.28, home: { x: y.x, z: y.z } }); ag.hidden = true; return 1;
  }
  kill(ag) {
    if (ag.dead) return; ag.dead = true;
    if (ag.dog) this.dogs.kill(ag.dog); if (ag.table) { ag.table.occ = 0; ag.table = null; }
    if (ag.door) ag.door.occ = 0; if (ag.spot) ag.spot.occ = 0; if (ag.bench) { ag.bench[0][ag.bench[1] + 4] = 0; ag.bench = null; }
    if (ag.kid) this.kill(ag.kid); if (ag.npc) this.npcs.delete(ag.npc.id);
  }
  // desired agents per category near the rider (crowd.gd targets())
  targets(px, pz) {
    const h = this.hot(px, pz), dtNear = h > 0.25, C = this.cand, hour = this.hour;
    const avail = { trail: C.trail.length ? 1 : 0, sidewalk: C.walk.length ? 1 : 0, bike: C.lane.length || C.trail.length ? 1 : 0, patio: 0, park: 0, shop: 0, yard: 0 };
    for (const l of this.tables.values()) for (const t of l) if (Math.hypot(t.x - px, t.z - pz) < RING) { avail.patio = 1; break; }
    avail.park = this.parks.some(p => p.b[0] < px + RING && p.b[2] > px - RING && p.b[1] < pz + RING && p.b[3] > pz - RING) ? 1 : 0;
    avail.shop = this.doorsNear(px, pz, RING).length ? 1 : 0;
    let yc = 0; for (const l of this.yards.values()) yc += l.length; avail.yard = yc && avail.sidewalk && h < 0.4 ? 1 : 0;
    let tot = 0; for (const k in SHARE) tot += SHARE[k] * avail[k];
    const boost = { trail: 1 + 0.4 * h, sidewalk: 1 + (HOT_MULT - 1) * h, patio: 1 + (HOT_MULT - 1) * h * 0.9, park: 1 + 1.5 * h, shop: 1 + (HOT_MULT - 1) * h, bike: 1 + 0.8 * h, yard: 1 };
    if (inH(hour, 1, 5)) for (const k in boost) boost[k] = 1;
    const q = this.quality === 'Basic' ? 'Basic' : this.quality === 'Ultra' ? 'Ultra' : this.quality === 'Low' || this.mobile ? 'Low' : 'High', mob = this.mobile ? 0.6 : 1, budget = Math.round(BUDGET[q] * mob), maxA = Math.round(MAX_AGENTS[q] * mob) * Math.min(1, this.weatherCrowd + 0.15);
    const out = {}; let sum = 0;
    for (const k in SHARE) { const v = budget * SHARE[k] * avail[k] / Math.max(tot, 0.01) * busy(k, hour, this.day, this.season, dtNear) * boost[k] * (avail.trail && h <= 0.25 && k === 'trail' ? 1.1 : 1) * Math.min(1, this.weatherCrowd + 0.1); out[k] = v; sum += v; }
    const cs = Math.min(1, maxA / Math.max(sum, 1)); for (const k in out) out[k] = Math.round(out[k] * cs);
    out.yard = Math.min(out.yard, q === 'High' ? 6 : 4); if (this.quality === 'off') for (const k in out) out[k] = 0;
    return out;
  }
  doCensus(px, pz, fill) {
    const by = {}; for (const ag of this.agents) { if (ag.dead) continue; if (!ag.npc && !ag.follow && Math.hypot(ag.x - px, ag.z - pz) > RING + 20 && (!ag.hidden || ag.type === 'yarddog')) { this.kill(ag); continue; } if (ag.follow || ag.npc) continue; by[ag.cat] = (by[ag.cat] || 0) + 1; }
    for (const ag of this.agents) if (ag.follow && !ag.dead) by[ag.cat] = (by[ag.cat] || 0) + 1;
    const want = this.targets(px, pz);
    for (const cat in want) {
      let have = by[cat] || 0, w = want[cat];
      if (have > w) {
        const mine = this.agents.filter(a => a.cat === cat && !a.dead && !a.follow && !a.npc).sort((a, b) => Math.hypot(b.x - px, b.z - pz) - Math.hypot(a.x - px, a.z - pz));
        for (const a of mine) { if (have <= w) break; if (a.hidden && a.type !== 'yarddog' ? false : (fill || Math.hypot(a.x - px, a.z - pz) > NEAR * 0.6)) { have -= 1 + (a.kid ? 1 : 0); this.kill(a); } }
      }
      let tries = fill ? 60 : 8; const minD = fill ? 0 : SPAWN_MIN;
      while (have < w && tries-- > 0) {
        have += cat === 'trail' || cat === 'sidewalk' || cat === 'bike' ? this.spawnLineAgent(cat, px, pz, minD) : cat === 'patio' ? this.spawnPatio(px, pz, minD) : cat === 'park' ? this.spawnPark(px, pz, minD) : cat === 'shop' ? this.spawnShop(px, pz, minD) : this.spawnYard(px, pz, minD);
      }
    }
    if (this.zones.size) zoneCensus(this, px, pz);   // events/zone.js
    if (this.agents.some(a => a.dead)) this.agents = this.agents.filter(a => !a.dead);
  }

  // ---- movement
  posLine(ag, rec, dt, px) {
    const a = rec.a, i = ag.s * 8, dx = a[i + 3] - a[i], dz = a[i + 5] - a[i + 2], L = Math.hypot(dx, dz) || 0.01, t = Math.min(1, Math.max(0, ag.t)), fx = dx / L * ag.dir, fz = dz / L * ag.dir;
    ag.fx = fx; ag.fz = fz; ag.x = a[i] + dx * t + -fz * ag.off; ag.z = a[i + 2] + dz * t + fx * ag.off; ag.y = a[i + 1] + (a[i + 4] - a[i + 1]) * t;
    const ty = Math.atan2(fx, fz); ag.yaw = dt ? ag.yaw + wrapA(ty - ag.yaw) * Math.min(1, dt * 8) : ty;
  }
  cats(ag) { return ag.type === 'cyclist' || ag.type === 'ebike' ? [CAT.LANE, CAT.TRAIL] : ag.type === 'skater' ? [CAT.TRAIL, CAT.LANE] : ag.cat === 'trail' ? [CAT.TRAIL, CAT.PLAZA] : [CAT.WALK, CAT.PLAZA]; }
  stepLine(ag, dt) {
    const rec = this.segs.get(ag.k); if (!rec || ag.lost) { this.kill(ag); return; }
    const a = rec.a, i = ag.s * 8, L = Math.hypot(a[i + 3] - a[i], a[i + 5] - a[i + 2]) || 0.01, hw = a[i + 7];
    let vt = ag.v0; if (ag.aside > 0) { ag.aside -= dt; vt *= 0.25; } if (ag.wave > 0) { ag.wave -= dt; vt = 0; }
    ag.v += (vt - ag.v) * Math.min(1, dt * 3);
    ag.t += ag.dir * ag.v * dt / L;
    if (ag.t > 1 || ag.t < 0) {
      const atEnd = ag.t > 1 ? 1 : 0, fx = ag.fx || 0, fz = ag.fz || 0, nk = this.nk(a[i + atEnd * 3], a[i + atEnd * 3 + 2]);
      const ok = this.cats(ag), all = (this.nodes.get(nk) || []).filter(e => !(e[0] === ag.k && e[1] === ag.s));
      let opts = all.filter(e => { const r = this.segs.get(e[0]); return r && ok.includes(r.cat[e[1]]); });
      if (!opts.length && ag.cat !== 'bike') opts = all.filter(e => { const r = this.segs.get(e[0]); return r && r.cat[e[1]] !== CAT.ROAD && r.cat[e[1]] !== CAT.LANE; });
      if (opts.length) {
        const ws = opts.map(e => { const r = this.segs.get(e[0]).a, j = e[1] * 8, sg = e[2] === 0 ? 1 : -1, ex = (r[j + 3] - r[j]) * sg, ez = (r[j + 5] - r[j + 2]) * sg, l = Math.hypot(ex, ez) || 1, c = (ex * fx + ez * fz) / l; return c > 0.35 ? 4 : c > -0.5 ? 1 : 0.06; });
        let r = this.rand() * ws.reduce((s, w) => s + w, 0), pick = opts[0]; for (let n = 0; n < opts.length; n++) { if ((r -= ws[n]) < 0) { pick = opts[n]; break; } }
        ag.k = pick[0]; ag.s = pick[1]; ag.dir = pick[2] === 0 ? 1 : -1; ag.t = pick[2] === 0 ? 0.001 : 0.999;
        const nr = this.segs.get(pick[0]), nhw = nr.a[pick[1] * 8 + 7]; ag.lane = Math.min(nhw - 0.2, Math.abs(ag.lane)); 
      } else { ag.dir = -ag.dir; ag.t = Math.min(1, Math.max(0, ag.t)); }
    }
    // lane keeping (right hand), a shift left while overtaking, a nudge from the bell
    let tgt = Math.min(hw - 0.2, ag.lane); if (ag.ovT > 0) { ag.ovT -= dt; tgt = -Math.min(hw - 0.2, 0.55 + Math.abs(ag.lane) * 0.2); } tgt += ag.push; if (ag.push) ag.push *= Math.max(0, 1 - dt * 0.5);
    tgt = Math.max(-hw + 0.15, Math.min(hw - 0.15, tgt)); const dd = tgt - ag.off; ag.off += Math.sign(dd) * Math.min(Math.abs(dd), 1.6 * dt);
    const r2 = this.segs.get(ag.k); if (r2) this.posLine(ag, r2, dt);
    ag.moving = ag.v > 0.15;
    ag.amp += ((ag.moving ? 1 : 0) - ag.amp) * Math.min(1, dt * 5);
    if (ag.type === 'jogger') ag.pose = POSE.WALK; else if (ag.type === 'cyclist' || ag.type === 'ebike') ag.pose = POSE.RIDE; else if (ag.type === 'skater') ag.pose = POSE.SKATE; else ag.pose = ag.moving || ag.amp > 0.1 ? POSE.WALK : (ag.wave > 0 ? POSE.WAVE : POSE.IDLE);
    if (ag.wave > 0) ag.pose = POSE.WAVE;
    ag.gy = ag.y;
  }
  stepFollow(ag, dt) {
    const p = ag.follow; if (!p || p.dead) { this.kill(ag); return; }
    if (p.hidden || !p.active) { ag.hidden = true; return; } ag.hidden = false;
    const fx = Math.sin(p.yaw), fz = Math.cos(p.yaw), tx = p.x - fx * 0.95 + fz * (ag.side || 1) * 0.55, tz = p.z - fz * 0.95 - fx * (ag.side || 1) * 0.55;
    const dx = tx - ag.x, dz = tz - ag.z, d = Math.hypot(dx, dz);
    if (d > 6) { ag.x = tx; ag.z = tz; } else { const sp = Math.min(2.4, d * 2.5 + p.v * 0.8), k = d > 1e-3 ? Math.min(d, sp * dt) / d : 0; ag.x += dx * k; ag.z += dz * k; ag.v = d > 0.08 ? sp : 0; }
    ag.yaw += wrapA(p.yaw - ag.yaw) * Math.min(1, dt * 4); ag.y += (p.y - ag.y) * Math.min(1, dt * 8); ag.gy = ag.y;
    ag.moving = ag.v > 0.15; ag.amp += ((ag.moving ? 1.1 : 0) - ag.amp) * Math.min(1, dt * 5); ag.pose = ag.wave > 0 ? POSE.WAVE : ag.moving ? POSE.WALK : POSE.IDLE; if (ag.wave > 0) ag.wave -= dt;
  }
  groundY(ag, dt) { ag.gt -= dt; if (ag.gt <= 0) { ag.gt = 0.3; ag.gy = this.world.groundAt(ag.x, ag.z, (ag.gy || this.hf.at(ag.x, ag.z)) + 1.5); } ag.y += (ag.gy - ag.y) * Math.min(1, dt * 10); if (!ag.gInit) { ag.gInit = 1; ag.y = ag.gy; } }
  stepFree(ag, dt, px, pz) {
    if (ag.mode === 'still') { ag.wait -= dt; ag.v = 0; ag.amp += (0 - ag.amp) * Math.min(1, dt * 5); this.groundY(ag, dt); if (ag.wave > 0) { ag.wave -= dt; ag.pose = POSE.WAVE; } else if (ag.pose === POSE.WAVE) ag.pose = POSE.IDLE;
      if (ag.wait <= 0) { if (ag.browser) { this.leaveDoor(ag, ag.door); } else if (ag.npc) { ag.mode = 'free'; ag.wait = 0; } else { ag.mode = 'free'; ag.wait = 0; ag.pose = POSE.WALK; } } return; }
    if (ag.mode === 'sit') { ag.v = 0; ag.wait -= dt; ag.amp = ag.amp; if (ag.wave > 0) { ag.wave -= dt; } if (ag.wait <= 0 && ag.bench) { ag.bench[0][ag.bench[1] + 4] = 0; ag.bench = null; ag.mode = 'free'; ag.pose = POSE.WALK; ag.wait = 0; ag.amp = 0; } return; }
    if (ag.mode === 'door_in') {
      const d = ag.door, tx = ag.window ? d.x + d.nx * 1.0 : d.x, tz = ag.window ? d.z + d.nz * 1.0 : d.z, dx = tx - ag.x, dz = tz - ag.z, dist = Math.hypot(dx, dz), sp = Math.max(0.9, ag.v0);
      if (dist < 0.35 && ag.window) { ag.mode = 'still'; ag.browser = true; ag.pose = this.rand() < 0.3 ? POSE.PHONE : POSE.IDLE; ag.yaw = Math.atan2(-d.nx, -d.nz); ag.wait = rr(6, 16, this.rand()); ag.window = false; this.stats.shopVisits++; return; }
      if (dist < 0.35) { ag.hidden = true; ag.mode = 'inside'; ag.inside = rr(12, 70, this.rand()); this.stats.shopVisits++; return; }
      ag.x += dx / dist * Math.min(dist, sp * dt); ag.z += dz / dist * Math.min(dist, sp * dt); ag.yaw += wrapA(Math.atan2(dx, dz) - ag.yaw) * Math.min(1, dt * 8); ag.v = sp; ag.amp += (1 - ag.amp) * Math.min(1, dt * 5); ag.pose = POSE.WALK; this.groundY(ag, dt); return;
    }
    if (ag.mode === 'inside') { ag.inside -= dt; if (ag.inside <= 0) { const d = ag.door; d.occ = 0; ag.hidden = false; ag.x = d.x + d.nx * 0.5; ag.z = d.z + d.nz * 0.5; ag.yaw = Math.atan2(d.nx, d.nz); ag.mode = 'door_out'; ag.gInit = 0; ag.gt = 0; ag.v = 0; } return; }
    if (ag.mode === 'door_out') {
      const d = ag.door, dx = d.px - ag.x, dz = d.pz - ag.z, dist = Math.hypot(dx, dz), sp = Math.max(0.9, ag.v0);
      if (dist < 0.4) { const rec = this.segs.get(d.k); if (rec && !ag.lost) { ag.mode = 'line'; ag.k = d.k; ag.s = d.s; ag.t = d.u; ag.dir = this.rand() < 0.5 ? 1 : -1; ag.off = 0; ag.lane = Math.min(rec.a[d.s * 8 + 7] - 0.2, 0.34); ag.shopT = rr(12, 40, this.rand()); ag.door = null; ag.cat = 'sidewalk'; } else this.kill(ag); return; }
      ag.x += dx / dist * Math.min(dist, sp * dt); ag.z += dz / dist * Math.min(dist, sp * dt); ag.yaw += wrapA(Math.atan2(dx, dz) - ag.yaw) * Math.min(1, dt * 8); ag.v = sp; ag.amp += (1 - ag.amp) * Math.min(1, dt * 5); ag.pose = POSE.WALK; this.groundY(ag, dt); return;
    }
    if(ag.npc?.story){ag.v=0;ag.pose=ag.wave>0?POSE.WAVE:POSE.IDLE;ag.wave=Math.max(0,ag.wave-dt);this.groundY(ag,dt);return;}
    // free wander toward a goal (parks, named residents): stop and look around between goals; never into buildings, water or steep ground
    if (ag.wait > 0) { ag.wait -= dt; ag.v = 0; ag.amp += (0 - ag.amp) * Math.min(1, dt * 5); ag.pose = ag.wave > 0 ? POSE.WAVE : POSE.IDLE; if (ag.wave > 0) ag.wave -= dt; this.groundY(ag, dt); return; }
    const dx = ag.gx - ag.x, dz = ag.gz - ag.z, dist = Math.hypot(dx, dz);
    if (dist < 0.6) { ag.wait = rr(2, 7, this.rand()); this.newGoal(ag); return; }
    const sp = ag.v0 * (ag.aside > 0 ? 0.3 : 1), st = Math.min(dist, sp * dt), nx = ag.x + dx / dist * st, nz = ag.z + dz / dist * st;
    if (ag.aside > 0) ag.aside -= dt;
    if (!this.walkable(nx, nz) || Math.abs(this.hf.at(nx, nz) - this.hf.at(ag.x, ag.z)) > 0.5 * Math.max(0.05, st) + 0.15) { this.newGoal(ag); ag.wait = 0.5; return; }
    ag.x = nx; ag.z = nz; ag.yaw += wrapA(Math.atan2(dx, dz) - ag.yaw) * Math.min(1, dt * 6); ag.v = sp; ag.amp += (1 - ag.amp) * Math.min(1, dt * 5); ag.pose = POSE.WALK; this.groundY(ag, dt);
  }
  newGoal(ag) {
    for (let i = 0; i < 8; i++) {
      let gx, gz; if (ag.npc) { const a = this.rand() * 6.283, r = this.rand() * 15; gx = ag.home[0] + Math.cos(a) * r; gz = ag.home[1] + Math.sin(a) * r; } else { const a = this.rand() * 6.283, r = 4 + this.rand() * 22; gx = ag.x + Math.cos(a) * r; gz = ag.z + Math.sin(a) * r; if (ag.park && ag.park.r.length && !inPoly(ag.park.r[0], gx, gz)) continue; }
      if (!this.walkable(gx, gz)) continue; ag.gx = gx; ag.gz = gz; return;
    }
    ag.gx = ag.x; ag.gz = ag.z;
  }
  leaveDoor(ag, d) { if (d) d.occ = 0; const rec = d && this.segs.get(d.k); if (!rec) { this.kill(ag); return; } ag.browser = false; ag.mode = 'door_out'; ag.door = d; ag.v = ag.v0; }
  tryShop(ag) {
    if (ag.dog || ag.kid || ag.shape === 4) return;
    const ds = this.doorsNear(ag.x, ag.z, SHOP_DOOR_R).filter(d => !d.occ && (d.nx * (ag.x - d.x) + d.nz * (ag.z - d.z)) > 0); if (!ds.length) return;
    const d = this.pick(ds); d.occ = 1; ag.door = d; ag.mode = 'door_in'; ag.v0 = Math.max(ag.v0, 1.1); ag.push = 0; ag.window = this.rand() < 0.4;   // 40 %: a window shopper who looks and moves on
  }

  // ---- bell: people step aside, some wave (Bell B: player.onBell -> crowd.bell)
  bell(px, pz, heading) {
    const hx = Math.sin(heading), hz = -Math.cos(heading); this.stats.bells++;
    for (const ag of this.agents) {
      if (ag.dead || ag.hidden || ag.type === 'yarddog') continue;
      const dx = ag.x - px, dz = ag.z - pz, d = Math.hypot(dx, dz); if (d > 15 || d < 0.01) continue;
      const ahead = (dx * hx + dz * hz) / d; if (ahead < 0.3 && d > 4) continue;
      const side = (dx * -hz + dz * hx) >= 0 ? 1 : -1;   // which side of the rider's line they stand on
      ag.aside = 2.4 + this.rand(); this.stats.bellReactions++;
      if (ag.mode === 'line') { const fx = ag.fx || 0, fz = ag.fz || 0, rx = -fz, rz = fx; const away = (rx * (dx / d) + rz * (dz / d)) >= 0 ? 1 : -1; ag.push = away * 0.9; }
      else if (ag.mode === 'free' || ag.mode === 'still' || ag.mode === 'follow') { ag.x += -hz * side * 0.9; ag.z += hx * side * 0.9; }
      if (d < 10 && this.rand() < 0.4 && ag.mode !== 'sit' && ag.type !== 'cyclist' && ag.type !== 'ebike' && ag.type !== 'skater') ag.wave = 1.8 + this.rand();
      if (ag.npc && d < 8) this.say(ag, this.pick(['Hey there!', 'Well hello!', 'Ring ring!', 'Oh, hi!']), 2.5);
    }
  }

  // ---- speech bubbles / name tags (sprites, pooled)
  makeLabel(text, style = 0) {
    const c = document.createElement('canvas'), g = c.getContext('2d'); c.width = 256; c.height = 64; g.font = '600 26px "Source Sans 3", system-ui, sans-serif'; const w = Math.min(244, g.measureText(text).width + 24);
    g.fillStyle = style ? 'rgba(255,252,244,0.95)' : 'rgba(30,36,40,0.72)'; const x = (256 - w) / 2; g.beginPath(); g.roundRect(x, 8, w, 46, 14); g.fill();
    g.fillStyle = style ? '#25303a' : '#f6f3ea'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(text, 128, 32);
    const tex = new THREE.CanvasTexture(c); tex.colorSpace = THREE.SRGBColorSpace; const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: tex, transparent: true, depthTest: false, depthWrite: false })); sp.scale.set(2.6, 0.65, 1); sp.renderOrder = 20; sp.frustumCulled = false; this.scene.add(sp); return sp;
  }
  say(ag, text, secs = 3) {
    if (typeof document === 'undefined' || this.bubbles.length > 3) return;
    const sp = this.makeLabel(text, 1); this.bubbles.push({ sp, ag, t: secs });
  }
  updateBubbles(dt) {
    for (let i = this.bubbles.length - 1; i >= 0; i--) {
      const b = this.bubbles[i]; b.t -= dt;
      if (b.t <= 0 || b.ag.dead) { this.scene.remove(b.sp); b.sp.material.map.dispose(); b.sp.material.dispose(); this.bubbles.splice(i, 1); continue; }
      b.sp.position.set(b.ag.x, b.ag.y + 2.25 * b.ag.hs, b.ag.z);
    }
  }
  // name tags for named residents within 14 m
  updateTags(px, pz) {
    const near = []; for (const ag of this.agents) if (ag.npc && !ag.hidden && !ag.dead && Math.hypot(ag.x - px, ag.z - pz) < 14) near.push(ag);
    near.sort((a, b) => Math.hypot(a.x - px, a.z - pz) - Math.hypot(b.x - px, b.z - pz)); near.length = Math.min(near.length, 4);
    for (const ag of near) { if (!ag.tag && typeof document !== 'undefined') ag.tag = this.makeLabel(ag.npc.name, 0); if (ag.tag) { ag.tag.visible = true; ag.tag.position.set(ag.x, ag.y + 2.02 * ag.hs, ag.z); } }
    for (const ag of this.agents) if (ag.tag && !near.includes(ag)) { if (ag.dead) { this.scene.remove(ag.tag); ag.tag.material.map.dispose(); ag.tag.material.dispose(); ag.tag = null; } else ag.tag.visible = false; }
  }

  // ---- named residents (npcs.json): stand at their scheduled place, wander 15 m, wave and greet within 6 m; dialogue is phase 3 (see the API below)
  slotOf(n) { for (const s of n.sched) if (this.hour >= s[0] && this.hour < s[1]) return s; return null; }
  refreshNpcs(px, pz, force = false) {
    if (!this.dataReady) return;
    for (const n of this.npcData) {
      if(n.requires && !((window.__story?.st.story_completed || window.__story?.st.done || []).includes(n.requires))) continue;
      const s = this.slotOf(n), at = s && s[2] != null ? [s[2], s[3]] : (!s && n.home ? n.home : null), key = at ? at[0] + ',' + at[1] : '', cur = this.npcs.get(n.id);
      if (cur && (cur.slot !== key || !at)) { this.kill(cur); this.npcs.delete(n.id); }
      if (!at || (this.npcs.has(n.id))) continue;
      if (Math.hypot(at[0] - px, at[1] - pz) > 300) continue;
      const rng = hash(n.id + key), x = at[0] + (n.story ? 3 : (hash(n.id + 'x') - 0.5) * 12), z = at[1] + (n.story ? 0 : (hash(n.id + 'z') - 0.5) * 12);
      if (!this.world.tiles.has(Math.floor(x / 256) + '_' + Math.floor(z / 256))) continue;
      const ag = this.agent('walker', 'npc', x, z); ag.npc = n; ag.slot = key; ag.home = at; ag.mode = 'free'; ag.wait = 1 + rng * 4; ag.gx = x; ag.gy = 0; ag.gt = 0; this.npcs.set(n.id, ag);
      this.dressNpc(ag, n); ag.v0 = n.age === 'senior' ? 0.85 : n.age === 'child' ? 1.0 : 1.2;
      const sit = this.rand() < 0.35 ? this.benchNear(x, z, 12) : null; if (sit) this.sitAt(ag, sit, POSE.SIT, 0);
      else { ag.gx = x; ag.gz = z; this.newGoal(ag); }
    }
  }
  dressNpc(ag, n) {
    const h = (s) => hash(n.id + s);
    ag.shape = n.age === 'child' ? 4 : n.age === 'senior' ? 5 : { slim: 0, average: 1, athletic: 2, sturdy: 3 }[n.body] ?? 1;
    ag.skin = (h('s') * 6) | 0; ag.pants = (h('p') * 8) | 0; ag.hair = n.age === 'senior' ? 6 + ((h('h') * 2) | 0) : (h('h') * 6) | 0;
    let f = 0; if (n.sex === 'female' && h('l') < 0.7) f |= FLAG.LONGHAIR; if (n.age === 'senior' && h('c') < 0.5) f |= FLAG.HAT; if (h('b') < 0.3) f |= FLAG.BAG;
    const o = n.outfit.toLowerCase(); let col = SHIRTS[(h('c') * SHIRTS.length) | 0];
    if (n.style === 'barista') col = '#e9e2cf'; else if (n.style === 'furman') { col = '#5b2a86'; f |= FLAG.BAG; } else if (n.style === 'gardener') { col = '#4c7a3a'; f |= FLAG.HAT; } else if (n.style === 'uniform') col = '#26365a';
    if (/vest|neon|running/.test(o)) { col = '#c9f24a'; f |= FLAG.SHORTS; } if (/hat|cap/.test(o)) f |= FLAG.HAT; if (/dress|skirt/.test(o) && n.sex === 'female') f |= FLAG.SKIRT; if (/jacket|coat|hoodie/.test(o)) f |= FLAG.JACKET; if (/backpack|bag/.test(o)) f |= FLAG.BAG;
    ag.flags = f; ag.col = new THREE.Color(col); ag.hs = SHAPE_HS[ag.shape] * (0.97 + h('z') * 0.06);
  }
  // API for the dialogue phase: [{id, name, x, y, z, data}] within r of a point, nearest first
  npcNear(x, z, r = 3) { const out = []; for (const ag of this.npcs.values()) { if (ag.dead || ag.hidden) continue; const d = Math.hypot(ag.x - x, ag.z - z); if (d < r) out.push({ id: ag.npc.id, name: ag.npc.name, x: ag.x, y: ag.y, z: ag.z, d, data: ag.npc }); } return out.sort((a, b) => a.d - b.d); }
  npcData_(id) { return this.npcData.find(n => n.id === id) || null; }
  greeting(id) { const n = this.npcData_(id); if (!n || !n.greet.length) return 'Hi!'; return n.greet[(Math.random() * n.greet.length) | 0]; }
  setTalking(id, on, toward) { const ag = this.npcs.get(id); if (!ag) return; ag.talking = !!on; if (on) { ag.mode = 'still'; ag.pose = POSE.IDLE; ag.wait = 1e9; if (toward) ag.yaw = Math.atan2(toward[0] - ag.x, toward[1] - ag.z); } else { ag.mode = 'free'; ag.wait = 1; } }
  npcGreet(ag, px, pz, dt) {
    const d = Math.hypot(ag.x - px, ag.z - pz);
    if (d < 6 && !ag.talking && ag.mode !== 'sit') {
      if (ag.mode !== 'still') { ag.mode = 'still'; ag.wait = 3; } ag.yaw += wrapA(Math.atan2(px - ag.x, pz - ag.z) - ag.yaw) * Math.min(1, dt * 4); ag.wave = Math.max(ag.wave, 0.2); ag.pose = POSE.WAVE;
      if (!ag.greeted) { ag.greeted = true; const text = ag.npc.name + ': ' + this.greeting(ag.npc.id); window.dispatchEvent(new CustomEvent('srs:toast', { detail: { text } })); window.dispatchEvent(new CustomEvent('srs:npc-greet', { detail: { id: ag.npc.id, name: ag.npc.name, text } })); }
    } else if (d > 9) ag.greeted = false;
    else if (ag.mode === 'still' && d >= 6 && !ag.talking) ag.wait = Math.min(ag.wait, 0.4);
  }

  // ------------------------------------------------------------------------------------------ frame
  setClock(hour, season, day) { this.hour = hour; if (season) this.season = season; if (day != null) this.day = day; }
  update(dt, px, pz, time, hour) {
    if (!this.ready) return;
    const t0 = performance.now(); this.time = time; if (hour != null) this.hour = hour;
    if (!this.segs.size) return;
    this.updateCars(dt, px, pz);
    if (this.nPed > 0 && this.render) { this.updatePeople(dt, px, pz); this.updateProps(px, pz); }
    this.stats.ms = performance.now() - t0;
  }
  updatePeople(dt, px, pz) {
    const t0 = performance.now(); const R = this.render;
    if (this.candDirty) this.rebuildCands();
    if (this.dataReady && this.doorQueue.length) { const t1 = performance.now(); while (this.doorQueue.length && performance.now() - t1 < 1.2) this.processDoors(this.doorQueue.shift()); this.stats.doorMs = (this.stats.doorMs || 0) + performance.now() - t1; }
    this.fillT = (this.fillT || 0) + dt;
    if (this.fill) { if ((this.dataReady && !this.doorQueue.length && this.cand.walk.length) || this.fillT > 8) { this.doCensus(px, pz, true); this.fill = false; this.census = 0.5; this.lastC = [px, pz]; } }
    else { this.census -= dt; if (!this.lastC) this.lastC = [px, pz]; if (Math.hypot(px - this.lastC[0], pz - this.lastC[1]) > 250) { this.fill = true; this.fillT = 6; } if (this.census <= 0) { this.census = 0.5; this.doCensus(px, pz, false); this.lastC = this.lastC || [px, pz]; } }
    this.npcT -= dt; if (this.npcT <= 0) { this.npcT = 2; this.refreshNpcs(px, pz); }
    // 4 Hz: overtaking checks / shop timers (agents share a per-segment list)
    this.grid4 -= dt;
    if (this.grid4 <= 0) {
      this.grid4 = 0.25; this.segAgents.clear();
      for (const ag of this.agents) if (ag.mode === 'line' && !ag.dead) { const key = ag.k + ':' + ag.s; let l = this.segAgents.get(key); if (!l) this.segAgents.set(key, l = []); l.push(ag); }
      for (const l of this.segAgents.values()) if (l.length > 1) for (const a of l) {
        if (a.ovT > 0 || a.type === 'walker' && a.v0 < 1.6 && a.cat !== 'bike') continue; const rec = this.segs.get(a.k); if (!rec) continue; const L = Math.hypot(rec.a[a.s * 8 + 3] - rec.a[a.s * 8], rec.a[a.s * 8 + 5] - rec.a[a.s * 8 + 2]) || 1;
        for (const b of l) { if (b === a || b.dir !== a.dir || b.v0 >= a.v0 - 0.5) continue; const gap = (b.t - a.t) * a.dir * L; if (gap > 0.5 && gap < 6.5) { a.ovT = 1.7 + gap * 0.2; if ((a.type === 'cyclist' || a.type === 'ebike') && this.rand() < 0.5 && Math.hypot(a.x - px, a.z - pz) < 30) this.say(a, this.pick(['On your left!', 'Passing on your left!', 'Bell bell!']), 2.2); break; } }
      }
    }
    R.begin(); const D = this.dogs;
    let far = 0, near = 0, hidden = 0;
    for (const ag of this.agents) {
      if (ag.dead) continue;
      if (ag.mode === 'line') this.stepLine(ag, dt); else if (ag.mode === 'follow') this.stepFollow(ag, dt); else if (ag.mode === 'yard') { continue; } else if (ag.mode === 'zone') stepZone(this, ag, dt); else this.stepFree(ag, dt, px, pz);
      if (ag.dead) continue;
      if (ag.hidden) { hidden++; continue; }
      if (ag.npc) this.npcGreet(ag, px, pz, dt);
      if (ag.mode === 'line') { ag.shopT -= dt; if (ag.shopT <= 0 && ag.cat === 'sidewalk' && (ag.type === 'walker') && this.doors.size) { ag.shopT = rr(12, 40, this.rand()); if (this.rand() < 0.5) this.tryShop(ag); else ag.shopT = rr(8, 20, this.rand()); } }
      const dx = ag.x - px, dz = ag.z - pz, d2 = dx * dx + dz * dz;
      if (d2 > 420 * 420) { if (ag.mode !== 'sit' && !ag.npc) this.kill(ag); continue; }
      if (this.obst && d2 < 144 && ag.mode !== 'sit') { const cyc = ag.type === 'cyclist' || ag.type === 'ebike'; if (cyc) this.obst.add(ag.x, ag.z, ag.y, 0.4, 1.0, Math.sin(ag.yaw), Math.cos(ag.yaw), 1.8); else this.obst.add(ag.x, ag.z, ag.y, 0.24, 0.24, Math.sin(ag.yaw), Math.cos(ag.yaw), 1.8); }
      const lim = this.quality === 'Basic' ? 80 : this.quality === 'Low' ? 150 : 190; if (d2 > lim * lim) continue;
      ag.near = ag.near ? d2 < 58 * 58 : d2 < NEAR * NEAR;
      const cyc = ag.type === 'cyclist' || ag.type === 'ebike', sk = ag.type === 'skater', jog = ag.type === 'jogger';
      let speed, amp = ag.amp, pose = ag.pose;
      if (cyc) { speed = Math.max(0.1, ag.v / 5); amp = 1; } else if (sk) { speed = Math.max(0.1, ag.v / 4); amp = 1; }
      else if (ag.pose === POSE.WALK) { speed = jog ? ag.v / 2.1 : ag.v / 1.5; amp = (jog ? 1.6 : 1) * Math.min(1.05, ag.amp); if (ag.follow && ag.type === 'kid') speed *= 1.25; }
      else if (pose === POSE.SIT || pose === POSE.PHONE) { speed = 0.3; amp = ag.amp; } else speed = 0.3;
      if ((cyc || sk) && ag.v < 0.3) speed = 0;
      const set = R.set(ag.shape, ag.near, cyc); const yy = ag.y + (ag.mode === 'sit' ? 0 : 0.0);
      set.add(ag.x, yy, ag.z, ag.yaw, ag.hs * (cyc ? 1 : 1), ag.col, ag.ph, speed, pose, amp, ag.pants, ag.hair, ag.skin, ag.flags);
      ag.near ? near++ : far++;
    }
    R.end();
    if (this.dogs) this.dogs.update(dt, px, pz, (x, z, y) => this.world.groundAt(x, z, y + 1.5));
    this.updateBubbles(dt); this.updateTags(px, pz);
    this.stats.pedFar = far; this.stats.pedNear = near; this.stats.hidden = hidden; this.stats.dogs = this.dogs ? this.dogs.stats.dogs : 0; this.stats.agents = this.agents.length; this.stats.npcs = this.npcs.size;
    if (this.wild) this.wild.update(dt, px, pz, this.hour, this.season);
    this.stats.peopleMs = performance.now() - t0;
  }

  // ------------------------------------------------------------------------------------------ cars (ambient road traffic; the traffic module supersedes this when active)
  spawnCar(ag, px, pz, minD, maxD) {
    const keys = [...this.segs.keys()].filter(k => !k.endsWith('L'));
    for (let tries = 0; tries < 12; tries++) {
      const k = keys[(this.rand() * keys.length) | 0]; if (!k) return false;
      const rec = this.segs.get(k), list = rec.car; if (!list.length) continue;
      const s = list[(this.rand() * list.length) | 0], a = rec.a, i = s * 8;
      const x = (a[i] + a[i + 3]) / 2, z = (a[i + 2] + a[i + 5]) / 2, d = Math.hypot(x - px, z - pz);
      if (d < minD || d > maxD) continue;
      ag.k = k; ag.s = s; ag.t = this.rand(); ag.dir = this.rand() < 0.5 ? 1 : -1;
      const r = this.rand(); ag.hue = this.rand();
      ag.type = r < 0.42 ? 0 : r < 0.68 ? 1 : r < 0.86 ? 2 : r < 0.96 ? 3 : (r < 0.985 ? 4 : 5);
      ag.spd = ag.type >= 4 ? 5.5 + this.rand() * 2 : 7 + this.rand() * 5;
      ag.off = Math.min(1.9, Math.max(1.1, a[i + 7] * 0.5));
      const c = ['#c95a4c', '#4f78b8', '#e2b94a', '#f1eee4', '#454a52', '#5b9a72', '#aab2ba', '#d98a4a', '#7c5aa8'][(ag.hue * 9) | 0];
      ag.col = ag.type === 4 ? new THREE.Color('#fbfaf2') : ag.type === 5 ? new THREE.Color('#ffffff') : new THREE.Color(c);
      return true;
    }
    return false;
  }
  updateCars(dt, px, pz) {
    if (!this.cars.length) return;
    for (let n = 0; n < 8 && this.carAgents.length < this.nCar; n++) this.carAgents.push({ active: false });
    for (const c of this.cars) c.n = 0;
    for (const ag of this.carAgents) {
      if (!ag.active) { if (this.spawnCar(ag, px, pz, 15, 380)) ag.active = true; else continue; }
      const rec = this.segs.get(ag.k);
      if (!rec) { ag.active = false; continue; }
      const a = rec.a, i = ag.s * 8, dx = a[i + 3] - a[i], dz = a[i + 5] - a[i + 2], L = Math.hypot(dx, dz) || 0.01;
      ag.t += ag.dir * ag.spd * dt / L;
      if (ag.t > 1 || ag.t < 0) {
        const atEnd = ag.t > 1 ? 1 : 0, nk = this.nk(a[i + atEnd * 3], a[i + atEnd * 3 + 2]);
        const opts = (this.nodes.get(nk) || []).filter(e => !(e[0] === ag.k && e[1] === ag.s)).filter(e => { const r = this.segs.get(e[0]); return r && r.a[e[1] * 8 + 6] === 0; });
        if (opts.length) { const e = opts[(this.rand() * opts.length) | 0]; ag.k = e[0]; ag.s = e[1]; ag.dir = e[2] === 0 ? 1 : -1; ag.t = e[2] === 0 ? 0.001 : 0.999; }
        else { ag.dir = -ag.dir; ag.t = Math.min(1, Math.max(0, ag.t)); }
        continue;
      }
      const t = ag.t, fx = dx / L * ag.dir, fz = dz / L * ag.dir;
      const x = a[i] + dx * t + -fz * ag.off, z = a[i + 2] + dz * t + fx * ag.off, y = a[i + 1] + (a[i + 4] - a[i + 1]) * t;
      const ddx = x - px, ddz = z - pz, d2 = ddx * ddx + ddz * ddz;
      if (Math.abs(ddx) > 420 || Math.abs(ddz) > 420) { ag.active = false; continue; }
      if (this.obst && d2 < 144) this.obst.add(x, z, y, ag.type >= 4 ? 1.3 : 0.95, ag.type >= 4 ? 6.2 : 2.2, fx, fz, ag.type >= 4 ? 3.4 : 1.6);
      if (d2 > 330 * 330) continue;
      this.q.setFromAxisAngle(this.up, Math.atan2(-fz, fx)); this.p.set(x, y, z); this.tmpM.compose(this.p, this.q, this.s);
      const c = this.cars[ag.type]; if (c.n >= c.im.instanceMatrix.count) continue;
      c.im.setMatrixAt(c.n, this.tmpM); c.im.setColorAt(c.n, ag.col); c.n++;
    }
    for (const c of this.cars) { c.im.count = c.n; c.im.visible = c.n > 0; c.im.instanceMatrix.needsUpdate = true; c.im.instanceColor.needsUpdate = true; }
    this.stats.cars = this.cars.reduce((a, c) => a + c.n, 0);
  }
}

function mergeSimple(list) {
  let n = 0; for (const g of list) n += g.attributes.position.count;
  const pos = new Float32Array(n * 3), nor = new Float32Array(n * 3), col = new Float32Array(n * 3); let o = 0;
  for (const g of list) { const c = g.attributes.position.count; pos.set(g.attributes.position.array, o * 3); nor.set(g.attributes.normal.array, o * 3); col.set(g.attributes.color.array, o * 3); o += c; }
  const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.BufferAttribute(pos, 3)); geo.setAttribute('normal', new THREE.BufferAttribute(nor, 3)); geo.setAttribute('color', new THREE.BufferAttribute(col, 3)); geo.computeBoundingSphere(); return geo;
}
