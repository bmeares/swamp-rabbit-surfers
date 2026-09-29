// Paris Mountain State Park (Lake Placid: lake, dam, beach + bathhouse, boathouse dock, shelters, lake trail, forest), the Paris Mountain fire tower ruin on the summit, and Furman
// University (the Bell Tower on its plaza, Furman Lake with swans and a lake path). Landmark set pieces at the real landmark coordinates, stylised kit, lazy by distance.
import * as THREE from 'three';
import { Batch, SignAtlas } from './gfx.js';
import { lakeShape, forest, pine, oak, lamp, bench, picnic, shelter, boxPoly, quadPoly, dock, low, hash } from './town.js';
import { LightBatch } from '../events/fx.js';

const ring = (cx, cz, rx, rz, n = 36, rot = 0) => Array.from({ length: n }, (_, i) => { const a = i / n * Math.PI * 2, x = Math.cos(a) * rx, z = Math.sin(a) * rz; return [cx + x * Math.cos(rot) - z * Math.sin(rot), cz + x * Math.sin(rot) + z * Math.cos(rot)]; });
// a basin near (cx, cz): the lowest smoothed ground within r (so the lake sits in a hollow)
function basin(g, cx, cz, r) { let best = [cx, cz], bh = 1e9; for (let dx = -r; dx <= r; dx += 12) for (let dz = -r; dz <= r; dz += 12) { let s = 0, n = 0; for (const [a, b] of [[0, 0], [30, 0], [-30, 0], [0, 30], [0, -30]]) { s += g(cx + dx + a, cz + dz + b); n++; } s /= n; if (s < bh) { bh = s; best = [cx + dx, cz + dz]; } } return best; }
const outsideAt = (lake, cx, cz, ang, margin) => { for (let r = 5; r < 400; r += 2) { const x = cx + Math.cos(ang) * r, z = cz + Math.sin(ang) * r; if (!lake.inside(x, z)) return [cx + Math.cos(ang) * (r + margin), cz + Math.sin(ang) * (r + margin)]; } return [cx, cz]; };
const scale = (pts, c, k) => pts.map(p => [c[0] + (p[0] - c[0]) * k, c[1] + (p[1] - c[1]) * k]);
// water: a flat sheet at the lake level drawn with the world's water shader, plus an earth bank wall down to the ground round the rim (so the sheet never floats)
function water(ctx, lake, mats, solid) {
  const b = new Batch(); b.poly(lake.pts, '#ffffff', 0, () => lake.level, { maxEdge: 10 }); const n = lake.pts.length, g = ctx.ground;
  for (let i = 0; i < n; i++) { const a = lake.pts[i], c = lake.pts[(i + 1) % n], dx = c[0] - a[0], dz = c[1] - a[1], L = Math.hypot(dx, dz) || 1, lo = Math.min(g(a[0], a[1]), g(c[0], c[1]), g((a[0] + c[0]) / 2, (a[1] + c[1]) / 2)) - 0.6; if (lo < lake.level) { const s = Math.sign((a[0] + c[0]) / 2 - lake.cx) || 1; solid.vq(a[0], a[1], c[0], c[1], lo, lake.level + 0.05, '#7d7458', dz / L * (dx * (a[1] - lake.cz) - dz * (a[0] - lake.cx) > 0 ? -1 : 1) * -1, -dx / L * (dx * (a[1] - lake.cz) - dz * (a[0] - lake.cx) > 0 ? -1 : 1) * -1); } } const m = b.build({ material: mats.water, shadow: false }); m.renderOrder = 2; m.receiveShadow = false; return m; }

