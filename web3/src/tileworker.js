// Tile builder worker: fetch + gunzip a .tile, build geometry buffers (roads, buildings, lots, water, trees, lamps,
// collision footprints, crowd paths, terrain patch) and transfer the ArrayBuffers back.
import { Heightfield, gunzip } from './heightfield.js';
import { terrainPatch } from './terrainmesh.js';
import { ShapeUtils, Vector2 } from 'three';

let hf = null, meta = null, base = '';
const T = 256;

class Buf {
  constructor() { this.p = []; this.n = []; this.uv = []; this.c = []; this.s = []; }
  v(x, y, z, nx, ny, nz, u, v, r, g, b, cell, wall, rnd) {
    this.p.push(x, y, z); this.n.push(nx, ny, nz); this.uv.push(u, v); this.c.push(r, g, b); this.s.push(cell, wall, rnd);
  }
  out(tr) {
    const f = a => { const t = new Float32Array(a); tr.push(t.buffer); return t; };
    return { pos: f(this.p), nor: f(this.n), uv: f(this.uv), col: f(this.c), surf: f(this.s), count: this.p.length / 3 };
  }
}
// triangle with an outward-normal hint; flips winding to match
function tri(B, a, b, c, n, uvs, col, cell, wall, rnd) {
  const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2], vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2];
  const cx = uy * vz - uz * vy, cy = uz * vx - ux * vz, cz = ux * vy - uy * vx;
  let P = [a, b, c], U = uvs;
  if (cx * n[0] + cy * n[1] + cz * n[2] < 0) { P = [a, c, b]; U = [uvs[0], uvs[2], uvs[1]]; }
  for (let i = 0; i < 3; i++) B.v(P[i][0], P[i][1], P[i][2], n[0], n[1], n[2], U[i][0], U[i][1], col[0], col[1], col[2], cell, wall, rnd);
}
function hash(x, z) { let h = Math.imul((x * 73.7) | 0, 374761393) ^ Math.imul((z * 91.3) | 0, 668265263); h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; }

const WID = { 1: 12, 2: 11, 3: 10, 4: 9, 5: 8, 6: 6.5, 7: 6, 8: 5, 9: 4, 10: 3, 11: 3.2, 12: 1.6, 20: 14 };
const CELL = { 1: 6, 2: 6, 3: 5, 4: 5, 5: 5, 6: 5, 7: 5, 8: 5, 9: 4, 10: 6, 11: 6, 12: 3 };
const LIFT = { 1: .18, 2: .18, 3: .18, 4: .18, 5: .18, 6: .17, 7: .17, 8: .17, 9: .22, 10: .14, 11: .14, 12: .10, 20: 0 };

// resample a polyline at <= 4 m; returns arrays x,z,s (keeps original vertices)
function resample(pts) {
  const X = [], Z = [];
  for (let i = 0; i < pts.length; i += 2) {
    if (i === 0) { X.push(pts[0]); Z.push(pts[1]); continue; }
    const x0 = pts[i - 2], z0 = pts[i - 1], x1 = pts[i], z1 = pts[i + 1];
    const L = Math.hypot(x1 - x0, z1 - z0), n = Math.max(1, Math.ceil(L / 4));
    for (let k = 1; k <= n; k++) { X.push(x0 + (x1 - x0) * k / n); Z.push(z0 + (z1 - z0) * k / n); }
  }
  return [X, Z];
}

