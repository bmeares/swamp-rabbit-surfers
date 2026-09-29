// Greenville Zoo at its real coordinates (Cleveland Park, gate at 1177, -21): entrance + ticket booth, the OSM visitor paths, six habitats with the verified collection of
// data/content/zoo.json (Masai giraffe + feeding deck, lion, Amur leopard, red panda, orangutan, gibbon, giant anteater, alligator, tortoise, Chilean flamingos), Ektopia,
// gift shop, education centre, aviary, playground, wooded edge, visitors along the loop. Port of game/world/zoo.gd in the stylised kit; built when the rider is within 480 m of the gate.
// Animals idle + take a short contained walk (zoo.gd _process_body) and register for the "A Day at the Zoo" activity (see `zoo.animals` / srs:zoo).
import * as THREE from 'three';
import { Batch, SignAtlas, rng } from './gfx.js';

const GATE = [1177.4, -20.6];
const HAB = {
  south_america: { name: 'SOUTH AMERICA', at: [1105, -110], size: [20, 20] }, primates: { name: 'PRIMATES', at: [1105, -140], size: [22, 24] },
  ektopia: { name: 'EKTOPIA', at: [1148, -177], size: [20, 16] }, africa: { name: 'AFRICA', at: [1310, -200], size: [52, 38] },
  asia: { name: 'ASIA', at: [1367, -245], size: [28, 24] }, lagoon: { name: 'LAGOON', at: [1190, -210], size: [20, 12] },
};
const PLACES = { masai_giraffe: [1311, -198], lion: [1320, -213], amur_leopard: [1360, -243], orangutan: [1379, -249], red_panda: [1369, -243], giant_anteater: [1105, -110], american_alligator: [1148, -177], aldabra_tortoise: [1153, -180], chilean_flamingo: [1190, -210], gibbon: [1105, -140] };
const SOIL = { africa: ['#A98D62', '#B59B70'], asia: ['#775A43', '#856A4D'], asia_leopard: ['#7D7466', '#918573'], asia_panda: ['#765A47', '#8D6D50'], asia_orangutan: ['#705547', '#876B54'], primates: ['#846F53', '#90785B'], lagoon: ['#827F65', '#969071'], ektopia: ['#A99D81', '#B6AA8D'], south_america: ['#8E7854', '#9A835D'] };
const C = { rail: '#5B6655', wood: '#71543C', roof: '#6C5445', wall: '#DBC8A3', leaf: '#3E654A', leaf2: '#628457', bark: '#765B42', deckPlank: '#9A7950', hay: '#D4B974', glass: '#72979A', sign: '#213E39' };
const inRing = (p, x, z) => { let ins = false; for (let i = 0, j = p.length - 1; i < p.length; j = i++) if ((p[i][1] > z) !== (p[j][1] > z) && x < (p[j][0] - p[i][0]) * (z - p[i][1]) / (p[j][1] - p[i][1]) + p[i][0]) ins = !ins; return ins; };
const wob = (x, z) => Math.sin(x * 0.11) * 0.5 + Math.sin(x * 0.57 + z * 0.4) * 0.16 + 0.5;

