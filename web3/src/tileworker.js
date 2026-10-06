// Tile builder worker: fetch + gunzip a .tile, build stylised geometry buffers (roads with markings, sidewalks, bridges, buildings with
// storey windows / trim, lots, water, trees, shrubs, lamps, signals, props, collision footprints, crowd paths, terrain) and transfer them back.
import { Heightfield, gunzip } from './heightfield.js';
import { terrainPatch } from './terrainmesh.js';
import { ShapeUtils, Vector2, Color } from 'three';

let hf = null, meta = null, base = '', TH = [];
const T = 256;
const lin = (hex) => { const c = new Color(hex); return [c.r, c.g, c.b]; };

class Buf {
  constructor() { this.p = []; this.n = []; this.uv = []; this.c = []; this.s = []; }
  v(x, y, z, nx, ny, nz, u, v, r, g, b, s0, s1, s2, s3) {
    this.p.push(x, y, z); this.n.push(nx, ny, nz); this.uv.push(u, v); this.c.push(r, g, b); this.s.push(s0, s1, s2, s3);
  }
  out(tr) {
    const f = a => { const t = new Float32Array(a); tr.push(t.buffer); return t; };
    return { pos: f(this.p), nor: f(this.n), uv: f(this.uv), col: f(this.c), surf: f(this.s), count: this.p.length / 3 };
  }
}
// triangle with an outward-normal hint; flips winding to match. sf = [s0,s1,s2,s3]
function tri(B, a, b, c, n, uvs, col, sf) {
  const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2], vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2];
  const cx = uy * vz - uz * vy, cy = uz * vx - ux * vz, cz = ux * vy - uy * vx;
  let P = [a, b, c], U = uvs;
  if (cx * n[0] + cy * n[1] + cz * n[2] < 0) { P = [a, c, b]; U = [uvs[0], uvs[2], uvs[1]]; }
  for (let i = 0; i < 3; i++) B.v(P[i][0], P[i][1], P[i][2], n[0], n[1], n[2], U[i][0], U[i][1], col[0], col[1], col[2], sf[0], sf[1], sf[2], sf[3]);
}
function hash(x, z) { let h = Math.imul((x * 73.7) | 0, 374761393) ^ Math.imul((z * 91.3) | 0, 668265263); h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; }

// ---- roads ----
const WID = { 1: 12, 2: 11, 3: 10, 4: 9, 5: 8, 6: 6.5, 7: 6, 8: 5, 9: 4, 10: 3, 11: 3.2, 12: 1.8, 20: 11.6 };
const LIFT = { 1: .095, 2: .092, 3: .09, 4: .088, 5: .084, 6: .08, 7: .076, 8: .074, 9: .1, 10: .105, 11: .11, 12: .17, 20: 0 };
// surface kinds (shader): 0 road, 1 sidewalk, 2 trail, 3 brick plaza, 4 lot, 5 bridge deck, 6 stone (parapet / slab), 7 mulch bed
const WHITE = [1, 1, 1];
const STONE = lin('#d9d2c3'), STONE_D = lin('#b9b2a4');

function slab(B, aL, aR, bL, bR, th, hw, u0, u1) {
  // underside + both sides of a bridge slab segment (a = start pair, b = end pair)
  const dn = (p) => [p[0], p[1] - th, p[2]];
  const sf = [6, 0, 0, 0];
  const nx = aL[0] - aR[0], nz = aL[2] - aR[2], l = Math.hypot(nx, nz) || 1;
  tri(B, dn(aL), dn(aR), dn(bL), [0, -1, 0], [[u0, 0], [u0, 1], [u1, 0]], STONE_D, sf);
  tri(B, dn(aR), dn(bR), dn(bL), [0, -1, 0], [[u0, 1], [u1, 1], [u1, 0]], STONE_D, sf);
  tri(B, aL, dn(aL), bL, [nx / l, 0, nz / l], [[u0, 0], [u0, 1], [u1, 0]], STONE, sf);
  tri(B, dn(aL), dn(bL), bL, [nx / l, 0, nz / l], [[u0, 1], [u1, 1], [u1, 0]], STONE, sf);
  tri(B, aR, dn(aR), bR, [-nx / l, 0, -nz / l], [[u0, 0], [u0, 1], [u1, 0]], STONE, sf);
  tri(B, dn(aR), dn(bR), bR, [-nx / l, 0, -nz / l], [[u0, 1], [u1, 1], [u1, 0]], STONE, sf);
}
function parapet(B, a, b, inx, inz, h, t, u0, u1) {
  // wall on the deck edge a->b (edge points at deck level), inset direction (inx,inz) unit
  const ai = [a[0] + inx * t, a[1], a[2] + inz * t], bi = [b[0] + inx * t, b[1], b[2] + inz * t];
  const up = (p) => [p[0], p[1] + h, p[2]];
  const sf = [6, 0, 0, 0];
  tri(B, a, b, up(a), [-inx, 0, -inz], [[u0, 0], [u1, 0], [u0, 1]], STONE, sf);
  tri(B, b, up(b), up(a), [-inx, 0, -inz], [[u1, 0], [u1, 1], [u0, 1]], STONE, sf);
  tri(B, ai, bi, up(ai), [inx, 0, inz], [[u0, 0], [u1, 0], [u0, 1]], STONE, sf);
  tri(B, bi, up(bi), up(ai), [inx, 0, inz], [[u1, 0], [u1, 1], [u0, 1]], STONE, sf);
  tri(B, up(a), up(b), up(ai), [0, 1, 0], [[u0, 0], [u1, 0], [u0, 1]], STONE, sf);
  tri(B, up(b), up(bi), up(ai), [0, 1, 0], [[u1, 0], [u1, 1], [u0, 1]], STONE, sf);
}

