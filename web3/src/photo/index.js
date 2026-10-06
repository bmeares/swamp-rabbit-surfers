// Photo mode (Godot ui/photo_mode.gd; P or the touch Photo chip). The world holds still (ui.overlay pauses it like the map), the HUD hides, and a free camera takes over:
//   orbit (default)  A D orbit the rider, W S tilt, Shift + W S dolly 3-14 m, drag / one finger orbit, wheel / pinch / Z X zoom 24-120 mm
//   free camera (F)  WASD fly (Shift fast), Space / E up, C / Q down, drag / one finger look
//   V filter (Natural, Warm film, Dusk, Vivid, Mono)   N postcard frame (unlocked at hidden spots)   H grid   B edge blur (a depth-of-field feel)   U HUD   Enter save   P / Esc leave
// Enter (or Save) composes the postcard on a canvas (grade, blur, vignette, frame, Fraunces caption, postmark), downloads the PNG, and stores a small thumbnail + metadata in
// Save.mod('postcards') {list} for the journal gallery ('srs:postcard' {meta, thumb} fires too). ix.photo is replaced by this object (same enter / exit / snap / active API).
import './photo.css';
import { setCamHook, installCamHook } from './camhook.js';
import { GRADES, cssFilter, applyGrade, addGrain, vignette, edgeBlur } from './grade.js';
import SPOTS from '../interact/data/spots.json' with { type: 'json' };

const FRAME_ALL = SPOTS.spots.filter(s => s.reward && s.reward.kind === 'frame').map(s => s.reward);
const MM_MIN = 24, MM_MAX = 120;
const fovFor = mm => 2 * Math.atan(12 / mm) * 180 / Math.PI;   // full-frame 24 mm sensor height
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const h = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

export function installPhoto(ui, sr) {
  const ix = sr.interact; if (!ix) return null;
  const p = new PhotoMode(ui, sr, ix); installCamHook(ix); ix.photo = p; return p;
}

