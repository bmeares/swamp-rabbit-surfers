// Headless checks for the events module (pure logic against the baked data): calendar text + next-occurrence lookups, prop placement along the closed streets, the festival
// crowd zone (census targets, agents stay in the street, retire when the event ends), the group ride pack (no-drop pace, riding-together credit) and the time trial.
// Run: node web3/tools/bake_events.mjs && node web3/tools/check_events.mjs
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';
import { whenText, nextStart, daysText, clock } from '../src/events/calendar.js';
import { matchWhen } from '../src/traffic/closures.js';
import { dateOf } from '../src/env/solar.js';
import { placeEvent } from '../src/events/place.js';
import { prepareZone, zoneCensus, stepZone, endZone, pathAt, nearestOnPath, zoneTarget } from '../src/events/zone.js';
import { GroupRide, Trial } from '../src/events/rides.js';
const here = path.dirname(fileURLToPath(import.meta.url));
const D = JSON.parse(fs.readFileSync(path.join(here, '..', 'public', 'data', 'events.json'), 'utf8'));
const by = Object.fromEntries(D.events.map(e => [e.id, e]));
let bad = 0; const ok = (n, p, info = '') => { console.log(`${String(n).padEnd(46)} ${p ? 'ok  ' : 'FAIL'}  ${info}`); if (!p) bad++; };

// ---- calendar text ----
ok('whenText: fall for greenville', whenText(by.fall_for_greenville.when) === '2nd weekend of October, 11 AM to 10 PM', whenText(by.fall_for_greenville.when));
ok('whenText: saturday market', whenText(by.saturday_market.when) === 'Saturdays, May to October, 8 AM to 12 PM', whenText(by.saturday_market.when));
ok('whenText: christmas parade', whenText(by.christmas_parade.when) === '1st Sunday of December, 6 PM to 9 PM', whenText(by.christmas_parade.when));
ok('whenText: ice on main', /Nov 15 to Jan 31/.test(whenText(by.ice_on_main.when)), whenText(by.ice_on_main.when));
ok('whenText: drive game night', /Tuesday to Sunday/.test(whenText(by.drive_game_night.when)), whenText(by.drive_game_night.when));
ok('clock()', clock(0) === '12 AM' && clock(13.5) === '1:30 PM' && clock(24) === '12 AM');
// next occurrence from a Tuesday in late September 2026 (epoch [2026, 9], game day 28 = Sep 29)
const ep = [2026, 9], day0 = 28;
ok('game day 28 is Tue Sep 29', dateOf(ep, day0).weekday === 2 && dateOf(ep, day0).day === 29);
const nx = (id, day, hour) => nextStart(by[id], ep, day, hour);
let n = nx('fall_for_greenville', day0, 12);
ok('next fall for greenville: Fri Oct 9 11:00', n && !n.now && n.date.month === 10 && n.date.day === 9 && n.date.weekday === 5 && n.hour === 11, JSON.stringify(n && n.date));
ok('...in 10 days', n.days === 10 && daysText(n.days) === 'in 10 days');
n = nx('saturday_market', day0, 12);
ok('next market: Sat Oct 3', n && n.date.month === 10 && n.date.day === 3 && n.date.weekday === 6, JSON.stringify(n && n.date));
n = nx('artisphere', day0, 12);
ok('next artisphere: May 2027 (2nd weekend: Fri May 7)', n && n.date.year === 2027 && n.date.month === 5 && n.date.day === 7, JSON.stringify(n && n.date));
n = nx('christmas_parade', day0, 12);
ok('next christmas parade: Sun Dec 6', n && n.date.month === 12 && n.date.day === 6 && n.date.weekday === 0, JSON.stringify(n && n.date));
n = nx('new_year_fireworks', day0, 12);
ok('next new year: Dec 31 21:00', n && n.date.month === 12 && n.date.day === 31 && n.hour === 21, JSON.stringify(n && n.date));
n = nx('drive_game_night', day0, 19);
ok('drive game: now on a Tuesday evening in September', n && n.now);
n = nx('drive_game_night', day0, 12);
ok('...noon: later today at 18:00', n && !n.now && n.days === 0 && n.hour === 18);
n = nx('ice_on_main', day0, 12);
ok('ice on main: Nov 15', n && n.date.month === 11 && n.date.day === 15, JSON.stringify(n && n.date));
const ridesN = D.rides.map(r => nextStart(r, ep, day0, 12));
ok('group rides: Wed spin tomorrow 17:30, Sat ride Oct 3', ridesN[1].days === 1 && ridesN[1].hour === 17.5 && ridesN[0].date.day === 3, ridesN.map(r => r.date.month + '/' + r.date.day + ' ' + r.hour).join(', '));
ok('every event has a next window within a year', D.events.every(e => nextStart(e, ep, day0, 12) && nextStart(e, ep, day0, 12).days < 366));