const CARCOL = ['#c95a4c', '#4f78b8', '#e2b94a', '#f1eee4', '#454a52', '#5b9a72', '#aab2ba', '#d98a4a', '#7c5aa8', '#8c3b3b'].map(h => { const c = new Color(h); return [c.r, c.g, c.b]; });
function addCar(cars, x, z, yaw, r) {
  const t = r < 0.44 ? 0 : r < 0.72 ? 1 : r < 0.9 ? 2 : 3, L = cars[t];
  const y = hf.at(x, z) + 0.02, c = Math.cos(yaw), s = Math.sin(yaw);
  L.mat.push(c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, x, y, z, 1);
  const col = CARCOL[((r * 977) | 0) % CARCOL.length], j = 0.92 + ((r * 31) % 1) * 0.16;
  L.col.push(col[0] * j, col[1] * j, col[2] * j);
}
function buildRoads(list, R, decks, paths, tr, props, occ, cars) {
  // bridge decks of this tile: a footpath / sidewalk ribbon that runs at ground level under a raised deck would poke through it (the pale wedge across Main St at the Reedy), so those segments are skipped
  const DK = [];
  for (const r of list) {
    if (r.cls === 20 || !r.br || !r.y || r.cls > 8) continue;   // road bridges only
    const w = (WID[r.cls] || 5) / 2 + 0.6, m = r.pts.length / 2;
    for (let i = 1; i < m; i++) DK.push([r.pts[2 * i - 2], r.pts[2 * i - 1], r.pts[2 * i], r.pts[2 * i + 1], r.y[i - 1], r.y[i], w]);
  }
  // a sidewalk / path flagged as a bridge beside a road bridge takes the road deck's height (the source heights ramp 2 to 7 m along it and sliced through the road)
  const deckY = (x, z, margin) => {
    let best = null, bd = 1e9;
    for (let k = 0; k < DK.length; k++) {
      const d = DK[k], sx = d[2] - d[0], sz = d[3] - d[1], l2 = sx * sx + sz * sz || 1; let u = ((x - d[0]) * sx + (z - d[1]) * sz) / l2; if (u < -0.05 || u > 1.05) continue; u = Math.min(1, Math.max(0, u));
      const px = d[0] + sx * u - x, pz = d[1] + sz * u - z, q = Math.hypot(px, pz); if (q > d[6] + margin || q >= bd) continue; bd = q; best = d[4] + (d[5] - d[4]) * u;
    }
    return best;
  };
  const underDeck = (x, z, yr) => {
    for (let k = 0; k < DK.length; k++) {
      const d = DK[k], sx = d[2] - d[0], sz = d[3] - d[1], l2 = sx * sx + sz * sz || 1; let u = ((x - d[0]) * sx + (z - d[1]) * sz) / l2; if (u < -0.05 || u > 1.05) continue; u = Math.min(1, Math.max(0, u));
      const px = d[0] + sx * u - x, pz = d[1] + sz * u - z; if (px * px + pz * pz > d[6] * d[6]) continue;
      if (yr > d[4] + (d[5] - d[4]) * u - 1.0) return true;
    }
    return false;
  };
  for (const r of list) {
    const cls = r.cls, w = WID[cls] || 5, hw = cls === 20 ? 5.8 : w / 2, lift = LIFT[cls] ?? .1;
    const n = r.pts.length / 2;
    if (n < 2) continue;
    const X = new Float32Array(n), Z = new Float32Array(n);
    for (let i = 0; i < n; i++) { X[i] = r.pts[2 * i]; Z[i] = r.pts[2 * i + 1]; }
    const river = cls === 20;
    const g0 = !!(r.flags & 4), g1 = !!(r.flags & 8);
    const target = river ? R.water : R.road;
    const kind = river ? 0 : cls <= 8 ? 0 : cls === 9 ? 3 : cls <= 11 ? 2 : 1;
    let s = 0, prevL = null, prevR = null, prevS = 0, propS = 0, carS = 0, prevBr = false, prevC = null;
    const seed = hash(X[0], Z[0]);
    for (let i = 0; i < n; i++) {
      const i0 = Math.max(0, i - 1), i1 = Math.min(n - 1, i + 1);
      let dx = X[i1] - X[i0], dz = Z[i1] - Z[i0];
      const dl = Math.hypot(dx, dz) || 1; dx /= dl; dz /= dl;
      const nx = -dz, nz = dx;
      if (i > 0) s += Math.hypot(X[i] - X[i - 1], Z[i] - Z[i - 1]);
      const hwi = river && r.br ? r.br[i] / 10 : hw;
      const lx = X[i] + nx * hwi, lz = Z[i] + nz * hwi, rx = X[i] - nx * hwi, rz = Z[i] - nz * hwi;
      const br = !river && !!(r.br && r.br[i]);
      let yc, yl, yr;
      if (r.y && (br || river)) { yc = r.y[i]; if (br && cls >= 9 && DK.length) { const dy = deckY(X[i], Z[i], 3.2); if (dy !== null) yc = dy; } yl = yr = yc + lift; }
      else { yc = hf.at(X[i], Z[i]); yl = hf.at(lx, lz) + lift; yr = hf.at(rx, rz) + lift; if (cls <= 11) { yl = yr = yc + lift; } }
      const L = [lx, yl, lz], Rr = [rx, yr, rz], C = [X[i], (yl + yr) / 2, Z[i]];
      const ghost = (g0 && i === 0) || (g1 && i === n - 1);
      const skipSeg = (g0 && i === 1) || (g1 && i === n - 1);
      if (prevL && !skipSeg) {
        const u0 = prevS, u1 = s;
        const segBr = br && prevBr;
        const inPark=(meta.falls_park_rings||[]).some(ring=>{
          const x=(X[i-1]+X[i])/2,z=(Z[i-1]+Z[i])/2;let inside=false;
          for(let a=0,b=ring.length-1;a<ring.length;b=a++)if((ring[a][1]>z)!==(ring[b][1]>z)&&x<(ring[b][0]-ring[a][0])*(z-ring[a][1])/(ring[b][1]-ring[a][1])+ring[a][0])inside=!inside;
          return inside;
        });
        const k = segBr ? 5 : cls===11 && inPark ? 1 : kind;
        const sf = [k, hw, cls, seed];
        const col = WHITE;
        tri(target, prevL, prevR, L, [0, 1, 0], [[u0, hw], [u0, -hw], [u1, hw]], col, sf);
        tri(target, prevR, Rr, L, [0, 1, 0], [[u0, -hw], [u1, -hw], [u1, hw]], col, sf);
        if (segBr && !river) {
          if (cls !== 12) slab(target, prevL, prevR, L, Rr, 0.9, hw, u0, u1);
          const ex = (L[0] - Rr[0]), ez = (L[2] - Rr[2]), el = Math.hypot(ex, ez) || 1;
          const px = ex / el, pz = ez / el;   // left direction; inset = towards the centre
          if (cls !== 12) { parapet(target, prevL, L, -px, -pz, cls === 11 || cls === 9 ? 0.8 : 0.85, 0.24, u0, u1); parapet(target, prevR, Rr, px, pz, cls === 11 || cls === 9 ? 0.8 : 0.85, 0.24, u0, u1); }
          decks.push(X[i - 1], Z[i - 1], X[i], Z[i], prevC[1], C[1], hw + 0.3);
          // piers on longer spans
          if (((i * 3) % 15) < 3) {
            const gy = hf.at(X[i], Z[i]);
            if (C[1] - gy > 2.5 && cls <= 8) {
              const yb = Math.min(gy, C[1] - 1.0) - 0.4, hh = C[1] - 0.9 - yb, pw = hw * 0.55;
              const qa = [X[i] + nx * pw, C[1] - 0.9, Z[i] + nz * pw], qb = [X[i] - nx * pw, C[1] - 0.9, Z[i] - nz * pw];
              const tk = 0.9, fx = dx * tk, fz = dz * tk;
              const cs = [[qa[0] - fx, qa[2] - fz], [qa[0] + fx, qa[2] + fz], [qb[0] + fx, qb[2] + fz], [qb[0] - fx, qb[2] - fz]];
              for (let e = 0; e < 4; e++) {
                const p = cs[e], q = cs[(e + 1) % 4], mx = q[1] - p[1], mz = -(q[0] - p[0]), ml = Math.hypot(mx, mz) || 1;
                const A0 = [p[0], yb, p[1]], B0 = [q[0], yb, q[1]], A1 = [p[0], yb + hh, p[1]], B1 = [q[0], yb + hh, q[1]];
                tri(target, A0, B0, A1, [mx / ml, 0, mz / ml], [[0, 0], [1, 0], [0, 1]], STONE, [6, 0, 0, 0]); tri(target, B0, B1, A1, [mx / ml, 0, mz / ml], [[1, 0], [1, 1], [0, 1]], STONE, [6, 0, 0, 0]);
              }
            }
          }
        }
        if (!river) {
          const kd = (cls >= 2 && cls <= 8) ? 0 : (cls === 12 || cls === 9 || cls === 11 || cls === 10) ? 1 : -1;
          if (kd >= 0) paths.push(X[i - 1], prevC[1], Z[i - 1], X[i], C[1], Z[i], kd, hw);
          // occupancy for tree/prop placement
          const rr = Math.max(hw, 1.2) + (cls <= 8 ? 1.5 : 0.8);
          for (let a = 0; a <= 1; a += 0.5) { const ox = X[i - 1] + (X[i] - X[i - 1]) * a, oz = Z[i - 1] + (Z[i] - Z[i - 1]) * a; occ.disc(ox, oz, rr); }
        }
      }
      // parked cars along downtown / neighbourhood streets (kerbside, both sides)
      if (cars && !river && !br && !ghost && i > 0 && cls >= 3 && cls <= 8 && hw < 8) {
        const seg = Math.hypot(X[i] - X[i - 1], Z[i] - Z[i - 1]); carS += seg;
        if (carS >= 7.4) {
          carS = 0;
          const dtd = Math.hypot(X[i] - DT[0], Z[i] - DT[1]);
          const pr = dtd < 650 ? 0.55 : dtd < 1200 ? 0.22 : 0.08;
          for (const side of [1, -1]) {
            const rr = hash(X[i] * 3.7 + side, Z[i] * 2.9);
            if (rr > pr) continue;
            const off = hw - 1.15, cx = X[i] + nx * off * side, cz = Z[i] + nz * off * side;
            addCar(cars, cx, cz, Math.atan2(-dz, dx) + (side > 0 ? 0 : Math.PI), hash(cx * 1.3, cz * 1.7));
          }
        }
      }
      // street furniture along the trail / sidewalks
      if (props && !river && !ghost && i > 0 && !br && (cls === 11 || cls === 12)) {
        const seg = Math.hypot(X[i] - X[i - 1], Z[i] - Z[i - 1]); propS += seg;
        const step = cls === 11 ? 60 : 32;
        if (propS >= step) {
          propS = 0;
          const hh = hash(X[i] * 1.7, Z[i] * 1.3);
          const side = hh < 0.5 ? 1 : -1, off = hw + (cls === 11 ? 0.9 : 0.5);
          const px = X[i] + nx * off * side, pz = Z[i] + nz * off * side, py = hf.at(px, pz) + (cls === 12 ? 0.02 : 0.0);
          const yaw = Math.atan2(-nx * side, -nz * side);
          let kd = -1;
          if (cls === 11) kd = hh < 0.16 ? 0 : hh < 0.22 ? 2 : hh < 0.26 ? 4 : hh < 0.29 ? 5 : hh < 0.35 ? 6 : -1;
          else kd = hh < 0.12 ? 1 : hh < 0.17 ? 3 : hh < 0.2 ? 4 : hh < 0.24 ? 0 : hh < 0.27 ? 6 : -1;
          if (kd >= 0) props.push(kd, px, py, pz, yaw);
        }
      }
      prevL = L; prevR = Rr; prevS = s; prevBr = br; prevC = C;
    }
  }
}

