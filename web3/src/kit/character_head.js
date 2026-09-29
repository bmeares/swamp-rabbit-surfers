// Character kit, head: skull, ears, a readable face (eyes with highlights, brows, nose, mouth, cheeks, lashes / freckles / glasses / beard), smooth hair shapes and
// head wear (bike helmet with vents and straps, ball cap, headband, hoods). Built in head-local space: origin = head centre, +z = the face, y up. Roles are semantic
// ('skin' 'hair' 'blush' 'fixed' 'helmet' 'accent' 'top'); the consumers turn them into materials (rider) or shader roles (people).
import * as THREE from 'three';
import { PI2, lerp, clamp, smooth, rows, grid, loft, ellipsoid, tube, place, onSurface, mk } from './character_geo.js';

// head rows [dy, rx, rz, cz]: chin at the bottom, crown at the top (metres, before the head scale)
const OVAL = [[-.170, .018, .020, .078], [-.155, .050, .052, .072], [-.125, .086, .088, .046], [-.080, .112, .114, .016], [-.030, .119, .123, 0], [.030, .121, .127, -.003], [.085, .115, .126, -.008], [.125, .098, .110, -.010], [.155, .062, .076, -.010], [.172, .024, .034, -.010]];
const ROUND = [[-.170, .026, .028, .074], [-.155, .062, .060, .068], [-.125, .098, .096, .044], [-.080, .122, .120, .014], [-.030, .127, .126, 0], [.030, .126, .128, -.003], [.085, .118, .126, -.008], [.125, .100, .110, -.010], [.155, .062, .076, -.010], [.172, .024, .034, -.010]];
export const HEAD_K = 0.84;
const skull = (tab) => (dy) => { const r = rows(tab, dy); return { rx: r[0], rz: r[1], cz: r[2] }; };
const V3 = (x, y, z) => new THREE.Vector3(x, y, z);

// point + outward normal on the face at lateral x, height dy (unscaled head units), plus an optional extra offset out along the normal
function facePoint(hd, x, dy, off = 0) {
  const h = hd(dy), a = Math.asin(clamp(x / h.rx, -0.98, 0.98)), e = 0.004, h2 = hd(dy + e), h1 = hd(dy - e);
  const pz = (hh, aa) => hh.cz + hh.rz * Math.cos(aa), px = (hh, aa) => hh.rx * Math.sin(aa);
  const ty = V3(px(h2, a) - px(h1, a), 2 * e, pz(h2, a) - pz(h1, a)), tx = V3(h.rx * Math.cos(a), 0, -h.rz * Math.sin(a));
  const n = new THREE.Vector3().crossVectors(ty, tx).normalize(); if (n.z < 0) n.negate();
  const p = V3(px(h, a), dy, pz(h, a)); p.addScaledVector(n, off);
  return { p, n };
}
// general shell over the head: from the crown down to `line(angle)` (angle 0 = front .. pi = back), thickness thick(angle, v, dy); `prof` overrides the skull below the chin
function shell(hd, o) {
  const nu = o.nu || 16, nv = o.nv || 8, top = 0.172 + (o.lift || 0);
  return grid(nu, nv, (u, v) => {
    const a = u * PI2, ang = Math.min(a, PI2 - a), vv = Math.pow(v, o.vp || 1.3), low = o.line(ang), dy = lerp(top, low, vv);
    const th = o.thick(ang, vv, dy);
    if (v === 0) return [0, top + 0.016 + th * 0.72, -0.01 + (o.zc || 0)];
    let r = hd(dy); if (o.prof && dy < -0.12) { const p = o.prof(dy), t = smooth(-0.12, -0.15, dy); r = { rx: lerp(r.rx, p[0], t), rz: lerp(r.rz, p[1], t), cz: lerp(r.cz, p[2], t) }; }
    let z = r.cz + (r.rz + th) * Math.cos(a) - (o.back ? o.back(ang, vv) : 0) + (o.front && ang < 0.9 ? o.front(ang, vv) : 0);
    return [(r.rx + th) * Math.sin(a), dy + th * 0.6 * smooth(0, 0.17, dy), z];
  }, true, true);
}
const tab = (pts) => (x) => rows(pts.map(([k, v]) => [k, v]), x)[0];

