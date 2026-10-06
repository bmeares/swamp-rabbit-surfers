// Keyboard / mouse / touch input. poll() -> {mx,my (right,fwd), thr (W/S only), pitch (plane), yaw (Q/E), up/jump, jumpPressed, down/jetDown, sprint,
//  gearPressed, bellPressed, tabDown, edges (codes pressed this frame), orbit, lookX, lookY}. Tab is NOT an edge: the mode controller in
//  player.js turns tap / hold / release into cycle vs picker (game/player/player.gd _mode_input).
import { typing } from './ui/hotkeys.js';

export class Input {
  constructor(canvas, hudEl) {
    this.keys = new Set(); this.edges = new Set();
    this.mx = 0; this.my = 0; this.lookX = 0; this.lookY = 0; this.lastLook = -99;
    this.stick = { x: 0, y: 0 }; this.tbtn = { up: false, down: false, run: false, mode: false };
    this.tabKey = false; this.tabEv = []; this.tabState = false;
    this.touch = false;
    addEventListener('keydown', e => {
      if (typing() && e.code !== 'Escape') return;          // hotkey gate while typing in a text field (ui/hotkeys.js)
      if (e.code === 'Tab' || e.code === 'Space') e.preventDefault();
      if (e.code === 'Tab') { if (!e.repeat) this.tabEv.push(1); return; }
      if (!this.keys.has(e.code)) this.edges.add(e.code);
      this.keys.add(e.code);
    });
    addEventListener('keyup', e => { if (e.code === 'Tab') this.tabEv.push(0); this.keys.delete(e.code); });
    addEventListener('blur', () => { this.keys.clear(); if (this.tabState) this.tabEv.push(0); });
    let drag = false;
    canvas.addEventListener('pointerdown', e => { if (e.pointerType === 'touch') return; drag = true; canvas.setPointerCapture(e.pointerId); });
    canvas.addEventListener('pointerup', e => { drag = false; });
    canvas.addEventListener('pointermove', e => {
      if (e.pointerType === 'touch') return;
      if (drag || document.pointerLockElement === canvas) { this.lookX += e.movementX; this.lookY += e.movementY; this.lastLook = performance.now(); }
    });
    canvas.addEventListener('dblclick', () => canvas.requestPointerLock?.());
    canvas.addEventListener('contextmenu', e => e.preventDefault());
    this.setupTouch(canvas);
  }
  setupTouch(canvas) {
    const isTouch = matchMedia('(pointer: coarse)').matches || 'ontouchstart' in window || /[?&]touch=1/.test(location.search);
    if (!isTouch) return;
    if (!document.getElementById('b-up')) return;           // touch controls are built by ui/touch.js (same tbtn / stick / edges contract)
    this.touch = true;
    const ui = document.getElementById('touch'); ui.style.display = 'block';
    const stickEl = document.getElementById('stick'), knob = document.getElementById('knob');
    let sid = null, sx = 0, sy = 0;
    stickEl.addEventListener('pointerdown', e => { sid = e.pointerId; stickEl.setPointerCapture(sid); const r = stickEl.getBoundingClientRect(); sx = r.left + r.width / 2; sy = r.top + r.height / 2; });
    stickEl.addEventListener('pointermove', e => {
      if (e.pointerId !== sid) return;
      let dx = (e.clientX - sx) / 55, dy = (e.clientY - sy) / 55; const l = Math.hypot(dx, dy); if (l > 1) { dx /= l; dy /= l; }
      this.stick.x = dx; this.stick.y = -dy; knob.style.transform = `translate(${dx * 40}px,${dy * 40}px)`;
    });
    const end = e => { if (e.pointerId === sid) { sid = null; this.stick.x = this.stick.y = 0; knob.style.transform = ''; } };
    stickEl.addEventListener('pointerup', end); stickEl.addEventListener('pointercancel', end);
    let lid = null, lx = 0, ly = 0;
    canvas.addEventListener('pointerdown', e => { if (e.pointerType !== 'touch') return; lid = e.pointerId; lx = e.clientX; ly = e.clientY; canvas.setPointerCapture(lid); });
    canvas.addEventListener('pointermove', e => { if (e.pointerId !== lid) return; this.lookX += (e.clientX - lx) * 1.4; this.lookY += (e.clientY - ly) * 1.4; lx = e.clientX; ly = e.clientY; this.lastLook = performance.now(); });
    canvas.addEventListener('pointerup', e => { if (e.pointerId === lid) lid = null; });
    const bind = (id, on) => { const b = document.getElementById(id); b.addEventListener('pointerdown', e => { e.preventDefault(); on(true); }); b.addEventListener('pointerup', () => on(false)); b.addEventListener('pointercancel', () => on(false)); };
    bind('b-up', v => { this.tbtn.up = v; if (v) this.edges.add('Space'); });
    bind('b-down', v => this.tbtn.down = v);
    bind('b-run', v => { this.tbtn.run = v; if (v) this.edges.add('TouchRun'); });
    bind('b-mode', v => { this.tbtn.mode = v; if (v) this.edges.add('TouchMode'); });          // tap = next ride, hold = picker
  }
  edge(code) { const r = this.edges.has(code); this.edges.delete(code); return r; }
  // relabel the touch buttons for the current ride (jetpack: one POWER button; plane: throttle up/down + gear)
  setTouchLayout(mode) {
    if (!this.touch) return;
    const $ = (id) => document.getElementById(id), up = $('b-up'), dn = $('b-down'), run = $('b-run');
    const L = { jetpack: ['POWER', null, 'RUN'], plane: ['THR +', 'THR -', 'GEAR'] }[mode] || ['JUMP', null, 'RUN'];
    up.textContent = L[0]; dn.style.display = L[1] ? '' : 'none'; if (L[1]) dn.textContent = L[1]; run.textContent = L[2];
    run.style.display = '';
  }
  gamepad(dt) {
    const pad = Array.from(navigator.getGamepads?.() || []).find(p => p?.connected && p.mapping === 'standard');
    const pressed = i => !!pad?.buttons[i]?.pressed;
    const prior = this._padButtons || [];
    const ui = window.__srs?.ui;
    const mappings = [[0, 'Space'], [1, 'Escape'], [2, 'KeyF'], [3, 'Tab'], [4, 'KeyQ'], [5, 'KeyE'], [9, 'Escape'], [8, 'KeyM'], [10, 'ShiftLeft'], [11, 'KeyP'], [12, 'KeyJ'], [13, 'KeyC']];
    for (const [i, code] of mappings) {
      const down = pressed(i);
      if (down === !!prior[i]) continue;
      if (code === 'Tab') { if (ui?.playing) this.tabEv.push(down ? 1 : 0); continue; }
      if (down && i === 0 && ui && !ui.playing && document.activeElement?.tagName === 'BUTTON') { document.activeElement.click(); continue; }
      window.dispatchEvent(new KeyboardEvent(down ? 'keydown' : 'keyup', { code, key: code === 'Escape' ? 'Escape' : code === 'Space' ? ' ' : code.replace('Key', ''), bubbles: true }));
    }
    if (ui && !ui.playing && (pressed(12) && !prior[12] || pressed(13) && !prior[13])) {
      const buttons = [...document.querySelectorAll('button')].filter(b => !b.disabled && b.getClientRects().length);
      const index = buttons.indexOf(document.activeElement), direction = pressed(12) ? -1 : 1;
      buttons[(index + direction + buttons.length) % buttons.length]?.focus();
    }
    this._padButtons = pad ? pad.buttons.map(b => b.pressed) : [];
    const axis = i => { const value = pad?.axes[i] || 0; return Math.abs(value) < .18 ? 0 : Math.sign(value) * (Math.abs(value) - .18) / .82; };
    this.lookX += axis(2) * 420 * dt; this.lookY += axis(3) * 420 * dt;
    const trigger = (pad?.buttons[7]?.value || 0) - (pad?.buttons[6]?.value || 0);
    return { x: axis(0), y: trigger || -axis(1), pitch: axis(3) };
  }
  poll(dt = 1 / 60) {
    const pad = this.gamepad(Math.min(dt, .1));
    const k = this.keys, now = (c) => k.has(c) ? 1 : 0;
    let x = now('KeyD') + now('ArrowRight') - now('KeyA') - now('ArrowLeft');
    let y = now('KeyW') + now('ArrowUp') - now('KeyS') - now('ArrowDown');
    const thrKeys = now('KeyW') - now('KeyS');
    const pitchKeys = now('ArrowDown') - now('ArrowUp');          // Godot: Down = pitch up (pull back), Up = pitch down
    const sx = this.stick.x, sy = this.stick.y;
    x += sx + pad.x; y += sy + pad.y;
    const l = Math.hypot(x, y); if (l > 1) { x /= l; y /= l; }
    const clampv = (v) => v < -1 ? -1 : v > 1 ? 1 : v;
    if (!!this.tbtn.mode !== !!this._tm) { this._tm = !!this.tbtn.mode; this.tabEv.push(this._tm ? 1 : 0); }   // touch MODE button (ui/touch.js sets tbtn.mode)
    if (this.tabEv.length) this.tabState = this.tabEv.shift() === 1;   // one Tab transition per poll so a same-frame tap is still seen
    const jump = k.has('Space') || this.tbtn.up;
    // edges owned by the mode controller are consumed here (KeyN / F3 stay for main.js)
    const edges = new Set();
    for (const c of ['Space', 'KeyG', 'KeyB', 'TouchRun', 'TouchMode', 'ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown', 'Enter', 'Escape', 'Digit1', 'Digit2', 'Digit3', 'Digit4', 'Digit5', 'Digit6', 'Digit7']) if (this.edges.delete(c)) edges.add(c);
    const jumpPressed = edges.has('Space');
    const r = { mx: x, my: y, thr: clampv(thrKeys + pad.y + (this.tbtn.up ? 1 : 0) - (this.tbtn.down ? 1 : 0)), pitch: clampv(pitchKeys - sy + pad.pitch),
      yaw: now('KeyQ') - now('KeyE'), up: jump, jump, jumpPressed,
      down: k.has('ControlLeft') || k.has('ControlRight') || k.has('KeyC') || this.tbtn.down, jetDown: k.has('ControlLeft') || k.has('ControlRight') || k.has('KeyC'),
      sprint: k.has('ShiftLeft') || k.has('ShiftRight') || this.tbtn.run,
      gearPressed: edges.has('KeyG') || edges.has('TouchRun'), bellPressed: edges.has('KeyB'),
      tabDown: this.tabState, edges, keyF: k.has('KeyF'), tapMode: edges.has('TouchMode'), layout: (m) => this.setTouchLayout(m),
      orbit: now('KeyE') - now('KeyQ'), lookX: this.lookX, lookY: this.lookY, lastLook: this.lastLook, stickX: sx, stickY: sy };
    this.lookX = this.lookY = 0;
    return r;
  }
}