// ---- buildings ----
// [style, default height, palette family, gable]  style: 0 residential windows, 1 glass band, 2 storefront brick, 3 industrial, 4 plain
const TYPEDEF = {
  house: [0, 6.5, 'res', 1], detached: [0, 6.5, 'res', 1], semidetached_house: [0, 6.5, 'res', 1], residential: [0, 7, 'res', 1], terrace: [0, 7.5, 'res', 1], cabin: [0, 4.5, 'res', 1], yes: [0, 7, 'res', 0],
  apartments: [0, 14, 'brick', 0], dormitory: [0, 14, 'brick', 0], commercial: [2, 9, 'com', 0], retail: [2, 6.5, 'com', 0], restaurant: [2, 6, 'com', 0],
  office: [1, 18, 'glass', 0], hotel: [1, 24, 'glass', 0], tower: [1, 40, 'glass', 0], university: [0, 13, 'brick', 0], civic: [0, 11, 'stone', 0], school: [0, 8, 'brick', 0],
  kindergarten: [0, 5, 'res', 1], church: [4, 14, 'stone', 1], fire_station: [2, 8, 'brick', 0], train_station: [0, 8, 'brick', 0], sports_centre: [3, 9, 'ind', 0],
  industrial: [3, 8, 'ind', 0], garage: [3, 4, 'ind', 0], garages: [3, 4, 'ind', 0], parking: [3, 10, 'ind', 0], shed: [3, 3.5, 'ind', 0], greenhouse: [4, 3.5, 'ind', 0],
  storage_tank: [4, 10, 'ind', 0], grandstand: [3, 9, 'ind', 0], construction: [3, 6, 'ind', 0], roof: [4, 4, 'ind', 0],
};
const PALS = {
  res: ['#efe4cb', '#dcd2b8', '#c9d6d8', '#d7e0cd', '#ecd3b8', '#f3efe6', '#b5c6d6', '#e8c9b0'].map(lin),
  brick: ['#b0604a', '#a5533f', '#bd7256', '#94493a', '#c98a68'].map(lin),
  com: ['#c9b48e', '#d8c6a4', '#b0604a', '#e4d7bd', '#a8b4a2', '#bd7256'].map(lin),
  glass: ['#7fa0b8', '#8fb0c4', '#6c8ea6', '#a5b8c4', '#b7c6cf'].map(lin),
  stone: ['#e0d8c6', '#d3cbb8', '#c9c2b0'].map(lin),
  ind: ['#c7c2b8', '#b7bcc0', '#d0c3a8', '#a9b0b4'].map(lin),
};
const ROOFS = { res: ['#5d6b7a', '#6c5a55', '#7a6a58', '#4f5b57'].map(lin), brick: ['#8a8f96'].map(lin), com: ['#8a8f96', '#a09a8e'].map(lin), glass: ['#a3a8ae'].map(lin), stone: ['#8a8f96', '#6f7c86'].map(lin), ind: ['#9aa0a6', '#8c9298'].map(lin) };
const DT = [110, -420];   // downtown (Main St) centre

