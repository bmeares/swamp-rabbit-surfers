// Vehicles for the Three.js build (feature parity with game/crowd/traffic.gd, trolley.gd, pedicab.gd, content.gd buses, world_builder.gd parked cars + Main St signals).
// One object, driven from main.js (hooks marked `traffic/`): construct after the world + player exist, `await traffic.load()` (fetches data/traffic.json, baked by
// tools/roadnet.mjs) - update() does nothing until it is ready; world.onTile also calls traffic.onTile; traffic.update(dt, {getHour...}) runs inside the crowd's obstacle
// block; player.update() is skipped while traffic.drive (riding a bus / trolley / Bike Taxi); traffic.postCamera(camera, dt, fcam) after the follow camera.
// Keys (read from input.edges, keyboard and the touch Use button): E / F board a stopped Greenlink bus or the trolley beside it (on foot), at a stop they give the ETA;
// aboard E again gets off (now if stopped, else at the next stop); C opens the Bike Taxi phone, F boards the waiting cab, F rides out early. See docs/PARITY.md.
import * as THREE from 'three';
import { Net } from './net.js';
import { TrafficSim } from './sim.js';
import { buildSignals } from './signals.js';
import { SignalsView } from './signalsview.js';
import { CarInstances } from './carview.js';
import { Parked } from './parked.js';
import { Transit, makeLine } from './transit.js';
import { TransitView } from './transitview.js';
import { Router, Taxi } from './pedicab.js';
import { PedicabView } from './pedicabview.js';
import { TaxiPhone } from './taxiui.js';
import { poseSit, resetPose } from '../interact/rigpose.js';
import { Closures } from './closures.js';
import { dateOf } from '../env/solar.js';

const emit = (name, detail) => { if (typeof window !== 'undefined') window.dispatchEvent(new CustomEvent(name, { detail })); };

