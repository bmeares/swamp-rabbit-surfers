// Live test of the vehicles in the real page (headless Chromium, software GL): traffic + parked cars + signals draw, no console errors, a Greenlink bus is solid to the rider,
// E beside a stopped bus boards, the rider is carried (camera follows), E gets off at the stop, the Bike Taxi phone -> call -> F boards -> ride -> fare.
// usage: node tools/test_traffic.mjs [base url] [shots dir]   (a static server over a build dir, e.g. `npx vite build --outDir /tmp/b && (cd /tmp/b && python3 -m http.server 5472)`)
import { launch } from './cdp_lib.mjs';
const base = process.argv[2] || 'http://127.0.0.1:5472/index.html', shots = process.argv[3] || '';
const url = base + (base.includes('?') ? '&' : '?') + 'notitle&at=140,-500,0&hour=17&pr=0.35&aa=0&shadows=0&mode=walk&radius=420';
const b = await launch(url, { size: '1100,620' });
const fails = []; let n = 0;
const ok = (c, m) => { n++; if (!c) { fails.push(m); console.log('FAIL', m); } else console.log('ok  ', m); };
const until = async (expr, ms = 90000, step = 300) => { const t = Date.now(); while (Date.now() - t < ms) { if (await b.ev(expr)) return true; await b.sleep(step); } return false; };
const shot = async (name) => { if (shots) await b.shot(`${shots}/${name}.png`); };
for (let i = 0; i < 400; i++) { if (await b.ev('!!(window.__srs&&window.__srs.ready&&window.__srs.traffic&&window.__srs.traffic.ready)')) break; await b.sleep(1000); }
if (!await b.ev('!!(window.__srs&&window.__srs.ready&&window.__srs.traffic&&window.__srs.traffic.ready)')) { console.log('page never became ready', b.logs.slice(0, 5)); process.exit(2); }
await b.ev(`(() => { const s = window.__srs; window.S = s; window.T = s.traffic; window.__ev = []; for (const n of ['srs:toast','srs:prompt']) addEventListener(n, e => window.__ev.push([n, e.detail]));
  window.edge = c => T.input.edges.add(c); window.tp = (x, z, h) => { s.player.place(x, z, h || 0); s.fcam.snap(); }; })()`);
await b.sleep(3000);
const st = await b.ev('JSON.stringify(T.status())'); console.log(st);
const S0 = JSON.parse(st);
ok(S0.cars >= 15, `traffic running: ${S0.cars} cars`);
ok(S0.parked && S0.parked.drawn > 40, `parked cars drawn: ${S0.parked && S0.parked.drawn}`);
ok(await b.ev('T.signalList.length >= 8 && T.signalsView.masts.count > 20'), 'Main St signals built (' + await b.ev('T.signalList.length') + ' junctions, ' + await b.ev('T.signalsView.masts.count') + ' masts)');
ok(await b.ev('window.__srs.world.noPcars === true'), 'tile builder parked cars replaced by traffic/parked.js');
await shot('01_main_street');
// ---- solid buses / cars: a moving car within reach becomes an obstacle box ----
ok(await b.ev('(() => { const p = S.player; p.obst.begin(); T.update(0.016); return p.obst.n > 0; })()'), 'cars / parked cars near the rider are collision boxes');
// ---- bus boarding ----
const info = JSON.parse(await b.ev(`JSON.stringify((() => { const st = T.transit.stops.filter(s => s.kind === 'bus' && Math.hypot(s.x - 140, s.z + 495) < 500).sort((a, b) => Math.hypot(a.x - 140, a.z + 495) - Math.hypot(b.x - 140, b.z + 495))[0]; return st ? { x: st.x, z: st.z, si: st.si, route: st.route, fx: st.fx, fz: st.fz } : null; })())`));
ok(!!info, 'found a bus stop near downtown: route ' + (info && info.route));
await b.ev(`(() => { const st = T.transit.stops.find(s => s.route === ${JSON.stringify(info.route)} && s.si === ${info.si}); const v = st.v; v.s = Math.max(1, v.stops[${info.si}].s - 22); v.next = ${info.si}; v.pause = 0; v.v = 8; window.BV = v; window.ST = st;
  const h = Math.atan2(st.fx, -st.fz); tp(st.x, st.z, h); })()`);
