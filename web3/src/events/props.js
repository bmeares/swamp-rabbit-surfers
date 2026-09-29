// Draws the festival props (events/place.js items) as instanced kit meshes: one InstancedMesh per prop kind (tents, trucks, banners, stages, barricades, sculptures, towers,
// wreaths, floats, vendors, marchers, performers...), re-binned within 460 m of the rider every 0.5 s / 15 m, ground heights snapped to the streamed tiles as they arrive.
// Dynamic kinds (performers swaying, marchers bobbing, the parade) are rewritten every frame. Also owns the light batches (string bulbs, stage cans, lanterns), the
// stage lettering banners and the collision boxes handed to player.obst.
import * as THREE from 'three';
import { kitMaterial } from '../materials.js';
import { trashGeom } from '../kit.js';
import * as K from './festkit.js';
import { LightBatch } from './fx.js';
import { pathAt } from './zone.js';

const RANGE = 460, PARADE_SPEED = 5.0;
const colOf = (hex) => { const c = new THREE.Color(hex); return [c.r, c.g, c.b]; };
const KINDS = {
  tent_food: { geo: () => K.tentGeom('food'), pal: 'food', cap: 320, shadow: 1, solid: 1 }, tent_art: { geo: () => K.tentGeom('art'), pal: 'art', cap: 160, shadow: 1, solid: 1 }, tent_market: { geo: () => K.tentGeom('market'), pal: 'market', cap: 160, shadow: 1, solid: 1 },
  food_truck: { geo: K.truckGeom, pal: 'truck', cap: 60, shadow: 1, solid: 1 }, festival_banner: { geo: K.bannerGeom, pal: 'banner', cap: 120, solid: 1 }, stage: { geo: K.stageGeom, pal: 'banner', cap: 8, shadow: 1, solid: 1 },
  barrier: { geo: K.barrierGeom, cap: 40, solid: 1 }, art_pedestal: { geo: K.pedestalGeom, pal: 'float', cap: 60, solid: 1 }, trash_can: { geo: () => trashGeom(), cap: 200, solid: 1 },
  stadium_lights: { geo: K.towerGeom, cap: 8, solid: 1 }, wreath: { geo: K.wreathGeom, cap: 80 }, pole: { geo: K.poleGeom, cap: 40, solid: 1 }, ice_rink: { geo: K.rinkGeom, cap: 2, shadow: 0 },
  parade_float: { geo: K.floatGeom, pal: 'float', cap: 12, shadow: 1, dyn: 1, solid: 1 },
  vendor: { geo: () => K.figureGeom(0), pal: 'fig', cap: 240, dyn: 0 }, marcher: { geo: () => K.figureGeom(1), pal: 'fig', cap: 40, dyn: 1 }, performer: { geo: () => K.figureGeom(2), pal: 'fig', cap: 24, dyn: 1 },
};
export const PAL_ = K.PALETTES;