export class Traffic {
  // o: { scene, world, hf, meta, player, input, save, ui, BASE, getHour(), playing(), busy(), ixWantsF(), enabled, env (the env module: env.mod.epoch, env.day for the calendar), event ('?event=id[,id]' | 'none') }
  constructor(o) {
    Object.assign(this, { scene: o.scene, world: o.world, hf: o.hf, meta: o.meta, player: o.player, input: o.input, save: o.save || null, uiCtl: o.ui || null, BASE: o.BASE || '' });
    this.getHour = o.getHour || (() => 12); this.playing = o.playing || (() => true); this.busy = o.busy || (() => false); this.ixWantsF = o.ixWantsF || (() => false);
    this.enabled = o.enabled !== false; this.ready = false; this.drive = false; this.ride = null; this.time = 0; this.noCars = !!o.noCars;
    if (this.enabled) this.world.noPcars = true;   // the tile builder's kerbside / lot cars are replaced by parked.js (Main St bays + surface lots)
    this.env = o.env || null; this.eventQ = o.event || null; this.calT = 0;
    this.stat = { cars: 0, parked: 0, buses: 0, signals: 0, ms: 0 }; this._prompt = ''; this.tiles = [];
  }
  async load() {
    if (!this.enabled) return;
    const data = await (await fetch(this.BASE + 'data/traffic.json')).json();
    this.init(data);
  }
  init(data) {
    const { scene, world, hf } = this;
    this.data = data; this.net = new Net(data);
    this.sim = new TrafficSim(this.net, { quality: this.quality(), hour: this.getHour(), mobile: this.mobile() });
    if (this.noCars) this.sim.enabled = false;
    const sg = buildSignals(this.net, data.signals); this.sim.signals = sg.signals; this.signalList = sg.list;
    this.sim.groundFn = (x, z, y) => y === 0 ? hf.at(x, z) + 0.09 : world.groundAt(x, z, y + 0.35) + 0.09;
    this.sim.spawnOk = (x, z) => world.groundAt(x, z, 1e9) - hf.at(x, z) < 0.5;
    // stop bars: every signalised junction and every downtown junction with 3+ arms
    const bars = [];
    for (const j of this.net.junctions.values()) { if (sg.signals.has(j.k)) continue; if (Math.hypot(j.x - this.net.ms[0], j.z - this.net.ms[1]) < 1500 && j.arms.length >= 3 && j.arms.every(a => a.cls > 1)) bars.push({ j }); }
    this.signalsView = new SignalsView(scene, sg.list, hf, bars.map(b => b.j));
    this.cars = new CarInstances(scene, 260, true);
    this.parked = new Parked({ scene, net: this.net, hf, mats: world.mats, lots: data.lots });
    for (const t of world.tiles.values()) this.parked.onTile(t, true);
    this.transit = new Transit(data); this.transitView = new TransitView(scene, this.transit, hf);
    const loop = makeLine(data.loop.pts);
    this.taxi = new Taxi({
      router: new Router(this.net, data.paths), loop, drivers: data.rides.drivers, landmarks: (this.meta.landmarks || []).map(l => ({ id: l.id, name: l.name, x: l.x, z: l.z })),
      bucks: () => this.save ? this.save.bucks() : -1, spend: (n) => { if (this.save && n > 0) this.save.addBucks(-n); },
      say: (t) => emit('srs:toast', { text: t }), msg: (t) => emit('srs:toast', { text: t }), player: () => ({ x: this.player.pos.x, z: this.player.pos.z }),
      exitSpot: (cab) => this.exitSpot(cab), dropRider: (e) => this.dropTaxiRider(e), event: (t) => { this.lastTaxiEvent = t; },
    });
    this.closures = new Closures(data.events || []);
    this.sim.setClosures(this.closures);
    this.closures.onChange(() => this.onClosures());
    if (this.eventQ) this.closures.setForced(this.eventQ === 'none' ? [] : this.eventQ.split(','));
    this.taxiView = new PedicabView(scene, this.taxi, hf);
    this.phone = new TaxiPhone(this.taxi, { player: () => ({ x: this.player.pos.x, z: this.player.pos.z }), toast: (t) => emit('srs:toast', { text: t }), bucks: () => this.save ? this.save.bucks() : -1 });
    if (this.uiCtl && this.uiCtl.addSetting) this.uiCtl.addSetting({ tab: 'Game', type: 'action', label: 'Call a Bike Taxi', where: 'pause', fn: () => { this.uiCtl.resume && this.uiCtl.resume(); this.phone.show(); } });
    const closing = (data.events || []).filter(e => e.closed);
    if (this.uiCtl && this.uiCtl.addSetting) this.uiCtl.addSetting({ tab: 'World', type: 'select', label: 'Street festival (free play)', where: 'pause',
      options: [['auto', 'Calendar'], ['none', 'None']].concat(closing.map(e => [e.id, e.banner.replace(/^(This weekend|Tonight|This morning|Now open): /, '')])),
      get: () => this.closures.forced ? (this.closures.forced.length ? this.closures.forced[0] : 'none') : 'auto',
      set: (v) => { if (v !== 'auto' && this.save && !this.save.settings.freePlay) { emit('srs:toast', { text: 'Festival override is a free-play option.' }); return; } this.closures.setForced(v === 'auto' ? null : v === 'none' ? [] : [v]); } });
    this.tmpObs = []; this.lastX = this.player.pos.x; this.lastZ = this.player.pos.z; this.refill();
    if (typeof window !== 'undefined') addEventListener('srs:begin', () => this.refill());
    this.ready = true;
  }
  // fill the ring round the rider at once (start, Continue, a long jump): cars otherwise only appear 150 m out
  refill() { if (!this.sim) return; this.sim.px = this.player.pos.x; this.sim.pz = this.player.pos.z; this.sim.census(true); this.lastX = this.player.pos.x; this.lastZ = this.player.pos.z; }
  // ---- festival closures: the calendar (env.date / env.hour) decides; the sim, the bays and the transit routes follow ----
  calendarTick(dt) {
    this.calT -= dt; if (this.calT > 0) return; this.calT = 0.25;
    const e = this.env; if (!e || !e.mod || !e.mod.epoch) return;
    const epoch = e.mod.epoch, day = e.day;
    this.closures.update({ date: (off) => dateOf(epoch, day + off), hour: this.getHour() });
  }
  onClosures() {
    const C = this.closures, fn = C.closed.length ? (x, z) => C.contains(x, z) : null;
    this.parked.setClosed(fn); this.transit.applyClosures(fn);
    const r = this.ride;
    if (r && r.kind === 'bus' && (r.v.suspended || (fn && fn(r.v.x, r.v.z)))) { this.alightBus(); }
    emit('srs:closures', { active: C.active.map(e => e.id), closed: C.closed.map(e => e.id) });
    if (C.closed.length) emit('srs:toast', { text: 'Main Street is closed to traffic for ' + C.closed.map(e => e.banner.replace(/^(This weekend|Tonight|This morning|Now open): /, '')).join(' and ') + '. Buses and the trolley are on detour.' });
  }
  quality() { return this.save && this.save.settings && this.save.settings.quality === 'Low' ? 'Low' : 'High'; }
  mobile() { try { return matchMedia('(pointer: coarse)').matches; } catch { return false; } }
  onTile(t, added) { if (this.parked) this.parked.onTile(t, added); else if (added) this.tiles.push(t); }

