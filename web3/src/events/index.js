// Events, festivals and rides for the Three.js build (feature parity with game/events/events.gd + festival_props.gd + data/content/{events,events_content,rides,parks}.json).
// One object, driven from main.js (hooks marked `events/`): construct after traffic + crowd exist, `events.load()`; `events.update(dt)` runs inside the crowd's obstacle block (it adds
// the tent / stage / truck collision boxes to player.obst before the crowd adds the people). Calendar: the events of `traffic.closures` (traffic/closures.js: the events.gd
// `match_when` rules, `?event=id|none` forcing, the pause > World override) - without traffic (?notraffic=1) an own Closures instance ticks from env.mod.epoch + env.day.
// While an event is on: its props (place.js -> props.js: tents, trucks, banners, stages, barricades, sculptures, towers, wreaths, floats, marchers, vendors, performers), night
// lights (fx.js), fireworks, a festival crowd in the closed street (crowd.setZone, zone.js), the title card + HUD rows + attend activities that pay Rabbit Bucks.
// Also: the pause-menu Calendar page, park name / info cards on entering a park (parks.json), group rides on the Three Parks Loop, the Unity Park time trial.
// Events (window): srs:events {active, stages[{id,event,x,y,z,fx,fz,genre}], sources[{kind,x,z,radius,event,hum}]} on every change (audio: phase 5), srs:festival {kind:'firework'|'start'|'end', ...}.
// API: window.__srs.events: active (ids), isActive(id), forceRide(id|null), step(type, what) (eat_at from the restaurants module), audioSources(), defs, rides, stat.
import * as THREE from 'three';
import { Closures, matchWhen } from '../traffic/closures.js';
import { dateOf } from '../env/solar.js';
import { placeEvent } from './place.js';
import { FestProps } from './props.js';
import { Fireworks } from './fx.js';
import { GroupRide, Trial } from './rides.js';
import { Card, Rows, buildCalendar, injectCss } from './ui.js';
import { ParkCards } from './parks.js';
import { endText } from './calendar.js';
import { TrialView } from './trialview.js';

const emit = (name, detail) => { if (typeof window !== 'undefined') window.dispatchEvent(new CustomEvent(name, { detail })); };
const snake = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '');
const GENRE = { fall_for_greenville: 'live music', artisphere: 'acoustic and street performers', jazz_fest: 'jazz', drive_game_night: 'stadium organ and crowd', ice_on_main: 'holiday tunes', christmas_parade: 'marching bands', saturday_market: 'buskers', new_year_fireworks: 'countdown', holiday_lights: 'carols' };