function buildRoads(list, R, decks, paths, wbuf, tr, props) {
  const B = R.road;
  for (const r of list) {
    const cls = r.cls, w = WID[cls] || 5, hw = w / 2, cell = CELL[cls] || 5, lift = LIFT[cls] ?? .15;
    const [X, Z] = resample(r.pts);
    const n = X.length;
    if (n < 2) continue;
    const gc = new Float32Array(n);
    for (let i = 0; i < n; i++) gc[i] = hf.at(X[i], Z[i]);
    const h = Float32Array.from(gc);
    const bridge = new Uint8Array(n);
    if (cls === 20) {
      // river: follow the low line
      for (let i = 0; i < n; i++) { let m = 1e9; for (let k = Math.max(0, i - 4); k <= Math.min(n - 1, i + 4); k++) m = Math.min(m, gc[k]); h[i] = m + 0.25; }
    } else {
      // bridge: flagged, or a dip of >2.5 m under both sides within ~45 m (11 samples)
      const K = 11;
      for (let i = 0; i < n; i++) {
        let ml = -1e9, mr = -1e9;
        for (let k = Math.max(0, i - K); k < i; k++) ml = Math.max(ml, gc[k]);
        for (let k = i + 1; k <= Math.min(n - 1, i + K); k++) mr = Math.max(mr, gc[k]);
        const env = Math.min(ml, mr);
        if (env - gc[i] > 2.5) { bridge[i] = 1; h[i] = env; }
      }
      if (r.flags & 1) {   // flagged bridge: straight deck between the (whole-bridge) end heights
        const a = r.y0 - 0.0, b = r.y1;
        for (let i = 0; i < n; i++) { bridge[i] = 1; h[i] = a + (b - a) * i / (n - 1); }
      }
      // smooth along the line (keep bridge flat)
      for (let pass = 0; pass < 2; pass++) {
        const t = Float32Array.from(h);
        for (let i = 1; i < n - 1; i++) if (!bridge[i]) h[i] = (t[i - 1] + 2 * t[i] + t[i + 1]) / 4;
      }
    }
    const hideVis = !!(r.flags & 1) && Math.hypot(X[n >> 1] - 0, Z[n >> 1] - 95.6) < 95;   // the Liberty Bridge glb brings its own deck
    let propS = 0;
    // ribbon
    let s = 0;
    let prevL = null, prevR = null, prevS = 0;
    const col = cls === 11 ? [1, 1, 1] : cls === 12 ? [0.95, 0.95, 0.95] : cls === 20 ? [1, 1, 1] : [0.85, 0.85, 0.88];
    const target = cls === 20 ? wbuf : B;
    for (let i = 0; i < n; i++) {
      const i0 = Math.max(0, i - 1), i1 = Math.min(n - 1, i + 1);
      let dx = X[i1] - X[i0], dz = Z[i1] - Z[i0];
      const dl = Math.hypot(dx, dz) || 1; dx /= dl; dz /= dl;
      const nx = -dz, nz = dx;   // left normal in xz
      if (i > 0) s += Math.hypot(X[i] - X[i - 1], Z[i] - Z[i - 1]);
      const lx = X[i] + nx * hw, lz = Z[i] + nz * hw, rx = X[i] - nx * hw, rz = Z[i] - nz * hw;
      let yl, yr;
      if (bridge[i] || cls === 20) { yl = yr = h[i] + lift; }
      else {
        const c = h[i] - gc[i];
        yl = hf.at(lx, lz) + c + lift; yr = hf.at(rx, rz) + c + lift;
      }
      const L = [lx, yl, lz], Rr = [rx, yr, rz];
      if (prevL && hideVis) {
        if (bridge[i] && bridge[i - 1] && cls !== 20) decks.push(X[i - 1], Z[i - 1], X[i], Z[i], h[i - 1] + lift, h[i] + lift, hw + 0.3);
      } else if (prevL) {
        const u0 = prevS / 6, u1 = s / 6, v0 = -hw / 6, v1 = hw / 6;
        tri(target, prevL, prevR, L, [0, 1, 0], [[u0, v1], [u0, v0], [u1, v1]], col, cell, 0, 0);
        tri(target, prevR, Rr, L, [0, 1, 0], [[u0, v0], [u1, v0], [u1, v1]], col, cell, 0, 0);
        if (bridge[i] && bridge[i - 1] && cls !== 20) {   // slab sides
          const th = 0.7, cc = [0.7, 0.7, 0.72];
          const nl = [nx, 0, nz], nr = [-nx, 0, -nz];
          tri(target, prevL, L, [prevL[0], prevL[1] - th, prevL[2]], nl, [[u0, 0], [u1, 0], [u0, .1]], cc, 3, 0, 0);
          tri(target, L, [L[0], L[1] - th, L[2]], [prevL[0], prevL[1] - th, prevL[2]], nl, [[u1, 0], [u1, .1], [u0, .1]], cc, 3, 0, 0);
          tri(target, prevR, Rr, [prevR[0], prevR[1] - th, prevR[2]], nr, [[u0, 0], [u1, 0], [u0, .1]], cc, 3, 0, 0);
          tri(target, Rr, [Rr[0], Rr[1] - th, Rr[2]], [prevR[0], prevR[1] - th, prevR[2]], nr, [[u1, 0], [u1, .1], [u0, .1]], cc, 3, 0, 0);
          // deck record for collision
          decks.push(X[i - 1], Z[i - 1], X[i], Z[i], h[i - 1] + lift, h[i] + lift, hw + 0.3);
        }
        // crowd path segment
        if (cls !== 20) {
          const kind = (cls >= 2 && cls <= 8) ? 0 : (cls === 12 || cls === 9 || cls === 11 || cls === 10) ? 1 : -1;
          if (kind >= 0) paths.push(X[i - 1], h[i - 1] + lift, Z[i - 1], X[i], h[i] + lift, Z[i], kind, hw);
        }
      }
      // street furniture along the trail / sidewalks: bench, planter, trail sign, hydrant, bike rack
      if (props && i > 0 && !bridge[i] && (cls === 11 || cls === 12)) {
        const seg = Math.hypot(X[i] - X[i - 1], Z[i] - Z[i - 1]); propS += seg;
        const step = cls === 11 ? 70 : 34;
        if (propS >= step) {
          propS = 0;
          const hh = hash(X[i] * 1.7, Z[i] * 1.3);
          const side = hh < 0.5 ? 1 : -1, off = hw + (cls === 11 ? 1.5 : 0.7);
          const px = X[i] + nx * off * side, pz = Z[i] + nz * off * side, py = hf.at(px, pz);
          const yaw = Math.atan2(-nx * side, -nz * side);   // face the path
          let kind = -1;
          if (cls === 11) kind = hh < 0.16 ? 0 : hh < 0.22 ? 2 : hh < 0.26 ? 4 : hh < 0.28 ? 5 : -1;
          else kind = hh < 0.14 ? 1 : hh < 0.20 ? 3 : hh < 0.23 ? 4 : hh < 0.25 ? 0 : -1;
          if (kind >= 0) props.push(kind, px, py, pz, yaw);
        }
      }
      prevL = L; prevR = Rr; prevS = s;
    }
  }
}

