// HUD (Godot ui/hud.gd): top-left card (coin + Rabbit Bucks, wheels, place, status rows), place banner, toast, interaction prompt pill,
// compass strip (touch), minimap, fps pill, controls hint. DOM text is written only on change (no per-frame strings).
// Event bus (window CustomEvents, so any module can drive the HUD without importing it):
//   srs:toast {text}            a message toast (7 s)             srs:prompt {text, key?}   interaction prompt pill ('' / null hides)
//   srs:info {text}             status rows on the card           srs:coins {bucks, gain}    coin counter (also Save.addBucks)
//   srs:banner {text}           big place banner                  srs:hint {text}            controls hint bar
import { ICON } from './icons.js';
import { MapView } from './minimap.js';

export const MODE_NAME = { walk: 'On foot', bike: 'Bike', ebike: 'E-bike', skates: 'Skates', trishaw: 'Trishaw', jetpack: 'Jetpack', plane: 'Plane' };
const COMPASS = { 0: 'N', 45: 'NE', 90: 'E', 135: 'SE', 180: 'S', 225: 'SW', 270: 'W', 315: 'NW' };

export class Hud {
  constructor(root, ui) {
    this.ui = ui;
    const el = this.el = document.createElement('div'); el.id = 'hudroot'; el.className = 'off';
    el.innerHTML = `
      <div id="card" class="pill"><div class="r1"><span class="coin">${ICON.coin}</span><span class="bucks">0</span><span class="mode caps"></span></div>
        <span class="gain"></span><div class="place caps"></div><div class="info"></div></div>
      <div id="banner"><span class="caps"></span></div>
      <div id="compass"><div class="strip"></div></div>
      <div id="minimap" class="off"><canvas></canvas></div>
      <div id="fps" class="pill caps off">-- FPS</div>
      <div id="toast" class="pill"></div>
      <div id="prompt" class="pill" style="display:none"><span class="kc">F</span><span class="t"></span></div>
      <div id="hint" class="pill"></div>`;
    root.appendChild(el);
    const $ = s => el.querySelector(s);
    this.e = { bucks: $('.bucks'), coin: $('.coin'), mode: $('.mode'), place: $('.place'), info: $('.info'), gain: $('.gain'), banner: $('#banner'), bannerT: $('#banner span'),
      compass: $('#compass'), strip: $('#compass .strip'), minimap: $('#minimap'), mmc: $('#minimap canvas'), fps: $('#fps'), toast: $('#toast'), prompt: $('#prompt'),
      pkey: $('#prompt .kc'), ptxt: $('#prompt .t'), hint: $('#hint'), card: $('#card') };
    this.s = { bucks: -1, mode: '', place: '\u0001', info: '', prompt: '\u0001', heading: 1e9 };
    this.toastT = 0; this.bannerT = 0; this.placeT = 0; this.mmT = 0; this.hintT = 0; this.acc = 0; this.nfr = 0; this.places = null; this.placeOverride = null;
    this.buildCompass();
    addEventListener('srs:toast', e => this.toast(e.detail?.text));
    addEventListener('srs:prompt', e => this.prompt(e.detail?.text, e.detail?.key));
    addEventListener('srs:info', e => this.info(e.detail?.text));
    addEventListener('srs:banner', e => this.banner(e.detail?.text));
    addEventListener('srs:hint', e => this.hint(e.detail?.text, e.detail?.secs));
    addEventListener('srs:coins', e => this.setBucks(e.detail?.bucks, e.detail?.gain));
    addEventListener('srs:place', e => { this.placeOverride = e.detail?.name || null; this.placeT = 0; });
  }
  attach(ctx) { this.ctx = ctx; this.mm = new MapView(this.e.mmc, ctx.meta, this.ui.mapData); this.loadPlaces(); }
  async loadPlaces() {
    try { const r = await fetch(this.ctx.BASE + 'ui/places.json'); if (r.ok) this.places = this.ui.mapData.places = (await r.json()).sort((a, b) => a.k - b.k); } catch { /* optional */ }
    try { const r = await fetch(this.ctx.BASE + 'ui/map.json'); if (r.ok) Object.assign(this.ui.mapData, await r.json()); } catch { /* optional */ }
  }
  placeAt(x, z) {
    if (this.placeOverride) return this.placeOverride;
    for (const p of this.places || []) {
      const b = p.b; if (x < b[0] || x > b[2] || z < b[1] || z > b[3]) continue;
      for (const ring of p.r) if (inPoly(x, z, ring)) return p.n;
    }
    return '';
  }
  show(v) { this.el.classList.toggle('off', !v); }
  setBucks(n, gain) {
    if (n == null || n === this.s.bucks) return;
    if (gain > 0 && this.s.bucks >= 0) {
      const g = this.e.gain; g.textContent = '+' + gain; g.classList.remove('go'); void g.offsetWidth; g.classList.add('go');
      this.e.coin.classList.add('pulse'); setTimeout(() => this.e.coin.classList.remove('pulse'), 220);
    }
    this.s.bucks = n; this.e.bucks.textContent = n;
  }
  setMode(m) { if (m === this.s.mode) return; this.s.mode = m; this.e.mode.textContent = (MODE_NAME[m] || m).toUpperCase(); }
  toast(t) { const e = this.e.toast; if (!t) { e.classList.remove('show'); this.toastT = 0; return; } e.textContent = t.replace(/\n/g, '   '); e.classList.add('show'); this.toastT = 6.5; }
  banner(t) { if (!t) return; this.e.bannerT.textContent = t.toUpperCase(); this.e.banner.classList.add('show'); this.bannerT = 5.2; }
  prompt(t, key) {
    if ((t || '') === this.s.prompt && !key) return; this.s.prompt = t || '';
    const p = this.e.prompt; p.style.display = t ? '' : 'none'; if (!t) return;
    this.e.ptxt.textContent = t;
    const touch = document.body.classList.contains('touch');
    if (touch) this.e.pkey.innerHTML = ICON.tap.replace('<svg', '<svg fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"'); else this.e.pkey.textContent = key || 'F';
  }
  info(t) { t = t || ''; if (t === this.s.info) return; this.s.info = t; this.e.info.textContent = t; this.e.info.style.display = t ? '' : 'none'; }
  hint(t, secs = 14) { if (!t) { this.e.hint.classList.remove('show'); return; } this.e.hint.innerHTML = t; this.e.hint.classList.add('show'); this.hintT = secs; }
  buildCompass() {
    // 720 px of strip covers 360 degrees (2 px per degree); three copies so it wraps
    let h = ''; for (let k = -1; k <= 1; k++) for (let d = 0; d < 360; d += 15) {
      const x = (d + k * 360) * 2; const lab = COMPASS[d];
      h += lab ? `<b class="${lab === 'N' ? 'n' : ''}" style="left:${x}px">${lab}</b>` : `<i style="left:${x}px"></i>`;
    }
    this.e.strip.innerHTML = h;
  }
  applyPrefs(s) {
    this.e.minimap.classList.toggle('off', !s.minimap || this.ui.mapOpen);
    this.e.fps.classList.toggle('off', !s.showFps);
  }
  // per frame (rawDt seconds): cheap, text only on change
  frame(rawDt, dt, now, cam) {
    const ctx = this.ctx, p = ctx.player, S = this.ui.settings;
    this.setMode(p.mode); this.setBucks(this.ui.save.bucks());
    if (this.toastT > 0 && (this.toastT -= dt) <= 0) this.e.toast.classList.remove('show');
    if (this.bannerT > 0 && (this.bannerT -= dt) <= 0) this.e.banner.classList.remove('show');
    if (this.hintT > 0 && (this.hintT -= dt) <= 0) this.e.hint.classList.remove('show');
    if ((this.placeT -= dt) <= 0) {
      this.placeT = 0.5; const np = this.placeAt(p.pos.x, p.pos.z);
      if (np !== this.s.place) { if (np && this.s.place !== '\u0001') this.banner(np); this.s.place = np; this.e.place.textContent = (np || 'Greenville').toUpperCase(); }
    }
    if (S.showFps) {
      this.acc += rawDt; this.nfr++;
      if (this.acc > 0.5) { this.e.fps.textContent = `${Math.round(this.nfr / this.acc)} FPS  ${(this.acc / this.nfr * 1000).toFixed(1)} MS`; this.acc = 0; this.nfr = 0; }
    }
    if (document.body.classList.contains('touch') || this.ui.mapOpen) {
      // heading of the camera (camYaw: the camera looks along it)
      const hd = (((ctx.camYaw?.() ?? 0) * 180 / Math.PI) % 360 + 360) % 360;
      if (Math.abs(hd - this.s.heading) > 0.25) { this.s.heading = hd; this.e.strip.style.transform = `translateX(${-(hd + 360) * 2}px)`; }
    }
    if (S.minimap && !this.ui.mapOpen && (this.mmT -= dt) <= 0) {
      this.mmT = 1 / 24; this.mm.draw(p.pos.x, p.pos.z, p.heading, 190, { rotate: S.minimapRotate, yaw: ctx.camYaw?.() ?? 0, loop: loopRoute() });
    }
  }
}
export const loopRoute = () => { const l = window.__srs?.interact?.loop; return l && l.shown ? l.route : null; };
function inPoly(x, z, r) {
  let c = false;
  for (let i = 0, j = r.length - 1; i < r.length; j = i++) {
    const a = r[i], b = r[j];
    if ((a[1] > z) !== (b[1] > z) && x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]) c = !c;
  }
  return c;
}