function inPoly(P, x, z) { let ins = false; for (let i = 0, j = P.length - 1; i < P.length; j = i++) { const a = P[i], b = P[j]; if ((a[1] > z) !== (b[1] > z) && x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]) ins = !ins; } return ins; }
function buildBuildings(list, types, R, fp, occ) {
  const B = R.bld;
  for (const b of list) {
    const pts = b.pts;
    const n = pts.length / 2;
    let area = 0;
    for (let i = 0; i < n; i++) { const j = (i + 1) % n; area += pts[2 * i] * pts[2 * j + 1] - pts[2 * j] * pts[2 * i + 1]; }
    area /= 2;
    const P = [];
    if (area < 0) for (let i = n - 1; i >= 0; i--) P.push([pts[2 * i], pts[2 * i + 1]]);
    else for (let i = 0; i < n; i++) P.push([pts[2 * i], pts[2 * i + 1]]);
    const A = Math.abs(area);
    if (A < 8) continue;
    const tname = types[b.type], td = TYPEDEF[tname] || TYPEDEF.yes;
    let H = b.h > 0 ? b.h : td[1];
    if (H < 3.2) H = 3.2;
    const rnd = hash(P[0][0], P[0][1]);
    let cx = 0, cz = 0; for (const p of P) { cx += p[0]; cz += p[1]; } cx /= P.length; cz /= P.length;
    const dtd = Math.hypot(cx - DT[0], cz - DT[1]);
    let fam = td[2], style = td[0];
    if (dtd < 520 && (fam === 'res' || fam === 'com') && H > 8) { fam = 'com'; if (style === 0) style = 2; }
    if (dtd < 380 && H > 24) { fam = 'glass'; style = 1; }
    if (H > 30 && fam === 'com') { fam = 'glass'; style = 1; }
    const wall = PALS[fam][(rnd * PALS[fam].length) | 0], roofc = ROOFS[fam][((rnd * 7.3) % 1 * ROOFS[fam].length) | 0];
    let gmin = 1e9, gmax = -1e9, gs = 0;
    for (const p of P) { const g = hf.at(p[0], p[1]); gmin = Math.min(gmin, g); gmax = Math.max(gmax, g); gs += g; }
    const gm = gs / P.length;
    const baseY = gmin - 0.45, top = gm + H;
    let storeyH = style === 1 ? 4.0 : style === 2 ? 4.2 : style === 3 ? 4.5 : 3.1;
    if (H < 5) storeyH = Math.min(storeyH, H - 0.4);
    let minx = 1e9, minz = 1e9, maxx = -1e9, maxz = -1e9;
    for (const p of P) { minx = Math.min(minx, p[0]); maxx = Math.max(maxx, p[0]); minz = Math.min(minz, p[1]); maxz = Math.max(maxz, p[1]); }
    fp.push(top, P.length, minx, minz, maxx, maxz);
    for (const p of P) fp.push(p[0], p[1]);
    if (occ) occ.poly(P, minx, minz, maxx, maxz);
    // Keep footprint collisions and scatter occupancy; the authored landmark supplies the visible facade.
    const hero = (meta.lm_models || []).find(l => {
      if (!l.bounds || l.id === 'liberty_bridge') return false;
      const a = l.h * Math.PI / 180, dx = cx - l.x, dz = cz - l.z;
      const x = Math.cos(a) * dx + Math.sin(a) * dz, z = -Math.sin(a) * dx + Math.cos(a) * dz;
      return x >= l.bounds[0] && x <= l.bounds[0] + l.bounds[2] && z >= l.bounds[1] && z <= l.bounds[1] + l.bounds[3];
    });
    if (hero) {
      // A stadium's open playing field is walkable; the footprint is not a solid building.
      if(hero.id==='fluor_field')fp.splice(fp.length-6-P.length*2);
      continue;
    }
    const gable = td[3] && P.length === 4 && A < 450 && H < 12;
    const par = gable ? 0 : (style === 3 || style === 4 ? 0.3 : 0.55);
    const eave = gable ? top - Math.min(2.6, H * 0.4) : top + par;
    const sfWall = [style, storeyH, eave - gm, rnd];
    const N = P.length;
    let s = rnd * 6;
    for (let i = 0; i < N; i++) {
      const a = P[i], c = P[(i + 1) % N];
      const dx = c[0] - a[0], dz = c[1] - a[1], L = Math.hypot(dx, dz);
      if (L < 0.05) continue;
      const nrm = [dz / L, 0, -dx / L];
      const u0 = s, u1 = s + L; s += L;
      const v0 = baseY - gm, v1 = eave - gm;
      const shade = 1 - 0.05 * (Math.abs(nrm[0]) > Math.abs(nrm[2]) ? 1 : 0);
      const col = [wall[0] * shade, wall[1] * shade, wall[2] * shade];
      const A0 = [a[0], baseY, a[1]], C0 = [c[0], baseY, c[1]], A1 = [a[0], eave, a[1]], C1 = [c[0], eave, c[1]];
      tri(B, A0, C0, A1, nrm, [[u0, v0], [u1, v0], [u0, v1]], col, sfWall);
      tri(B, C0, C1, A1, nrm, [[u1, v0], [u1, v1], [u0, v1]], col, sfWall);
    }
    if (gable) {
      const l01 = Math.hypot(P[1][0] - P[0][0], P[1][1] - P[0][1]), l12 = Math.hypot(P[2][0] - P[1][0], P[2][1] - P[1][1]);
      let s0 = 0, s1 = 1, s2 = 2, s3 = 3;
      if (l01 > l12) { s0 = 1; s1 = 2; s2 = 3; s3 = 0; }
      const m0 = [(P[s0][0] + P[s1][0]) / 2, top, (P[s0][1] + P[s1][1]) / 2], m1 = [(P[s2][0] + P[s3][0]) / 2, top, (P[s2][1] + P[s3][1]) / 2];
      const q = P.map(p => [p[0], eave, p[1]]);
      const rc = [roofc[0] * (0.9 + rnd * 0.2), roofc[1] * (0.9 + rnd * 0.2), roofc[2] * (0.9 + rnd * 0.2)];
      const sfRoof = [10, 0, 0, rnd];
      const sl = (a, b, ma, mb) => {
        const e1 = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], e2 = [ma[0] - a[0], ma[1] - a[1], ma[2] - a[2]];
        let nn = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]];
        const l = Math.hypot(...nn) || 1; nn = nn.map(v => v / l); if (nn[1] < 0) nn = nn.map(v => -v);
        const len = Math.hypot(b[0] - a[0], b[2] - a[2]);
        tri(B, a, b, ma, nn, [[0, 0], [len, 0], [0, 3]], rc, sfRoof);
        tri(B, b, mb, ma, nn, [[len, 0], [len, 3], [0, 3]], rc, sfRoof);
      };
      sl(q[s1], q[s2], m0, m1); sl(q[s3], q[s0], m1, m0);
      const endTri = (a, b, m, o) => {
        const cx2 = (a[0] + b[0]) / 2 - o[0], cz2 = (a[2] + b[2]) / 2 - o[2], l = Math.hypot(cx2, cz2) || 1;
        tri(B, a, b, m, [cx2 / l, 0, cz2 / l], [[0, eave - gm], [Math.hypot(b[0] - a[0], b[2] - a[2]), eave - gm], [Math.hypot(b[0] - a[0], b[2] - a[2]) / 2, top - gm]], wall, [4, storeyH, 99, rnd]);
      };
      endTri(q[s0], q[s1], m0, m1); endTri(q[s2], q[s3], m1, m0);
    } else {
      const contour = P.map(p => new Vector2(p[0], p[1]));
      const tris = ShapeUtils.triangulateShape(contour, []);
      const k = 0.92 + rnd * 0.1;
      const rc = [roofc[0] * k, roofc[1] * k, roofc[2] * k];
      for (const t of tris) {
        const a = [P[t[0]][0], top, P[t[0]][1]], b = [P[t[1]][0], top, P[t[1]][1]], c = [P[t[2]][0], top, P[t[2]][1]];
        tri(B, a, b, c, [0, 1, 0], [[a[0], a[2]], [b[0], b[2]], [c[0], c[2]]], rc, [11, 0, 0, rnd]);
      }
    }
  }
}