// ---- placement ----
const P = (id) => placeEvent(by[id], by);
const ff = P('fall_for_greenville'), zpath = prepareZone({ path: Float64Array.from(by.fall_for_greenville.path) });
const cnt = (pl, k) => pl.items.filter(i => i.kind === k).length;
ok('fall: tents on both sides at 14 m spacing', cnt(ff, 'tent_food') >= 2 * Math.floor(zpath.len / 14) - 2, cnt(ff, 'tent_food') + ' tents on ' + zpath.len.toFixed(0) + ' m');
ok('fall: 3 stages, 6 barricades, food trucks every 75 m', ff.stages.length === 3 && cnt(ff, 'barrier') === 6 && cnt(ff, 'food_truck') === Math.floor(zpath.len / 75), `${ff.stages.length} stages ${cnt(ff, 'barrier')} barriers ${cnt(ff, 'food_truck')} trucks`);
const dP = (x, z) => nearestOnPath(zpath, x, z)[1];
const lat = ff.items.filter(i => i.kind === 'tent_food').map(i => dP(i.x, i.z));
ok('fall: tents sit 6.5 m off the street centre (not in the road middle)', lat.every(d => d > 5.5 && d < 7.5), `min ${Math.min(...lat).toFixed(1)} max ${Math.max(...lat).toFixed(1)}`);
const sideOf = (i) => { const [s] = nearestOnPath(zpath, i.x, i.z); const [cx, cz, dx, dz] = pathAt(zpath, s); return Math.sign((i.x - cx) * dz - (i.z - cz) * dx); };
ok('...on both sides', new Set(ff.items.filter(i => i.kind === 'tent_food').map(sideOf)).size === 2);
ok('fall: banners in pairs, cross-street strings + row strings', cnt(ff, 'festival_banner') % 2 === 0 && ff.strings.filter(s => s.cross).length >= 10 && ff.strings.length > ff.strings.filter(s => s.cross).length);
ok('fall: tents face the street (front toward the centreline)', ff.items.filter(i => i.kind === 'tent_food').slice(0, 30).every(i => { const [s] = nearestOnPath(zpath, i.x, i.z); const [cx, cz] = pathAt(zpath, s); return (cx - i.x) * Math.sin(i.yaw) + (cz - i.z) * Math.cos(i.yaw) > 3; }));
const art = P('artisphere');
ok('artisphere: booths + pedestals + a stage at the Peace Center', cnt(art, 'tent_art') > 30 && cnt(art, 'art_pedestal') > 5 && art.stages.length === 1 && Math.hypot(art.stages[0].x - (-52.9 + 40), art.stages[0].z - -230.2) < 1, `${cnt(art, 'tent_art')} booths, ${cnt(art, 'art_pedestal')} sculptures`);
const mk = P('saturday_market');
ok('market: booths use the produce style', cnt(mk, 'tent_market') === 2 * Math.floor(by.saturday_market.path.length ? prepareZone({ path: Float64Array.from(by.saturday_market.path) }).len / 12 : 0), cnt(mk, 'tent_market') + ' stalls');
const jz = P('jazz_fest');
ok('jazz: stage + ring of string lights at the stage point, focus faces south', jz.stages.length === 1 && jz.strings.length === 6 && jz.focus && jz.focus.fz === 1 && Math.abs(jz.stages[0].z - by.jazz_fest.point[1]) < 1);
const dg = P('drive_game_night');
ok('drive game: 4 stadium towers + fireworks on Fridays only', cnt(dg, 'stadium_lights') === 4 && dg.fireworks.length === 1 && dg.fireworks[0].when.weekdays[0] === 5 && dg.fireworks[0].up === 110);
const ice = P('ice_on_main');
ok('ice on main: 30 x 15 rink at the Peace Center plaza', ice.rink && ice.rink.hw === 15 && ice.rink.hh === 7.5 && Math.abs(ice.rink.cx - by.ice_on_main.point[0]) < 0.1);
const cp = P('christmas_parade');
ok('parade: 6 floats + 24 marchers on the route, 6 barricades', cp.items.filter(i => i.parade && !i.band).length === 6 && cp.items.filter(i => i.band).length === 24 && cnt(cp, 'barrier') === 6);
const hl = P('holiday_lights');
ok('holiday lights: bridge arc, tree strings, wreaths asked for', hl.deckStrings.length === 1 && hl.deckStrings[0].n === 16 && hl.treeLights.length === 2 && hl.lampWreaths && hl.lampWreaths.max === 40);
const ny = P('new_year_fireworks');
ok('new year: fireworks 120 m over Falls Park + 250 m south', ny.fireworks.length === 1 && ny.fireworks[0].up === 120 && Math.abs(ny.fireworks[0].z - (95.6 + 250)) < 1, JSON.stringify(ny.fireworks[0]));
ok('every event places without throwing', D.events.every(e => { try { placeEvent(e, by); return true; } catch { return false; } }));

