import { Lifestyle } from '../lifestyle/index.js';
// Story / content layer for the Three.js build (feature parity with game/content/content.gd, events/lore.gd, interact/minigames.gd, ui/journal.gd, ui/postcards.gd).
// One object driven from main.js (hooks marked `story/`): construct after the crowd / interact / traffic exist, `story.load()` fetches public/story/story.json (baked by
// tools/story_data.py), `story.update(dt, inp)` runs before `ix.update` while the game is being played (it takes the F / E edge for what it owns), `ix.ext = story`
// lets the interaction prompt pill show the story prompt (`story.prompt`, `story.promptKey`), the minimap reads `story.marks()`.
// Owns: NPC dialogue (dialogue.js), quests + goals (quests.js), restaurants (eat.js), lore plaques (lore.js), activities + Fly Ball (minigames.js, flyball.js), world markers
// (markers.js), the journal + quest tracker + postcards (ui/journal.js). Saved state: Save.mod('story') { quests, done, flags, tips, meals, mg, photos }, progress.found
// ('park:<name>', 'lore:<id>', 'photo:<statue>'), progress.owned (quest unlocks), Save.mod('postcards') (meta; the pictures are in IndexedDB).
import { StoryData } from './data.js';
import { Quests } from './quests.js';
import { Dialogue } from './dialogue.js';
import { Eat } from './eat.js';
import { Lore } from './lore.js';
import { Minigames } from './minigames.js';
import { Markers } from './markers.js';
import { Journal } from '../ui/journal.js';
import { Shops } from '../shops/index.js';
import { Community } from '../community/index.js';
import { toast, emit, norm, inRings, dist2 } from './util.js';

export const TALK_R = 3.0, PARK_BUCKS = { pocket: 150, neighborhood: 100, community: 60, regional: 40 }, STATUE_BUCKS = 100, STATUE_R = 3.0;

