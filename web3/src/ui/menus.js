// Title screen, pause menu and settings (Godot ui/menus.gd): Fraunces title over the live world, Continue / New Game / Free Play / Settings;
// pause = a sheet with Resume, tabs (Game, World, Display, Sound, Controls) and a drag-scrolling body. One layout serves desktop and phones:
// every control is >= 48 px, fonts follow the --u scale, safe-area padding, portrait + landscape (see ui.css). Settings are declarative:
// ui.addSetting({tab, type, ...}) lets any module add rows (season, weather, events, wardrobe, co-op...).
import { dragScroll } from './scroll.js';
import { ICON } from './icons.js';
import { solar, NOON } from '../env/solar.js';

const TABS = ['Game', 'World', 'Display', 'Sound', 'Controls'];
const VOL_LABEL = { master: 'Master volume', ambience: 'Ambience', sfx: 'Effects', vehicle: 'Vehicles', music: 'Music', ui: 'Interface' };
const KEYS = [
  ['Move', 'W A S D / arrows'], ['Look', 'drag the mouse, or Q E (double-click to capture the mouse)'], ['Sprint', 'Shift'], ['Jump / climb', 'Space'], ['Descend (jetpack)', 'Ctrl / C'],
  ['Switch wheels', 'Tab, or 1 2 3 4'], ['Use', 'F: talk, eat, bus, garden, litter, BCycle, hammock, elevator'], ['Map', 'M'], ['Hammock', 'H beside two trees (again to pack up)'], ['Bell', 'B'],
  ['Photo', 'P'], ['Time of day', 'N (next hour)'], ['Frame rate', 'F3'], ['Pause', 'Esc'],
];
const TOUCH_HELP = [
  ['Gamepad', 'Left stick moves, right stick looks, A jumps, X uses, Y switches rides, L3 sprints, Start pauses, Back opens the map'],
  ['Move', 'the left thumb: a floating stick'], ['Look', 'drag anywhere on the right'], ['Use', 'the big round button (talk, eat, bus, hammock...)'], ['Jump', 'the arrow; on the jetpack it is the power button: hold to climb, release and gravity descends'],
  ['Sprint', 'the double chevron (hold)'], ['Wheels', 'the bicycle switches ride'], ['Map / Pause', 'the round chips, top right'],
];
// the sun's real rising / setting hour for the current season (env solar path, the Godot env.gd solar()), so Sunrise is never dark in fall / winter
function sunTimes(season) {
  const n = NOON[season] ?? 13.4; let rise = 6.6, set = 18.6;
  for (let t = 0; t <= n; t += 0.02) if (solar(t, season)[0] >= 0) { rise = t; break; }
  for (let t = 24; t >= n; t -= 0.02) if (solar(t, season)[0] >= 0) { set = t; break; }
  return { rise, set, noon: n };
}
const timePresets = () => {
  const season = window.__srs?.env?.season || 'fall', t = sunTimes(season);
  return [['Sunrise', Math.min(23.9, t.rise + 0.2)], ['Noon', t.noon], ['Sunset', Math.max(0, t.set - 0.45)], ['Midnight', 0]];
};

const h = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

