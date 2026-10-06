// Parked cars (world_builder.gd _parked_cars / _parked_lots): Main St's 60 degree angled bays on both kerbs (~96 % full, gaps at junction mouths, road strip + stall lines drawn
// beyond the carriageway), and ~35 % of the surface lots in data/parking_lots.json. Built per streamed tile (deck / building footprints of the tile are known then), drawn as
// instanced kit cars within DRAW_R of the rider, and each car near the rider is a collision box (player.obst).
import * as THREE from 'three';
import { CarInstances } from './carview.js';
import { CAR_DIM } from './sim.js';
import { sample } from './net.js';

const T = 256, DRAW_R = 230, STALL_ALONG = 3.12, JUNCTION_CLEAR = 14.5, MAIN_FILL = 0.96, LOT_FILL = 0.35, LOT_CAP = 900;
const BAY_IN = 3.4, BAY_OUT = 8.6, BAY_LIFT = 0.09;
const hash01 = (a, b, c = 0) => { let h = Math.imul(Math.round(a * 10) | 0, 374761393) ^ Math.imul(Math.round(b * 10) | 0, 668265263) ^ Math.imul(c + 1, 2246822519); h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; };
const kindOf = (h) => h < 0.42 ? 0 : h < 0.72 ? 1 : h < 0.9 ? 2 : 3;
const inPoly = (x, z, p) => { let ins = false; const n = p.length / 2; for (let i = 0, j = n - 1; i < n; j = i++) { const xi = p[2 * i], zi = p[2 * i + 1], xj = p[2 * j], zj = p[2 * j + 1]; if ((zi > z) !== (zj > z) && x < (xj - xi) * (z - zi) / (zj - zi) + xi) ins = !ins; } return ins; };

// SAT overlap of two car boxes {x,z,fx,fz,hl,hw}, slightly stricter than tools/check_main_signals.gd
function boxOverlap(a, b) {
  const dx = b.x - a.x, dz = b.z - a.z;
  for (const c of [a, b]) for (const [ux, uz] of [[c.fx, c.fz], [-c.fz, c.fx]]) {
    let r = 0;
    for (const k of [a, b]) r += Math.abs(ux * -k.fz + uz * k.fx) * k.hw + Math.abs(ux * k.fx + uz * k.fz) * k.hl;
    if (Math.abs(dx * ux + dz * uz) >= r + 0.03) return false;
  }
  return true;
}

// a flat quad (p0 p1 = start edge, p2 p3 = end edge) lifted above the ground, wound so it faces up
function quad(pos, idx, hf, p0, p1, p2, p3, lift) {
  const v = pos.length / 3;
  for (const [x, z] of [p0, p1, p2, p3]) pos.push(x, hf.at(x, z) + lift, z);
  const cross = (p1[0] - p0[0]) * (p2[1] - p0[1]) - (p1[1] - p0[1]) * (p2[0] - p0[0]);   // y component of (p1-p0) x (p2-p0) in x/z
  if (cross < 0) idx.push(v, v + 1, v + 2, v + 1, v + 3, v + 2); else idx.push(v, v + 2, v + 1, v + 1, v + 2, v + 3);
}

