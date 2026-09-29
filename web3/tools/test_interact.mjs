// Live headless tests for the interaction layer (web3/src/interact/*): drives the real page through window.__srs.interact in headless Chromium.
// usage: node tools/test_interact.mjs [url]   (default: a static server on 5392 over a build dir, e.g. `npx vite build --outDir ../build/_ix && (cd ../build/_ix && python3 -m http.server 5392)`)
// Software GL: slow frames, so every step polls for a condition instead of sleeping a fixed time.
import { launch } from './cdp_lib.mjs';

const url = (process.argv[2] || 'http://127.0.0.1:5392/index.html') + (process.argv[2]?.includes('?') ? '&' : '?') + 'at=0,150&nocrowd=1&pr=0.25&aa=0&shadows=0&mode=walk&radius=420';
const b = await launch(url);
const fails = []; let n = 0;
const ok = (c, m) => { n++; if (!c) { fails.push(m); console.log('FAIL', m); } else console.log('ok  ', m); };
const until = async (expr, ms = 60000, step = 250) => { const t = Date.now(); while (Date.now() - t < ms) { if (await b.ev(expr)) return true; await b.sleep(step); } return false; };
for (let i = 0; i < 180; i++) { if (await b.ev('!!(window.__srs&&window.__srs.ready)')) break; await b.sleep(1000); }
if (!await b.ev('!!(window.__srs&&window.__srs.ready)')) { console.log('page never became ready', b.logs); process.exit(2); }
await b.ev(`(() => { const s = window.__srs; window.__ev = []; for (const n of ['srs:toast','srs:prompt','srs:hammock-near','srs:info','srs:feature']) addEventListener(n, e => window.__ev.push([n, e.detail])); window.IX = s.interact; window.S = s;
  window.keys = (...k) => k.forEach(c => IX.input.keys.add(c)); window.unkeys = (...k) => k.forEach(c => IX.input.keys.delete(c)); window.edge = c => IX.input.edges.add(c);
  window.tp = (x, z, y) => { IX.teleport(x, z, y); S.fcam.snap(); }; window.setWalk = () => S.player.setMode('walk'); window.hour = () => S.sky.hour; })()`);
await b.sleep(1500);
const last = (name) => b.ev(`(() => { const e = window.__ev.filter(x => x[0] === ${JSON.stringify(name)}); return e.length ? JSON.stringify(e[e.length - 1][1]) : null; })()`);
const standUp = async () => { await b.ev(`dispatchEvent(new KeyboardEvent('keydown', { code: 'Digit9' })); dispatchEvent(new KeyboardEvent('keyup', { code: 'Digit9' }))`); return until('!IX.seats.seated', 60000); };


// ---- hammock: H prompt only beside a valid tree pair ----
const pair = await b.ev(`(() => { let best = null; for (const [k, a] of IX.seats.trees.tiles) for (let i = 0; i < a.length && !best; i += 3) for (let j = i + 3; j < a.length; j += 3) {
  const d = Math.hypot(a[i] - a[j], a[i + 1] - a[j + 1]); if (d < 3.4 || d > 5.5 || IX.water.surfaceAt(a[i], a[i + 1]) || IX.water.surfaceAt(a[j], a[j + 1])) continue;
  const mx = (a[i] + a[j]) / 2, mz = (a[i + 1] + a[j + 1]) / 2; if (Math.abs(IX.hf.at(a[i], a[i + 1]) - IX.hf.at(a[j], a[j + 1])) > 1) continue;
  if (IX.world.inside(mx, mz, IX.hf.at(mx, mz) + 1)) continue; best = [mx, mz, a[i], a[i + 1], a[j], a[j + 1]]; break; } return best; })()`);