export class Events {
  // o: { scene, world, hf, meta, player, crowd, traffic, input, env, save, ui, camera, renderer, BASE, getHour(), playing(), busy(), ixWantsF(), event, ride, enabled }
  constructor(o) {
    Object.assign(this, { scene: o.scene, world: o.world, hf: o.hf, meta: o.meta, player: o.player, crowd: o.crowd, traffic: o.traffic, input: o.input, env: o.env, save: o.save, uiCtl: o.ui || null, camera: o.camera, renderer: o.renderer, BASE: o.BASE || '' });
    this.getHour = o.getHour || (() => 12); this.playing = o.playing || (() => true); this.busy = o.busy || (() => false); this.ixWantsF = o.ixWantsF || (() => false);
    this.enabled = o.enabled !== false; this.ready = false; this.eventQ = o.event || null; this.rideQ = o.ride || null; this.time = 0; this.calT = 0; this.ver = -1;
    this.cur = new Set(); this.placed = new Map(); this.zones = new Map(); this.own = null; this.defs = []; this.byId = {}; this.rides = []; this.pack = null; this.packId = null; this.forcedRide = null;
    this.prog = {}; this.used = {}; this.carry = {}; this.sent = new Set(); this.fwT = new Map(); this.lastPhotos = -1; this.stat = { ms: 0, items: 0, bursts: 0 }; this.rowsT = 0; this.lazyT = 0; this.lazyDone = {};
  }
  async load() {
    if (!this.enabled) return;
    const data = await (await fetch(this.BASE + 'data/events.json')).json();
    this.init(data);
  }
  init(data) {
    this.data = data; this.defs = data.events; this.byId = Object.fromEntries(this.defs.map(e => [e.id, e])); this.rides = data.rides;
    injectCss();
    const hud = document.getElementById('hudroot') || document.body;
    this.card = new Card(hud); this.rows = new Rows();
    this.props = new FestProps(this.scene, this.world, this.hf); this.props.isOn = (it) => this.whenNow(it.when);
    this.fw = new Fireworks(this.scene); this.fw.onBurst = (x, y, z, owner) => { this.stat.bursts++; emit('srs:festival', { kind: 'firework', x, y, z, event: owner }); };
    this.trial = new Trial(data.trial); this.trialView = new TrialView(this.scene, data.trial, this.hf, this.world);
    this.parks = new ParkCards({ data, world: this.world, field: this.world.field, card: this.card, places: () => this.uiCtl?.mapData?.places || null, BASE: this.BASE });
    this.loopPts = data.loop;
    this.registerUI();
    if (typeof window !== 'undefined') { addEventListener('srs:begin', () => { this.lastPhotos = -1; }); }
    if (this.rideQ) this.forcedRide = this.rideQ === 'none' ? '' : this.rideQ === '1' ? this.rides[0].id : this.rideQ;
    this.ready = true;
  }
  // ---- calendar ----
  get C() { return this.traffic && this.traffic.closures ? this.traffic.closures : this.own; }
  dateFn() { const ep = this.env.mod.epoch, d = this.env.day; return (off) => dateOf(ep, d + off); }
  whenNow(w) { return !w || matchWhen(w, this.dateFn(), this.getHour()); }
  isActive(id) { return this.cur.has(id); }
  get active() { return [...this.cur]; }
  rideActive(id) { return this.pack && this.pack.active && this.packId === id; }
  done(id, name) { return this.save && (this.save.data.progress.found || []).includes(this.key(id, name)); }
  key(id, name) { return `event:${id}:${snake(name)}:${this.env.date().year}`; }
  tickCalendar(dt) {
    this.calT -= dt; if (this.calT > 0) return; this.calT = 0.25;
    if (!(this.traffic && this.traffic.closures)) {
      if (!this.own) { this.own = new Closures(this.defs); if (this.eventQ) this.own.setForced(this.eventQ === 'none' ? [] : this.eventQ.split(',')); }
      this.own.update({ date: this.dateFn(), hour: this.getHour() });
    }
    const C = this.C; if (!C || C.version === this.ver && this._C === C) return;
    this.ver = C.version; this._C = C; this.sync(C.active.map(e => e.id));
  }
  sync(ids) {
    const now = new Set(ids.filter(i => this.byId[i]));
    for (const id of [...this.cur]) if (!now.has(id)) this.stop(id);
    const fresh = []; for (const id of now) if (!this.cur.has(id)) { this.start(id); fresh.push(id); }
    this.cur = now;
    if (fresh.length) { const e = this.byId[fresh[0]]; this.card.show({ kicker: 'On now', title: e.banner, body: e.blurb, chips: [...(e.closed ? ['Main Street closed'] : []), 'until ' + endText(e), GENRE[e.id] || ''].filter(Boolean), secs: 8 }); }
    this.announce();
  }
  start(id) {
    const e = this.byId[id], placed = placeEvent(e, this.byId); this.settle(placed); this.placed.set(id, placed);
    this.props.add(id, placed, { name: e.name });
    this.lazyDone[id] = { wreath: false, trees: 0 }; this.lazyT = 0;
    // festival crowd
    const hint = this.C && this.C.hints ? this.C.hints().find(h => h.id === id) : null;   // traffic/closures.js hints(): the closed street's path, crowd density and width
    const P = hint && hint.path ? Float64Array.from(hint.path) : e.path ? Float64Array.from(e.path) : null, cr = e.crowd || {}, dens = hint && hint.density ? hint.density : cr.density || 0.7;
    if (e.closed && P) this.zones.set(id, this.crowd.setZone(id, { kind: 'path', density: dens, path: P, width: hint && hint.width_m ? hint.width_m : cr.width_m || 16, stages: placed.stages }));
    else if (id === 'jazz_fest') this.crowd.setZone(id, { kind: 'disc', center: e.point, radius: cr.radius_m || 50, base: 70, focus: placed.focus });
    else if (id === 'drive_game_night') this.crowd.setZone(id, { kind: 'disc', center: e.point, radius: 110, base: 64, ring: [50, 88] });
    else if (id === 'ice_on_main' && placed.rink) { this.crowd.setZone(id, { kind: 'rink', rect: { ...placed.rink, y: this.hf.at(placed.rink.cx, placed.rink.cz) }, center: e.point, radius: 30, base: 14 }); this.crowd.setZone(id + ':rail', { kind: 'disc', center: e.point, radius: 34, base: 10, ring: [10, 15] }); }
    else if (id === 'new_year_fireworks') this.crowd.setZone(id, { kind: 'deck', center: e.point, radius: 90, base: 46 });
    for (const f of placed.fireworks) this.fwT.set(id + f.x + f.z, 0.5 + Math.random() * 2);
    if (placed.deckStrings.length) this.deckLights(id, placed.deckStrings[0]);
    if (id === 'christmas_parade' || id === 'holiday_lights') this.paradeStart = this.props.clock;
    emit('srs:festival', { kind: 'start', event: id });
  }
  stop(id) {
    this.props.remove(id); delete this.lazyDone[id];
    this.crowd.clearZone(id); this.crowd.clearZone(id + ':rail'); this.fw.clear(id); this.placed.delete(id); this.zones.delete(id);
    for (const k of Object.keys(this.prog)) if (k.startsWith('event:' + id + ':')) delete this.prog[k];
    emit('srs:festival', { kind: 'end', event: id });
  }
  // the authored plazas of the Godot map are not the web map's: a point prop (the rink, a stage) that lands on a building moves to the nearest clear ground (once the tiles are streamed)
  settle(placed) {
    const W = this.world, hf = this.hf;
    for (const it of placed.items) {
      if (!it.movable) continue;
      if (!W.tileAt(it.x, it.z)) { placed.unsettled = true; continue; }
      const { hw, hh } = it.movable, c = Math.cos(it.yaw), s = Math.sin(it.yaw);
      const free = (x, z) => { let lo = 1e9, hi = -1e9; for (let i = -2; i <= 2; i++) for (let j = -1; j <= 1; j++) { const px = x + (i * hw / 2) * c + (j * hh) * s, pz = z - (i * hw / 2) * s + (j * hh) * c; if (!W.tileAt(px, pz)) return false; const y = hf.at(px, pz); lo = Math.min(lo, y); hi = Math.max(hi, y); if (W.inside(px, pz, y + 0.8) || W.inside(px, pz, y + 4)) return false; } return hi - lo < 1.6; };
      if (free(it.x, it.z)) continue;
      let best = null;
      for (let r = 6; r <= 90 && !best; r += 6) for (let k = 0; k < 20; k++) { const a = k * Math.PI / 10 + r, x = it.x + Math.cos(a) * r, z = it.z + Math.sin(a) * r; if (free(x, z)) { best = [x, z]; break; } }
      if (!best) continue;
      const dx = best[0] - it.x, dz = best[1] - it.z; it.x = best[0]; it.z = best[1];
      if (it.st) { it.st.x += dx; it.st.z += dz; }
      if (it.rk) { it.rk.cx += dx; it.rk.cz += dz; }
    }
  }
  // Liberty Bridge rail: bulb strings along both rails (web3 deck curve, landmarks.js)
  deckLights(id, def) {
    const lib = this.meta.liberty || { y0: this.hf.at(-55, 70), y1: this.hf.at(45, 85) };
    const pt = (u, off) => { const x = -55 + 100 * u, z = 70 + 15 * u + 14 * Math.sin(Math.PI * u), dx = 100, dz = 15 + 14 * Math.PI * Math.cos(Math.PI * u), l = Math.hypot(dx, dz); return [x - dz / l * off, lib.y0 + (lib.y1 - lib.y0) * u + 0.1 + def.up + 0.15, z + dx / l * off]; };
    this.props.addLights(id, (lb) => { for (const off of [-2.7, 2.7]) for (let i = 0; i < def.n; i++) { lb.string(pt(i / def.n, off), pt((i + 1) / def.n, off), 0.35, 1.0, [1, .86, .55], .38, [1, .5, .4]); } });
  }
  // tree lights + lamp wreaths need the streamed tiles: retried every 2 s while the event is on
  lazy(dt, px, pz) {
    this.lazyT -= dt; if (this.lazyT > 0) return; this.lazyT = 2;
    for (const [id, pl] of this.placed) {
      const L = this.lazyDone[id]; if (!L) continue;
      if (pl.unsettled && pl.items.some(it => it.movable && this.world.tileAt(it.x, it.z))) { this.stop(id); this.start(id); continue; }   // the tiles arrived: place the rink / stage on clear ground
      if (pl.lampWreaths && !L.wreath) {
        const P = pl.lampWreaths.path, items = [], seen = new Set(); let n = 0, tiles = 0;
        for (const t of this.world.tiles.values()) { tiles++; const l = t.lamps; for (let i = 0; i < l.length && n < pl.lampWreaths.max; i += 3) {
          const x = l[i], y = l[i + 1], z = l[i + 2]; if (distPath(P, x, z) > 14) continue; const k = Math.round(x) + ':' + Math.round(z); if (seen.has(k)) continue; seen.add(k);
          // face the street: toward the nearest path point
          const q = nearestPt(P, x, z), yaw = Math.atan2(q[0] - x, q[1] - z);
          items.push({ kind: 'wreath', x: x + Math.sin(yaw) * 0.32, z: z + Math.cos(yaw) * 0.32, yaw, up: 3.4, tint: 0, ev: id, hx: .3, hz: .1, top: .8, y: y, ex: true }); n++; } }
        if (items.length) { this.props.addItems(id, items); L.wreath = true; }
      }
      if (pl.treeLights.length && L.trees < 3 && Math.hypot(px - (pl.treeLights[0].c ? pl.treeLights[0].c[0] : px), pz - (pl.treeLights[0].c ? pl.treeLights[0].c[1] : pz)) < 900) {
        const pts = []; for (const tl of pl.treeLights) collectTrees(this.world.field, tl, this.meta, pts);
        if (pts.length !== L.treePts) { L.treePts = pts.length; L.trees++; this.props.addLights(id + ':t', (lb) => { for (const p of pts) for (let i = 0; i < 9; i++) { const a = i * 2.4 + p.x, b = Math.acos(1 - 2 * ((i + 0.5) / 9)), r = p.r * 0.95; lb.add(p.x + Math.sin(b) * Math.cos(a) * r, p.y + Math.cos(b) * r * 0.7, p.z + Math.sin(b) * Math.sin(a) * r, i % 3 ? [1, .84, .52] : [1, .5, .45], 0.42); } }); if (pts.length >= 6) L.trees = 3; }
      }
    }
  }
  announce() {
    const stages = [], sources = [];
    for (const [id, pl] of this.placed) {
      for (const st of pl.stages) stages.push({ id: id + ':stage', event: id, x: st.x, y: this.hf.at(st.x, st.z) + 2, z: st.z, fx: st.fx, fz: st.fz, genre: GENRE[id] || 'live music' });
      const e = this.byId[id]; if (e.crowd) sources.push({ kind: 'crowd', event: id, x: e.point ? e.point[0] : e.marker.c[0], z: e.point ? e.point[1] : e.marker.c[1], radius: e.crowd.radius_m || (e.path ? 80 : 60), hum: e.hum || 'crowd_street', path: e.path || null });
      if (pl.fireworks.length) sources.push({ kind: 'fireworks', event: id, x: pl.fireworks[0].x, z: pl.fireworks[0].z, radius: 900 });
    }
    this.sources = { stages, sources };
    emit('srs:events', { active: [...this.cur], stages, sources });
  }
  audioSources() { return this.sources || { stages: [], sources: [] }; }

