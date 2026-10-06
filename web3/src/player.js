// The rider: procedural rig per travel mode + the simulation in modes/physics.js (port of game/player/player.gd).
// API used by main.js: pos, mode, speed, heading, place(), setMode(), cycleMode(), setPose(), update(dt, inp), loadRig().
// New: sim (raw state), freePlay, obst (crowd.obst = player.obst), onCrash / onStuck / onBell, ui, selectVehicle(id).
import * as THREE from 'three';
import { createSim, step, setMode as simSetMode, MODES as SPEC, MODE_IDS, C, moveToward } from './modes/physics.js';
import { buildRig } from './modes/vehicles.js';
import { Obstacles } from './modes/obstacles.js';
import { ModeUI } from './modes/ui.js';

const hypot2 = Math.hypot;
export const MODES = MODE_IDS.filter(m => m !== 'plane');
export { MODE_IDS };
const RAD = Math.PI / 180;
const lerp = (a, b, t) => a + (b - a) * t;

export class Player {
  constructor(scene, world) {
    this.world = world;
    this.sim = createSim();
    this.pos = new THREE.Vector3(); this.vel = new THREE.Vector3();
    this.group = new THREE.Group(); scene.add(this.group); this.group.rotation.order = 'YXZ';
    this.rigs = {}; this.phase = 0; this.wheelSpin = 0;
    this.obst = new Obstacles();
    this.allowed = new Set(MODES);
    this.blocked = () => false;               // other UI (map, menus, dialogs) can veto vehicle selection
    this.onCrash = null; this.onStuck = null; this.onBell = null; this.onMode = null;
    this.parked = false;
    let fp = false; try { fp = /[?&]free=1/.test(location.search) || localStorage.getItem('srs.freeplay') === '1'; } catch { /* private mode */ }
    this.setFreePlay(fp);
    this.armed = false; this.hold = 0; this.prevTab = false; this.prevF = false;
    this.lastSafe = [0, 0, 0, 0]; this.safeT = 0; this.planeSpawn = null; this.lean = 0; this.jetPower = false;
    this.env = {
      groundAt: (x, z, y) => this.world.groundAt(x, z, y),
      collide: (x, z, r, y, out) => this.world.collide(x, z, r, y, out),
      pushOut: (x, z, r, y, out) => this.obst.pushOut(x, z, r, y, out),
    };
    this.ui = new ModeUI(this);
    this.tmpIn = { throttle: 0, steer: 0, jump: false, jumpPressed: false, sprint: false, jetDown: false, gearPressed: false, pitch: 0, yaw: 0 };
    this.setMode('bike');
  }
  get mode() { return this.sim.mode; }
  get speed() { return this.sim.speed; }
  get heading() { return this.sim.heading; }
  set heading(h) { this.sim.heading = h; }
  get grounded() { return this.sim.onFloor; }
  get stamina() { return this.sim.stamina; }
  get fuel() { return this.sim.fuel; }
  setFreePlay(on) {
    this.freePlay = !!on; this.sim.freePlay = this.freePlay;
    try { localStorage.setItem('srs.freeplay', on ? '1' : '0'); } catch { /* ignore */ }
  }
  setAllowed(list) { this.allowed = new Set(list); }