export class Menus {
  constructor(root, ui) {
    this.ui = ui; this.fullscreenAbort = new AbortController();
    this.titleEl = h('div', 'screen hidden'); this.titleEl.id = 'title'; this.titleEl.style.background = `url('${import.meta.env.BASE_URL}ui/loading/b7_falls_ultra.png') center / cover`;
    this.pauseEl = h('div', 'screen hidden'); this.pauseEl.id = 'pause';
    this.mapEl = h('div', 'screen hidden'); this.mapEl.id = 'mapov';
    root.append(this.titleEl, this.pauseEl, this.mapEl);
    this.stillTimer = setInterval(()=>{if(this.ui.state==='title'){const names=['b7_falls_ultra','b7_unity_ultra','b7_mchan_ultra'];this.stillIndex=((this.stillIndex||0)+1)%names.length;this.titleEl.style.background=`url('${import.meta.env.BASE_URL}ui/loading/${names[this.stillIndex]}.png') center / cover`;}},12000);
    this.defs = []; this.builtin();
  }
  // ---- setting registry -----------------------------------------------------------------------------
  addSetting(def) { this.defs.push(def); }
  builtin() {
    const U = this.ui, S = () => U.settings;
    const D = d => this.defs.push(d);
    D({ tab: 'Game', type: 'action', label: 'Get unstuck', where: 'pause', fn: () => { U.resume(); U.ctx.unstuck?.(); } });
    D({ tab: 'Game', type: 'action', label: 'Save now', where: 'pause', fn: (e) => { U.saveNow(); const b = e.currentTarget; b.textContent = 'Saved'; setTimeout(() => { b.textContent = 'Save now'; }, 1200); } });
    D({ tab: 'Game', type: 'action', label: 'Quit to title', where: 'pause', order: 99, fn: () => { if (window.confirm('Save your progress and return to title?')) U.toTitle(); } });
    D({ tab: 'World', type: 'time', where: 'pause' });
    D({ tab: 'Display', type: 'seg', label: 'Quality', key: 'quality', options: [['Basic', 'Basic'], ['Low', 'Low'], ['High', 'High'], ['Ultra', 'Ultra']], where: 'both' });
    D({ tab: 'Display', type: 'seg', label: 'Render resolution', key: 'renderRes', options: [['Auto', 'Auto'], ['720p', '720p'], ['1080p', '1080p'], ['Native', 'Native']], where: 'both' });
    D({ tab: 'Display', type: 'toggle', label: 'Frame rate (F3)', key: 'showFps', where: 'both' });
    D({ tab: 'Display', type: 'toggle', label: 'Minimap', key: 'minimap', where: 'both' });
    D({ tab: 'Display', type: 'toggle', label: 'Rotate minimap with the camera', key: 'minimapRotate', where: 'both' });
    D({ tab: 'Display', type: 'fullscreen', where: 'both' });
    for (const k of Object.keys(VOL_LABEL)) D({ tab: 'Sound', type: 'slider', label: VOL_LABEL[k], key: 'volume.' + k, min: 0, max: 1, step: 0.05, fmt: v => Math.round(v * 100) + '%', where: 'both' });
    D({ tab: 'Controls', type: 'slider', label: 'Touch look sensitivity', key: 'lookSens', min: 0.25, max: 2, step: 0.05, fmt: v => v.toFixed(2), where: 'both', when: () => document.body.classList.contains('touch') });
    D({ tab: 'Controls', type: 'action', label: 'Reset touch sensitivity', where: 'both', when: () => document.body.classList.contains('touch'), fn: () => { U.setSetting('lookSens', 0.5); this.refreshOpen(); } });
    D({ tab: 'Controls', type: 'controls', where: 'both' });
    void S;
  }
  get(key) { const s = this.ui.settings; return key.startsWith('volume.') ? s.volume[key.slice(7)] : s[key]; }
  buildPages(where) {
    const pages = {}; const U = this.ui;
    for (const t of TABS) pages[t] = h('div', 'page');
    for (const d of this.defs.slice().sort((a, b) => (a.order || 0) - (b.order || 0))) {
      if (d.where && d.where !== 'both' && d.where !== where) continue;
      if (d.when && !d.when()) continue;
      const host = pages[d.tab] || (pages[d.tab] = h('div', 'page'));
      const row = this.row(d, where); if (row) host.appendChild(row);
    }
    for (const t of Object.keys(pages)) if (!pages[t].childElementCount) { if (TABS.includes(t)) delete pages[t]; }
    void U; return pages;
  }
  row(d, where) {
    const U = this.ui;
    switch (d.type) {
      case 'heading': return h('div', 'caps', esc(d.label));
      case 'note': return h('div', 'note', esc(d.text));
      case 'toggle': {
        const t = h('div', 'toggle', `<span class="t">${esc(d.label)}</span><span class="sw"></span>`); t.setAttribute('role', 'switch'); t.tabIndex = 0;
        const get = d.get || (() => !!this.get(d.key)); const set = d.set || (v => U.setSetting(d.key, v));
        const paint = () => t.setAttribute('aria-checked', String(!!get())); paint();
        const flip = () => { set(!get()); paint(); };
        t.addEventListener('click', flip); t.addEventListener('keydown', e => { if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); flip(); } });
        return t;
      }
      case 'seg': {
        const f = h('div', 'field'); f.appendChild(h('span', 'lab caps', esc(d.label))); const s = h('div', 'seg');
        const get = d.get || (() => this.get(d.key)); const set = d.set || (v => U.setSetting(d.key, v));
        const btns = d.options.map(([v, l]) => { const b = h('button', 'btn', esc(l)); b.type = 'button'; b.addEventListener('click', () => { set(v); paint(); }); s.appendChild(b); return [v, b]; });
        const paint = () => btns.forEach(([v, b]) => b.classList.toggle('on', v === get())); paint(); f.appendChild(s); if (d.note) f.appendChild(h('div', 'note', esc(d.note))); return f;
      }
      case 'slider': {
        const f = h('div', 'field'); f.appendChild(h('span', 'lab caps', esc(d.label)));
        const r = h('div', 'slider', `<input type="range" min="${d.min}" max="${d.max}" step="${d.step}"><span class="v"></span>`); const i = r.querySelector('input'), v = r.querySelector('.v');
        const get = d.get || (() => this.get(d.key)); const set = d.set || (x => U.setSetting(d.key, x));
        const paint = () => { const val = +get(); i.value = val; v.textContent = d.fmt ? d.fmt(val) : val; i.style.setProperty('--p', ((val - d.min) / (d.max - d.min) * 100) + '%'); }; paint();
        i.addEventListener('input', () => { set(+i.value); paint(); }); f.appendChild(r); return f;
      }
      case 'select': {
        const f = h('div', 'field'); f.appendChild(h('span', 'lab caps', esc(d.label)));
        const s = h('div', 'seg'); const opts = typeof d.options === 'function' ? d.options() : d.options;
        opts.forEach(([v, l]) => { const b = h('button', 'btn', esc(l)); b.type = 'button'; b.addEventListener('click', () => { d.set(v); [...s.children].forEach(c => c.classList.remove('on')); b.classList.add('on'); }); if (v === d.get()) b.classList.add('on'); s.appendChild(b); });
        f.appendChild(s); return f;
      }
      case 'action': { const b = h('button', 'btn' + (d.cls ? ' ' + d.cls : ''), esc(d.label)); b.type = 'button'; b.addEventListener('click', d.fn); return b; }
      case 'custom': { const f = h('div', 'field'); d.build(f, U); return f; }
      case 'fullscreen': {
        const b = h('button', 'btn', 'Fullscreen'); b.type = 'button';
        const paint = () => { b.textContent = (document.fullscreenElement || document.webkitFullscreenElement) ? 'Exit fullscreen' : 'Enter fullscreen'; };
        paint();
        b.addEventListener('click', async () => {
          try {
            if (document.fullscreenElement || document.webkitFullscreenElement) await (document.exitFullscreen?.() ?? document.webkitExitFullscreen?.());
            else if (document.documentElement.requestFullscreen) await document.documentElement.requestFullscreen();
            else if (document.documentElement.webkitRequestFullscreen) document.documentElement.webkitRequestFullscreen();
            else U.hud.toast('Fullscreen is unavailable in this browser. Add the game to your home screen for a full screen view.');
          } catch { U.hud.toast('The browser could not enter fullscreen.'); }
          paint();
        });
        document.addEventListener('fullscreenchange', paint, { signal: this.fullscreenAbort?.signal });
        return b;
      }
      case 'time': return this.timeRow();
      case 'controls': {
        const f = h('div', 'field'); const touch = document.body.classList.contains('touch');
        f.appendChild(h('div', 'keys', (touch ? TOUCH_HELP.map(([k, v]) => `<kbd>${esc(k)}</kbd><span class="d">${esc(v)}</span>`).join('') + '<h4 class="caps">Keyboard</h4>' : '') + KEYS.map(([k, v]) => `<kbd>${esc(k)}</kbd><span class="d">${esc(v)}</span>`).join('')));
        return f;
      }
    }
    return null;
  }
  timeRow() {
    const U = this.ui, f = h('div', 'field');
    f.appendChild(h('span', 'lab caps', 'Time of day'));
    const r = h('div', 'slider', '<input type="range" min="0" max="24" step="0.25"><span class="v"></span>'); const i = r.querySelector('input'), v = r.querySelector('.v');
    const fmt = x => { const hh = Math.floor(x) % 24, mm = Math.round((x % 1) * 60) % 60; return String(hh).padStart(2, '0') + ':' + String(mm).padStart(2, '0'); };
    const paint = x => { i.value = x; v.textContent = fmt(x); i.style.setProperty('--p', (x / 24 * 100) + '%'); }; paint(U.ctx.getHour());
    i.addEventListener('input', () => { U.ctx.setHour(+i.value); paint(+i.value); });
    f.appendChild(r);
    const row = h('div', 'seg'); row.style.marginTop = '.4em';
    for (const [n] of timePresets()) { const b = h('button', 'btn', n); b.type = 'button'; b.addEventListener('click', () => { const hr = timePresets().find(p => p[0] === n)[1]; U.ctx.setHour(hr); paint(hr); }); row.appendChild(b); }
    f.appendChild(row);
    const fr = this.row({ type: 'toggle', label: 'Freeze the clock', get: () => U.frozen, set: v => { U.frozen = v; } });
    fr.style.marginTop = '.4em'; f.appendChild(fr);
    return f;
  }
  // ---- sheet with tabs ------------------------------------------------------------------------------
  sheet(title, pages, { resume, footer } = {}) {
    const sh = h('section', 'panel sheet'); const head = h('header'); head.appendChild(h('h2', '', esc(title)));
    if (resume) { head.appendChild(resume); head.appendChild(this.row({ type: 'fullscreen' }, 'pause')); }
    const names = Object.keys(pages); const tabs = h('nav', 'tabs'); const body = h('div', 'body');
    const btns = {};
    const show = n => { for (const k of names) { pages[k].classList.toggle('on', k === n); btns[k].classList.toggle('on', k === n); } body.scrollTop = 0; this.lastTab = n; };
    for (const n of names) { const b = h('button', 'btn', esc(n)); b.type = 'button'; b.addEventListener('click', () => show(n)); tabs.appendChild(b); btns[n] = b; body.appendChild(pages[n]); }
    head.appendChild(tabs); sh.append(head, body); if (footer) sh.appendChild(footer);
    dragScroll(body); show(names.includes(this.lastTab) ? this.lastTab : names[0]);
    sh.show = show; return sh;
  }
  // ---- title ------------------------------------------------------------------------------------------
  showTitle() {
    const U = this.ui, has = U.save.has(), el = this.titleEl; this.fullscreenAbort.abort(); this.fullscreenAbort = new AbortController(); el.innerHTML = '';
    el.appendChild(h('div', 'scrim'));
    const col = h('div', 'col');
    col.innerHTML = '<h1>Swamp Rabbit<br>Surfers</h1><span class="tag caps">Greenville, South Carolina</span><hr class="rule">';
    const menu = h('div', 'menu'); col.appendChild(menu);
    const mk = (label, fn, cls = '') => { const b = h('button', 'btn ' + cls, label); b.type = 'button'; b.addEventListener('click', fn); menu.appendChild(b); return b; };
    const cont = mk('Continue', () => U.begin('continue')); cont.disabled = !has;
    mk('New Game', () => this.showModeChoice());
    mk('Game Slots', () => this.showSlots());
    mk('Wardrobe', () => U.wardrobe?.open('title'));
    const side = h('div', 'side hidden'); let sheet = null;
    mk('Settings', () => {
      if (!sheet) { const pages = this.buildPages('title'); for (const k of Object.keys(pages)) if (k === 'Game' && false) delete pages[k]; const foot = h('footer'); const back = h('button', 'btn', 'Back'); back.type = 'button'; back.addEventListener('click', () => side.classList.add('hidden')); foot.appendChild(back);
        sheet = this.sheet('Settings', pages, { footer: foot }); side.appendChild(sheet); }
      side.classList.toggle('hidden');
    });
    menu.appendChild(this.row({ type: 'fullscreen' }, 'title'));
    el.append(col, side, h('div', 'ver', 'Swamp Rabbit Surfers &middot; web'));
    this.titleEl.classList.remove('hidden'); requestAnimationFrame(() => el.classList.add('show'));
    this.side = side; (has ? cont : menu.children[1]).focus?.({ preventScroll: true });
  }
  showSlots(){
    const shade=h('div','screen show');shade.style.cssText='align-items:center;justify-content:center;background:#18120ded;z-index:10';
    const panel=h('section','panel');panel.append(h('h2','','Game Slots'));
    for(const slot of this.ui.save.slots()){const b=h('button','btn',`Slot ${slot.id} · ${slot.data?(slot.data.freePlay?'Free Play':'Story'):'Empty'}`);b.disabled=!slot.data;b.onclick=()=>{this.ui.save.chooseSlot(slot.id);shade.remove();this.ui.begin('continue');};panel.append(b);}
    const back=h('button','btn','Back');back.onclick=()=>shade.remove();panel.append(back);shade.append(panel);this.titleEl.append(shade);back.focus();
  }
  showModeChoice() {
    if(!this.ui.save.slots().some(s=>!s.data)){this.showSlots();return;}

    const U = this.ui, shade = h('div', 'screen show');
    shade.style.cssText = 'align-items:center;justify-content:center;background:rgb(18 11 8/.6);z-index:5;padding:16px';
    const p = h('div','panel');p.style.cssText='width:min(26em,100%)';
    p.innerHTML='<h2>New Game</h2>';
    for (const [label,kind,detail] of [['Story','story','Explore, meet your neighbors and earn new rides.'],['Free Play','free','Every ride unlocked. Unlimited sprint and jetpack.']]) {
      const b=h('button','btn',label);b.type='button';b.addEventListener('click',()=>{shade.remove();U.begin(kind);});p.append(b,h('p','note',detail));
    }
    const back=h('button','btn','Back');back.type='button';back.addEventListener('click',()=>shade.remove());p.append(back);shade.append(p);this.titleEl.append(shade);p.querySelector('button').focus();
  }
  confirmNew(free) {
    const U = this.ui;
    if (!U.save.has()) return U.begin(free ? 'free' : 'story');
    const shade = h('div', 'screen show'); shade.style.cssText = 'align-items:center;justify-content:center;background:rgb(18 11 8/.6);z-index:5;padding:16px';
    const p = h('div', 'panel'); p.style.cssText = 'width:min(26em,100%)';
    p.innerHTML = `<h2 style="margin:0 0 .3em;font:640 1.7em var(--serif)">Start over?</h2><p class="note">Your saved ride will be replaced.${free ? ' Free play unlocks every ride and look, with unlimited sprint and jetpack.' : ' Story: explore, meet your neighbors and earn new rides.'}</p>`;
    const go = h('button', 'btn primary', free ? 'Free Play' : 'New Game'), no = h('button', 'btn center', 'Back'); no.style.marginTop = '.5em';
    go.addEventListener('click', () => { shade.remove(); U.begin(free ? 'free' : 'story'); }); no.addEventListener('click', () => shade.remove());
    p.append(go, no); shade.appendChild(p); this.titleEl.appendChild(shade); go.focus?.({ preventScroll: true });
  }
  hideTitle() { const e = this.titleEl; e.classList.remove('show'); setTimeout(() => { if (!e.classList.contains('show')) e.classList.add('hidden'); e.innerHTML = ''; }, 380); }
  // ---- pause -----------------------------------------------------------------------------------------
  showPause() {
    const U = this.ui, el = this.pauseEl; this.fullscreenAbort?.abort(); this.fullscreenAbort = new AbortController(); el.innerHTML = ''; el.appendChild(h('div', 'scrim'));
    const resume = h('button', 'btn primary resume', 'Resume'); resume.type = 'button'; resume.style.marginTop = '.6em'; resume.addEventListener('click', () => U.resume());
    this.pauseSheet = this.sheet('Paused', this.buildPages('pause'), { resume }); el.appendChild(this.pauseSheet);
    el.classList.remove('hidden'); requestAnimationFrame(() => el.classList.add('show')); resume.focus?.({ preventScroll: true });
  }
  refreshOpen() { if (this.ui.state === 'pause') this.showPause(); }
  hidePause() { const e = this.pauseEl; e.classList.remove('show'); setTimeout(() => { if (!e.classList.contains('show')) { e.classList.add('hidden'); e.innerHTML = ''; } }, 360); }
}