export class Story {
  // o: { scene, camera, world, hf, meta, player, input, crowd, ix, traffic, save, ui, env, getHour, BASE, enabled }
  constructor(o) {
    Object.assign(this, { scene: o.scene, camera: o.camera, world: o.world, hf: o.hf, meta: o.meta, player: o.player, input: o.input, crowd: o.crowd, ix: o.ix, traffic: o.traffic, save: o.save, ui: o.ui, env: o.env, BASE: o.BASE || '' });
    this.getHour = o.getHour || (() => 12); this.enabled = o.enabled !== false; this.ready = false; this.prompt = ''; this.promptKey = 'F'; this.time = 0;
    this.zoneT = 0; this.seenNb = new Set(); this.hammockWas = false; this._marks = []; this._goals = []; this.uiT = 0; this.stat = { ms: 0, frames: 0 };
    this.target = null; this._pt = -9;
  }
  async load() {
    if (!this.enabled) return; const D = await StoryData.load(this.BASE);
    let sh = null; try { const r = await fetch(this.BASE + 'shops/shops.json'); if (r.ok) sh = await r.json(); } catch (e) { console.warn('shops', e); }
    this.init(D, sh);
  }
  init(D, shopData = null) {
    this.data = D; this.ensure();
    this.quests = new Quests(this); this.lore = new Lore(this); this.minigames = new Minigames(this);
    const dom = typeof document !== 'undefined';
    if (dom) { this.dialogue = new Dialogue(this); this.eat = new Eat(this); this.journal = new Journal(this); this.markers = new Markers(this); this.installUI(); }
    else { this.eat = new Eat(this); }
    this.community = dom ? new Community(this) : null;
    this.shops = shopData ? new Shops(this, shopData) : null;   // shops/: Cafe shop, BCycle, museum visits, vendors, deliveries, unlock gating, storefront signs
    for (const id of this.quests.active()) this.quests.begin(id);
    this.quests.track = this.quests.active()[0] || null;
    if (dom) {
      addEventListener('srs:postcard', (e) => this.onPostcard(e.detail));
      addEventListener('srs:begin', () => this.reset());   // New Game / Continue: forget the transient state of the previous save
      addEventListener('keydown', (e) => this.hotkey(e), true);
    }
    if (dom) { const tick = () => { const o = this.ui.overlay; this.markers.hideUI(!!(o && !o.key) || !!this.ix.photo.active); requestAnimationFrame(tick); }; requestAnimationFrame(tick); }   // HUD-like 3D markers stay out of postcards
    if (dom) this.lifestyle = new Lifestyle(this);
    this.ready = true; window.__story = this; emit('srs:story-ready', {});
  }
  // a new game / a Continue: transient state (rings, buffs, open cards) follows the save that was just loaded
  reset() {
    const Q = this.quests; Q.rings.length = 0; Q.track = null; Q.lastPos = null; this.shops && this.shops.reset(); this.eat.buff = null; this.lore.next = {}; this.lore.hideT = 0; this.lore.el && this.lore.el.classList.remove('show');
    this.minigames.fly.reset(); this.minigames.dwell = {}; this.seenNb.clear(); this.ensure(); this.dialogue && this.dialogue.close(); this.eat.close();
    for (const id of Q.active()) Q.begin(id); Q.track = Q.active()[0] || null; this.markers && this.markers.ringsDirty(); this.computeGoals(); this.computeMarks(); this.journal && this.journal.tracker.update();
  }
  ensure() { const s = this.save.mod('story', {}); s.quests ||= {}; s.done ||= []; s.flags ||= []; s.tips ||= []; s.meals |= 0; s.photos |= 0; const p = this.save.data.progress; p.found ||= []; p.owned ||= []; return s; }
  get st() { const s = this.save.mod('story', {}); if (!s.quests) { s.quests = {}; s.done = []; s.flags = []; s.tips = []; s.meals = 0; s.photos = 0; } return s; }
  commit(text) { this.save.patch({}); if (text) toast(text); }
  groundAt(x, z) { return this.world.groundAt ? this.world.groundAt(x, z, 1e3) : this.hf.at(x, z); }
  owns(t) { return this.save.data.progress.owned.includes(t) || (t === 'plane' && !!this.save.settings.freePlay); }
  // ---- dialogue effects (content.gd effect)
  effect(e) {
    const k = e.split(':')[0], v = e.slice(k.length + 1), st = this.st;
    switch (k) {
      case 'give_quest': this.quests.start(v); break;
      case 'give_bucks': this.save.addBucks(+v || 0); this.commit(`+${v} Rabbit Bucks`); break;
      case 'set_flag': if (!st.flags.includes(v)) { st.flags.push(v); this.save.patch({}); } break;
      case 'unlock': { const o = this.save.data.progress.owned; if (!o.includes(v)) o.push(v); this.commit('Unlocked: ' + v.replace(/_/g, ' ')); break; }
      case 'teach': if (!st.tips.includes(v)) { st.tips.push(v); this.save.patch({}); } toast('Tip: ' + this.tip(v)); break;
    }
  }
  tip(id) { const t = id && this.data.tipById[id]; return t || this.data.tips[(Math.random() * this.data.tips.length) | 0].text; }
  // ---- places
  parkRings(placeId) {
    const pl = this.data.place(placeId), name = pl ? pl.n : ''; const places = this.ui.mapData.places; if (!places) return null;
    for (const p of places) if (p.k === 0 && (norm(p.n) === norm(name) || norm(p.n) === norm(placeId.replace(/^park:/, '')))) return p.r; return null;
  }
  whereNpc(id) {
    const ag = this.crowd && this.crowd.npcs && this.crowd.npcs.get(id); if (ag && !ag.dead && !ag.hidden) return { x: ag.x, z: ag.z, live: true };
    return this.data.npcSpot(id, this.getHour());
  }
  // ---- goals for the world beacons / minimap: the current step of every active quest (fly_through: the nearest remaining ring)
  computeGoals() {
    const Q = this.quests, out = [], ids = Q.active().sort((a, b) => (b === Q.track) - (a === Q.track));
    for (const id of ids) {
      const g = Q.goals(id); if (!g.length) continue;
      if (Q.step(id).type === 'fly_through') { let b = g[0], bd = 1e18; for (const r of g) { const d = dist2(r.x, r.z, this.player.pos.x, this.player.pos.z); if (d < bd) { bd = d; b = r; } } out.push({ ...b, label: `Ring ${(Q.st.quests[id].n | 0) + 1}` }); } else out.push(...g);
    }
    if (this.shops) out.push(...this.shops.goals());
    this._goals = out; return out;
  }
  goals() { return this._goals; }
  // minimap / map marks: quest goals (gold) and the residents who have a quest to give (silver)
  computeMarks() {
    const m = [], Q = this.quests; for (const g of this._goals) m.push({ x: g.x, z: g.z, k: 'goal', label: g.label, tracked: g.quest === Q.track });
    let n = 0; for (const q of Q.available()) { if (n >= 6) break; const w = this.whereNpc(q.giver); if (w) { m.push({ x: w.x, z: w.z, k: 'giver', label: this.data.npcName(q.giver) + ' (quest)' }); n++; } }
    this._marks = m; return m;
  }
  marks() { return this.ready ? this._marks : []; }
  // the full map (ui.mapMarkers probes __srs.story.mapMarkers()): [{ id, x, z, label, kind: 'quest' }]
  mapMarkers() { return this.ready ? this._marks.map((m, i) => ({ id: 'story:' + i, x: m.x, z: m.z, label: m.label, kind: 'quest', tracked: m.tracked, giver: m.k === 'giver' })) : []; }
  // ---- hotkeys: J journal (quests), K field journal
  hotkey(e) {
    if (!this.ready || e.repeat || !this.journal) return;
    if (e.code !== 'KeyJ' && e.code !== 'KeyK') return;
    const tag = document.activeElement && document.activeElement.tagName; if (tag === 'INPUT' || tag === 'TEXTAREA') return;
    if (this.journal.isOpen) { this.journal.close(); e.stopImmediatePropagation(); e.preventDefault(); return; }
    if (this.ui.state !== 'play' || this.ui.mapOpen || this.ui.overlay || this.ix.photo.active) return;
    this.journal.open(e.code === 'KeyJ' ? 'quests' : 'field'); e.stopImmediatePropagation(); e.preventDefault();
  }
  installUI() {
    const U = this.ui, def = (d) => U.menus.defs.splice(0, 0, d);
    def({ tab: 'Game', type: 'custom', where: 'pause', build: (f) => { const c = document.createElement('div'); c.className = 'st-tip'; c.innerHTML = `<div class="caps">Trail tip</div><div class="t"></div>`; c.querySelector('.t').textContent = this.tip(); f.appendChild(c); } });
    def({ tab: 'Game', type: 'action', label: 'Postcards', where: 'pause', fn: () => { U.resume(); this.journal.open('postcards'); } });
    def({ tab: 'Game', type: 'action', label: 'Journal  (J)', where: 'pause', fn: () => { U.resume(); this.journal.open('quests'); } });
    this.ix.explore.toggleJournal = () => { if (this.journal.isOpen) this.journal.close(); else this.journal.open('field'); };   // the interim K page becomes the journal's Field tab
  }
  onPostcard(d) {
    this.st.photos = (this.st.photos | 0) + 1; this.journal.postcards.onEvent(d, this.env ? this.env.season : '');
    this.quests.event('photo', null); this.save.patch({});
  }
  // ---- what F does here: nearest talkable resident, restaurant, statue, plaque
  scan(p) {
    const px = p.pos.x, pz = p.pos.z; let t = this.lifestyle?.scan(p);
    const npcs = this.crowd && this.crowd.npcNear ? this.crowd.npcNear(px, pz, TALK_R) : [];
    if (!t && npcs.length) { const n = npcs[0]; t = { kind: 'npc', id: n.id, text: 'Talk to ' + n.name }; }
    if (!t && this.shops) t = this.shops.scan(p);
    if (!t) { const r = this.eat.nearest(px, pz); if (r) t = { kind: 'eat', id: r.id, text: 'Eat at ' + r.name }; }
    if (!t) { const found = this.save.data.progress.found; for (const s of this.data.statues) if (dist2(px, pz, s.x, s.z) < STATUE_R && !found.includes('photo:' + s.id)) { t = { kind: 'statue', s, text: `Photograph ${s.name}  (+${STATUE_BUCKS})` }; break; } }
    if (!t && this.community) t = this.community.scan(p);
    if (!t) { const c = this.lore.pending(px, pz); if (c) t = { kind: 'lore', c, text: this.lore.prompt(c) }; }
    return t;
  }
  act(t) {
    switch (t.kind) {
      case 'lifestyle': this.lifestyle.act(t); break;
      case 'community': this.community.act(t); break;
      case 'npc': this.dialogue.open(t.id); break;
      case 'eat': this.eat.open(t.id); break;
      case 'shop': this.shops.act(t); break;
      case 'lore': this.lore.read(); break;
      case 'statue': { const f = this.save.data.progress.found; f.push('photo:' + t.s.id); this.save.addBucks(STATUE_BUCKS); this.commit(); const n = f.filter(k => k.startsWith('photo:')).length; toast(`Photo! +${STATUE_BUCKS} Rabbit Bucks (${n}/${this.data.statues.length} statues)`); break; }
    }
  }
  // ---- discovery zones (1 Hz): a park pays once per save, a neighbourhood's line shows once per session
  zones(p) {
    const places = this.ui.mapData.places; if (!places) return; const x = p.pos.x, z = p.pos.z, found = this.save.data.progress.found;
    for (const pl of places) {
      const b = pl.b; if (x < b[0] || x > b[2] || z < b[1] || z > b[3]) continue;
      if (pl.k === 0) {
        if (found.includes('park:' + pl.n) || !inRings(pl.r, x, z)) continue; const meta = this.data.parkBy[norm(pl.n)]; if (!meta) continue;
        found.push('park:' + pl.n); const bucks = PARK_BUCKS[meta.cls] || 60; this.save.addBucks(bucks); const n = this.parksFound();
        emit('srs:banner', { text: meta.display }); this.commit(`Park found: ${meta.display} +${bucks} Rabbit Bucks (${n[0]}/${this.data.parks.length} parks)`); this.save.patch({});
        emit('srs:park-found', { name: pl.n, bucks }); break;
      } else if (!this.seenNb.has(pl.n) && inRings(pl.r, x, z)) {
        this.seenNb.add(pl.n); const nb = this.data.nbBy[pl.n]; const line = nb && nb.banner && nb.banner[1]; if (line) toast(line);
      }
    }
  }
  parksFound() { const f = this.save.data.progress.found.filter(k => k.startsWith('park:')); return [f.length, this.data.parks.filter(p => p.cls === 'pocket' && f.includes('park:' + p.name)).length]; }
  // ---- per frame (before ix.update, only while the game is being played)
  update(dt, inp) {
    if (!this.ready) return; const t0 = performance.now(), p = this.player; this.time += dt;
    const ix = this.ix, tr = this.traffic;
    if (this.lifestyle?.inside) {
      this.prompt = this.lifestyle.scan(p).text;
      emit('srs:prompt', {text:this.prompt,key:'F'});
      if(this.input.edges.has('KeyF')){this.input.edges.delete('KeyF');this.lifestyle.actions();}
      this.eat.update(dt);return;
    }
    this.prompt = '';
    const riding = !!(tr && (tr.ride || tr.drive)) , blocked = ix.busy || riding || ix.photo.active || (tr && tr.phone && tr.phone.open) || !!(tr && tr.taxi && tr.taxi.waitingNear && tr.taxi.waitingNear());   // a waiting Bike Taxi owns F (board)
    const mode = tr && tr.ride && tr.ride.kind === 'bus' ? 'bus' : p.mode;
    if (this.community) this.community.update(dt, p);
    this.quests.tick(dt, p, mode); this.minigames.update(dt, p); this.eat.update(dt);
    const hang = ix.seats && ix.seats.kind === 'hammock'; if (hang && !this.hammockWas) this.quests.event('hang_hammock', null); this.hammockWas = !!hang;
    if ((this.zoneT -= dt) <= 0) { this.zoneT = 1; this.zones(p); }
    if (this.markers) this.markers.update(dt, p.pos.x, p.pos.z, p.pos.y);
    this.lore.update(dt, p.pos.x, p.pos.z); if (this.shops) this.shops.update(dt, p);
    if ((this.uiT -= dt) <= 0) { this.uiT = 0.25; this.computeGoals(); this.computeMarks(); this.journal && this.journal.tracker.update(); }
    if (!blocked) {
      const t = this.scan(p); this.target = t;
      if (t) {
        this.prompt = t.text; this.promptKey = 'F'; const e = this.input.edges;
        if (this.time - this._pt > 0.5) { this._pt = this.time; emit('srs:prompt', { text: t.text, key: 'F' }); }   // other emitters (traffic) dedupe on their own state, so re-assert the pill
        if (e.has('KeyF') || (t.kind === 'npc' && e.has('KeyE'))) { e.delete('KeyF'); if (t.kind === 'npc') e.delete('KeyE'); this.act(t); }
      }
    } else this.target = null;
    this.stat.ms += performance.now() - t0; this.stat.frames++;
  }
  // main.js, right after player.obst.begin(): collision boxes of the permanent food trucks
  obstacles(obst, px, pz) { if (this.shops) this.shops.obstacles(obst, px, pz); }
  // debug / tests
  status() { return { ready: this.ready, prompt: this.prompt, active: this.quests.active(), done: this.st.done, goals: this._goals.length, dialogue: this.dialogue && this.dialogue.isOpen, menu: this.eat.isOpen, lore: this.lore.percent() }; }
}