  // ---- per frame ----
  update(dt) {
    if (!this.ready || dt <= 0) return;
    const t0 = performance.now(), p = this.player, px = p.pos.x, pz = p.pos.z; this.time += dt;
    this.tickCalendar(dt);
    const night = this.env.night || 0;
    const sc = this.renderer.domElement.height * 0.5 / Math.tan(this.camera.fov * Math.PI / 360);
    this.props.update(dt, px, pz, night, sc);
    if (this.props.sets.size) { this.props.obstacles(p.obst, px, pz); this.lazy(dt, px, pz); }
    this.fireworks(dt, night, sc);
    this.card.update(dt); this.parks.update(dt, px, pz, this.playing());
    this.trialView.update(dt, px, pz, night);
    this.rideTick(dt, px, pz);
    if (this.playing()) { this.activities(dt, px, pz, night); this.trialTick(dt, px, pz); }
    this.rowsT -= dt; if (this.rowsT <= 0) { this.rowsT = 0.25; this.updateRows(px, pz); }
    this.stat.ms = performance.now() - t0; this.stat.items = this.props.stat.drawn;
  }
  fireworks(dt, night, sc) {
    for (const [id, pl] of this.placed) for (const f of pl.fireworks) {
      const k = id + f.x + f.z; let t = (this.fwT.get(k) ?? 1) - dt;
      if (t <= 0) {
        t = 0.8 + Math.random() * 1.4;
        const on = (!f.when || this.whenNow(f.when) || (this.C && this.C.forced));   // a forced event (free-play picker / ?event=) fires its show whatever the date
        if (on) { const y = this.hf.at(f.x, f.z) + f.up; this.fw.launch(f.x + (Math.random() * 80 - 40), y + (Math.random() * 40 - 15), f.z + (Math.random() * 80 - 40), id); }
      }
      this.fwT.set(k, t);
    }
    this.fw.update(dt, sc);
  }
  // ---- activities (events.gd _rider) ----
  claim(key, bucks, text, id) {
    if (this.sent.has(key) || (this.save.data.progress.found || []).includes(key)) return;
    this.sent.add(key); (this.save.data.progress.found ||= []).push(key); this.save.addBucks(bucks);
    emit('srs:toast', { text: `${text}  +${bucks} Rabbit Bucks` }); emit('srs:festival', { kind: 'claim', event: id, key, bucks });
  }
  step(type, what) {   // hook from the restaurants module (content.event eat_at <restaurant id>)
    for (const id of this.cur) for (const a of this.byId[id].activities) if (a.type === type && (a.business || '') === what && !this.done(id, a.name)) this.claim(this.key(id, a.name), +a.reward_bucks, `${this.byId[id].name}: ${a.name}`, id);
  }
  activities(dt, px, pz, night) {
    this.nearTent = null;
    const use = (this.input.edges.has('KeyF') && !this.busy() && !this.ixWantsF()) || this.tasteNow; this.tasteNow = false;   // tasteNow: story F on a festival food tent (the vendor menu) also counts the tent tasting
    const j = this.save.mod('journal'), photos = j.photos | 0, snapped = this.lastPhotos >= 0 && photos > this.lastPhotos; this.lastPhotos = photos;
    for (const id of this.cur) {
      const e = this.byId[id], a = e.attend, pl = this.placed.get(id); if (!pl) continue;
      if (a && !this.done(id, a.name) && (!a.when || this.whenNow(a.when)) && (!a.night_only || night > 0.15)) {
        const k = this.key(id, a.name);
        if (a.type === 'visit') { if (a.c && Math.hypot(px - a.c[0], pz - a.c[1]) < a.radius_m) { this.prog[k] = (this.prog[k] || 0) + dt; if (this.prog[k] >= a.secs) this.claim(k, a.bucks, a.text, id); } }
        else if (a.type === 'use_props') {
          const kinds = a.kind === 'food_tent' ? ['tent_food'] : ['tent_art', 'tent_market']; let near = null;
          for (const it of pl.items) if (kinds.includes(it.kind) && Math.hypot(it.x - px, it.z - pz) < 3.6 + 1.8) { near = it; break; }
          const set = (this.used[k] ||= new Set()); this.nearTent = near && !set.has(near) ? near : null;
          if (near && use) { this.input.edges.delete('KeyF'); set.add(near); emit('srs:toast', { text: `${a.name} ${set.size}/${a.count}` }); if (set.size >= a.count) this.claim(k, a.bucks, a.text, id); }
        } else if (a.type === 'lap' && pl.rink) {
          const R = pl.rink; if (Math.abs(px - R.cx) < R.hw + 1 && Math.abs(pz - R.cz) < R.hh + 1) { const ang = Math.atan2(pz - R.cz, px - R.cx); if (this.player.mode === 'skates' && this._la != null) { let d = ang - this._la; d = Math.atan2(Math.sin(d), Math.cos(d)); this.prog[k] = (this.prog[k] || 0) + d; if (Math.abs(this.prog[k]) >= Math.PI * 2) this.claim(k, a.bucks, a.text, id); } this._la = ang; } else this._la = null;
        }
      }
      for (const ac of e.activities) {
        const k = this.key(id, ac.name); if (this.done(id, ac.name)) continue;
        const d = ac.c ? Math.hypot(px - ac.c[0], pz - ac.c[1]) : 1e9;
        if (ac.type === 'go_to' && d < 40) this.claim(k, +ac.reward_bucks, `${e.name}: ${ac.name}`, id);
        else if (ac.type === 'photo' && snapped && d < 60) this.claim(k, +ac.reward_bucks, `${e.name}: ${ac.name}`, id);
        else if (ac.type === 'deliver' && ac.fromC && ac.toC) {
          if (!this.carry[k] && Math.hypot(px - ac.fromC[0], pz - ac.fromC[1]) < 18) { this.carry[k] = 1; emit('srs:toast', { text: `Picked up the supplies (${ac.name}). Take them to ${nameOfPlace(this.meta, ac.to || '')}.` }); }
          else if (this.carry[k] && Math.hypot(px - ac.toC[0], pz - ac.toC[1]) < 18) this.claim(k, +ac.reward_bucks, `${e.name}: ${ac.name}`, id);
        }
      }
    }
    if (this.nearTent && this.playing() && !this.ixWantsF()) { if (this.time - (this._pt || 0) > 0.5) { this._pt = this.time; emit('srs:prompt', { text: 'Visit the tent', key: 'F' }); } this._pr = true; } else if (this._pr) { emit('srs:prompt', { text: '' }); this._pr = false; }   // (the pill is re-asserted twice a second: other emitters dedupe on their own state)
  }
  updateRows(px, pz) {
    const rows = [];
    for (const id of this.cur) {
      const e = this.byId[id]; if (!e.marker && !e.point) continue;
      rows.push({ tag: 'On now', text: e.name + ' - until ' + endText(e) });
      const a = e.attend, pl = this.placed.get(id);
      if (a && !this.done(id, a.name) && (!a.when || this.whenNow(a.when)) && (!a.night_only || this.env.night > 0.15)) {
        const k = this.key(id, a.name);
        if (a.type === 'visit') { const near = a.c && Math.hypot(px - a.c[0], pz - a.c[1]) < a.radius_m; if (near || this.prog[k]) rows.push({ tag: 'Task', text: `${a.name} ${Math.round(100 * (this.prog[k] || 0) / a.secs)}%` }); }
        else if (a.type === 'use_props') { const n = this.used[k] ? this.used[k].size : 0; if (n || this.nearTent) rows.push({ tag: 'Task', text: `${a.name} ${n}/${a.count}` + (this.nearTent ? '  (F here)' : '') }); }
        else if (a.type === 'lap' && pl && pl.rink && this._la != null) rows.push({ tag: 'Task', text: `${a.name} ${Math.round(100 * Math.abs(this.prog[k] || 0) / (Math.PI * 2))}%` + (this.player.mode === 'skates' ? '' : '  (Tab: skates)') });
      }
    }
    const rd = this.rideRow(px, pz); if (rd) rows.push(rd);
    const tr = this.trial.running ? { tag: 'Trial', text: `Time trial ${this.trial.secs.toFixed(1)} s - ring ${this.trial.next + 1}/3` } : this.trialView.near(px, pz) ? { tag: 'Trial', text: 'Unity Park time trial: ride through the first ring' } : null; if (tr) rows.push(tr);
    this.rows.set(rows);
  }
  // ---- group rides ----
  rideTick(dt, px, pz) {
    this.rideCalT = (this.rideCalT || 0) - dt;
    if (this.rideCalT <= 0) {
      this.rideCalT = 0.5;
      let want = this.forcedRide; if (want === null || want === undefined) { const r = this.rides.find(r => this.whenNow(r.when)); want = r ? r.id : null; }
      if (want !== this.packId && !(want === null && !this.packId)) {
        if (this.pack) { this.pack.stop(); this.pack.ensure(this.crowd, null); this.pack = null; }
        this.packId = want;
        const def = want && this.rides.find(r => r.id === want);
        if (def) { this.pack = new GroupRide(def, this.loopPts); this.pack.start({ x: px, z: pz }); this.cardRide(def); } else this.packId = null;
        this.announce();
      }
    }
    if (!this.pack) return;
    const p = this.player, spd = p.sim ? p.sim.speed : 0;
    this.pack.update(dt, { x: px, z: pz, mode: p.mode, speed: spd });
    this.packEnsureT = (this.packEnsureT || 0) - dt; if (this.packEnsureT <= 0) { this.packEnsureT = 0.5; if (this.crowd.render) this.pack.ensure(this.crowd, { x: px, z: pz }); }
    if (!this.pack.claimed && this.pack.together >= this.pack.def.meters && this.playing()) { this.pack.claimed = true; const d = this.dateFn()(0); this.claim(`ride:${this.pack.def.id}:${d.year}${d.month}${d.day}`, this.pack.def.bucks, 'Rode with the group', this.pack.def.id); }
  }
  cardRide(def) { this.card.show({ kicker: 'Group ride', title: def.name, body: def.blurb, chips: ['Three Parks Loop', 'no-drop pace', `+${def.bucks} Rabbit Bucks`], secs: 8 }); }
  rideRow(px, pz) {
    if (!this.pack || !this.pack.active) return null;
    const P = this.pack, d = Math.hypot(px - P.center()[0], pz - P.center()[1]);
    if (d > 500 && !P.together) return null;
    const with_ = P.near < 14 ? `with the pack ${Math.round(P.together)}/${P.def.meters} m` : `pack ${Math.round(d)} m away`;
    return { tag: 'Ride', text: `${P.def.name}: ${P.claimed ? 'done' : with_}` };
  }
  // the full map (ui.mapMarkers probes __srs.events.mapMarkers()): the events that are on (events.gd _paint_map), the group ride's pack, the time trial's first ring
  mapMarkers() {
    if (!this.ready) return [];
    const out = [];
    for (const id of this.cur) { const e = this.byId[id]; if (e.marker) out.push({ id: 'ev:' + id, x: e.marker.c[0], z: e.marker.c[1], label: e.marker.label, kind: 'event' }); }
    if (this.pack && this.pack.active) { const c = this.pack.center(); out.push({ id: 'ev:ride', x: c[0], z: c[1], label: 'Group ride', kind: 'event' }); }
    out.push({ id: 'ev:trial', x: this.data.trial[0][0], z: this.data.trial[0][1], label: 'Time trial', kind: 'event' });
    return out;
  }
  forceRide(id) { this.forcedRide = id === undefined || id === 'auto' ? null : id === 'none' ? '' : id; this.rideCalT = 0; }   // null = the calendar, '' / 'none' = no ride, else a ride id
  trialTick(dt, px, pz) {
    const ev = this.trial.update(dt, px, pz); if (!ev) return;
    if (ev.type === 'start') emit('srs:toast', { text: 'Time trial started! Checkpoint 1/3' });
    else if (ev.type === 'checkpoint') emit('srs:toast', { text: `Checkpoint ${ev.n}/3  ${ev.secs.toFixed(1)} s` });
    else { this.save.addBucks(ev.bucks); emit('srs:toast', { text: `Finished in ${ev.secs.toFixed(1)} s: +${ev.bucks} Rabbit Bucks` }); }
    this.trialView.set(this.trial.next, this.trial.running);
  }
  // ---- pause menu ----
  registerUI() {
    const ui = this.uiCtl; if (!ui || !ui.addSetting) return;
    ui.addSetting({ tab: 'Calendar', type: 'custom', where: 'pause', build: (f) => buildCalendar(f, this) });
    ui.addSetting({ tab: 'Calendar', type: 'select', label: 'Show an event now (free play)', where: 'pause',
      options: [['auto', 'Calendar']].concat(this.defs.map(e => [e.id, e.name])).concat([['none', 'None']]),
      get: () => { const C = this.C; return C && C.forced ? (C.forced.length ? C.forced[0] : 'none') : 'auto'; },
      set: (v) => { if (v !== 'auto' && !this.save.settings.freePlay) { emit('srs:toast', { text: 'The event picker is a free-play option.' }); return; } const C = this.C; if (C) C.setForced(v === 'auto' ? null : v === 'none' ? [] : [v]); } });
    ui.addSetting({ tab: 'Calendar', type: 'select', label: 'Group ride (free play)', where: 'pause', options: [['auto', 'Calendar'], ...this.rides.map(r => [r.id, r.name]), ['none', 'None']],
      get: () => this.forcedRide === null ? 'auto' : this.forcedRide || 'none',
      set: (v) => { if (v !== 'auto' && !this.save.settings.freePlay) { emit('srs:toast', { text: 'The ride picker is a free-play option.' }); return; } this.forceRide(v === 'auto' ? null : v === 'none' ? '' : v); } });
  }
}
function distPath(P, x, z) { const p = P.path; let b = 1e18; for (let i = 0; i < p.length - 2; i += 2) { const ax = p[i], az = p[i + 1], dx = p[i + 2] - ax, dz = p[i + 3] - az, l2 = dx * dx + dz * dz || 1e-9, u = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / l2)), d = (ax + dx * u - x) ** 2 + (az + dz * u - z) ** 2; if (d < b) b = d; } return Math.sqrt(b); }
function nearestPt(P, x, z) { const p = P.path; let b = 1e18, q = [x, z]; for (let i = 0; i < p.length - 2; i += 2) { const ax = p[i], az = p[i + 1], dx = p[i + 2] - ax, dz = p[i + 3] - az, l2 = dx * dx + dz * dz || 1e-9, u = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / l2)), d = (ax + dx * u - x) ** 2 + (az + dz * u - z) ** 2; if (d < b) { b = d; q = [ax + dx * u, az + dz * u]; } } return q; }
const nameOfPlace = (meta, id) => { const l = (meta.landmarks || []).find(l => l.id === id); return l ? l.name : id.replace(/_/g, ' '); };
// tree crowns from the instance field (tile items of the seven tree kinds): {x, y, z, r}
function collectTrees(field, tl, meta, out) {
  const H = meta.treeH || [6.5, 6, 15, 11, 12, 11, 13];
  for (let sp = 0; sp < 7; sp++) {
    const k = field.kinds.get('tree' + sp); if (!k) continue;
    for (const it of k.items.values()) {
      const m = it.mat; for (let i = 0; i < it.n && out.length < tl.max; i++) {
        const x = m[i * 16 + 12], y = m[i * 16 + 13], z = m[i * 16 + 14];
        if (tl.c ? Math.hypot(x - tl.c[0], z - tl.c[1]) > tl.r : distPath(tl.path, x, z) > tl.r) continue;
        if (out.some(o => Math.hypot(o.x - x, o.z - z) < 1)) continue;
        const h = H[sp] || 8; out.push({ x, y: y + h * (sp === 2 ? 0.55 : 0.68), z, r: Math.min(3.2, h * 0.25) });
      }
    }
  }
}