export class Parked {
  constructor(o) {
    this.scene = o.scene; this.net = o.net; this.hf = o.hf; this.mats = o.mats; this.lots = o.lots || []; this.tiles = new Map();
    this.view = new CarInstances(this.scene, 700, false);
    this.grid = new Map();                       // 3 m cells of placed stalls -> boxes (no two stalls overlap, across tiles)
    this.closed = null; this.closureVersion = 0;   // festival closures: closed(x, z) -> bool; bump closureVersion when they change (bays on a closed street stand empty)
    this.px = 1e9; this.pz = 1e9; this.dirty = true; this.near = []; this.stat = { main: 0, lots: 0, stalls: 0, drawn: 0 };
    this.lineMat = new THREE.MeshLambertMaterial({ color: 0xe6e2d4, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 });
    this.stripMat = null;                        // world.mats.road (kind 4 = asphalt)
    // junction points for the mouth clearance
    this.jg = new Map(); for (const j of this.net.junctions.values()) { const k = Math.floor(j.x / 32) * 100003 + Math.floor(j.z / 32); let a = this.jg.get(k); if (!a) this.jg.set(k, a = []); a.push(j); }
  }
  nearJunction(x, z, r) {
    const cx = Math.floor(x / 32), cz = Math.floor(z / 32);
    for (let a = -1; a <= 1; a++) for (let b = -1; b <= 1; b++) for (const j of this.jg.get((cx + a) * 100003 + cz + b) || []) if ((j.x - x) ** 2 + (j.z - z) ** 2 < r * r) return true;
    return false;
  }
  free(box) {
    const cx = Math.floor(box.x / 3), cz = Math.floor(box.z / 3);
    for (let a = -2; a <= 2; a++) for (let b = -2; b <= 2; b++) for (const o of this.grid.get((cx + a) * 100003 + cz + b) || []) if ((o.x - box.x) ** 2 + (o.z - box.z) ** 2 < 36 && boxOverlap(box, o)) return false;
    return true;
  }
  place(list, x, z, nfx, nfz, type, paint, sx, sz, tile) {
    const L = Math.hypot(nfx, nfz) || 1, fx = nfx / L, fz = nfz / L, d = CAR_DIM[type];
    const box = { x, z, fx, fz, hl: d[0] / 2 * sx, hw: d[1] / 2 * sz };
    if (!this.free(box)) return false;
    const k = Math.floor(x / 3) * 100003 + Math.floor(z / 3); let g = this.grid.get(k); if (!g) this.grid.set(k, g = []); g.push(box);
    list.push({ x, z, y: this.hf.at(x, z) + 0.06, yaw: Math.atan2(-fz, fx), type, paint, sx, sz, fx, fz, hl: box.hl, hw: box.hw, ok: 0, box });
    return true;
  }
  onTile(t, added) {
    const key = t.tx + '_' + t.tz;
    if (!added) { const rec = this.tiles.get(key); if (rec) { for (const c of rec.cars) this.unplace(c.box); this.tiles.delete(key); rec.meshes.forEach(m => { this.scene.remove(m); m.geometry.dispose(); }); this.dirty = true; } return; }
    if (this.tiles.has(key)) return;
    const rec = { cars: [], meshes: [], tx: t.tx, tz: t.tz, decks: t.decks, fp: t.fp };
    this.tiles.set(key, rec);
    const x0 = t.tx * T, z0 = t.tz * T, inTile = (x, z) => x >= x0 && x < x0 + T && z >= z0 && z < z0 + T;
    const onDeck = (x, z) => { for (const nb of this.nbTiles(t)) { const d = nb.decks; for (let i = 0; i < d.length; i += 7) { const ax = d[i], az = d[i + 1], bx = d[i + 2], bz = d[i + 3], sx = bx - ax, sz = bz - az, l2 = sx * sx + sz * sz || 1, u = Math.max(0, Math.min(1, ((x - ax) * sx + (z - az) * sz) / l2)), px = ax + sx * u - x, pz = az + sz * u - z; if (px * px + pz * pz < (d[i + 6] + 6) ** 2) return true; } } return false; };
    this.mainBays(rec, inTile, onDeck, x0, z0);
    this.lotCars(rec, inTile, t);
    if (this.closed) this.markClosed(rec);
    this.dirty = true;
  }
  nbTiles(t) { const out = []; for (let a = -1; a <= 1; a++) for (let b = -1; b <= 1; b++) { const r = this.tiles.get((t.tx + a) + '_' + (t.tz + b)); if (r) out.push(r); } return out; }
  unplace(box) { const k = Math.floor(box.x / 3) * 100003 + Math.floor(box.z / 3), g = this.grid.get(k); if (g) { const i = g.indexOf(box); if (i >= 0) g.splice(i, 1); } }