export class PhotoMode {
  constructor(ui, sr, ix) {
    this.ui = ui; this.sr = sr; this.ix = ix; this.active = false; this.camera = true; this.saving = false; this.keys = new Set(); this.ptrs = new Map();
    Object.assign(this, { yaw: 0, pitch: 0.22, dist: 6.5, focal: 50, grade: 0, grid: false, frameI: 0, blur: 0, free: false, hud: false, saved: 0 });
    this.fpos = [0, 0, 0]; this.fyaw = 0; this.fpitch = 0; this.t = 0; this.lastFov = 0;
    addEventListener('keydown', e => this.key(e, true), true); addEventListener('keyup', e => this.key(e, false), true);
    addEventListener('blur', () => this.keys.clear());
    ui.addSetting({ tab: 'Game', type: 'action', label: 'Photo mode (P)', where: 'pause', fn: () => { ui.resume(); setTimeout(() => this.enter(), 60); } });
  }
  close() { this.exit(); }
  // ---- frames: the default postcard, then every one unlocked at a hidden spot (journal.frames), then full bleed ----
  frames() { const j = this.ix.journal.frames || []; return [SPOTS.default_frame, ...j.map(id => FRAME_ALL.find(f => f.id === id)).filter(Boolean), { id: 'none', name: 'No frame' }]; }
  frame() { const f = this.frames(); return f[clamp(this.frameI, 0, f.length - 1)]; }
  gradeObj() { return GRADES[this.grade]; }
  place() { const p = this.sr.player.pos; return this.ui.hud.placeAt(p.x, p.z) || this.ix.placeName(p.x, p.z); }
  // ---- enter / leave -----------------------------------------------------------------------------------------------
  enter() {
    if (this.active || this.ui.overlay || !this.ui.ctx) return false;
    const ui = this.ui, ctx = ui.ctx, cam = ctx.camera, pl = ctx.player;
    this.active = true; ui.overlay = this; this.free = false;
    this.playerWasVisible = pl.group.visible; pl.group.visible = this.playerWasVisible && !this.hidePlayer;
    document.body.classList.add('photo'); document.body.classList.toggle('ph-hud', this.hud); ui.touch.releaseAll();
    this.build();
    const px = pl.pos.x, py = pl.pos.y + 1.25, pz = pl.pos.z, ox = cam.position.x - px, oy = cam.position.y - py, oz = cam.position.z - pz, L = Math.hypot(ox, oy, oz) || 6;
    this.dist = clamp(L, 3, 14); this.yaw = Math.atan2(ox, oz); this.pitch = clamp(Math.asin(clamp(oy / L, -1, 1)), -0.15, 1.2); this.focal = clamp(12 / Math.tan(cam.fov * Math.PI / 360), 40, 70);
    this.fpos = [cam.position.x, cam.position.y, cam.position.z]; const d = { x: -ox, y: -oy, z: -oz }; this.fyaw = Math.atan2(d.x, -d.z); this.fpitch = Math.asin(clamp(d.y / L, -1, 1));
    this.frameI = clamp(this.frameI, 0, this.frames().length - 1); this.t = performance.now(); this.lastFov = 0;
    setCamHook((camera) => this.pose(camera)); this.refresh(); this.root.classList.add('on'); this.applyLook();
    return true;
  }
  exit() {
    if (!this.active) return; this.active = false; const ui = this.ui; if (ui.overlay === this) ui.overlay = null;
    ui.ctx.player.group.visible = this.playerWasVisible;
    document.body.classList.remove('photo', 'ph-hud'); this.keys.clear(); this.ptrs.clear(); setCamHook(null);
    const c = document.getElementById('c'); if (c) c.style.filter = '';
    const cam = ui.ctx.camera; cam.fov = ui.ctx.fov(); cam.updateProjectionMatrix();
    this.root?.classList.remove('on');
  }
  // ---- camera -----------------------------------------------------------------------------------------------------------
  pose(camera) {
    if (!this.active) return false;
    const now = performance.now(), dt = clamp((now - this.t) / 1000, 0, 0.1); this.t = now; const K = this.keys, ctx = this.ui.ctx, pl = ctx.player;
    if (!this.saving) {
      const ax = (K.has('KeyD') ? 1 : 0) - (K.has('KeyA') ? 1 : 0), ws = (K.has('KeyS') ? 1 : 0) - (K.has('KeyW') ? 1 : 0), fast = K.has('ShiftLeft') || K.has('ShiftRight');
      if (this.free) {
        const sp = (fast ? 26 : 7) * dt, cy = Math.cos(this.fyaw), sy = Math.sin(this.fyaw), cp = Math.cos(this.fpitch), f = this.fpos;
        f[0] += (sy * cp * -ws + cy * ax) * sp; f[2] += (-cy * cp * -ws + sy * ax) * sp; f[1] += (Math.sin(this.fpitch) * -ws + ((K.has('Space') || K.has('KeyE') ? 1 : 0) - (K.has('KeyC') || K.has('KeyQ') ? 1 : 0))) * sp;
        f[1] = Math.max(f[1], this.ground(f[0], f[2]) + 0.35);
      } else {
        this.yaw -= ax * 1.4 * dt; if (fast) this.dist = clamp(this.dist + ws * 4 * dt, 3, 14); else this.pitch = clamp(this.pitch - ws * 0.9 * dt, -0.15, 1.2);
      }
      const z = (K.has('KeyZ') ? 1 : 0) - (K.has('KeyX') ? 1 : 0); if (z) { this.focal = clamp(this.focal + z * 18 * dt, MM_MIN, MM_MAX); this.syncSliders(); }
    }
    if (this.free) { camera.position.set(this.fpos[0], this.fpos[1], this.fpos[2]); const cp = Math.cos(this.fpitch); camera.lookAt(this.fpos[0] + Math.sin(this.fyaw) * cp, this.fpos[1] + Math.sin(this.fpitch), this.fpos[2] - Math.cos(this.fyaw) * cp); }
    else {
      const px = pl.pos.x, py = pl.pos.y + 1.25, pz = pl.pos.z, cp = Math.cos(this.pitch);
      const x = px + Math.sin(this.yaw) * cp * this.dist, y0 = py + Math.sin(this.pitch) * this.dist, z2 = pz + Math.cos(this.yaw) * cp * this.dist;
      camera.position.set(x, Math.max(y0, this.ground(x, z2) + 0.35), z2); camera.lookAt(px, py, pz);
    }
    const fov = fovFor(this.focal); if (Math.abs(fov - this.lastFov) > 0.01) { this.lastFov = fov; camera.fov = fov; camera.updateProjectionMatrix(); }
    if (now - (this._rt || 0) > 250) { this._rt = now; this.refresh(); }
    return true;
  }
  ground(x, z) { const w = this.ui.ctx.world; return Math.max(this.ui.ctx.hf.at(x, z), w.groundAt ? w.groundAt(x, z, 1e3) : -1e9); }
  // ---- input --------------------------------------------------------------------------------------------------------------
  key(e, down) {
    if (!this.active) return;
    if (!down) { this.keys.delete(e.code); return; }
    if (e.target && /^(INPUT|TEXTAREA)$/.test(e.target.tagName) && e.target.type !== 'range') return;
    if (e.repeat) { if (['Tab', 'Space'].includes(e.code)) e.preventDefault(); return; }
    if (e.code === 'Escape') return;   // ui.js closes the overlay
    if (e.code === 'Tab' || e.code === 'Space') e.preventDefault();
    this.keys.add(e.code);
    switch (e.code) {
      case 'KeyO': this.hidePlayer = !this.hidePlayer; this.ui.ctx.player.group.visible = this.playerWasVisible && !this.hidePlayer; this.refresh(); break;
      case 'KeyP': this.exit(); break;
      case 'Enter': case 'NumpadEnter': this.snap(); break;
      case 'KeyV': this.step('grade', 1); break;
      case 'KeyN': this.step('frame', 1); break;
      case 'KeyH': this.grid = !this.grid; this.applyLook(); break;
      case 'KeyB': this.blur = this.blur > 0 ? 0 : 0.5; this.applyLook(); this.syncSliders(); break;
      case 'KeyU': this.hud = !this.hud; document.body.classList.toggle('ph-hud', this.hud); this.refresh(); break;
      case 'KeyF': this.free = !this.free; if (this.free) { const c = this.ui.ctx.camera; this.fpos = [c.position.x, c.position.y, c.position.z]; const d = new c.position.constructor(); c.getWorldDirection(d); this.fyaw = Math.atan2(d.x, -d.z); this.fpitch = Math.asin(clamp(d.y, -1, 1)); } else this.dist = clamp(this.dist, 3, 14); this.refresh(); break;
    }
    e.stopPropagation();
  }
  step(what, d) {
    if (what === 'grade') this.grade = (this.grade + d + GRADES.length) % GRADES.length;
    else if (what === 'frame') { const n = this.frames().length; this.frameI = (this.frameI + d + n) % n; }
    this.applyLook(); this.refresh();
  }
  // ---- DOM ------------------------------------------------------------------------------------------------------------------
  build() {
    if (this.root) return;
    const root = this.root = h('div', 'ph'); root.id = 'photo';
    root.innerHTML = `<div class="ph-fx ph-dof"></div><div class="ph-fx ph-tint"></div><div class="ph-fx ph-vig"></div><div class="ph-fx ph-grain"></div><div class="ph-fx ph-grid"></div>
      <div class="ph-card"><div class="ph-cap"><b></b><span class="caps"></span></div><div class="ph-pm"></div></div><div class="ph-flash"></div>
      <div class="ph-top"><div class="caps">Photo mode</div><div class="ph-place"></div><div class="ph-meta caps"></div><div class="ph-saved caps"></div></div>
      <div class="ph-keys caps"></div>
      <aside class="ph-panel panel">
        <button class="btn ph-tools chip" type="button">Tools</button>
        <div class="ph-rows">
          <div class="ph-step" data-k="grade"><span class="caps">Filter</span><button type="button" data-d="-1" aria-label="Previous filter">&lsaquo;</button><b></b><button type="button" data-d="1" aria-label="Next filter">&rsaquo;</button></div>
          <div class="ph-step" data-k="frame"><span class="caps">Frame</span><button type="button" data-d="-1" aria-label="Previous frame">&lsaquo;</button><b></b><button type="button" data-d="1" aria-label="Next frame">&rsaquo;</button></div>
          <label class="ph-sl"><span class="caps">Zoom <i class="mm"></i></span><input type="range" class="ph-zoom" min="${MM_MIN}" max="${MM_MAX}" step="1"></label>
          <label class="ph-sl"><span class="caps">Edge blur <i class="bl"></i></span><input type="range" class="ph-blur" min="0" max="100" step="1"></label>
          <div class="ph-tg"><button class="btn chip" type="button" data-t="grid">Grid</button><button class="btn chip" type="button" data-t="free">Free camera</button><button class="btn chip" type="button" data-t="hud">HUD</button><button class="btn chip" type="button" data-t="player">Hide player</button></div>
        </div>
        <div class="ph-act"><button class="btn primary chip ph-save" type="button">Save postcard</button><button class="btn chip ph-done" type="button">Done</button></div>
      </aside>
      <div class="ph-hit"></div>`;
    this.ui.root ??= document.getElementById('ui'); (document.getElementById('ui') || document.body).appendChild(root);
    const $ = s => root.querySelector(s); this.el = { top: $('.ph-place'), meta: $('.ph-meta'), saved: $('.ph-saved'), keys: $('.ph-keys'), zoom: $('.ph-zoom'), blur: $('.ph-blur'), mm: $('.mm'), bl: $('.bl'), card: $('.ph-card'), cap: $('.ph-cap'), pm: $('.ph-pm'), tint: $('.ph-tint'), vig: $('.ph-vig'), grain: $('.ph-grain'), dof: $('.ph-dof'), gridEl: $('.ph-grid'), flash: $('.ph-flash') };
    root.querySelectorAll('.ph-step').forEach(s => s.addEventListener('click', e => { const b = e.target.closest('button'); if (b) this.step(s.dataset.k, +b.dataset.d); }));
    root.querySelector('.ph-tg').addEventListener('click', e => { const b = e.target.closest('button'); if (!b) return; const t = b.dataset.t; if (t === 'player') { this.key({ code: 'KeyO', target: null, repeat: false, stopPropagation() {} }, true); } else if (t === 'grid') { this.grid = !this.grid; this.applyLook(); } else if (t === 'hud') { this.hud = !this.hud; document.body.classList.toggle('ph-hud', this.hud); } else this.key({ code: 'KeyF', target: null, repeat: false, preventDefault() {}, stopPropagation() {} }, true); this.refresh(); });
    this.el.zoom.addEventListener('input', () => { this.focal = +this.el.zoom.value; this.syncSliders(); });
    this.el.blur.addEventListener('input', () => { this.blur = +this.el.blur.value / 100; this.applyLook(); this.syncSliders(); });
    root.querySelector('.ph-save').onclick = () => this.snap(); root.querySelector('.ph-done').onclick = () => this.exit();
    root.querySelector('.ph-tools').onclick = () => root.classList.toggle('open');
    // drag / pinch on the picture
    const hit = $('.ph-hit');
    hit.addEventListener('pointerdown', e => { hit.setPointerCapture(e.pointerId); this.ptrs.set(e.pointerId, { x: e.clientX, y: e.clientY }); this.pd = 0; this.pmy = 0; });
    hit.addEventListener('pointermove', e => {
      const p = this.ptrs.get(e.pointerId); if (!p || this.saving) return; const dx = e.clientX - p.x, dy = e.clientY - p.y; p.x = e.clientX; p.y = e.clientY;
      if (this.ptrs.size === 1) { if (this.free) { this.fyaw += dx * 0.005; this.fpitch = clamp(this.fpitch - dy * 0.004, -1.5, 1.5); } else { this.yaw -= dx * 0.005; this.pitch = clamp(this.pitch + dy * 0.004, -0.15, 1.2); } }
      else if (this.ptrs.size === 2) {
        const [a, b] = [...this.ptrs.values()], d = Math.hypot(a.x - b.x, a.y - b.y), my = (a.y + b.y) / 2;
        if (this.pd) { this.focal = clamp(this.focal * d / this.pd, MM_MIN, MM_MAX); this.syncSliders(); const dy2 = my - this.pmy; if (this.free) { const s = -dy2 * 0.05, f = this.fpos, cp = Math.cos(this.fpitch); f[0] += Math.sin(this.fyaw) * cp * s; f[2] -= Math.cos(this.fyaw) * cp * s; f[1] += Math.sin(this.fpitch) * s; } else this.dist = clamp(this.dist + dy2 * 0.03, 3, 14); }
        this.pd = d; this.pmy = my;
      }
    });
    const up = e => { this.ptrs.delete(e.pointerId); this.pd = 0; }; hit.addEventListener('pointerup', up); hit.addEventListener('pointercancel', up);
    hit.addEventListener('wheel', e => { e.preventDefault(); this.focal = clamp(this.focal + (e.deltaY < 0 ? 2.5 : -2.5), MM_MIN, MM_MAX); this.syncSliders(); }, { passive: false });
    addEventListener('resize', () => this.active && this.refresh());
  }
  syncSliders() { const e = this.el; if (!e) return; e.zoom.value = this.focal; e.mm.textContent = Math.round(this.focal) + ' mm'; e.blur.value = Math.round(this.blur * 100); e.bl.textContent = this.blur > 0.01 ? Math.round(this.blur * 100) + '%' : 'off'; for (const s of [e.zoom, e.blur]) s.style.setProperty('--p', ((s.value - s.min) / (s.max - s.min) * 100) + '%'); }
  // the live grade: a CSS filter on the game canvas, gradient overlays for the tint / vignette / grain, a masked backdrop blur for the edges
  applyLook() {
    const g = this.gradeObj(), e = this.el, cv = document.getElementById('c'); if (cv) cv.style.filter = this.grade ? cssFilter(g) : '';
    const t = g.tint, hi = g.hi;
    e.tint.style.background = t ? `linear-gradient(180deg, rgba(${t[0]},${t[1]},${t[2]},${t[3]}), rgba(${(hi || t).slice(0, 3)},${(hi || t)[3]}))` : 'none';
    e.vig.style.background = `radial-gradient(ellipse at center, rgba(10,6,3,0) 45%, rgba(10,6,3,${Math.min(0.9, g.vig * 2.1)}) 100%)`;
    e.grain.style.opacity = g.grain ? Math.min(1, g.grain * 8) : 0;
    e.gridEl.style.display = this.grid ? 'block' : 'none';
    e.dof.style.setProperty('--b', (this.blur * 9).toFixed(1) + 'px'); e.dof.style.display = this.blur > 0.01 ? 'block' : 'none';
    this.syncSliders();
    const f = this.frame(), c = e.card; if (f.id === 'none') c.style.display = 'none'; else { c.style.display = ''; c.style.setProperty('--fb', f.border); c.style.setProperty('--fr', f.rule); c.style.setProperty('--fi', f.ink); }
  }
  refresh() {
    if (!this.root) return; const e = this.el, f = this.frame(), g = this.gradeObj(), root = this.root;
    const place = this.place(); e.top.textContent = place; e.meta.textContent = `${Math.round(this.focal)} mm  ·  ${g.name}  ·  ${f.name}` + (this.free ? '  ·  free camera' : '');
    root.querySelector('[data-k=grade] b').textContent = g.name; root.querySelector('[data-k=frame] b').textContent = f.name;
    root.querySelectorAll('.ph-tg button').forEach(b => { const t = b.dataset.t; b.classList.toggle('on', t === 'grid' ? this.grid : t === 'free' ? this.free : t === 'player' ? this.hidePlayer : this.hud); });
    const touch = document.body.classList.contains('touch');
    e.keys.textContent = touch ? (this.free ? 'Drag to look  ·  two fingers: pinch to zoom, slide to move' : 'Drag to orbit  ·  pinch to zoom  ·  two fingers up / down to dolly') : (this.free ? 'WASD fly   ·   Shift fast   ·   Space / C up · down   ·   drag look   ·   wheel zoom   ·   Enter postcard   ·   F orbit   ·   P leave' : 'A D orbit   ·   W S tilt   ·   Shift dolly   ·   Z X zoom   ·   V filter   ·   N frame   ·   H grid   ·   B blur   ·   F free camera   ·   Enter postcard   ·   P leave');
    const cap = e.cap; cap.firstChild.textContent = place; cap.lastChild.textContent = this.captionLine(); e.pm.innerHTML = this.postmarkHtml();
  }
  captionLine() { const sr = this.sr, env = sr.env, sea = (env?.season || '').toUpperCase(); return [env?.dateText ? env.dateText() : '', sea, this.ix.clockText(this.ix.getHour())].filter(Boolean).join('  ·  '); }
  postmarkHtml() { const d = this.sr.env?.date?.(); const m = d ? ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'][d.month - 1] + ' ' + d.day : ''; return `<svg viewBox="0 0 100 100"><circle cx="50" cy="50" r="46" fill="none" stroke="currentColor" stroke-width="2"/><circle cx="50" cy="50" r="40" fill="none" stroke="currentColor" stroke-width="1"/><text x="50" y="42" text-anchor="middle" font-size="10" fill="currentColor">GREENVILLE</text><text x="50" y="57" text-anchor="middle" font-size="9" fill="currentColor">${m}</text><text x="50" y="70" text-anchor="middle" font-size="9" fill="currentColor">S.C.</text></svg>`; }
  // ---- the postcard --------------------------------------------------------------------------------------------------------------
  async snap() {
    if (!this.active || this.saving) return null; this.saving = true;
    try { await document.fonts.load('600 40px Fraunces'); await document.fonts.load('600 20px "Source Sans 3"'); } catch { /* fonts optional */ }
    const ix = this.ix, r = this.sr.renderer, cam = this.ui.ctx.camera, scene = this.sr.scene;
    r.render(scene, cam);
    const src = r.domElement, w = src.width, hh = src.height, c = document.createElement('canvas'); c.width = w; c.height = hh; const g = c.getContext('2d', { willReadFrequently: true });
    g.drawImage(src, 0, 0);
    const gr = this.gradeObj();
    if (this.grade) { const im = g.getImageData(0, 0, w, hh); applyGrade(im, gr); if (gr.grain) addGrain(im, gr.grain, Date.now() & 0xffff); g.putImageData(im, 0, 0); }
    if (this.blur > 0.01) { const b = edgeBlur(c, w, hh, this.blur); if (b) g.drawImage(b, 0, 0); }
    if (gr.hi) { const l = g.createLinearGradient(0, 0, 0, hh); l.addColorStop(0, `rgba(${gr.tint[0]},${gr.tint[1]},${gr.tint[2]},${gr.tint[3] * 0.35})`); l.addColorStop(1, `rgba(${gr.hi[0]},${gr.hi[1]},${gr.hi[2]},${gr.hi[3]})`); g.fillStyle = l; g.fillRect(0, 0, w, hh); }
    vignette(g, w, hh, gr.vig);
    const f = this.frame(), place = this.place(), when = this.ix.when();
    const out = f.id === 'none' ? c : this.compose(c, f, place);
    const meta = { id: 'pc' + Date.now().toString(36), place, grade: gr.name, frame: f.id, frame_name: f.name, focal_mm: Math.round(this.focal), x: +this.sr.player.pos.x.toFixed(1), z: +this.sr.player.pos.z.toFixed(1), date: when.date, clock: when.clock, season: this.sr.env?.season || '', game_date: this.sr.env?.dateText?.() || '' };
    const blob = await new Promise(res => out.toBlob(res, 'image/png'));
    if (blob) { const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = 'swamp-rabbit-postcard-' + Date.now() + '.png'; document.body.appendChild(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(a.href), 4000); }
    const th = document.createElement('canvas'); th.width = 320; th.height = Math.max(1, Math.round(320 * out.height / out.width)); th.getContext('2d').drawImage(out, 0, 0, th.width, th.height);
    let thumb = ''; try { thumb = th.toDataURL('image/jpeg', 0.78); } catch { /* */ }
    this.store(meta, thumb);
    ix.journal.mem.photos = (ix.journal.mem.photos | 0) + 1; ix.journal.commit(); ix.event?.('photo');
    window.dispatchEvent(new CustomEvent('srs:postcard', { detail: { meta, thumb, canvas: out } }));   // canvas: the composed postcard, for the journal's large view (ui/journal_postcards.js)
    this.saved++; this.flash(place); this.saving = false; return meta;
  }
  store(meta, thumb) {
    const save = this.ui.save; if (!save?.mod) return; const m = save.mod('postcards', { list: [] }); m.list ||= []; m.list.unshift({ ...meta, thumb }); if (m.list.length > 18) m.list.length = 18; save.patch({});
  }
  flash(place) {
    const e = this.el; e.flash.classList.remove('go'); void e.flash.offsetWidth; e.flash.classList.add('go');
    e.saved.textContent = 'Postcard saved  ·  ' + place.toUpperCase(); e.saved.classList.remove('go'); void e.saved.offsetWidth; e.saved.classList.add('go');
  }
  // Border 3% of the height on three sides, 14% at the bottom for the caption; the inner rule 6 px in; caption (Fraunces place, small-caps date line) and a round town postmark
  compose(pic, f, place) {
    const w = pic.width, hh = pic.height, side = Math.round(hh * 0.03), bot = Math.round(hh * 0.14), s = hh / 720;
    const c = document.createElement('canvas'); c.width = w; c.height = hh; const g = c.getContext('2d'); g.drawImage(pic, 0, 0);
    g.fillStyle = f.border; g.fillRect(0, 0, w, side); g.fillRect(0, 0, side, hh); g.fillRect(w - side, 0, side, hh); g.fillRect(0, hh - bot, w, bot);
    g.strokeStyle = f.rule; g.globalAlpha = 0.9; g.lineWidth = Math.max(1, s); g.strokeRect(side + 6 * s, side + 6 * s, w - 2 * side - 12 * s, hh - side - bot - 12 * s); g.globalAlpha = 1;
    const ink = f.ink; g.fillStyle = ink; g.textBaseline = 'alphabetic'; g.textAlign = 'left';
    g.font = `600 ${Math.round(bot * 0.4)}px Fraunces, Georgia, serif`; g.fillText(place, side + 10 * s, hh - bot + bot * 0.14 + bot * 0.46, w * 0.62);
    g.globalAlpha = 0.82; g.font = `640 ${Math.round(bot * 0.16)}px "Source Sans 3", system-ui, sans-serif`; if ('letterSpacing' in g) g.letterSpacing = Math.round(bot * 0.02) + 'px'; g.fillText(this.captionLine(), side + 10 * s, hh - bot + bot * 0.14 + bot * 0.46 + bot * 0.24, w * 0.66); if ('letterSpacing' in g) g.letterSpacing = '0px'; g.globalAlpha = 1;
    // postmark
    const r = bot * 0.36, cx = w - side - 10 * s - r, cy = hh - bot * 0.5; g.globalAlpha = 0.55; g.strokeStyle = ink; g.lineWidth = 1.6 * s; g.beginPath(); g.arc(cx, cy, r - s, 0, Math.PI * 2); g.stroke(); g.lineWidth = 0.8 * s; g.beginPath(); g.arc(cx, cy, r - 5 * s, 0, Math.PI * 2); g.stroke();
    g.lineWidth = 1.2 * s; for (let k = 0; k < 3; k++) { g.beginPath(); for (let i = 0; i < 25; i++) { const x = cx - r - 8 * s - (24 - i) * r * 0.1, y = cy - r * 0.4 + k * r * 0.4 + Math.sin(i * 0.9) * 2.5 * s; i ? g.lineTo(x, y) : g.moveTo(x, y); } g.stroke(); }
    g.fillStyle = ink; g.textAlign = 'center'; const d = this.sr.env?.date?.(), mo = d ? ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'][d.month - 1] + ' ' + d.day : '';
    g.font = `640 ${Math.round(r * 0.26)}px "Source Sans 3", sans-serif`; g.fillText('GREENVILLE', cx, cy - r * 0.16); g.font = `640 ${Math.round(r * 0.22)}px "Source Sans 3", sans-serif`; g.fillText(mo, cx, cy + r * 0.2); g.fillText('S.C.', cx, cy + r * 0.5); g.globalAlpha = 1;
    return c;
  }
}
