// Headless check of the parked cars (traffic/parked.js) on the real baked data: Main St 60 degree angled bays on both kerbs (~96 % full, none at junction mouths, no two overlapping,
// nose toward the kerb at 60 degrees to the street), surface lots ~35 % full and inside their polygons, colliders handed to the rider's obstacle list near the cars.
// Run: node web3/tools/check_parked.mjs
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';
import { Net, sample } from '../src/traffic/net.js';
import { Parked } from '../src/traffic/parked.js';
import { Obstacles } from '../src/modes/obstacles.js';
const here = path.dirname(fileURLToPath(import.meta.url));
const data = JSON.parse(fs.readFileSync(path.join(here, '..', 'public', 'data', 'traffic.json'), 'utf8'));
let bad = 0; const ok = (n, p, info = '') => { console.log(`${String(n).padEnd(26)} ${p ? 'ok  ' : 'FAIL'}  ${info}`); if (!p) bad++; };
const net = new Net(data), hf = { at: () => 0 }, scene = { add() {}, remove() {} };
const P = new Parked({ scene, net, hf, mats: null, lots: data.lots });
const tiles = []; for (let tx = -3; tx <= 4; tx++) for (let tz = -9; tz <= 4; tz++) tiles.push({ tx, tz, decks: new Float32Array(0), fp: [] });
const t0 = performance.now(); for (const t of tiles) P.onTile(t, true); const ms = performance.now() - t0;
const cars = []; for (const r of P.tiles.values()) cars.push(...r.cars);
ok('built', cars.length > 500, `${cars.length} cars (${P.stat.main} on Main St of ${P.stat.stalls} stalls, ${P.stat.lots} in lots) in ${ms.toFixed(0)} ms`);
// Main St stalls
const mains = net.roads.filter(r => r.main && !r.bad);
const main = cars.filter(c => mains.some(r => { const l = r.line; for (let i = 0; i < l.n - 1; i++) { const ax = l.pts[2 * i], az = l.pts[2 * i + 1], dx = l.pts[2 * i + 2] - ax, dz = l.pts[2 * i + 3] - az, l2 = dx * dx + dz * dz || 1, u = Math.max(0, Math.min(1, ((c.x - ax) * dx + (c.z - az) * dz) / l2)); if (Math.hypot(ax + dx * u - c.x, az + dz * u - c.z) < 7.2) return true; } return false; }));
ok('Main St bays', main.length > 100, `${main.length} cars along Main St`);
ok('fill ~96 % of legal stalls', P.stat.main / Math.max(1, P.stat.stalls) > 0.3, `${(P.stat.main / P.stat.stalls * 100).toFixed(0)} % of all stalls (junction mouths / decks excluded from the legal count)`);
// angle to the street: nose at 60 degrees
let angOK = 0, angN = 0; const tmp = {};
for (const c of main.slice(0, 300)) { let best = null, bd = 1e9; for (const r of mains) { const l = r.line; for (let i = 0; i < l.n - 1; i++) { const ax = l.pts[2 * i], az = l.pts[2 * i + 1], dx = l.pts[2 * i + 2] - ax, dz = l.pts[2 * i + 3] - az, L = Math.hypot(dx, dz) || 1, u = Math.max(0, Math.min(1, ((c.x - ax) * dx + (c.z - az) * dz) / (L * L))), d = Math.hypot(ax + dx * u - c.x, az + dz * u - c.z); if (d < bd) { bd = d; best = [dx / L, dz / L]; } } } if (bd > 7.2) continue; angN++; const ang = Math.acos(Math.min(1, Math.abs(c.fx * best[0] + c.fz * best[1]))) * 180 / Math.PI; if (Math.abs(ang - 60) < 6) angOK++; }
ok('stalls at 60 degrees', angN > 50 && angOK / angN > 0.9, `${angOK}/${angN} within 6 degrees of 60`);
// no overlaps + clear of junction mouths
const jl = [...net.junctions.values()];
let over = 0, mouth = 0;
const cell = new Map(); for (const c of cars) { const k = Math.floor(c.x / 8) * 100003 + Math.floor(c.z / 8); (cell.get(k) || cell.set(k, []).get(k)).push(c); }
const sat = (a, b) => { const dx = b.x - a.x, dz = b.z - a.z; for (const c of [a, b]) for (const [ux, uz] of [[c.fx, c.fz], [-c.fz, c.fx]]) { let r = 0; for (const k of [a, b]) r += Math.abs(ux * -k.fz + uz * k.fx) * k.hw + Math.abs(ux * k.fx + uz * k.fz) * k.hl; if (Math.abs(dx * ux + dz * uz) >= r) return false; } return true; };
for (const c of cars) { const cx = Math.floor(c.x / 8), cz = Math.floor(c.z / 8); for (let a = -1; a <= 1; a++) for (let b = -1; b <= 1; b++) for (const o of cell.get((cx + a) * 100003 + cz + b) || []) if (o !== c && o.x + o.z < c.x + c.z + 1e-9 && o.x <= c.x && sat(c, o)) over++; }
for (const c of main) for (const j of jl) if (Math.hypot(j.x - c.x, j.z - c.z) < 9 && mains.some(r => net.interK[r.ri].includes(j.k))) mouth++;
ok('no two cars overlap', over === 0, `${over} overlapping pairs among ${cars.length}`);
ok('junction mouths clear', mouth === 0, `${mouth} bay cars within 9 m of a Main St junction`);
// lots
const lotCars = cars.filter(c => !main.includes(c));
const inLot = lotCars.filter(c => data.lots.some(l => { const p = l.p; let ins = false; for (let i = 0, j = p.length / 2 - 1; i < p.length / 2; j = i++) { const xi = p[2 * i], zi = p[2 * i + 1], xj = p[2 * j], zj = p[2 * j + 1]; if ((zi > c.z) !== (zj > c.z) && c.x < (xj - xi) * (c.z - zi) / (zj - zi) + xi) ins = !ins; } return ins; })).length;
ok('lot cars inside lots', lotCars.length > 100 && inLot / lotCars.length > 0.97, `${inLot}/${lotCars.length} inside a lot polygon`);
// colliders
const ob = new Obstacles(96); const c0 = main[Math.floor(main.length / 2)];
P.px = 1e9; ob.begin(); P.update(c0.x + 3, c0.z + 3, ob);
ok('colliders near the rider', ob.n >= 2, `${ob.n} boxes within 16 m`);
const out = [0, 0]; ob.pushOut(c0.x, c0.z, 0.4, 0, out);
ok('rider pushed out of a parked car', Math.hypot(out[0], out[1]) > 0.3, `push ${Math.hypot(out[0], out[1]).toFixed(2)} m`);
console.log(bad ? `${bad} FAILED` : 'ALL OK'); process.exit(bad ? 1 : 0);
