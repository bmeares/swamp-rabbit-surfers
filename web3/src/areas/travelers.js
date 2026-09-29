// Travelers Rest at its real coordinates: the Main Street frontage (brick storefronts along the OSM North / South Main Street lines, the real named businesses of
// restaurants.json at their own points, street trees, lamps with pennants, a welcome sign) and Trailblazer Park (the depot with its platform, stage pavilion, lawn, picnic
// tables, a small playground, bike fix-it stand). Built when the rider is within 700 m; stylised replacement for game/assets/v2/landmarks/travelers_rest_*.glb.
import * as THREE from 'three';
import { Batch, SignAtlas } from './gfx.js';
import { shopfront, boxPoly, oak, pine, lamp, bench, picnic, shelter, hash, low, quadPoly, BRICK } from './town.js';
import { LightBatch } from '../events/fx.js';

const seg = (pts, x, z) => { let best = { d: 1e12 }; for (let i = 1; i < pts.length; i++) { const a = pts[i - 1], b = pts[i], ex = b[0] - a[0], ez = b[1] - a[1], l2 = ex * ex + ez * ez || 1; let u = ((x - a[0]) * ex + (z - a[1]) * ez) / l2; u = Math.max(0, Math.min(1, u)); const qx = a[0] + ex * u, qz = a[1] + ez * u, d = Math.hypot(x - qx, z - qz); if (d < best.d) { const L = Math.sqrt(l2); best = { d, x: qx, z: qz, tx: ex / L, tz: ez / L }; } } return best; };

export function makeTravelers(data) {
  const T = data.tr; if (!T) return [];
  return [mainStreet(T), trailblazer(T)];
}