function baseParts(o = {}) {
  const fem = !!o.fem, lod = o.lod || 0, k = HEAD_K * (o.k || 1), face = o.face || 'oval', P = [], q = o.q || (lod > 0 ? 'far' : 'rider'), low = q === 'far', nr = q === 'near';
  const hd = skull(face === 'round' ? ROUND : OVAL), seg = low ? 6 : nr ? 8 : 10, NR = low ? 5 : nr ? 7 : 9;
  const add = (g, role, part = 9, opt = {}) => { P.push(mk(g, role, part, opt)); return g; };
  const skinCol = { tone: [0.94, 1.02] };
  // skull + neck stub
  const DY = low ? [-0.17, -0.09, 0, 0.09, 0.145, 0.173] : nr ? [-0.17, -0.14, -0.08, -0.02, 0.05, 0.11, 0.152, 0.173] : [-0.17, -0.14, -0.09, -0.03, 0.04, 0.1, 0.145, 0.173];
  add(loft(DY.map(dy => { const r = hd(dy); return { y: dy, rx: r.rx, rz: r.rz, cz: r.cz }; }), { seg, capTop: 0.008, capBot: 0.004, caps: 2 }), 'skin', 9, skinCol);
  if (low) return { P, k, hd };
  // ears
  for (const s of [-1, 1]) add(place(ellipsoid(0.010, 0.027, 0.017, { seg: 5, rings: 3 }), { x: s * (hd(-0.02).rx - 0.001), y: -0.02, z: hd(-0.02).cz - 0.006 }), 'skin', 9, { tone: [0.9, 0.98] });
  // eyes: white, iris, highlight
  const ex = 0.05, ey = -0.004, es = fem ? 1.07 : 1;
  for (const s of [-1, 1]) {
    const { p, n } = facePoint(hd, s * ex, ey, -0.0035);
    if (!nr) add(onSurface(ellipsoid(0.0185 * es, 0.0215 * es, 0.0085, { seg: 7, rings: 3 }), p, n), 'fixed', 9, { hex: '#f7f3ea', tone: [1, 1] });
    const qq = facePoint(hd, s * ex + s * 0.001, ey - 0.002, nr ? 0.0033 : 0.0038).p; const n2 = facePoint(hd, s * ex, ey, 0).n;
    add(onSurface(ellipsoid((nr ? 0.0158 : 0.0128) * es, (nr ? 0.0205 : 0.0172) * es, 0.007, { seg: nr ? 6 : 7, rings: 3 }), qq, n2), 'fixed', 9, { hex: face === 'glasses' ? '#2a2a34' : '#2b1c14', tone: [1, 1] });
    const hq = facePoint(hd, s * ex + s * 0.0055 - 0.0, ey + 0.0065, nr ? 0.0086 : 0.0092).p;
    add(onSurface(ellipsoid(0.0048, 0.0052, 0.0035, { seg: nr ? 4 : 5, rings: 2 }), hq, n2), 'fixed', 9, { hex: '#ffffff', tone: [1, 1] });
    if (fem && !nr) {   // lash flick at the outer corner
      const a = facePoint(hd, s * (ex + 0.012), ey + 0.016, 0.0062).p, b = facePoint(hd, s * (ex + 0.024), ey + 0.024, 0.0062).p, c0 = facePoint(hd, s * (ex + 0.004), ey + 0.02, 0.0062).p;
      add(tube([[c0.x, c0.y, c0.z], [a.x, a.y, a.z], [b.x, b.y, b.z]], [0.0026, 0.0032, 0.0018], { seg: 3 }), 'fixed', 9, { hex: '#241812', tone: [1, 1] });
    }
  }
  // brows (hair colour): thicker and lower for men, a thin arch for women
  for (const s of [-1, 1]) {
    const w = fem ? 0.0042 : 0.0064, by = fem ? 0.043 : 0.038, path = [[0.022, by + 0.003], [0.040, by + 0.008], [0.060, by + 0.008], [0.078, by - 0.002]].map(([x, y]) => { const q = facePoint(hd, s * x, y, 0.0035).p; return [q.x, q.y, q.z]; });
    add(tube(path, [w * 0.8, w, w, w * 0.6], { seg: nr ? 3 : 4, flat: 0.6 }), 'hair', 9, { tone: [1, 1] });
  }
  // nose
  { const { p, n } = facePoint(hd, 0, -0.046, 0.0065); add(onSurface(ellipsoid(0.0125, 0.0155, 0.0135, { seg: nr ? 6 : 7, rings: 3 }), p, n), 'skin', 9, { tone: [1.04, 1.04] });
    if (!nr) { const t = facePoint(hd, 0, -0.06, 0.003); add(onSurface(place(ellipsoid(0.011, 0.005, 0.006, { seg: 5, rings: 2 }), { z: 0.006 }), t.p, t.n), 'skin', 9, { tone: [0.76, 0.76] }); } }
  // mouth
  { const w = 0.024, path = [-1, -0.5, 0, 0.5, 1].map(t => { const q = facePoint(hd, t * w, -0.09 + t * t * 0.0075, 0.0022).p; return [q.x, q.y, q.z]; });
    add(tube(path, [0.0022, 0.0034, 0.0036, 0.0034, 0.0022].map(r => r * (fem ? 1.12 : 1)), { seg: nr ? 3 : 4, flat: 0.55 }), 'fixed', 9, { hex: fem ? '#b9605e' : '#9a5148', tone: [1, 1] }); }
  // cheeks
  for (const s of [-1, 1]) { const { p, n } = facePoint(hd, s * 0.074, -0.052, -0.001); add(onSurface(ellipsoid(0.02, 0.0135, 0.0045, { seg: 6, rings: 2 }), p, n), 'blush', 9, { tone: [1, 1] }); }
  // face presets
  if (face === 'glasses') {
    for (const s of [-1, 1]) {
      const c = facePoint(hd, s * 0.05, 0.0, 0.0), ring = Array.from({ length: nr ? 9 : 13 }, (_, i) => { const a = i / (nr ? 8 : 12) * PI2; return [s * 0.05 + Math.sin(a) * 0.033, 0.0 + Math.cos(a) * 0.028, 0]; }).map(([x, y]) => { const q = facePoint(hd, x, y, 0.015).p; return [q.x, q.y, q.z]; });
      add(tube(ring, 0.0042, { seg: nr ? 3 : 4 }), 'fixed', 9, { hex: '#2c2723', tone: [1, 1], tag: 'glasses' });
      const a = facePoint(hd, s * 0.083, 0.0, 0.014).p, b = facePoint(hd, s * 0.116, 0.0, 0.0).p; add(tube([[a.x, a.y, a.z], [b.x * 1.0, b.y, b.z + 0.02], [b.x, b.y, b.z - 0.03]], 0.0032, { seg: 3 }), 'fixed', 9, { hex: '#2c2723', tone: [1, 1], tag: 'glasses' });
    }
    const a = facePoint(hd, -0.018, 0.006, 0.016).p, b = facePoint(hd, 0.018, 0.006, 0.016).p; add(tube([[a.x, a.y, a.z], [0, a.y + 0.006, a.z + 0.004], [b.x, b.y, b.z]], 0.0034, { seg: 3 }), 'fixed', 9, { hex: '#2c2723', tone: [1, 1], tag: 'glasses' });
  } else if (face === 'freckles') {
    const spots = [[0.05, -0.036], [0.065, -0.044], [0.08, -0.036], [0.058, -0.056], [0.03, -0.028], [0.075, -0.062], [0.016, -0.03]];
    for (const s of [-1, 1]) for (const [x, y] of spots) { const { p, n } = facePoint(hd, s * x, y, 0.0002); add(onSurface(ellipsoid(0.0034, 0.0034, 0.002, { seg: 4, rings: 2 }), p, n), 'skin', 9, { tone: [0.62, 0.62] }); }
  } else if (face === 'beard') {
    const g = grid(nr ? 11 : 15, nr ? 5 : 7, (u, v) => {
      const a = lerp(-1.85, 1.85, u), aa = Math.abs(a), top = lerp(-0.074, 0.005, smooth(0.3, 1.7, aa)) + (aa < 0.3 ? 0.0 : 0), dy = lerp(top, -0.176, v), r = hd(Math.max(dy, -0.168));
      const th = 0.010 + 0.012 * (1 - aa / 1.9) * smooth(-0.05, -0.16, dy) + 0.006 * (1 - Math.abs(v - 0.3));
      return [(r.rx + th) * Math.sin(a), dy - (v > 0.9 ? 0.006 : 0), r.cz + (r.rz + th) * Math.cos(a) + (v > 0.9 ? 0.012 : 0)];
    }, false, true);
    add(g, 'hair', 9, { tone: [0.88, 1], tag: 'beard' });
    const w = 0.032, path = [-1, -0.5, 0, 0.5, 1].map(t => { const q = facePoint(hd, t * w, -0.071 - Math.abs(t) * 0.004 + (1 - Math.abs(t)) * 0.006, 0.0125).p; return [q.x, q.y, q.z]; });
    add(tube(path, [0.0055, 0.0085, 0.009, 0.0085, 0.0055], { seg: 4, flat: 0.8 }), 'hair', 9, { tone: [1, 1], tag: 'beard' });
  }
  return { P, k, hd };
}
const scaled = (P, k) => { for (const p of P) place(p.geo, { s: k }); return P; };
// the whole head (skull, face, hair, head wear), scaled by the head size k
export function headParts(o = {}) {
  const { P, k, hd } = baseParts(o), wear = o.headwear || 'none';
  P.push(...hair(hd, o.hair || 'bald', wear, o), ...headwear(hd, wear, o)); return scaled(P, k);
}
// pieces for the pedestrians, which switch hair / hats / glasses / beards per instance
export function headBase(o = {}) { const { P, k } = baseParts(o); return scaled(P, k); }
export function hairParts(style, wear, o = {}) { const k = HEAD_K * (o.k || 1); return scaled(hair(skull(o.face === 'round' ? ROUND : OVAL), style, wear, o), k); }
export function wearParts(wear, o = {}) { const k = HEAD_K * (o.k || 1); return scaled(headwear(skull(o.face === 'round' ? ROUND : OVAL), wear, { ...o, hair: o.hair }), k); }