function buildPolys(list, R, isWater, levels) {
  const B = isWater ? R.water : R.road;
  list.forEach((pts, li) => {
    const n = pts.length / 2;
    if (n < 3) return;
    const P = [];
    for (let i = 0; i < n; i++) P.push([pts[2 * i], pts[2 * i + 1]]);
    if (P.length > 3 && P[0][0] === P[P.length - 1][0] && P[0][1] === P[P.length - 1][1]) P.pop();
    const tris = ShapeUtils.triangulateShape(P.map(p => new Vector2(p[0], p[1])), []);
    for (const t of tris) {
      const V = t.map(i => { const p = P[i]; return [p[0], isWater ? levels[li] - 0.1 : hf.at(p[0], p[1]) + 0.07, p[1]]; });
      tri(B, V[0], V[1], V[2], [0, 1, 0], V.map(v => [v[0], v[2]]), WHITE, [isWater ? 0 : 4, 0, 0, 0]);
    }
  });
}

class Occ {   // 2 m occupancy grid for one tile (roads / buildings), to keep trees off them
  constructor(x0, z0) { this.x0 = x0; this.z0 = z0; this.n = 128; this.a = new Uint8Array(128 * 128); }
  disc(x, z, r) {
    const i0 = Math.floor((x - r - this.x0) / 2), i1 = Math.floor((x + r - this.x0) / 2), j0 = Math.floor((z - r - this.z0) / 2), j1 = Math.floor((z + r - this.z0) / 2);
    for (let j = Math.max(0, j0); j <= Math.min(127, j1); j++) for (let i = Math.max(0, i0); i <= Math.min(127, i1); i++) {
      const dx = this.x0 + i * 2 + 1 - x, dz = this.z0 + j * 2 + 1 - z; if (dx * dx + dz * dz <= r * r) this.a[j * 128 + i] = 1;
    }
  }
  poly(P, minx, minz, maxx, maxz) {
    const i0 = Math.floor((minx - 1.5 - this.x0) / 2), i1 = Math.floor((maxx + 1.5 - this.x0) / 2), j0 = Math.floor((minz - 1.5 - this.z0) / 2), j1 = Math.floor((maxz + 1.5 - this.z0) / 2);
    for (let j = Math.max(0, j0); j <= Math.min(127, j1); j++) for (let i = Math.max(0, i0); i <= Math.min(127, i1); i++) {
      const x = this.x0 + i * 2 + 1, z = this.z0 + j * 2 + 1;
      if (inPoly(P, x, z) || inPoly(P, x + 1.4, z) || inPoly(P, x - 1.4, z) || inPoly(P, x, z + 1.4) || inPoly(P, x, z - 1.4)) this.a[j * 128 + i] = 1;
    }
  }
  at(x, z) { const i = Math.floor((x - this.x0) / 2), j = Math.floor((z - this.z0) / 2); return i < 0 || j < 0 || i > 127 || j > 127 ? 0 : this.a[j * 128 + i]; }
}