await b.sleep(800);
await b.ev(`edge('KeyE')`);
ok(await until(`window.__ev.some(e => e[0] === 'srs:toast' && /Greenlink/.test(e[1].text) && /stop/.test(e[1].text))`, 20000), 'E at a stop with no bus: the stop info + ETA toast');
ok(await until(`T.transit.vehicleAt(S.player.pos.x, S.player.pos.z) === BV`, 300000, 250), 'the bus arrives and stands beside the rider');
await shot('02_bus_at_stop');
ok(await b.ev(`(() => { const e = window.__ev.filter(x => x[0] === 'srs:prompt'); return e.length && /Board/.test(e[e.length - 1][1].text); })()`), 'prompt: Board Greenlink');
await b.ev(`edge('KeyE')`);
ok(await until(`T.ride && T.ride.kind === 'bus'`, 10000), 'E boards the stopped bus');
ok(await b.ev('S.player.parked === true && S.player.group.visible === false'), 'rider parked and hidden aboard');
await b.sleep(400);
ok(await until(`BV.pause <= 0 && BV.v > 2`, 240000), 'the bus departs with the rider');
await b.sleep(1500);
ok(await b.ev(`Math.hypot(S.player.pos.x - BV.x, S.player.pos.z - BV.z) < 1.0`), 'the rider is carried with the bus: ' + await b.ev(`Math.hypot(S.player.pos.x - BV.x, S.player.pos.z - BV.z).toFixed(2)`) + ' m from its centre');
ok(await b.ev(`Math.hypot(S.camera.position.x - BV.x, S.camera.position.z - BV.z) > 5`), 'camera follows from behind the bus');
await shot('03_riding_bus');
await b.ev(`edge('KeyE')`);
ok(await until(`T.transit.alightNext === true`, 5000), 'E while moving: get off at the next stop');
ok(await until(`!T.ride`, 600000, 500), 'the rider is put off when the bus stands at the next stop');
ok(await b.ev(`S.player.parked === false && S.player.group.visible === true && !BV.dist(S.player.pos.x, S.player.pos.z) === false && BV.dist(S.player.pos.x, S.player.pos.z) > 0.8`), 'off the bus, on foot, clear of its footprint (' + await b.ev(`BV.dist(S.player.pos.x, S.player.pos.z).toFixed(1)`) + ' m)');
await shot('04_off_bus');
// ---- Bike Taxi ----
await b.ev(`tp(140, -495, 0); S.save = S.ui.save; window.B0 = S.ui.save.bucks();`);
await b.sleep(500);
await b.ev(`edge('KeyC')`);
ok(await until(`T.phone.open && document.querySelectorAll('#tx-phone button').length >= 3`, 8000), 'C opens the Bike Taxi phone with destinations');
await shot('05_phone');
await b.ev(`document.querySelectorAll('#tx-phone button')[1].click()`);
ok(await until(`T.taxi.job && T.taxi.job.state === 'dispatch'`, 5000), 'tapping a destination dispatches a cab');
ok(await b.ev(`T.taxi.job.cab.line.len <= 231`), 'cab starts no more than 230 m away');
await b.ev(`(() => { const c = T.taxi.job.cab; c.s = Math.max(c.s, c.line.len - 12); })()`);
ok(await until(`T.taxi.job && T.taxi.job.state === 'wait'`, 30000), 'the cab arrives and waits');
await shot('06_taxi_waiting');
await b.ev(`edge('KeyF')`);
ok(await until(`T.taxi.riding && T.ride && T.ride.kind === 'taxi'`, 8000), 'F boards the waiting cab');
await b.sleep(1500);
ok(await b.ev(`Math.hypot(S.player.pos.x - T.taxi.job.cab.x, S.player.pos.z - T.taxi.job.cab.z) < 2.5`), 'the passenger sits on the cab bench');
await shot('07_riding_taxi');
await b.ev(`(() => { const c = T.taxi.job.cab; c.s = Math.max(c.s, c.line.len - 8); })()`);
ok(await until(`!T.taxi.job && !T.ride`, 60000), 'the ride ends at the destination');
ok(await b.ev(`S.ui.save.bucks() < B0 || B0 < 20`), 'the fare was charged: ' + await b.ev(`B0 + ' -> ' + S.ui.save.bucks()`));
ok(await b.ev(`S.player.parked === false && S.player.group.visible === true`), 'rider back on foot');
await shot('08_after_taxi');
// ---- festival: Bennett's rule, no cars (moving or parked), buses or trolley on the closed street ----
await b.ev(`tp(140, -495, 0); window.__ev.length = 0; addEventListener('srs:closures', e => window.__cl = e.detail)`);
await b.ev(`T.closures.setForced(['fall_for_greenville'])`);
ok(await b.ev(`window.__cl && window.__cl.closed.includes('fall_for_greenville')`), 'festival on: srs:closures announced ' + await b.ev(`JSON.stringify(window.__cl)`));
ok(await until(`T.sim.cars.every(c => !T.closures.contains(c.x, c.z))`, 300000, 500), 'festival: every moving car has left the closed street');
const inside = () => b.ev(`(() => { let cars = 0, parked = 0, buses = 0; for (const c of T.sim.cars) if (T.closures.contains(c.x, c.z)) cars++; for (const rec of T.parked.tiles.values()) for (const c of rec.cars) if (T.closures.contains(c.x, c.z) && !c.cl) parked++; for (const v of T.transit.vehicles) if (!v.suspended && T.closures.contains(v.x, v.z)) buses++; return JSON.stringify({ cars, parked, buses }); })()`);
let worst = { cars: 0, parked: 0, buses: 0 };
for (let i = 0; i < 24; i++) { const r = JSON.parse(await inside()); for (const k in r) worst[k] = Math.max(worst[k], r[k]); await b.sleep(1000); }
ok(worst.cars === 0 && worst.parked === 0 && worst.buses === 0, 'festival: zero moving / parked / bus / trolley vehicles inside the closure over 24 s of samples ' + JSON.stringify(worst));
ok(await b.ev(`T.transit.stops.some(s => s.detour)`), 'festival: bus stops inside show detour');
await shot('09_festival_main_st');
await b.ev(`T.closures.setForced([])`);
ok(await until(`T.transit.vehicles.every(v => !v.suspended && !v.restricted) && T.transit.stops.every(s => !s.detour)`, 10000), 'festival over: service back on its full routes');
const errs = b.logs.filter(l => !/favicon|GPU stall|Deprecat/i.test(l));
ok(errs.length === 0, 'no console errors' + (errs.length ? ': ' + errs.slice(0, 2).join(' | ').slice(0, 400) : ''));
console.log(`${n - fails.length}/${n} passed`); await b.close(); process.exit(fails.length ? 1 : 0);