export function makeZoo(data, ctx0) {
  const Z = data.zoo; if (!Z) return null;
  return {
    id: 'zoo', name: 'Greenville Zoo', c: [1245, -130], load: 900, hyst: 250,
    // the OSM footprints inside the zoo parcel are the real zoo structures: the zoo authors its own, so the tile's blocks are dropped
    keepout: { box: [1150, -300, 1420, 10], has(cx, cz) { return inRing(Z.ring, cx, cz); } },
    build(ctx) {
      const g = ctx.ground, group = new THREE.Group(); group.name = 'zoo';
      const deco = new Batch(), solid = new Batch(), fence = new Batch(), colliders = [], decks = [], animalsOut = {}, rnd = rng(9), atlas = new SignAtlas();
      const P = (x, z, lift = 0) => [x, g(x, z) + lift, z];
      const signs = [];
      const sign = (text, x, z, w = 5, yaw = 0) => {   // two posts + a lettered board facing the visitor side (+z)
        const y = g(x, z), posts = w >= 7.5 ? [-w * 0.42, w * 0.42] : [0];
        for (const px of posts) solid.box(x + px * Math.cos(yaw), y, z - px * Math.sin(yaw), 0.16, 2.0, 0.16, C.wood);
        solid.group(x, y + 1.65, z, yaw, (b) => b.box(0, 0, 0, w + 0.06, 0.86, 0.1, C.sign)); atlas.add(text, w, 0.8, x, y + 2.05, z, yaw, { bg: C.sign });
      };
      const tree = (x, z, h, spread) => {
        const y = g(x, z); solid.cyl(x, y - 0.3, z, 0.18, 0.24, h * 0.66, C.bark, { seg: 6 });
        solid.ell(x, y + h * 0.8, z, spread * 0.5, h * 0.33, spread * 0.44, C.leaf); solid.ell(x, y + h * 1.08, z, spread * 0.36, h * 0.24, spread * 0.34, C.leaf2);
      };
      // ---- paths (draped ribbons: edge + surface) ----
      const paths = [{ name: 'entrance', pts: [[1177, -8], GATE, [1189, -26]] }, ...Z.paths];
      for (const p of paths) { const w = p.name === 'ZooVisitorLoop' ? 3.8 : 3.0; deco.ribbon(p.pts, w + 0.6, '#766A54', 0.15, g, { step: 3 }); deco.ribbon(p.pts, w, '#C6AD83', 0.2, g, { step: 3 }); }
      // ---- habitats ----
      const rail = C.rail;
      const fenceRun = (a, b, tall) => {   // rails at 2-3 heights + posts every 3.2 m + a thin collider
        const dx = b[0] - a[0], dz = b[1] - a[1], L = Math.hypot(dx, dz); if (L < 0.5) return;
        const yaw = -Math.atan2(dx, dz) + Math.PI, n = Math.max(1, Math.ceil(L / 3.2));
        for (let i = 0; i <= n; i++) { const x = a[0] + dx * i / n, z = a[1] + dz * i / n; fence.box(x, g(x, z), z, 0.17, tall ? 2.16 : 1.9, 0.17, rail); }
        for (const h of tall ? [0.45, 1.3, 2.1] : [0.55, 1.35]) for (let i = 0; i < n; i++) { const x0 = a[0] + dx * i / n, z0 = a[1] + dz * i / n, x1 = a[0] + dx * (i + 1) / n, z1 = a[1] + dz * (i + 1) / n; fence.tube(x0, g(x0, z0) + h, z0, x1, g(x1, z1) + h, z1, 0.055, rail, { seg: 4 }); }
        const nx = -dz / L * 0.12, nz = dx / L * 0.12; colliders.push({ pts: [a[0] + nx, a[1] + nz, b[0] + nx, b[1] + nz, b[0] - nx, b[1] - nz, a[0] - nx, a[1] - nz], top: 3, thin: true });
      };
      const floor = (id, cx, cz, w, d, lift = 0.24) => {
        const cols = SOIL[id] || SOIL.africa;
        deco.poly([[cx - w / 2, cz - d / 2], [cx + w / 2, cz - d / 2], [cx + w / 2, cz + d / 2], [cx - w / 2, cz + d / 2]], cols[0], lift, g, { maxEdge: 3.2, shade: (x, z) => 0.92 + 0.16 * wob(x, z) });
      };
      for (const [id, h] of Object.entries(HAB)) {
        const [cx, cz] = h.at, [w, d] = h.size, hw = w / 2, hd = d / 2, corners = [[cx - hw, cz - hd], [cx + hw, cz - hd], [cx + hw, cz + hd], [cx - hw, cz + hd]];
        floor(id, cx, cz, w, d);
        for (let i = 0; i < 4; i++) {
          const a = corners[i], b = corners[(i + 1) % 4];
          if (id === 'lagoon') continue;
          let spans = [[a, b]];
          if (id === 'africa' && i === 2) spans = [[a, [1313, -181]], [[1297, -181], b]];      // the 16 m opening under the feeding deck
          else if (id === 'asia' && i === 2) spans = [[a, [1378, -233]], [[1362, -233], b]];   // clear viewing glass between the posts
          for (const [s, e] of spans) fenceRun(s, e, ['africa', 'asia', 'primates'].includes(id));
        }
        if (id === 'lagoon') for (let j = 0; j < 28; j++) { const an = j / 28 * Math.PI * 2, x = cx + Math.cos(an) * w * 0.46, z = cz + Math.sin(an) * d * 0.46; fence.box(x, g(x, z), z, 0.18, 1.04, 0.18, rail); }
        if (id !== 'lagoon' && id !== 'ektopia') {
          for (const [ox, oz] of [[-0.28, -0.25], [0.27, 0.22], [-0.22, 0.24]]) { const x = cx + ox * w, z = cz + oz * d; solid.ell(x, g(x, z) + 0.45, z, (1.4 + Math.abs(ox)) / 2 + 0.3, 0.45, (1.1 + Math.abs(oz)) / 2 + 0.3, '#8E897A'); }
          { const x = cx + w * 0.18, z = cz - d * 0.27; solid.group(x, g(x, z), z, 0.27, (b) => b.box(0, 0, 0, Math.min(4.8, w * 0.28), 0.62, 0.56, '#715942')); }
          { const x = cx - w * 0.23, z = cz + d * 0.13, y = g(x, z); solid.box(x, y, z, 2.4, 0.55, 1.25, '#716F67'); solid.box(x, y + 0.55, z, 2.08, 0.05, 0.95, '#5B9BA0'); }
        }
        if (id !== 'africa' && id !== 'ektopia') sign(h.name, cx + (id === 'asia' ? -10 : 0), cz + hd + 2, Math.min(7, h.name.length * 0.46 + 2));
      }
      // Africa: crowns behind the sightline, acacia, browse poles, feeder, signs
      for (const [x, z, hh, sp] of [[1269, -214, 11, 6.5], [1276, -218, 12.5, 9], [1283, -221, 12, 10], [1287, -225, 12, 11], [1295, -224, 13, 11], [1301, -227, 13, 12], [1313, -225, 12.5, 11], [1321, -226, 11.5, 10], [1330, -223, 12, 10], [1337, -222, 13.5, 10]]) tree(x, z, hh, sp);
      for (const [x, z] of [[1299, -214], [1304, -216], [1324, -215]]) solid.ell(x, g(x, z) + 0.8, z, 1.7, 0.85, 1.2, '#A59B82');
      { const [x, z] = [1328, -202], y = g(x, z); solid.cyl(x, y, z, 0.2, 0.28, 6.4, C.wood, { seg: 6 }); solid.ell(x, y + 6.6, z, 3.8, 0.9, 3.3, '#57764B'); }
      { const [x, z] = [1307, -204], y = g(x, z); solid.cyl(x, y, z, 0.16, 0.16, 4.9, rail, { seg: 5 }); for (const s of [-0.95, 0.95]) solid.box(x + s, y + 4.5, z, 0.16, 0.18, 1.5, '#695541'); for (const s of [-0.62, 0.62]) solid.box(x, y + 4.5, z + s, 2.1, 0.18, 0.16, '#695541'); for (const s of [-0.6, -0.3, 0, 0.3, 0.6]) solid.box(x + s, y + 4.5, z, 0.12, 0.12, 0.85, C.hay); }
      sign('MASAI GIRAFFE', 1307, -195, 4); sign('AFRICAN LION', 1325, -180, 5);
      // Asia: three closed yards with dividers, viewing glass, climbing gear, night house
      for (const [id, cx, cz, w, d] of [['asia_leopard', 1359, -245, 11.8, 23.5], ['asia_panda', 1369.5, -245, 8.8, 23.5], ['asia_orangutan', 1377.5, -245, 6.8, 23.5]]) floor(id, cx, cz, w, d, 0.28);
      for (const dx of [1365, 1374]) { for (let z = -256; z <= -233.5; z += 4.5) fence.box(dx, g(dx, z), z, 0.17, 3.4, 0.17, rail); for (const h of [0.55, 1.35, 2.25, 3.05]) fence.tube(dx, g(dx, -256) + h, -256, dx, g(dx, -233.5) + h, -233.5, 0.05, '#607568', { seg: 4 }); colliders.push({ pts: [dx - 0.1, -257, dx + 0.1, -257, dx + 0.1, -233, dx - 0.1, -233], top: 3.4, thin: true }); }
      for (const [x, z, hh, sp] of [[1342, -258, 12.5, 8], [1351, -253, 11.5, 9], [1354, -262, 11.5, 9], [1363, -262, 12, 10], [1373, -262, 13, 11], [1384, -258, 12, 9], [1390, -257, 12, 9.5], [1395, -250, 11.5, 7]]) tree(x, z, hh, sp);
      for (const [x, z] of [[1356, -253], [1379, -255], [1384, -249]]) solid.ell(x, g(x, z) + 0.75, z, 1.8, 0.8, 1.25, '#77847A');
      for (const [x, z] of [[1358, -248], [1376, -248]]) solid.box(x, g(x, z), z, 0.28, 4, 0.28, rail); solid.box(1367, g(1367, -248) + 3.7, -248, 18, 0.22, 0.22, rail);
      solid.box(1359, g(1359, -246) + 1.1, -246, 5.5, 0.5, 3.5, '#77736A'); solid.box(1369, g(1369, -246) + 0.5, -246, 6, 0.45, 0.55, '#765C43');
      solid.box(1380, g(1380, -251) + 3.9, -251, 6.2, 0.3, 2.7, '#765C43'); for (const x of [1377, 1383]) solid.box(x, g(x, -251), -251, 0.4, 7.6, 0.4, rail); solid.box(1380, g(1380, -251) + 5.9, -251, 6, 0.12, 0.12, '#BDA579');
      { const y = g(1378, -255); solid.box(1378, y, -255, 5.2, 3.3, 3.5, '#9A8466'); solid.box(1378, y + 3.3, -255, 5.8, 0.36, 4, C.roof); solid.box(1378, y, -253.2, 1.6, 2.6, 0.14, '#364D43'); }
      for (const [x, z] of [[1353, -249], [1384, -246], [1382, -255]]) solid.ell(x, g(x, z) + 0.85, z, 1.5, 0.85, 1.3, '#416B4B');
      colliders.push({ pts: [1362, -233.1, 1378, -233.1, 1378, -232.9, 1362, -232.9], top: 2.8, thin: true });   // the viewing glass
      sign('RED PANDA', 1378, -231, 4.5); sign('AMUR LEOPARD', 1356, -229, 5); sign('ORANGUTAN', 1382, -229, 4.5);
      // Lagoon: planted shore + clear water + reeds
      { const [cx, cz] = HAB.lagoon.at, [w, d] = HAB.lagoon.size, ring = (rx, rz, n = 32) => Array.from({ length: n }, (_, i) => { const a = i / n * Math.PI * 2, r = 1 + 0.055 * Math.sin(a * 5) + 0.035 * Math.cos(a * 9); return [cx + Math.cos(a) * rx * r, cz + Math.sin(a) * rz * r]; });
        deco.poly(ring(w * 0.43, d * 0.44), '#7C967B', 0.3, g, { maxEdge: 3 }); deco.poly(ring(w * 0.35, d * 0.33), '#337C88', 0.4, g, { maxEdge: 3, shade: (x, z) => 0.9 + 0.35 * Math.min(1, Math.hypot(x - cx, z - cz) / (w * 0.35)) });
        for (let i = 0; i < 24; i++) { const a = i / 24 * Math.PI * 2, x = cx + Math.cos(a) * w * 0.42, z = cz + Math.sin(a) * d * 0.43; if (i % 3 === 0) solid.ell(x, g(x, z) + 0.42, z, 0.45 + 0.22 * (i % 4), 0.4, 0.4 + 0.12 * (i % 5), '#777D6E'); else for (const dx of [-0.18, 0.13, 0.34]) solid.box(x + dx, g(x, z), z, 0.07, 1.1 + 0.2 * (i % 3), 0.07, '#739366'); } }
      // ---- buildings ----
      const wall = C.wall, roof = C.roof;
      const bld = (x, z, w, d, h, o = {}) => {   // gable-ish box building with a flat roof slab; returns ground y
        const y = Math.min(g(x - w / 2, z - d / 2), g(x + w / 2, z - d / 2), g(x - w / 2, z + d / 2), g(x + w / 2, z + d / 2), g(x, z));
        solid.box(x, y - 0.8, z, w, h + 0.8, d, o.wall || wall); solid.box(x, y + h, z, w + 2, 0.35, d + 2, roof); colliders.push({ pts: [x - w / 2, z - d / 2, x + w / 2, z - d / 2, x + w / 2, z + d / 2, x - w / 2, z + d / 2], top: h + 1 }); return y;
      };
      { const y = bld(1148, -177, 21, 17, 4.6); solid.box(1148, y + 4.6, -177 + 8.6, 8.4, 0.8, 0.13, '#284640');   // Ektopia
        for (const x of [-6, 6]) solid.box(1148 + x, y + 0.9, -177 + 8.5, 3.5, 1.7, 0.1, C.glass); solid.box(1148, y, -177 + 8.52, 2.6, 3.6, 0.15, '#355449');
        for (let s = 0; s < 6; s++) solid.box(1148, y + s * 0.15, -177 + 9.2 + s * 0.6, 3.5, 0.18, 0.52, '#9F9886');
        sign('EKTOPIA', 1148, -177 + 13, 8, 0); }
      { bld(1170, -185, 13, 10, 3.6); sign('GIFTS & SNACKS', 1170, -178, 7.5); }
      { bld(1230, -105, 16, 11, 4.2); sign('EDUCATION CENTER', 1230, -97, 8); }
      bld(1135, -60, 9, 7, 3);
      { bld(1325, -209, 13, 9, 5.6); solid.box(1323, g(1323, -204.4), -204.4, 4.5, 4.3, 0.12, '#4C665A'); }
      for (const [x, z] of [[1294, -208], [1316, -209]]) { const y = g(x, z); solid.cyl(x, y, z, 0.18, 0.18, 6.8, C.wood, { seg: 6 }); solid.ell(x, y + 6.9, z, 1.55, 1.1, 1.4, '#648656'); }
      { const [ax, az] = [1200, -190]; for (const dx of [-10, 10]) for (const dz of [-7, 7]) solid.box(ax + dx, g(ax + dx, az + dz), az + dz, 0.18, 4, 0.18, C.wood); solid.box(ax, g(ax, az) + 4, az, 21, 0.24, 15, roof); sign('AVIARY', ax, az + 8.5, 5.5); }
      { const [fx, fz] = [1125, -172]; for (const dx of [-13, 13]) for (const dz of [-11, 11]) solid.box(fx + dx, g(fx + dx, fz + dz), fz + dz, 0.2, 2, 0.2, C.wood); const y = g(fx, fz - 4); solid.box(fx, y, fz - 4, 12, 4.2, 9, wall); solid.box(fx, y + 4.2, fz - 4, 14, 0.5, 11, roof); sign('FUTURE FARMYARD', fx, fz + 12.5, 8); }
      { const [px, pz] = [1120, -70], y = g(px, pz); solid.box(px, y + 1.1, pz, 5, 0.2, 5, C.wood); for (const s of [-2.3, 2.3]) for (const t of [-2.3, 2.3]) solid.box(px + s, y, pz + t, 0.16, 1.2, 0.16, C.wood); solid.group(px, y, pz + 4, 0, (b) => b.box(0, 0.4, 0, 1.2, 0.15, 6, '#D39A51', { rx: 0.15 })); sign('PLAYGROUND', px, pz + 8.5, 6.5); }
      // giraffe feeding deck + ramp (walkable: registered as decks)
      { const [dx, dz] = [1305, -192], dy = g(dx, dz), lvl = dy + 4.25, rampTop = [dx, lvl - 0.2, dz + 4.5], rampLow = [dx, g(dx, -163) + 0.12, -163];
        solid.box(dx, lvl - 0.36, dz, 16, 0.36, 9, C.wood); for (let i = 0; i < 15; i++) solid.box(dx - 7.35 + i * 1.05, lvl, dz, 0.94, 0.09, 8.8, C.deckPlank);
        for (const x of [-7.5, -3.75, 0, 3.75, 7.5]) for (const z of [-4, 4]) { solid.box(dx + x, dy - 0.3, dz + z, 0.38, lvl - dy + 0.3, 0.38, C.wood); solid.box(dx + x, lvl, dz + z, 0.2, 1.16, 0.2, C.wood); }
        for (const x of [-7.5, 7.5]) solid.box(dx + x, lvl + 1.04, dz, 0.18, 0.18, 8.4, C.wood); solid.box(dx - 1.65, lvl + 1.04, dz - 4, 11.9, 0.18, 0.18, C.wood); solid.box(dx, lvl + 0.5, dz - 4, 15.2, 0.12, 0.12, C.wood);
        solid.tube(rampLow[0] - 1.65, rampLow[1], rampLow[2], rampTop[0] - 1.65, rampTop[1], rampTop[2], 0.07, C.wood); solid.tube(rampLow[0] + 1.65, rampLow[1], rampLow[2], rampTop[0] + 1.65, rampTop[1], rampTop[2], 0.07, C.wood);
        for (let i = 0; i < 16; i++) { const t = (i + 0.5) / 16, x = dx, y = rampLow[1] + (rampTop[1] - rampLow[1]) * t, z = rampLow[2] + (rampTop[2] - rampLow[2]) * t; solid.box(x, y - 0.06, z, 3.45, 0.14, 0.42, '#937956'); }
        solid.group(dx, (rampLow[1] + rampTop[1]) / 2 - 0.2, (rampLow[2] + rampTop[2]) / 2, 0, (b) => b.box(0, 0, 0, 3.3, 0.22, Math.hypot(rampTop[2] - rampLow[2], rampTop[1] - rampLow[1]), C.wood, { rx: Math.atan2(rampTop[1] - rampLow[1], rampLow[2] - rampTop[2]) }));
        decks.push({ ax: dx - 8, az: dz, bx: dx + 8, bz: dz, y0: lvl, y1: lvl, hw: 4.5 }, { ax: rampLow[0], az: rampLow[2], bx: rampTop[0], bz: rampTop[2], y0: rampLow[1], y1: rampTop[1], hw: 1.7 });
        sign('GIRAFFE ENCOUNTERS', 1294, -178, 9); }
      // entrance: planted beds, ticket booth, turnstiles
      for (const [x, z] of [[1166, -11], [1187, -11]]) { const y = g(x, z); solid.ell(x, y + 0.27, z, 3.5, 0.27, 1.5, '#715A45'); for (const dx of [-2, 0, 2]) solid.ell(x + dx, y + 0.85, z, 0.6, 0.65, 0.55, '#4D774E'); }
      { const gx = GATE[0] - 8, gz = GATE[1] + 1, y = g(gx, gz); solid.box(gx, y, gz - 4, 6, 3, 4, wall); solid.box(gx, y + 3, gz - 4, 7, 0.35, 5, roof); solid.box(gx, y + 1.2, gz - 1.95, 3.8, 1.2, 0.1, '#739AA0'); sign('TICKETS', gx, gz - 1.5, 4.2); colliders.push({ pts: [gx - 3, gz - 6, gx + 3, gz - 6, gx + 3, gz - 2, gx - 3, gz - 2], top: 4 });
        for (const x of [-1.7, 0, 1.7]) { solid.box(GATE[0] + x, g(GATE[0] + x, GATE[1] - 5), GATE[1] - 5, 0.18, 1.84, 0.18, '#536767'); solid.box(GATE[0] + x, g(GATE[0] + x, GATE[1] - 5) + 1.0, GATE[1] - 5, 1.1, 0.1, 0.1, '#536767'); } }
      // benches, bins, way signs, wooded boundary + planting
      for (const [x, z] of [[1160, -78], [1220, -119], [1182, -165], [1330, -182]]) { const y = g(x, z); solid.box(x, y + 0.35, z, 2.8, 0.22, 0.7, C.wood); solid.box(x, y + 0.5, z + 0.28, 2.8, 0.95, 0.16, C.wood); }
      for (const [x, z, t] of [[1188, -42, 'ZOO LOOP'], [1240, -145, 'WILDLIFE CONSERVATION'], [1335, -178, 'GIRAFFE ENCOUNTERS'], [1350, -225, 'ASIA HABITATS']]) { sign(t, x, z, 5.5); solid.box(x + 2, g(x + 2, z), z, 0.7, 1.1, 0.7, '#405D55'); }
      for (const [x, z, hh, sp] of [[1110, -60, 11, 8], [1120, -60, 13, 10], [1150, -45, 12, 8.5], [1195, -60, 13, 9.5], [1097, -100, 14, 10], [1097, -130, 12, 9], [1110, -170, 13, 9], [1120, -120, 12, 8], [1170, -130, 13, 10], [1230, -125, 12, 8.5], [1240, -170, 14, 10], [1275, -185, 12, 8], [1290, -220, 13, 9], [1320, -225, 14, 10], [1340, -245, 12, 8], [1370, -265, 13, 9], [1345, -210, 13, 9]]) tree(x, z, hh, sp);
      for (const [x, z] of [[1180, -65], [1210, -115], [1270, -165], [1320, -175], [1350, -225], [1150, -170], [1240, -130], [1200, -195], [1180, -210], [1160, -90]]) { tree(x, z, 10, 5); solid.ell(x, g(x, z) + 0.5, z, 1.6, 0.5, 1.3, '#547D55'); }
      // ---- animals: body + gesture meshes, contained walk (zoo.gd) ----
      const animals = [];
      for (const row of Z.animals) { const at = PLACES[row.species_id]; if (!at) continue; const a = animal(row.species_id); a.area = row.area; a.name = row.name; a.home = [at[0], at[1]]; a.phase = animals.length * 0.71; a.root.position.set(at[0], g(at[0], at[1]), at[1]); group.add(a.root); animals.push(a); animalsOut[row.species_id] = a; }
      // lagoon flamingos (the four extra birds beside the tracked one)
      const flam = []; for (const [x, z] of [[1186, -210], [1189, -213], [1192, -208], [1194, -211]]) { const a = animal('chilean_flamingo'); a.root.position.set(x, g(x, z) + 0.35, z); a.root.rotation.y = Math.PI + (x % 3) * 0.4; group.add(a.root); flam.push(a); }
      group.add(solid.build(), fence.build(), deco.build({ decal: true })); const am = atlas.build(); if (am) group.add(am);
      // visitors: a crowd zone on the visitor loop (crowd.setZone), so the paths fill with real pedestrian agents
      const loop = Z.paths.find(p => p.name === 'ZooVisitorLoop'); let zoneOn = false;
      if (ctx.crowd && ctx.crowd.setZone && loop) { ctx.crowd.setZone('zoo', { kind: 'path', density: 0.32, path: Float64Array.from(loop.pts.flat()), width: 3.4, stages: [] }); zoneOn = true; }
      ctx.areas.decks.push(...decks);
      let t = 0; const seen = new Set();
      const api = {
        group, colliders, animals, byId: animalsOut, gate: GATE, seen,
        update(dt, tt, cx) {
          t += dt; const P = cx.player.pos, near = Math.hypot(P.x - 1250, P.z + 130) < 320;
          for (const a of animals) {
            a.root.visible = near; if (!near) continue; const ti = t + a.phase, id = a.id, s = id === 'amur_leopard' ? 1.5 : ['american_alligator', 'aldabra_tortoise', 'lion'].includes(id) ? 0.3 : 0.9;
            const x = a.home[0] + Math.sin(ti * 0.32) * s, z = a.home[1] + Math.cos(ti * 0.32) * s * 0.65;
            a.root.position.set(x, cx.ground(x, z) + (id === 'red_panda' ? Math.max(0, Math.sin(ti * 0.5)) * 0.35 : 0), z); a.root.rotation.y = Math.PI + Math.sin(ti * 0.21) * 0.45;
            const gz = a.gest; if (gz) { if (id === 'masai_giraffe') gz.rotation.z = -0.12 + Math.sin(ti * 0.6) * 0.16; else if (id === 'orangutan' || id === 'gibbon') gz.rotation.z = Math.sin(ti * 1.2) * 0.38; else if (id === 'chilean_flamingo') gz.rotation.z = Math.sin(ti * 0.7) * 0.24; else if (id === 'giant_anteater') gz.rotation.x = 0.12 + Math.sin(ti * 1.4) * 0.14; else if (id === 'lion') gz.rotation.x = Math.sin(ti * 0.32) * 0.09; else if (id === 'american_alligator' || id === 'aldabra_tortoise') gz.rotation.y = Math.sin(ti * 0.5) * 0.06; else gz.rotation.z = Math.sin(ti * 0.7) * 0.045; }
            // watched animals feed the "A Day at the Zoo" activity: within 22 m and in front of the rider
            if (!seen.has(id) && Math.hypot(P.x - x, P.z - z) < 24) { seen.add(id); window.dispatchEvent(new CustomEvent('srs:zoo', { detail: { species: id, name: a.name, area: a.area, seen: seen.size, of: animals.length } })); }
          }
          for (const f of flam) f.root.visible = near;
        },
        dispose() { if (am) am.userData.dispose(); if (zoneOn && ctx.crowd) ctx.crowd.clearZone('zoo'); ctx.areas.decks = ctx.areas.decks.filter(d => !decks.includes(d)); },
      };
      return api;
    },
  };
}

