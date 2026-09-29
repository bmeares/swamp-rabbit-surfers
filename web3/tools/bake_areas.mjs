// Bakes the data the special areas (src/areas/) need from the read-only Godot data: public/data/areas.json + public/data/areas_dem.bin.
//   node web3/tools/bake_areas.mjs
// Everything is in the shared game frame (x east, z south, metres from the Liberty Bridge; y = metres above ground_m 275.5), the same as the web tiles.
// DEM patches (int16 decimetres, row-major, z rows north to south) give the area code a ground height where the terrain build (hf / tiles) does not reach yet;
// `vista` is a coarse block-max DEM of the whole Godot extent for the skyline ring.
import { bakeLayout } from '../src/areas/airport_sim.js';
import fs from 'fs'; import zlib from 'zlib'; import path from 'path'; import { fileURLToPath } from 'url';
const HERE = path.dirname(fileURLToPath(import.meta.url)), ROOT = path.resolve(HERE, '../..'), D = ROOT + '/game/data', OUT = ROOT + '/web3/public/data';
const J = (f) => JSON.parse(fs.readFileSync(f, 'utf8'));
const world = J(D + '/world.json'), hmMeta = J(D + '/heightmap_4m.json'), lms = J(D + '/landmarks.json'), zooJ = J(D + '/content/zoo.json'), zooPaths = J(D + '/zoo_paths.json'), zooB = J(D + '/zoo_boundary.json');
const lm = Object.fromEntries(lms.map(l => [l.id, l]));
const raw = zlib.inflateSync(fs.readFileSync(D + '/heightmap_4m.bin'));
const W = hmMeta.width, H = hmMeta.height, X0 = hmMeta.top_left_x_m, Z0 = hmMeta.top_left_z_m, PX = hmMeta.px_m;
function f16(h) { const s = h & 0x8000 ? -1 : 1, e = (h >> 10) & 31, m = h & 1023; return e === 0 ? s * m * 2 ** -24 : e === 31 ? NaN : s * (1 + m / 1024) * 2 ** (e - 15); }
const hm = new Float32Array(W * H); for (let i = 0; i < W * H; i++) hm[i] = f16(raw.readUInt16LE(i * 2));
const dem = (x, z) => { let fx = (x - X0) / PX - 0.5, fz = (z - Z0) / PX - 0.5; fx = Math.min(W - 1.001, Math.max(0, fx)); fz = Math.min(H - 1.001, Math.max(0, fz)); const ix = fx | 0, iz = fz | 0, tx = fx - ix, tz = fz - iz, i = iz * W + ix;
  return (hm[i] * (1 - tx) + hm[i + 1] * tx) * (1 - tz) + (hm[i + W] * (1 - tx) + hm[i + W + 1] * tx) * tz; };
const chunks = [], patches = [];
function patch(id, x0, x1, z0, z1, step) {
  const w = Math.ceil((x1 - x0) / step) + 1, h = Math.ceil((z1 - z0) / step) + 1, a = new Int16Array(w * h);
  // light 3x3 smoothing keeps the raw DEM's contour terraces from showing as steps
  const g = new Float32Array(w * h); for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) g[j * w + i] = dem(x0 + i * step, z0 + j * step);
  for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) { let s = 0, n = 0; for (let dj = -1; dj <= 1; dj++) for (let di = -1; di <= 1; di++) { const ii = i + di, jj = j + dj; if (ii < 0 || jj < 0 || ii >= w || jj >= h) continue; s += g[jj * w + ii]; n++; } a[j * w + i] = Math.round(s / n * 10); }
  const buf = Buffer.from(a.buffer); patches.push({ id, x0, z0, step, w, h, off: chunks.reduce((n, c) => n + c.length, 0) }); chunks.push(buf);
}
const around = (id, x, z, rx, rz, step) => patch(id, Math.floor((x - rx) / step) * step, Math.ceil((x + rx) / step) * step, Math.floor((z - rz) / step) * step, Math.ceil((z + rz) / step) * step, step);
around('airport', 4500, -260, 760, 1000, 10);
around('zoo', 1240, -140, 260, 220, 6);
around('furman', -3570, -9150, 300, 260, 8);
around('tr_main', -3760, -13400, 400, 340, 8);
around('tr_park', -3857, -12100, 260, 200, 8);
around('paris_sp', 2945, -9192, 330, 260, 8);
around('firetower', 704, -11140, 200, 200, 6);
// coarse skyline DEM: block max over 64 m cells, whole Godot extent
const VS = 64, vw = Math.floor(W * PX / VS), vh = Math.floor(H * PX / VS), vd = new Int16Array(vw * vh), k = VS / PX;
for (let j = 0; j < vh; j++) for (let i = 0; i < vw; i++) { let m = -1e9, s = 0, n = 0; for (let dj = 0; dj < k; dj += 2) for (let di = 0; di < k; di += 2) { const v = hm[(j * k + dj) * W + i * k + di]; if (v > m) m = v; s += v; n++; } vd[j * vw + i] = Math.round((m * 0.6 + s / n * 0.4) * 10); }
const vista = { x0: X0, z0: Z0, step: VS, w: vw, h: vh, off: chunks.reduce((n, c) => n + c.length, 0) }; chunks.push(Buffer.from(vd.buffer));
fs.writeFileSync(OUT + '/areas_dem.bin', Buffer.concat(chunks));

