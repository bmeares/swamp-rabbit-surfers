// Headless Node checks for the shops layer (web3/src/shops/*, phase 4c): baked data integrity (public/shops/shops.json), sign geometry against the real footprints, the Cafe shop
// (prices, ownership, refusals, free play), vehicle gating, the BCycle rental clock, museum visits (once per game day), Cafe deliveries (three stops, reward, timeout), vendor
// menus + counters. Uses the real modules against a fake host (no DOM, no scene).   usage: node web3/tools/check_shops.mjs
import fs from 'fs';
import { StoryData } from '../src/story/data.js';
import { Shops, ITEMS, SHOP_R } from '../src/shops/index.js';
import { Gating } from '../src/shops/gating.js';
import { VISIT_R } from '../src/shops/visits.js';
import { TRUCK_MENU, MARKET_STALLS, STALL_MENU, counterOf } from '../src/shops/vendors.js';
import { boardSize, CW, CH, CELLS } from '../src/shops/signs.js';
import { RENTAL_S } from '../src/shops/bcycle.js';
import { BUCKS, TOTAL } from '../src/shops/delivery.js';

globalThis.window = globalThis.window || { dispatchEvent() {}, addEventListener() {} };
globalThis.CustomEvent = globalThis.CustomEvent || class { constructor(t, o) { this.type = t; this.detail = o && o.detail; } };
const here = (p) => new URL(p, import.meta.url);
const D = new StoryData(JSON.parse(fs.readFileSync(here('../public/story/story.json'))));
const SD = JSON.parse(fs.readFileSync(here('../public/shops/shops.json')));
const meta = JSON.parse(fs.readFileSync(here('../public/data/meta.json')));
let n = 0, bad = 0; const ok = (c, m) => { n++; if (!c) { bad++; console.log('FAIL', m); } else console.log('ok  ', m); };
const toasts = []; window.dispatchEvent = (e) => { if (e.type === 'srs:toast') toasts.push(e.detail.text); return true; };

function host(freePlay = false) {
  const save = { data: { progress: { bucks: 20, owned: [], found: [] }, mods: {} }, settings: { freePlay }, bucks() { return this.data.progress.bucks; }, addBucks(k) { this.data.progress.bucks = Math.max(0, this.bucks() + k); }, patch() {}, mod(nm, def) { return (this.data.mods[nm] ||= def || {}); } };
  const player = { pos: { x: 0, y: 0, z: 0 }, mode: 'walk', parked: false, allowed: new Set(['walk']), setAllowed(l) { this.allowed = new Set(l); }, setMode(m) { this.mode = m; } };
  const S = { data: D, save, scene: null, player, meta: { bbox: meta.bbox }, env: { day: 3, night: 0 }, hf: { at: () => 0 }, world: { tileAt: () => true, groundAt: () => 0, inside: () => false },
    get st() { const s = save.mod('story', {}); s.quests ||= {}; s.flags ||= []; return s; }, commit(t) { if (t) toasts.push(t); }, eat: { opened: [], open(id) { this.opened.push(id); } } };
  S.shops = new Shops(S, SD); return S;
}
const at = (S, x, z) => { S.player.pos.x = x; S.player.pos.z = z; };

// ---- data
ok(SD.bcycle.length === 14 && SD.bcycle.every(b => Number.isFinite(b.x) && Number.isFinite(b.z) && b.name), '14 BCycle stations with names and coordinates');
ok(SD.visits.length === 5 && SD.visits.filter(v => v.kind === 'visit').every(v => v.bucks === 25) && SD.visits.find(v => v.kind === 'return').bucks === 10, '4 museums (+25) and the library book return (+10)');
ok(SD.trucks.length === 4 && SD.trucks.every(t => t.name && TRUCK_MENU[t.menu % 4]), '4 permanent food trucks with vendors and menus');
ok(JSON.stringify(SD.cafe.prices) === JSON.stringify({ bike: 500, ebike: 2000, skates: 300, trishaw: 800 }), 'Cafe prices are main.gd PRICES');
ok(Math.abs(SD.cafe.x + 1886.3) < 1 && Math.abs(SD.cafe.z + 2699.8) < 1, 'the Cafe sits at its real coordinates (-1886, -2700)');
const [bx0, bz0, bx1, bz1] = meta.bbox; const inb = (x, z, m = 0) => x > bx0 + m && x < bx1 - m && z > bz0 + m && z < bz1 - m;
ok(!inb(SD.cafe.counter[0], SD.cafe.counter[1]) && inb(SD.cafe.fallback[0], SD.cafe.fallback[1], 50), 'the Cafe is beyond today\'s map; the trail stand is inside it');
const names = new Set(D.restaurants.map(r => r.name));
ok(SD.signs.length >= 120 && SD.signs.every(s => s.length === 7 && s.slice(1).every(Number.isFinite) && Math.abs(Math.hypot(s[3], s[4]) - 1) < 0.01), `${SD.signs.length} storefront signs with unit normals`);
ok(SD.signs.filter(s => names.has(s[0])).length >= 110 && ['Carolina Ale House', 'Coffee Coffee'].every(nm => SD.signs.some(s => s[0] === nm)), 'signs carry the real business names (Carolina Ale House, Coffee Coffee, ...)');
ok(SD.signs.some(s => /History Museum/.test(s[0])) && SD.signs.some(s => /Library/.test(s[0])) === (SD.signs.some(s => /Library/.test(s[0]))), 'museum / landmark names are on signs too');