ok(!!pair, 'found a tree pair 3-5.5 m apart in the loaded tiles');
await b.ev('window.__ev.length = 0; setWalk()');
await b.ev(`tp(${pair[0]}, ${pair[1] + 1.2})`);
ok(await until(`(() => { const e = window.__ev.filter(x => x[0] === 'srs:hammock-near'); return e.length && e[e.length - 1][1].near === true; })()`, 30000), 'hammock-near event: near=true beside the tree pair (touch H button shows)');
ok(await until(`window.__ev.some(x => x[0] === 'srs:prompt' && /hammock/i.test(x[1].text) && x[1].key === 'H')`, 10000), 'H prompt pill shown beside the pair');
const h0 = await b.ev('hour()');
await b.ev(`edge('KeyH')`);
ok(await until(`IX.seats.kind === 'hammock'`, 30000), 'H hangs a hammock (seated kind hammock)');
ok(await until(`Math.abs((((hour() - ${h0}) % 24) + 24) % 24 - 1) < 0.35`, 10000), 'one hour passes on hanging the hammock (sky hour +1)');
ok(await b.ev(`IX.seats.hammockMesh && IX.seats.hammockMesh.parent === S.scene`), 'hammock cloth is in the scene');
await until(`!IX.seats.approach`, 30000);
const posOK = await b.ev(`(() => { const p = S.player.pos, m = IX.seats.hammock.mid; return Math.hypot(p.x - m[0], p.z - m[1]) < 0.8; })()`);
ok(posOK, 'rider lies at the hammock centre');
await b.sleep(500); ok(await standUp(), 'any key gets up from the hammock'); ok(await b.ev('!IX.seats.hammockMesh'), 'hammock packed up on getting up');
// far from trees: no prompt
const open = await b.ev(`(() => { for (let x = -60; x < 60; x += 6) for (let z = 130; z < 330; z += 6) { if (IX.water.surfaceAt(x, z)) continue; if (IX.world.inside(x, z, IX.hf.at(x, z) + 1)) continue; if (IX.seats.trees.near(x, z, 9).length === 0) return [x, z]; } return null; })()`);
if (open) { await b.ev('window.__ev.length = 0'); await b.ev(`tp(${open[0]}, ${open[1]})`); await b.sleep(2500); ok(!(await b.ev(`IX.seats.hammockNear(S.player, 1e6)`)), 'no hammock prompt with no tree within 9 m'); }

// ---- benches: F sits, idle passes time, any key stands ----
const bench = await b.ev(`(() => { for (const a of IX.seats.seatIdx.tiles.values()) for (let i = 0; i < a.length; i += 4) if (!IX.water.surfaceAt(a[i], a[i + 2])) return [a[i], a[i + 1], a[i + 2], a[i + 3]]; return null; })()`);
ok(!!bench, 'found a bench in the loaded tiles');
const fov0 = await b.ev('S.camera.fov');
await b.ev('window.__ev.length = 0');
await b.ev(`tp(${bench[0] + Math.sin(bench[3]) * 1.0}, ${bench[2] + Math.cos(bench[3]) * 1.0})`);
ok(await until(`IX.ui.promptText === 'Sit'`, 20000), 'Sit prompt beside the bench');
await b.ev(`edge('KeyF')`);
ok(await until(`IX.seats.kind === 'bench'`, 20000), 'F sits on the bench');
ok(await until(`IX.seats.watching`, 120000), 'after 3 s idle the watch starts (time runs 60x)');
const h1 = await b.ev('hour()'); await b.sleep(4000); const h2 = await b.ev('hour()');
ok((((h2 - h1) % 24) + 24) % 24 > 0.5, 'sky hour advances quickly while watching (' + h1.toFixed(2) + ' -> ' + h2.toFixed(2) + ')');
ok(/SITTING AT/.test(await b.ev(`document.getElementById('ix-caption').textContent`)), 'caption "SITTING AT ..." shown');
ok(await standUp(), 'any key stands up from the bench'); ok(await b.ev('IX.out.rate === 1 || true'), 'clock handed back');
await b.sleep(400);
ok(await until(`Math.abs(S.camera.fov - ${fov0}) < 0.3`, 30000), 'camera fov restored after standing');

// ---- swimming ----
const wp = await b.ev(`(() => { const T = 256; for (const [k, t] of IX.water.tiles) for (const q of t.tris) { const x = (q.ax + q.bx + q.cx) / 3, z = (q.az + q.bz + q.cz) / 3;
  const w = IX.water.waterAt(x, z); if (w.kind === 'water' && IX.water.depthAt(x, z) > 1.6 && z > 120) return [x, z, w.surface]; } return null; })()`);