const TYPEDEF = {
  // wallCell, roofCell, default height, gable(0/1), tint palette id
  house: [2, 11, 6, 1, 'res'], detached: [2, 11, 6, 1, 'res'], semidetached_house: [2, 11, 6, 1, 'res'], residential: [2, 11, 7, 1, 'res'],
  terrace: [0, 11, 7, 1, 'res'], cabin: [15, 11, 4, 1, 'res'], apartments: [0, 13, 14, 0, 'brick'], dormitory: [0, 13, 14, 0, 'brick'],
  commercial: [1, 13, 9, 0, 'com'], retail: [0, 13, 6, 0, 'brick'], office: [1, 13, 18, 0, 'com'], hotel: [3, 13, 22, 0, 'com'],
  industrial: [12, 13, 8, 0, 'ind'], garage: [3, 13, 4, 0, 'ind'], garages: [3, 13, 4, 0, 'ind'], parking: [14, 13, 10, 0, 'ind'],
  church: [0, 11, 14, 1, 'brick'], civic: [1, 13, 10, 0, 'com'], school: [0, 13, 8, 0, 'brick'], university: [0, 13, 13, 0, 'brick'],
  kindergarten: [2, 11, 5, 1, 'res'], tower: [3, 13, 40, 0, 'com'], train_station: [0, 11, 8, 0, 'brick'],
  shed: [12, 12, 3, 0, 'ind'], greenhouse: [2, 13, 3, 0, 'ind'], storage_tank: [12, 12, 10, 0, 'ind'], grandstand: [14, 13, 9, 0, 'ind'],
  sports_centre: [14, 13, 9, 0, 'com'], fire_station: [0, 13, 8, 0, 'brick'], construction: [14, 13, 6, 0, 'ind'],
  roof: [14, 13, 4, 0, 'ind'], restaurant: [0, 13, 6, 0, 'brick'], yes: [2, 13, 7, 0, 'res'],
};
const TINT = {
  res: [[1, 1, 1], [1, .95, .82], [.85, .9, .95], [.95, .85, .8], [.8, .88, .8], [.95, .92, .9]],
  brick: [[1, 1, 1], [.92, .85, .8], [1, .92, .85], [.85, .8, .78]],
  com: [[1, 1, 1], [.9, .93, .96], [.95, .9, .85], [.85, .88, .9]],
  ind: [[1, 1, 1], [.85, .85, .88], [.9, .88, .8]],
};