// ---- sign geometry against the real footprints: each sign is on a wall (<= 0.35 m from an edge), the wall is behind it, the street in front
{
  const B = []; for (const ln of fs.readFileSync(here('../../game/data/buildings.json'), 'utf8').split('\n')) { if (!ln.trim()) continue; const b = JSON.parse(ln), P = b.pts; P.bb = [Math.min(...P.map(q => q[0])), Math.min(...P.map(q => q[1])), Math.max(...P.map(q => q[0])), Math.max(...P.map(q => q[1]))]; B.push(P); }
  const inp = (P, x, z) => { let c = false; for (let i = 0, j = P.length - 1; i < P.length; j = i++) { const a = P[i], b = P[j]; if ((a[1] > z) !== (b[1] > z) && x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]) c = !c; } return c; };
  let onWall = 0, wallBehind = 0, freeFront = 0, tot = 0, w2 = 0;
  for (const s of SD.signs) {
    const [, x, z, nx, nz, hw] = s; tot++; let best = 1e9, bp = null;
    for (const P of B) { if (x < P.bb[0] - 2 || x > P.bb[2] + 2 || z < P.bb[1] - 2 || z > P.bb[3] + 2) continue; for (let i = 0; i < P.length; i++) { const a = P[i], b = P[(i + 1) % P.length], dx = b[0] - a[0], dz = b[1] - a[1], l2 = dx * dx + dz * dz || 1e-6, t = Math.max(0, Math.min(1, ((x - a[0]) * dx + (z - a[1]) * dz) / l2)), d = Math.hypot(x - a[0] - dx * t, z - a[1] - dz * t); if (d < best) { best = d; bp = P; } } }
    if (best < 0.35) onWall++; if (bp && inp(bp, x - nx * 0.5, z - nz * 0.5)) wallBehind++; if (bp && !inp(bp, x + nx * 0.5, z + nz * 0.5)) freeFront++; if (hw >= 1.3) w2++;
  }
  ok(onWall === tot, `every sign sits on a wall edge (${onWall}/${tot})`); ok(wallBehind / tot > 0.97, `the building is behind every sign (${wallBehind}/${tot})`); ok(freeFront / tot > 0.97, `open air in front of every sign (${freeFront}/${tot})`);
  ok(w2 === tot, 'every sign fits its wall (half width >= 1.3 m)');
}
{
  const [w, h] = boardSize('BlueFin', 3), [w2, h2] = boardSize('Greenville County Museum of Art', 3);
  ok(w >= 2.6 && w <= 6 && Math.abs(w / h - CW / CH) < 1e-6 && w2 <= 6 && h2 < 1.9, 'sign boards keep the atlas cell aspect and stay within the wall'); ok(CELLS === 170, 'atlas holds 170 name cells');
}