// ---- animals (zoo.gd _animal_visual): body batch + a gesture batch pivoted at the animal origin; nose towards -z ----
const COL = { tan: '#B98246', gold: '#D4B16E', orange: '#B95E32', dark: '#453D35', pink: '#DC8A8E', green: '#536F47', grey: '#8B8C80', eye: '#252623', shell: '#776B4F' };
function animal(id) {
  const body = new Batch(), gest = new Batch();
  const O = (b, x, y, z, sx, sy, sz, hex) => b.ell(x, y, z, sx / 2, sy / 2, sz / 2, hex, { seg: 8 }), B = (b, x, y, z, sx, sy, sz, hex) => b.box(x, y - sy / 2, z, sx, sy, sz, hex);
  let bs = [1.5, 0.75, 2.1], color = COL.tan;
  switch (id) {
    case 'masai_giraffe': bs = [1.5, 1.2, 2.4]; color = COL.gold; break; case 'lion': bs = [1.4, 0.9, 2.4]; color = COL.tan; break; case 'amur_leopard': bs = [1, 0.55, 1.8]; color = COL.gold; break;
    case 'orangutan': bs = [1, 1.1, 0.8]; color = COL.orange; break; case 'red_panda': bs = [0.65, 0.4, 0.9]; color = COL.orange; break; case 'giant_anteater': bs = [1, 0.7, 2]; color = COL.grey; break;
    case 'american_alligator': bs = [1.2, 0.5, 3.4]; color = COL.green; break; case 'chilean_flamingo': bs = [0.55, 0.8, 0.9]; color = COL.pink; break; case 'aldabra_tortoise': bs = [1.2, 0.55, 1.7]; color = COL.dark; break; case 'gibbon': bs = [0.7, 0.8, 0.7]; color = COL.grey; break;
  }
  if (id !== 'aldabra_tortoise') O(body, 0, 0.95, 0, bs[0], bs[1], bs[2], color);
  if (['lion', 'amur_leopard', 'red_panda', 'giant_anteater', 'american_alligator', 'aldabra_tortoise'].includes(id)) { const lh = ['american_alligator', 'aldabra_tortoise', 'red_panda'].includes(id) ? 0.74 : 0.62; for (const x of [-bs[0] * 0.3, bs[0] * 0.3]) for (const z of [-bs[2] * 0.31, bs[2] * 0.31]) B(body, x, lh / 2, z, 0.16, lh, 0.18, color); }
  switch (id) {
    case 'masai_giraffe': B(gest, 0, 2.65, -0.78, 0.35, 3.2, 0.35, COL.gold); O(gest, 0, 4.35, -0.85, 0.65, 0.42, 0.8, COL.gold); for (const x of [-0.21, 0.21]) O(gest, x, 4.42, -1.18, 0.09, 0.09, 0.07, COL.eye);
      for (const x of [-0.52, 0.52]) for (const z of [-0.7, 0.75]) B(body, x, 0.52, z, 0.22, 1.05, 0.22, COL.gold); for (const x of [-0.58, 0.58]) for (const z of [-0.72, -0.08, 0.61]) B(body, x, 1.15, z, 0.12, 0.34, 0.4, COL.tan);
      for (const y of [1.7, 2.4, 3.1]) B(gest, -0.19, y, -0.78, 0.07, 0.25, 0.22, COL.tan); for (const x of [-0.17, 0.17]) B(gest, x, 4.72, -0.86, 0.09, 0.28, 0.1, COL.tan); break;
    case 'lion': O(gest, 0, 1.33, -0.98, 1.12, 1.2, 0.65, COL.orange); O(gest, 0, 1.31, -1.33, 0.65, 0.6, 0.6, COL.tan); for (const x of [-0.18, 0.18]) O(gest, x, 1.4, -1.64, 0.08, 0.08, 0.07, COL.eye); O(body, 0, 1.0, 1.37, 0.18, 0.17, 0.95, COL.tan); O(body, 0, 1.0, 1.85, 0.25, 0.25, 0.35, COL.dark); break;
    case 'amur_leopard': O(gest, 0, 1.13, -0.87, 0.55, 0.5, 0.55, COL.gold); for (const x of [-0.16, 0.16]) O(gest, x, 1.2, -1.17, 0.07, 0.07, 0.07, COL.eye); for (const x of [-0.36, 0.36]) for (const z of [-0.45, 0.1, 0.5]) O(body, x, 1.26, z, 0.15, 0.08, 0.18, COL.dark); O(body, 0, 0.92, 1.14, 0.16, 0.16, 0.95, COL.gold); break;
    case 'orangutan': case 'gibbon': O(gest, 0, 1.8, -0.05, 0.55, 0.55, 0.52, color); for (const x of [-0.75, 0.75]) B(gest, x, 1.05, 0, 0.18, 1.7, 0.2, color); for (const x of [-0.28, 0.28]) { B(body, x, 0.34, 0.12, 0.23, 0.68, 0.28, color); O(body, x, 0.12, -0.06, 0.35, 0.16, 0.48, COL.dark); } O(gest, 0, 1.78, -0.32, 0.37, 0.32, 0.12, COL.dark); for (const x of [-0.13, 0.13]) O(gest, x, 1.84, -0.42, 0.08, 0.08, 0.06, COL.gold); break;
    case 'red_panda': O(gest, 0, 0.95, -0.37, 0.44, 0.4, 0.4, COL.orange); O(gest, 0, 0.9, -0.6, 0.3, 0.18, 0.08, COL.gold); for (const x of [-0.22, 0.22]) { O(gest, x, 1.18, -0.38, 0.17, 0.2, 0.14, COL.dark); O(gest, x * 0.6, 0.99, -0.62, 0.07, 0.07, 0.06, COL.dark); } O(gest, 0, 0.73, 0.63, 0.22, 0.22, 0.75, COL.gold); for (const z of [0.43, 0.67, 0.88]) O(gest, 0, 0.73, z, 0.23, 0.23, 0.08, COL.orange); break;
    case 'giant_anteater': O(gest, 0, 1.03, -1.15, 0.26, 0.27, 1.45, COL.grey); O(gest, 0, 0.94, 1.12, 0.8, 0.65, 1.2, COL.dark); for (const x of [-0.52, 0.52]) B(body, x, 1.18, -0.4, 0.08, 0.35, 0.7, COL.dark); break;
    case 'american_alligator': O(gest, 0, 0.83, -1.9, 0.72, 0.25, 1.3, COL.green); O(gest, 0, 0.95, 1.9, 0.55, 0.35, 2.1, COL.green); for (const z of [-1.3, -0.75, -0.2, 0.35, 0.9, 1.45]) for (const x of [-0.32, 0.32]) B(body, x, 1.27, z, 0.24, 0.16, 0.22, COL.dark); break;
    case 'chilean_flamingo': for (const x of [-0.16, 0.16]) B(body, x, 0.42, 0, 0.055, 0.85, 0.06, COL.pink); B(gest, 0, 1.75, -0.27, 0.12, 1.25, 0.12, COL.pink); O(gest, 0, 2.32, -0.34, 0.24, 0.22, 0.26, COL.pink); O(gest, 0, 2.32, -0.58, 0.25, 0.16, 0.42, COL.dark); break;
    case 'aldabra_tortoise': O(gest, 0, 1.26, 0, 1.34, 0.86, 1.72, COL.shell); O(gest, 0, 0.78, -0.95, 0.35, 0.3, 0.52, COL.grey); for (const x of [-0.35, 0.35]) B(gest, x, 1.68, 0, 0.45, 0.055, 0.65, COL.dark); break;
  }
  const root = new THREE.Group(), bm = body.build({ shadow: false }), gm = gest.build({ shadow: false }), gp = new THREE.Group(); root.add(bm); gp.add(gm); root.add(gp);
  return { id, root, gest: gp };
}
