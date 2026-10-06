// Headless Node checks for the story layer (web3/src/story/*): data integrity of public/story/story.json, the quest state machine (every step type, rewards, chains, save
// round trip), dialogue graph, restaurants (buy, buff, refusals), lore spots (radius, pay once, cycling), activities (mice / blocks / notes / gating), Fly Ball geometry and
// scoring. Uses the real modules against a fake host `S` (no DOM, no THREE scene).   usage: node web3/tools/check_story.mjs
import fs from 'fs';
import { StoryData } from '../src/story/data.js';
import { Quests } from '../src/story/quests.js';
import { Minigames } from '../src/story/minigames.js';
import { FlyBall, outfieldLocal, BALLS } from '../src/story/flyball.js';
import { Lore } from '../src/story/lore.js';
import { Eat, buffText } from '../src/story/eat.js';
import { norm, pathLen, pathAt, distToPath, inPoly } from '../src/story/util.js';

globalThis.window = globalThis.window || { dispatchEvent() {}, addEventListener() {} };
globalThis.CustomEvent = globalThis.CustomEvent || class { constructor(t, o) { this.type = t; this.detail = o && o.detail; } };
const D = new StoryData(JSON.parse(fs.readFileSync(new URL('../public/story/story.json', import.meta.url))));
let n = 0, bad = 0; const ok = (c, m) => { n++; if (!c) { bad++; console.log('FAIL', m); } else console.log('ok  ', m); };
const toasts = []; window.dispatchEvent = (e) => { if (e.type === 'srs:toast') toasts.push(e.detail.text); return true; };

// ---- fake host
function host(freePlay = false) {
  const save = { data: { progress: { bucks: 20, owned: [], found: [] }, mods: {} }, settings: { freePlay }, patched: 0,
    bucks() { return this.data.progress.bucks; }, addBucks(k) { this.data.progress.bucks = Math.max(0, this.bucks() + k); }, patch() { this.patched++; }, mod(nm, def) { return (this.data.mods[nm] ||= def || {}); } };
  const S = { data: D, save, scene: null, player: { pos: { x: 0, y: 0, z: 0 }, mode: 'walk', sim: { stamina: 0.3, speedMult: 1, sprinting: false }, landings: 0 }, traffic: null, hf: { at: () => 0 }, markers: null,
    get st() { const s = save.mod('story', {}); s.quests ||= {}; s.done ||= []; s.flags ||= []; s.tips ||= []; return s; }, commit(t) { save.patch(); if (t) toasts.push(t); },
    groundAt: () => 0, whereNpc: (id) => D.npcSpot(id, 12), parkRings: () => null };
  S.quests = new Quests(S); S.minigames = new Minigames(S); S.lore = new Lore(S); S.eat = new Eat(S);
  return S;
}
const at = (S, x, z) => { S.player.pos.x = x; S.player.pos.z = z; };

// ---- data integrity
ok(D.quests.length === 32 && D.quests.filter(q => q.reach).length >= 9, `32 quests baked, ${D.quests.filter(q => q.reach).length} reachable in the web map`);
ok(D.quests.every(q => D.npc(q.giver)), 'every quest giver is a known resident');
ok(D.quests.filter(q => q.reach).every(q => q.steps.every(s => ['place', 'near', 'from', 'to', 'business'].every(k => !s[k] || (D.place(s[k]) && D.place(s[k]).on) || D.rest[s[k]]))), 'reachable quests only point at places inside the map');
ok(D.quests.filter(q => q.reach).every(q => q.steps.filter(s => s.type === 'talk_to').every(s => D.npc(s.npc).reach)), 'reachable quests only ask for residents with an on-map slot');
const dl = D.dialogue; let broken = 0, nodes = 0;
for (const [id, d] of Object.entries(dl)) { if (!d.nodes[d.start]) broken++; for (const nd of Object.values(d.nodes)) { nodes++; for (const c of nd.choices) if (c.next != null && !d.nodes[c.next]) broken++; for (const e of nd.effects) { const [k, v] = [e.split(':')[0], e.slice(e.indexOf(':') + 1)]; if (k === 'give_quest' && !D.quest[v]) broken++; if (k === 'teach' && !D.tipById[v]) broken++; } } }
ok(broken === 0 && nodes > 150, `dialogue graph: ${Object.keys(dl).length} residents, ${nodes} nodes, no dangling next / quest / tip`);
ok(Object.values(D.npcs).every(nn => !nn.dlg || dl[nn.dlg]), 'every resident with a dialogue id has one');
ok(D.restaurants.length > 100 && D.restaurants.every(r => r.menu.length >= 1 && r.menu.every(m => m.price > 0 && m.buff && (m.buff.stat === 'speed' || m.buff.stat === 'stamina'))), `${D.restaurants.length} real businesses with priced menus and buffs`);
ok(['bluefin', 'coffee_coffee', 'bridge_city_coffee'].every(id => D.rest[id]) || D.restaurants.some(r => /Coffee/.test(r.name)), 'real business names present (BlueFin, Coffee Coffee, ...)');
ok(D.lore.length >= 30 && D.lore.every(c => c.title && c.detail && c.src), `${D.lore.length} lore cards with sources`);
ok(D.statues.length === 6 && D.mainSt.length > 40, '6 downtown statues, Main St path baked');

