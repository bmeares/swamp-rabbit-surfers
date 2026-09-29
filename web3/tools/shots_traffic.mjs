// Close-up screenshots of the vehicles in the real page (headless Chromium, software GL): a Main St signal junction from the approach, a bus at its stop, a Bike Taxi, the angled bays.
// usage: node tools/shots_traffic.mjs <build url> <out dir> [pixel ratio]
import { launch } from './cdp_lib.mjs';
const base = process.argv[2] || 'http://127.0.0.1:5472/index.html', out = process.argv[3] || '.', pr = process.argv[4] || '1';
const b = await launch(`${base}?notitle&at=140,-500,0&hour=13&pr=${pr}&aa=1&shadows=0&mode=walk&radius=420&nointeract=1`, { size: '1280,720' });
for (let i = 0; i < 400; i++) { if (await b.ev('!!(window.__srs&&window.__srs.ready&&window.__srs.traffic&&window.__srs.traffic.ready)')) break; await b.sleep(1000); }
await b.ev(`(() => { const s = window.__srs; window.S = s; window.T = s.traffic; window.tp = (x, z, h) => { s.player.place(x, z, h); s.fcam.snap(); }; window.look = (yaw, pitch) => { s.setCam(yaw, pitch); }; })()`);
const shot = async (n) => { await b.sleep(2500); await b.shot(`${out}/${n}.png`); console.log('shot', n); };
// 1. signalised junction: stand 22 m before it on a Main St arm
const sj = JSON.parse(await b.ev(`JSON.stringify((() => { const l = T.signalList.filter(s => Math.hypot(s.x - 140, s.z + 495) < 700).sort((a, c) => Math.hypot(a.x - 140, a.z + 495) - Math.hypot(c.x - 140, c.z + 495)); const j = l[0]; const a = j.arms.find(a => a.main) || j.arms[0]; return { x: a.x, z: a.z, fx: a.fx, fz: a.fz, jx: j.x, jz: j.z }; })())`));
const h = Math.atan2(sj.fx, -sj.fz);
await b.ev(`tp(${sj.x - sj.fx * 24}, ${sj.z - sj.fz * 24}, ${h}); look(${h}, 0.18)`);
await shot('sig_approach');
await b.ev(`tp(${sj.x - sj.fx * 4 + sj.fz * 3}, ${sj.z - sj.fz * 4 - sj.fx * 3}, ${h}); look(${h + 0.6}, 0.35)`);
await shot('sig_close');
// 2. bus at a stop
const st = JSON.parse(await b.ev(`JSON.stringify((() => { const s = T.transit.stops.filter(s => s.kind === 'bus').sort((a, c) => Math.hypot(a.x - 140, a.z + 495) - Math.hypot(c.x - 140, c.z + 495))[0]; return { x: s.x, z: s.z, fx: s.fx, fz: s.fz, route: s.route, si: s.si }; })())`));
await b.ev(`(() => { const s = T.transit.stops.find(s => s.route === ${JSON.stringify(st.route)} && s.si === ${st.si}); const v = s.v; window.BV = v; v.s = v.stops[${st.si}].s - 18; v.next = ${st.si}; v.pause = 0; v.v = 6; const hd = Math.atan2(s.fx, -s.fz); tp(s.x + s.fx * 2, s.z + s.fz * 2, hd + 1.4); look(hd + 1.4 - 0.5, 0.12); })()`);
await b.ev(`(() => { const t0 = performance.now(); })()`);
for (let i = 0; i < 300; i++) { if (await b.ev('BV.pause > 3')) break; await b.sleep(500); }
await shot('bus_at_stop');
// 3. Bike Taxi waiting for us
await b.ev(`tp(140, -495, 0)`); await b.ev(`T.phone.show(); document.querySelectorAll('#tx-phone button')[0].click()`);
await b.ev(`(() => { const c = T.taxi.job.cab; c.s = Math.max(c.s, c.line.len - 6); })()`);
for (let i = 0; i < 200; i++) { if (await b.ev(`T.taxi.job && T.taxi.job.state === 'wait'`)) break; await b.sleep(500); }
await b.ev(`(() => { const c = T.taxi.job.cab, hd = c.heading(); tp(c.x + c.fz * 3.5 - c.fx * 2, c.z - c.fx * 3.5 - c.fz * 2, hd - 1.2); look(hd - 1.2 + 0.7, 0.16); })()`);
await shot('taxi_waiting');
await b.ev(`(() => { const c = T.taxi.job.cab, hd = c.heading(); look(hd + 3.14 - 0.5, 0.3); })()`);
await shot('taxi_rear');
// 4. the angled bays from the sidewalk, looking along Main St
await b.ev(`tp(120, -470, 0.2); look(0.2 + 0.9, 0.3)`);
await shot('bays');
console.log(b.logs.slice(0, 3));
await b.close();