  // ---- per frame ----
  update(dt, timeNow) {
    if (!this.ready || dt <= 0) return;
    const t0 = performance.now(), p = this.player, px = p.pos.x, pz = p.pos.z; this.time += dt;
    if (Math.hypot(px - this.lastX, pz - this.lastZ) > 300) this.refill();   // teleported
    this.lastX = px; this.lastZ = pz;
    this.calendarTick(dt);
    this.sim.hour = this.getHour(); this.sim.quality = this.quality();
    const tp = { x: px, z: pz, mode: p.mode, busy: this.busy() };
    // transit first (cars yield to it, buses yield to cars)
    const auto = this.transit.update(dt, this.sim.cars, this.ride ? null : { x: px, z: pz });
    if (auto && auto.alight) this.alightBus();
    // cars
    const obs = this.tmpObs; obs.length = 0;
    if (!this.ride) obs.push({ x: px, z: pz, player: true });
    this.transit.obsPoints(obs);
    for (const c of this.taxi.cabs) { obs.push({ x: c.x, z: c.z }); obs.push({ x: c.x - c.fx * 1.2, z: c.z - c.fz * 1.2 }); }
    this.sim.update(dt, px, pz, obs);
    this.taxi.update(dt);
    this.signalsView.update(this.sim.now);
    // draw
    const cv = this.cars; cv.begin();
    for (const c of this.sim.cars) { const dx = c.x - px, dz = c.z - pz, d2 = dx * dx + dz * dz; if (d2 > 340 * 340) continue; cv.add(c.type, c.x, c.y, c.z, c.yaw, c.paint, d2); }
    cv.end();
    const gy = (x, z, y) => this.world.groundAt(x, z, (y || 0) + 0.5);
    this.transitView.update(gy); this.transitView.updateLabels(px, pz);
    this.taxiView.update(px, pz, gy);
    // solids: cars, buses, cabs near the rider (crowd.obst = player.obst is filled after this by the crowd; caps at 96)
    const ob = p.obst;
    if (ob && !this.ride) {
      for (const c of this.sim.cars) { const dx = c.x - px, dz = c.z - pz; if (dx * dx + dz * dz < 14 * 14) ob.add(c.x, c.z, c.y - 0.09, c.wid / 2, c.len / 2, c.fx, c.fz, 1.5); }
      for (const v of this.transit.vehicles) { const dx = v.x - px, dz = v.z - pz; if (dx * dx + dz * dz < 26 * 26) ob.add(v.x, v.z, v.y - 0.1, v.spec.HALF[0], v.spec.HALF[1], v.fx, v.fz, v.spec.TOP); }
      for (const c of this.taxi.cabs) { const dx = c.x - px, dz = c.z - pz; if (dx * dx + dz * dz < 12 * 12) ob.add(c.x, c.z, c.y || 0, 0.7, 1.6, c.fx, c.fz, 2.0); }
    }
    this.parked.update(px, pz, this.ride ? null : ob);
    this.interact(tp);
    this.rideFrame(dt);
    this.stat.cars = this.sim.cars.length; this.stat.parked = this.parked.stat.drawn; this.stat.buses = this.transit.vehicles.length; this.stat.signals = this.signalList.length; this.stat.ms = performance.now() - t0;
  }