function mainStreet(T) {
  return {
    id: 'tr_main', name: 'Travelers Rest Main Street', c: T.mainC, load: 760, hyst: 250,
    build(ctx) {
      const g = ctx.ground, group = new THREE.Group(); group.name = 'tr_main';
      const solid = new Batch(), deco = new Batch(), atlas = new SignAtlas(), lights = new LightBatch(ctx.scene, true), colliders = [], lots = [];
      const mains = T.roads.filter(r => /Main Street/.test(r.name)), others = T.roads.filter(r => !/Main Street/.test(r.name) && r.cls !== 'service');
      const allRoads = T.roads;
      const roadHalf = (r) => r.cls === 'primary' ? 7.5 : r.cls === 'secondary' ? 7 : r.cls === 'tertiary' ? 6 : 4.5;
      const nearRoad = (x, z, only = null) => { let best = null; for (const r of (only || allRoads)) { const s = seg(r.pts, x, z); if (!best || s.d < best.d) best = { ...s, r }; } return best; };
      const put = (s) => { const lot = shopfront(solid, atlas, s, g); lots.push(lot); colliders.push({ pts: boxPoly(s.x, s.z, s.w, s.d, s.yaw), top: s.h + 2 }); };
      const free = (x, z, w) => lots.every(l => Math.hypot(l.x - x, l.z - z) > (l.w + w) / 2 + 1.5) && others.every(r => seg(r.pts, x, z).d > roadHalf(r) + w / 2 + 3.5) && mains.every(r => seg(r.pts, x, z).d > roadHalf(r) + 4.5);
      // 1) the real businesses, each at its own point, its front turned to the nearest road
      for (const sh of T.shops) {
        const n = nearRoad(sh.x, sh.z, mains.length ? mains : null) || nearRoad(sh.x, sh.z); if (!n || n.d > 90) continue;
        const nx = (sh.x - n.x) / (n.d || 1), nz = (sh.z - n.z) / (n.d || 1), w = 11 + hash(sh.x, sh.z) * 3, d = 12, setback = roadHalf(n.r) + 4.8 + d / 2;
        const cx = n.x + nx * Math.max(setback, n.d), cz = n.z + nz * Math.max(setback, n.d);   // front (local -z) points to the road
        if (lots.some(l => Math.hypot(l.x - cx, l.z - cz) < (l.w + w) / 2)) continue;
        put({ x: cx, z: cz, yaw: headingTo(-nx, -nz), w, d, h: 6.3 + hash(cx, cz) * 1.6, name: sh.name });
      }
      // 2) infill along both kerbs of Main Street so the street reads as a street
      for (const r of mains) {
        const pts = r.pts, cum = [0]; for (let i = 1; i < pts.length; i++) cum.push(cum[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1])); const len = cum[cum.length - 1];
        for (let s = 6; s < len - 4; s += 12.5) {
          let i = 1; while (i < cum.length - 1 && cum[i] < s) i++; const u = (s - cum[i - 1]) / ((cum[i] - cum[i - 1]) || 1), x = pts[i - 1][0] + (pts[i][0] - pts[i - 1][0]) * u, z = pts[i - 1][1] + (pts[i][1] - pts[i - 1][1]) * u;
          const tx = pts[i][0] - pts[i - 1][0], tz = pts[i][1] - pts[i - 1][1], L = Math.hypot(tx, tz) || 1, px = -tz / L, pz = tx / L;
          if (Math.hypot(x - T.mainC[0], z - T.mainC[1]) > 260) continue;
          for (const side of [-1, 1]) {
            const w = 10 + hash(x, z + side) * 4, d = 12, off = roadHalf(r) + 4.8 + d / 2, cx = x + px * side * off, cz = z + pz * side * off;
            if (!free(cx, cz, w) || hash(cx, cz) < 0.12) continue;
            put({ x: cx, z: cz, yaw: headingTo(-px * side, -pz * side), w, d, h: 6.2 + hash(cz, cx) * 2.4, tall: hash(cx, cz) > 0.78 });
          }
          // street tree + lamp + bench on alternating spots between lots
          if (Math.round(s / 12.5) % 2 === 0) for (const side of [-1, 1]) { const tx2 = x + px * side * (roadHalf(r) + 1.7), tz2 = z + pz * side * (roadHalf(r) + 1.7); if (others.every(q => seg(q.pts, tx2, tz2).d > roadHalf(q) + 2)) oak(solid, g, tx2, tz2, 7.5, '#5f8f3f', '#7aa64a'); }
          else for (const side of [-1, 1]) { const lx = x + px * side * (roadHalf(r) + 1.2), lz = z + pz * side * (roadHalf(r) + 1.2); if (others.every(q => seg(q.pts, lx, lz).d > roadHalf(q) + 2)) { lamp(solid, g, lx, lz, '#2f3a36', lights); const y = g(lx, lz); solid.box(lx, y + 3.2, lz, 0.05, 0.9, 0.5, ['#b8433c', '#2f6db0', '#e8bf3f'][Math.floor(hash(lx, lz) * 3)]); } }
        }
      }
      // 3) welcome sign at the south end of Main Street (landmark point), on two brick piers
      { const [wx, wz] = T.main, y = g(wx, wz), n = nearRoad(wx, wz, mains.length ? mains : null); const yaw = n ? headingTo((wx - n.x), (wz - n.z)) : 0; const sx = n ? wx + (wx - n.x) / (n.d || 1) * 3 : wx, sz = n ? wz + (wz - n.z) / (n.d || 1) * 3 : wz;
        solid.group(sx, y, sz, -yaw, (l) => { for (const s of [-3.4, 3.4]) l.box(s, -0.4, 0, 1.0, 3.2, 1.0, '#a4553f'); l.box(0, 2.1, 0, 7.8, 0.9, 0.5, '#1f3a34'); l.box(0, 0.9, 0, 0.3, 0.2, 0.3, '#1f3a34'); }); atlas.add('TRAVELERS REST', 6.8, 0.8, sx, y + 2.55, sz, -yaw, { bg: '#1f3a34' }); atlas.add('MAIN STREET', 3.4, 0.5, sx, y + 2.9, sz, -yaw + Math.PI, { bg: '#1f3a34', fg: '#e8bf3f' }); }
      group.add(solid.build(), deco.build({ decal: true })); lights.build(); const am = atlas.build(); if (am) group.add(am);
      return { group, colliders, lots, dispose() { lights.dispose(); if (am) am.userData.dispose(); } };
    },
  };
}
// yaw whose front normal (local -z under group ry = -yaw) is the horizontal direction (dx, dz): forward = (sin yaw, -cos yaw)
const headingTo = (dx, dz) => Math.atan2(dx, -dz);

