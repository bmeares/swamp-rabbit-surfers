// The full map (Godot ui/map_screen.gd): a paper map of the web build (hill-shaded relief, parks, water, roads, buildings, the Swamp Rabbit Trail, bike lanes)
// with landmark / park / neighbourhood / restaurant / BCycle labels that appear by zoom band, a search box (addresses, streets, businesses, places; typing never
// triggers hotkeys), a pin card with Fast travel, quest / event markers (ui.addMapMarkers sources + the story / events modules' mapMarkers() when they exist),
// pinch / wheel / drag, a Bike Taxi button and a legend. Everything is DOM + one 2D canvas; the canvas repaints only when the view changes.
import './map.css';
import { drawBase, PAPER_OUT } from './mapdata.js';
import { fastTravel } from './travel.js';
import { ICON } from './icons.js';

const TAU = Math.PI * 2;
const BANDS = [2.6, 7.0], ZOOM_MAX = 40, STREET_ZOOM = 11;
const TOP = ['falls_park', 'unity_park', 'fluor_field', 'swamp_rabbit_cafe', 'furman_bell_tower', 'paris_mountain_state_park'];
const TOP_NAME = { falls_park: 'Falls Park', furman_bell_tower: 'Furman', paris_mountain_state_park: 'Paris Mountain' };
const HUBS = [['Downtown / Falls Park', 'liberty_bridge'], ['Main Street', 'main_street'], ['Unity Park', 'unity_park'], ['Fluor Field', 'fluor_field'], ['Peace Center', 'peace_center'], ['Heritage Green', 'cultural_corridor'], ['Greenville Zoo', 'greenville_zoo_gate'], ['Sirrine Stadium', 'sirrine_stadium']];
const KIND = ['Address', 'Street', 'Business', 'Neighborhood', 'Park', 'Landmark'];
const KIND_COL = { top: '#C9822B', landmark: '#4A2E16', park: '#5E8F45', food: '#D9773F', stop: '#3F8FB3', hood: '#7B5A33' };
const INK = '#3a2412';
const h = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