  // ---- keys, prompts ----
  interact(tp) {
    const ed = this.input.edges, pl = this.player;
    if (this.phone.open) { ed.delete('KeyC'); return; }
    if (this.taxi.riding || (this.ride && this.ride.kind === 'taxi')) {
      this.setPrompt('Get off the Bike Taxi', 'F');
      if (ed.has('KeyF') || ed.has('KeyE')) { ed.delete('KeyF'); ed.delete('KeyE'); this.taxi.use(); }
      return;
    }
    if (ed.has('KeyC') && !this.ride && !this.busy() && ['walk', 'bike', 'ebike', 'skates', 'trishaw'].includes(pl.mode)) { ed.delete('KeyC'); this.phone.show(); return; }
    // bus / trolley
    const wantE = ed.has('KeyE'), wantF = ed.has('KeyF') && !this.ixWantsF();
    if (this.ride && this.ride.kind === 'bus') {
      this.setPrompt(this.transit.prompt(tp), 'E');
      if (wantE || wantF) { ed.delete('KeyE'); ed.delete('KeyF'); this.doKey(tp); }
      return;
    }
    const waiting = this.taxi.waitingNear();
    if (waiting && (wantF || wantE) && this.taxi.use()) { ed.delete('KeyF'); ed.delete('KeyE'); this.boardTaxi(); return; }
    if ((wantE || wantF) && !this.ride) { const r = this.doKey(tp); if (r) { ed.delete('KeyE'); ed.delete('KeyF'); } }
    const prompt = waiting ? 'Board the Bike Taxi' : this.transit.prompt(tp);
    this.setPrompt(this.ride ? '' : prompt, waiting ? 'F' : 'E');
  }
  setPrompt(text, key) { const k = text + '|' + key; if (k === this._prompt) return; this._prompt = k; emit('srs:prompt', { text, key }); }
  doKey(tp) {
    const r = this.transit.key(tp);
    if (!r) return false;
    if (r.action === 'board') this.boardBus(r.v, r.text);
    else if (r.action === 'alight') { this.alightBus(); }
    else emit('srs:toast', { text: r.text });
    return true;
  }