export class FestProps {
  constructor(scene, world, hf) {
    this.scene = scene; this.world = world; this.hf = hf; this.sets = new Map(); this.meshes = {}; this.mat = kitMaterial(); this.dirty = true; this.px = 1e9; this.pz = 1e9; this.tSnap = 0; this.tBin = 0;
    this.isOn = () => true; this.night = 0; this.clock = 0; this.stat = { items: 0, drawn: 0 }; this.batches = new Map(); this.signs = new Map();
    this.pal = {}; for (const k in K.PALETTES) this.pal[k] = K.PALETTES[k].map(colOf);
  }
  mesh(kind) {
    let m = this.meshes[kind]; if (m) return m; const d = KINDS[kind]; if (!d) return null;
    const geo = d.geo(), im = new THREE.InstancedMesh(geo, this.mat, d.cap); im.frustumCulled = false; im.count = 0; im.visible = false; im.matrixAutoUpdate = false; im.castShadow = !!d.shadow;
    if (d.pal || kind === 'vendor') im.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(d.cap * 3), 3);
    im.instanceMatrix.setUsage(THREE.DynamicDrawUsage); if (im.instanceColor) im.instanceColor.setUsage(THREE.DynamicDrawUsage);
    this.scene.add(im); return (this.meshes[kind] = { im, d, n: 0 });
  }
  // add a placed event ({items, strings, glows, stages...} from place.js) + its light batch
  add(id, placed, ctx = {}) {
    this.remove(id);
    // vendors behind the counters, performers on the stages
    const extra = [];
    for (const it of placed.items) if (it.vendor) { const fx = Math.sin(it.yaw), fz = Math.cos(it.yaw); extra.push({ kind: 'vendor', x: it.x + fx * 0.38, z: it.z + fz * 0.38, yaw: it.yaw, up: 0, tint: it.tint + 2, ev: id, phase: it.x * 0.13 }); }
    for (const st of placed.stages) {
      const c = Math.cos(st.yaw), s = Math.sin(st.yaw), lay = [[-3.4, -1.0], [0.2, 0.2], [3.2, -0.7]];
      lay.forEach(([lx, lz], i) => extra.push({ kind: 'performer', x: st.x + lx * c + lz * s, z: st.z - lx * s + lz * c, yaw: st.yaw, up: st.lift, tint: (i * 2 + 1) % 6, ev: id, phase: i * 1.7, perf: true, inst: i }));
    }
    const items = placed.items.concat(extra);
    for (const it of items) { it.y = this.hf.at(it.x, it.z); it.ex = false; }
    this.sets.set(id, { placed, items, t0: this.clock, ctx, dyn: items.some(it => it.parade || it.perf) });
    // lights
    const lb = new LightBatch(this.scene, true);
    const yAt = (x, z) => this.hf.at(x, z);
    for (const s of placed.strings) { const a = s.a, b = s.b; lb.string([a[0], yAt(a[0], a[1]) + a[2], a[1]], [b[0], yAt(b[0], b[1]) + b[2], b[1]], s.sag, s.gap, [1, .82, .5], .7, [1, .6, .42]); }
    for (const g of placed.glows) lb.add(g.x, yAt(g.x, g.z) + g.up + (g.stage ? (placed.stages[0] ? 0 : 0) : 0), g.z, g.col, g.size);
    for (const it of items) if (it.kind === 'stadium_lights') for (let i = 0; i < 4; i++) for (let j = 0; j < 3; j++) { const c = Math.cos(it.yaw), s = Math.sin(it.yaw), lx = -2 + i * 1.33; lb.add(it.x + lx * c + 0.4 * s, this.hf.at(it.x, it.z) + 29.4 + j * .82, it.z - lx * s + 0.4 * c, [1, .96, .82], 3.2); }
    for (const it of items) if (it.kind === 'ice_rink') { for (const sx of [-1, 1]) for (const sz of [-1, 1]) lb.add(it.x + sx * 15.3, this.hf.at(it.x, it.z) + 4.5, it.z + sz * 7.8, [1, .93, .75], 1.6); for (let i = -2; i <= 2; i++) lb.add(it.x + i * 6, this.hf.at(it.x, it.z) + 0.7, it.z, [.3, .5, .7], 7); }
    lb.build(); this.batches.set(id, lb);
    // stage lettering
    if (placed.stages.length && ctx.name) for (const st of placed.stages) this.sign(id, st, ctx.name);
    this.dirty = true; return this.sets.get(id);
  }
  sign(id, st, text) {
    const cv = document.createElement('canvas'); cv.width = 1024; cv.height = 256; const g = cv.getContext('2d');
    g.fillStyle = 'rgba(0,0,0,0)'; g.clearRect(0, 0, 1024, 256); g.font = '700 84px Fraunces, Georgia, serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillStyle = '#fbf1d9'; g.strokeStyle = '#3a2a22'; g.lineWidth = 9;
    const t = text.toUpperCase(); let fs = 84; while (g.measureText(t).width > 940 && fs > 30) { fs -= 4; g.font = `700 ${fs}px Fraunces, Georgia, serif`; }
    g.strokeText(t, 512, 118); g.fillText(t, 512, 118); g.font = '600 34px "Source Sans 3", sans-serif'; g.fillStyle = '#f6d98a'; g.fillText('LIVE MUSIC', 512, 206);
    const tex = new THREE.CanvasTexture(cv); tex.colorSpace = THREE.SRGBColorSpace;
    const m = new THREE.Mesh(new THREE.PlaneGeometry(9.2, 2.3), new THREE.MeshBasicMaterial({ map: tex, transparent: true, fog: true, depthWrite: false })); m.frustumCulled = false; m.renderOrder = 3;
    const c = Math.cos(st.yaw), s = Math.sin(st.yaw), y = this.hf.at(st.x, st.z);
    m.position.set(st.x + (-3.73) * s, y + 4.4, st.z + (-3.73) * c); m.rotation.y = st.yaw; m.userData.st = st; this.scene.add(m);
    (this.signs.get(id) || this.signs.set(id, []).get(id)).push(m);
  }
  remove(id) {
    if (!this.sets.has(id)) return; this.sets.delete(id); this.dirty = true;
    for (const [k, lb] of [...this.batches]) if (k === id || k.startsWith(id + ':')) { lb.dispose(); this.batches.delete(k); }
    for (const m of this.signs.get(id) || []) { this.scene.remove(m); m.geometry.dispose(); m.material.map.dispose(); m.material.dispose(); } this.signs.delete(id);
  }
  // extra lights added later (tree lights, deck strings): re-adds a batch under `${id}:x`
  addLights(id, fn) {
    const old = this.batches.get(id + ':x'); if (old) old.dispose();
    const lb = new LightBatch(this.scene, true); fn(lb); lb.build(); this.batches.set(id + ':x', lb);
  }
  addItems(id, items) { const s = this.sets.get(id); if (!s) return; for (const it of items) { it.y = this.hf.at(it.x, it.z); it.ex = false; s.items.push(it); } this.dirty = true; }
  // ground snap: exact height once the tile exists
  snap() {
    let n = 0;
    for (const s of this.sets.values()) for (const it of s.items) {
      if (it.ex || it.parade) continue;
      if (this.world.tileAt(it.x, it.z)) { const y = this.world.groundAt(it.x, it.z, this.hf.at(it.x, it.z) + 1.2) + 0.02; if (Math.abs(y - it.y) > 0.005) { it.y = y; n++; } it.ex = true; }
    }
    if (n) this.dirty = true;
  }
  update(dt, px, pz, night, scale) {
    this.clock += dt; this.night = night;
    this.tSnap -= dt; if (this.tSnap <= 0) { this.tSnap = 0.6; this.snap(); }
    this.tBin -= dt; const moved = Math.hypot(px - this.px, pz - this.pz) > 15;
    let dyn = false; for (const s of this.sets.values()) if (s.dyn) dyn = true;
    if (this.dirty || moved || this.tBin <= 0 || dyn) this.rebin(px, pz, this.dirty || moved || this.tBin <= 0);
    for (const lb of this.batches.values()) { lb.setScale(scale); if (lb.obj) lb.obj.visible = night > 0.04; if (lb.wireObj) lb.wireObj.visible = true; }
    for (const arr of this.signs.values()) for (const m of arr) { const d = Math.hypot(m.position.x - px, m.position.z - pz); m.visible = d < 380; m.material.color.setScalar(0.72 + 0.28 * night); }
  }
  rebin(px, pz, full) {
    if (full) { this.dirty = false; this.px = px; this.pz = pz; this.tBin = 0.5; }
    const R2 = RANGE * RANGE; let tot = 0, di = 0;
    const t = this.clock;
    for (const S of this.sets.values()) tot += S.items.length;
    const dynKinds = new Set(['performer', 'marcher', 'parade_float']);
    for (const k of Object.keys(this.meshes)) this.meshes[k].n = full ? 0 : (dynKinds.has(k) ? 0 : this.meshes[k].n);
    for (const S of this.sets.values()) for (const it of S.items) {
      const kind = it.parade && !it.band ? 'parade_float' : it.parade ? 'marcher' : it.kind;
      const isDyn = !!(it.parade || it.perf);
      if (!full && !isDyn) continue;
      let x = it.x, z = it.z, y = it.y + (it.up || 0), yaw = it.yaw;
      if (it.parade) {
        const P = it.parade.P, s = (t - S.t0) * PARADE_SPEED - it.parade.off; if (s < 0 || s > P.len) continue;
        const [cx, cz, dx, dz] = pathAt(P, s); x = cx + dz * it.parade.lat; z = cz - dx * it.parade.lat; yaw = Math.atan2(dx, dz); y = this.hf.at(x, z) + 0.05;
        if (this.world.tileAt(x, z)) y = this.world.groundAt(x, z, y + 1.2) + 0.03;
        if (it.band) y += Math.abs(Math.sin(t * 6.5 + it.parade.i)) * 0.06;
      } else if (it.perf) { y += Math.abs(Math.sin(t * 3.3 + it.phase)) * 0.05; yaw += Math.sin(t * 1.7 + it.phase) * 0.25; }
      if (it.nightOnly && this.night < 0.15) continue;
      if (it.when && !this.isOn(it)) continue;
      const dx = x - px, dz = z - pz; if (dx * dx + dz * dz > R2) continue;
      const M = this.mesh(kind); if (!M || M.n >= M.d.cap) continue;
      const i = M.n++, a = M.im.instanceMatrix.array, o = i * 16, cs = Math.cos(yaw), sn = Math.sin(yaw);
      a[o] = cs; a[o + 1] = 0; a[o + 2] = -sn; a[o + 3] = 0; a[o + 4] = 0; a[o + 5] = 1; a[o + 6] = 0; a[o + 7] = 0; a[o + 8] = sn; a[o + 9] = 0; a[o + 10] = cs; a[o + 11] = 0; a[o + 12] = x; a[o + 13] = y; a[o + 14] = z; a[o + 15] = 1;
      if (M.im.instanceColor) { const p = this.pal[M.d.pal || 'fig'], c = p[it.tint % p.length], b = M.im.instanceColor.array, q = i * 3; b[q] = c[0]; b[q + 1] = c[1]; b[q + 2] = c[2]; }
    }
    for (const [k, M] of Object.entries(this.meshes)) {
      const im = M.im; im.count = M.n; im.visible = M.n > 0;
      if (M.n) { im.instanceMatrix.clearUpdateRanges(); im.instanceMatrix.addUpdateRange(0, M.n * 16); im.instanceMatrix.needsUpdate = true; if (im.instanceColor) { im.instanceColor.clearUpdateRanges(); im.instanceColor.addUpdateRange(0, M.n * 3); im.instanceColor.needsUpdate = true; } }
      di += M.n;
    }
    this.stat.items = tot; this.stat.drawn = di;
  }
  // where parade item i (a float, or a marcher with band = true) is now: {x, z, dx, dz, s} or null (not on the route yet / past the end); for tests and the audio phase
  paradePos(id, i = 0, band = false) {
    const S = this.sets.get(id); if (!S) return null;
    for (const it of S.items) if (it.parade && !!it.band === band && it.parade.i === i) { const s = (this.clock - S.t0) * PARADE_SPEED - it.parade.off; if (s < 0 || s > it.parade.P.len) return null; const [cx, cz, dx, dz] = pathAt(it.parade.P, s); return { x: cx + dz * it.parade.lat, z: cz - dx * it.parade.lat, dx, dz, s, len: it.parade.P.len }; }
    return null;
  }
  // collision boxes of the solid props within 18 m of the rider (player.obst)
  obstacles(obst, px, pz) {
    for (const S of this.sets.values()) for (const it of S.items) {
      const d = KINDS[it.kind]; if (!d || !d.solid || it.parade) continue;
      const dx = it.x - px, dz = it.z - pz; if (dx * dx + dz * dz > 22 * 22) continue;
      obstAdd(obst, it);
    }
    // moving floats
    const t = this.clock;
    for (const S of this.sets.values()) for (const it of S.items) if (it.parade && !it.band) {
      const P = it.parade.P, s = (t - S.t0) * PARADE_SPEED - it.parade.off; if (s < 0 || s > P.len) continue;
      const [cx, cz, dx, dz] = pathAt(P, s), x = cx + dz * it.parade.lat, z = cz - dx * it.parade.lat;
      if ((x - px) ** 2 + (z - pz) ** 2 < 900) obst.add(x, z, this.hf.at(x, z), 1.6, 3.6, dx, dz, 3);
    }
  }
  dispose() { for (const id of [...this.sets.keys()]) this.remove(id); for (const M of Object.values(this.meshes)) { this.scene.remove(M.im); M.im.dispose(); } }
}
function obstAdd(obst, it) { obst.add(it.x, it.z, it.y, it.hx, it.hz, Math.sin(it.yaw), Math.cos(it.yaw), it.top || 2); }