function lotCars(p, cars) {
  const m = p.length / 2, P = [];
  for (let i = 0; i < m; i++) P.push([p[2 * i], p[2 * i + 1]]);
  let a = 1e9, b = 1e9, c = -1e9, d = -1e9; for (const q of P) { a = Math.min(a, q[0]); b = Math.min(b, q[1]); c = Math.max(c, q[0]); d = Math.max(d, q[1]); }
  if ((c - a) * (d - b) < 150 || (c - a) * (d - b) > 30000) return;
  const alongX = (c - a) >= (d - b);
  const sx = alongX ? 2.8 : 5.6, sz = alongX ? 5.6 : 2.8;
  for (let x = a + 3; x < c - 2; x += sx) for (let z = b + 3; z < d - 2; z += sz) {
    const rr = hash(x * 1.9, z * 2.3);
    if (rr > 0.6) continue;
    if (!inPoly(P, x, z) || !inPoly(P, x + sx * 0.4, z) || !inPoly(P, x - sx * 0.4, z) || !inPoly(P, x, z + sz * 0.4) || !inPoly(P, x, z - sz * 0.4)) continue;
    addCar(cars, x, z, alongX ? (rr < 0.3 ? Math.PI / 2 : -Math.PI / 2) : (rr < 0.3 ? 0 : Math.PI), hash(x * 3.1, z * 1.1));
  }
}