let heroAnchors = [];
function inPoly(P, x, z) { let ins = false; for (let i = 0, j = P.length - 1; i < P.length; j = i++) { const a = P[i], b = P[j]; if ((a[1] > z) !== (b[1] > z) && x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]) ins = !ins; } return ins; }
function buildBuildings(list, types, R, fp) {
  const B = R.bld;
  for (const b of list) {
    let pts = b.pts;   // Float32Array xz
    let n = pts.length / 2;
    let area = 0;
    for (let i = 0; i < n; i++) { const j = (i + 1) % n; area += pts[2 * i] * pts[2 * j + 1] - pts[2 * j] * pts[2 * i + 1]; }
    area /= 2;
    const P = [];
    if (area < 0) for (let i = n - 1; i >= 0; i--) P.push([pts[2 * i], pts[2 * i + 1]]);
    else for (let i = 0; i < n; i++) P.push([pts[2 * i], pts[2 * i + 1]]);
    const A = Math.abs(area);
    if (A < 6) continue;
    if (heroAnchors.length && heroAnchors.some(a => inPoly(P, a[0], a[1]))) continue;
    const td = TYPEDEF[types[b.type]] || TYPEDEF.yes;
    let H = b.h > 0 ? b.h : td[2];
    if (H < 3) H = 3;
    let gmin = 1e9, gmax = -1e9, gsum = 0;
    for (const p of P) { const g = hf.at(p[0], p[1]); gmin = Math.min(gmin, g); gmax = Math.max(gmax, g); gsum += g; }
    const rnd = hash(P[0][0], P[0][1]);
    const tp = TINT[td[4]]; const tint = tp[(rnd * tp.length) | 0];
    const base = gmin - 0.4, top = gsum / P.length + H;
    const wallCell = td[0], roofCell = td[1];
    const N = P.length;
    // footprint for collision
    let minx = 1e9, minz = 1e9, maxx = -1e9, maxz = -1e9;
    for (const p of P) { minx = Math.min(minx, p[0]); maxx = Math.max(maxx, p[0]); minz = Math.min(minz, p[1]); maxz = Math.max(maxz, p[1]); }
    fp.push(top, N, minx, minz, maxx, maxz);
    for (const p of P) fp.push(p[0], p[1]);
    const gable = td[3] && N === 4 && A < 450 && H < 12;
    const eave = gable ? top - Math.min(2.6, H * 0.4) : top;   // wall top
    let s = rnd * 6;
    for (let i = 0; i < N; i++) {
      const a = P[i], c = P[(i + 1) % N];
      const dx = c[0] - a[0], dz = c[1] - a[1], L = Math.hypot(dx, dz);
      if (L < 0.05) continue;
      const nrm = [dz / L, 0, -dx / L];
      const u0 = s / 6, u1 = (s + L) / 6; s += L;
      const v0 = 0, v1 = (eave - base) / 6;
      const A0 = [a[0], base, a[1]], C0 = [c[0], base, c[1]], A1 = [a[0], eave, a[1]], C1 = [c[0], eave, c[1]];
      const shade = 1 - 0.06 * (Math.abs(nrm[0]) > Math.abs(nrm[2]) ? 1 : 0);
      const col = [tint[0] * shade, tint[1] * shade, tint[2] * shade];
      tri(B, A0, C0, A1, nrm, [[u0, v0], [u1, v0], [u0, v1]], col, wallCell, 1, rnd);
      tri(B, C0, C1, A1, nrm, [[u1, v0], [u1, v1], [u0, v1]], col, wallCell, 1, rnd);
    }
    if (gable) {
      // ridge along the long axis, joining mid-points of the two short sides
      const l01 = Math.hypot(P[1][0] - P[0][0], P[1][1] - P[0][1]), l12 = Math.hypot(P[2][0] - P[1][0], P[2][1] - P[1][1]);
      let s0 = 0, s1 = 1, s2 = 2, s3 = 3;
      if (l01 > l12) { s0 = 1; s1 = 2; s2 = 3; s3 = 0; }   // now s0-s1 is the short side
      const m0 = [(P[s0][0] + P[s1][0]) / 2, top, (P[s0][1] + P[s1][1]) / 2], m1 = [(P[s2][0] + P[s3][0]) / 2, top, (P[s2][1] + P[s3][1]) / 2];
      const q = P.map(p => [p[0], eave, p[1]]);
      const rc = [0.55 + rnd * 0.2, 0.42 + rnd * 0.1, 0.38];
      // slope 1: P[s1],P[s2] side ; slope 2: P[s3],P[s0]
      const sl = (a, b, ma, mb) => {
        const e1 = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], e2 = [ma[0] - a[0], ma[1] - a[1], ma[2] - a[2]];
        let n = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]];
        const l = Math.hypot(...n) || 1; n = n.map(v => v / l); if (n[1] < 0) n = n.map(v => -v);
        const len = Math.hypot(b[0] - a[0], b[2] - a[2]);
        const uv = [[0, 0], [len / 6, 0], [0, 0.5], [len / 6, 0.5]];
        tri(B, a, b, ma, n, [uv[0], uv[1], uv[2]], rc, roofCell, 0, rnd);
        tri(B, b, mb, ma, n, [uv[1], uv[3], uv[2]], rc, roofCell, 0, rnd);
      };
      sl(q[s1], q[s2], m0, m1);
      sl(q[s3], q[s0], m1, m0);
      const wc = [tint[0], tint[1], tint[2]];
      const gt = (a, b, m) => tri(B, a, b, m, [0, 0, 0].map((_, k) => 0), [[0, 0], [1, 0], [.5, .3]], wc, wallCell, 1, rnd);
      // gable end triangles (outward normal = away from opposite end)
      const endTri = (a, b, m, o) => {
        const cx = (a[0] + b[0]) / 2 - o[0], cz = (a[2] + b[2]) / 2 - o[2], l = Math.hypot(cx, cz) || 1;
        tri(B, a, b, m, [cx / l, 0, cz / l], [[0, 0], [Math.hypot(b[0] - a[0], b[2] - a[2]) / 6, 0], [Math.hypot(b[0] - a[0], b[2] - a[2]) / 12, 0.4]], wc, wallCell, 1, rnd);
      };
      endTri(q[s0], q[s1], m0, m1); endTri(q[s2], q[s3], m1, m0);
    } else {
      // flat roof
      const contour = P.map(p => new Vector2(p[0], p[1]));
      const tris = ShapeUtils.triangulateShape(contour, []);
      const rc = [0.8 + rnd * 0.15, 0.8 + rnd * 0.15, 0.8 + rnd * 0.1];
      for (const t of tris) {
        const a = [P[t[0]][0], top, P[t[0]][1]], b = [P[t[1]][0], top, P[t[1]][1]], c = [P[t[2]][0], top, P[t[2]][1]];
        tri(B, a, b, c, [0, 1, 0], [[a[0] / 6, a[2] / 6], [b[0] / 6, b[2] / 6], [c[0] / 6, c[2] / 6]], rc, roofCell, 0, rnd);
      }
    }
  }
}

