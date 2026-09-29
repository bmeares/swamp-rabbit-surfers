import * as THREE from 'three';
import { terrainPatch, gridIndex } from './terrainmesh.js';

const T = 256;
const key = (tx, tz) => tx + '_' + tz;

export class World {
  constructor(scene, meta, hf, mats, base, field, opts = {}) {
    this.field = field; this.scene = scene; this.meta = meta; this.hf = hf; this.mats = mats; this.base = base;
    this.tiles = new Map();       // key -> tile record
    this.pending = new Set();
    this.queue = [];              // results waiting for the main thread
    this.radius = opts.radius ?? 760;
    this.detailRing = opts.detailRing ?? 2;
    this.inflight = 0; this.maxInflight = opts.workers ? opts.workers * 2 : 4;
    this.stat = { built: 0, msSum: 0, msMax: 0 };
    this.onTile = null;
    this.coarse = new Map();
    this.root = new THREE.Group(); scene.add(this.root);
    this.ready = false; this.workers = []; this.rr = 0;
    this.buildCoarse();
  }
  async init(nWorkers = 2) {
    const ready = [];
    for (let i = 0; i < nWorkers; i++) {
      const w = new Worker(new URL('./tileworker.js', import.meta.url), { type: 'module' });
      w.onmessage = (e) => {
        const m = e.data;
        if (m.type === 'tile') { this.inflight--; this.queue.push(m); }
      };
      ready.push(new Promise(r => { const prev = w.onmessage; w.onmessage = (e) => { if (e.data.type === 'ready') { w.onmessage = prev; r(); } else prev(e); }; }));
      w.postMessage({ type: "init", base: this.base, meta: this.meta, treeH: this.meta.treeH });
      this.workers.push(w);
    }
    await Promise.all(ready);
    this.ready = true;
  }
  buildCoarse() {
    const [a, b] = this.meta.tx, [c, d] = this.meta.tz;
    const idx = gridIndex(16);
    for (let tx = a; tx <= b; tx++) for (let tz = c; tz <= d; tz++) {
      const p = terrainPatch(this.hf, tx * T, tz * T, 16, 16, 1.2);
      const g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.BufferAttribute(p.pos, 3)); g.setAttribute('normal', new THREE.BufferAttribute(p.nor, 3));
      g.setAttribute('uv', new THREE.BufferAttribute(p.uv, 2)); g.setIndex(new THREE.BufferAttribute(idx, 1));
      g.computeBoundingSphere();
      const m = new THREE.Mesh(g, this.mats.terrain); m.receiveShadow = true;
      this.root.add(m); this.coarse.set(key(tx, tz), m);
    }
  }
  // desired tiles around (px,pz)
  update(px, pz, budgetMs = 3) {
    const ptx = Math.floor(px / T), ptz = Math.floor(pz / T);
    const R = Math.ceil(this.radius / T) + 1;
    const want = [];
    for (let dx = -R; dx <= R; dx++) for (let dz = -R; dz <= R; dz++) {
      const tx = ptx + dx, tz = ptz + dz;
      if (tx < this.meta.tx[0] || tx > this.meta.tx[1] || tz < this.meta.tz[0] || tz > this.meta.tz[1]) continue;
      const cx = (tx + 0.5) * T, cz = (tz + 0.5) * T, d = Math.hypot(cx - px, cz - pz);
      if (d < this.radius + 90) want.push([d, tx, tz]);
    }
    want.sort((a, b) => a[0] - b[0]);
    for (const [, tx, tz] of want) {
      const k = key(tx, tz);
      if (this.tiles.has(k) || this.pending.has(k)) continue;
      if (this.inflight >= this.maxInflight) break;
      this.pending.add(k); this.inflight++;
      const w = this.workers[this.rr++ % this.workers.length];
      w.postMessage({ type: 'tile', tx, tz });
    }
    // unload far tiles
    for (const [k, t] of this.tiles) {
      const cx = (t.tx + 0.5) * T, cz = (t.tz + 0.5) * T;
      if (Math.hypot(cx - px, cz - pz) > this.radius + 260) this.unload(k, t);
    }
    // integrate finished tiles within the frame budget
    const t0 = performance.now();
    while (this.queue.length && performance.now() - t0 < budgetMs) {
      // nearest first
      let bi = 0, bd = 1e12;
      for (let i = 0; i < this.queue.length; i++) { const q = this.queue[i]; const d = Math.hypot((q.tx + .5) * T - px, (q.tz + .5) * T - pz); if (d < bd) { bd = d; bi = i; } }
      const m = this.queue.splice(bi, 1)[0];
      this.pending.delete(key(m.tx, m.tz));
      if (bd > this.radius + 260) continue;
      this.addTile(m);
    }
    for (const [k, c] of this.coarse) { const [a, b] = k.split('_'); c.visible = !this.tiles.has(k) && Math.hypot((+a + 0.5) * T - px, (+b + 0.5) * T - pz) < 1000; }
    // terrain LOD per tile by distance
    for (const t of this.tiles.values()) {
      const d = Math.hypot((t.tx + 0.5) * T - px, (t.tz + 0.5) * T - pz);
      t.terrain.visible = d < 330; t.terrainMid.visible = d >= 330;
      t.group.visible = d < this.radius + 200;
    }
    this.field.update(px, pz, T);
  }
  geom(b, withColor = true) {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(b.pos, 3)); g.setAttribute('normal', new THREE.BufferAttribute(b.nor, 3));
    g.setAttribute('uv', new THREE.BufferAttribute(b.uv, 2));
    g.setAttribute('aSurf', new THREE.BufferAttribute(b.surf, 4));
    if (withColor) { g.setAttribute('color', new THREE.BufferAttribute(b.col, 3)); g.setAttribute('aSurf', new THREE.BufferAttribute(b.surf, 4)); }
    g.computeBoundingSphere();
    return g;
  }
  addTile(m) {
    const k = key(m.tx, m.tz);
    const grp = new THREE.Group();
    const t = { tx: m.tx, tz: m.tz, group: grp, geoms: [], decks: m.decks, paths: m.paths, lamps: m.lamps, fp: [], ms: m.ms };
    // terrain detail
    const tg = new THREE.BufferGeometry();
    tg.setAttribute('position', new THREE.BufferAttribute(m.terrain.pos, 3)); tg.setAttribute('normal', new THREE.BufferAttribute(m.terrain.nor, 3));
    tg.setAttribute('uv', new THREE.BufferAttribute(m.terrain.uv, 2)); tg.setIndex(new THREE.BufferAttribute(gridIndex(64), 1));
    tg.computeBoundingSphere();
    const tm = new THREE.Mesh(tg, this.mats.terrain); tm.receiveShadow = true; grp.add(tm); t.geoms.push(tg); t.terrain = tm;
    const mg = new THREE.BufferGeometry();
    mg.setAttribute('position', new THREE.BufferAttribute(m.terrainMid.pos, 3)); mg.setAttribute('normal', new THREE.BufferAttribute(m.terrainMid.nor, 3));
    mg.setAttribute('uv', new THREE.BufferAttribute(m.terrainMid.uv, 2)); mg.setIndex(new THREE.BufferAttribute(gridIndex(32), 1));
    mg.computeBoundingSphere();
    const mm = new THREE.Mesh(mg, this.mats.terrain); mm.receiveShadow = true; grp.add(mm); t.geoms.push(mg); t.terrainMid = mm;
    if (m.road.count) { const g = this.geom(m.road); const me = new THREE.Mesh(g, this.mats.road); me.receiveShadow = true; me.renderOrder = 1; grp.add(me); t.geoms.push(g); }
    if (m.bld.count) { const g = this.geom(m.bld); const me = new THREE.Mesh(g, this.mats.bld); me.castShadow = me.receiveShadow = true; grp.add(me); t.geoms.push(g); }
    if (m.water.count) { const g = this.geom(m.water, false); const me = new THREE.Mesh(g, this.mats.water); me.renderOrder = 2; grp.add(me); t.geoms.push(g); }
    // instanced vegetation + street furniture: registered with the distance-tiered field
    m.trees.forEach((tr, sp) => { if (tr.count) this.field.setItems('tree' + sp, k, tr.mat, tr.col); });
    if (!this.noPcars) m.pcars.forEach((tr, t) => { if (tr.count) this.field.setItems('pcar' + t, k, tr.mat, tr.col); });   // traffic/parked.js owns parked cars when it is on (world.noPcars)
    if (m.lamps.length) {
      const n = m.lamps.length / 3, lm = new Float32Array(n * 16);
      for (let i = 0; i < n; i++) {
        const x = m.lamps[i * 3], y = m.lamps[i * 3 + 1], z = m.lamps[i * 3 + 2], a = (x * 7.1 + z * 3.3) % 6.28, c = Math.cos(a), sn = Math.sin(a), o = i * 16;
        lm[o] = c; lm[o + 2] = -sn; lm[o + 5] = 1; lm[o + 8] = sn; lm[o + 10] = c; lm[o + 12] = x; lm[o + 13] = y; lm[o + 14] = z; lm[o + 15] = 1;
      }
      this.field.setItems('lamp', k, lm, null);
    }
    if (m.signals.length) {
      const n = m.signals.length / 3, sm = new Float32Array(n * 16);
      for (let i = 0; i < n; i++) {
        const x = m.signals[i * 3], y = m.signals[i * 3 + 1], z = m.signals[i * 3 + 2], a = Math.floor(Math.abs(x * 5.3 + z * 2.1) % 4) * 1.5708, c = Math.cos(a), sn = Math.sin(a), o = i * 16;
        sm[o] = c; sm[o + 2] = -sn; sm[o + 5] = 1; sm[o + 8] = sn; sm[o + 10] = c; sm[o + 12] = x; sm[o + 13] = y; sm[o + 14] = z; sm[o + 15] = 1;
      }
      this.field.setItems('signal', k, sm, null);
    }
    if (m.props.length) {
      const per = {};
      for (let i = 0; i < m.props.length; i += 5) (per[m.props[i]] ||= []).push(m.props[i + 1], m.props[i + 2], m.props[i + 3], m.props[i + 4]);
      for (const kd in per) {
        const a = per[kd], n = a.length / 4, pm = new Float32Array(n * 16);
        for (let i = 0; i < n; i++) { const c = Math.cos(a[i * 4 + 3]), sn = Math.sin(a[i * 4 + 3]), o = i * 16; pm[o] = c; pm[o + 2] = -sn; pm[o + 5] = 1; pm[o + 8] = sn; pm[o + 10] = c; pm[o + 12] = a[i * 4]; pm[o + 13] = a[i * 4 + 1]; pm[o + 14] = a[i * 4 + 2]; pm[o + 15] = 1; }
        this.field.setItems('prop' + kd, k, pm, null);
      }
    }
    // collision footprints
    const fp = m.fp; let o = 0;
    while (o < fp.length) {
      const top = fp[o], n = fp[o + 1];
      t.fp.push({ top, n, minx: fp[o + 2], minz: fp[o + 3], maxx: fp[o + 4], maxz: fp[o + 5], o: o + 6, a: fp });
      o += 6 + 2 * n;
    }
    this.root.add(grp);
    this.tiles.set(k, t);
    this.stat.built++; this.stat.msSum += m.ms; this.stat.msMax = Math.max(this.stat.msMax, m.ms);
    if (this.onTile) this.onTile(t, true);
  }
  unload(k, t) {
    this.root.remove(t.group);
    for (const g of t.geoms) g.dispose();
    this.field.delTile(k);
    this.tiles.delete(k);
    if (this.onTile) this.onTile(t, false);
  }
  tileAt(x, z) { return this.tiles.get(key(Math.floor(x / T), Math.floor(z / T))); }
  // ground height for a walker at height y: terrain, or a bridge deck the walker is on/above
  groundAt(x, z, y) {
    let g = this.hf.at(x, z);
    const tx = Math.floor(x / T), tz = Math.floor(z / T);
    for (let dx = -1; dx <= 1; dx++) for (let dz = -1; dz <= 1; dz++) {
      const t = this.tiles.get(key(tx + dx, tz + dz)); if (!t) continue;
      const d = t.decks;
      for (let i = 0; i < d.length; i += 7) {
        const ax = d[i], az = d[i + 1], bx = d[i + 2], bz = d[i + 3];
        const sx = bx - ax, sz = bz - az, l2 = sx * sx + sz * sz || 1;
        let u = ((x - ax) * sx + (z - az) * sz) / l2; if (u < 0 || u > 1) continue;
        const px = ax + sx * u - x, pz = az + sz * u - z;
        if (px * px + pz * pz > d[i + 6] * d[i + 6]) continue;
        const dy = d[i + 4] + (d[i + 5] - d[i + 4]) * u;
        if (dy > g && y > dy - 1.2) g = dy;
      }
    }
    return g;
  }
  // push circle (x,z,r) out of building footprints whose roof is above y; returns [x,z]
  collide(x, z, r, y, out) {
    out[0] = x; out[1] = z;
    const tx = Math.floor(x / T), tz = Math.floor(z / T);
    for (let dx = -1; dx <= 1; dx++) for (let dz = -1; dz <= 1; dz++) {
      const t = this.tiles.get(key(tx + dx, tz + dz)); if (!t) continue;
      for (const b of t.fp) {
        if (y > b.top) continue;
        if (out[0] < b.minx - r || out[0] > b.maxx + r || out[1] < b.minz - r || out[1] > b.maxz + r) continue;
        const a = b.a, n = b.n, o = b.o;
        let inside = false, best = 1e12, bx = 0, bz = 0;
        for (let i = 0, j = n - 1; i < n; j = i++) {
          const xi = a[o + 2 * i], zi = a[o + 2 * i + 1], xj = a[o + 2 * j], zj = a[o + 2 * j + 1];
          if ((zi > out[1]) !== (zj > out[1]) && out[0] < (xj - xi) * (out[1] - zi) / (zj - zi) + xi) inside = !inside;
          const ex = xj - xi, ez = zj - zi, l2 = ex * ex + ez * ez || 1;
          let u = ((out[0] - xi) * ex + (out[1] - zi) * ez) / l2; u = u < 0 ? 0 : u > 1 ? 1 : u;
          const cx = xi + ex * u, cz = zi + ez * u, d2 = (cx - out[0]) ** 2 + (cz - out[1]) ** 2;
          if (d2 < best) { best = d2; bx = cx; bz = cz; }
        }
        const d = Math.sqrt(best);
        if (inside) {
          const nx = d > 1e-4 ? (bx - out[0]) / d : 1, nz = d > 1e-4 ? (bz - out[1]) / d : 0;
          out[0] = bx + nx * (r + 0.02); out[1] = bz + nz * (r + 0.02);
        } else if (d < r) {
          const nx = (out[0] - bx) / (d || 1), nz = (out[1] - bz) / (d || 1);
          out[0] = bx + nx * r; out[1] = bz + nz * r;
        }
      }
    }
    return out;
  }
  // is the point inside a building (camera arm test)
  inside(x, z, y) {
    const t = this.tileAt(x, z); if (!t) return false;
    for (const b of t.fp) {
      if (y > b.top || x < b.minx || x > b.maxx || z < b.minz || z > b.maxz) continue;
      const a = b.a, n = b.n, o = b.o; let ins = false;
      for (let i = 0, j = n - 1; i < n; j = i++) {
        const xi = a[o + 2 * i], zi = a[o + 2 * i + 1], xj = a[o + 2 * j], zj = a[o + 2 * j + 1];
        if ((zi > z) !== (zj > z) && x < (xj - xi) * (z - zi) / (zj - zi) + xi) ins = !ins;
      }
      if (ins) return true;
    }
    return false;
  }
}