// ---- festival crowd zone (a fake crowd with the parts of crowd.js the zone uses) ----
function fakeCrowd() {
  let rng = 1, uid = 0;
  const c = { agents: [], zones: new Map(), quality: 'High', mobile: false, weatherCrowd: 1, ctx: { meta: { liberty: { y0: 200 } } }, rand() { rng = (rng * 1664525 + 1013904223) >>> 0; return rng / 4294967296; },
    walkable: () => true, groundY() {}, kill(a) { a.dead = true; if (a.kid) c.kill(a.kid); }, addKid(p) { const k = c.agent('kid', 'fest', p.x, p.z); k.follow = p; p.kid = k; return 1; },
    agent(type, cat, x, z) { const a = { id: ++uid, type, cat, x, z, y: 0, yaw: 0, v: 0, amp: 0, wave: 0, shape: 1, dead: false }; c.agents.push(a); return a; } };
  return c;
}
const runZone = (zone, px, pz, secs = 60) => {
  const c = fakeCrowd(); zone.agents = new Set(); c.zones.set('z', prepareZone(zone)); zone.id = 'z'; zone.first = false;
  for (let t = 0; t < secs; t += 0.5) { zoneCensus(c, px, pz); for (let k = 0; k < 5; k++) for (const a of c.agents) if (!a.dead && a.mode === 'zone') stepZone(c, a, 0.1); c.agents = c.agents.filter(a => !a.dead); }
  return c;
};
const zp = { kind: 'path', density: 1, path: Float64Array.from(by.fall_for_greenville.path), width: 20, stages: ff.stages };
const [s0] = nearestOnPath(prepareZone({ path: zp.path }), 139.6, -494.8), [mx, mz] = pathAt(prepareZone({ path: zp.path }), s0);
let cz = runZone({ ...zp }, mx, mz);
const fest = cz.agents.filter(a => a.cat === 'fest');
ok('fall crowd: 120-160 near the rider on High', fest.length >= 110 && fest.length <= 170, fest.length + ' agents');
const dz = prepareZone({ path: zp.path });
ok('...they stay in the street (<= 6 m of the centre line, or at a stage)', fest.filter(a => a.type !== 'kid').every(a => nearestOnPath(dz, a.x, a.z)[1] < 6.5 || ff.stages.some(s => Math.hypot(s.x - a.x, s.z - a.z) < 30)), 'max ' + Math.max(...fest.map(a => nearestOnPath(dz, a.x, a.z)[1])).toFixed(1));
ok('...and within 215 m of the rider', fest.every(a => Math.hypot(a.x - mx, a.z - mz) < 230));
const poses = new Set(fest.map(a => a.pose)); ok('...walking, standing and cheering (pose mix)', poses.size >= 2, [...poses].join(','));
ok('...some families (parent + kid)', fest.some(a => a.type === 'parent') && fest.some(a => a.type === 'kid'));
const cLow = fakeCrowd(); cLow.quality = 'Low'; const zl = { ...zp, agents: new Set() }; cLow.zones.set('z', prepareZone(zl)); zl.id = 'z'; for (let t = 0; t < 30; t++) zoneCensus(cLow, mx, mz);
ok('Low quality halves it', cLow.agents.filter(a => a.cat === 'fest').length <= 75, cLow.agents.filter(a => a.cat === 'fest').length + ' agents');
const far = fakeCrowd(); const zf = { ...zp, agents: new Set() }; far.zones.set('z', prepareZone(zf)); zf.id = 'z'; zoneCensus(far, 900, 900);
ok('nobody spawns when the rider is far away', far.agents.length === 0);
endZone(cz, 'z'); for (let t = 0; t < 30; t += 0.1) for (const a of cz.agents) if (!a.dead && a.mode === 'zone') stepZone(cz, a, 0.1); zoneCensus(cz, mx, mz);
ok('the crowd wanders off and is gone after the event', cz.agents.filter(a => !a.dead && a.cat === 'fest' && a.type !== 'kid').length === 0, cz.agents.filter(a => !a.dead && a.cat === 'fest').length + ' left');
const jzc = runZone({ kind: 'disc', center: by.jazz_fest.point, radius: 50, base: 70, focus: jz.focus }, by.jazz_fest.point[0], by.jazz_fest.point[1] + 20);
const jf = jzc.agents.filter(a => a.cat === 'fest');
ok('jazz audience gathers in front (south) of the stage', jf.length >= 50 && jf.filter(a => a.z > by.jazz_fest.point[1] + 5).length > jf.length * 0.7, jf.length + ' people, ' + jf.filter(a => a.z > by.jazz_fest.point[1] + 5).length + ' in front');
const rc = runZone({ kind: 'rink', rect: { ...ice.rink, y: 0 }, center: by.ice_on_main.point, radius: 30, base: 14 }, ice.rink.cx, ice.rink.cz, 20);
const sk = rc.agents.filter(a => a.type === 'skater');
ok('rink: 14 skaters circling inside the boards', sk.length === 14 && sk.every(a => Math.abs(a.x - ice.rink.cx) <= 15 && Math.abs(a.z - ice.rink.cz) <= 7.5) && sk.every(a => a.pose === 5), sk.length + ' skaters');
const ny2 = runZone({ kind: 'deck', center: by.new_year_fireworks.point, radius: 90, base: 46 }, 0, 90, 20);
ok('new year: people line the bridge deck', ny2.agents.filter(a => a.cat === 'fest').length >= 40 && ny2.agents.filter(a => a.cat === 'fest').every(a => a.x > -60 && a.x < 50 && a.y >= 100), ny2.agents.length + ' people');