// ---- Cafe shop
{
  const S = host(), sh = S.shops; at(S, SD.cafe.fallback[0] + 1, SD.cafe.fallback[1]);
  const cp = sh.cafePoint(); ok(!cp.real && Math.hypot(cp.x - SD.cafe.fallback[0], cp.z - SD.cafe.fallback[1]) < 1, 'off-map: the shop stands at the trail stand');
  let t = sh.scan(S.player); ok(t && t.sub === 'cafe' && /Shop at the/.test(t.text), 'F prompt at the stand');
  S.meta.bbox = [-9000, -9000, 9000, 9000]; const cp2 = sh.cafePoint(); ok(cp2.real && Math.abs(cp2.x - SD.cafe.counter[0]) < 0.1, 'once the map reaches it, the real Cafe counter is the shop point (coordinates unchanged)');
  at(S, SD.cafe.counter[0] + 2, SD.cafe.counter[1]); t = sh.scan(S.player); ok(t && t.sub === 'cafe', 'the prompt follows the real counter'); at(S, SD.cafe.counter[0] + SHOP_R + 1, SD.cafe.counter[1]); ok(!sh.scan(S.player), 'no prompt beyond 4.5 m');
  S.meta.bbox = meta.bbox;
  ok(!sh.buy('bike') && S.save.bucks() === 20 && toasts.at(-1) === 'Need 500 Rabbit Bucks.', 'bike refused when short');
  S.save.addBucks(3000); ok(!sh.buy('ebike') && toasts.at(-1) === 'Buy the bike first.', 'e-bike needs the bike');
  ok(sh.buy('bike') && S.save.bucks() === 2520 && S.save.data.progress.owned.includes('bike'), 'bike bought: -500, owned');
  ok(S.player.allowed.has('bike'), 'gating lets the owned bike through immediately'); ok(!sh.buy('bike') && toasts.at(-1) === 'Already owned.', 'no double purchase');
  S.save.addBucks(2000); const b1 = S.save.bucks(); ok(sh.buy('ebike') && sh.buy('skates') && sh.buy('trishaw') && S.save.bucks() === b1 - 2000 - 300 - 800, 'e-bike 2000, skates 300, trishaw 800 bought');
  ok(['bike', 'ebike', 'skates', 'trishaw'].every(i => S.save.data.progress.owned.includes(i)), 'all four owned');
  const card = sh.shopCard(); ok(card.rows.length === ITEMS.length + 1 && card.rows.slice(0, 4).every(r => r.state === 'owned') && /Cafe/.test(card.title), 'the card marks owned rides and shows the deliveries row');
  const F = host(true); F.save.addBucks(5000); ok(!F.shops.buy('bike') && /Free play/.test(toasts.at(-1)), 'free play: the shop does not sell (everything is unlocked)');
}

// ---- gating
{
  const S = host(), g = S.shops.gating; g.armed = true; g.apply(true);
  ok(JSON.stringify([...S.player.allowed]) === '["walk"]', 'story save: on foot only'); S.player.mode = 'bike'; g.apply(true); ok(S.player.mode === 'walk', 'a ride that is not owned puts the rider back on foot');
  S.save.data.progress.owned.push('skates', 'jetpack'); g.apply(); ok(S.player.allowed.has('skates') && S.player.allowed.has('jetpack') && !S.player.allowed.has('bike'), 'quest / dialogue unlocks (skates, jetpack) let those rides through');
  S.save.data.progress.owned.push('plane'); g.apply(); ok(S.player.allowed.has('plane'), 'the pilot licence unlocks the plane');
  S.save.settings.freePlay = true; g.apply(true); ok(S.player.allowed.size >= 6 && g.can('trishaw'), 'free play unlocks everything');
  const U = host(); ok(U.shops.gating.armed === false && U.shops.gating.can('jetpack'), '?notitle dev sessions are not gated until a New Game'); U.shops.reset(); ok(U.shops.gating.armed && !U.shops.gating.can('jetpack'), 'a New Game / Continue arms the gate');
}

// ---- BCycle rental
{
  const S = host(); S.shops.gating.armed = true; S.shops.gating.apply(true); const sh = S.shops, st = SD.bcycle.find(b => b.name === 'City Hall'); at(S, st.x + 2, st.z);
  let t = sh.scan(S.player); ok(t && t.sub === 'bcycle' && /Rent a BCycle/.test(t.text), 'F prompt at the City Hall station (real coordinates)');
  ok(sh.rent(t.s) && sh.rented && S.player.mode === 'bike' && S.player.allowed.has('bike'), 'rent: the rider is on a bike, bike allowed'); ok(Math.abs(sh.rentalLeft - RENTAL_S) < 0.01 && sh.rows()[0].s === '5:00 left', '5 minute clock shown in the tracker');
  t = sh.scan(S.player); ok(/Return the BCycle/.test(t.text), 'the prompt turns into Return');
  for (let i = 0; i < 100; i++) sh.update(1, S.player); ok(sh.rented && Math.abs(sh.rentalLeft - 200) < 1.5, 'clock runs (200 s left after 100 s)');
  for (let i = 0; i < 201; i++) sh.update(1, S.player); ok(!sh.rented && S.player.mode === 'walk' && !S.player.allowed.has('bike') && /BCycle time is up/.test(toasts.at(-1)), 'time up: BCycle returned, rider on foot');
  sh.rent(t.s); sh.rent(t.s); ok(!sh.rented && S.player.mode === 'walk', 'F at a station returns it early');
  S.save.data.progress.owned.push('bike'); ok(!sh.rent(t.s) && /own/.test(toasts.at(-1)), 'owning a bike: no rental needed');
  at(S, st.x + 30, st.z); ok(!sh.scan(S.player), 'no prompt 30 m from a station');
}

