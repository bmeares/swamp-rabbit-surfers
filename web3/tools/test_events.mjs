// Live test of the events module in the real page (headless Chromium, software GL): the calendar drives the events (forced here), props + festival crowd + lights appear, tents are collision
// boxes, F at a tent counts the "Tent tasting" task and pays, the Calendar page builds, park cards, the group ride pack rolls out and pays, the time trial, event end clears everything.
// usage: node tools/test_events.mjs [base url] [shots dir]   (a static server over a build dir, e.g. `npx vite build --outDir /tmp/b && (cd /tmp/b && python3 -m http.server 5591)`)
import { launch } from './cdp_lib.mjs';
const base = process.argv[2] || 'http://127.0.0.1:5591/index.html', shots = process.argv[3] || '';
const b = await launch(base + (base.includes('?') ? '&' : '?') + 'notitle&at=139,-480,0&hour=13&pr=0.35&aa=0&shadows=0&mode=walk&radius=520&nointeract=1', { size: '1100,620' });
const fails = []; const ok = (c, m) => { if (!c) { fails.push(m); console.log('FAIL', m); } else console.log('ok  ', m); };
const until = async (expr, ms = 90000, step = 300) => { const t = Date.now(); while (Date.now() - t < ms) { if (await b.ev(expr)) return true; await b.sleep(step); } return false; };
const shot = async (n) => { if (shots) await b.shot(`${shots}/${n}.png`); };
if (!await until('!!(window.__srs&&window.__srs.ready&&window.__srs.events&&window.__srs.events.ready&&window.__srs.traffic.ready)', 400000)) { console.log('page never ready', b.logs.slice(0, 5)); process.exit(2); }
await b.ev(`(() => { const s = window.__srs; window.S = s; window.E = s.events; window.__ev = []; for (const n of ['srs:toast', 'srs:festival', 'srs:events']) addEventListener(n, e => window.__ev.push([n, e.detail]));
  window.tp = (x, z, h) => { s.player.place(x, z, h || 0); s.fcam.snap(); }; window.force = (ids) => s.traffic.closures.setForced(ids); window.edge = c => s.events.input.edges.add(c); })()`);
