// Wardrobe (Godot ui/wardrobe.gd): build, skin tone, face, hair, hair colour, outfit and helmet colour, with a live turntable of the rider in the world (the camera sways round
// the real rider; drag to turn). Open it from the title menu or the pause menu (Game > Wardrobe). Done (or Esc) keeps the look: it is saved in Save.data.appearance (+ a
// local copy so a look chosen on the title survives before the first save), applied to every ride's rider rig, and announced with 'srs:appearance' {look}.
import './wardrobe.css';
import { BUILDS, SKIN, HAIR_COLOURS, HELMET_COLOURS, HAIR, FACES, OUTFITS, DEFAULT_LOOK, normalize, randomLook, outfitOf } from './catalog.js';
import { applyLook } from './rider.js';
import { setCamHook, installCamHook } from '../photo/camhook.js';
import { dragScroll } from '../ui/scroll.js';

const WHEELED = ['bike', 'ebike', 'skates', 'trishaw', 'jetpack'];   // player.gd: riding_helmet
const KEY = 'srs.look.v1';
const h = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const readLocal = () => { try { return JSON.parse(localStorage.getItem(KEY) || 'null'); } catch { return null; } };

export class Wardrobe {
  constructor(ui, sr) {
    this.ui = ui; this.sr = sr; this.camera = true; this.opened = false; this.rows = {};
    this.look = normalize(ui.save.data.appearance && ui.save.data.appearance.build ? ui.save.data.appearance : readLocal() || {}); this.setSig();
    if (sr.interact) installCamHook(sr.interact);
    ui.addSetting({ tab: 'Game', type: 'action', label: 'Wardrobe', where: 'pause', fn: () => this.open('pause') });
    addEventListener('srs:begin', e => { const a = ui.save.data.appearance; if (a && a.build) { this.look = normalize(a); this.setSig(); } else this.persist(); });
  }
  setSig() { this.sig = JSON.stringify(this.look); }
  // per frame: dress any rig that has not been dressed with the current look (rigs stream in after start; wheels wear a riding helmet)
  frame() {
    const rigs = this.ui.ctx?.player?.rigs; if (!rigs) return;
    const L = this.opened ? this.draft : this.look, sig = this.opened ? this.dsig : this.sig;   // the wardrobe previews its draft
    for (const m in rigs) {
      const rig=rigs[m],r=rig.rider;
      if(r&&r.userData.hips)applyLook(r,L,{helmet:WHEELED.includes(m),sig});
      if(rig.authoredRider){
        const custom=this.opened||Object.keys(DEFAULT_LOOK).some(k=>L[k]!==DEFAULT_LOOK[k]);
        rig.authoredRider.visible=!custom;r.visible=custom;
      }
    }
  }
  persist() {
    const S = this.ui.save; S.data.appearance = { ...this.look }; S._dirty = true;
    try { localStorage.setItem(KEY, JSON.stringify(this.look)); } catch { /* private mode */ }
    window.dispatchEvent(new CustomEvent('srs:appearance', { detail: { look: { ...this.look } } }));
  }
  // ---- open / close --------------------------------------------------------------------------------------------------------
  open(from = 'pause') {
    const ui = this.ui, c = ui.ctx; if (this.opened || ui.overlay || !c) return;
    this.opened = true; this.from = from; this.draft = { ...this.look }; ui.overlay = this;
    const pl = c.player; this.prev = { mode: pl.mode, vis: pl.group.visible, fov: c.camera.fov };
    if (pl.mode !== 'walk') pl.setMode('walk'); pl.group.visible = true; this.frame(); this.t0 = performance.now(); this.user = 0; this.lastDrag = -99;
    this.hidden = [ui.menus.titleEl, ui.menus.pauseEl].filter(e => e && !e.classList.contains('hidden')); this.hidden.forEach(e => { e.style.visibility = 'hidden'; });
    document.body.classList.add('wardrobe'); this.build(); this.refresh();
    setCamHook((camera) => this.pose(camera));
  }
  close() {
    if (!this.opened) return; this.opened = false; const ui = this.ui, c = ui.ctx, pl = c.player;
    this.look = normalize(this.draft); this.setSig(); this.persist(); this.frame();
    if (ui.overlay === this) ui.overlay = null; setCamHook(null); document.body.classList.remove('wardrobe');
    this.hidden.forEach(e => { e.style.visibility = ''; });
    if (this.prev.mode !== pl.mode) pl.setMode(this.prev.mode); pl.group.visible = this.prev.vis;
    c.camera.clearViewOffset(); c.camera.fov = this.prev.fov; c.camera.updateProjectionMatrix();
    this.root?.remove(); this.root = null; if (this.ui.save.has()) this.ui.saveNow();
  }
  // ---- turntable camera (wardrobe.gd: front three-quarter rest, +-35 degrees sway) ---------------------------------------------------
  pose(camera) {
    if (!this.opened) return false;
    const pl = this.ui.ctx.player, now = performance.now(), t = (now - this.t0) / 1000, p = pl.pos, hd = pl.heading;
    const idle = now - this.lastDrag > 3000, a = (idle ? Math.sin(t * Math.PI * 2 * 0.07) * 24 * Math.PI / 180 : 0) + 20 * Math.PI / 180 + this.user;
    const W = innerWidth, H = innerHeight, portrait = H > W && W < 760, r = this.panelBox(), d = portrait ? 3.1 / Math.max(0.42, 1 - r.h / H) : 2.85;
    camera.position.set(p.x + Math.sin(hd + a) * d, p.y + 1.14, p.z - Math.cos(hd + a) * d); camera.lookAt(p.x, p.y + 0.93, p.z);
    if (camera.fov !== 38) { camera.fov = 38; }
    const ox = portrait ? 0 : -r.w / 2, oy = portrait ? r.h / 2 : 0, key = W + 'x' + H + ox + oy;
    if (key !== this._vo) { this._vo = key; camera.setViewOffset(W, H, ox, oy, W, H); camera.updateProjectionMatrix(); }
    return true;
  }
  panelBox() { const e = this.panel; if (!e) return { w: 0, h: 0 }; const r = e.getBoundingClientRect(); return { w: r.width + 24, h: r.height + 24 }; }
  // ---- UI --------------------------------------------------------------------------------------------------------------------------------
  build() {
    const root = this.root = h('div', 'wr'); const D = this.draft;
    root.innerHTML = `<div class="wr-hit"></div><aside class="wr-panel panel"><header><h2>Wardrobe</h2><hr class="rule"></header><div class="wr-body"></div><footer><button class="btn chip wr-rand" type="button">Randomise</button><button class="btn primary chip wr-done" type="button">Done</button></footer></aside><div class="wr-hint caps">Drag to turn</div>`;
    (document.getElementById('ui') || document.body).appendChild(root); this.panel = root.querySelector('.wr-panel');
    const body = root.querySelector('.wr-body'); this.body = body;
    body.append(this.choice('build', 'Build', BUILDS.map(b => [b.id, b.name])), this.swatches('skin_tone', 'Skin', SKIN), this.stepper('hair', 'Hair', () => HAIR), this.swatches('hair_colour', 'Hair colour', HAIR_COLOURS),
      this.stepper('face', 'Face', () => FACES[D.build]), this.stepper('outfit', 'Outfit', () => OUTFITS.map(o => [o.id, o.name])), this.swatches('helmet_colour', 'Helmet colour', HELMET_COLOURS, 'Worn on wheels and with the cycling and skate outfits.'));
    dragScroll(body);
    root.querySelector('.wr-rand').onclick = () => { this.draft = randomLook(); this.refresh(); };
    root.querySelector('.wr-done').onclick = () => this.close();
    const hit = root.querySelector('.wr-hit'); let id = -1, x0 = 0;
    hit.addEventListener('pointerdown', e => { id = e.pointerId; x0 = e.clientX; hit.setPointerCapture(id); this.lastDrag = performance.now(); });
    hit.addEventListener('pointermove', e => { if (e.pointerId !== id) return; this.user -= (e.clientX - x0) * 0.01; x0 = e.clientX; this.lastDrag = performance.now(); });
    const up = e => { if (e.pointerId === id) id = -1; }; hit.addEventListener('pointerup', up); hit.addEventListener('pointercancel', up);
    addEventListener('keydown', this._k = e => { if (!this.opened) return; if (e.code === 'ArrowLeft') this.user += 0.15; else if (e.code === 'ArrowRight') this.user -= 0.15; else return; this.lastDrag = performance.now(); });
  }
  head(text, val) { const d = h('div', 'wr-head'); d.innerHTML = `<span class="caps">${esc(text)}</span><b></b>`; d._v = d.querySelector('b'); return d; }
  choice(key, label, opts) {
    const wrap = h('div', 'wr-row'), hd = this.head(label), row = h('div', 'seg'); wrap.append(hd, row); const btns = [];
    for (const [v, n] of opts) { const b = h('button', 'btn', esc(n)); b.type = 'button'; b.onclick = () => { this.draft[key] = v; if (key === 'build') this.draft = normalize(this.draft); this.refresh(); }; row.appendChild(b); btns.push([v, b]); }
    this.rows[key] = () => { btns.forEach(([v, b]) => b.classList.toggle('on', v === this.draft[key])); hd._v.textContent = ''; };
    return wrap;
  }
  swatches(key, label, list, note) {
    const wrap = h('div', 'wr-row'), hd = this.head(label), row = h('div', 'wr-sw'); wrap.append(hd, row); const btns = [];
    list.forEach(([n, col], i) => { const b = h('button', 'wr-dot'); b.type = 'button'; b.style.background = col; b.title = n; b.setAttribute('aria-label', n); b.onclick = () => { this.draft[key] = i; this.refresh(); }; row.appendChild(b); btns.push(b); });
    if (note) wrap.appendChild(h('div', 'note', esc(note)));
    this.rows[key] = () => { btns.forEach((b, i) => b.classList.toggle('on', i === this.draft[key])); hd._v.textContent = list[this.draft[key]][0]; };
    return wrap;
  }
  stepper(key, label, opts) {
    const wrap = h('div', 'wr-row'), hd = this.head(label), row = h('div', 'wr-step'); wrap.append(hd, row);
    const prev = h('button', '', '&lsaquo;'), next = h('button', '', '&rsaquo;'), name = h('div', 'wr-name'); prev.type = next.type = 'button'; prev.setAttribute('aria-label', 'Previous ' + label); next.setAttribute('aria-label', 'Next ' + label);
    row.append(prev, name, next);
    const step = d => { const o = opts(), i = Math.max(0, o.findIndex(x => x[0] === this.draft[key])); this.draft[key] = o[(i + d + o.length) % o.length][0]; this.refresh(); };
    prev.onclick = () => step(-1); next.onclick = () => step(1);
    this.rows[key] = () => { const o = opts(), f = o.find(x => x[0] === this.draft[key]) || o[0]; this.draft[key] = f[0]; name.textContent = f[1]; };
    return wrap;
  }
  refresh() {
    this.draft = normalize(this.draft); for (const k in this.rows) this.rows[k]();
    this.dsig = JSON.stringify(this.draft); this.frame();   // preview: the draft look on the real rider
  }
}