const r1 = (n) => Math.round(n * 10) / 10, P = (p) => [r1(p[0]), r1(p[1])];
// ---- airport ----
const c0 = [lm.kgmu_downtown_airport.x, lm.kgmu_downtown_airport.z];
const rw = world.runways.map(r => ({ ref: r.ref, width: r.width, pts: r.pts.map(P) }));
const tw = world.taxiways.filter(t => t.length && Math.hypot(t[0][0] - c0[0], t[0][1] - c0[1]) < 2500).map(t => t.map(P));
const centroid = (p) => p.reduce((a, q) => [a[0] + q[0] / p.length, a[1] + q[1] / p.length], [0, 0]);
const aprons = world.aprons.map(a => a.map(P)).filter(a => Math.hypot(...[centroid(a)[0] - c0[0], centroid(a)[1] - c0[1]]) < 2500);
const hangars = world.aeroway_buildings.filter(b => b.kind === 'hangar').map(b => ({ name: b.name || '', pts: b.pts.map(P) }));
// ---- the roads / trail around Travelers Rest Main St and the Trailblazer Park depot, and the SRT there ----
const near = (pts, x, z, r) => pts.some(p => Math.hypot(p[0] - x, p[1] - z) < r);
const roadsNear = (x, z, r) => world.roads.filter(rd => near(rd.pts, x, z, r)).map(rd => ({ name: rd.name || '', cls: rd.class, pts: rd.pts.map(P) }));
const trailNear = (x, z, r) => world.trail.filter(t => near(t, x, z, r)).map(t => t.map(P));
// real businesses (restaurants.json) around Travelers Rest Main St, placed at their own points: the storefronts carry the real names
const rj = J(D + '/content/restaurants.json'), rl = Array.isArray(rj) ? rj : Object.values(rj)[0], lat0 = world.origin[0], lon0 = world.origin[1];
const shops = rl.map(r => ({ name: r.name, kind: r.kind, x: r1((r.lon - lon0) * 111320 * Math.cos(lat0 * Math.PI / 180)), z: r1(-(r.lat - lat0) * 110540) })).filter(s => Math.hypot(s.x + 3760, s.z + 13400) < 420);
const areas = {
  ground_m: hmMeta.ground_m, dem: { patches, vista },
  airport: { c: c0, runways: rw, taxiways: tw, aprons, hangars },
  zoo: { gate: [1177.4, -20.6], ring: zooB.ring.map(P), paths: zooPaths.paths.map(p => ({ name: p.name, pts: p.points.map(P) })), animals: zooJ.animals },
  tr: { shops, mainC: [-3760, -13400], main: [lm.travelers_rest_main_st.x, lm.travelers_rest_main_st.z], park: [lm.trailblazer_park.x, lm.trailblazer_park.z], depot: [lm.travelers_rest_depot.x, lm.travelers_rest_depot.z],
    roads: roadsNear(-3760, -13400, 480).concat(roadsNear(lm.trailblazer_park.x, lm.trailblazer_park.z, 260)), trail: trailNear(-3760, -13400, 520).concat(trailNear(lm.trailblazer_park.x, lm.trailblazer_park.z, 300)) },
  furman: { tower: [lm.furman_bell_tower.x, lm.furman_bell_tower.z], lake: [lm.furman_lake.x, lm.furman_lake.z], roads: roadsNear(lm.furman_bell_tower.x, lm.furman_bell_tower.z, 400) },
  paris: { park: [lm.paris_mountain_state_park.x, lm.paris_mountain_state_park.z], fire: [lm.paris_mountain_fire_tower_ruin.x, lm.paris_mountain_fire_tower_ruin.z] },
  unity: { park: [lm.unity_park.x, lm.unity_park.z], playground: [lm.unity_park_playground.x, lm.unity_park_playground.z], splash: [lm.unity_park_splash_pad.x, lm.unity_park_splash_pad.z],
    auro: { x: lm.unity_park_bridge.x, z: lm.unity_park_bridge.z, head: lm.unity_park_bridge.heading_deg, span: lm.unity_park_bridge.span_m },
    spinx: { x: lm.unity_park_bridge_west.x, z: lm.unity_park_bridge_west.z, head: lm.unity_park_bridge_west.heading_deg, span: lm.unity_park_bridge_west.span_m },
    honor: [lm.unity_park_observation_tower.x, lm.unity_park_observation_tower.z, lm.unity_park_observation_tower.heading_deg] },
};
areas.airport.layout = bakeLayout(areas);   // taxi graph, home stand, route, parked stands, terminal (src/areas/airport_sim.js)
fs.writeFileSync(OUT + '/areas.json', JSON.stringify(areas));
console.log('areas.json', (fs.statSync(OUT + '/areas.json').size / 1024).toFixed(0), 'KB; areas_dem.bin', (fs.statSync(OUT + '/areas_dem.bin').size / 1024).toFixed(0), 'KB; airport taxiways', tw.length, 'hangars', hangars.length, 'aprons', aprons.length, 'TR roads', areas.tr.roads.length);
console.log('ground samples (web y):', 'gate', dem(1177, -20).toFixed(1), 'airport', dem(4800, -300).toFixed(1), 'furman', dem(-3545, -9159).toFixed(1), 'paris', dem(2945, -9192).toFixed(1), 'fire', dem(704, -11140).toFixed(1), 'TR', dem(-3838, -13560).toFixed(1), 'liberty', dem(0, 95).toFixed(1));
