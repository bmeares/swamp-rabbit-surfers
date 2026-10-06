// Touch controls (Godot ui/touch_controls.gd): a floating left virtual stick (move), a drag anywhere else to look, and round thumb buttons
// inside the safe area: Use / Jump / Sprint / Wheels in an arc at the bottom right, Map / Photo / Pause chips at the top right.
// Jetpack: one power button (hold = climb, release = gravity descends; the stick flies). Bell and Hammock buttons appear only when
// wanted: hammock through the 'srs:hammock-near' {near} event from the interact module, bell/photo via 'srs:feature' {bell:true,photo:true}.
// Everything feeds the same Input object the keyboard does (stick, tbtn, edges, lookX/lookY), so game code is unchanged.
import { ICON } from './icons.js';

const STICK_R = 56, DEAD = 0.14;
const WHEELS = ['bike', 'ebike', 'trishaw', 'skates'];

export class TouchControls {
  constructor(root, ui) {
    this.ui = ui; this.on = false; this.floating = false; this.held = {}; this.stickId = -1; this.lookId = -1; this.feat = { bell: false, photo: false }; this.hammock = false; this.mode = '';
    const el = this.el = document.createElement('div'); el.id = 'touch';
    el.innerHTML = `<div class="look"></div>
      <div id="stick"><div class="k"></div></div>
      <button class="tb" id="tb-use" data-k="use" aria-label="Use">${ICON.tap}</button>
      <button class="tb" id="tb-jump" data-k="jump" aria-label="Jump">${ICON.jump}</button>
      <button class="tb" id="tb-sprint" data-k="sprint" aria-label="Sprint">${ICON.sprint}</button>
      <button class="tb" id="tb-mode" data-k="mode" aria-label="Switch wheels">${ICON.wheels}</button>
      <button class="tb gone" id="tb-down" data-k="down" aria-label="Throttle down"><svg viewBox="0 0 24 24"><path d="M5 10l7 7 7-7"/><path d="M4 4h16"/></svg></button>
      <button class="tb gone" id="tb-bell" data-k="bell" aria-label="Bell">${ICON.bell}</button>
      <button class="tb gone" id="tb-hammock" data-k="hammock" aria-label="Hammock">${ICON.hammock}</button>
      <button class="tb chipb gone" id="tb-photo" data-k="photo" aria-label="Photo">${ICON.photo}</button>
      <button class="tb chipb" id="tb-map" data-k="map" aria-label="Map">${ICON.map}</button>
      <button class="tb chipb" id="tb-pause" data-k="pause" aria-label="Pause">${ICON.pause}</button>`;
    root.appendChild(el);
    this.lookEl = el.querySelector('.look'); this.stickEl = el.querySelector('#stick'); this.knob = el.querySelector('.k');
    this.btn = {}; el.querySelectorAll('.tb').forEach(b => this.btn[b.dataset.k] = b);
    addEventListener('srs:hammock-near', e => this.setHammock(!!e.detail?.near));
    addEventListener('srs:feature', e => { Object.assign(this.feat, e.detail || {}); this.refresh(); });
  }
  attach(ctx) {
    this.ctx = ctx; this.input = ctx.input;
    const el = this.el, look = this.lookEl;
    const home = () => { const r = this.stickEl.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; };
    this.home = home; this.sc = home();
    look.addEventListener('pointerdown', e => {
      if (!this.ui.playing) return;
      look.setPointerCapture(e.pointerId);
      const h = home();
      if (this.stickId < 0 && e.clientX < innerWidth * 0.42 && e.clientY > innerHeight * 0.3) {
        this.stickId = e.pointerId; this.floating = Math.hypot(e.clientX - h[0], e.clientY - h[1]) > STICK_R * 0.5; this.sc = this.floating ? [e.clientX, e.clientY] : h;
        this.placeStick(); this.stickEl.classList.add('on'); this.stick(e.clientX, e.clientY);
      } else if (this.lookId < 0) { this.lookId = e.pointerId; this.lx = e.clientX; this.ly = e.clientY; }
      e.preventDefault();
    });
    look.addEventListener('pointermove', e => {
      if (e.pointerId === this.stickId) this.stick(e.clientX, e.clientY);
      else if (e.pointerId === this.lookId) {
        const g = 1.4 * (this.ctx.getSettings().lookSens / 0.5);
        this.input.lookX += (e.clientX - this.lx) * g; this.input.lookY += (e.clientY - this.ly) * g; this.lx = e.clientX; this.ly = e.clientY; this.input.lastLook = performance.now();
      }
    });
    const end = e => {
      if (e.pointerId === this.stickId) { this.stickId = -1; this.floating = false; this.placeStick(); this.sc = home(); this.stickEl.classList.remove('on'); this.setStick(0, 0); }
      if (e.pointerId === this.lookId) this.lookId = -1;
    };
    look.addEventListener('pointerup', end); look.addEventListener('pointercancel', end);
    for (const k in this.btn) {
      const b = this.btn[k];
      b.addEventListener('pointerdown', e => { e.preventDefault(); e.stopPropagation(); b.setPointerCapture(e.pointerId); this.press(k, true); });
      const up = () => this.press(k, false); b.addEventListener('pointerup', up); b.addEventListener('pointercancel', up); b.addEventListener('lostpointercapture', up);
      b.addEventListener('contextmenu', e => e.preventDefault());
    }
    addEventListener('resize', () => { if (this.stickId < 0) { this.floating = false; this.placeStick(); this.sc = home(); } });
  }
  enable(on) {
    if (on === this.on) return; this.on = on; document.body.classList.toggle('touch', on);
    if (on) { this.sc = this.home?.() || [0, 0]; this.refresh(); }
    else this.releaseAll();
  }
  placeStick() {   // the ring floats to where the thumb lands (Godot: stick_c), and springs home on release
    const s = this.stickEl.style;
    if (this.floating) { s.left = (this.sc[0] - 56) + 'px'; s.top = (this.sc[1] - 56) + 'px'; s.bottom = 'auto'; } else { s.left = s.top = s.bottom = ''; }
    this.setStick(0, 0, true);
  }
  stick(px, py) {
    let dx = (px - this.sc[0]) / STICK_R, dy = (py - this.sc[1]) / STICK_R;
    const m = Math.hypot(dx, dy); if (m > 1) { dx /= m; dy /= m; }
    // the knob is drawn around the ring's home so it never leaves the ring, even when the stick floated elsewhere
    const kx = dx * STICK_R * 0.62, ky = dy * STICK_R * 0.62; this.knob.style.transform = `translate(${kx}px,${ky}px)`;
    const mm = Math.hypot(dx, dy), k = mm > 0 ? Math.max(0, Math.min(1, (mm - DEAD) / (1 - DEAD))) / mm : 0;
    this.setStick(dx * k, dy * k);
  }
  setStick(x, y, reset) { if (reset) this.knob.style.transform = ''; this.input.stick.x = x; this.input.stick.y = -y; }
  press(k, down) {
    if (!!this.held[k] === down) return; this.held[k] = down; this.btn[k].classList.toggle('held', down);
    const I = this.input; if (!I) return;
    switch (k) {
      case 'use': if (down) { I.edges.add('KeyF'); I.keys.add('KeyF'); } else I.keys.delete('KeyF'); break;   // Use == the F key (edge + held)
      case 'jump': I.tbtn.up = down; if (down) I.edges.add('Space'); break;       // plane: throttle up; jetpack: the power button
      case 'sprint': I.tbtn.run = down; if (down) I.edges.add('TouchRun'); break; // plane: gear
      case 'down': I.tbtn.down = down; break;                                     // plane: throttle down
      case 'mode': I.tbtn.mode = down; if (down) I.edges.add('TouchMode'); break; // tap = next ride, hold = picker
      case 'bell': if (down) I.edges.add('KeyB'); break;
      case 'hammock': if (down) I.edges.add('KeyH'); break;
      case 'photo': if (down) I.edges.add('KeyP'); break;
      case 'map': if (down) this.ui.toggleMap(); break;
      case 'pause': if (down) this.ui.pause(); break;
    }
  }
  releaseAll() {
    for (const k in this.held) if (this.held[k]) this.press(k, false);
    this.stickId = this.lookId = -1; this.stickEl.classList.remove('on'); this.input && this.setStick(0, 0, true);
    if (this.input) { const t = this.input.tbtn; t.down = t.mode = t.up = t.run = false; this.input.keys.delete('KeyF'); }
  }
  setHammock(near) { if (near === this.hammock) return; this.hammock = near; this.refresh(); }
  refresh() {
    const wheels = WHEELS.includes(this.mode);
    const use = !!this.ui.hud.s.prompt;
    this.btn.use.classList.toggle('gone', !use);
    this.btn.bell.classList.toggle('gone', !(this.feat.bell && wheels && !use));
    this.btn.hammock.classList.toggle('gone', !this.hammock || use || wheels);
    this.btn.photo.classList.add('gone');
    this.btn.down.classList.toggle('gone', this.mode !== 'plane');
    const jet = this.mode === 'jetpack', j = this.btn.jump;
    if (j.dataset.jet !== String(jet)) { j.dataset.jet = jet; j.innerHTML = jet ? ICON.jet : ICON.jump; j.setAttribute('aria-label', jet ? 'Jetpack power' : 'Jump'); }
  }
  // per frame
  frame() {
    if (!this.on) return;
    const m = this.ctx.player.mode;
    this.mode = m; this.refresh();
    this.el.style.visibility = this.ui.playing ? '' : 'hidden';
  }
}
