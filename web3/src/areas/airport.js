// Greenville Downtown Airport (KGMU) at its real coordinates: runways 01/19 and 10/28, the taxiway network, aprons, hangars on the OSM footprints, the terminal + tower,
// a windsock, edge lights, parked aircraft on the apron (no overlaps: see airport_sim.js), the player's two planes, and one scheduled AI aircraft that taxis, takes off,
// leaves, returns and lands (waiting for / going around the rider). Port of game/world/airport.gd + world_builder._kgmu in the stylised kit.
import * as THREE from 'three';
import { Batch, SignAtlas, rng } from './gfx.js';
import { Path, AirTraffic, restoreLayout, hdgOf, inPoly, distToPoly, centroid } from './airport_sim.js';
import { addPlane, addBlades, PLANE_TYPES, NOSE_Z, NOSE_Y } from './aircraft.js';
import { LightBatch } from '../events/fx.js';

const TAU = Math.PI * 2, hyp = Math.hypot;
const NAME = 'Greenville Downtown Airport (KGMU)';
const PAINT = { white: '#eeeae0', yellow: '#e8bf3f', asphalt: '#4a4d53', taxi: '#5a5d63', apron: '#a3a299', apron2: '#95948c', line: '#e7c33f' };
const SEG = { 0: 'abcdef', 1: 'bc', 2: 'abged', 3: 'abgcd', 4: 'fgbc', 5: 'afgcd', 6: 'afgedc', 7: 'abc', 8: 'abcdefg', 9: 'abcdfg' };
const PALETTES = [['#eeeae0', '#cf5548', '#2e7f8c'], ['#f4f1e8', '#2f6db0', '#e8bf3f'], ['#dfe4e6', '#3f7f6a', '#1f3f5a'], ['#f2ead8', '#d98a2b', '#5a3a2a'], ['#e9edf0', '#a83a3a', '#1f2f3f'], ['#f6f6f2', '#2e7f8c', '#cf5548']];
const TYPES = ['trainer', 'lowwing', 'twin', 'trainer', 'lowwing', 'jet', 'lowwing', 'trainer', 'twin', 'lowwing'];

function rwNumber(h) { let n = Math.round(((h * 180 / Math.PI + 360) % 360) / 10); if (n === 0) n = 36; return String(n).padStart(2, '0'); }
const loc = (cx, cz, ry) => (lx, lz) => [cx + lx * Math.cos(ry) + lz * Math.sin(ry), cz - lx * Math.sin(ry) + lz * Math.cos(ry)];

