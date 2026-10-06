// Special areas (phase 4b): KGMU airport, Greenville Zoo, the far skyline ring, Unity Park set pieces, Paris Mountain State Park + fire tower, Furman, Travelers Rest.
// Every area places itself by REAL game-frame coordinates and is built lazily by distance, so it appears as soon as the terrain / tile build covers it.
//   Areas.add({ id, name, c: [x, z], load: metres, build(ctx) -> { group?, update?(dt, t, ctx), dispose?(), colliders?: [{pts:[x,z,...], top}] } })
//   areas.ground(x, z)     terrain height: hf where it reaches, else the baked DEM patch, else the (clamped) hf. Areas draw on THIS.
//   areas.covered(x, z)    true when the terrain build (meta tile range) reaches the point (then the fallback ground is not needed there)
// Hooks it installs (non-invasive, in the constructor): world.groundAt (DEM ground beyond the map), world.collide + world.inside (area colliders).
// Data: public/data/areas.json + areas_dem.bin (node web3/tools/bake_areas.mjs).
import * as THREE from 'three';
import { GROUND } from '../materials.js';
import { makeAirport } from './airport.js';
import { makeZoo } from './zoo.js';
import { makeVista } from './vista.js';
import { makeUnity } from './unity.js';
import { makeParis, makeFurman } from './parks.js';
import { makeTravelers } from './travelers.js';

const T = 256;
export class Dem {
  constructor(buf, info) { this.patches = info.patches.map(p => ({ ...p, a: new Int16Array(buf, p.off, p.w * p.h) })); this.vista = { ...info.vista, a: new Int16Array(buf, info.vista.off, info.vista.w * info.vista.h) }; }
  patchAt(x, z) { for (const p of this.patches) if (x >= p.x0 && z >= p.z0 && x <= p.x0 + (p.w - 1) * p.step && z <= p.z0 + (p.h - 1) * p.step) return p; return null; }
  static sample(p, x, z) {
    let fx = (x - p.x0) / p.step, fz = (z - p.z0) / p.step; fx = Math.min(p.w - 1.001, Math.max(0, fx)); fz = Math.min(p.h - 1.001, Math.max(0, fz));
    const i = fx | 0, j = fz | 0, tx = fx - i, tz = fz - j, w = p.w, a = p.a, k = j * w + i;
    return ((a[k] * (1 - tx) + a[k + 1] * tx) * (1 - tz) + (a[k + w] * (1 - tx) + a[k + w + 1] * tx) * tz) / 10;
  }
  at(x, z) { const p = this.patchAt(x, z); return p ? Dem.sample(p, x, z) : null; }
}