ok(await b.ev('E.defs.length === 9 && E.rides.length === 2'), 'events.json loaded: 9 events, 2 group rides');
ok(await b.ev('E.active.length === 0'), 'an ordinary Tuesday: nothing on (' + await b.ev('S.env.dateText()') + ')');
// ---- Fall for Greenville ----
await b.ev(`force(['fall_for_greenville'])`);
ok(await until(`E.isActive('fall_for_greenville') && E.placed.has('fall_for_greenville')`, 30000), 'forcing the event starts it');
ok(await b.ev(`document.querySelector('#evcard.show h3') && document.querySelector('#evcard h3').textContent.includes('Fall for Greenville')`), 'title card: "This weekend: Fall for Greenville"');
ok(await b.ev(`!!document.querySelector('#card .evrows') && document.querySelector('#card .evrows').textContent.includes('Fall for Greenville')`), 'HUD row under the card');
await until(`S.crowd.agents.filter(a => a.cat === 'fest' && !a.dead).length > 15`, 60000);
const n0 = JSON.parse(await b.ev(`JSON.stringify({ items: E.props.stat.items, drawn: E.props.stat.drawn, fest: S.crowd.agents.filter(a => a.cat === 'fest' && !a.dead).length, zone: S.crowd.zones.has('fall_for_greenville'), kinds: Object.fromEntries(Object.entries(E.props.meshes).filter(([k, m]) => m.n).map(([k, m]) => [k, m.n])) })`));
console.log(JSON.stringify(n0));
ok(n0.items > 400 && n0.drawn > 100, `props placed and drawn (${n0.items} items, ${n0.drawn} in range)`);
ok(n0.kinds.tent_food > 10 && n0.kinds.vendor > 3 && n0.kinds.festival_banner > 2, 'tents, vendors and banners are instanced');
ok(n0.zone && n0.fest > 15, `festival crowd in the street (${n0.fest} people so far)`);
await shot('01_fall_day');
// collision boxes: stand next to a tent
const tent = JSON.parse(await b.ev(`JSON.stringify(E.placed.get('fall_for_greenville').items.find(i => i.kind === 'tent_food' && Math.hypot(i.x - 139, i.z + 480) < 250))`));
await b.ev(`tp(${tent.x + Math.sin(tent.yaw) * 4}, ${tent.z + Math.cos(tent.yaw) * 4}, 0)`); await b.sleep(1500);
ok(await b.ev(`(() => { const p = S.player; p.obst.begin(); E.props.obstacles(p.obst, p.pos.x, p.pos.z); return p.obst.n > 0; })()`), 'tents near the rider are collision boxes');
// F at a tent
await b.ev(`(() => { E.used = {}; E.save.data.progress.found = (E.save.data.progress.found || []).filter(k => !k.startsWith('event:fall')); E.sent.clear(); })()`);
const bucks0 = await b.ev('S.ui.save.bucks()');
const tents = JSON.parse(await b.ev(`JSON.stringify(E.placed.get('fall_for_greenville').items.filter(i => i.kind === 'tent_food').slice(6, 12).map(i => [i.x, i.z, i.yaw]))`));
let hits = 0;
for (const t of tents.slice(0, 3)) { await b.ev(`tp(${t[0] + Math.sin(t[2]) * 3}, ${t[1] + Math.cos(t[2]) * 3}, 0)`); await b.sleep(1200); await b.ev(`edge('KeyF')`); await b.sleep(900); await b.ev(`S.story && S.story.eat && S.story.eat.isOpen && S.story.eat.close()`); await b.sleep(300); hits++; }   // F on a festival food tent opens the vendor menu (story) and counts the tasting: close the menu again
const used = await b.ev(`Object.values(E.used).reduce((n, s) => n + s.size, 0)`);
ok(used === 3, `F at three tents counts them (${used}/3)`);
ok(await b.ev('S.ui.save.bucks()') === bucks0 + 50, 'Tent tasting pays 50 Rabbit Bucks (' + bucks0 + ' -> ' + await b.ev('S.ui.save.bucks()') + ')');
// calendar page
await b.ev(`S.ui.pause()`); await b.sleep(800);
await b.ev(`[...document.querySelectorAll('#pause .tabs button')].find(x => x.textContent === 'Calendar').click()`); await b.sleep(400);
const cal = await b.ev(`document.querySelector('#pause .evcal') ? document.querySelectorAll('#pause .evc').length + '|' + document.querySelector('#pause .evc.on .nm')?.textContent : null`);
ok(cal && +cal.split('|')[0] >= 11, 'pause > Calendar lists the events and rides (' + cal + ')');
await shot('02_calendar'); await b.ev(`S.ui.resume()`);
// ---- night ----
await b.ev(`S.setHour(21)`); await b.ev(`tp(139, -480, 0)`); await b.sleep(4000);
ok(await b.ev(`[...E.props.batches.values()].some(l => l.obj && l.obj.visible && l.obj.geometry.attributes.position.count > 300)`), 'night: string lights + lanterns are lit (' + await b.ev(`[...E.props.batches.values()].reduce((n, l) => n + (l.obj ? l.obj.geometry.attributes.position.count : 0), 0)`) + ' bulbs)');
await shot('03_fall_night'); await b.ev(`S.setHour(14)`);
// ---- end ----
console.log('LOGS', JSON.stringify(b.logs.slice(0,6)));
await b.ev(`force([])`);
ok(await until(`!E.isActive('fall_for_greenville') && !E.placed.has('fall_for_greenville') && E.props.stat.drawn === 0`, 20000), 'when the event ends the props are gone ' + await b.ev(`JSON.stringify({act: E.active.map(a => a.id || a), placed: [...E.placed.keys()], st: E.props.stat, hour: S.env.hour, forced: E.C && E.C.forced, tf: S.traffic.closures.forced, same: E.C === S.traffic.closures, state: S.ui.state, err: window.__errs})`));
await b.sleep(2500); await b.ev(`(() => { for (const a of S.crowd.agents) if (a.zone && a.zone.id) a.leaveT = 0; })()`); await b.sleep(1500);
ok(await b.ev(`S.crowd.agents.filter(a => a.cat === 'fest' && !a.dead && a.zone && a.zone.kind === 'path').length === 0 || S.crowd.zones.size === 0`), 'the festival crowd leaves');
// ---- events with a stage: jazz ----
await b.ev(`force(['jazz_fest']); S.setHour(20.4)`); await until(`E.placed.has('jazz_fest')`, 20000);
const jz = JSON.parse(await b.ev(`JSON.stringify(E.placed.get('jazz_fest').stages[0])`));
await b.ev(`tp(${jz.x + jz.fx * 20}, ${jz.z + jz.fz * 20}, 0)`); await b.sleep(4500);
ok(await b.ev(`E.props.meshes.performer && E.props.meshes.performer.n === 3`), 'three performers on the jazz stage');
ok(await b.ev(`S.crowd.agents.filter(a => a.cat === 'fest' && !a.dead).length > 25`), 'jazz audience: ' + await b.ev(`S.crowd.agents.filter(a => a.cat === 'fest' && !a.dead).length`) + ' people');
ok(await b.ev(`window.__ev.some(e => e[0] === 'srs:events' && e[1].stages.length > 0)`), 'srs:events announces the stage for the audio phase');
await shot('04_jazz');
await b.ev(`force(['none'])`); await b.ev(`force([])`);
// ---- fireworks (Friday drive game forced) ----
await b.ev(`force(['drive_game_night']); S.setHour(21.8)`); await until(`E.placed.has('drive_game_night')`, 20000);
const dg = JSON.parse(await b.ev(`JSON.stringify(E.byId.drive_game_night.point)`)); await b.ev(`tp(${dg[0] + 60}, ${dg[1] + 40}, 0)`);
ok(await until(`E.stat.bursts >= 2`, 40000), 'fireworks burst over Fluor Field (' + await b.ev('E.stat.bursts') + ' so far)');
ok(await b.ev(`E.fw.count > 100`) || await until(`E.fw.count > 100`, 8000), 'burst particles alive (' + await b.ev('E.fw.count') + ')');
await shot('05_fireworks'); await b.ev(`force([])`);
// ---- parks ----
await b.ev(`E.card.t = 0; E.card.el.classList.remove('show'); tp(20, 60, 0)`); await b.sleep(2500); await b.ev(`tp(0, 100, 0)`); await until(`document.querySelector('#evcard.show')`, 20000);
const pk = await b.ev(`document.querySelector('#evcard.show') ? document.querySelector('#evcard h3').textContent + '|' + document.querySelector('#evcard p').textContent.slice(0, 50) : null`);
ok(pk && /Falls Park/.test(pk), 'entering Falls Park shows its card: ' + pk);
// ---- group ride ----
await b.ev(`S.player.setMode('bike'); E.forceRide('saturday_group_ride'); tp(-300, -337, 4.4)`);
ok(await until(`E.pack && E.pack.active`, 10000), 'the Saturday group ride starts (forced)');
await b.ev(`(() => { const q = E.pack.slots()[3]; tp(q.x - q.dx * 25, q.z - q.dz * 25, Math.atan2(q.dx, -q.dz)); })()`);
await until(`E.pack.agents.length === 11`, 60000);
ok(await b.ev(`E.pack.agents.length === 11`), 'eleven riders roll out as crowd agents (' + await b.ev(`E.pack.agents.length`) + ')');
const bk0 = await b.ev('S.ui.save.bucks()');
await b.ev(`E.pack.update(0.1, { x: E.pack.slots()[3].x, z: E.pack.slots()[3].z, mode: 'bike', speed: 6 }); E.pack.together = E.pack.def.meters`);   // the credit itself is checked headless (check_events); here: the claim pays through the save
ok(await until(`E.pack.claimed`, 60000) && await b.ev('S.ui.save.bucks()') === bk0 + 60, 'the ride bonus pays 60 Rabbit Bucks (' + bk0 + ' -> ' + await b.ev('S.ui.save.bucks()') + ')');
await shot('06_group_ride');
// ---- time trial ----
const tr = JSON.parse(await b.ev(`JSON.stringify(E.data.trial)`)); await b.ev(`E.forceRide('none')`);
await b.ev(`tp(${tr[0][0]}, ${tr[0][1]}, 0)`); await b.sleep(1500);
ok(await b.ev(`E.trial.running`), 'the first ring starts the time trial');
await b.ev(`tp(${tr[1][0]}, ${tr[1][1]}, 0)`); await b.sleep(1200); await b.ev(`tp(${tr[2][0]}, ${tr[2][1]}, 0)`); await b.sleep(1200);
ok(await b.ev(`!E.trial.running && E.trial.best != null`), 'the third ring finishes it (' + (await b.ev(`E.trial.best`))?.toFixed(1) + ' s)');
ok(await b.ev(`E.mapMarkers().some(m => m.id === 'ev:trial')`), 'map markers include the trial ring');
const errs = b.logs.filter(l => /EXC|Error/i.test(l) && !/WebGL|swiftshader|GPU/i.test(l)); ok(errs.length === 0, 'no page errors ' + JSON.stringify(errs.slice(0, 3)));
console.log(fails.length ? `\n${fails.length} FAILED` : '\nall ok'); await b.close(); process.exit(fails.length ? 1 : 0);