function buildPolys(list, R, isWater) {
  const B = isWater ? R.water : R.road;
  for (const pts of list) {
    const n = pts.length / 2;
    if (n < 3) continue;
    const P = [];
    for (let i = 0; i < n; i++) P.push([pts[2 * i], pts[2 * i + 1]]);
    if (P.length > 3 && P[0][0] === P[P.length - 1][0] && P[0][1] === P[P.length - 1][1]) P.pop();
    const tris = ShapeUtils.triangulateShape(P.map(p => new Vector2(p[0], p[1])), []);
    let avg = 0, mn = 1e9;
    for (const p of P) { const g = hf.at(p[0], p[1]); avg += g; mn = Math.min(mn, g); }
    avg /= P.length;
    for (const t of tris) {
      const V = t.map(i => { const p = P[i]; const y = isWater ? mn + 0.15 : hf.at(p[0], p[1]) + 0.15; return [p[0], y, p[1]]; });
      tri(B, V[0], V[1], V[2], [0, 1, 0], V.map(v => isWater ? [v[0] / 12, v[2] / 12] : [v[0] / 6, v[2] / 6]), isWater ? [1, 1, 1] : [0.75, 0.75, 0.78], isWater ? 0 : 5, 0, 0);
    }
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
  const tp = terrainPatch(hf, x0, z0, 64, 4, meta.aerial);
  res.terrain = tp; tr.push(tp.pos.buffer, tp.nor.buffer, tp.uv.buffer);
  const tm = terrainPatch(hf, x0, z0, 32, 8, meta.aerial, 0.5);
  res.terrainMid = tm; tr.push(tm.pos.buffer, tm.nor.buffer, tm.uv.buffer);
  const decks = [], paths = [], fp = [], lamps = [], trees = [], props = [];
  if (buf) {
    const dv = new DataView(buf);
    let o = 4;
    const u32 = () => { const v = dv.getUint32(o, true); o += 4; return v; };
    const f32 = () => { const v = dv.getFloat32(o, true); o += 4; return v; };
    const fa = n => { const a = new Float32Array(n); for (let i = 0; i < n; i++) a[i] = f32(); return a; };
    let n = u32();
    const roads = [];
    for (let i = 0; i < n; i++) { const cls = dv.getUint8(o), fl = dv.getUint8(o + 1), np = dv.getUint16(o + 2, true); o += 4; const pts = fa(np * 2); let y0 = 0, y1 = 0; if (fl & 2) { y0 = f32(); y1 = f32(); } roads.push({ cls, flags: fl, pts, y0, y1 }); }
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
    n = u32(); const wat = [];
    for (let i = 0; i < n; i++) { const np = dv.getUint16(o, true); o += 2; wat.push(fa(np * 2)); }
    n = u32(); const lots = [];
    for (let i = 0; i < n; i++) { const np = dv.getUint16(o, true); o += 2; lots.push(fa(np * 2)); }
    n = u32();
    for (let i = 0; i < n; i++) { const x = f32(), z = f32(); lamps.push(x, hf.at(x, z), z); }
    // draw order matters little (polygonOffset); build
    buildPolys(lots, R, false);
    buildRoads(roads, R, decks, paths, R.water, tr, props);
    buildPolys(wat, R, true);
    buildBuildings(bl, meta.types, R, fp);
  }
  // trees -> per-species instance matrices (PS2 glb models: unit = metres, scaled to the crown-detected height) + tint
  const NS = 7, HM = meta.treeH;   // 0 crepe_myrtle 1 dogwood 2 loblolly_pine 3 red_maple 4 river_birch 5 southern_magnolia 6 willow_oak
  const INV = [6, 3, 5, 0, 2, 1];    // inventory model idx (willow, red maple, magnolia, crepe, loblolly, dogwood) -> species
  const lists = Array.from({ length: NS }, () => ({ mat: [], col: [] }));
  const pick = (ev, grp, r) => {
    if (ev) return r < 0.72 ? 2 : r < 0.84 ? 5 : r < 0.93 ? 6 : 3;
    if (grp === 3) return r < 0.35 ? 4 : r < 0.6 ? 3 : r < 0.92 ? 6 : 2;
    if (grp === 2) return r < 0.42 ? 6 : r < 0.68 ? 3 : r < 0.78 ? 5 : r < 0.88 ? 0 : r < 0.95 ? 1 : 2;
    return r < 0.16 ? 2 : r < 0.5 ? 6 : r < 0.84 ? 3 : r < 0.92 ? 1 : 4;
  };
  for (let i = 0; i < trees.length; i++) {
    const [x, z, at, inv] = trees[i];
    const isInv = (at & 4096) !== 0;
    const ev = at & 1, sc = (at >> 1) & 3, grp = (at >> 3) & 3, vr = (at >> 5) & 7;
    const r1 = hash(x * 1.31, z * 0.77);
    const sp = isInv ? INV[((at >> 8) & 15) % 6] : pick(ev, grp, r1);
    let h0 = isInv ? HM[sp] * Math.min(1.5, Math.max(0.6, inv / 20)) : [6.5, 10.5, 15][Math.min(sc, 2)] * (0.85 + vr * 0.045);
    let scale = h0 / HM[sp];
    scale = Math.min(scale, sp === 2 ? 1.25 : sp === 0 || sp === 1 ? 2.2 : 1.7); scale = Math.max(scale, 0.55);
    const rot = hash(x, z) * 6.283, cs = Math.cos(rot) * scale, sn = Math.sin(rot) * scale;
    const y = hf.at(x, z) - 0.1;
    const L = lists[sp];
    L.mat.push(cs, 0, -sn, 0, 0, scale, 0, 0, sn, 0, cs, 0, x, y, z, 1);
    const j = hash(x + 3.1, z - 1.7);
    let r = 0.9 + j * 0.2, g = 0.9 + j * 0.2, b = 0.9 + j * 0.15;
    if (sp !== 2 && sp !== 5 && j > 0.86) { r = 1.5; g = 0.8; b = 0.5; }   // a few turning
    L.col.push(r, g, b);
  }
  res.trees = lists.map(L => { const m = new Float32Array(L.mat), c = new Float32Array(L.col); tr.push(m.buffer, c.buffer); return { count: c.length / 3, mat: m, col: c }; });
  res.props = new Float32Array(props); tr.push(res.props.buffer);
  res.road = R.road.out(tr); res.bld = R.bld.out(tr); res.water = R.water.out(tr);
  const F = a => { const t = new Float32Array(a); tr.push(t.buffer); return t; };
  res.decks = F(decks); res.paths = F(paths); res.fp = F(fp); res.lamps = F(lamps);
  res.ms = performance.now() - t0;
  return [res, tr];
}

self.onmessage = async (e) => {
  const m = e.data;
  if (m.type === 'init') {
    base = m.base; meta = m.meta; heroAnchors = (meta.heroes || []).map(h => h.anchor);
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