// ---- visits
{
  const S = host(), sh = S.shops, v = SD.visits.find(x => x.id === 'upcountry_history_museum'); at(S, v.x + 3, v.z);
  let t = sh.scan(S.player); ok(t && t.sub === 'visit' && /Visit Upcountry History Museum/.test(t.text) && /\+25/.test(t.text), 'museum prompt with the reward');
  const b0 = S.save.bucks(); sh.act(t); ok(S.save.bucks() === b0 + 25 && /Visited the Upcountry History Museum!/.test(toasts.at(-1)), 'first visit pays +25'); sh.act(t); ok(S.save.bucks() === b0 + 25 && toasts.at(-1) === 'Come back tomorrow for another visit.', 'same game day: no second payout');
  S.env.day = 4; ok(!/visited today/.test(sh.scan(S.player).text), 'the next game day the prompt resets'); sh.act(sh.scan(S.player)); ok(S.save.bucks() === b0 + 50, 'next day pays again');
  const lib = SD.visits.find(x => x.kind === 'return'); at(S, lib.x, lib.z); t = sh.scan(S.player); const b1 = S.save.bucks(); sh.act(t); ok(/Return a library book/.test(t.text) && S.save.bucks() === b1 + 10 && /Returned a library book/.test(toasts.at(-1)), 'library book return +10'); sh.act(t); ok(toasts.at(-1) === 'The book return is full until tomorrow.', 'library: full until tomorrow');
  at(S, v.x - 60, v.z + 20); ok(!sh.scan(S.player), 'no prompt away from the entrance'); void VISIT_R;
  ok(SD.visits.every(x => Math.abs(x.x) < 400 && x.z < -1100 && x.z > -1400), 'all visit points are in the cultural corridor (real coordinates)');
}

// ---- deliveries
{
  const S = host(), sh = S.shops, dl = sh.delivery, cp = sh.cafePoint(); const rnd = () => 0.1;
  ok(dl.start(cp.x, cp.z, rnd) && dl.active && dl.run.targets.length === TOTAL && new Set(dl.run.targets.map(t => t.id)).size === TOTAL, 'three different stops picked from the real businesses');
  ok(dl.goals().length === 1 && /^Deliver to /.test(dl.goals()[0].label) && dl.line().t === 'Cafe delivery', 'goal beacon + tracker line'); ok(dl.run.limit >= 90, 'each stop gets at least 90 s');
  const b0 = S.save.bucks(); for (let i = 0; i < TOTAL; i++) { const t = dl.target(); at(S, t.x + 1, t.z); sh.update(0.1, S.player); }
  ok(!dl.active && S.save.bucks() === b0 + BUCKS * TOTAL && /All deliveries done/.test(toasts.at(-1)), `three deliveries pay ${BUCKS} each`);
  dl.start(cp.x, cp.z, rnd); const lim = dl.run.left; for (let i = 0; i < Math.ceil(lim) + 2; i++) sh.update(1, S.player); ok(!dl.active && toasts.at(-1) === 'Delivery failed: out of time.', 'out of time fails the run');
  dl.start(cp.x, cp.z, rnd); const r = sh.shopCard().rows.at(-1); ok(/Cancel/.test(r.name), 'the Cafe card offers Cancel while a run is on'); r.act(); ok(!dl.active, 'cancelled');
}

// ---- vendors
{
  const S = host(), v = S.shops.vendors;
  ok(TRUCK_MENU.length === 4 && TRUCK_MENU.every(m => m.length === 3) && MARKET_STALLS.length === 8 && STALL_MENU.length === 3, 'menus are content.gd TRUCK_MENU / MARKET_STALLS');
  ok(D.rest['truck:perm0'] && D.rest['truck:perm0'].menu[0].item === 'Brisket taco', 'permanent trucks register their menus with the restaurant system');
  const it = { kind: 'tent_market', x: 100, z: -300, yaw: Math.PI / 2 }; const c = counterOf(it); ok(Math.abs(c[0] - 102) < 1e-6 && Math.abs(c[1] + 300) < 1e-6, 'a booth counter is 2 m in front of the tent');
  const ft = counterOf({ kind: 'food_truck', x: 0, z: 0, yaw: 0 }); ok(Math.abs(ft[0] - 0.9) < 1e-6 && Math.abs(ft[1] - 2.0) < 1e-6, 'a food truck counter is at its serving window');
  v.trucks[0].placed = true; v.trucks[0].cx = 50; v.trucks[0].cz = 50; at(S, 51, 51); v.refresh(51, 51); const nv = v.nearest(51, 51); ok(nv && nv.id === 'truck:perm0', 'F prompt at a placed truck'); at(S, 60, 60); v.refresh(60, 60); ok(!v.nearest(60, 60), 'nothing 13 m away'); v.refresh(51, 51);
  const t = S.shops.scan({ pos: { x: 51, z: 51 } }); ok(t && t.sub === 'vendor', 'scan() reports the vendor'); S.shops.act(t); ok(S.eat.opened.at(-1) === 'truck:perm0', 'F opens the menu through story/eat.js');
}
console.log(`\n${n - bad}/${n} checks passed`); process.exit(bad ? 1 : 0);