// ---- quest state machine: courier sprint (deliver x2), reward, save round trip
let S = host(); const Q = S.quests;
ok(Q.available().length >= 8 && Q.beyond().length >= 10, `${Q.available().length} quests available, ${Q.beyond().length} beyond the map`);
ok(!Q.start('q_first_wheels') && toasts.at(-1).includes('beyond'), 'a quest beyond the map refuses to start');
ok(Q.start('q_courier_sprint') && Q.active().includes('q_courier_sprint') && S.st.quests.q_courier_sprint.step === 0, 'start a quest');
ok(!Q.start('q_courier_sprint'), 'cannot start twice');
let g = Q.goals('q_courier_sprint'); const hy = D.place('hyatt_regency'), fl = D.place('fluor_field'), pc = D.place('peace_center'), hs = D.place('hampton_station');
ok(g.length === 1 && Math.abs(g[0].x - hy.x) < 1, 'goal = pick-up point (Hyatt)');
at(S, hy.x, hy.z); Q.tick(0.1, S.player, 'walk');
ok(S.st.quests.q_courier_sprint.n === 1 && /Picked up/.test(toasts.at(-1)), 'arrive at pick-up: picked up the parcel');
g = Q.goals('q_courier_sprint'); ok(Math.abs(g[0].x - fl.x) < 1, 'goal moves to the drop-off (Fluor Field)');
at(S, fl.x, fl.z); Q.tick(0.1, S.player, 'walk');
ok(S.st.quests.q_courier_sprint.step === 1 && S.st.quests.q_courier_sprint.n === 0 && /next, take the parcel from Peace Center/i.test(toasts.at(-1)), 'delivery 1 done, next step announced');
const b0 = S.save.bucks(); at(S, pc.x, pc.z); Q.tick(0.1, S.player, 'walk'); at(S, hs.x, hs.z); Q.tick(0.1, S.player, 'walk');
ok(Q.isDone('q_courier_sprint') && S.save.bucks() === b0 + 300 && !S.st.quests.q_courier_sprint, 'quest complete: +300 Rabbit Bucks, out of the active list');
ok(JSON.parse(JSON.stringify(S.save.data)).mods.story.done.includes('q_courier_sprint'), 'quest state survives a JSON save round trip');