export function makeAirport(data, ctx0) {
  const A = data.airport; if (!A || !A.layout) return null;
  const L = restoreLayout(data), c = A.c;
  const def = {
    id: 'airport', name: NAME, c: [4700, -300], load: 1600, hyst: 400,
    // where the free-play plane starts: the apron stand when the rider is at the airport, else the runway line-up (heading into the take-off run)
    spawn(px, pz) {
      const near = hyp(px - L.term.x, pz - L.term.z) < 900;
      if (near) { const s = L.stands[0]; return { x: s.x, z: s.z, heading: s.h, where: 'apron' }; }
      const rp = L.rwp01, s = rp.len - 40, p = rp.at(s); return { x: p.x, z: p.z, heading: p.h + Math.PI, where: 'runway' };
    },
    build(ctx) {
      const g = ctx.ground, group = new THREE.Group(); group.name = 'airport';
      const deco = new Batch(), solid = new Batch(), lights = new LightBatch(ctx.scene, true), colliders = [], rnd = rng(4711), atlas = new SignAtlas();
      const gy = (x, z) => g(x, z);
      const onGround = (x, z, r = 3) => { let m = 1e9; for (const [a, b] of [[0, 0], [r, 0], [-r, 0], [0, r], [0, -r]]) m = Math.min(m, gy(x + a, z + b)); return m; };
      // ---- surfaces (draped) ----
      A.aprons.forEach((p, i) => deco.poly(p, i === L.mainIdx ? PAINT.apron : PAINT.apron2, 0.1, gy, { maxEdge: 7, shade: (x, z) => 0.95 + 0.06 * Math.sin(x * 0.07) * Math.cos(z * 0.09) }));
      for (const t of A.taxiways) deco.ribbon(t, 14, PAINT.taxi, 0.14, gy, { step: 3 });
      for (const t of A.taxiways) { deco.ribbon(t, 0.32, PAINT.line, 0.2, gy, { step: 3 }); }
      const runs = A.runways.map(r => ({ r, p: new Path(r.pts) }));
      for (const { r, p } of runs) {
        deco.ribbon(r.pts, r.width, PAINT.asphalt, 0.17, gy, { step: 4 });
        runwayPaint(deco, r, p, gy);
        // edge lights: white stubs + night glow, every 60 m
        const hw = r.width / 2 + 1.6;
        for (let s = 0; s <= p.len; s += 60) { const q = p.at(s), nx = Math.cos(q.h), nz = Math.sin(q.h); for (const sd of [-1, 1]) { const x = q.x + nx * hw * sd, z = q.z + nz * hw * sd, y = gy(x, z); solid.box(x, y, z, 0.3, 0.42, 0.3, '#d8d8d0'); lights.add(x, y + 0.6, z, [1, 0.95, 0.8], 0.55); } }
        for (const [s, col] of [[1.5, [0.2, 1, 0.3]], [p.len - 1.5, [0.2, 1, 0.3]]]) { const q = p.at(s), nx = Math.cos(q.h), nz = Math.sin(q.h); for (let k = -r.width / 2 + 1; k <= r.width / 2 - 0.5; k += 2.5) { const x = q.x + nx * k, z = q.z + nz * k; lights.add(x, gy(x, z) + 0.3, z, col, 0.5); } }
      }
      for (const t of A.taxiways) { const tp = new Path(t); for (let s = 0; s <= tp.len; s += 45) { const q = tp.at(s), nx = Math.cos(q.h), nz = Math.sin(q.h); for (const sd of [-1, 1]) { const x = q.x + nx * 8.2 * sd, z = q.z + nz * 8.2 * sd; lights.add(x, gy(x, z) + 0.35, z, [0.35, 0.55, 1], 0.42); } } }
      // ---- hangars on the OSM footprints, doors towards the nearest taxi line / runway ----
      const roads = A.taxiways.map(t => new Path(t)).concat(runs.map(r => r.p));
      L.hangars.forEach((h, i) => {
        const bx = h.box, ybase = onGround(bx.cx, bx.cz, Math.min(bx.d, bx.w) / 2), wall = ['#cfcabd', '#bfc9cc', '#d8d2c0', '#b6c1c6'][i % 4], roof = ['#6f767c', '#856a58', '#5f7b87', '#7b7d80'][(i * 3) % 4];
        const big = bx.w > 30, ht = big ? 8.4 : bx.d > 18 ? 6.8 : 5.2;
        let best = null; for (const rd of roads) { const p = rd.project(bx.cx, bx.cz); if (!best || p.d < best.d) best = p; }
        const fdx = best.x - bx.cx, fdz = best.z - bx.cz, fl = hyp(fdx, fdz) || 1;
        if (bx.fill < 0.8) {   // odd footprint: extruded polygon with a flat roof + parapet
          solid.prism(h.pts, ybase, ht, wall, roof, { skirt: 2.5 }); solid.prism(h.pts.map(q => [q[0] + (bx.cx - q[0]) * 0.02, q[1] + (bx.cz - q[1]) * 0.02]), ybase + ht, 0.5, '#8a8d90', '#7a7d80');
          colliders.push({ pts: h.pts.flat(), top: ht + 1 }); return;
        }
        const ry = -bx.yaw, fwd = [Math.sin(bx.yaw), -Math.cos(bx.yaw)], lf = (fdx * fwd[0] + fdz * fwd[1]) / fl, lr = (fdx * -fwd[1] + fdz * fwd[0]) / fl;
        // door face in the local frame: +-z (short ends) when the road is ahead / behind, else +-x (long sides); local -z = along yaw
        const door = Math.abs(lf) >= Math.abs(lr) ? { nx: 0, nz: lf > 0 ? -1 : 1, len: bx.d } : { nx: lr > 0 ? 1 : -1, nz: 0, len: bx.w };
        solid.group(bx.cx, ybase - 2.5, bx.cz, ry, (b) => {
          b.box(0, 0, 0, bx.d, ht + 2.5, bx.w, wall);
          b.box(0, ht + 2.5, 0, bx.d + 0.8, 0.25, bx.w + 0.8, '#8c9095');
          b.gable(0, ht + 2.75, 0, bx.d, bx.w, big ? 2.6 : 1.8, roof, { over: 0.5 });
          const hw = door.nx ? bx.w / 2 : bx.d / 2, ox = door.nx * (bx.d / 2 + 0.04), oz = door.nz * (bx.w / 2 + 0.04), dw = Math.min(door.len * 0.82, 26);
          // sliding door panel + frame
          if (door.nx) { b.vq(ox, -dw / 2, ox, dw / 2, 2.5, ht + 0.9, '#39444d', door.nx, 0); b.vq(ox + door.nx * 0.03, -dw / 2 - 0.5, ox + door.nx * 0.03, -dw / 2, 2.5, ht + 1.1, '#d9d4c6', door.nx, 0); b.vq(ox + door.nx * 0.03, dw / 2, ox + door.nx * 0.03, dw / 2 + 0.5, 2.5, ht + 1.1, '#d9d4c6', door.nx, 0); }
          else { b.vq(-dw / 2, oz, dw / 2, oz, 2.5, ht + 0.9, '#39444d', 0, door.nz); b.vq(-dw / 2 - 0.5, oz + door.nz * 0.03, -dw / 2, oz + door.nz * 0.03, 2.5, ht + 1.1, '#d9d4c6', 0, door.nz); b.vq(dw / 2, oz + door.nz * 0.03, dw / 2 + 0.5, oz + door.nz * 0.03, 2.5, ht + 1.1, '#d9d4c6', 0, door.nz); }
        });
        colliders.push(...[{ pts: h.pts.flat(), top: ht + 3 }]);
        if (h.name || i < 8) {   // Godot: numbered bays on the hangars nearest the apron; the named FBOs keep their real names
          const lab = h.name ? h.name.toUpperCase() : 'HANGAR ' + String(i + 1).padStart(2, '0'), sw = Math.min(9.2, Math.max(5.5, lab.length * 0.55));
          const q = loc(bx.cx, bx.cz, ry)(door.nx * (bx.d / 2 + 0.16), door.nz * (bx.w / 2 + 0.16));
          atlas.add(lab, sw, 0.9, q[0], ybase + ht + 0.35, q[1], ry + (door.nx ? Math.PI / 2 : 0), { bg: '#426470', fg: '#fff4dc', font: 'Source Sans 3, Arial, sans-serif', weight: 700 });
        }
      });
      // ---- terminal (FBO) + tower ----
      const T = L.term, tr = -T.yaw, tl = loc(T.x, T.z, tr), ty = onGround(T.x, T.z, 12);
      solid.group(T.x, ty - 1.5, T.z, tr, (b) => {
        b.box(0, 0, 0, T.w, 9, T.d, '#e4dccb'); b.box(0, 9, 0, T.w + 1.2, 0.5, T.d + 1.2, '#8a8f93');   // body + roof slab
        b.box(0, 1.5, -T.d / 2 - 3.6, T.w + 1, 0.35, 7.6, '#5b6a70');                                       // front canopy
        for (const s of [-1, 1]) for (const k of [-1, 0.33, 1.66]) b.box(s * (T.w / 2 - 1.2) + (k === 0.33 ? 0 : 0), 1.5, -T.d / 2 - 6.6, 0.4, 3.6, 0.4, '#5b6a70');
        for (let i = 0; i < 9; i++) { const x = -T.w / 2 + 2.4 + i * (T.w - 4.8) / 8; b.vq(x - 1.5, -T.d / 2 - 0.05, x + 1.5, -T.d / 2 - 0.05, 3.3, 6.2, '#3d6b82', 0, -1, 3); b.vq(x - 1.5, -T.d / 2 - 0.05, x + 1.5, -T.d / 2 - 0.05, 7.0, 8.4, '#3d6b82', 0, -1, 3); }
        b.box(0, 9.5, 0, T.w - 6, 1.2, T.d - 6, '#c9c1b0');
        // control tower: shaft, cab (lit windows), cap, mast
        b.cyl(T.w / 2 - 6, 0, T.d / 2 - 5, 2.1, 2.6, 26, '#d9d2c2', { seg: 10 }); b.cyl(T.w / 2 - 6, 26, T.d / 2 - 5, 4.1, 3.0, 3.4, '#3d6b82', { seg: 10, mask: 3 }); b.cyl(T.w / 2 - 6, 29.4, T.d / 2 - 5, 4.6, 4.6, 0.5, '#8a8f93', { seg: 10 });
        b.cone(T.w / 2 - 6, 29.9, T.d / 2 - 5, 3.0, 1.6, '#6c747a', { seg: 10 }); b.tube(T.w / 2 - 6, 31.4, T.d / 2 - 5, T.w / 2 - 6, 36, T.d / 2 - 5, 0.08, '#6c747a');
      });
      let q = tl(0, -T.d / 2 - 0.35);
      atlas.add('GREENVILLE DOWNTOWN AIRPORT', 14, 1.4, q[0], ty + 11.6, q[1], tr, { bg: '#284e5b', fg: '#fff1d3' }); atlas.add('FBO  ·  FLIGHT LESSONS', 9, 0.95, q[0], ty + 10.0, q[1], tr, { bg: '#245566', fg: '#f5ead2' });
      q = tl(T.w / 2 - 6, T.d / 2 - 5); atlas.add('KGMU', 3.4, 0.9, q[0], ty + 27.8, q[1] - 0, tr, { bg: '#213e39', fg: '#f7e9c4' });
      lights.add(...(() => { const p = tl(T.w / 2 - 6, T.d / 2 - 5); return [p[0], ty + 36.4, p[1]]; })(), [0.3, 1, 0.5], 1.4);   // beacon
      colliders.push(colBox(T.x, T.z, T.w / 2, T.d / 2, tr, 10)); { const p = tl(T.w / 2 - 6, T.d / 2 - 5); colliders.push(colBox(p[0], p[1], 3, 3, 0, 32)); }
      // sign on the apron road side + ground service
      const fuel = tl(-16, -T.d / 2 - 14), fy = onGround(fuel[0], fuel[1], 3);
      solid.group(fuel[0], fy, fuel[1], tr + 0.2, (b) => { b.box(0, 0.5, 0, 2.5, 1.5, 6.4, '#d8d8d2'); b.box(0, 0.5, -2.6, 2.4, 2.0, 1.6, '#c9463d'); b.cyl(0, 2.0, 0.6, 1.0, 1.0, 4.2, '#e9ecec', { seg: 10, rx: Math.PI / 2 }); for (const x of [-1.2, 1.2]) for (const z of [-2.2, 2.1]) b.cyl(x, 0, z, 0.55, 0.55, 0.4, '#25272a', { seg: 8, rz: Math.PI / 2 }); });
      colliders.push(colBox(fuel[0], fuel[1], 1.4, 3.4, tr + 0.2, 4));
      const tug = tl(-8, -T.d / 2 - 15), tgy = onGround(tug[0], tug[1], 2);
      solid.group(tug[0], tgy, tug[1], tr - 0.4, (b) => { b.box(0, 0.35, 0, 1.4, 0.9, 2.6, '#e8bf3f'); b.box(0, 1.2, 0.4, 1.2, 0.8, 1.0, '#7fa6bd'); });
      // ---- windsock beside the runway ----
      const rp0 = runs[0].p, wm = rp0.at(rp0.len * 0.45), wx = wm.x + Math.cos(wm.h) * 70, wz = wm.z + Math.sin(wm.h) * 70, wy = gy(wx, wz);
      solid.cyl(wx, wy, wz, 0.12, 0.2, 7, '#e8e8e0', { seg: 6 }); solid.ell(wx, wy + 7.2, wz, 0.3, 0.3, 0.3, '#d04a3a');
      const sock = new Batch(); for (let i = 0; i < 5; i++) sock.cyl(0, 0, -0.4 - i * 0.62, 0.42 - i * 0.05, 0.47 - i * 0.05, 0.62, i % 2 ? '#f2efe6' : '#e8742f', { seg: 8, rx: Math.PI / 2 });
      const sockMesh = sock.build({ shadow: false }); const sockPivot = new THREE.Group(); sockPivot.position.set(wx, wy + 7.2, wz); sockPivot.add(sockMesh); group.add(sockPivot);
      // ---- parked aircraft + the player's planes ----
      const stands = L.stands, planeB = new Batch(), playerMeshes = [], info = [];
      stands.forEach((s, i) => {
        const y = onGround(s.x, s.z, 3), type = i < 2 ? 'trainer' : TYPES[(i - 2) % TYPES.length], pal = i < 2 ? PALETTES[0] : PALETTES[(i * 5 + 1) % PALETTES.length];
        const tgt = i < 2 ? new Batch() : planeB;
        tgt.group(s.x, y + 0.02, s.z, -s.h, (b) => addPlane(b, type, { body: pal[0], stripe: pal[1], accent: pal[2] }));
        if (i < 2) { const m = tgt.build(); m.userData.stand = i; playerMeshes.push(m); group.add(m); }
        const pi = PLANE_TYPES[type]; colliders.push(colBox(s.x, s.z, 0.8, pi.len / 2, -s.h, 3.2, true), colBox(s.x, s.z, pi.span / 2, 0.8, -s.h, 3.2, true));
        // yellow tie-down T and nose stop marks
        const f = [Math.sin(s.h), -Math.cos(s.h)], r = [-f[1], f[0]];
        const pt = (u, v) => [s.x + f[0] * u + r[0] * v, s.z + f[1] * u + r[1] * v], qd = (u0, v0, u1, v1) => { const a = pt(u0, v0), b2 = pt(u1, v0), c2 = pt(u1, v1), d = pt(u0, v1); deco.quad([a[0], gy(a[0], a[1]) + 0.22, a[1]], [d[0], gy(d[0], d[1]) + 0.22, d[1]], [c2[0], gy(c2[0], c2[1]) + 0.22, c2[1]], [b2[0], gy(b2[0], b2[1]) + 0.22, b2[1]], PAINT.line); };
        qd(-9.5, -0.06, -8.7, 0.06); qd(-9.5, -0.6, -9.4, 0.6); qd(-9.5, -1.6, -9.4, 1.6);
      });
      group.add(planeB.build());
      // ---- the scheduled aircraft (AI): body + separate gear (retracts) + spinning blades ----
      const ai = new AirTraffic({ ...L, runway: L.runway }, { parkedT: 20 });
      const aiBody = new Batch(); addPlane(aiBody, 'lowwing', { body: '#f6f6f2', stripe: '#2e7f8c', accent: '#cf5548' }, { gear: false, prop: false });
      const aiG = new THREE.Group(); aiG.rotation.order = 'YXZ'; const bodyM = aiBody.build(), gearOnly = new Batch(); gearOnlyPlane(gearOnly); const gearM = gearOnly.build({ shadow: false });
      const blade = new Batch(); addBlades(blade, 1.9); const bladeM = blade.build({ shadow: false }); const bladePiv = new THREE.Group(); bladePiv.position.set(0, NOSE_Y.lowwing, NOSE_Z.lowwing); bladePiv.add(bladeM);
      aiG.add(bodyM, gearM, bladePiv); group.add(aiG);
      group.add(solid.build(), deco.build({ decal: true })); lights.build(); const am = atlas.build(); if (am) group.add(am);
      let acc = 0, wind = 0, taken = -1, hzTmp = [];
      return {
        group, colliders, ai, layout: L, stands,
        update(dt, t, cx) {
          const P = cx.player; wind += dt; sockPivot.rotation.y = -0.6 + Math.sin(wind * 0.11) * 0.9 + Math.sin(wind * 0.37) * 0.15; sockPivot.rotation.z = 0;
          // AI aircraft
          const alt = P.pos.y - gy(P.pos.x, P.pos.z);
          hzTmp[0] = { x: P.pos.x, z: P.pos.z, r: P.mode === 'plane' ? 7 : 2.5, alt }; acc += Math.min(dt, 0.1);
          while (acc >= 1 / 30) { ai.update(1 / 30, hzTmp); acc -= 1 / 30; }
          const p = ai.pose(), far = hyp(P.pos.x - p.x, P.pos.z - p.z) > 2400;
          aiG.visible = p.visible && !far;
          if (aiG.visible) {
            const y = gy(p.x, p.z) + 0.02 + p.y; aiG.position.set(p.x, y, p.z); aiG.rotation.y = -p.h; aiG.rotation.x = p.pitch; gearM.visible = p.gear; bladePiv.rotation.z += dt * (p.spin ? 55 : 0); bladeM.visible = true;
            if (p.y < 1.5 && hyp(P.pos.x - p.x, P.pos.z - p.z) < 60 && cx.player.obst) { const fx = Math.sin(p.h), fz = -Math.cos(p.h); cx.player.obst.add(p.x, p.z, y, 1.0, 4.4, fx, fz, 3); cx.player.obst.add(p.x, p.z, y, 5.5, 0.9, fx, fz, 3); }
          }
          // the player's plane leaves its stand while flown; a parked plane returns when the rider walks away
          for (const m of playerMeshes) { const i = m.userData.stand; if (taken === i) m.visible = false; else m.visible = true; }
          if (P.mode === 'plane') { if (taken < 0) { let bi = -1, bd = 60; stands.slice(0, 2).forEach((s, i) => { const d = hyp(P.pos.x - s.x, P.pos.z - s.z); if (d < bd) { bd = d; bi = i; } }); if (bi >= 0) taken = bi; } }
          else if (taken >= 0 && hyp(P.pos.x - stands[taken].x, P.pos.z - stands[taken].z) > 40) taken = -1;
        },
        dispose() { lights.dispose(); if (am) am.userData.dispose(); },
        info() { return { state: ai.state, cycles: ai.cycles, s: ai.s }; },
      };
      function gearOnlyPlane(b) {   // just the wheels + legs of the lowwing type (drawn separately so they can retract)
        for (const s of [-1, 1]) { b.tube(s * 1.0, 1.0, -0.4, s * 1.05, 0.28, -0.5, 0.04, '#4d545c'); b.cyl(s * 1.05, 0.02, -0.5, 0.26, 0.26, 0.16, '#2b2d31', { seg: 8, rz: Math.PI / 2 }); }
        b.tube(0, 1.0, -1.7, 0, 0.2, -1.7, 0.035, '#4d545c'); b.cyl(0, 0, -1.7, 0.2, 0.2, 0.12, '#2b2d31', { seg: 8, rz: Math.PI / 2 });
      }
    },
  };
  return def;
}
function colBox(cx, cz, hw, hd, ry, top, thin = false) {   // local box (x across, z along) rotated with three's rotation.y = ry
  const P = [[-hw, -hd], [hw, -hd], [hw, hd], [-hw, hd]].flatMap(([a, b]) => [cx + a * Math.cos(ry) + b * Math.sin(ry), cz - a * Math.sin(ry) + b * Math.cos(ry)]); return { pts: P, top, thin };
}
// ---- runway paint: edge lines, centre dashes, threshold bars, numbers, aiming point + touchdown zone bars ----
function runwayPaint(b, r, p, gy) {
  const W = r.width, hw = W / 2, white = PAINT.white, L = p.len;
  const strip = (s0, s1, off, w, lift = 0.24) => { const pts = p.slice(s0, s1); if (pts.length >= 2) b.ribbon(pts, w, white, lift, gy, { step: 4, offset: off }); };
  strip(1, L - 1, hw - 1.4, 0.45); strip(1, L - 1, -(hw - 1.4), 0.45);
  for (let s = 90; s < L - 90; s += 50) strip(s, Math.min(L - 60, s + 30), 0, 0.9);
  for (const end of [0, 1]) {
    const sgn = end ? -1 : 1, s0 = end ? L : 0, q = (d) => p.at(end ? L - d : d);
    // threshold bars
    for (let i = 0; i < 8; i++) for (const side of [-1, 1]) { const o = side * (1.4 + i * (hw - 3.6) / 7.4), a = end ? L - 36 : 6, c2 = end ? L - 6 : 36; strip(a, c2, o, 1.1); }
    // numbers
    const qn = q(48), f = [Math.sin(qn.h) * sgn, -Math.cos(qn.h) * sgn], rgt = [-f[1], f[0]], num = rwNumber(Math.atan2(f[0], -f[1]));
    [0, 1].forEach(k => digit(b, num[k], qn.x + rgt[0] * (k ? 3.4 : -3.4), qn.z + rgt[1] * (k ? 3.4 : -3.4), f, rgt, W > 26 ? 9 : 8, gy));
    // aiming point bars + touchdown zone pairs
    const qa = q(300); strip(end ? L - 345 : 255, end ? L - 255 : 345, hw * 0.3, 2.6); strip(end ? L - 345 : 255, end ? L - 255 : 345, -hw * 0.3, 2.6);
    for (const d of [450, 600]) { strip(end ? L - d - 11 : d - 11, end ? L - d + 11 : d + 11, hw * 0.3 + 1.2, 1.2); strip(end ? L - d - 11 : d - 11, end ? L - d + 11 : d + 11, -hw * 0.3 - 1.2, 1.2); }
  }
}
function digit(b, ch, cx, cz, f, r, h, gy) {   // seven-segment glyph, up along f, width h*0.5
  const w = h * 0.5, t = h * 0.15, segs = SEG[ch] || '', P = (u, v) => [cx + r[0] * u + f[0] * v, cz + r[1] * u + f[1] * v];
  const rect = (u0, v0, u1, v1) => { const a = P(u0, v0), b2 = P(u1, v0), c = P(u1, v1), d = P(u0, v1); b.quad([a[0], gy(a[0], a[1]) + 0.26, a[1]], [d[0], gy(d[0], d[1]) + 0.26, d[1]], [c[0], gy(c[0], c[1]) + 0.26, c[1]], [b2[0], gy(b2[0], b2[1]) + 0.26, b2[1]], PAINT.white); };
  const x0 = -w / 2, x1 = w / 2, y0 = -h / 2, y1 = h / 2, ym = 0;
  const S = { a: [x0, y1 - t, x1, y1], b: [x1 - t, ym, x1, y1], c: [x1 - t, y0, x1, ym], d: [x0, y0, x1, y0 + t], e: [x0, y0, x0 + t, ym], f: [x0, ym, x0 + t, y1], g: [x0, ym - t / 2, x1, ym + t / 2] };
  for (const s of segs) rect(...S[s]);
}
