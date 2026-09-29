// Shared builders for the town / park set pieces (Travelers Rest, Furman, Paris Mountain): brick shopfronts, cottages, shelters, trees, lakes, lamp posts. All draw into Batches
// (one draw per batch), placed by real coordinates with the area's ground function. Local frame of a building: front faces local -z (towards the street), yaw = heading of the front's normal.
import * as THREE from 'three';
import { Batch } from './gfx.js';

export const BRICK = ['#b0604a', '#a4553f', '#c07a5a', '#8e4a3b', '#b9866a', '#c9a27c', '#a86a55'];
export const TRIM = '#efe4cb';
export const hash = (x, z) => { let h = Math.imul(Math.floor(x * 7.31) ^ Math.imul(Math.floor(z * 3.17), 374761393), 668265263); h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; };
export const low = (g, x, z, r = 4) => Math.min(g(x, z), g(x + r, z), g(x - r, z), g(x, z + r), g(x, z - r), g(x + r, z + r), g(x - r, z - r));

// a two-storey brick shopfront: body, cornice, storefront glass (lit at night), door, awning, upper windows, sign board queued on the atlas
export function shopfront(b, atlas, s, g) {
  const { x, z, yaw, w, d, h, name } = s, y = low(g, x, z, Math.min(w, d) * 0.45), ry = -yaw, rnd = hash(x, z), brick = s.brick || BRICK[Math.floor(rnd * BRICK.length)];
  const awn = s.awning || ['#3f7f6a', '#b8433c', '#2f6db0', '#d9a441', '#5a3a2a', '#2e7f8c'][Math.floor(rnd * 6.9 + 1.3) % 6];
  b.group(x, y - 0.8, z, ry, (l) => {
    l.box(0, 0, 0, w, h + 0.8, d, brick);
    l.box(0, h + 0.8, 0, w + 0.4, 0.4, d + 0.4, TRIM);                                   // cornice
    if (rnd > 0.55) l.box(0, h + 1.2, -d / 2 + 0.25, w * 0.5, 0.9, 0.35, brick);        // stepped parapet
    l.box(0, h + 1.2 - 0.05, 0, w - 0.4, 0.06, d - 0.4, '#5b5f63');
    const fz = -d / 2 - 0.03, gw = w - 1.6, floors = h > 6.4 ? 2 : 1;
    l.vq(-gw / 2, fz, gw / 2, fz, 1.3, 3.9, '#6f95a6', 0, -1, 3);                          // storefront glass
    l.vq(-gw / 2 - 0.25, fz - 0.01, -gw / 2, fz - 0.01, 1.0, 4.1, TRIM, 0, -1); l.vq(gw / 2, fz - 0.01, gw / 2 + 0.25, fz - 0.01, 1.0, 4.1, TRIM, 0, -1);
    l.box(0, 0.8, fz - 0.06, w - 0.6, 0.5, 0.12, '#4a3a30');                               // kick plate
    const dx = (rnd > 0.5 ? -1 : 1) * (w / 2 - 1.6); l.vq(dx - 0.55, fz - 0.05, dx + 0.55, fz - 0.05, 1.0, 3.3, '#3b4a44', 0, -1); l.box(dx, 0.8, fz - 0.4, 1.4, 0.1, 0.8, '#9a978d');   // door + step
    l.box(0, 4.1, fz - 0.95, w - 0.6, 0.09, 1.9, awn, { rx: 0.3 });                        // awning
    for (let k = 0; k < 8; k++) l.box(-((w - 0.6) / 2) + k * (w - 0.6) / 7, 3.15, fz - 1.6, 0.05, 0.5, 0.05, TRIM);
    for (let f = 0; f < floors; f++) { const cols = Math.max(2, Math.floor((w - 1.2) / 2.6)); for (let i = 0; i < cols; i++) { const cx = -w / 2 + (i + 0.5) * w / cols, y0 = 4.9 + f * 2.5; l.vq(cx - 0.55, fz, cx + 0.55, fz, y0, y0 + 1.5, '#5d7c8e', 0, -1, 3); l.box(cx, y0 + 1.5, fz - 0.09, 1.4, 0.18, 0.18, TRIM); l.box(cx, y0 - 0.15, fz - 0.12, 1.3, 0.12, 0.24, TRIM); } }
    if (s.tall) l.box(0, h + 1.6, 0, w * 0.35, 1.2, d * 0.4, brick);
  });
  if (name) { const sw = Math.min(w - 0.6, Math.max(3.6, name.length * 0.5 + 1.2)), o = [Math.sin(yaw) * (-0), 0]; const c = Math.cos(ry), sn = Math.sin(ry), lz = -d / 2 - 0.12, px = x + lz * sn, pz = z + lz * c; atlas.add(name.toUpperCase(), sw, 0.8, px, y + 3.75 + 1.05, pz, ry, { bg: s.signBg || '#1f3a34', fg: s.signFg || '#f6e7c1', weight: 700 }); }
  return { x, z, yaw, w, d, top: h + 2, y };
}
// world-space collider polygon for an oriented local box
export function boxPoly(x, z, w, d, yaw) { const ry = -yaw, c = Math.cos(ry), s = Math.sin(ry); return [[-w / 2, -d / 2], [w / 2, -d / 2], [w / 2, d / 2], [-w / 2, d / 2]].flatMap(([a, q]) => [x + a * c + q * s, z - a * s + q * c]); }