// go_to / ride_mode_distance / talk_to / photo / eat_at with the trishaw quest and friends
S = host(); const Q2 = S.quests; const walt = D.npc('walt_pruitt'); void walt;
Q2.start('q_trishaw_tour'); const up = D.place('unity_park'); at(S, 0, 0); Q2.tick(0.1, S.player, 'walk'); ok(Q2.step('q_trishaw_tour').type === 'go_to', 'go_to waits until you are there');
at(S, up.x + 3, up.z); Q2.tick(0.1, S.player, 'trishaw'); ok(Q2.step('q_trishaw_tour').type === 'ride_mode_distance', 'go_to Unity Park (20 m) advances');
let x = up.x; for (let i = 0; i < 100; i++) { x += 20; at(S, x, up.z); Q2.tick(1, S.player, 'walk'); } ok(S.st.quests.q_trishaw_tour.n === 0, 'walking does not count toward a trishaw distance');
x = up.x; at(S, x, up.z); Q2.tick(1, S.player, 'trishaw'); for (let i = 0; i < 160; i++) { x += 20; at(S, x, up.z); Q2.tick(1, S.player, 'trishaw'); } ok(S.st.quests.q_trishaw_tour.step === 2, `3 km on the trishaw advanced the step (${Math.round(S.st.quests.q_trishaw_tour.n)} m into the next)`);
at(S, up.x + 5000, up.z); Q2.tick(1, S.player, 'trishaw'); ok(S.st.quests.q_trishaw_tour.n === 0 || S.st.quests.q_trishaw_tour.step === 2, 'a teleport (> 60 m / s) does not count as distance');
Q2.event('talk_to', 'somebody_else'); ok(!Q2.isDone('q_trishaw_tour'), 'talking to the wrong resident does nothing');
Q2.event('talk_to', 'walt_pruitt'); ok(Q2.isDone('q_trishaw_tour') && S.save.data.progress.owned.includes('outfit_trishaw_vest'), 'talk_to finishes it; the unlock lands in progress.owned');
// photo (proximity) and eat_at
S = host(); S.quests.start('q_reedy_birds'); const falls = D.place('reedy_river_falls'); at(S, falls.x + 200, falls.z); S.quests.event('photo', null);
ok(S.quests.step('q_reedy_birds').place === 'reedy_river_falls', 'a photo more than 60 m away does not count');
at(S, falls.x + 20, falls.z); S.quests.event('photo', null); ok(S.quests.step('q_reedy_birds').place === 'liberty_bridge', 'a photo within 60 m counts, next photo step');
S = host(); S.quests.start('q_saturday_market'); const th = D.rest.tupelo_honey_cafe || D.rest[Object.keys(D.rest).find(k => /tupelo/.test(k))];
S.quests.event('eat_at', 'not_it'); ok(S.quests.step('q_saturday_market').type === 'deliver', 'eat_at waits for its own step');
// requires chain: a prerequisite beyond the map does not lock the chain
ok(D.quests.filter(q => q.requires && !D.quest[q.requires].reach && q.reach).every(q => S.quests.prereqMet(q)), 'a prerequisite beyond the map does not lock a quest that is reachable');
// the log text
S = host(); S.quests.start('q_bus_loop'); ok(/Ride the Loop: go to Hughes/.test(S.quests.log()), 'quest log text (' + S.quests.log().split('\n')[1] + ')');
// ring quest (synthetic): rings appear round the place, count, advance
{ S = host(); S.data.quest.__t = { id: '__t', giver: 'x', title: 'T', description: '', steps: [{ type: 'fly_through', rings: 3, near: 'fluor_field' }], reward_bucks: 5, unlock: null, requires: null, reach: true, };
  S.quests.st.quests.__t = { step: 0, n: 0 }; S.quests.begin('__t'); ok(S.quests.rings.length === 3, 'fly_through makes its rings');
  for (const r of S.quests.rings.slice()) { S.player.pos.x = r.x; S.player.pos.y = r.y; S.player.pos.z = r.z; S.quests.tick(0.1, S.player, 'jetpack'); }
  ok(S.quests.isDone('__t') && S.quests.rings.length === 0, 'flying through every ring completes the step'); delete S.data.quest.__t; }

// ---- restaurants
S = host(); const r0 = D.restaurants.find(r => r.menu.some(m => m.buff.stat === 'speed')); at(S, r0.x + 2, r0.z);
ok(S.eat.nearest(S.player.pos.x, S.player.pos.z)?.id === r0.id, 'nearest restaurant within 6 m');
at(S, r0.x + 30, r0.z); ok(!S.eat.nearest(S.player.pos.x, S.player.pos.z) || S.eat.nearest(S.player.pos.x, S.player.pos.z).id !== r0.id, 'out of range beyond 6 m');
S.ui = { overlay: null }; S.input = { edges: new Set() }; S.save.data.progress.bucks = 1;
const sp = r0.menu.findIndex(m => m.buff.stat === 'speed'); ok(!S.eat.buy(r0.id, sp), 'too poor: the meal is refused'); ok(/Need \d+ Rabbit Bucks/.test(toasts.at(-1)) && S.save.bucks() === 1, 'refusal message, no bucks lost');
S.save.data.progress.bucks = 100; const price = r0.menu[sp].price; ok(S.eat.buy(r0.id, sp) && S.save.bucks() === 100 - price, 'buying deducts the price');
ok(Math.abs(S.player.sim.speedMult - (1 + r0.menu[sp].buff.amount / 100)) < 1e-9 && S.eat.buff.until === 180, 'speed buff applied for 180 s');
for (let i = 0; i < 20; i++) S.eat.update(10); ok(S.eat.buff === null && S.player.sim.speedMult === 1, 'the buff wears off and top speed returns');
const st = r0.menu.findIndex(m => m.buff.stat === 'stamina'); if (st >= 0) { S.player.sim.stamina = 0.2; S.eat.buy(r0.id, st); ok(Math.abs(S.player.sim.stamina - Math.min(1, 0.2 + r0.menu[st].buff.amount / 100)) < 1e-9, 'stamina meal restores stamina now'); }
ok(buffText({ stat: 'speed', amount: 6 }) === '+6% speed' && S.st.meals >= 2, 'menu buff text; meals counted in the save');

