// Keyboard / mouse / touch input -> {mx,my (right,fwd), up, down, sprint, jump edge, tab edge, look dx,dy}
export class Input {
  constructor(canvas, hudEl) {
    this.keys = new Set(); this.edges = new Set();
    this.mx = 0; this.my = 0; this.lookX = 0; this.lookY = 0; this.lastLook = -99;
    this.stick = { x: 0, y: 0 }; this.tbtn = { up: false, down: false, run: false };
    this.touch = false;
    addEventListener('keydown', e => {
      if (e.code === 'Tab' || e.code === 'Space') e.preventDefault();
      if (!this.keys.has(e.code)) this.edges.add(e.code);
      this.keys.add(e.code);
    });
    addEventListener('keyup', e => this.keys.delete(e.code));
    addEventListener('blur', () => this.keys.clear());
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
    bind('b-run', v => this.tbtn.run = v);
    bind('b-mode', v => { if (v) this.edges.add('Tab'); });
  }
  edge(code) { const r = this.edges.has(code); this.edges.delete(code); return r; }
  poll() {
    const k = this.keys;
    let x = (k.has('KeyD') || k.has('ArrowRight') ? 1 : 0) - (k.has('KeyA') || k.has('ArrowLeft') ? 1 : 0);
    let y = (k.has('KeyW') || k.has('ArrowUp') ? 1 : 0) - (k.has('KeyS') || k.has('ArrowDown') ? 1 : 0);
    x += this.stick.x; y += this.stick.y;
    const l = Math.hypot(x, y); if (l > 1) { x /= l; y /= l; }
    const r = { mx: x, my: y, up: k.has('Space') || this.tbtn.up, down: k.has('ControlLeft') || k.has('ControlRight') || k.has('KeyC') || this.tbtn.down,
      sprint: k.has('ShiftLeft') || k.has('ShiftRight') || this.tbtn.run,
      orbit: (k.has('KeyE') ? 1 : 0) - (k.has('KeyQ') ? 1 : 0), lookX: this.lookX, lookY: this.lookY, lastLook: this.lastLook };
    this.lookX = this.lookY = 0;
    return r;
  }
}