  // ---- riding ----
  boardBus(v, text) {
    const p = this.player;
    this.transit.board(v); this.ride = { kind: 'bus', v, prevMode: p.mode, prevParked: p.parked };
    p.parked = true; p.group.visible = false; this.drive = true;
    emit('srs:toast', { text });
  }
  alightBus() {
    const p = this.player, r = this.ride; if (!r || r.kind !== 'bus') return;
    const v = this.transit.alight();
    const cands = [this.transit.exitPoint(v), null, null]; const e = cands[0];
    const side = [[e.x, e.z], [v.x + v.fz * 3.6 + v.fx * (v.spec.HALF[1] - 1.4), v.z - v.fx * 3.6 + v.fz * (v.spec.HALF[1] - 1.4)], [v.x - v.fx * (v.spec.HALF[1] + 2.5), v.z - v.fz * (v.spec.HALF[1] + 2.5)]];
    let pos = side[0]; const out = [0, 0];
    for (const c of side) { const y = this.world.groundAt(c[0], c[1], v.y + 1); if (!this.world.inside(c[0], c[1], y + 1)) { pos = c; break; } }
    this.world.collide(pos[0], pos[1], 0.4, v.y + 1, out); pos = [out[0], out[1]];
    this.placeRider(pos[0], pos[1], v.heading() + Math.PI / 2);
    p.parked = r.prevParked; p.group.visible = true; this.ride = null; this.drive = false; this.setPrompt('', 'E');
    emit('srs:toast', { text: 'Off the bus.' });
  }
  placeRider(x, z, heading, y = null) {
    const p = this.player, s = p.sim, gy = y ?? this.world.groundAt(x, z, 1e3);
    s.x = x; s.y = gy; s.z = z; s.heading = heading; s.speed = 0; s.vx = s.vz = s.vy = 0; s.onFloor = true; s.stepSmooth = 0;
    p.lastSafe = [x, gy, z, heading]; p.syncPos(); p.applyTransform();
  }
  boardTaxi() {
    const p = this.player; this.ride = { kind: 'taxi', prevMode: p.mode, prevParked: p.parked };
    if (p.mode !== 'walk') p.setMode('walk');
    p.parked = true; this.drive = true;
  }
  dropTaxiRider(e) {
    const p = this.player, r = this.ride;
    resetPose(p); const y = this.world.groundAt(e.x, e.z, 1e3);
    this.placeRider(e.x, e.z, p.heading, y);
    if (r) { p.parked = r.prevParked; if (r.prevMode && r.prevMode !== 'walk') p.setMode(r.prevMode); }
    this.ride = null; this.drive = false; this.setPrompt('', 'F');
  }
  exitSpot(cab) {   // the nearest verge round the cab that is off the carriageway, outside buildings and not steep
    const rx = -cab.fz, rz = cab.fx, hf = this.hf;
    for (let r = 5; r <= 40; r += 2) for (let a = 0; a < 24; a++) {
      const ang = Math.atan2(rz, rx) + a * Math.PI / 12, x = cab.x + Math.cos(ang) * r, z = cab.z + Math.sin(ang) * r, y = hf.at(x, z);
      if (this.net.nearRoad(x, z, 8) < 0.8 || this.world.inside(x, z, y + 1)) continue;
      if (Math.abs(hf.at(x + 1, z) - y) > 0.5 || Math.abs(hf.at(x, z + 1) - y) > 0.5) continue;
      return { x, z };
    }
    return null;
  }
  rideFrame(dt) {
    const r = this.ride; if (!r) return;
    const p = this.player, s = p.sim; p.parked = true;   // (interact/index.js resets player.parked to its own busy flag each frame)
    if (r.kind === 'bus') {
      const v = r.v;
      s.x = v.x; s.z = v.z; s.y = v.y + 0.9; s.heading = v.heading(); s.speed = 0; s.vx = s.vz = s.vy = 0; s.onFloor = true; s.stepSmooth = 0;
      p.syncPos(); p.applyTransform(); p.group.visible = false;
    } else if (r.kind === 'taxi' && this.taxi.job) {
      const cab = this.taxi.job.cab, seat = this.taxiView.seatWorld(cab);
      p.setPose(seat.x, seat.y - 0.5, seat.z, seat.heading, 0, dt); poseSit(p, 0.5); p.group.visible = true;
    }
  }
  // camera: further back and higher while aboard (the bus is 12 m long)
  postCamera(camera, dt, fcam) {
    const r = this.ride; if (!r || !fcam) return false;
    const L = r.kind === 'bus' ? 15 : 8.5, P = fcam.pivot, d = fcam.dir;
    let k = L; for (let i = 1; i <= 10; i++) { const f = i / 10 * L, x = P[0] + d[0] * f, y = P[1] + d[1] * f, z = P[2] + d[2] * f; if (this.hf.at(x, z) + 0.4 > y || this.world.inside(x, z, y)) { k = Math.max(1.5, f - 0.5); break; } }
    const x = P[0] + d[0] * k, z = P[2] + d[2] * k, y = Math.max(P[1] + d[1] * k, this.hf.at(x, z) + 1.0);
    camera.position.set(x, y, z); camera.lookAt(P[0], P[1] + (r.kind === 'bus' ? 0.6 : 0.2), P[2]); return true;
  }
  status() { return { ready: this.ready, cars: this.sim ? this.sim.cars.length : 0, ride: this.ride && this.ride.kind, stat: this.stat, parked: this.parked && this.parked.stat }; }
}