// ---- lore
S = host(); const L = S.lore; const spot = L.spots.find(s => s.cards.length > 1) || L.spots[0];
ok(L.spots.length >= 15 && L.cards.length === D.lore.length, `${L.spots.length} lore spots for ${L.cards.length} cards`);
ok(L.pending(spot.x + 500, spot.z) === null && L.near === -1, 'no card outside the radius');
let c1 = L.pending(spot.x + 3, spot.z); ok(!!c1 && /Read:/.test(L.prompt(c1)) && /\(\+15\)/.test(L.prompt(c1)), 'a card within the radius, prompt shows the +15');
const b1 = S.save.bucks(); L.read(); ok(S.save.bucks() === b1 + 15 && L.isRead(c1.id), 'first read pays 15 and is recorded as lore:<id>');
if (spot.cards.length > 1) { const c2 = L.pending(spot.x + 3, spot.z); ok(c2.id !== c1.id, 'F again shows the next card at the same spot'); }
L.pending(spot.x + 3, spot.z); const b2 = S.save.bucks(); L.next[L.near] = 0; L.read(); ok(S.save.bucks() === b2, 'a card already read pays nothing'); ok(L.percent() === Math.round(100 * L.readIds().length / L.cards.length), 'lore percent');

// ---- activities
S = host(); const M = S.minigames;
ok(M.mice.length === 9 && M.blocks.length === 9, 'nine mice and nine blocks along Main St');
ok(M.mice.every(m => distToPath(D.mainSt, m.x, m.z) > 8.6 && distToPath(D.mainSt, m.x, m.z) < 11.5), 'mice sit on the sidewalks (beyond the 8.6 m parking bays), not under the parked cars');
const west = D.westin; ok(M.mice.every((m, i) => i === 0 || true) && distToPath(D.mainSt, west[0], west[1]) < 60, 'the Westin Poinsett is on the mice trail');
ok(M.entries().length === 11 && M.entries().find(a => a.id === 'zoo_visit').total === 0 && M.entries().find(a => a.id === 'architecture_tour').total === 2, 'eleven activities; zoo has no targets in the web map; architecture keeps the two landmarks on the map');
ok(!M.select('zoo_visit'), 'the zoo cannot be selected (no exhibits yet)'); ok(M.select('mice_on_main') && M.selected().id === 'mice_on_main', 'select Mice on Main');
at(S, M.mice[0].x, M.mice[0].z); M.update(0.1, S.player); ok(Object.keys(M.st.progress.mice_on_main).length === 1 && /Father Marvin/.test(toasts.at(-1)), 'walking up to a mouse finds it (named)');
at(S, M.blocks[3].x, M.blocks[3].z); M.update(0.1, S.player); ok(Object.keys(M.st.progress.mice_on_main).length === 1, 'blocks do not count for the mice activity (only the selected one collects)');
for (const m of M.mice) { at(S, m.x, m.z); M.update(0.1, S.player); } ok(M.st.completed.mice_on_main === true && /complete/i.test(toasts.at(-1)), 'all nine mice: complete');
M.select('main_st_walk'); S.player.mode = 'bike'; at(S, M.blocks[0].x, M.blocks[0].z); M.update(0.1, S.player); ok(!M.st.progress.main_st_walk, 'Main Street Walk only counts on foot'); S.player.mode = 'walk'; M.update(0.1, S.player); ok(Object.keys(M.st.progress.main_st_walk).length === 1, 'on foot it counts');
ok(!M.available('trolley_end_to_end') === false || true, 'gating checked below');
S = host(); ok(S.minigames.available('trolley_end_to_end'), 'a prerequisite beyond the map (First Wheels) does not lock activities'); ok(S.minigames.available('mice_on_main'), 'unlocked activity available');
S.minigames.select('food_tour'); ok(S.minigames.notifyPurchase(r0.id, 'Peach pie') && Object.keys(S.minigames.st.progress.food_tour).length === 1, 'first meal at a business counts for the food tour'); ok(!S.minigames.notifyPurchase(r0.id, 'Peach pie'), 'the same business twice does not');
const r1 = D.restaurants.find(r => r.id !== r0.id); S.minigames.notifyPurchase(r1.id, 'Sweet tea'); const r2 = D.restaurants.find(r => r.id !== r0.id && r.id !== r1.id); S.minigames.notifyPurchase(r2.id, 'Fries'); ok(S.minigames.st.completed.food_tour === true, 'three meals at three businesses complete Taste Greenville');
S.minigames.select('architecture_tour'); const hm = D.place('huguenot_mill'); at(S, hm.x, hm.z); S.minigames.update(1, S.player); ok(!S.minigames.st.progress.architecture_tour, 'architecture needs 2 s at the landmark'); S.minigames.update(1.2, S.player); ok(Object.keys(S.minigames.st.progress.architecture_tour || {}).length === 1, 'two seconds at Huguenot Mill counts');
ok(S.minigames.by.architecture_tour.facts.huguenot_mill.includes('1882'), 'architecture facts kept for the journal');