export class MapScreen {
  constructor(ui, host) {
    this.ui = ui; this.host = host; this.on = false; this.dirty = true; this.items = null; this.hits = []; this.pin = null; this.view = { cx: 0, cz: 0, zoom: 1 };
    this.ptrs = new Map(); this.q = ''; this.results = []; this.sel = 0; this.tween = null; this.lastDraw = 0; this.fitCache = 0; this.seq = 0;
  }
  get MD() { return this.ui.md; }
  // ---- open / close ---------------------------------------------------------------------------------------
  open(at) {
    const ctx = this.ui.ctx, p = ctx.player, MD = this.MD, bb = ctx.meta.bbox; this.on = true;
    const el = this.host; el.innerHTML = '';
    el.append(this.build()); el.classList.remove('hidden'); requestAnimationFrame(() => el.classList.add('show'));
    const inside = p.pos.x > bb[0] && p.pos.x < bb[2] && p.pos.z > bb[1] && p.pos.z < bb[3];
    this.view = at ? { cx: at[0], cz: at[1], zoom: at[2] || 8 } : inside ? { cx: p.pos.x, cz: p.pos.z, zoom: 2.4 } : { cx: (bb[0] + bb[2]) / 2, cz: (bb[1] + bb[3]) / 2, zoom: 1 };
    this.pin = null; this.pinEl.classList.add('hidden'); this.q = ''; this.input.value = ''; this.size(); this.showResults(); this.dirty = true;
    if (MD) { const t = () => { if (this.on && MD.ready) { MD.makeRelief(); this.items = null; this.dirty = true; } }; if (MD.ready) requestAnimationFrame(t); else MD._p.then(t); }
  }
  close() {
    if (!this.on) return; this.on = false; const e = this.host; e.classList.remove('show'); this.tween = null;
    setTimeout(() => { if (!e.classList.contains('show')) { e.classList.add('hidden'); e.innerHTML = ''; } }, 360);
  }
  // ---- DOM --------------------------------------------------------------------------------------------------
  build() {
    const root = this.root = h('div', 'mp');
    root.innerHTML = `<canvas class="mp-c"></canvas>
      <aside class="mp-side panel"><div class="mp-head"><div><h2>Greenville</h2><div class="caps mp-sub">Swamp Rabbit Trail map</div></div><button class="btn mp-list" type="button" aria-label="Places">Places</button></div>
        <div class="mp-sbox"><input class="text mp-q" type="search" placeholder="Address, business, street or place" autocomplete="off" autocapitalize="off" spellcheck="false" enterkeyhint="search"><button class="mp-clear hidden" type="button" aria-label="Clear">${ICON.close.replace('<svg', '<svg style="width:1em;height:1em;fill:none;stroke:currentColor;stroke-linecap:round"')}</button></div>
        <div class="mp-res"></div>
        <div class="mp-foot"><button class="btn chip mp-taxi" type="button">Call a Bike Taxi</button><button class="btn chip mp-close" type="button">Close (M)</button></div></aside>
      <div class="mp-zoom"><button class="btn" type="button" data-z="+" aria-label="Zoom in">+</button><button class="btn" type="button" data-z="-" aria-label="Zoom out">&minus;</button><button class="btn mp-me" type="button" aria-label="Centre on me"><svg viewBox="0 0 24 24" style="width:1.2em;height:1.2em;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round"><circle cx="12" cy="12" r="6.5"/><circle cx="12" cy="12" r="1.8" fill="currentColor"/><path d="M12 2v3.5M12 18.5V22M2 12h3.5M18.5 12H22"/></svg></button></div>
      <div class="mp-legend pill caps"><span><i class="sw trail"></i>Swamp Rabbit Trail</span><span><i class="sw road"></i>Roads</span><span><i class="sw water"></i>Water</span><span><i class="sw park"></i>Parks</span><span><i class="sw you"></i>You are here</span></div>
      <div class="mp-pin panel hidden"><div class="mp-pn caps"></div><div class="mp-pk"></div><div class="row"><button class="btn primary chip mp-go" type="button">Fast travel</button><button class="btn chip mp-off" type="button" aria-label="Dismiss">Dismiss</button></div></div>
      <button class="btn mp-x" type="button" aria-label="Close map">${ICON.close.replace('<svg', '<svg style="width:1.4em;height:1.4em;fill:none;stroke:currentColor;stroke-linecap:round"')}</button>`;
    const $ = s => root.querySelector(s);
    this.cv = $('.mp-c'); this.g = this.cv.getContext('2d'); this.letter = 'letterSpacing' in this.g; this.side = $('.mp-side'); this.input = $('.mp-q'); this.resEl = $('.mp-res'); this.pinEl = $('.mp-pin'); this.clearBtn = $('.mp-clear');
    $('.mp-close').onclick = $('.mp-x').onclick = () => this.ui.toggleMap(false);
    $('.mp-taxi').onclick = () => { const ph = window.__srs?.traffic?.phone; this.ui.toggleMap(false); ph?.show?.(); };
    $('.mp-list').onclick = () => { this.side.classList.toggle('open'); if (this.side.classList.contains('open')) this.showResults(); };
    $('.mp-zoom').addEventListener('click', e => { const b = e.target.closest('button'); if (!b) return; if (b.dataset.z) this.zoomBy(b.dataset.z === '+' ? 1.6 : 1 / 1.6, this.center()); else this.locate(); });
    $('.mp-go').onclick = () => { if (this.pin?.ok) fastTravel(this.ui, this.pin.x, this.pin.z, this.pin.name); };
    $('.mp-off').onclick = () => this.setPin(null);
    this.clearBtn.onclick = () => { this.input.value = ''; this.onQuery(); this.input.focus(); };
    this.input.addEventListener('input', () => this.onQuery());
    this.input.addEventListener('focus', () => this.side.classList.add('open'));
    this.input.addEventListener('keydown', e => {
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); this.sel = Math.max(0, Math.min(this.results.length - 1, this.sel + (e.key === 'ArrowDown' ? 1 : -1))); this.markSel(); }
      else if (e.key === 'Enter') { e.preventDefault(); const r = this.results[this.sel] || this.results[0]; if (r) { this.pick(r.x, r.z, r.n, r.kind); this.input.blur(); } }
    });
    const c = this.cv;
    c.addEventListener('pointerdown', e => { c.setPointerCapture(e.pointerId); this.ptrs.set(e.pointerId, { x: e.clientX, y: e.clientY, x0: e.clientX, y0: e.clientY, t: performance.now(), moved: false }); this.pd = 0; this.tween = null; if (document.activeElement === this.input) this.input.blur(); });
    c.addEventListener('pointermove', e => this.onMove(e));
    const up = e => { const p = this.ptrs.get(e.pointerId); this.ptrs.delete(e.pointerId); this.pd = 0; if (p && !p.moved && e.type === 'pointerup' && performance.now() - p.t < 500 && this.ptrs.size === 0 && !this.gest) this.tap(e.clientX, e.clientY); if (!this.ptrs.size) this.gest = false; };
    c.addEventListener('pointerup', up); c.addEventListener('pointercancel', up);
    c.addEventListener('wheel', e => { e.preventDefault(); const r = c.getBoundingClientRect(); this.zoomBy(Math.exp(-e.deltaY * (e.ctrlKey ? 0.01 : 0.0016)), this.toWorld(e.clientX - r.left, e.clientY - r.top)); }, { passive: false });
    c.addEventListener('dblclick', e => { const r = c.getBoundingClientRect(); this.zoomBy(1.9, this.toWorld(e.clientX - r.left, e.clientY - r.top), e.clientX - r.left, e.clientY - r.top); });
    root.addEventListener('keydown', e => { if (document.activeElement === this.input) return; const pan = 90 / this.k(); if (e.key === '+' || e.key === '=') this.zoomBy(1.5, this.center()); else if (e.key === '-') this.zoomBy(1 / 1.5, this.center()); else if (e.key === 'ArrowLeft') this.view.cx -= pan; else if (e.key === 'ArrowRight') this.view.cx += pan; else if (e.key === 'ArrowUp') this.view.cz -= pan; else if (e.key === 'ArrowDown') this.view.cz += pan; else return; this.dirty = true; });
    if (typeof ResizeObserver !== 'undefined') new ResizeObserver(() => { this.size(); this.dirty = true; }).observe(root);
    return root;
  }
  size() {
    const r = this.root.getBoundingClientRect(), d = Math.min(window.devicePixelRatio || 1, 2); this.W = Math.max(2, r.width); this.H = Math.max(2, r.height); this.dpr = d;
    const w = Math.round(this.W * d), hh = Math.round(this.H * d); if (this.cv.width !== w || this.cv.height !== hh) { this.cv.width = w; this.cv.height = hh; }
    const s = this.side.getBoundingClientRect(), wide = s.width < this.W * 0.6 && s.height > this.H * 0.35;   // a left column (not the phone's top bar)
    this.panelW = wide ? s.right - r.left + 8 : 0;
  }
  // ---- view maths (css px) ---------------------------------------------------------------------------------
  fit() { const bb = this.ui.ctx.meta.bbox; return Math.min(Math.max(this.W - this.panelW - 40, 100) / (bb[2] - bb[0]), Math.max(this.H - 40, 100) / (bb[3] - bb[1])); }
  k() { return this.fit() * this.view.zoom; }
  ox() { return this.panelW + (this.W - this.panelW) / 2; }
  toScreen(x, z) { const k = this.k(); return [this.ox() + (x - this.view.cx) * k, this.H / 2 + (z - this.view.cz) * k]; }
  toWorld(px, py) { const k = this.k(); return [this.view.cx + (px - this.ox()) / k, this.view.cz + (py - this.H / 2) / k]; }
  center() { return [this.view.cx, this.view.cz]; }
  band() { const z = this.view.zoom; return z < BANDS[0] ? 0 : z < BANDS[1] ? 1 : 2; }
  clampView() { const bb = this.ui.ctx.meta.bbox, v = this.view; v.cx = Math.max(bb[0], Math.min(bb[2], v.cx)); v.cz = Math.max(bb[1], Math.min(bb[3], v.cz)); v.zoom = Math.max(1, Math.min(ZOOM_MAX, v.zoom)); }
  zoomBy(f, about, sx, sy) {
    const v = this.view; sx ??= this.ox(); sy ??= this.H / 2;
    const [wx, wz] = this.toWorld(sx, sy); v.zoom = Math.max(1, Math.min(ZOOM_MAX, v.zoom * f));
    const [ax, az] = this.toWorld(sx, sy); v.cx += wx - ax; v.cz += wz - az; this.clampView(); this.dirty = true; void about;
  }
  animateTo(x, z, zoom) {
    const v = this.view, a = { cx: v.cx, cz: v.cz, z: v.zoom }, b = { cx: x, cz: z, z: Math.max(1, Math.min(ZOOM_MAX, zoom)) }, t0 = performance.now();
    this.tween = { a, b, t0, dur: 380 }; this.dirty = true;
  }
  locate() { const p = this.ui.ctx.player; this.animateTo(p.pos.x, p.pos.z, Math.max(this.view.zoom, 5)); }
  // ---- pointer ------------------------------------------------------------------------------------------------
  onMove(e) {
    const p = this.ptrs.get(e.pointerId); if (!p) return;
    const dx = e.clientX - p.x, dy = e.clientY - p.y; p.x = e.clientX; p.y = e.clientY;
    if (Math.hypot(e.clientX - p.x0, e.clientY - p.y0) > 6) p.moved = true;
    if (this.ptrs.size === 1) { if (p.moved) { const k = this.k(); this.view.cx -= dx / k; this.view.cz -= dy / k; this.clampView(); this.dirty = true; } }
    else if (this.ptrs.size === 2) {
      this.gest = true; const [a, b] = [...this.ptrs.values()], d = Math.hypot(a.x - b.x, a.y - b.y), r = this.cv.getBoundingClientRect();
      if (this.pd) this.zoomBy(d / this.pd, null, (a.x + b.x) / 2 - r.left, (a.y + b.y) / 2 - r.top); this.pd = d; a.moved = b.moved = true;
    }
  }
  tap(cx, cy) {
    const r = this.cv.getBoundingClientRect(), x = cx - r.left, y = cy - r.top; let best = null, bd = 28 * 28;
    for (const t of this.hits) { const d = (t.x - x) ** 2 + (t.y - y) ** 2; if (d < bd) { bd = d; best = t; } }
    if (best) { this.pick(best.it.x, best.it.z, best.it.name, best.it.kind === 'hood' ? 'Neighborhood' : best.it.kind); return; }
    const [wx, wz] = this.toWorld(x, y); this.setPin({ x: wx, z: wz, name: '', sub: 'Dropped pin' });
  }
  // ---- pin card ---------------------------------------------------------------------------------------------------
  pick(x, z, name, sub) { this.animateTo(x, z, Math.max(this.view.zoom, 8.5)); this.setPin({ x, z, name, sub: sub || '' }); if (this.side.classList.contains('open') && this.panelW === 0) this.side.classList.remove('open'); }
  setPin(p) {
    if (p && this.MD?.ready && !this.MD.inside(p.x, p.z, 0)) p = null;
    this.pin = p; this.dirty = true; if (!p) { this.pinEl.classList.add('hidden'); return; }
    const MD = this.MD, ok = MD && MD.ready ? MD.inside(p.x, p.z, 6) : true; p.ok = ok;
    this.pinEl.classList.remove('hidden'); this.pinEl.querySelector('.mp-pn').textContent = ok ? (p.name || 'This spot') : 'Greenville ends here';
    this.pinEl.querySelector('.mp-pk').textContent = ok ? (p.sub || '') : 'Choose a place inside the map boundary.';
    const go = this.pinEl.querySelector('.mp-go'); go.disabled = !ok; go.style.opacity = ok ? 1 : .4;
  }
  // ---- search ---------------------------------------------------------------------------------------------------------
  onQuery() {
    this.q = this.input.value; this.clearBtn.classList.toggle('hidden', !this.q); const s = ++this.seq;
    if (!this.q.trim()) { this.showResults(); return; }
    this.side.classList.add('open');
    this.MD.find(this.q).then(rs => { if (s !== this.seq) return; this.results = rs.map(e => ({ n: e.n, x: e.x, z: e.z, kind: KIND[e.k] || 'Place' })); this.sel = 0; this.renderResults(this.results, true); });
  }
  showResults() {   // no query: the places list (landmarks, parks, neighbourhoods), like Godot's default pin list
    const items = this.getItems(), seen = new Set(), rs = [];
    for (const it of items.slice().sort((a, b) => a.name < b.name ? -1 : 1)) { if (it.kind === 'food' || it.kind === 'stop' || seen.has(it.name)) continue; seen.add(it.name); rs.push({ n: it.name, x: it.x, z: it.z, kind: it.kind === 'hood' ? 'Neighborhood' : it.kind === 'park' ? 'Park' : 'Landmark' }); }
    this.results = rs; this.sel = 0; this.renderResults(rs, false);
  }
  renderResults(rs, searching) {
    const el = this.resEl; el.innerHTML = '';
    if (!searching) {   // quick travel chips
      const hubs = h('div', 'mp-hubs'); hubs.innerHTML = '<div class="caps">Quick travel</div>';
      const row = h('div', 'mp-chips');
      for (const [label, id] of HUBS) { const l = (this.ui.ctx.meta.landmarks || []).find(o => o.id === id); if (!l) continue; const b = h('button', 'btn chip', esc(label)); b.type = 'button'; b.onclick = () => this.pick(l.x, l.z, label, 'Hub'); row.appendChild(b); }
      hubs.appendChild(row); el.appendChild(hubs);
      el.appendChild(h('div', 'caps mp-cap', 'Places'));
    } else if (!rs.length) { el.appendChild(h('div', 'note', 'Nothing found in the web map. Try a street, a restaurant or a park.')); return; }
    const list = h('div', 'mp-list-rows');
    rs.forEach((r, i) => { const b = h('button', 'mp-row' + (i === this.sel && searching ? ' sel' : ''), `<span class="nm">${esc(r.n)}</span><span class="t">${esc(r.kind)}</span>`); b.type = 'button'; b.onclick = () => { this.pick(r.x, r.z, r.n, r.kind); }; list.appendChild(b); });
    el.appendChild(list);
  }
  markSel() { const rows = this.resEl.querySelectorAll('.mp-row'); rows.forEach((r, i) => r.classList.toggle('sel', i === this.sel)); rows[this.sel]?.scrollIntoView({ block: 'nearest' }); }
  // ---- label items --------------------------------------------------------------------------------------------------
  getItems() {
    if (this.items) return this.items;
    const MD = this.MD, items = [], meta = this.ui.ctx.meta, add = (name, x, z, kind, pri, band, z0 = 0) => items.push({ name, x, z, kind, pri, band, z0, w: 0 });
    const lms = (meta.landmarks || []).slice().sort((a, b) => (TOP.indexOf(b.id) >= 0) - (TOP.indexOf(a.id) >= 0) || (TOP.indexOf(a.id) - TOP.indexOf(b.id)));
    const seenXZ = new Set(), names = new Set();
    for (const l of lms) {
      const k = Math.round(l.x) + ',' + Math.round(l.z); if (seenXZ.has(k)) continue; seenXZ.add(k);
      const info = (MD && MD.lm[l.id]) || [1, 0];
      if (TOP.includes(l.id)) add(TOP_NAME[l.id] || l.name, l.x, l.z, 'top', 100 - TOP.indexOf(l.id), 0);
      else add(l.name, l.x, l.z, 'landmark', info[1] || l.id.startsWith('unity_park_') || l.id === 'reedy_river_falls' || l.id === 'liberty_bridge' || l.id === 'main_street' ? 70 : 80, info[0]);
      names.add(l.name);
    }
    if (MD) {
      const rank = { regional: 72, community: 62, neighborhood: 56, pocket: 52 };
      for (const p of MD.parks) { if (/^(falls park|unity park|paris mountain)/i.test(p.n) || names.has(p.n)) continue; add(p.n, p.x, p.z, 'park', (rank[p.c] || 50) + Math.min(p.ha, 200) / 100, 1); }
      for (const n of MD.hoods) add(n.n, n.x, n.z, 'hood', n.a, 0);
      for (const f of MD.food) add(f.n, f.x, f.z, 'food', 30, 2, STREET_ZOOM);
      for (const b of MD.bcycle) add('BCycle ' + b.n, b.x, b.z, 'stop', 42, 2);
    }
    items.sort((a, b) => b.pri - a.pri);
    return this.items = items;
  }
  // greedy label layout in css px (Godot _layout_labels): band + min-zoom gate, four candidate positions, never overlapping
  layout() {
    const g = this.g, items = this.getItems(), band = this.band(), z = this.view.zoom, W = this.W, H = this.H, placed = [], out = [], hits = [];
    const font = it => it.kind === 'top' ? '600 16px Fraunces, Georgia, serif' : it.kind === 'hood' ? '640 12px "Source Sans 3", system-ui, sans-serif' : '600 13px "Source Sans 3", system-ui, sans-serif';
    const hit = (a, b) => !(a[2] < b[0] || a[0] > b[2] || a[3] < b[1] || a[1] > b[3]);
    for (const it of items) {
      if (it.band > band || z < it.z0) continue;
      const [x, y] = this.toScreen(it.x, it.z); if (x < -40 || y < -20 || x > W + 40 || y > H + 20) continue;
      hits.push({ x, y, it });
      g.font = font(it); const text = it.kind === 'hood' ? it.name.toUpperCase() : it.name; if (!it.w || it.fw !== g.font) { it.w = g.measureText(text).width + (it.kind === 'hood' ? text.length * 1.2 : 0); it.fw = g.font; }
      const w = it.w, fs = it.kind === 'top' ? 16 : 13, PAD = 3, dot = it.kind === 'hood' ? 0 : 5;
      const cands = it.kind === 'hood' ? [[x - w / 2, y - 6, 'c']] : [[x - w / 2, y - dot - fs - 4, 'c'], [x + dot + 3, y - fs / 2 - 1, 'l'], [x - w / 2, y + dot + 3, 'c'], [x - w - dot - 3, y - fs / 2 - 1, 'l']];
      let done = false;
      for (const [lx, ly, al] of cands) {
        const r = [lx - PAD, ly - PAD, lx + w + PAD, ly + fs + PAD];
        if (placed.some(p => hit(r, p))) continue;
        placed.push(r); out.push({ it, text, x, y, lx, ly, w, fs, al, dot, font: g.font }); done = true; break;
      }
      if (!done && it.kind !== 'hood') { const r = [x - 5, y - 5, x + 5, y + 5]; if (!placed.some(p => hit(r, p))) { placed.push(r); out.push({ it, text: '', x, y, dot }); } }
    }
    this.hits = hits; return out;
  }
  // ---- markers (quests / events) ----------------------------------------------------------------------------------
  markers() {
    const list = this.ui.mapMarkers ? this.ui.mapMarkers() : [];
    return list.filter(m => Number.isFinite(m.x) && Number.isFinite(m.z));
  }
  // ---- per frame -----------------------------------------------------------------------------------------------------
  frame(now) {
    if (!this.on || !this.g) return;
    const T = this.tween;
    if (T) { let u = Math.min(1, (now - T.t0) / T.dur); u = u * u * (3 - 2 * u); const v = this.view; v.cx = T.a.cx + (T.b.cx - T.a.cx) * u; v.cz = T.a.cz + (T.b.cz - T.a.cz) * u; v.zoom = Math.exp(Math.log(T.a.z) + (Math.log(T.b.z) - Math.log(T.a.z)) * u); this.dirty = true; if (u >= 1) this.tween = null; }
    if (!this.dirty && now - this.lastDraw < 400) { this.placePin(); return; }
    this.dirty = false; this.lastDraw = now; this.draw(); this.placePin();
  }
  placePin() {
    if (!this.pin || this.pinEl.classList.contains('hidden')) return;
    if (this.panelW === 0) return;   // phone: a bottom card
    const [x, y] = this.toScreen(this.pin.x, this.pin.z), w = this.pinEl.offsetWidth, hh = this.pinEl.offsetHeight;
    this.pinEl.style.left = Math.max(this.panelW + 8, Math.min(this.W - w - 8, x - w / 2)) + 'px'; this.pinEl.style.top = Math.max(8, Math.min(this.H - hh - 8, y - hh - 30)) + 'px'; this.pinEl.style.bottom = 'auto'; this.pinEl.style.transform = 'none';
  }
  draw() {
    const g = this.g, d = this.dpr, W = this.W, H = this.H, MD = this.MD, ctx = this.ui.ctx, p = ctx.player, k = this.k(), bb = ctx.meta.bbox;
    if (!MD || !MD.ready) { g.setTransform(1, 0, 0, 1, 0, 0); g.fillStyle = PAPER_OUT; g.fillRect(0, 0, this.cv.width, this.cv.height); g.setTransform(d, 0, 0, d, 0, 0); g.fillStyle = INK; g.font = '600 15px "Source Sans 3", sans-serif'; g.textAlign = 'center'; g.fillText('Drawing the map...', this.ox(), H / 2); return; }
    const D = this.ui.mapData, dcx = this.view.cx - (this.ox() - W / 2) / k;
    drawBase(D, MD, { g, w: this.cv.width, h: this.cv.height, cx: dcx, cz: this.view.cz, s: k * d, rot: 0, dpr: d }, { relief: true, places: D.places, trail: D.trail, lanes: this.view.zoom > 1.6 ? D.lanes : null, buildings: true, minor: k > 0.16, fine: this.view.zoom > 6, trailW: 5.6, prof: this.prof });
    g.setTransform(d, 0, 0, d, 0, 0);
    // the edge of the web map: a dashed gold line, and a soft shade beyond
    const [bx0, by0] = this.toScreen(bb[0], bb[1]), [bx1, by1] = this.toScreen(bb[2], bb[3]);
    g.save(); g.beginPath(); g.rect(0, 0, W, H); g.rect(bx0, by0, bx1 - bx0, by1 - by0); g.fillStyle = 'rgba(80,52,24,.22)'; g.fill('evenodd'); g.restore();
    g.setLineDash([9, 6]); g.strokeStyle = 'rgba(122,74,18,.85)'; g.lineWidth = 2; g.strokeRect(bx0, by0, bx1 - bx0, by1 - by0); g.setLineDash([]);
    g.font = '640 11px "Source Sans 3", sans-serif'; g.textAlign = 'center'; g.fillStyle = 'rgba(74,46,22,.85)';
    if (this.letter) g.letterSpacing = '2px';
    const ex = Math.max(this.panelW + 80, Math.min(W - 80, (bx0 + bx1) / 2));
    if (by0 > -20 && by0 < H) g.fillText('GREENVILLE ENDS HERE', ex, by0 - 8); if (by1 > 0 && by1 < H + 20) g.fillText('GREENVILLE ENDS HERE', ex, by1 + 16);
    if (this.letter) g.letterSpacing = '0px';
    // labels
    const L = this.layout(); g.textAlign = 'left'; g.textBaseline = 'top';
    for (const l of L) {
      const it = l.it, col = KIND_COL[it.kind] || INK;
      if (l.dot) { g.fillStyle = it.kind === 'top' ? '#FFF1CF' : '#FFF8EA'; g.strokeStyle = col; g.lineWidth = 2; g.beginPath(); g.arc(l.x, l.y, l.dot * (it.kind === 'top' ? 1.25 : 0.9), 0, TAU); g.fill(); g.stroke(); if (it.kind === 'top') { g.fillStyle = col; g.beginPath(); g.arc(l.x, l.y, 2.4, 0, TAU); g.fill(); } }
      if (!l.text) continue;
      g.font = l.font; if (it.kind === 'hood' && this.letter) g.letterSpacing = '1.2px';
      g.lineWidth = 4.5; g.strokeStyle = 'rgba(240,229,200,.92)'; g.lineJoin = 'round'; g.strokeText(l.text, l.lx, l.ly); g.fillStyle = it.kind === 'hood' ? 'rgba(96,66,34,.8)' : it.kind === 'top' ? '#5a3208' : INK; g.fillText(l.text, l.lx, l.ly);
      if (this.letter) g.letterSpacing = '0px';
    }
    g.textBaseline = 'alphabetic';
    // quest / event markers
    const t = performance.now() / 1000;
    for (const m of this.markers()) {
      const [x, y] = this.toScreen(m.x, m.z); if (x < -30 || y < -30 || x > W + 30 || y > H + 30) continue;
      const ev = m.kind === 'event', col = ev ? '#C2493D' : '#E0A02B', pulse = 1 + 0.18 * Math.sin(t * 3);
      g.fillStyle = col + '55'; g.beginPath(); g.arc(x, y, 15 * pulse, 0, TAU); g.fill();
      g.fillStyle = col; g.strokeStyle = '#fff6e4'; g.lineWidth = 2.2; g.beginPath();
      if (ev) g.arc(x, y, 8.5, 0, TAU); else { g.moveTo(x, y - 10); g.lineTo(x + 8, y); g.lineTo(x, y + 10); g.lineTo(x - 8, y); g.closePath(); }
      g.fill(); g.stroke(); g.fillStyle = '#fff6e4'; g.font = '800 11px "Source Sans 3", sans-serif'; g.textAlign = 'center'; g.fillText(ev ? '★' : '!', x, y + 4);
      if (m.label) { g.font = '640 12px "Source Sans 3", sans-serif'; const w = g.measureText(m.label).width + 16; g.fillStyle = 'rgba(30,18,8,.86)'; g.beginPath(); g.roundRect(x - w / 2, y + 14, w, 20, 10); g.fill(); g.fillStyle = '#ffdea3'; g.fillText(m.label, x, y + 28); }
      m._s = [x, y];
    }
    // the picked pin
    if (this.pin) { const [x, y] = this.toScreen(this.pin.x, this.pin.z); g.fillStyle = '#C9822B'; g.strokeStyle = '#3a2412'; g.lineWidth = 2; g.beginPath(); g.moveTo(x, y); g.bezierCurveTo(x - 14, y - 16, x - 10, y - 32, x, y - 32); g.bezierCurveTo(x + 10, y - 32, x + 14, y - 16, x, y); g.fill(); g.stroke(); g.fillStyle = '#fff6e4'; g.beginPath(); g.arc(x, y - 21, 4, 0, TAU); g.fill(); }
    // you
    const [ax, ay] = this.toScreen(p.pos.x, p.pos.z);
    g.save(); g.translate(ax, ay); g.fillStyle = 'rgba(255,246,228,.85)'; g.beginPath(); g.arc(0, 0, 15, 0, TAU); g.fill(); g.rotate(p.heading); g.fillStyle = '#C9503F'; g.strokeStyle = '#3a2412'; g.lineWidth = 2; g.beginPath(); g.moveTo(0, -12); g.lineTo(8.5, 9); g.lineTo(0, 4); g.lineTo(-8.5, 9); g.closePath(); g.fill(); g.stroke(); g.restore();
    // paper vignette
    const v = g.createRadialGradient(W / 2, H / 2, Math.min(W, H) * 0.42, W / 2, H / 2, Math.max(W, H) * 0.78); v.addColorStop(0, 'rgba(48,28,10,0)'); v.addColorStop(1, 'rgba(48,28,10,.42)'); g.fillStyle = v; g.fillRect(0, 0, W, H);
  }
}