export function makeParis(data) {
  const P = data.paris; if (!P) return [];
  return [lakePlacid(P), fireTower(P)];
}
function lakePlacid(P) {
  return {
    id: 'paris_sp', name: 'Paris Mountain State Park', c: P.park, load: 760, hyst: 260,
    build(ctx) {
      const g = ctx.ground, group = new THREE.Group(); group.name = 'paris_sp';
      const solid = new Batch(), deco = new Batch(), atlas = new SignAtlas(), colliders = [], lights = new LightBatch(ctx.scene, true);
      const [bx, bz] = basin(g, P.park[0], P.park[1], 90), lake = lakeShape(g, bx, bz, 108, 60, 0.45, 2, 0.7), C = [bx, bz];
      group.add(water(ctx, lake, ctx.world.mats, solid));
      // shore ring (mud / reeds), lake trail 12 m out, dam at the lowest shore, beach on the south shore
      deco.ribbon(lake.pts.concat([lake.pts[0]]), 7, '#8a8a66', 0.08, g, { step: 4 });
      const trail = scale(lake.pts, C, 1.16).concat([scale(lake.pts, C, 1.16)[0]]); deco.ribbon(trail, 1.8, '#a58a66', 0.18, g, { step: 3 });
      // dam: across the lowest side
      let lo = 0; lake.pts.forEach((p, i) => { if (g(p[0], p[1]) < g(lake.pts[lo][0], lake.pts[lo][1])) lo = i; });
      { const p = lake.pts[lo], ang = Math.atan2(p[1] - bz, p[0] - bx), tx = -Math.sin(ang), tz = Math.cos(ang), ox = p[0] + Math.cos(ang) * 7, oz = p[1] + Math.sin(ang) * 7, top = lake.level + 1.4;
        const pts = [[ox - tx * 34, oz - tz * 34], [ox + tx * 34, oz + tz * 34]]; solid.tube(pts[0][0], top, pts[0][1], pts[1][0], top, pts[1][1], 3.4, '#7d8a5e', { seg: 5 }); deco.ribbon(pts, 3.2, '#a99f86', top - g(ox, oz) + 0.3, () => g(ox, oz), { step: 4 });
        solid.group(ox, top - 1.2, oz, -(Math.atan2(tz, tx)), (l) => { l.box(0, 0, 0, 9, 1.4, 1.4, '#8d877c'); l.box(0, 1.4, 0, 8.4, 0.12, 1.1, '#6b7280'); }); }
      // beach + swim area (south shore), bathhouse behind it
      const bAng = Math.PI * 0.42, beach = outsideAt(lake, bx, bz, bAng, 3), bHeading = bAng;
      deco.poly(ring(beach[0], beach[1], 22, 9, 24, bAng), '#e6d5a8', 0.22, g, { maxEdge: 3 });
      { const bh = outsideAt(lake, bx, bz, bAng, 32), y = low(g, bh[0], bh[1], 10); solid.group(bh[0], y, bh[1], -(bAng + Math.PI / 2) + 0, (l) => { l.box(0, -0.6, 0, 20, 4.4, 8, '#8d877c'); l.box(0, 3.8, 0, 21, 0.3, 9, '#5c4632'); l.gable(0, 4.1, 0, 20, 8, 2.6, '#6f7b73', { over: 0.9 }); for (let i = 0; i < 5; i++) l.vq(-8 + i * 4, -4.05, -6.8 + i * 4, -4.05, 1.4, 3.0, '#5d7c8e', 0, -1, 3); l.box(0, 0, -4.3, 4, 3.2, 0.1, '#3b4a44'); });
        colliders.push({ pts: boxPoly(bh[0], bh[1], 20, 8, bAng + Math.PI / 2), top: 6 }); atlas.add('PARIS MOUNTAIN STATE PARK', 9, 1.0, bh[0] + Math.cos(bAng) * -0, y + 6.2, bh[1] + 0, -(bAng + Math.PI / 2) + Math.PI, { bg: '#4a3a2a', fg: '#f6e7c1' }); }
      // rope line + raft
      for (let i = 0; i < 9; i++) { const a = i / 8 * 1.2 - 0.6, x = beach[0] - Math.cos(bAng) * 6 + Math.cos(bAng + Math.PI / 2) * (i - 4) * 4, z = beach[1] - Math.sin(bAng) * 6 + Math.sin(bAng + Math.PI / 2) * (i - 4) * 4; solid.ell(x, lake.level + 0.1, z, 0.28, 0.2, 0.28, '#e4572e', { seg: 6 }); }
      { const rx = beach[0] - Math.cos(bAng) * 24, rz = beach[1] - Math.sin(bAng) * 24; solid.box(rx, lake.level - 0.1, rz, 4, 0.5, 4, '#e9dfc7'); for (const s of [[-1.6, -1.6], [1.6, 1.6]]) solid.box(rx + s[0], lake.level + 0.4, rz + s[1], 0.15, 1.1, 0.15, '#5c4632'); }
      // boathouse + dock (west shore) with kayaks
      { const a = Math.PI * 1.05, bp = outsideAt(lake, bx, bz, a, 12), y = low(g, bp[0], bp[1], 6); solid.group(bp[0], y, bp[1], -(a + Math.PI / 2), (l) => { l.box(0, -0.6, 0, 11, 3.8, 7, '#7b5c40'); l.gable(0, 3.2, 0, 11, 7, 2.0, '#5a6f66', { over: 0.8 }); l.box(0, 0, -3.55, 3.2, 2.6, 0.1, '#3b4a44'); for (let i = 0; i < 5; i++) l.ell(-4 + i * 2, 0.6, 1.5, 0.35, 0.25, 1.4, ['#e4572e', '#2f6db0', '#f2b134', '#3b8f9a', '#7fb069'][i]); }); colliders.push({ pts: boxPoly(bp[0], bp[1], 11, 7, a + Math.PI / 2), top: 5 });
        const dp = outsideAt(lake, bx, bz, a, -1); dock(solid, g, dp[0], dp[1], a + Math.PI, 22, lake.level); }
      // picnic shelters + tables in the clearing, entrance road + lot, cars
      const clear = [];
      for (const [ang, d] of [[0.15, 44], [-0.55, 48], [2.4, 52]]) { const p = outsideAt(lake, bx, bz, ang, d), poly = shelter(solid, g, p[0], p[1], 10, 7, ang + Math.PI / 2); colliders.push({ pts: poly, top: 4 }); clear.push([p[0], p[1], 12]); for (let k = 0; k < 3; k++) picnic(solid, g, p[0] + (k - 1) * 2.6, p[1] + 0, ang); }
      { const lot = outsideAt(lake, bx, bz, bAng - 0.5, 50), lx = lot[0], lz = lot[1], ly = low(g, lx, lz, 12); const lotPoly = [[-16, -9], [16, -9], [16, 9], [-16, 9]].map(([a, b]) => [lx + a, lz + b]); deco.poly(lotPoly, '#5b5f63', 0.16, g, { maxEdge: 4 }); clear.push([lx, lz, 24]);
        for (let i = 0; i < 9; i++) if (hash(i, lx) > 0.3) { const x = lx - 14 + i * 3.4, z = lz - 4; solid.group(x, g(x, z) + 0.1, z, hash(i, 3) * 0.2, (l) => { l.box(0, 0.35, 0, 1.8, 0.7, 4.2, ['#c9463d', '#dcdcdc', '#2f4f7a', '#3a3f45', '#e8e0c8'][i % 5]); l.box(0, 1.0, 0, 1.6, 0.6, 2.2, '#7fa6bd'); }); }
        const ent = [lx + 60, lz + 130]; deco.ribbon([ent, [lx + 30, lz + 60], [lx + 12, lz + 20], [lx, lz + 9]], 5.6, '#5b5f63', 0.16, g, { step: 4 }); atlas.add('PARIS MOUNTAIN', 4.4, 0.9, lx + 8, g(lx + 8, lz + 30) + 2.2, lz + 30, 0.3, { bg: '#4a3a2a' }); solid.box(lx + 8, g(lx + 8, lz + 30), lz + 30, 0.2, 2.2, 0.2, '#5c4632'); }
      // lamps on the trail near the beach for the evening
      for (let i = 0; i < 8; i++) { const p = trail[Math.floor(i * trail.length / 8)]; lamp(solid, g, p[0], p[1], '#3a4048', lights); }
      // the forest
      forest(solid, g, bx, bz, 300, { dens: 0.78, pines: 0.62, step: 9, avoid: (x, z) => lake.inside(x, z) || lake.inside(...scale([[x, z]], C, 0.86)[0]) || clear.some(c => Math.hypot(x - c[0], z - c[1]) < c[2]) || beachNear(x, z, beach) });
      group.add(solid.build(), deco.build({ decal: true })); lights.build(); const am = atlas.build(); if (am) group.add(am);
      return { group, colliders, lake, dispose() { lights.dispose(); if (am) am.userData.dispose(); } };
    },
  };
}
const beachNear = (x, z, b) => Math.hypot(x - b[0], z - b[1]) < 30;