  // Main St: 3.12 m stalls, the band from BAY_IN to BAY_OUT off the centre line (Godot 3.57..hw-0.35 of a 17 m street), 60 degrees, nose toward the kerb
  mainBays(rec, inTile, onDeck, x0, z0) {
    const pos = [], nor = [], idx = [], upos = [], uidx = [];
    const tmp = {}, hf = this.hf, cOff = (BAY_IN + BAY_OUT) / 2;
    for (const road of this.net.roads) {
      if (!road.main || road.bad) continue;
      const l = road.line;
      if (l.pts[0] < x0 - 3000 || l.pts[0] > x0 + 3000) continue;
      for (const r of [1, -1]) {
        let u = r > 0 ? 2.88 : 0.24, k = 0;
        while (u < l.len - 1) {
          sample(l, u, tmp); const fx = tmp.fx, fz = tmp.fz, ox = -fz, oz = fx, qx = tmp.x + ox * r * cOff, qz = tmp.z + oz * r * cOff;
          u += STALL_ALONG; k++;
          if (!inTile(qx, qz)) continue;
          this.stat.stalls++;
          if (this.nearJunction(tmp.x, tmp.z, JUNCTION_CLEAR) || onDeck(tmp.x, tmp.z)) continue;
          // painted stall: the bay's asphalt between the inner and outer edge along the pitch + a divider line on the leading edge
          const ex = r * (fx * 0.5 + ox * 0.866), ez = r * (fz * 0.5 + oz * 0.866);   // stall axis, inner edge toward the kerb (= the parked car's nose)
          const ax = tmp.x + ox * r * BAY_IN, az = tmp.z + oz * r * BAY_IN, bx = tmp.x + ox * r * BAY_OUT, bz = tmp.z + oz * r * BAY_OUT;
          sample(l, Math.min(l.len, u), tmp); const cx = tmp.x + -tmp.fz * r * BAY_IN, cz = tmp.z + tmp.fx * r * BAY_IN, dx = tmp.x + -tmp.fz * r * BAY_OUT, dz = tmp.z + tmp.fx * r * BAY_OUT;
          quad(upos, uidx, hf, [ax, az], [bx, bz], [cx, cz], [dx, dz], BAY_LIFT);
          const w = 0.07, nx = -ez * w, nz = ex * w;
          quad(pos, idx, hf, [ax - nx, az - nz], [ax + nx, az + nz], [ax + ex * 6 - nx, az + ez * 6 - nz], [ax + ex * 6 + nx, az + ez * 6 + nz], BAY_LIFT + 0.012);
          if (k % 6 < 2 || hash01(qx, qz) > MAIN_FILL) continue;
          const nfx = ex, nfz = ez;   // nose: 60 degrees to the street toward the kerb (Godot: r * (f*0.5 + out*0.866))
          if (this.place(rec.cars, qx, qz, nfx, nfz, kindOf(hash01(qx, qz, 1)), (hash01(qx, qz, 2) * 10) | 0, 0.92, 0.94, rec)) this.stat.main++;
        }
      }
    }
    const mk = (p, ix, mat, order) => { if (!ix.length) return; const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.setIndex(ix); g.computeVertexNormals(); return this.addMesh(rec, g, mat, order); };
    if (upos.length) {   // asphalt strip in the road material's kind-4 surface (uv / aSurf attributes)
      const n = upos.length / 3, g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.Float32BufferAttribute(upos, 3)); g.setIndex(uidx); g.computeVertexNormals();
      g.setAttribute('uv', new THREE.Float32BufferAttribute(new Float32Array(n * 2), 2));
      const sf = new Float32Array(n * 4); for (let i = 0; i < n; i++) { sf[i * 4] = 4; sf[i * 4 + 1] = 4; sf[i * 4 + 2] = 5; sf[i * 4 + 3] = 0.3; }
      g.setAttribute('aSurf', new THREE.BufferAttribute(sf, 4));
      this.addMesh(rec, g, this.mats && this.mats.road ? this.mats.road : this.lineMat, 1, true);
    }
    mk(pos, idx, this.lineMat, 2);
  }
  addMesh(rec, g, mat, order, recv) { const m = new THREE.Mesh(g, mat); m.renderOrder = order; m.receiveShadow = !!recv; m.frustumCulled = true; this.scene.add(m); rec.meshes.push(m); return m; }

  // surface lots: double-loaded rows of 2.6 x 5.4 m stalls along the polygon's longest edge, an aisle after every second row; a stall stays when its middle and both ends
  // are inside the lot and clear of buildings / streets
  lotCars(rec, inTile, t) {
    let n = 0;
    for (const lot of this.lots) {
      const ring = lot.p, m = ring.length / 2;
      let cx = 0, cz = 0; for (let i = 0; i < m; i++) { cx += ring[2 * i] / m; cz += ring[2 * i + 1] / m; }
      if (!inTile(cx, cz) || lot.done === t.tx + '_' + t.tz) continue;
      let best = 0, ax = 1, az = 0;
      for (let i = 0; i < m; i++) { const j = (i + 1) % m, dx = ring[2 * j] - ring[2 * i], dz = ring[2 * j + 1] - ring[2 * i + 1], d = Math.hypot(dx, dz); if (d > best) { best = d; ax = dx / d; az = dz / d; } }
      const px = -az, pz = ax; let lox = 1e9, loz = 1e9, hix = -1e9, hiz = -1e9;
      for (let i = 0; i < m; i++) { const a = (ring[2 * i] - cx) * ax + (ring[2 * i + 1] - cz) * az, b = (ring[2 * i] - cx) * px + (ring[2 * i + 1] - cz) * pz; lox = Math.min(lox, a); hix = Math.max(hix, a); loz = Math.min(loz, b); hiz = Math.max(hiz, b); }
      let v = loz + 3, row = 0;
      while (v < hiz - 2) {
        const facing = row % 2 === 0 ? -1 : 1; let uu = lox + 1.5;
        while (uu < hix - 1) {
          const qx = cx + ax * uu + px * v, qz = cz + az * uu + pz * v; uu += 2.6;
          const e1x = qx + px * 2.6, e1z = qz + pz * 2.6, e2x = qx - px * 2.6, e2z = qz - pz * 2.6;
          if (!(inPoly(qx, qz, ring) && inPoly(e1x, e1z, ring) && inPoly(e2x, e2z, ring))) continue;
          if (hash01(qx, qz, 7) > LOT_FILL) continue;
          if (this.blockedSpot(qx, qz, t, 1.5) || this.blockedSpot(e1x, e1z, t, 0.3) || this.blockedSpot(e2x, e2z, t, 0.3)) continue;
          if (this.place(rec.cars, qx, qz, px * facing, pz * facing, kindOf(hash01(qx, qz, 1)), (hash01(qx, qz, 2) * 10) | 0, 1, 1, rec)) { n++; if (this.stat.lots + n >= LOT_CAP) return; }
        }
        row++; v += row % 2 === 1 ? 5.4 : 12;
      }
    }
    this.stat.lots += n;
  }
  blockedSpot(x, z, t, margin) {
    if (this.net.nearRoad(x, z, 8) < margin) return true;
    for (const nb of this.nbTiles(t)) for (const b of nb.fp || []) {
      if (x < b.minx - margin || x > b.maxx + margin || z < b.minz - margin || z > b.maxz + margin) continue;
      const a = b.a, o = b.o, cnt = b.n; let ins = false;
      for (let i = 0, j = cnt - 1; i < cnt; j = i++) { const xi = a[o + 2 * i], zi = a[o + 2 * i + 1], xj = a[o + 2 * j], zj = a[o + 2 * j + 1]; if ((zi > z) !== (zj > z) && x < (xj - xi) * (z - zi) / (zj - zi) + xi) ins = !ins; }
      if (ins) return true;
    }
    return false;
  }

  setClosed(fn) { this.closed = fn; this.closureVersion++; this.dirty = true; for (const rec of this.tiles.values()) this.markClosed(rec); }
  markClosed(rec) { for (const c of rec.cars) { c.clv = this.closureVersion; c.cl = this.closed ? this.closed(c.x, c.z) : false; } }
  // per frame: re-bin the cars round the rider every ~12 m (or when tiles change), colliders for the ones within 14 m
  update(px, pz, obst) {
    if (this.dirty || Math.abs(px - this.px) > 12 || Math.abs(pz - this.pz) > 12) {
      this.dirty = false; this.px = px; this.pz = pz;
      const v = this.view; v.begin(); this.near.length = 0; let n = 0;
      for (const rec of this.tiles.values()) for (const c of rec.cars) {
        const dx = c.x - px, dz = c.z - pz, d2 = dx * dx + dz * dz;
        if (d2 > DRAW_R * DRAW_R) continue;
        if (this.closed) { if (c.clv !== this.closureVersion) { c.clv = this.closureVersion; c.cl = this.closed(c.x, c.z); } if (c.cl) continue; }
        v.add(c.type, c.x, c.y, c.z, c.yaw, c.paint, d2, c.sx, c.sz); n++;
        if (d2 < 40 * 40) this.near.push(c);
      }
      v.end(); this.stat.drawn = n;
    }
    if (obst) for (const c of this.near) { const dx = c.x - px, dz = c.z - pz; if (dx * dx + dz * dz < 16 * 16) obst.add(c.x, c.z, c.y, c.hw, c.hl, c.fx, c.fz, 1.45); }
  }
}
