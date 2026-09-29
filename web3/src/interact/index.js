// Interaction layer for the Three.js build (feature parity with game/interact/*.gd + content.gd seats/hammock).
// One object, driven from main.js: onTile(t, added) keeps the tile indexes (water, benches, trees); update(dt, inp, cam) runs the state machine and returns hints;
// postCamera(camera, dt, fcam) applies the sit-and-watch camera / the glider chase distance. While it owns the player (swim, glide, seated, hammock) it drives the rider
// through player.setPose() on the walk rig and `busy` is true: main.js skips player.update() then. HUD messages use the srs:* event bus (ui/hud.js, ui/touch.js).
// Keys (read from input.edges, so keyboard and the touch buttons both work): F use / sit / stand, H hammock, G or F(falling) glider, Space climb out / launch,
// R loop route, P photo mode (Enter saves), K field journal (J stays free for the quest log). See docs/PARITY.md.
import * as THREE from 'three';
import { UI } from './ui.js';
import { Fx } from './fx.js';
import { WaterIndex } from './water.js';
import { Swim } from './swim.js';
import { Glide } from './glide.js';
import { Seats } from './seats.js';
import { Loop } from './loop.js';
import { Journal, Spots, Sightings, Explore } from './spots.js';
import { Wildlife } from './wildlife.js';
import { vyOf } from './pl.js';
import HAMMOCK_DATA from './data/hammock_spots.json' with { type: 'json' };
import SPOTS from './data/spots.json' with { type: 'json' };

const TREE_H = [6.5, 6.0, 15, 11, 12, 11, 13];   // kit.js TREE_H (species 0-6); shrubs (7) never carry a hammock
const NO_STAND = new Set(['F3', 'F5', 'F11', 'F12', 'MetaLeft', 'MetaRight', 'ContextMenu', 'Escape', 'KeyP', 'KeyK', 'ShiftLeft', 'ShiftRight', 'ControlLeft', 'ControlRight', 'AltLeft', 'AltRight']);