  loadRig(mode) {
    if (mode === 'plane' && !this.rigs.plane && !this.freePlay && !this.allowed.has('plane')) return Promise.resolve();
    if (!this.rigs[mode]) {
      const rig = this.rigs[mode] = buildRig(mode);
      rig.root.visible = this.sim.mode === mode; this.group.add(rig.root);
    }
    if (!this._rest) { this._rest = true; ['walk', 'skates', 'ebike', 'trishaw', 'jetpack', 'plane'].forEach((m, i) => setTimeout(() => this.loadRig(m), 200 * (i + 1))); }
    return Promise.resolve();
  }
  place(x, z, heading) {
    const s = this.sim;
    s.x = x; s.z = z; s.y = this.world.groundAt(x, z, 1e3); s.heading = heading; s.speed = 0; s.vy = 0; s.onFloor = true; s.stepSmooth = 0;
    this.lastSafe = [x, s.y, z, heading]; this.syncPos(); this.applyTransform();
  }
  setMode(m) {
    const s = this.sim;
    if (m === 'plane' && !this.rigs.plane) this.loadRig('plane');
    if (!this.rigs[m]) this.loadRig(m);
    const was = s.mode; simSetMode(s, m);
    for (const k in this.rigs) this.rigs[k].root.visible = k === m;
    this.ui.toast && this.onMode && this.onMode(m, was);
    this.phase = 0; this._tl = null;
  }
  cycleMode() { const p = this.pool(); if (p.length) this.selectVehicle(p[(p.indexOf(this.mode) + 1) % p.length]); }
  pool() { return MODES.filter(m => this.freePlay || this.allowed.has(m)); }
  canSelect() { return !this.parked && this.sim.mode !== 'plane' && !this.blocked(); }
  choices() { return MODE_IDS.map(id => ({ id, available: this.freePlay || this.allowed.has(id), current: id === this.mode })); }
  pickVehicle(id) { const ok = this.selectVehicle(id); this.armed = false; this.ui.close(); return ok; }
  selectVehicle(id) {
    if (!this.canSelect() || !SPEC[id]) return false;
    if (id === 'plane') { if (!this.freePlay && !this.allowed.has('plane')) { if (this.onLocked) this.onLocked('plane'); else this.ui.toast('The plane is locked. Turn on free play (?free=1).'); return false; } return this.spawnPlane(); }
    if (!this.freePlay && !this.allowed.has(id)) { if (this.onLocked) this.onLocked(id); return false; }   // onLocked: story shops say where to get it
    this.setMode(id); return true;
  }
  // ---- plane: a clear takeoff run near the rider (player.gd plane_requested / main._spawn_free_plane) ----
  runClear(x, z, h, len = 260) {
    const w = this.world, fx = Math.sin(h), fz = -Math.cos(h), g0 = w.groundAt(x, z, 1e3), o = [0, 0];
    for (let d = -12; d <= len; d += 8) {
      const px = x + fx * d, pz = z + fz * d, g = w.groundAt(px, pz, 1e3);
      if (Math.abs(g - g0) > 2.5 + Math.max(0, d) * 0.03) return false;
      for (const s of [-7, 0, 7]) { const qx = px - fz * s, qz = pz + fx * s; w.collide(qx, qz, 3, g + 4, o); if (o[0] !== qx || o[1] !== qz) return false; }
    }
    return true;
  }
  spawnPlane() {
    const s = this.sim, ax = s.x, az = s.z; let best = null;
    const ap = this.areas && this.areas.planeSpawn(ax, az);   // areas/airport.js: the real KGMU runway (or the apron stand when the rider is at the airport)
    if (ap) {
      if (this.onTeleport && hypot2(ap.x - ax, ap.z - az) > 250) this.onTeleport(ap.x, ap.z, ap.heading);
      this.loadRig('plane'); s.x = ap.x; s.z = ap.z; s.y = this.world.groundAt(ap.x, ap.z, 1e3); s.heading = ap.heading; s.speed = 0; s.vy = 0; s.onFloor = true;
      this.setMode('plane'); this.planeSpawn = [s.x, s.y, s.z, s.heading];
      this.ui.toast(ap.where === 'runway' ? 'KGMU runway. Throttle W, then pull back (Down arrow) at 25 m/s. Land under 3 m/s, gear down (G).' : 'KGMU apron. Follow the yellow taxi lines to the runway, then throttle up.', 7);
      this.syncPos(); return true;
    }
    const hs = [s.heading, s.heading + Math.PI / 2, s.heading - Math.PI / 2, s.heading + Math.PI];
    for (let i = 0; i < 90 && !best; i++) {
      const r = i === 0 ? 0 : Math.sqrt(i) * 30, a = i * 2.39996, x = ax + Math.cos(a) * r, z = az + Math.sin(a) * r;
      const cand = i === 0 ? hs : [0, 1, 2, 3, 4, 5, 6, 7].map(k => k * Math.PI / 4 + a);
      for (const h of cand) if (this.runClear(x, z, h)) { best = [x, z, h]; break; }
    }
    if (!best) { this.ui.toast('No clear runway nearby. Move to open ground.'); return false; }
    this.loadRig('plane');
    s.x = best[0]; s.z = best[1]; s.y = this.world.groundAt(best[0], best[1], 1e3); s.heading = best[2]; s.speed = 0; s.vy = 0; s.onFloor = true;
    this.setMode('plane'); this.planeSpawn = [s.x, s.y, s.z, s.heading];
    this.ui.toast('Throttle W/S, pitch Up/Down arrows, roll A/D, yaw Q/E, gear G. F to get out when stopped.', 6);
    this.syncPos(); return true;
  }
  exitPlane() {
    const s = this.sim;
    if (!(s.onFloor && Math.abs(s.speed) < 3)) { this.ui.toast('Land and stop before getting out.'); return; }
    const h = s.heading;
    s.x += -Math.cos(h) * 6; s.z += -Math.sin(h) * 6; s.y = this.world.groundAt(s.x, s.z, 1e3) + 0.2; s.onFloor = false; s.speed = 0; s.pitch = s.roll = 0;
    this.setMode('walk');
  }
  // ---- Tab: tap = next ride, hold (>= 0.25 s) = picker; release selects (player.gd _mode_input) ----
  modeInput(dt, inp) {
    const ui = this.ui;
    if (!this.canSelect()) { this.armed = false; this.hold = 0; if (ui.open) ui.close(); this.prevTab = inp.tabDown; return; }
    const tab = inp.tabDown;
    if (tab && !this.prevTab) { this.armed = true; this.hold = 0; }
    if (this.armed && tab) { this.hold += dt; if (this.hold >= 0.25 && !ui.open) ui.openPicker(this.choices()); }
    if (this.armed && !tab && this.prevTab) {
      if (ui.open) { const id = ui.selectedId(); ui.close(); if (id && id !== this.mode) this.selectVehicle(id); }
      else this.cycleMode();
      this.armed = false; this.hold = 0;
    }
    this.prevTab = tab;
    if (ui.open) {
      const e = inp.edges;
      if (e.has('ArrowDown') || e.has('ArrowRight')) ui.nav(1); else if (e.has('ArrowUp') || e.has('ArrowLeft')) ui.nav(-1);
      if (e.has('Enter')) { this.pickVehicle(ui.selectedId()); }
    } else for (let i = 0; i < MODE_IDS.length; i++) if (inp.edges.has('Digit' + (i + 1))) this.selectVehicle(MODE_IDS[i]);
  }
  syncPos() { const s = this.sim; this.pos.set(s.x, s.y, s.z); this.vel.set(s.vx, s.vy, s.vz); }
  applyTransform() {
    const s = this.sim, g = this.group;
    g.position.set(s.x, s.y + s.stepSmooth, s.z);
    g.rotation.y = -s.heading;
    if (s.mode === 'plane') { g.rotation.x = s.pitch; g.rotation.z = s.roll; }
    else if (s.mode === 'jetpack') { g.rotation.x = s.visPitch; g.rotation.z = s.visBank; }
    else { g.rotation.x = 0; g.rotation.z = s.mode === 'walk' || s.mode === 'trishaw' ? 0 : this.lean; }
  }
  update(dt, inp) {
    const s = this.sim;
    // external teleports (main.js ?alt=, other systems moving pos)
    if (this.pos.x !== s.x || this.pos.y !== s.y || this.pos.z !== s.z) { s.x = this.pos.x; s.y = this.pos.y; s.z = this.pos.z; }
    if (this._tl !== s.mode) { this._tl = s.mode; if (inp.layout) inp.layout(s.mode); }
    this.modeInput(dt, inp);
    const pick = this.ui.open;
    const I = this.tmpIn, plane = s.mode === 'plane';
    I.throttle = pick ? 0 : plane ? inp.thr : inp.my; I.steer = pick ? 0 : inp.mx;
    I.jump = inp.jump; I.sprint = inp.sprint; I.jetDown = inp.jetDown; I.pitch = pick ? 0 : inp.pitch; I.yaw = inp.yaw;
    if (this.parked) { I.throttle = I.steer = 0; }
    const n = Math.max(1, Math.ceil(dt / 0.02)), h = dt / n;
    for (let i = 0; i < n; i++) {
      I.jumpPressed = i === 0 && inp.jumpPressed; I.gearPressed = i === 0 && inp.gearPressed;
      step(s, I, h, this.env);
      if (s.events.crash) this.crash();
      if (s.events.stuck) {
        // A collision is not a teleport. Keep the current pose and let the rider steer away.
        s.speed = 0;
        if (!this._blockedHint || performance.now() - this._blockedHint > 8000) {
          this._blockedHint = performance.now(); this.ui.toast('Path blocked. Steer around, or use Get unstuck in the menu.', 3);
        }
      }
    }
    if (inp.bellPressed && s.mode !== 'walk' && s.mode !== 'jetpack' && s.mode !== 'plane') this.bell();
    if (plane) { const f = inp.keyF; if (f && !this.prevF) this.exitPlane(); this.prevF = f; }
    if (plane && inp.tapMode) this.exitPlane();
    this.safeT += dt;
    if (this.safeT > 0.5 && s.onFloor && s.blockedS === 0 && s.mode !== 'plane') { this.safeT = 0; this.lastSafe = [s.x, s.y, s.z, s.heading]; }
    this.lean = lerp(this.lean, -inp.mx * Math.min(0.35, Math.abs(s.speed) / 25), Math.min(1, dt * 6));
    this.syncPos(); this.applyTransform();
    this.animate(dt, inp);
    this.ui.update(dt, s);
  }
  crash() {
    const s = this.sim, p = this.planeSpawn;
    if (p) { s.x = p[0]; s.y = p[1]; s.z = p[2]; s.heading = p[3]; s.vy = 0; s.onFloor = true; s.pitch = s.roll = 0; s.airborne = false; s.floorY = p[1]; }
    this.ui.toast('Crashed! Touch down under 3 m/s with the gear down.', 4);
    if (this.onCrash) this.onCrash();
  }
  unstick() {
    const s = this.sim, p = this.lastSafe;
    s.x = p[0]; s.y = p[1]; s.z = p[2]; s.speed = 0; s.vy = 0; s.onFloor = true; s.stepSmooth = 0;
    this.ui.toast('Back on the path.', 1.5); if (this.onStuck) this.onStuck();
  }
  bell() {
    const now = performance.now(); if (now - (this._bell || 0) < 400) return; this._bell = now;
    if (this.onBell) this.onBell();
    if (this.realAudio?.enabled) return;
    try {
      const A = this._ac || (this._ac = new (window.AudioContext || window.webkitAudioContext)()), t = A.currentTime;
      for (const [f, d] of [[1760, 0], [2349, 0.09]]) { const o = A.createOscillator(), g = A.createGain(); o.frequency.value = f; o.connect(g); g.connect(A.destination); g.gain.setValueAtTime(0.0001, t + d); g.gain.exponentialRampToValueAtTime(0.16, t + d + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, t + d + 0.5); o.start(t + d); o.stop(t + d + 0.55); }
    } catch { /* no audio */ }
  }
  // bench / cinematic: put the rider on a path pose and animate it as if driving
  setPose(x, y, z, heading, speed, dt) {
    const s = this.sim;
    s.x = x; s.y = y; s.z = z; s.heading = heading; s.speed = speed; s.onFloor = true; s.vx = Math.sin(heading) * speed; s.vz = -Math.cos(heading) * speed; s.throttle = 1; s.vy = 0;
    this.syncPos(); this.applyTransform(); this.animate(dt, { mx: 0, my: 1, sprint: false });
  }