async function build(tx, tz) {
  const t0 = performance.now();
  const tr = [];
  const R = { road: new Buf(), bld: new Buf(), water: new Buf() };
  const res = { tx, tz };
  let buf = null;
  try {
    const r = await fetch(`${base}data/tiles/${tx}_${tz}.tile`);
    if (r.ok) buf = await gunzip(await r.arrayBuffer());
  } catch (e) { /* missing tile */ }
  const x0 = tx * T, z0 = tz * T;
  const tp = terrainPatch(hf, x0, z0, 64, 4);
  res.terrain = tp; tr.push(tp.pos.buffer, tp.nor.buffer, tp.uv.buffer);
  const tm = terrainPatch(hf, x0, z0, 32, 8, 0.3);
  res.terrainMid = tm; tr.push(tm.pos.buffer, tm.nor.buffer, tm.uv.buffer);
  const decks = [], paths = [], fp = [], lamps = [], signals = [], trees = [], props = [];
  const cars = Array.from({ length: 4 }, () => ({ mat: [], col: [] }));
  const occ = new Occ(x0, z0);
  if (buf) {
    const dv = new DataView(buf);
    let o = 4;
    const u32 = () => { const v = dv.getUint32(o, true); o += 4; return v; };
    const f32 = () => { const v = dv.getFloat32(o, true); o += 4; return v; };
    const fa = n => { const a = new Float32Array(n); for (let i = 0; i < n; i++) a[i] = f32(); return a; };
    let n = u32();
    const roads = [];
    for (let i = 0; i < n; i++) {
      const cls = dv.getUint8(o), fl = dv.getUint8(o + 1), np = dv.getUint16(o + 2, true); o += 4;
      const pts = fa(np * 2); let y = null, br = null;
      if (fl & 2) { y = fa(np); br = new Uint8Array(buf, o, np).slice(); o += np + ((-np) & 3); }
      roads.push({ cls, flags: fl, pts, y, br });
    }
    n = u32();
    const bl = [];
    for (let i = 0; i < n; i++) { const ty = dv.getUint8(o), np = dv.getUint16(o + 2, true); o += 4; const h = f32(); bl.push({ type: ty, h, pts: fa(np * 2) }); }
    n = u32();
    for (let i = 0; i < n; i++) {
      const xu = dv.getUint16(o, true), zu = dv.getUint16(o + 2, true), at = dv.getUint8(o + 4); o += 5;
      trees.push([x0 + xu / 256, z0 + zu / 256, at, 0]);
    }
    n = u32();
    for (let i = 0; i < n; i++) { const x = f32(), z = f32(), m = dv.getUint8(o), sc = dv.getUint8(o + 1); o += 2; trees.push([x, z, 4096 | (m << 8), sc]); }
    n = u32(); const wat = [], wlv = [];
    for (let i = 0; i < n; i++) { const np = dv.getUint16(o, true); o += 2; wlv.push(f32()); wat.push(fa(np * 2)); }
    n = u32(); const lots = [];
    for (let i = 0; i < n; i++) { const np = dv.getUint16(o, true); o += 2; lots.push(fa(np * 2)); }
    n = u32();
    for (let i = 0; i < n; i++) { const x = f32(), z = f32(); lamps.push(x, hf.at(x, z), z); }
    n = u32();
    for (let i = 0; i < n; i++) { const x = f32(), z = f32(); signals.push(x, hf.at(x, z), z); }
    buildPolys(lots, R, false);
    for (const p of lots) { const m = p.length / 2; const P = []; for (let i = 0; i < m; i++) P.push([p[2 * i], p[2 * i + 1]]); let a = 1e9, b = 1e9, c = -1e9, d = -1e9; for (const q of P) { a = Math.min(a, q[0]); b = Math.min(b, q[1]); c = Math.max(c, q[0]); d = Math.max(d, q[1]); } occ.poly(P, a, b, c, d); }
    buildBuildings(bl, meta.types, R, fp, occ);
    buildRoads(roads, R, decks, paths, tr, props, occ, cars);
    for (const p of lots) lotCars(p, cars);
    buildPolys(wat, R, true, wlv);
  }
  // trees: species picked from the land-cover class of the source record, placed on the shared height function, skipping roads / buildings
  const NS = 8, HM = TH;   // 0 crepe_myrtle 1 dogwood 2 loblolly_pine 3 red_maple 4 river_birch 5 southern_magnolia 6 willow_oak 7 shrub
  const INV = [6, 3, 5, 0, 2, 1];
  const lists = Array.from({ length: NS }, () => ({ mat: [], col: [] }));
  const pick = (ev, grp, r) => {
    if (ev) return r < 0.72 ? 2 : r < 0.84 ? 5 : r < 0.93 ? 6 : 3;
    if (grp === 3) return r < 0.35 ? 4 : r < 0.6 ? 3 : r < 0.92 ? 6 : 2;
    if (grp === 2) return r < 0.42 ? 6 : r < 0.68 ? 3 : r < 0.78 ? 5 : r < 0.88 ? 0 : r < 0.95 ? 1 : 2;
    return r < 0.16 ? 2 : r < 0.5 ? 6 : r < 0.84 ? 3 : r < 0.92 ? 1 : 4;
  };
  const rgb = [0, 0, 0];
  for (let i = 0; i < trees.length; i++) {
    let [x, z, at, inv] = trees[i];
    const isInv = (at & 4096) !== 0;
    const clear=(a,b)=>[-.8,0,.8].every(dx=>[-.8,0,.8].every(dz=>!occ.at(a+dx,b+dz)));
    if(!clear(x,z)){
      if(!isInv)continue;
      let relocated=false;
      for(let distance=2;distance<=12&&!relocated;distance+=2)for(let angle=0;angle<16;angle++){
        const a=x+Math.cos(angle*Math.PI/8)*distance,b=z+Math.sin(angle*Math.PI/8)*distance;
        if(a<tx*T+2||a>(tx+1)*T-2||b<tz*T+2||b>(tz+1)*T-2||!clear(a,b))continue;
        x=a;z=b;relocated=true;break;
      }
      if(!relocated)continue;
    }
    const ev = at & 1, sc = (at >> 1) & 3, grp = (at >> 3) & 3, vr = (at >> 5) & 7;
    const r1 = hash(x * 1.31, z * 0.77);
    let sp = isInv ? INV[((at >> 8) & 15) % 6] : pick(ev, grp, r1);
    let h0 = isInv ? HM[sp] * Math.min(1.4, Math.max(0.7, inv / 20)) : [6.5, 10, 14][Math.min(sc, 2)] * (0.85 + vr * 0.04);
    if (!isInv && sc === 0 && r1 > 0.45) { sp = 7; h0 = HM[7] * (0.8 + vr * 0.08); }
    let scale = h0 / HM[sp];
    scale = Math.min(scale, sp === 2 ? 1.2 : sp === 7 ? 1.6 : sp === 0 || sp === 1 ? 1.6 : 1.5); scale = Math.max(scale, 0.55);
    const rot = hash(x, z) * 6.283, cs = Math.cos(rot) * scale, sn = Math.sin(rot) * scale;
    const y = hf.at(x, z) - 0.05;
    const L = lists[sp];
    L.mat.push(cs, 0, -sn, 0, 0, scale, 0, 0, sn, 0, cs, 0, x, y, z, 1);
    const j = hash(x + 3.1, z - 1.7);
    let rr = 0.92 + j * 0.16, gg = 0.92 + j * 0.16, bb = 0.92 + j * 0.12;
    if ((sp === 3 || sp === 6) && j > 0.9) { rr = 1.45; gg = 0.85; bb = 0.5; }   // a few turning
    L.col.push(rr, gg, bb);
  }
  res.trees = lists.map(L => { const m = new Float32Array(L.mat), c = new Float32Array(L.col); tr.push(m.buffer, c.buffer); return { count: c.length / 3, mat: m, col: c }; });
  res.pcars = cars.map(L => { const m = new Float32Array(L.mat), c = new Float32Array(L.col); tr.push(m.buffer, c.buffer); return { count: c.length / 3, mat: m, col: c }; });
  res.props = new Float32Array(props); tr.push(res.props.buffer);
  res.road = R.road.out(tr); res.bld = R.bld.out(tr); res.water = R.water.out(tr);
  const F = a => { const t = new Float32Array(a); tr.push(t.buffer); return t; };
  res.decks = F(decks); res.paths = F(paths); res.fp = F(fp); res.lamps = F(lamps); res.signals = F(signals);
  res.ms = performance.now() - t0;
  return [res, tr];
}

self.onmessage = async (e) => {
  const m = e.data;
  if (m.type === 'init') {
    base = m.base; meta = m.meta; TH = m.treeH;
    hf = await Heightfield.load(base + 'data/terrain.bin');
    self.postMessage({ type: 'ready' });
  } else if (m.type === 'tile') {
    try {
      const [res, tr] = await build(m.tx, m.tz);
      res.type = 'tile';
      self.postMessage(res, tr);
    } catch (err) { console.error('tile ' + m.tx + '_' + m.tz + ' ' + err.stack); self.postMessage({ type: 'tile', tx: m.tx, tz: m.tz, failed: true }); }
  }
};