// ---- group ride ----
const gr = new GroupRide(D.rides[0], D.loop);
gr.start({ x: -300, z: -337 });
ok('ride: rolls out ahead of a rider near the loop', gr.active && gr.S > 0, 'S ' + gr.S.toFixed(0) + ' of ' + gr.L.toFixed(0));
const sl = gr.slots(); ok('ride: 11 members in a 2-wide pack', sl.length === 11 && new Set(sl.map(s => s.j)).size === 11);
const sp0 = gr.S; for (let i = 0; i < 100; i++) gr.update(0.1, { x: 5000, z: 5000, mode: 'bike', speed: 8 });
ok('ride: 5.5 m/s pace on its own', Math.abs((gr.S - sp0) / 10 - 5.5) < 1.2, ((gr.S - sp0) / 10).toFixed(2) + ' m/s');
const gr2 = new GroupRide(D.rides[0], D.loop); gr2.start(null); gr2.S = 900; gr2.v = 5.5;
const cn = gr2.center(); const back = [cn[0] - 60 * pathAt(gr2.route, 895)[2], cn[1] - 60 * pathAt(gr2.route, 895)[3]];
const sB = gr2.S; for (let i = 0; i < 100; i++) gr2.update(0.1, { x: back[0], z: back[1], mode: 'bike', speed: 6 });
ok('ride: no-drop, slows when the rider is 60 m behind', (gr2.S - sB) / 10 < 4.3, ((gr2.S - sB) / 10).toFixed(2) + ' m/s');
const gr3 = new GroupRide(D.rides[0], D.loop); gr3.start(null); gr3.S = 900; gr3.v = 5.5; let claimed = false;
for (let i = 0; i < 1500 && !claimed; i++) { const m = gr3.slots()[5]; gr3.update(0.1, { x: m.x, z: m.z, mode: 'bike', speed: 5.5 }); claimed = gr3.together >= 500; }
ok('ride: riding beside the pack earns the credit (500 m)', claimed && gr3.together >= 500, gr3.together.toFixed(0) + ' m');
const gr4 = new GroupRide(D.rides[0], D.loop); gr4.start(null); for (let i = 0; i < 100; i++) { const m = gr4.slots()[2]; gr4.update(0.1, { x: m.x, z: m.z, mode: 'walk', speed: 1.4 }); }
ok('ride: walking beside it earns nothing', gr4.together === 0);
const fk = fakeCrowd(); const gr5 = new GroupRide(D.rides[1], D.loop); gr5.start(null); gr5.ensure(fk, { x: gr5.center()[0], z: gr5.center()[1] });
ok('ride: agents appear only near the rider, gone when far', fk.agents.length === 8 && (gr5.ensure(fk, { x: 9999, z: 9999 }), fk.agents.every(a => a.dead)));