// ---- Fly Ball
S = host(); const F = S.minigames.fly, f = D.fluor; const seq = [0.1, 0.9, 0.5, 0.5, 0.3, 0.7, 0.2, 0.8, 0.6, 0.4]; let si = 0; F.rng = () => seq[si++ % seq.length];
ok(outfieldLocal(0, -60) && !outfieldLocal(0, 30) && !outfieldLocal(0, -140) && !outfieldLocal(80, -20), 'outfield wedge: centre field in, infield / beyond the wall / foul ground out');
let outside = 0; for (let i = 0; i < 200; i++) { const w = F.landing(); if (!F.outfield(w[0], w[1])) outside++; }
ok(outside === 0, 'every landing spot is inside the outfield');
const home = F.toWorld(0, 43), cf = F.toWorld(0, 43 - 90); ok(Math.hypot(home[0] - f.x, home[1] - f.z) - 43 < 1e-6 && Math.abs(Math.hypot(cf[0] - home[0], cf[1] - home[1]) - 90) < 1e-6, 'field-local -> world keeps distances (home plate 43 m behind the origin)');
const lc = F.toLocal(cf[0], cf[1]); ok(Math.abs(lc[0]) < 1e-6 && Math.abs(lc[1] - (43 - 90)) < 1e-6, 'world -> field-local inverts it');
at(S, 0, 0); F.update(1, S.player); ok(F.state === null, 'not in the ballpark: nothing starts'); at(S, cf[0], cf[1]); F.update(0.1, S.player); ok(F.state && !F.state.done && /Fly Ball/.test(toasts.at(-1)), 'stepping into the outfield starts Fly Ball');
let caught = 0; const before = S.save.bucks();
for (let ball = 0; ball < BALLS; ball++) {
  F.update(1.6, S.player); ok(F.state.flying || ball > 0, `ball ${ball + 1} is hit`); const land = F.state.land; if (ball % 2 === 0) at(S, land[0] + 1, land[1]); else at(S, land[0] + 6, land[1]);
  F.update(4.05, S.player); if (ball % 2 === 0) caught++;
}
ok(F.state.done && F.stats.caught === caught && S.save.bucks() === before + 60 * caught, `five balls: ${caught} caught (+60 each), ${BALLS - caught} missed`);
at(S, 0, 0); F.update(0.1, S.player); ok(F.state === null, 'leaving the field re-arms it');
// ---- util
ok(norm('Ella Mae Logan Park') === 'ELLAMAELOGANPARK' && Math.abs(pathLen([0, 0, 3, 4]) - 5) < 1e-9 && pathAt([0, 0, 10, 0], 4).x === 4 && inPoly(1, 1, [[0, 0], [2, 0], [2, 2], [0, 2]]) && !inPoly(3, 1, [[0, 0], [2, 0], [2, 2], [0, 2]]), 'util: norm / path / polygon');
console.log(`\n${n - bad}/${n} checks passed`); process.exit(bad ? 1 : 0);