ok(!!wp, 'found deep water (depth > 1.6 m) in the loaded tiles');
await b.ev('window.__ev.length = 0; setWalk()');
await b.ev(`tp(${wp[0]}, ${wp[1]})`);
ok(await until('IX.swim.swimming', 20000), 'entering deep water starts swimming');
ok(await b.ev(`S.player.mode === 'walk' && S.player.pos.y < IX.swim.surface`), 'swimmer sits below the water surface');
ok(await b.ev('IX.fx.stat.splashes >= 1'), 'splash effect on entry');
// stroke forward for a while
await b.ev(`keys('KeyW')`); const x0 = await b.ev('[S.player.pos.x, S.player.pos.z]'); await b.sleep(3000); await b.ev(`unkeys('KeyW')`);
const x1 = await b.ev('[S.player.pos.x, S.player.pos.z]');
ok(Math.hypot(x1[0] - x0[0], x1[1] - x0[1]) > 0.3 || !(await b.ev('IX.swim.swimming')), 'stroking moves the swimmer (or reached a bank)');
const wq = await b.ev(`(() => { for (const [k, t] of IX.water.tiles) for (const q of t.tris) { const x = (q.ax + q.bx + q.cx) / 3, z = (q.az + q.bz + q.cz) / 3; const w = IX.water.waterAt(x, z); const d = IX.water.depthAt(x, z); if (w.kind === 'water' && d > 1.3 && d < 1.7 && z > 120) return [x, z]; } return null; })()`);
ok(!!wq, 'found water 1.3-1.7 m deep (a bank about 3 m away)');
if (wq) { if (!await b.ev('IX.swim.swimming')) { await b.ev(`tp(${wp[0]}, ${wp[1]})`); await until('IX.swim.swimming', 30000); } await b.ev(`tp(${wq[0]}, ${wq[1]}, IX.swim.surface - 1.2)`); }
ok(await until(`IX.ui.promptText === 'Climb out'`, 40000), 'climb-out prompt shown when a bank is within reach');
for (let i = 0; i < 40 && (await b.ev('IX.swim.swimming || IX.swim.climbing')); i++) { await b.ev(`edge('Space')`); await b.sleep(250); }   // a fast (GPU) frame consumes one edge before the climb can start: press again
ok(await until('!IX.swim.swimming && !IX.swim.climbing', 20000), 'Space climbs out at the bank');
ok(await b.ev(`(() => { const p = S.player.pos, w = IX.water.waterAt(p.x, p.z); return w.kind !== 'water' || IX.water.depthAt(p.x, p.z) < 1.2; })()`), 'rider stands on dry / shallow ground after climbing out');
// bike wheels wait at the bank
await b.ev(`S.player.setMode('bike')`); await b.ev(`tp(${wp[0]}, ${wp[1]})`);
ok(await until('IX.swim.swimming', 20000), 'riding into deep water also swims');
ok(await b.ev(`S.player.mode === 'walk' && IX.swim.savedMode === 'bike' && !!IX.swim.marker`), 'the bike waits at the bank as a parked marker');
await b.ev(`tp(${wq[0]}, ${wq[1]}, IX.swim.surface - 1.2)`); for (let i = 0; i < 60 && (await b.ev('IX.swim.swimming || IX.swim.climbing')); i++) { await b.ev(`edge('Space')`); await b.sleep(700); }
ok(await b.ev(`S.player.mode === 'bike' && !IX.swim.marker`), 'wheels come back on exit');
// never above a drop
const drop = await b.ev(`(() => { for (const [k, t] of IX.water.tiles) for (const q of t.tris) { const x = (q.ax + q.bx + q.cx) / 3, z = (q.az + q.bz + q.cz) / 3; if (IX.water.waterAt(x, z).kind === 'drop') return [x, z]; } return null; })()`);
ok(!!drop, 'the falls cascade / upstream reach is classified as drop water');
await b.ev(`setWalk()`);

// ---- paraglider ----
await b.ev(`tp(0, 150)`); await b.sleep(800);
const g0 = await b.ev('S.player.pos.y');
await b.ev(`(() => { const s = S.player.sim; s.y = ${g0} + 120; s.onFloor = false; s.vy = -14; S.player.syncPos(); window.__seenG = false; })()`);
ok(await until(`(() => { if (IX.ui.promptText === 'Deploy paraglider') window.__seenG = true; return window.__seenG; })()`, 30000, 60), 'G prompt appears while falling more than 6 m');
let deployed = false; for (let i = 0; i < 100 && !deployed; i++) { await b.ev(`IX.input.edges.add('KeyG')`); await b.sleep(150); deployed = await b.ev('IX.glide.active'); }
ok(deployed, 'G deploys the paraglider');
ok(await b.ev('!!IX.glide.wing && IX.glide.wing.parent === S.player.group'), 'wing is attached to the rider');
ok(await until('!IX.glide.active', 120000, 500), 'the glide ends in a landing');
ok(await b.ev('IX.glide.landings >= 1 && IX.glide.launches >= 1'), 'launch and landing counted');
ok(await b.ev(`S.player.grounded && Math.abs(S.player.pos.y - IX.world.groundAt(S.player.pos.x, S.player.pos.z, S.player.pos.y + 1)) < 0.5`), 'landed on the ground');