function fireTower(P) {
  return {
    id: 'paris_fire', name: 'Paris Mountain Fire Tower (ruin)', c: P.fire, load: 620, hyst: 250,
    build(ctx) {
      const g = ctx.ground, group = new THREE.Group(); group.name = 'paris_fire';
      const solid = new Batch(), deco = new Batch(), atlas = new SignAtlas(), colliders = [], decks = [];
      const [fx, fz] = P.fire, y0 = low(g, fx, fz, 4), STONE = '#8a8378', RUST = '#7a4a36', WOOD = '#6f5238';
      // the summit: outcrop boulders, the stone tower base and four broken steel legs
      for (const [dx, dz, s] of [[-7, 5, 2.4], [8, 3, 3.2], [-4, -8, 2.0], [12, -6, 1.6], [3, 10, 1.7], [-13, -2, 2.6], [6, -12, 2.2]]) solid.ell(fx + dx, g(fx + dx, fz + dz) + s * 0.25, fz + dz, s * 1.15, s * 0.62, s * 0.95, hash(dx, dz) > 0.5 ? '#8d877c' : '#7f796e', { seg: 7 });
      solid.group(fx, y0 - 0.6, fz, 0.2, (l) => {
        l.box(0, 0, 0, 7.4, 1.9, 7.4, STONE); l.box(0, 1.9, 0, 6.6, 0.3, 6.6, '#9a9488');
        for (let i = 0; i < 4; i++) for (let k = 0; k < 6; k++) l.box(-3.5 + i * 2.35, 0.3 + k * 0.3 + 1.9 - 1.9 + 0.001, -3.72, 2.3, 0.28, 0.08, k % 2 ? '#7d776c' : '#928c80');   // coursed stone hints on the front
        const legs = [[-2.6, -2.6, 8.4], [2.6, -2.6, 4.6], [2.6, 2.6, 6.8], [-2.6, 2.6, 2.2]];
        for (const [x, z, h] of legs) { l.tube(x * 1.25, 2.2, z * 1.25, x * 0.7, 2.2 + h, z * 0.7, 0.17, RUST, { seg: 5 }); l.box(x * 0.7, 2.2 + h, z * 0.7, 0.45, 0.06, 0.45, RUST); }
        for (const [a, b] of [[0, 1], [1, 2], [2, 3], [3, 0]]) { const A = legs[a], B = legs[b], h = Math.min(A[2], B[2]) * 0.55; l.tube(A[0] * 1.1, 2.2 + h, A[1] * 1.1, B[0] * 1.1, 2.2 + h * 0.8, B[1] * 1.1, 0.06, RUST, { seg: 4 }); }
        // stair stringer remnant and a few treads
        l.tube(-3.4, 2.2, -3.0, -3.4, 6.0, 1.4, 0.07, RUST, { seg: 4 }); for (let i = 0; i < 6; i++) l.box(-3.4, 2.4 + i * 0.6, -2.6 + i * 0.7, 1.0, 0.05, 0.4, '#5c5a55');
      });
      colliders.push({ pts: quadPoly(fx, fz, 3.9, 0.2), top: 12 });
      // the fallen cab lying beside the footing, timbers, a cairn
      solid.group(fx + 9, g(fx + 9, fz - 4) + 0.7, fz - 4, 0.7, (l) => { l.box(0, 0, 0, 3.4, 2.2, 3.4, '#8b6b4a', { rz: 0.28 }); l.box(0, 2.1, 0, 4.2, 0.2, 4.2, '#5a4a3a', { rz: 0.28 }); l.box(0, 0.5, -1.72, 2.6, 1.0, 0.06, '#5d7c8e', { rz: 0.28 }); });
      for (const [dx, dz, r] of [[6, -8, 0.5], [12, -1, 1.7], [-6, 8, 2.4]]) solid.group(fx + dx, g(fx + dx, fz + dz) + 0.25, fz + dz, r, (l) => l.box(0, 0, 0, 4.2, 0.32, 0.36, WOOD, { rz: 0.06 }));
      for (let i = 0; i < 6; i++) solid.ell(fx - 16 + (i % 2) * 0.4, g(fx - 16, fz + 4) + 0.2 + i * 0.36, fz + 4, 0.7 - i * 0.07, 0.19, 0.6 - i * 0.05, '#8d877c', { seg: 6 });
      // warning rope + posts around the ruin, the summit overlook deck, interpretive signs
      const R = 8.2; for (let i = 0; i < 12; i++) { const a = i / 12 * Math.PI * 2, x = fx + Math.cos(a) * R, z = fz + Math.sin(a) * R, y = g(x, z); solid.box(x, y, z, 0.14, 1.1, 0.14, WOOD); const b = (i + 1) / 12 * Math.PI * 2, x2 = fx + Math.cos(b) * R, z2 = fz + Math.sin(b) * R; solid.tube(x, y + 0.95, z, x2, g(x2, z2) + 0.95, z2, 0.02, '#c9c1b0', { seg: 3 }); }
      { const ox = fx + 6, oz = fz + 16, y = low(g, ox, oz, 4) + 0.5; solid.box(ox, y - 0.5, oz, 9, 0.16, 4, '#8a6a4a'); for (const s of [-4.4, 4.4]) for (const t of [-1.9, 1.9]) solid.box(ox + s, y - 1.6, oz + t, 0.2, 1.7, 0.2, WOOD); for (const t of [-1.95, 1.95]) solid.box(ox, y, oz + t, 9, 0.9, 0.06, '#7b5c40'); solid.box(ox + 4.4, y, oz, 0.06, 0.9, 4, '#7b5c40');
        decks.push({ ax: ox - 4.5, az: oz, bx: ox + 4.5, bz: oz, y0: y - 0.34, y1: y - 0.34, hw: 2 });
        atlas.add('PARIS MOUNTAIN FIRE TOWER (RUIN)', 3.4, 0.9, ox - 2, y + 1.55, oz - 1.8, 3.14, { bg: '#4a3a2a', lines: ['PARIS MOUNTAIN', 'FIRE TOWER (RUIN)'] }); solid.box(ox - 2, y, oz - 1.8, 0.1, 1.5, 0.1, WOOD); }
      deco.ribbon([[fx + 18, fz + 210], [fx + 26, fz + 130], [fx + 14, fz + 70], [fx + 6, fz + 30], [fx + 2, fz + 6]], 1.8, '#9c8a68', 0.2, g, { step: 3 });
      forest(solid, g, fx, fz, 220, { dens: 0.8, pines: 0.5, step: 9, avoid: (x, z) => Math.hypot(x - fx, z - fz) < 30 || Math.abs(x - (fx + 14)) < 7 && z > fz && z < fz + 230 });
      group.add(solid.build(), deco.build({ decal: true })); const am = atlas.build(); if (am) group.add(am);
      ctx.areas.decks.push(...decks);
      return { group, colliders, dispose() { if (am) am.userData.dispose(); ctx.areas.decks = ctx.areas.decks.filter(d => !decks.includes(d)); } };
    },
  };
}

