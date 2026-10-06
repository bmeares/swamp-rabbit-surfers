// Unity Park set pieces at their landmark coordinates (data/landmarks.json): the playground (towers, three slides, swings), the splash pad with animated jets, the Honor Tower
// (walkable switchback ramps up to the deck), and the Auro / Spinx footbridges (steel arch trusses over the Reedy). Stylised replacements for the Godot glbs.
import * as THREE from 'three';
import { Batch, rng } from './gfx.js';

const COLS = { red: '#e4572e', yellow: '#f2b134', teal: '#3b8f9a', blue: '#2f6db0', green: '#7fb069', white: '#f2efe6', steel: '#5d6672', steelLight: '#aeb6bd', wood: '#a37a52', rubber: '#4c7f86', rubberB: '#c8623a', concrete: '#cfcabf' };
const hd = (deg) => deg * Math.PI / 180;

export function makeUnity(data) {
  const U = data.unity; if (!U) return null;
  return {
    id: 'unity', name: 'Unity Park', c: [-1090, -700], load: 700, hyst: 220,
    when: (A) => A.tileReady(U.playground[0], U.playground[1]) && A.tileReady(U.splash[0], U.splash[1]),   // the footprints must be known to find clear ground
    // the OSM 'tower' footprint at the Honor Tower point is the real tower: the area authors its own (walkable ramps), so the tile's block is dropped
    keepout: { box: [U.honor[0] - 20, U.honor[1] - 20, U.honor[0] + 20, U.honor[1] + 20], has(cx, cz) { return Math.hypot(cx - U.honor[0], cz - U.honor[1]) < 14; } },
    build(ctx) {
      const hasNative=ctx.meta?.lm_models?.some(l=>l.id==='unity_park_playground');
      const g = ctx.ground, group = new THREE.Group(); group.name = 'unity';
      const solid = new Batch(), deco = new Batch(), colliders = [], decks = [], slides = [];
      let px0 = 0, pz0 = 0;
      const low = (x, z, r = 4) => Math.min(g(x, z), g(x + r, z), g(x - r, z), g(x, z + r), g(x, z - r));
      // ---------- playground ----------
      { const [px, pz] = (hasNative?U.playground:ctx.areas.clearSpot(U.playground[0], U.playground[1], 17, 160)), yaw = hd(71.3), ry = -yaw, y = low(px, pz, 8);
        px0 = px; pz0 = pz;
        const blob = (rx, rz, n = 20, ph = 0) => Array.from({ length: n }, (_, i) => { const a = i / n * Math.PI * 2, k = 1 + 0.06 * Math.sin(a * 3 + ph); return [Math.cos(a) * rx * k, Math.sin(a) * rz * k]; });
        const W = (l, pts) => pts.map(([a, b]) => [px + a * Math.cos(ry) + b * Math.sin(ry), pz - a * Math.sin(ry) + b * Math.cos(ry)]);
        deco.poly(W(0, blob(16, 11)), COLS.rubber, 0.2, g, { maxEdge: 3, shade: (x, z) => 0.92 + 0.12 * Math.sin(x * 0.35) * Math.cos(z * 0.3) });
        deco.poly(W(0, blob(11, 6.4, 16, 1)), '#d8b34a', 0.26, g, { maxEdge: 3 }); deco.poly(W(0, blob(4.4, 3.2, 12, 2)), COLS.rubberB, 0.28, g, { maxEdge: 3 });
        const tower = (lx, lz, h, size, roofHex, slideHex, slideYaw, slideLen) => {
          solid.group(px, y, pz, ry, (b) => {
            for (const sx of [-1, 1]) for (const sz of [-1, 1]) b.box(lx + sx * (size / 2 - 0.1), 0, lz + sz * (size / 2 - 0.1), 0.2, h + 1.4, 0.2, COLS.steel);
            b.box(lx, h, lz, size, 0.16, size, COLS.wood); for (const s of [-1, 1]) { b.box(lx, h + 0.16, lz + s * (size / 2 - 0.04), size, 0.75, 0.08, COLS.teal); b.box(lx + s * (size / 2 - 0.04), h + 0.16, lz, 0.08, 0.75, size, COLS.blue); }
            b.hip(lx, h + 1.4, lz, size + 0.8, size + 0.8, 1.1, roofHex, { top: 0.15 });
            // slide: an inclined chute from the platform edge down to the ground, yaw slideYaw (local)
            const ex = lx + Math.sin(slideYaw) * (size / 2), ez = lz - Math.cos(slideYaw) * (size / 2), fx = ex + Math.sin(slideYaw) * slideLen, fz = ez - Math.cos(slideYaw) * slideLen;
            const ang = Math.atan2(h - 0.1, slideLen), L = Math.hypot(h - 0.1, slideLen);
            b.group((ex + fx) / 2, h / 2 + 0.06, (ez + fz) / 2, slideYaw, (bb) => { bb.box(0, -0.06, 0, 0.9, 0.09, L, slideHex, { rx: ang }); for (const s of [-0.47, 0.47]) bb.box(s, 0.05, 0, 0.07, 0.24, L, COLS.white, { rx: ang }); });
          });
        };
        tower(-3, -1, 2.2, 3, COLS.red, COLS.yellow, hd(200), 5.4); tower(3.6, 0.6, 3.1, 3, COLS.blue, COLS.red, hd(110), 7.4); tower(-0.2, 4.6, 1.6, 2.6, COLS.yellow, COLS.teal, hd(-30), 4);
        // rope bridge + steps between the first two towers, a rock wall, a climbing pyramid
        solid.group(px, y, pz, ry, (b) => {
          for (let i = 0; i < 7; i++) b.box(0.27 + i * 0.26 - 1.4 + 0.25, 2.25 + i * 0.12, -0.2 + i * 0.28, 0.9, 0.08, 0.2, COLS.wood, { ry: 0.55 });
          for (let i = 0; i < 5; i++) b.box(-6.2, i * 0.44, -1 + 0.05 * i, 1.6, 0.1, 0.32, COLS.steelLight);
          b.tube(-6.9, 0, -1.3, -6.9, 2.2, -1.3, 0.05, COLS.steel); b.tube(-5.5, 0, -1.3, -5.5, 2.2, -1.3, 0.05, COLS.steel);
          // swing set
          b.tube(-11, 0, 3, -10.4, 3.2, 3, 0.07, COLS.steel); b.tube(-8.6, 0, 3, -9.2, 3.2, 3, 0.07, COLS.steel); b.tube(-11, 0, 4, -10.4, 3.2, 3, 0.07, COLS.steel); b.tube(-8.6, 0, 4, -9.2, 3.2, 3, 0.07, COLS.steel); b.box(-9.8, 3.15, 3, 3, 0.12, 0.12, COLS.steel);
          for (const sx of [-0.7, 0.7]) { b.tube(-9.8 + sx, 3.15, 3, -9.8 + sx, 0.55, 3, 0.012, '#2b2d31'); b.box(-9.8 + sx, 0.5, 3, 0.5, 0.06, 0.22, COLS.red); }
          // spring riders + see-saw
          for (const [x, z, c] of [[9, -4, COLS.yellow], [10.6, -3.2, COLS.green], [8.2, -2.3, COLS.blue]]) { b.cyl(x, 0, z, 0.03, 0.05, 0.5, COLS.steel, { seg: 5 }); b.ell(x, 0.75, z, 0.4, 0.28, 0.6, c); b.ell(x, 1.0, z - 0.5, 0.2, 0.2, 0.22, c); }
          b.box(6, 0.25, 6.5, 0.14, 0.5, 0.6, COLS.steel); b.box(6, 0.5, 6.5, 0.24, 0.1, 3.4, COLS.teal, { rx: 0.14 });
          // climbing pyramid: a ring of tubes to a top hub
          for (let i = 0; i < 6; i++) { const a = i / 6 * Math.PI * 2; b.tube(6 + Math.cos(a) * 2.4, 0, -6 + Math.sin(a) * 2.4, 6, 3.2, -6, 0.03, COLS.white, { seg: 4 }); for (const k of [0.35, 0.65]) b.tube(6 + Math.cos(a) * 2.4 * (1 - k), k * 3.2, -6 + Math.sin(a) * 2.4 * (1 - k), 6 + Math.cos(a + Math.PI / 3) * 2.4 * (1 - k), k * 3.2, -6 + Math.sin(a + Math.PI / 3) * 2.4 * (1 - k), 0.02, COLS.red, { seg: 4 }); }
          b.ell(6, 3.3, -6, 0.3, 0.3, 0.3, COLS.yellow);
          // benches
          for (const [x, z, r] of [[-15, -2, 0.4], [14, 4, 2.6], [-2, 11.5, 1.6]]) b.group(x, 0, z, r, (bb) => { bb.box(0, 0.4, 0, 1.8, 0.1, 0.5, COLS.wood); bb.box(0, 0.5, 0.22, 1.8, 0.5, 0.08, COLS.wood); });
        });
        for (const [lx, lz, sz] of [[-3, -1, 3.2], [3.6, 0.6, 3.2], [-0.2, 4.6, 2.8]]) { const cxw = px + lx * Math.cos(ry) + lz * Math.sin(ry), czw = pz - lx * Math.sin(ry) + lz * Math.cos(ry); colliders.push({ pts: sq(cxw, czw, sz / 2, ry), top: 3.2 }); }
      }
      // ---------- splash pad ----------
      const jets = [];
      { const [sx, sz] = (hasNative?U.splash:ctx.areas.clearSpot(U.splash[0], U.splash[1], 18, 160, [[px0, pz0, 34]])), y = low(sx, sz, 14), R = 15;
        const disc = (r, n = 40) => Array.from({ length: n }, (_, i) => { const a = i / n * Math.PI * 2; return [sx + Math.cos(a) * r, sz + Math.sin(a) * r]; });
        deco.poly(disc(R + 1.2), COLS.concrete, 0.18, g, { maxEdge: 3 }); deco.poly(disc(R), '#4aa3b8', 0.24, g, { maxEdge: 3 }); deco.poly(disc(R * 0.72), '#e9c25a', 0.28, g, { maxEdge: 3 }); deco.poly(disc(R * 0.48), '#3f7f6a', 0.32, g, { maxEdge: 3 }); deco.poly(disc(R * 0.22), '#e4572e', 0.36, g, { maxEdge: 3 });
        // spray posts + a central mushroom
        const ring = (n, r, ph) => Array.from({ length: n }, (_, i) => { const a = ph + i / n * Math.PI * 2; return [sx + Math.cos(a) * r, sz + Math.sin(a) * r]; });
        for (const p of [...ring(6, R * 0.34, 0), ...ring(10, R * 0.62, 0.3), ...ring(14, R * 0.86, 0.1)]) { const py = g(p[0], p[1]); solid.cyl(p[0], py, p[1], 0.07, 0.1, 0.3, COLS.steelLight, { seg: 6 }); jets.push({ x: p[0], y: py + 0.3, z: p[1], ph: jets.length * 0.7, h: 1.8 + (jets.length % 3) * 0.7 }); }
        solid.cyl(sx, y, sz, 0.12, 0.18, 3.6, COLS.steel, { seg: 6 }); solid.ell(sx, y + 3.7, sz, 2.4, 0.55, 2.4, '#e4572e'); solid.cyl(sx, y + 3.15, sz, 0.3, 0.3, 0.5, COLS.steelLight, { seg: 6 });
        for (let i = 0; i < 4; i++) { const a = i * Math.PI / 2 + 0.4; solid.tube(sx + Math.cos(a) * (R + 0.6), y, sz + Math.sin(a) * (R + 0.6), sx + Math.cos(a) * (R + 0.6), y + 2.2, sz + Math.sin(a) * (R + 0.6), 0.06, COLS.steel); }
        // low shade sails on the rim
        for (const k of [0, 1]) { const a = 2.2 + k * 3.1, x = sx + Math.cos(a) * (R + 3.2), z = sz + Math.sin(a) * (R + 3.2), yy = g(x, z); solid.cyl(x, yy, z, 0.1, 0.12, 3.4, COLS.steel, { seg: 6 }); solid.group(x, yy + 3.1, z, -a, (b) => b.box(1.8, 0.1, 0, 3.6, 0.06, 2.6, k ? COLS.yellow : COLS.teal, { rz: 0.16 })); }
      }
      // ---------- Honor Tower: steel frame, three switchback ramps (walkable), deck with glass rail ----------
      { const [hx, hz, hh] = U.honor, y0 = low(hx, hz, 5), ry = -hd(hh), H = 15, tw = 5.2;
        const W = (lx, lz) => [hx + lx * Math.cos(ry) + lz * Math.sin(ry), hz - lx * Math.sin(ry) + lz * Math.cos(ry)];
        solid.group(hx, y0 - 0.5, hz, ry, (b) => {
          b.box(0, 0, 0, tw + 2.2, 0.9, tw + 2.2, COLS.concrete);
          for (const sx of [-1, 1]) for (const sz of [-1, 1]) b.tube(sx * (tw / 2 + 0.6), 0.4, sz * (tw / 2 + 0.6), sx * (tw / 2 - 0.1), H + 0.5, sz * (tw / 2 - 0.1), 0.2, '#b8433c', { seg: 6 });
          for (const lv of [4.5, 9, 13.5]) { const k = 1 - (lv / H) * 0.13; for (const s of [-1, 1]) { b.tube(-k * (tw / 2 + 0.5), lv, s * k * (tw / 2 + 0.5), k * (tw / 2 + 0.5), lv, s * k * (tw / 2 + 0.5), 0.08, '#b8433c', { seg: 4 }); b.tube(s * k * (tw / 2 + 0.5), lv, -k * (tw / 2 + 0.5), s * k * (tw / 2 + 0.5), lv, k * (tw / 2 + 0.5), 0.08, '#b8433c', { seg: 4 }); } }
          for (const [a, c, y1, y2] of [[-1, 1, 0.4, 4.5], [1, -1, 4.5, 9], [-1, 1, 9, 13.5]]) { b.tube(a * (tw / 2 - 0.2), y1, -c * (tw / 2 - 0.2), c * (tw / 2 - 0.2), y2, -c * (tw / 2 - 0.2), 0.05, '#e9e4d6', { seg: 4 }); }
          b.box(0, H, 0, tw + 1.8, 0.28, tw + 1.8, '#dedad0'); b.box(0, H + 0.28, 0, tw + 2.2, 0.06, tw + 2.2, '#8a8f93');
          for (const s of [-1, 1]) { b.box(0, H + 0.34, s * (tw / 2 + 0.85), tw + 1.8, 1.05, 0.05, '#9fc7cf'); b.box(s * (tw / 2 + 0.85), H + 0.34, 0, 0.05, 1.05, tw + 1.8, '#9fc7cf'); }
          b.box(0, H + 3.4, 0, tw + 2.4, 0.22, tw + 2.4, '#b8433c'); for (const sx of [-1, 1]) for (const sz of [-1, 1]) b.tube(sx * (tw / 2 + 0.7), H + 0.3, sz * (tw / 2 + 0.7), sx * (tw / 2 + 0.7), H + 3.4, sz * (tw / 2 + 0.7), 0.07, '#e9e4d6', { seg: 4 });
          b.cone(0, H + 3.6, 0, 1.2, 1.4, '#b8433c', { seg: 6 });
        });
        // switchback ramps + landings as walkable decks (world-space slabs with rails): up the -x side, across, down... 5 m per flight
        const flight = (ax, az, bx, bz, ya, yb, hw = 1.15) => {
          const A = W(ax, az), B = W(bx, bz), dx = B[0] - A[0], dz = B[1] - A[1], L = Math.hypot(dx, dz) || 1, nx = -dz / L * hw, nz = dx / L * hw;
          decks.push({ ax: A[0], az: A[1], bx: B[0], bz: B[1], y0: y0 + ya, y1: y0 + yb, hw });
          solid.quad([A[0] - nx, y0 + ya, A[1] - nz], [B[0] - nx, y0 + yb, B[1] - nz], [B[0] + nx, y0 + yb, B[1] + nz], [A[0] + nx, y0 + ya, A[1] + nz], COLS.steelLight, 0, true);
          for (const s of [-1, 1]) { solid.tube(A[0] + nx * s, y0 + ya + 1, A[1] + nz * s, B[0] + nx * s, y0 + yb + 1, B[1] + nz * s, 0.04, '#b8433c', { seg: 4 }); const n = Math.max(2, Math.round(L / 2.4)); for (let i = 0; i <= n; i++) { const t = i / n; solid.tube(A[0] + dx * t + nx * s, y0 + ya + (yb - ya) * t, A[1] + dz * t + nz * s, A[0] + dx * t + nx * s, y0 + ya + (yb - ya) * t + 1, A[1] + dz * t + nz * s, 0.03, '#e9e4d6', { seg: 4 }); } }
          solid.tube(A[0], y0 + ya - 0.1, A[1], B[0], y0 + yb - 0.1, B[1], 0.1, COLS.steel, { seg: 5 });
        };
        const xl = -tw / 2 - 2.5, xr = tw / 2 + 2.5, zf = tw / 2 + 4.8, zb = -tw / 2 - 4.8;
        flight(xl, zf, xl, zb, 0.4, 5); flight(xl, zb, xr, zb, 5, 5, 1.3); flight(xr, zb, xr, zf, 5, 10); flight(xr, zf, xl, zf, 10, 10, 1.3); flight(xl, zf, xl, -tw / 2 + 0.6, 10, 15); flight(xl, -tw / 2 + 0.6, -tw / 2 - 0.3, -tw / 2 + 0.6, 15, 15, 1.1);
        { const A = W(-tw / 2 - 0.9, 0), B = W(tw / 2 + 0.9, 0); decks.push({ ax: A[0], az: A[1], bx: B[0], bz: B[1], y0: y0 + H, y1: y0 + H, hw: tw / 2 + 0.9 }); }
        colliders.push({ pts: sq(hx, hz, tw / 2 + 0.7, ry), top: H + 4 });
      }
      // ---------- Auro (51 m) + Spinx (34 m) footbridges: arch trusses, deck registered as walkable ----------
      const bridge = (B, name) => {
        const yaw = hd(B.head), ax = Math.cos(yaw), az = Math.sin(yaw), half = B.span / 2;   // span axis (glb local +x rotated by the heading)
        const A = [B.x - ax * half, B.z - az * half], C = [B.x + ax * half, B.z + az * half], ya = g(A[0], A[1]), yc = g(C[0], C[1]), yd = Math.max(ya, yc) + 0.35;
        decks.push({ ax: A[0], az: A[1], bx: C[0], bz: C[1], y0: yd - 0.35, y1: yd - 0.35, hw: 2.0 });
        solid.group(B.x, yd - 0.35, B.z, -Math.atan2(az, ax), (b) => {
          b.box(0, -0.5, 0, B.span, 0.5, 4.2, '#8a8f93'); b.box(0, 0, 0, B.span, 0.12, 3.9, '#c9c3b6');
          const N = Math.max(8, Math.round(B.span / 3.4)), archH = 3.6;
          for (const s of [-1, 1]) {
            let px = -half, py = 0.1;
            for (let i = 1; i <= 16; i++) { const t = i / 16, x = -half + B.span * t, y = 0.1 + archH * 4 * t * (1 - t); b.tube(px, py, s * 1.95, x, y, s * 1.95, 0.11, '#c94a3c', { seg: 5 }); px = x; py = y; }
            for (let i = 0; i <= N; i++) { const t = i / N, x = -half + B.span * t, y = 0.1 + archH * 4 * t * (1 - t); b.tube(x, 0.1, s * 1.95, x, y, s * 1.95, 0.045, '#e9e4d6', { seg: 4 }); if (i < N) { const t2 = (i + 1) / N, x2 = -half + B.span * t2, y2 = 0.1 + archH * 4 * t2 * (1 - t2); b.tube(x, i % 2 ? y : 0.1, s * 1.95, x2, i % 2 ? 0.1 : y2, s * 1.95, 0.03, '#e9e4d6', { seg: 4 }); } }
            b.tube(-half, 1.15, s * 1.95, half, 1.15, s * 1.95, 0.04, '#e9e4d6', { seg: 4 });
          }
          for (let i = 0; i <= N; i += 2) { const t = i / N, x = -half + B.span * t, y = 0.1 + archH * 4 * t * (1 - t); if (y > 1.4) b.tube(x, y, -1.95, x, y, 1.95, 0.04, '#c94a3c', { seg: 4 }); }
        });
      };
      bridge(U.auro, 'Auro'); bridge(U.spinx, 'Spinx');
      // ---------- jets: one instanced cone set, heights breathing in three phases ----------
      const cone = new THREE.CylinderGeometry(0.03, 0.2, 1, 6, 1, true); cone.translate(0, 0.5, 0);
      const jm = new THREE.InstancedMesh(cone, new THREE.MeshBasicMaterial({ color: 0xcfeeff, transparent: true, opacity: 0.55, depthWrite: false, side: THREE.DoubleSide }), Math.max(1, jets.length));
      jm.frustumCulled = false; jm.renderOrder = 4; const M = new THREE.Matrix4(), S = new THREE.Vector3(), P = new THREE.Vector3(), Q = new THREE.Quaternion();
      const setJets = (t, on) => jets.forEach((j, i) => { const k = on ? Math.max(0.05, 0.5 + 0.5 * Math.sin(t * 1.4 + j.ph * 2.2 + Math.floor(t / 7 + i * 0.3) * 1.9)) : 0.001; M.compose(P.set(j.x, j.y, j.z), Q, S.set(1, j.h * k, 1)); jm.setMatrixAt(i, M); }); setJets(0, true);
      if(hasNative){group.add(jm);colliders.length=0;decks.length=0;}else group.add(solid.build(), deco.build({ decal: true }), jm);
      ctx.areas.decks.push(...decks);
      return {
        group, colliders, decks, slides, jets,
        update(dt, t, cx) { const P2 = cx.player.pos, d = Math.hypot(P2.x - jets[0].x, P2.z - jets[0].z); jm.visible = d < 260; if (jm.visible) { setJets(t, true); jm.instanceMatrix.needsUpdate = true; } },
        dispose() { ctx.areas.decks = ctx.areas.decks.filter(d => !decks.includes(d)); jm.dispose(); },
      };
    },
  };
}
function sq(cx, cz, h, ry) { return [[-h, -h], [h, -h], [h, h], [-h, h]].flatMap(([a, b]) => [cx + a * Math.cos(ry) + b * Math.sin(ry), cz - a * Math.sin(ry) + b * Math.cos(ry)]); }