export class Areas {
  constructor(opts) {
    Object.assign(this, opts);   // scene world hf meta BASE env player ui camera crowd save q
    this.defs = []; this.live = new Map(); this.colliders = []; this.ready = false; this.t = 0; this.enabled = !this.q.has('noareas');
    this.fallback = new Map(); this.fbGroup = new THREE.Group(); this.scene.add(this.fbGroup);
    this.fbMat = new THREE.MeshLambertMaterial({ vertexColors: true }); this.data = null; this.dem = null; this.stat = { ms: 0, built: 0 };
    this.planeStart = null; this.busy = 0; this._fbT = 0; this.decks = [];   // decks: walkable platforms {ax,az,bx,bz,y0,y1,hw} (zoo feeding deck + ramp, ...) merged into world.groundAt like the tile bridge decks
    // hooks: hf.at returns the baked DEM beyond the map (world.groundAt, the camera, crowd and every main-thread height query follow; the tile workers have their own hf), world.collide / inside see the area colliders
    const hf = this.hf, at0 = hf.at.bind(hf); hf.at = (x, z) => { if (this.dem && !this.hfCovers(x, z)) { const d = this.dem.at(x, z); if (d !== null) return d; } return at0(x, z); };
    const w = this.world, c0 = w.collide.bind(w), i0 = w.inside.bind(w), g0 = w.groundAt.bind(w);
    w.groundAt = (x, z, y) => {
      let g = g0(x, z, y); const D = this.decks;
      for (let i = 0; i < D.length; i++) {
        const d = D[i], sx = d.bx - d.ax, sz = d.bz - d.az, l2 = sx * sx + sz * sz || 1; const u = ((x - d.ax) * sx + (z - d.az) * sz) / l2; if (u < 0 || u > 1) continue;
        const px = d.ax + sx * u - x, pz = d.az + sz * u - z; if (px * px + pz * pz > d.hw * d.hw) continue;
        const dy = d.y0 + (d.y1 - d.y0) * u; if (dy > g && y > dy - 1.2) g = dy;
      }
      return g;
    };
    w.collide = (x, z, r, y, out) => { c0(x, z, r, y, out); return this.colliders.length ? this.collide(out[0], out[1], r, y, out) : out; };
    w.inside = (x, z, y) => i0(x, z, y) || (this.colliders.length > 0 && this.insideAny(x, z, y));
  }
  async load() {
    if (!this.enabled) return;
    const [data, buf] = await Promise.all([fetch(this.BASE + 'data/areas.json').then(r => r.json()), fetch(this.BASE + 'data/areas_dem.bin').then(r => r.arrayBuffer())]);
    this.data = data; this.dem = new Dem(buf, data.dem);
    const ctx = this.ctx();
    for (const mk of [makeAirport, makeZoo, makeUnity, makeParis, makeFurman, makeTravelers, makeVista]) { const d = mk(data, ctx); if (Array.isArray(d)) this.defs.push(...d.filter(Boolean)); else if (d) this.defs.push(d); }
    this.ready = true; for (const t of this.world.tiles.values()) this.onTile(t, true);   // tiles that streamed in before the data did
    window.dispatchEvent(new CustomEvent('srs:areas-ready', { detail: { ids: this.defs.map(d => d.id) } }));
  }
  ctx() {
    return { meta:this.meta, scene: this.scene, world: this.world, hf: this.hf, ground: (x, z) => this.ground(x, z), areas: this, env: this.env, player: this.player, camera: this.camera, crowd: this.crowd, ui: this.ui, save: this.save, q: this.q };
  }
  // ---- ground ----
  hfCovers(x, z) { const h = this.hf; return x >= h.gx0 + 2 && z >= h.gz0 + 2 && x <= h.gx0 + (h.w - 1) * h.step - 2 && z <= h.gz0 + (h.h - 1) * h.step - 2; }
  ground(x, z) { return this.hf.at(x, z); }
  covered(x, z) { const m = this.meta, tx = Math.floor(x / T), tz = Math.floor(z / T); return tx >= m.tx[0] && tx <= m.tx[1] && tz >= m.tz[0] && tz <= m.tz[1]; }
  // ---- colliders: convex / simple polygons [x0,z0,x1,z1,...] with a top height; same push-out as world.collide ----
  collide(x, z, r, y, out) {
    out[0] = x; out[1] = z;
    for (const c of this.colliders) {
      if (y > c.top || out[0] < c.minx - r || out[0] > c.maxx + r || out[1] < c.minz - r || out[1] > c.maxz + r) continue;
      const a = c.pts, n = a.length / 2;
      let inside = false, best = 1e12, bx = 0, bz = 0;
      for (let i = 0, j = n - 1; i < n; j = i++) {
        const xi = a[2 * i], zi = a[2 * i + 1], xj = a[2 * j], zj = a[2 * j + 1];
        if ((zi > out[1]) !== (zj > out[1]) && out[0] < (xj - xi) * (out[1] - zi) / (zj - zi) + xi) inside = !inside;
        const ex = xj - xi, ez = zj - zi, l2 = ex * ex + ez * ez || 1;
        let u = ((out[0] - xi) * ex + (out[1] - zi) * ez) / l2; u = u < 0 ? 0 : u > 1 ? 1 : u;
        const cx = xi + ex * u, cz = zi + ez * u, d2 = (cx - out[0]) ** 2 + (cz - out[1]) ** 2;
        if (d2 < best) { best = d2; bx = cx; bz = cz; }
      }
      const d = Math.sqrt(best);
      if (inside) { const nx = d > 1e-4 ? (bx - out[0]) / d : 1, nz = d > 1e-4 ? (bz - out[1]) / d : 0; out[0] = bx + nx * (r + 0.02); out[1] = bz + nz * (r + 0.02); }
      else if (d < r) { const nx = (out[0] - bx) / (d || 1), nz = (out[1] - bz) / (d || 1); out[0] = bx + nx * r; out[1] = bz + nz * r; }
    }
    return out;
  }
  insideAny(x, z, y) {
    for (const c of this.colliders) {
      if (y > c.top || x < c.minx || x > c.maxx || z < c.minz || z > c.maxz || c.thin) continue;
      const a = c.pts, n = a.length / 2; let ins = false;
      for (let i = 0, j = n - 1; i < n; j = i++) { const xi = a[2 * i], zi = a[2 * i + 1], xj = a[2 * j], zj = a[2 * j + 1]; if ((zi > z) !== (zj > z) && x < (xj - xi) * (z - zi) / (zj - zi) + xi) ins = !ins; }
      if (ins) return true;
    }
    return false;
  }
  addColliders(list, owner) {
    for (const c of list) {
      let minx = 1e12, maxx = -1e12, minz = 1e12, maxz = -1e12;
      for (let i = 0; i < c.pts.length; i += 2) { minx = Math.min(minx, c.pts[i]); maxx = Math.max(maxx, c.pts[i]); minz = Math.min(minz, c.pts[i + 1]); maxz = Math.max(maxz, c.pts[i + 1]); }
      this.colliders.push({ pts: c.pts, top: c.top ?? 30, minx, maxx, minz, maxz, owner, thin: !!c.thin });
    }
  }
  // oriented box collider: centre, half sizes, yaw
  static box(cx, cz, hw, hd, yaw, top = 30, thin = false) { const c = Math.cos(yaw), s = Math.sin(yaw), P = [[-hw, -hd], [hw, -hd], [hw, hd], [-hw, hd]].flatMap(([a, b]) => [cx + a * c + b * s, cz - a * s + b * c]); return { pts: P, top, thin }; }
  // ---- tiles: an area may declare keepout = {box:[x0,z0,x1,z1], has(cx,cz)}: OSM building footprints whose centroid it claims are removed from the tile (drawn mesh + collision) because the area authors its own ----
  onTile(t, added) {
    if (!added || !this.ready || t.masked) return;
    const x0 = t.tx * T, z0 = t.tz * T, x1 = x0 + T, z1 = z0 + T;
    for (const d of this.defs) {
      const k = d.keepout; if (!k || k.box[2] < x0 || k.box[0] > x1 || k.box[3] < z0 || k.box[1] > z1) continue;
      t.masked = true;
      for (const ch of t.group.children) {
        if (ch.material !== this.world.mats.bld || ch.geometry.index) continue;
        const g = ch.geometry, p = g.attributes.position, keep = []; let dropped = 0;
        for (let i = 0; i < p.count; i += 3) { const cx = (p.getX(i) + p.getX(i + 1) + p.getX(i + 2)) / 3, cz = (p.getZ(i) + p.getZ(i + 1) + p.getZ(i + 2)) / 3; if (k.has(cx, cz)) dropped++; else keep.push(i); }
        if (!dropped) continue;
        const ng = new THREE.BufferGeometry();
        for (const name of Object.keys(g.attributes)) { const a = g.attributes[name], sz = a.itemSize, arr = new a.array.constructor(keep.length * 3 * sz); keep.forEach((i, j) => { for (let q = 0; q < 3 * sz; q++) arr[j * 3 * sz + q] = a.array[i * sz + q]; }); ng.setAttribute(name, new THREE.BufferAttribute(arr, sz)); }
        ng.computeBoundingSphere(); const i = t.geoms.indexOf(g); if (i >= 0) t.geoms[i] = ng; g.dispose(); ch.geometry = ng;
      }
      t.fp = t.fp.filter(b => !k.has((b.minx + b.maxx) / 2, (b.minz + b.maxz) / 2));
    }
  }
  // ---- lifecycle ----
  add(def) { this.defs.push(def); }
  update(dt, t) {
    if (!this.ready || !this.enabled) return;
    const t0 = performance.now(); this.t = t;
    const px = this.player.pos.x, pz = this.player.pos.z;
    for (const d of this.defs) {
      const dist = Math.hypot(px - d.c[0], pz - d.c[1]), inst = this.live.get(d.id);
      if (!inst && dist < d.load && (!d.when || d.when(this))) {
        try { const r = d.build(this.ctx()) || {}; r.def = d; if (r.group) this.scene.add(r.group); if (r.colliders) this.addColliders(r.colliders, d.id); this.live.set(d.id, r); this.stat.built++; window.dispatchEvent(new CustomEvent('srs:area', { detail: { id: d.id, on: true } })); }
        catch (e) { console.warn('area', d.id, e); this.live.set(d.id, { failed: true }); }
      } else if (inst && (dist > d.load + (d.hyst ?? 250))) {
        this.unload(d.id);
      }
    }
    for (const [id, r] of this.live) if (r.update) { try { r.update(dt, t, this.ctx()); } catch (e) { console.warn('area update', id, e); r.update = null; } }
    if ((this._fbT -= dt) <= 0) { this._fbT = 0.5; this.updateFallback(px, pz); }
    if (this.fbGroup.children.length) { const c = GROUND.grassB.value; this.fbMat.color.setRGB(c.r * 0.92, c.g * 0.92, c.b * 0.92); }
    this.stat.ms += performance.now() - t0;
  }
  unload(id) {
    const r = this.live.get(id); if (!r) return;
    if (r.dispose) r.dispose();
    if (r.group) { this.scene.remove(r.group); r.group.traverse(o => { if (o.geometry) o.geometry.dispose(); }); }
    this.colliders = this.colliders.filter(c => c.owner !== id); this.live.delete(id);
    window.dispatchEvent(new CustomEvent('srs:area', { detail: { id, on: false } }));
  }
  nearest(x, z) { let b = null, bd = 1e12; for (const d of this.defs) { const dd = Math.hypot(x - d.c[0], z - d.c[1]); if (dd < bd) { bd = dd; b = d; } } return b; }
  // ---- fallback ground: 256 m cells of the baked DEM (soft grass) where the terrain build does not reach yet; removed per cell as real tiles arrive ----
  updateFallback(px, pz) {
    const R = 1000, tx0 = Math.floor((px - R) / T), tx1 = Math.floor((px + R) / T), tz0 = Math.floor((pz - R) / T), tz1 = Math.floor((pz + R) / T);
    const want = new Set();
    for (let tx = tx0; tx <= tx1; tx++) for (let tz = tz0; tz <= tz1; tz++) {
      const cx = (tx + 0.5) * T, cz = (tz + 0.5) * T; if (Math.hypot(cx - px, cz - pz) > R + 120) continue;
      if (this.covered(cx, cz) && this.world.tiles.has(tx + '_' + tz)) continue;
      if (this.covered(cx, cz)) continue;   // inside the terrain build's range: its own coarse terrain draws
      const k = tx + '_' + tz; want.add(k);
      if (!this.fallback.has(k) && this.dem && this.dem.patchAt(cx, cz)) { const m = this.cell(tx, tz); if (m) { this.fallback.set(k, m); this.fbGroup.add(m); } }
    }
    for (const [k, m] of this.fallback) if (!want.has(k)) { this.fbGroup.remove(m); m.geometry.dispose(); this.fallback.delete(k); }
  }
  cell(tx, tz) {
    const n = 32, st = T / n, pos = new Float32Array((n + 1) * (n + 1) * 3), col = new Float32Array((n + 1) * (n + 1) * 3), nor = new Float32Array((n + 1) * (n + 1) * 3);
    let any = false;
    for (let j = 0; j <= n; j++) for (let i = 0; i <= n; i++) {
      const x = tx * T + i * st, z = tz * T + j * st, d = this.dem.at(x, z), k = (j * (n + 1) + i) * 3;
      if (d !== null) any = true; const y = d ?? this.hf.at(x, z);
      pos[k] = x; pos[k + 1] = y - 0.05; pos[k + 2] = z;
      const nz = Math.sin(x * 0.045 + z * 0.031) * Math.sin(x * 0.017 - z * 0.05) * 0.5 + Math.sin(x * 0.21 + z * 0.17) * 0.12, s = 0.84 + nz * 0.22;
      col[k] = s; col[k + 1] = s; col[k + 2] = s;
    }
    if (!any) return null;
    for (let j = 0; j <= n; j++) for (let i = 0; i <= n; i++) {
      const k = (j * (n + 1) + i) * 3, a = pos[(j * (n + 1) + Math.min(n, i + 1)) * 3 + 1] - pos[(j * (n + 1) + Math.max(0, i - 1)) * 3 + 1], b = pos[(Math.min(n, j + 1) * (n + 1) + i) * 3 + 1] - pos[(Math.max(0, j - 1) * (n + 1) + i) * 3 + 1];
      const l = Math.hypot(a, 2 * st, b); nor[k] = -a / l; nor[k + 1] = 2 * st / l; nor[k + 2] = -b / l;
      const slope = Math.min(1, Math.hypot(a, b) / (2 * st) * 1.6); col[k] = col[k] * (1 - slope * 0.25) + slope * 0.16; col[k + 1] *= 1 - slope * 0.32; col[k + 2] *= 1 - slope * 0.45;
    }
    const idx = new (n * n * 6 > 65535 ? Uint32Array : Uint16Array)(n * n * 6); let q = 0;
    for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) { const a = j * (n + 1) + i, b = a + 1, c = a + n + 1, d = c + 1; idx[q++] = a; idx[q++] = c; idx[q++] = b; idx[q++] = b; idx[q++] = c; idx[q++] = d; }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.BufferAttribute(nor, 3)); g.setAttribute('color', new THREE.BufferAttribute(col, 3)); g.setIndex(new THREE.BufferAttribute(idx, 1));
    g.computeBoundingSphere(); const m = new THREE.Mesh(g, this.fbMat); m.receiveShadow = true; return m;
  }
  // ---- placement helpers ----
  tileReady(x, z) { return !this.covered(x, z) || this.world.tiles.has(Math.floor(x / T) + '_' + Math.floor(z / T)); }
  // the nearest clear ground to (x, z): no building footprint, not steep, within r m, at least `gap` from each avoid [x, z, dist]; searches outwards up to `max` m
  clearSpot(x, z, r, max = 120, avoid = []) {
    const ok = (px, pz) => {
      if (avoid.some(a => Math.hypot(px - a[0], pz - a[1]) < a[2])) return false;
      for (let a = 0; a < 8; a++) for (const rr of [0, r * 0.55, r]) { const qx = px + Math.cos(a * Math.PI / 4) * rr, qz = pz + Math.sin(a * Math.PI / 4) * rr; if (this.world.inside(qx, qz, -1e3)) return false; if (Math.abs(this.hf.at(qx, qz) - this.hf.at(px, pz)) > 2.6) return false; }
      return true;
    };
    if (ok(x, z)) return [x, z];
    for (let d = 6; d <= max; d += 6) for (let k = 0; k < 24; k++) { const a = k / 24 * Math.PI * 2 + d * 0.37, px = x + Math.cos(a) * d, pz = z + Math.sin(a) * d; if (ok(px, pz)) return [px, pz]; }
    return [x, z];
  }
  // ---- API used by other modules ----
  get(id) { return this.live.get(id) || null; }
  airport() { return this.live.get('airport') || null; }
  // a plane start on the real KGMU runway / apron for player.spawnPlane(): {x, z, heading, where} once the terrain build reaches the airport (or ?areasforce=1), else null (the old 260 m strip)
  planeSpawn(px, pz) {
    const d = this.defs.find(q => q.id === 'airport'); if (!d || !this.ready || !this.enabled) return null;
    if (!this.q.has('areasforce') && !this.covered(d.c[0], d.c[1])) return null;
    return d.spawn(px, pz);
  }
  // ids of the areas with a built scene (tests)
  builtIds() { return [...this.live.keys()].filter(k => !this.live.get(k).failed); }
}