export function makeFurman(data) {
  const F = data.furman; if (!F) return null;
  return {
    id: 'furman', name: 'Furman University', c: [(F.tower[0] + F.lake[0]) / 2, (F.tower[1] + F.lake[1]) / 2], load: 720, hyst: 260,
    build(ctx) {
      const g = ctx.ground, group = new THREE.Group(); group.name = 'furman';
      const solid = new Batch(), deco = new Batch(), atlas = new SignAtlas(), colliders = [], lights = new LightBatch(ctx.scene, true);
      const [tx, tz] = F.tower, lake = lakeShape(g, F.lake[0], F.lake[1], 78, 46, -0.3, 5, 0.7), C = [F.lake[0], F.lake[1]];
      group.add(water(ctx, lake, ctx.world.mats, solid));
      deco.ribbon(lake.pts.concat([lake.pts[0]]), 7, '#8a8a66', 0.08, g, { step: 4 });
      deco.poly(ring(tx - 10, tz + 6, 78, 58, 40), '#86ba70', 0.13, g, { maxEdge: 6, shade: (x, z) => 0.95 + 0.08 * Math.sin(x * 0.11) * Math.cos(z * 0.13) });   // campus lawn
      const path = scale(lake.pts, C, 1.16).concat([scale(lake.pts, C, 1.16)[0]]); deco.ribbon(path, 2.6, '#cdbfa0', 0.22, g, { step: 3 });
      // the Bell Tower plaza: paved apron, steps, balustrades
      const ty = low(g, tx, tz, 7); deco.poly(ring(tx, tz, 17, 17, 4, Math.PI / 4), '#d9d2c3', 0.2, g, { maxEdge: 4 }); deco.ribbon([[tx - 60, tz + 10], [tx - 17, tz + 3], [tx, tz]], 3.4, '#cdbfa0', 0.24, g, { step: 3 });
      solid.group(tx, ty - 0.6, tz, 0.1, (l) => {
        l.box(0, 0, 0, 12.5, 1.0, 12.5, '#cfc9bb'); l.box(0, 1.0, 0, 10.8, 0.5, 10.8, '#d9d2c3');
        l.box(0, 1.5, 0, 7.6, 17.5, 7.6, '#a4553f');                                                                  // brick shaft
        for (const s of [-1, 1]) for (const t of [-1, 1]) { l.box(s * 3.7, 1.5, t * 3.7, 0.6, 17.5, 0.6, '#e4dccb'); }        // white quoins
        for (const [nx, nz, rot] of [[0, -3.85, 0], [0, 3.85, 0], [-3.85, 0, 1], [3.85, 0, 1]]) { const w = 1.8, x0 = rot ? nx : -w / 2, x1 = rot ? nx : w / 2, z0 = rot ? -w / 2 : nz, z1 = rot ? w / 2 : nz, out = rot ? [Math.sign(nx), 0] : [0, Math.sign(nz)];
          for (const y of [4.2, 9.5, 14.4]) l.vq(x0, z0, x1, z1, y, y + 2.4, '#3d4a55', out[0], out[1], 3); for (const y of [4.2, 9.5, 14.4]) { l.vq(x0 - (rot ? 0 : 0.1), z0 - (rot ? 0.1 : 0), x1 + (rot ? 0 : 0.1), z1 + (rot ? 0.1 : 0), y + 2.4, y + 2.7, '#e4dccb', out[0], out[1]); } }
        l.box(0, 19.0, 0, 8.4, 0.7, 8.4, '#e9e3d3');                                                                     // cornice
        // belfry: white columns with dark arched voids
        l.box(0, 19.7, 0, 6.6, 3.6, 6.6, '#2b2f33'); for (const s of [-1, 0, 1]) for (const t of [-1, 1]) { l.box(s * 2.4, 19.7, t * 3.3, 0.7, 3.6, 0.7, '#f1ede2'); l.box(t * 3.3, 19.7, s * 2.4, 0.7, 3.6, 0.7, '#f1ede2'); }
        l.box(0, 23.3, 0, 7.8, 0.6, 7.8, '#f1ede2'); l.ell(0, 21.4, 0, 0.9, 0.9, 0.9, '#b58a3f', { seg: 6 });               // bell
        l.cyl(0, 23.9, 0, 3.1, 3.4, 2.2, '#f1ede2', { seg: 8 }); l.cone(0, 26.1, 0, 3.0, 7.2, '#6b9a86', { seg: 8, grad: 0.15 }); l.tube(0, 33.2, 0, 0, 35.2, 0, 0.06, '#b58a3f', { seg: 4 }); l.box(0, 34.6, 0, 0.9, 0.12, 0.12, '#b58a3f');
        // clock discs on the four faces
        for (const [nx, nz, ry] of [[0, -3.9, 0], [0, 3.9, 0], [-3.9, 0, 1.5708], [3.9, 0, 1.5708]]) l.group(nx, 16.6, nz, ry, (m) => m.cyl(0, 0, 0, 1.0, 1.0, 0.12, '#f1ede2', { seg: 12, rx: Math.PI / 2 }));
      });
      colliders.push({ pts: quadPoly(tx, tz, 6.3, 0.1), top: 40 });
      atlas.add('FURMAN UNIVERSITY', 5.6, 0.7, tx - 32, g(tx - 32, tz + 12) + 1.6, tz + 12, 0.15, { bg: '#4f2d7f', fg: '#f4ecd8' }); solid.box(tx - 32, g(tx - 32, tz + 12), tz + 12, 5.8, 1.9, 0.5, '#a4553f');
      // benches, lamps, willows, oaks, gazebo, two brick halls
      for (let i = 0; i < 8; i++) { const p = path[Math.floor((i + 0.5) * path.length / 8)], a = Math.atan2(p[1] - C[1], p[0] - C[0]); bench(solid, g, p[0] + Math.cos(a) * 2.2, p[1] + Math.sin(a) * 2.2, a + Math.PI / 2); }
      for (let i = 0; i < 14; i++) { const p = path[Math.floor(i * path.length / 14)]; lamp(solid, g, p[0], p[1], '#2f3a36', lights); }
      for (let i = 0; i < 9; i++) { const a = i / 9 * Math.PI * 2 + 0.2, p = scale([[lake.pts[Math.floor(i * lake.pts.length / 9)][0], lake.pts[Math.floor(i * lake.pts.length / 9)][1]]], C, 1.05)[0], y = g(p[0], p[1]); solid.cyl(p[0], y, p[1], 0.18, 0.3, 4, '#6a5a44', { seg: 5 }); solid.ell(p[0], y + 4.3, p[1], 3.2, 2.6, 3.2, '#7fa055', { seg: 7 }); for (let k = 0; k < 4; k++) { const b = k * 1.57 + a; solid.tube(p[0] + Math.cos(b) * 1.8, y + 4.2, p[1] + Math.sin(b) * 1.8, p[0] + Math.cos(b) * 2.6, y + 1.2, p[1] + Math.sin(b) * 2.6, 0.5, '#8fb060', { seg: 4 }); } }
      { const gp = [tx - 40, tz + 42], y = low(g, gp[0], gp[1], 4); solid.box(gp[0], y, gp[1], 7, 0.3, 7, '#e9e3d3'); for (const s of [-3, 3]) for (const t of [-3, 3]) solid.box(gp[0] + s, y, gp[1] + t, 0.3, 3.2, 0.3, '#f1ede2'); solid.hip(gp[0], y + 3.2, gp[1], 8, 8, 2.2, '#6b9a86', { top: 0.2 }); colliders.push({ pts: quadPoly(gp[0], gp[1], 3.6), top: 5, thin: true }); }
      const hall = (x, z, yaw) => { const y = low(g, x, z, 12); solid.group(x, y - 0.6, z, -yaw, (l) => { l.box(0, 0, 0, 34, 10.6, 14, '#a4553f'); l.gable(0, 10, 0, 34, 14, 4, '#4a4f56', { over: 0.8, ry: 0 }); for (let i = 0; i < 9; i++) for (const f of [0, 1]) l.vq(-14.4 + i * 3.6, -7.05, -13.2 + i * 3.6, -7.05, 2.4 + f * 3.4, 4.6 + f * 3.4, '#5d7c8e', 0, -1, 3); for (const s of [-1, 0, 1]) l.box(s * 3.4, 0.6, -8.1, 0.7, 7, 0.7, '#f1ede2'); l.box(0, 7.6, -8.1, 10.6, 0.5, 1.8, '#f1ede2'); l.gable(0, 8.1, -7.6, 10.6, 2.4, 1.6, '#f1ede2', { ry: 0 }); }); colliders.push({ pts: boxPoly(x, z, 34, 14, yaw), top: 12 }); };
      hall(tx + 3, tz - 52, headingToward(0, 1)); hall(tx - 6, tz + 56, headingToward(0, -1));
      for (const [dx, dz, h] of [[26, -22, 9], [30, 26, 8.5], [-34, -40, 9], [-52, 14, 8], [18, 60, 9], [-14, -74, 9], [60, -6, 9.5]]) oak(solid, g, tx + dx, tz + dz, h, '#5f8f3f', '#7aa64a');
      for (const [dx, dz] of [[70, 40], [-70, -40], [-74, 60], [72, -50]]) pine(solid, g, tx + dx, tz + dz, 13);
      group.add(solid.build(), deco.build({ decal: true })); lights.build(); const am = atlas.build(); if (am) group.add(am);
      // swans: four white birds drifting on the lake
      const swans = []; for (let i = 0; i < 4; i++) { const b = new Batch(); b.ell(0, 0.25, 0, 0.32, 0.26, 0.6, '#f6f4ee', { seg: 6 }); b.tube(0, 0.4, -0.35, 0, 0.98, -0.42, 0.06, '#f6f4ee', { seg: 4 }); b.ell(0, 1.02, -0.46, 0.09, 0.08, 0.16, '#f6f4ee', { seg: 5 }); b.box(0, 0.99, -0.62, 0.06, 0.04, 0.12, '#e8742f'); const m = b.build({ shadow: false }), gp = new THREE.Group(); gp.add(m); gp.userData = { ph: i * 1.7, r: 0.35 + i * 0.09 }; group.add(gp); swans.push(gp); }
      return {
        group, colliders, lake,
        update(dt, t) { for (const s of swans) { const a = t * 0.05 * (1 + s.userData.r) + s.userData.ph, x = lake.cx + Math.cos(a) * lake.rx * s.userData.r * 1.1, z = lake.cz + Math.sin(a) * lake.rz * s.userData.r * 1.1; s.position.set(x, lake.level + 0.05, z); s.rotation.y = -Math.atan2(-Math.sin(a) * lake.rx, -Math.cos(a) * lake.rz); } },
        dispose() { lights.dispose(); if (am) am.userData.dispose(); },
      };
    },
  };
}
const headingToward = (dx, dz) => Math.atan2(dx, -dz);