export function pine(b, g, x, z, h, hex1 = '#2f5a3b', hex2 = '#3a6a44') {
  const y = g(x, z); b.cyl(x, y - 0.3, z, 0.1, 0.22, h * 0.3, '#6a4e38', { seg: 5 });
  b.cone(x, y + h * 0.16, z, h * 0.3, h * 0.42, hex1, { seg: 7 }); b.cone(x, y + h * 0.42, z, h * 0.24, h * 0.36, hex2, { seg: 7 }); b.cone(x, y + h * 0.64, z, h * 0.17, h * 0.34, hex1, { seg: 7 });
}
export function oak(b, g, x, z, h, hex, hex2) {
  const y = g(x, z); b.cyl(x, y - 0.3, z, 0.16, 0.28, h * 0.55, '#6f5238', { seg: 5 });
  b.ell(x, y + h * 0.72, z, h * 0.34, h * 0.26, h * 0.32, hex, { seg: 7 }); b.ell(x + h * 0.14, y + h * 0.92, z - h * 0.06, h * 0.22, h * 0.18, h * 0.22, hex2 || hex, { seg: 6 });
}
// a forest disc: deterministic scatter of pines + hardwoods, thinning outwards; avoid(x, z) -> true to keep a spot clear
export function forest(b, g, cx, cz, R, o = {}) {
  const step = o.step || 9, pal = o.oak || ['#5f8f3f', '#7aa64a'];
  for (let x = cx - R; x <= cx + R; x += step) for (let z = cz - R; z <= cz + R; z += step) {
    const r = hash(x, z), px = x + (hash(z, x) - 0.5) * step * 0.9, pz = z + (hash(x + 9, z + 4) - 0.5) * step * 0.9, d = Math.hypot(px - cx, pz - cz);
    if (d > R || r > (o.dens ?? 0.6) * (1 - (d / R) ** 2 * 0.8)) continue; if (o.avoid && o.avoid(px, pz)) continue;
    const h = 8 + hash(px, pz) * 9;
    if (hash(pz, px) < (o.pines ?? 0.55)) pine(b, g, px, pz, h); else { const k = hash(px + 3, pz + 5); oak(b, g, px, pz, h, k > 0.5 ? pal[0] : pal[1], pal[0]); }
  }
}
// a draped-lake polygon: irregular ellipse. Returns {pts, level, inside(x,z)}; level = a low percentile of the ground inside (water fills the basin, higher banks poke through)
export function lakeShape(g, cx, cz, rx, rz, rot, seed = 1, pct = 0.3) {
  const n = 40, pts = [], c = Math.cos(rot), s = Math.sin(rot);
  for (let i = 0; i < n; i++) { const a = i / n * Math.PI * 2, k = 1 + 0.13 * Math.sin(a * 3 + seed) + 0.07 * Math.sin(a * 5 + seed * 2.1) + 0.04 * Math.cos(a * 8 + seed); const lx = Math.cos(a) * rx * k, lz = Math.sin(a) * rz * k; pts.push([cx + lx * c - lz * s, cz + lx * s + lz * c]); }
  const hs = []; for (let i = -6; i <= 6; i++) for (let j = -6; j <= 6; j++) { const lx = i / 6 * rx * 0.85, lz = j / 6 * rz * 0.85; if ((lx / rx) ** 2 + (lz / rz) ** 2 < 0.7) hs.push(g(cx + lx * c - lz * s, cz + lx * s + lz * c)); }
  hs.sort((p, q) => p - q); const level = hs[Math.floor(hs.length * pct)] + 0.15;
  const inside = (x, z) => { let ins = false; for (let i = 0, j = n - 1; i < n; j = i++) if ((pts[i][1] > z) !== (pts[j][1] > z) && x < (pts[j][0] - pts[i][0]) * (z - pts[i][1]) / (pts[j][1] - pts[i][1]) + pts[i][0]) ins = !ins; return ins; };
  return { pts, level, inside, cx, cz, rx, rz };
}
export function lamp(b, g, x, z, hex = '#3a4048', lights = null) {
  const y = g(x, z); b.cyl(x, y, z, 0.05, 0.09, 4.2, hex, { seg: 6 }); b.ell(x, y + 4.35, z, 0.22, 0.28, 0.22, '#f2e6c0', { seg: 6, mask: 3 }); if (lights) lights.add(x, y + 4.3, z, [1, 0.86, 0.55], 0.9);
}
export function bench(b, g, x, z, yaw) { const y = g(x, z); b.group(x, y, z, -yaw, (l) => { l.box(0, 0.42, 0, 1.8, 0.09, 0.5, '#a37a52'); l.box(0, 0.55, 0.24, 1.8, 0.5, 0.07, '#a37a52'); for (const s of [-0.75, 0.75]) l.box(s, 0, 0, 0.08, 0.42, 0.44, '#3a4048'); }); }
export function picnic(b, g, x, z, yaw) { const y = g(x, z); b.group(x, y, z, -yaw, (l) => { l.box(0, 0.72, 0, 2.0, 0.07, 0.8, '#a37a52'); for (const s of [-0.7, 0.7]) { l.box(0, 0.42, s * 1.0, 2.0, 0.07, 0.3, '#a37a52'); } l.box(-0.8, 0, 0, 0.08, 0.72, 0.9, '#6f5238'); l.box(0.8, 0, 0, 0.08, 0.72, 0.9, '#6f5238'); }); }
// an open timber shelter: posts, hip / gable roof, picnic tables under it
export function shelter(b, g, x, z, w, d, yaw, roofHex = '#6f7b73') {
  const y = low(g, x, z, Math.min(w, d) * 0.4); b.group(x, y, z, -yaw, (l) => { for (const sx of [-1, 1]) for (const sz of [-1, 1]) l.box(sx * (w / 2 - 0.3), -0.4, sz * (d / 2 - 0.3), 0.3, 3.6, 0.3, '#7b5c40'); l.box(0, 3.1, 0, w + 0.8, 0.3, d + 0.8, '#5c4632'); l.gable(0, 3.4, 0, w, d, 1.5, roofHex, { over: 0.7 }); l.box(0, -0.05, 0, w - 0.4, 0.08, d - 0.4, '#a8a397'); });
  return boxPoly(x, z, w, d, yaw);
}
export const quadPoly = (cx, cz, h, ry = 0) => [[-h, -h], [h, -h], [h, h], [-h, h]].flatMap(([a, b]) => [cx + a * Math.cos(ry) + b * Math.sin(ry), cz - a * Math.sin(ry) + b * Math.cos(ry)]);
export function dock(b, g, x, z, yaw, len, level) { b.group(x, level - 0.05, z, -yaw, (l) => { for (let i = 0; i < len / 1.1; i++) l.box(0, 0, -i * 1.1, 2.2, 0.12, 1.0, '#8a6a4a'); for (let i = 0; i <= len / 3; i++) for (const s of [-1, 1]) l.box(s * 1.05, -0.9, -i * 3, 0.16, 1.5, 0.16, '#5c4632'); }); }
export function river(b, pts, w, hex, lift, g, o = {}) { b.ribbon(pts, w, hex, lift, g, { step: 4, ...o }); }