  // ---- cheap procedural animation: walk / run, pedalling, skating stride, jetpack flight, seated pilot ----
  animate(dt, inp) {
    const rig = this.rigs[this.sim.mode]; if (!rig) return;
    const s = this.sim, m = s.mode, sp = Math.abs(s.speed), U = rig.rider.userData, spr = s.sprinting;
    const moving = sp > 0.3;
    if(rig.mixer){
      const name=m==='jetpack'&&!s.onFloor?'fly':m==='skates'&&moving?'skate':['bike','ebike','cargo_bike','trishaw'].includes(m)?(moving?'pedal':'coast'):!s.onFloor?'jump':moving?(spr?'sprint':sp>3.5?'run':'walk'):'idle';
      const action=rig.actions[name]||rig.actions.idle;
      if(action&&rig.activeAction!==action){rig.activeAction?.fadeOut(.15);action.reset().fadeIn(.15).play();rig.activeAction=action;}
      rig.mixer.update(dt);
    }

    if (m === 'plane') {
      rig.prop.rotation.z += (0.3 + s.thr * 60) * dt;
      if (rig.gear) for (const g of rig.gear) { g.visible = s.gearDown || g.rotation.x > -1.4; g.rotation.x = moveToward(g.rotation.x, s.gearDown ? 0 : -1.5, 4 * dt); }
      return;
    }
    if (m === 'walk' || m === 'jetpack') {
      const run = sp > 3.5;
      const hz = m === 'jetpack' ? 1 : run ? Math.min(3.0, sp / 4.6) : Math.max(0.7, sp / 1.7);
      this.phase += dt * hz * 2 * Math.PI * 0.6 * (spr ? 1.15 : 1);
      const ph = this.phase, sn = Math.sin(ph);
      if (m === 'walk') {
        const a = moving ? (run ? 0.95 : 0.6) : 0;
        U.hips.position.y = 0.98 - 0.135 + (moving ? Math.abs(Math.cos(ph)) * (run ? 0.06 : 0.03) : 0);
        U.legL.rotation.x = sn * a; U.legR.rotation.x = -sn * a; U.legL.rotation.z = U.legR.rotation.z = 0;
        U.armL.rotation.x = -sn * a * 0.8 + (run ? 0.6 : 0); U.armR.rotation.x = sn * a * 0.8 + (run ? 0.6 : 0);
        U.torso.rotation.x = spr ? -0.3 : run ? -0.2 : -0.03; U.head.rotation.x = 0;
        if (!s.onFloor && s.vy > 0.5) { U.legL.rotation.x = 0.7; U.legR.rotation.x = -0.4; U.armL.rotation.x = 2.2; U.armR.rotation.x = 2.2; }
      } else {   // jetpack: upright, arms out; when flying forward the whole rig leans (group rotation)
        U.hips.position.y = 0.9; U.torso.rotation.x = s.onFloor ? -0.05 : -0.12; U.head.rotation.x = s.onFloor ? 0 : 0.25;
        U.legL.rotation.x = 0.16 + sn * 0.06; U.legR.rotation.x = 0.1 - sn * 0.06; U.armL.rotation.x = s.onFloor ? 0 : -0.15; U.armR.rotation.x = s.onFloor ? 0 : -0.15;
        const power = !s.onFloor && ((inp.jump && (s.fuel > 0 || s.freePlay)) || s.jetPush > 0.5);
        if (rig.flames) for (const f of rig.flames) { f.visible = power; f.scale.y = 0.7 + Math.random() * 0.6; f.position.y = 0.62 - f.scale.y * 0.05; }
      }
      return;
    }
    const pedalling = (m === 'bike' || m === 'ebike' || m === 'cargo_bike' || m === 'trishaw');
    if (pedalling) {
      const on = s.throttle > 0.1;
      if (on) this.phase += dt * Math.min(2.4, 0.6 + sp / 7) * (spr ? 1.35 : 1) * 2 * Math.PI * 0.5;
      const sw = on ? Math.sin(this.phase) : 0;
      U.hips.position.y = 1.03; U.torso.rotation.x = -0.72; U.head.rotation.x = 0.55;
      U.legL.rotation.x = 0.34 + 0.5 * sw; U.legR.rotation.x = 0.34 - 0.5 * sw; U.legL.rotation.z = U.legR.rotation.z = 0;
      U.armL.rotation.x = 1.25; U.armR.rotation.x = 1.25;
      if (rig.crank) rig.crank.rotation.x = -(on ? this.phase : Math.PI / 2);
      this.wheelSpin += s.speed * dt;
      for (let i = 0; i < rig.wheels.length; i++) rig.wheels[i].rotation.x = -this.wheelSpin / rig.wr[i];
    } else if (m === 'skates') {
      const a = moving ? 0.38 : 0;
      if (moving) this.phase += dt * Math.min(1.6, sp / 5) * 2 * Math.PI * 0.5 * (spr ? 1.35 : 1);
      const sn = Math.sin(this.phase);
      U.hips.position.y = 0.78; U.torso.rotation.x = -0.42; U.head.rotation.x = 0.3;
      U.legL.rotation.x = sn * a + 0.12; U.legR.rotation.x = -sn * a + 0.12; U.legL.rotation.z = 0.06; U.legR.rotation.z = -0.06;
      U.armL.rotation.x = -sn * a * 1.1; U.armR.rotation.x = sn * a * 1.1;
    }
  }
}