// ---------------------------------------------------------------------------------------------------------------- hair
function hair(hd, style, wear, o) {
  const P = [], q = o.q || ((o.lod || 0) > 0 ? 'far' : 'rider'), low = q === 'far', nr = q === 'near', helm = wear === 'helmet', cap = wear === 'cap';
  let nu = low ? 8 : nr ? 11 : 13, nv = low ? 4 : nr ? 6 : 7;
  const T = (pts) => (x) => tab(pts)(x);
  const add = (g, a, b, c) => { const role = typeof a === 'string' ? a : 'hair', opt = (typeof a === 'string' ? c : b) || { tone: [0.8, 1.06] }; P.push(mk(g, role, 9, opt)); return g; };
  if (style === 'bald' || wear === 'rainhood' || wear === 'hood') return P;
  const under = helm || cap;   // hair tucked away: thin shell (inside the helmet), only the nape / tails show below it
  if (under && !nr && !low) { nu = 10; nv = 5; }
  const crop = (line, thick, extra = {}) => shell(hd, { nu, nv, line, thick, ...extra });
  const lineCrop = T([[0, 0.085], [0.55, 0.07], [1.15, 0.03], [1.65, -0.005], [2.35, -0.06], [Math.PI, -0.1]]);
  const thin = under ? 0.5 : 1;
  switch (style) {
    case 'crop': case 'cap': case 'curls': case 'ponytail': case 'bun': {
      const th = (a, v) => (0.011 + 0.017 * Math.sin(Math.min(1, v * 1.15) * Math.PI) ** 0.8) * thin + (style === 'crop' && !under ? 0.006 * smooth(0.6, 0, a) * (1 - v) : 0);
      add(crop(lineCrop, th));
      if (style === 'curls' && !under) {
        const nC = low ? 5 : nr ? 4 : 8;
        for (let i = 0; i < nC; i++) {
          const a = (i / nC) * PI2 + 0.4, ring = i % 3, dy = [0.135, 0.09, 0.04][ring], r = hd(dy), rad = [0.05, 0.048, 0.042][ring];
          if (Math.abs(Math.atan2(Math.sin(a), Math.cos(a))) < 0.5 && ring === 2) continue;
          add(place(ellipsoid(rad, rad * 0.95, rad, { seg: 5, rings: 3 }), { x: Math.sin(a) * (r.rx + 0.006), y: dy + 0.012, z: r.cz + Math.cos(a) * (r.rz + 0.006) }));
        }
        add(place(ellipsoid(0.062, 0.05, 0.06, { seg: 7, rings: 4 }), { y: 0.16, z: -0.012 }));
      } else if (style === 'ponytail' && !low && !nr) {
        const back = under ? -0.148 : -0.14, top = under ? 0.0 : 0.075;
        add(tube([[0, top, back], [0, top - 0.03, back - 0.03], [0, top - 0.09, back - 0.05], [0, top - 0.17, back - 0.045], [0, top - 0.235, back - 0.02]], [0.026, 0.027, 0.026, 0.02, 0.008], { seg: 6, ref: [1, 0, 0] }));
        add(tube([[0, top + 0.006, back + 0.004], [0, top - 0.012, back - 0.01]], 0.03, { seg: 6 }), 'accent', 9, { tone: [1, 1] });
      } else if (style === 'bun' && !under && !low) {
        add(place(ellipsoid(0.056, 0.05, 0.056, { seg: nr ? 6 : 8, rings: nr ? 3 : 5 }), { y: 0.185, z: -0.045 }));
        if (!nr) add(tube([[-0.045, 0.145, -0.045], [0, 0.155, -0.10], [0.045, 0.145, -0.045]], 0.004, { seg: 3 }), 'accent', 9, { tone: [1, 1] });
      } else if (style === 'bun' && under) {
        add(place(ellipsoid(0.048, 0.042, 0.05, { seg: 7, rings: 4 }), { y: -0.05, z: -0.15 }));
      }
      break;
    }
    case 'wave': {
      add(crop(lineCrop, (a, v) => 0.014 + 0.006 * (1 - v) + 0.03 * smooth(0.9, 0, a) * smooth(0.0, 0.45, v) * (1 - smooth(0.5, 1, v))));
      add(place(ellipsoid(0.06, 0.03, 0.05, { seg: 7, rings: 4 }), { x: 0.012, y: 0.14, z: 0.07 }));
      break;
    }
    case 'bob': {
      const line = T([[0, 0.085], [0.5, 0.07], [0.95, -0.06], [1.6, -0.14], [2.4, -0.155], [Math.PI, -0.155]]);
      add(crop(line, (a, v) => (0.014 + 0.028 * smooth(0.1, 1, v)) * (under ? 0.8 : 1) * (0.6 + 0.4 * smooth(0.4, 1.6, a)), { vp: 1.1, nv: nv + 2, prof: (dy) => [0.105, 0.11, -0.005] }));
      break;
    }
    case 'long': {
      const line = T([[0, 0.085], [0.5, 0.07], [0.9, -0.02], [1.3, -0.14], [1.75, -0.23], [2.3, -0.29], [Math.PI, -0.33]]);
      add(crop(line, (a, v) => (0.013 + 0.02 * smooth(0.1, 0.9, v) + 0.006 * Math.sin(a * 3 + v * 5) * smooth(0.4, 1, v)) * (under ? 0.85 : 1) * (0.55 + 0.45 * smooth(0.4, 1.6, a)), { vp: 0.95, nu: nu + 1, nv: nv + 3, prof: (dy) => { const t = clamp((-0.12 - dy) / 0.2); return [lerp(0.105, 0.112, t), lerp(0.11, 0.075, t), lerp(-0.005, -0.06, t)]; } }));
      break;
    }
    case 'afro': {
      if (under) { add(crop(lineCrop, () => 0.008)); break; }
      const line = T([[0, 0.066], [0.7, 0.03], [1.6, -0.03], [2.4, -0.08], [Math.PI, -0.1]]);
      add(crop(line, (a, v) => 0.03 + 0.05 * Math.sin(Math.min(1, v * 1.15) * Math.PI) ** 0.7 + 0.006 * Math.sin(a * 5 + v * 7), { lift: 0.03, nu: nu + 2, nv: nv + 2 }));
      break;
    }
  }
  return P;
}