function trailblazer(T) {
  return {
    id: 'tr_park', name: 'Trailblazer Park', c: T.park, load: 640, hyst: 250,
    build(ctx) {
      const g = ctx.ground, group = new THREE.Group(); group.name = 'tr_park';
      const solid = new Batch(), deco = new Batch(), atlas = new SignAtlas(), lights = new LightBatch(ctx.scene, true), colliders = [], decks = [];
      const [px, pz] = T.park, [dx0, dz0] = T.depot, roads = T.roads.filter(r => /Trailblazer|Old Buncombe/.test(r.name));
      // lawn + walking loop
      const ring = (cx, cz, rx, rz, n = 36) => Array.from({ length: n }, (_, i) => { const a = i / n * Math.PI * 2; return [cx + Math.cos(a) * rx, cz + Math.sin(a) * rz]; });
      deco.poly(ring(px, pz + 8, 46, 32), '#83b76c', 0.14, g, { maxEdge: 4, shade: (x, z) => 0.94 + 0.1 * Math.sin(x * 0.2) * Math.cos(z * 0.16) });
      deco.ribbon(ring(px, pz + 8, 30, 20).concat([ring(px, pz + 8, 30, 20)[0]]), 2.4, '#cdbfa0', 0.22, g, { step: 3 });
      // depot: front faces the nearest road; platform along its front
      let best = null; for (const r of roads) { const s = seg(r.pts, dx0, dz0); if (!best || s.d < best.d) best = s; }
      const yaw = best ? headingTo(best.x - dx0, best.z - dz0) : 0, dy = low(g, dx0, dz0, 8);
      solid.group(dx0, dy, dz0, -yaw, (l) => {
        l.box(0, -0.8, 0, 19, 4.6, 6.6, '#e8dcc0'); l.box(0, 3.8, 0, 19.4, 0.25, 7.0, '#7b5c40'); l.gable(0, 4.05, 0, 19, 6.6, 3.0, '#3f6b52', { over: 1.4, ry: 0 });
        for (const s of [-1, 1]) l.box(s * 8.8, 4.0, 0, 0.5, 1.2, 4.4, '#e8dcc0');
        for (let i = 0; i < 7; i++) { const x = -8 + i * 16 / 6; l.vq(x - 0.6, -3.35, x + 0.6, -3.35, 1.1, 3.0, i % 3 === 1 ? '#3f4a44' : '#6a8ea0', 0, -1, i % 3 === 1 ? 0 : 3); l.box(x, 3.0, -3.42, 1.5, 0.16, 0.18, '#efe4cb'); }
        for (const x of [-9, -5, -1, 3, 7]) l.tube(x + 1, 3.8, -3.3, x + 1, 3.0, -4.6, 0.05, '#7b5c40', { seg: 4 });
        l.box(0, -0.05, -6.2, 24, 0.3, 4.6, '#8a6a4a'); for (let i = 0; i < 24; i++) l.box(-11.5 + i, 0.25, -6.2, 0.06, 0.02, 4.6, '#6a4e38');   // platform boards
        l.box(-6, 0.25, -6.6, 1.6, 0.9, 1.0, '#5c4632'); l.box(6, 0.25, -7.2, 1.3, 0.9, 0.9, '#8a6a4a');   // luggage
        for (const x of [-9, 9]) l.box(x, 0.25, -8.2, 0.14, 0.9, 0.14, '#3a4048');
      });
      colliders.push({ pts: boxPoly(dx0, dz0, 19, 6.6, yaw), top: 6 });
      { const c = Math.cos(-yaw), s = Math.sin(-yaw), sx = dx0 + (-3.6) * s, sz = dz0 + (-3.6) * c; atlas.add('TRAVELERS REST', 6.4, 0.9, sx, dy + 4.6, sz - 0, -yaw, { bg: '#3f6b52', fg: '#f2ead0' }); }
      // stage pavilion
      const st = [px + 14, pz + 24], sy = low(g, st[0], st[1], 6);
      solid.group(st[0], sy, st[1], -yaw * 0, (l) => { l.box(0, 0, 0, 13, 0.8, 8, '#a8a397'); for (const x of [-6, 6]) for (const z of [-3.6, 3.6]) l.box(x, 0.8, z, 0.35, 4.4, 0.35, '#7b5c40'); l.gable(0, 5.2, 0, 13, 8, 2.4, '#3f6b52', { over: 0.9 }); l.box(0, 0.8, 3.7, 12.6, 3.6, 0.3, '#5c4632'); });
      colliders.push({ pts: quadPoly(st[0], st[1], 6.4), top: 1 });
      // picnic tables, benches, lamps, trees, playground, bike fix-it
      for (let i = 0; i < 7; i++) { const a = i / 7 * Math.PI * 2 + 0.4, x = px - 24 + Math.cos(a) * 7 * (i % 2 ? 1 : 1.4), z = pz + 20 + Math.sin(a) * 6; picnic(solid, g, x, z, a); }
      for (const [x, z, r] of [[-12, 16, 0], [12, 4, 1.6], [-30, 8, 1.2], [26, 18, 3.6], [0, -6, 3.1], [-18, 26, 0.6]]) bench(solid, g, px + x, pz + z, r);
      for (let i = 0; i < 12; i++) { const a = i / 12 * Math.PI * 2, x = px + Math.cos(a) * 31, z = pz + 8 + Math.sin(a) * 21; lamp(solid, g, x, z, '#2f3a36', lights); }
      for (const [x, z, h] of [[-38, -8, 9], [36, -2, 8.5], [-40, 26, 8], [40, 30, 9.5], [-8, 44, 8], [14, -14, 8.5], [-26, -18, 9]]) oak(solid, g, px + x, pz + z, h, '#5f8f3f', '#7aa64a');
      for (const [x, z] of [[-46, 8], [48, 14], [0, 52], [-34, 44]]) pine(solid, g, px + x, pz + z, 12);
      { const [qx, qz] = [px + 30, pz - 10], y = g(qx, qz); solid.box(qx, y, qz, 0.14, 1.6, 0.14, '#3a4048'); solid.box(qx, y + 1.35, qz, 0.8, 0.12, 0.3, '#e4572e'); solid.tube(qx - 0.5, y + 0.9, qz, qx + 0.5, y + 0.9, qz, 0.03, '#aeb6bd'); atlas.add('BIKE REPAIR', 1.8, 0.45, qx, y + 1.9, qz, 0.4, { bg: '#e4572e', fg: '#fff' }); }
      { const [qx, qz] = [px - 40, pz + 34], y = low(g, qx, qz, 4); solid.box(qx, y, qz, 5, 0.2, 5, '#7b5c40'); solid.hip(qx, y + 2.6, qz, 5.6, 5.6, 1.1, '#e4572e', { top: 0.15 }); for (const sx of [-2.3, 2.3]) for (const sz of [-2.3, 2.3]) solid.box(qx + sx, y, qz + sz, 0.16, 2.7, 0.16, '#aeb6bd'); solid.box(qx + 4, y + 0.3, qz + 1.3, 1.1, 0.14, 4, '#f2b134', { rz: 0.4 }); }
      { const [qx, qz] = [px, pz - 14], y = g(qx, qz); solid.box(qx - 1.6, y, qz, 0.4, 1.4, 0.4, '#a4553f'); solid.box(qx + 1.6, y, qz, 0.4, 1.4, 0.4, '#a4553f'); solid.box(qx, y + 1.0, qz, 3.4, 0.7, 0.3, '#1f3a34'); atlas.add('TRAILBLAZER PARK', 3.1, 0.62, qx, y + 1.35, qz - 0.2, 0, { bg: '#1f3a34' }); atlas.add('SWAMP RABBIT TRAIL', 3.1, 0.62, qx, y + 1.35, qz + 0.2, Math.PI, { bg: '#1f3a34', fg: '#e8bf3f' }); }
      group.add(solid.build(), deco.build({ decal: true })); lights.build(); const am = atlas.build(); if (am) group.add(am);
      ctx.areas.decks.push(...decks);
      return { group, colliders, dispose() { lights.dispose(); if (am) am.userData.dispose(); } };
    },
  };
}