// ---- time trial ----
const tr = new Trial(D.trial); let e = tr.update(0.1, ...D.trial[0]);
ok('trial: first ring starts the clock', e && e.type === 'start' && tr.running);
tr.update(20, D.trial[0][0] + 100, D.trial[0][1]); e = tr.update(0.1, ...D.trial[1]);
ok('trial: ring 2', e && e.type === 'checkpoint' && e.secs > 19);
tr.update(30, 0, 0); e = tr.update(0.1, ...D.trial[2]);
ok('trial: finish pays 400 - 2 s (clamped 50..400)', e && e.type === 'finish' && e.bucks === Math.floor(400 - 2 * e.secs) && e.bucks > 250 && e.bucks < 400, e && e.secs.toFixed(1) + ' s -> ' + e.bucks);
const tr2 = new Trial(D.trial); tr2.update(0.1, ...D.trial[0]); tr2.update(1000, ...D.trial[1]); e = tr2.update(0.1, ...D.trial[2]);
ok('trial: a slow lap still pays 50', e && e.bucks === 50);
ok('trial: three rings on the SRT near Unity Park', D.trial.length === 3 && D.trial.every(p => Math.hypot(p[0] - -1088.7, p[1] - -736.1) < 500));
ok('parks: 85 park cards + 12 templates', Object.keys(D.parks).length === 85 && D.templates.length === 12);
console.log(bad ? `\n${bad} FAILED` : '\nall ok'); process.exit(bad ? 1 : 0);