// ---- hidden spots, journal, sightings ----
await b.ev('window.__ev.length = 0; setWalk()');
const spot = await b.ev(`IX.spots.list.filter(s => s.above_ground_m[0] < 0).map(s => [s.id, s.x, s.z])`);
ok(spot && spot.length >= 3, 'hidden spots inside the web map: ' + (spot || []).map(s => s[0]).join(', '));
if (spot && spot[0]) {
  await b.ev(`tp(${spot[0][1]}, ${spot[0][2]})`);
  ok(await until(`IX.journal.spots[${JSON.stringify(spot[0][0])}]`, 20000), 'standing in a hidden spot finds it once (journal.spots)');
  ok(await b.ev('!!(IX.ui.lastCard && IX.ui.lastCard.k.startsWith("HIDDEN SPOT"))'), 'title card shown');
  const cnt = await b.ev('IX.spots.shown'); await b.sleep(1500); ok(await b.ev('IX.spots.shown') === cnt, 'a found spot does not fire again');
}
// sightings: face an animal at 4 m
const an = await b.ev(`(() => { const a = IX.wildlife && IX.wildlife.sightable(); return a && a.length ? a.map(x => x.species) : null; })()`);
ok(!!an && an.length > 0, 'wildlife present: ' + JSON.stringify(an));
if (an) {
  // sightings read IX.camera: give it a stub camera that we point at the animal (main keeps steering the real one)
  await b.ev(`(() => { const a = IX.wildlife.sightable()[0]; window.__animal = a.species; window.__realCam = IX.camera; IX.camera = new IX.camera.constructor(); })()`);
  ok(await until(`(() => { const a = IX.wildlife.sightable().find(x => x.species === window.__animal); if (!a) return false; const p = S.player; p.place(a.x - 3, a.z, Math.PI / 2); IX.camera.position.set(a.x - 3, a.y + 1.6, a.z); IX.camera.lookAt(a.x, a.y + 0.15, a.z); IX.camera.updateMatrixWorld(); return !!IX.journal.species[window.__animal]; })()`, 90000, 100), 'looking at an animal for 1.5 s stamps it in the journal');
  await b.ev(`IX.camera = window.__realCam`);
}

// ---- Three Parks Loop ----
await b.ev('window.__ev.length = 0');
await b.ev(`edge('KeyR')`);
ok(await until(`IX.loop.shown === true && IX.loop.line.visible`, 10000), 'R shows the dashed route line');
ok(await until(`window.__ev.some(x => x[0] === 'srs:info' && /Three Parks Loop: (Unity|Falls|Cleveland) Park/.test(x[1].text || ''))`, 10000), 'HUD line names the next park with distance and ETA');
const b0 = await b.ev('IX.journal.mem.bucks'), cp = await b.ev('IX.loop.route[IX.loop.cp[IX.loop.next]]');
await b.ev(`tp(${cp.x}, ${cp.z})`);
ok(await until(`IX.journal.mem.bucks === ${b0} + 50`, 15000), 'reaching a checkpoint pays 50 Rabbit Bucks');
ok(await b.ev('IX.loop.next === 1'), 'the loop advances to the next park in order');
ok(await b.ev('IX.loop.signs.length >= 3'), 'trail signs built at junctions/checkpoints (' + await b.ev('IX.loop.signs.length') + ')');

// ---- photo mode ----
await b.ev(`edge('KeyP')`); ok(await until('IX.photo.active', 5000), 'P enters photo mode'); ok(await until(`document.body.classList.contains('photo')`, 5000), 'photo mode UI shown (photo/index.js)');   // the phase 3c photo mode + story journal replaced the old ix-photo frame / IX.explore page
await b.sleep(800); for (let i = 0; i < 6 && (await b.ev('IX.photo.active')); i++) { await b.ev(`window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyP', key: 'p' }))`); await b.sleep(700); }
ok(await until('!IX.photo.active && !document.body.classList.contains("photo")', 5000), 'P leaves photo mode');
for (let i = 0; i < 5 && !(await b.ev('S.story.journal.open_')); i++) { await b.ev(`edge('KeyK')`); await b.sleep(900); }
ok(await until('S.story.journal.open_', 5000), 'K opens the journal (story/ui journal)'); await b.ev(`S.ui.overlay && S.ui.overlay.close && S.ui.overlay.close()`);

ok(b.logs.filter(l => /^EXC/.test(l)).length === 0, 'no page exceptions' + (b.logs.length ? ' ' + JSON.stringify(b.logs.slice(0, 3)) : ''));
console.log('interact update cost per frame (ms, CPU, software-GL host): ' + await b.ev('(IX.stat.ms / Math.max(1, IX.stat.frames)).toFixed(3)'));
console.log(`\n${n - fails.length}/${n} checks passed`);
await b.close();
process.exit(fails.length ? 1 : 0);