export class Interact {
  // o: { scene, camera, renderer, world, hf, field, meta, player, input, canvas, save, getHour, playing(), enabled, nowildlife, onEvent }
  constructor(o) {
    Object.assign(this, { scene: o.scene, camera: o.camera, renderer: o.renderer, world: o.world, hf: o.hf, field: o.field, meta: o.meta, player: o.player, input: o.input, canvas: o.canvas, save: o.save || null });
    this.enabled = o.enabled !== false; this.getHour = o.getHour || (() => 12); this.onEvent = o.onEvent || null; this.playing = o.playing || (() => true);
    this.hour = this.getHour(); this.time = 0; this.tmpDir = new THREE.Vector3();
    this.ui = new UI(this.enabled);
    this.water = new WaterIndex(this.hf, this.world.mats ? this.world.mats.water : null);
    this.fx = new Fx(this.scene);
    this.journal = new Journal(this.save);
    this.swim = new Swim(this); this.glide = new Glide(this); this.seats = new Seats(this); this.loop = new Loop(this);
    this.spots = new Spots(this); this.sightings = new Sightings(this); this.explore = new Explore(this); this.photo = this.explore;
    this.wildlife = this.enabled && !o.nowildlife && typeof document !== 'undefined' ? new Wildlife(this.scene, this) : null;
    this.out = { drive: false, arm: 0, eyeY: NaN, follow: false, rate: 1, dHour: 0 };
    this.anyKey = false; this.anyPointer = false; this._swimPrompt = { t: -9, v: false }; this._launch = { t: -9, v: false };
    this.wantsF = false; this.stat = { frames: 0, ms: 0 };
    if (this.enabled) {
      if (typeof window !== 'undefined' && !o.noinput) this.installInput();
      if (this.world.tiles) for (const t of this.world.tiles.values()) this.onTile(t, true);
      this.loop.build(this.hf);
      if (typeof document !== 'undefined') this.seats.buildSpotMarkers(this.scene, this.hf, labelSprite);
      this.ui.feature({ photo: true });
    }
  }
  get busy() { return this.swim.swimming || this.swim.climbing || this.glide.active || this.seats.seated; }
  get busyOther() { return this.swim.swimming || this.swim.climbing || this.glide.active; }
  // any key / tap / click while seated stands the rider up (sit.gd): flags only count while the game is being played
  installInput() {
    addEventListener('keydown', e => { if (e.repeat || !this.playing() || NO_STAND.has(e.code)) return; this.anyKey = true; });
    addEventListener('pointerdown', () => { if (this.playing()) this.anyPointer = true; }, true);
  }
  // edge from the Input (keyboard or touch buttons): always consumed so stale presses never fire later
  take(code) { const e = this.input && this.input.edges; if (!e) return false; const r = e.has(code); if (r) e.delete(code); return r; }
  peek(code) { return !!(this.input && this.input.edges && this.input.edges.has(code)); }
  press(code) { if (this.input) this.input.edges.add(code); }        // tests
  // ---- time (main.js owns `hour`; sky.js just reads it) ----
  advanceHours(h) { this.out.dHour += h; }
  addWatchHours(h) { this.out.dHour += h; this.out.rate = 0; }
  neutral() { const o = this.out; o.drive = false; o.arm = 0; o.eyeY = NaN; o.follow = false; o.rate = 1; o.dHour = 0; return o; }
  clockText(h) { let hh = Math.floor(h), m = Math.floor((h - hh) * 60); const ap = hh >= 12 ? 'pm' : 'am'; hh = hh % 12 || 12; return `${hh}:${String(m).padStart(2, '0')} ${ap}`; }
  when() { const d = new Date(); return { date: d.toISOString().slice(0, 10), hour: +this.hour.toFixed(2), clock: this.clockText(this.hour) }; }
  award(n) { this.journal.mem.bucks += n; if (this.save && this.save.addBucks) this.save.addBucks(n); }
  placeName(x, z) {
    let best = null, bd = 1e9;
    for (const l of this.meta.landmarks || []) { const d = Math.hypot(l.x - x, l.z - z) - (/park/.test(l.id) ? 60 : 0); if (d < bd) { bd = d; best = l; } }
    for (const s of SPOTS.spots) { const d = Math.hypot(s.x - x, s.z - z); if (d < bd && d < 200) { bd = d; best = { name: s.place }; } }
    for (const s of HAMMOCK_DATA.hammock_spots) { const d = Math.hypot(s.x - x, s.z - z); if (d < bd && d < 200) { bd = d; best = { name: s.name }; } }
    return best && bd < 320 ? best.name : 'the Swamp Rabbit Trail';
  }
  event(name) { if (this.onEvent) this.onEvent(name); }
  // ---- tiles ----
  onTile(t, added) {
    const key = t.tx + '_' + t.tz;
    if (!added) { this.water.delTile(t); this.seats.seatIdx.delTile(key); this.seats.trees.delTile(key); return; }
    this.water.addTile(t);
    const f = this.field; if (!f || !f.kinds) return;
    const b = f.kinds.get('prop0'), bi = b && b.items.get(key); if (bi) this.seats.seatIdx.addTile(key, bi.mat);
    const ks = []; for (let sp = 0; sp < 7; sp++) { const k = f.kinds.get('tree' + sp), it = k && k.items.get(key); if (it) ks.push({ mat: it.mat, h: TREE_H[sp] }); }
    this.seats.trees.addTile(key, ks);
  }
  // ---- main per-frame entry ----
  // inp: input.poll() result; cam: { yaw } (camera heading, for camera-relative swimming)
  update(dt, inp, cam) {
    const t0 = performance.now(), out = this.neutral();
    if (!this.enabled) return out;
    this.time += dt; this.hour = this.getHour();
    const wasBusy = this.busy, p = this.player, anyInput = this.anyKey || this.anyPointer || Math.abs(inp.mx) > 0.6 || Math.abs(inp.my) > 0.6;
    const F = this.peek('KeyF'), H = this.take('KeyH'), R = this.take('KeyR'), P = this.take('KeyP'), J = this.take('KeyK');
    const G = !!inp.gearPressed, SP = !!inp.jumpPressed, EN = !!(inp.edges && inp.edges.has('Enter'));
    if (P && !this.seats.seated) { this.photo.active ? this.photo.exit() : this.photo.enter(); }
    if (this.photo.active && EN) this.photo.snap();
    if (J) this.explore.toggleJournal();
    if (R) this.loop.toggle();
    let ptxt = '', pkey = 'F', hnear = false; this.wantsF = false;
    this.fx.update(dt);
    if (this.seats.seated) {
      this.seats.update(dt, anyInput || F || H);   // touch USE / HAMMOCK buttons only add edges: they stand up too out.drive = this.seats.seated;
    } else if (this.swim.swimming || this.swim.climbing) {
      out.drive = this.swim.tick(dt, inp, cam.yaw, SP, inp.sprint);
      if (out.drive) { const c = this.swim.camera(p); out.arm = c.arm; out.eyeY = c.eyeY; }
      if (this.swim.swimming && !this.swim.climbing) {
        const sp = this._swimPrompt; if (this.time - sp.t > 0.4) { sp.t = this.time; sp.v = !!this.swim.exitSpot(p.pos.x, p.pos.z, this.swim.surface, 0, 0); }
        if (sp.v) { ptxt = 'Climb out'; pkey = 'Space'; }
      }
    } else if (this.glide.active) {
      out.drive = this.glide.tick(dt, inp, this.hour); out.follow = out.drive;
    } else {
      const falling = p.mode === 'walk' && !p.grounded && vyOf(p) < 0 && this.glide.fallTop - p.pos.y > 6;
      if (this.glide.watch(dt, G || (F && falling), SP)) out.drive = true;
      else if (this.swim.watch(dt)) out.drive = true;
      else {
        const seat = this.seats.nearestSeat(p), spot = seat ? null : this.seats.nearSpot(p);
        const walking = p.mode === 'walk' && p.grounded && !this.photo.active && this.playing();
        if (F && walking) { if (seat) this.seats.sit(seat); else if (spot) this.seats.hang([spot.x - 2.2, spot.z], [spot.x + 2.2, spot.z], spot.rest_text); }
        if (H && !this.photo.active) this.seats.hammockKey();
        if (this.seats.seated) out.drive = true;
        else {
          hnear = this.seats.hammockNear(p, this.time);
          if (walking && seat) { ptxt = 'Sit'; this.wantsF = true; }
          else if (walking && spot) { ptxt = 'Hang a hammock  -  ' + spot.name; this.wantsF = true; }
          else if (hnear && p.mode === 'walk') { ptxt = 'Hang a hammock'; pkey = 'H'; }
          if (falling) { ptxt = 'Deploy paraglider'; pkey = 'G'; this.wantsF = true; }
          else if (p.mode === 'walk' && p.grounded && !ptxt) { const l = this._launch; if (this.time - l.t > 0.4) { l.t = this.time; l.v = this.glide.nearLaunch(p.pos.x, p.pos.y, p.pos.z); } if (l.v) { ptxt = 'Jump to launch the paraglider'; pkey = 'Space'; } }
        }
      }
    }
    const ext = this.ext && this.ext.prompt ? this.ext : null;   // story/: the F prompt of a resident / menu / plaque wins over the sit prompt
    this.ui.setPrompt(this.photo.active ? '' : ext ? ext.prompt : ptxt, ext ? ext.promptKey : pkey);
    this.ui.setHammockNear(this.seats.seated ? false : hnear);
    // route line, HUD, spots, sightings, wildlife
    this.ui.setLoop(this.photo.active ? '' : this.loop.update(dt, p, p.mode));
    this.spots.update(dt, p);
    this.sightings.update(dt, p, this.camera);
    if (this.wildlife) this.wildlife.update(dt, p.pos.x, p.pos.z);
    p.parked = this.busy;
    if (F) { this.fAge = (this.fAge || 0) + dt; if (wasBusy || this.busy || this.fAge > 0.3) { this.input.edges.delete('KeyF'); this.fAge = 0; } } else this.fAge = 0;   // unhandled F stays for other handlers, but never goes stale
    this.anyKey = false; this.anyPointer = false;
    this.stat.frames++; this.stat.ms += performance.now() - t0;
    return out;
  }
  // after main's follow camera: seated camera / glider chase distance. Returns true when it moved the camera.
  postCamera(camera, dt, fcam) {
    if (!this.enabled) return false;
    if (this.glide.active && fcam) {
      const P = fcam.pivot, d = fcam.dir, L = 15, x = P[0] + d[0] * L, z = P[2] + d[2] * L, y = Math.max(P[1] + d[1] * L, this.hf.at(x, z) + 1.5);
      camera.position.set(x, y, z); camera.lookAt(P[0], P[1] + 1.2, P[2]); return true;
    }
    return this.seats.postCamera(camera, dt);
  }
  // debug / tests
  teleport(x, z, y = null) { const p = this.player; p.place(x, z, p.heading); if (y !== null) { p.sim.y = y; p.syncPos(); p.applyTransform(); } }
  status() { return { busy: this.busy, swim: this.swim.swimming, climbing: this.swim.climbing, glide: this.glide.active, seated: this.seats.kind, hammock: !!this.seats.hammock, prompt: this.ui.promptText, loopNext: this.loop.next, spots: Object.keys(this.journal.spots), species: Object.keys(this.journal.species) }; }
}

function labelSprite(text) {
  const c = document.createElement('canvas'); c.width = 512; c.height = 64; const g = c.getContext('2d');
  g.fillStyle = '#1d2620d0'; g.beginPath(); g.roundRect(4, 8, 504, 48, 24); g.fill(); g.fillStyle = '#f3ead2'; g.font = '600 26px system-ui,sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(text, 256, 33, 480);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
  const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: t, transparent: true, depthWrite: false, fog: true })); s.scale.set(6, 0.75, 1); s.frustumCulled = false; return s;
}