// ---------------------------------------------------------------------------------------------------------------- head wear
function headwear(hd, wear, o) {
  const P = [], q = o.q || ((o.lod || 0) > 0 ? 'far' : 'rider'), low = q === 'far' || q === 'near', nu = q === 'far' ? 8 : q === 'near' ? 11 : 16, nv = q === 'far' ? 4 : q === 'near' ? 6 : 8, T = (pts) => (x) => tab(pts)(x);
  const add = (g, role, opt = {}, part = 9) => { P.push(mk(g, role, part, { tone: [0.86, 1.04], ...opt })); return g; };
  if (wear === 'helmet') {
    const line = T([[0, 0.088], [0.5, 0.078], [1.0, 0.052], [1.55, 0.03], [2.1, -0.02], [2.7, -0.07], [Math.PI, -0.075]]);
    const thick = (a, v) => 0.021 + 0.006 * Math.sin(v * Math.PI) - 0.004 * smooth(0, 0.6, a) * (1 - v * 0.3);
    const opts = { nu, nv, line, thick, lift: 0.014, vp: 0.9, back: (a, v) => 0.05 * smooth(1.2, 3.0, a) * (1 - v * 0.6) * Math.sin(Math.min(1, v * 2.2 + 0.25) * Math.PI * 0.85), front: (a, v) => 0.02 * (1 - smooth(0, 0.7, a)) * smooth(0.5, 1, v) };
    add(shell(hd, opts), 'helmet', { tone: [0.8, 1.08] });
    if (!low) {
      // surface sampler for vents + straps
      const pt = (ang, v, off) => { const a = ang, vv = Math.pow(v, 0.9), dy = lerp(0.186, line(Math.abs(ang)), vv), r = hd(dy), th = thick(Math.abs(ang), vv, dy) + off; return [(r.rx + th) * Math.sin(a), dy + th * 0.6 * smooth(0, 0.17, dy), r.cz + (r.rz + th) * Math.cos(a) - opts.back(Math.abs(ang), vv) + (Math.abs(ang) < 0.9 ? opts.front(Math.abs(ang), vv) : 0)]; };
      for (const ang of [0.42, 1.05]) for (const s of [-1, 1]) {
        const v0 = 0.22, v1 = ang > 1 ? 0.6 : 0.62, path = Array.from({ length: 5 }, (_, i) => pt(s * ang, lerp(v0, v1, i / 4), 0.0012));
        add(tube(path, [0.007, 0.0105, 0.012, 0.0105, 0.007], { seg: 4, flat: 0.4 }), 'fixed', { hex: '#1f2226', tone: [1, 1] });
      }
      // rim stripe
      add(tube(Array.from({ length: 13 }, (_, i) => { const a = -Math.PI * 0.9 + i / 12 * Math.PI * 1.8; const q = pt(a, 0.985, 0.001); return q; }), 0.0042, { seg: 3 }), 'accent', { tone: [1, 1] });
      // visor lip
      const c = hd(0.075); add(place(loft([{ y: 0, rx: 0.088, rz: 0.06, cz: 0 }, { y: 0.004, rx: 0.088, rz: 0.058, cz: 0 }], { seg: 10, capTop: 0.003 }), { y: 0.082, z: c.cz + c.rz + 0.026, rx: -0.2 }), 'helmet', { tone: [0.7, 0.9] });
      // straps
      for (const s of [-1, 1]) {
        const a = hd(0.03), path = [[s * (a.rx + 0.018), 0.045, 0.005], [s * (a.rx + 0.014), -0.02, 0.028], [s * 0.1, -0.1, 0.05], [s * 0.078, -0.152, 0.075], [s * 0.032, -0.168, 0.088]];
        add(tube(path, 0.0038, { seg: 4, flat: 0.45, ref: [0, 0, 1] }), 'fixed', { hex: '#2a2d31', tone: [1, 1] });
        add(tube([[s * 0.022, -0.166, 0.089], [s * 0.004, -0.17, 0.09]], 0.0085, { seg: 5, flat: 0.7 }), 'fixed', { hex: '#c9ccd0', tone: [1, 1] });
      }
    }
  } else if (wear === 'cap') {
    const line = T([[0, 0.052], [0.6, 0.04], [1.2, 0.02], [1.9, -0.01], [Math.PI, -0.03]]);
    add(shell(hd, { nu, nv, line, thick: (a, v) => 0.014 + 0.012 * (1 - v), lift: 0.018 }), 'helmet');
    const c = hd(0.05);
    add(place(ellipsoid(0.115, 0.007, 0.105, { seg: 10, rings: 3 }), { y: 0.056, z: c.cz + c.rz + 0.048, rx: -0.14 }), 'helmet', { tone: [0.7, 0.92] });
    if (!low) add(place(ellipsoid(0.01, 0.01, 0.01, { seg: 5, rings: 3 }), { y: 0.19, z: -0.01 }), 'helmet', { tone: [1, 1] });
  } else if (wear === 'headband') {
    const inf = 0.007 + (o.hair && o.hair !== 'bald' ? 0.017 : 0), secs = []; for (let i = 0; i <= 4; i++) { const dy = 0.065 + i * 0.011, r = hd(dy); secs.push({ y: dy, rx: r.rx + inf, rz: r.rz + inf, cz: r.cz }); }
    add(loft(secs, { seg: low ? 10 : 16 }), 'accent', { tone: [0.95, 1.02] });
  } else if (wear === 'rainhood' || wear === 'hood') {
    const line = T([[0, 0.078], [0.5, 0.05], [0.85, -0.02], [1.2, -0.11], [1.7, -0.19], [2.5, -0.23], [Math.PI, -0.23]]);
    add(shell(hd, { nu: nu + 2, nv: nv + 2, line, thick: (a, v) => 0.024 + 0.022 * smooth(0.2, 1, v) + 0.012 * smooth(1, 2.6, a), lift: 0.03, vp: 0.85, back: (a, v) => 0.03 * smooth(1.4, 3, a) * v, prof: (dy) => [0.095, 0.1, -0.03] }), 'top', { tone: [0.78, 1.05] });
  }
  return P;
}
