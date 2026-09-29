// Web UI controller: state machine (loading -> title -> play <-> pause/map), settings application, save/restore, HUD + touch + menus.
// main.js wiring (three hooks): `const ui = createUI({q, benchMode, BASE})` early, `ui.attach(ctx)` once the game exists, then per frame
//   `ui.playing` / `ui.paused` gate the simulation, `ui.frame(rawDt, dt)` after render, `ui.titleCam(camera, t)` for the vista, `ui.onReady()`.
// Any module can talk to the UI with window CustomEvents (see hud.js / touch.js headers) and register settings rows with ui.addSetting().
import './ui.css';
import { Save, isMobile } from '../save.js';
import { typing } from './hotkeys.js';
import { Hud, loopRoute } from './hud.js';
import { TouchControls } from './touch.js';
import { Menus } from './menus.js';
import { MapView } from './minimap.js';

const TITLE_HOUR = 16.4;   // late-afternoon gold (Godot: 18:30 fall)
const SKIP_PARAMS = ['at', 'mode', 'hour', 'shot', 'notitle', 'alt', 'pitch', 'bench'];

export function createUI({ q, benchMode, BASE }) {
  const skipTitle = SKIP_PARAMS.some(k => q.has(k)) && !q.has('title');
  const explicitRender = benchMode || q.has('pr') || q.has('shadows');
  const root = document.createElement('div'); root.id = 'ui'; document.body.appendChild(root);
  document.body.classList.toggle('portrait', innerHeight > innerWidth);
  addEventListener('resize', () => document.body.classList.toggle('portrait', innerHeight > innerWidth));

  let state = skipTitle ? 'play' : 'loading';
  const ui = {
    save: Save, settings: Save.settings, mapData: {}, skipTitle,
    get state() { return state; }, set state(v) { state = v; document.body.dataset.ui = v; }, frozen: false, mapOpen: false, ctx: null,
    get playing() { return this.state === 'play' && !this.mapOpen; },
    get paused() { return this.state === 'pause' || this.mapOpen; },
    get clockFrozen() { return this.frozen || this.state === 'title'; },
    get freePlay() { return !!Save.settings.freePlay; },
    features: { fullMap: false },
    addSetting(d) { menus.addSetting(d); },
    setSetting(key, value) { Save.set(key, value); apply(key, value); },
  };
  const hud = ui.hud = new Hud(root, ui);
  const touch = ui.touch = new TouchControls(root, ui);
  const menus = ui.menus = new Menus(root, ui);
  document.body.dataset.ui = state;
  const loadEl = document.getElementById('load');

  // ---- loading screen: tips ---------------------------------------------------------------------------
  let tips = [], tipI = 0, tipT = 0;
  fetch(BASE + 'ui/tips.json').then(r => r.json()).then(t => { tips = t; tipI = Math.floor(Math.random() * t.length); showTip(); }).catch(() => {});
  const factEl = () => loadEl?.querySelector('.fact');
  function showTip() { const f = factEl(); if (f && tips.length) f.textContent = tips[tipI % tips.length]; }
  const tipTimer = setInterval(() => { const f = factEl(); if (!f || !tips.length) return clearInterval(tipTimer); f.style.opacity = 0; setTimeout(() => { tipI++; showTip(); f.style.opacity = 1; }, 800); }, 6000);

  // ---- settings application ------------------------------------------------------------------------------
  function applyRender() {
    const c = ui.ctx; if (!c || explicitRender && !ui._userRender) return;
    const s = Save.settings, dpr = devicePixelRatio || 1, short = Math.min(innerWidth, innerHeight);
    let pr;
    if (s.renderRes === 'Native') pr = dpr;
    else if (s.renderRes === '720p') pr = 720 / short;
    else if (s.renderRes === '1080p') pr = 1080 / short;
    else pr = Math.min(dpr, s.quality === 'Low' ? 1.25 : 1.5);
    c.renderer.setPixelRatio(Math.max(0.5, Math.min(pr, dpr)));
    const sh = s.quality !== 'Low';
    if (c.renderer.shadowMap.enabled !== sh) { c.renderer.shadowMap.enabled = sh; c.scene.traverse(o => { if (o.material) (Array.isArray(o.material) ? o.material : [o.material]).forEach(m => m.needsUpdate = true); }); }
    c.renderer.setSize(innerWidth, innerHeight, false);
  }
  function apply(key, value) {
    if (key === 'quality' || key === 'renderRes') { ui._userRender = true; applyRender(); }
    else if (key === 'showFps' || key === 'minimap') hud.applyPrefs(Save.settings);
    else if (key === 'freePlay') { ui.ctx?.player.setFreePlay?.(!!value); try { localStorage.setItem('srs.freeplay', value ? '1' : '0'); } catch { /* */ } Save.data.freePlay = !!value; Save._dirty = true; window.dispatchEvent(new CustomEvent('srs:toast', { detail: { text: value ? 'Free play: every ride and look unlocked.' : 'Free play off: rides as earned.' } })); }
    const dbg = document.getElementById('hud'); if (dbg && key === 'showFps') dbg.style.display = value ? '' : 'none';
  }

  // ---- attach ----------------------------------------------------------------------------------------------
  ui.attach = (ctx) => {
    ui.ctx = ctx; ctx.BASE = BASE; ctx.getSettings = () => Save.settings;
    hud.attach(ctx); touch.attach(ctx);
    ctx.start = ctx.meta.start; ctx.falls = (ctx.meta.landmarks || []).find(l => l.id === 'reedy_river_falls') || { x: 21, z: 76 };
    ctx.unstuck ||= () => { const p = ctx.player; p.place(p.pos.x, p.pos.z, p.heading); p.pos.y += 1.5; };
    if (isMobile() || 'ontouchstart' in window) touch.enable(true);
    else addEventListener('touchstart', () => touch.enable(true), { once: true, passive: true });
    hud.applyPrefs(Save.settings);
    const dbg = document.getElementById('hud'); if (dbg && !benchMode) dbg.style.display = Save.settings.showFps ? '' : 'none';
    applyRender();
    if (Save.settings.freePlay) ctx.player.setFreePlay?.(true);
    hud.setBucks(Save.bucks());
    if (skipTitle) { hud.show(true); showHint(); }
  };

  const hintHtml = () => touch.on ? 'Left thumb moves &middot; drag to look &middot; round buttons: use, jump, sprint, wheels' :
    '<b>WASD</b> move &middot; drag the mouse / <b>Q E</b> look &middot; <b>Space</b> jump &middot; <b>Shift</b> sprint &middot; <b>Tab</b> wheels &middot; <b>F</b> use &middot; <b>M</b> map &middot; <b>Esc</b> pause';
  const showHint = () => hud.hint(hintHtml(), 12);

  // ---- flow -----------------------------------------------------------------------------------------------
  ui.onReady = () => {
    if (ui.veil) { ui.veil = false; loadEl.classList.remove('veil'); loadEl.style.opacity = 0; setTimeout(() => { loadEl.style.display = 'none'; }, 700); return; }
    if (!ui.loaded) { ui.loaded = true; loadEl.style.opacity = 0; setTimeout(() => { loadEl.style.display = 'none'; }, 700); clearInterval(tipTimer); }
    if (ui.state !== 'loading') return;                    // a teleport that needed no veil, or ?at= / ?bench (no title)
    ui.state = 'title'; ui.ctx.setHour(q.has('hour') ? +q.get('hour') : TITLE_HOUR); ui.ctx.player.group.visible = false; ui.titleFov = true; menus.showTitle();
  };
  ui.begin = (kind) => {
    const c = ui.ctx, S = Save;
    let r = null;
    if (kind === 'continue' && S.has()) { r = S.data; Save.settings.freePlay = !!r.freePlay; } else S.newGame(kind === 'free');
    menus.hideTitle(); c.player.group.visible = true;
    c.player.setFreePlay?.(!!Save.settings.freePlay); try { localStorage.setItem('srs.freeplay', Save.settings.freePlay ? '1' : '0'); } catch { /* */ }
    const x = r?.pos?.x ?? c.start[0], z = r?.pos?.z ?? c.start[1], hd = r?.pos?.heading;
    c.player.setMode(r?.mode || 'bike');
    ui.frozen = false; c.setHour(r?.hour ?? 10);
    const far = c.teleport(x, z, hd, r?.pos?.alt || 0);
    if (far) { ui.veil = true; loadEl.style.display = ''; loadEl.classList.add('veil'); loadEl.style.opacity = 1; }
    ui.state = 'play'; hud.show(true); hud.setBucks(S.bucks()); hud.applyPrefs(Save.settings); showHint();
    if (kind !== 'continue') window.dispatchEvent(new CustomEvent('srs:newgame', { detail: { free: kind === 'free' } }));
    window.dispatchEvent(new CustomEvent('srs:begin', { detail: { kind, save: S.data } }));
    canvasFocus();
  };
  const canvasFocus = () => { document.activeElement?.blur?.(); };
  ui.pause = () => { if (ui.state !== 'play' && !ui.mapOpen) return; if (ui.mapOpen) ui.toggleMap(false); ui.saveNow(); ui.state = 'pause'; touch.releaseAll(); hud.show(false); menus.showPause(); if (document.pointerLockElement) document.exitPointerLock(); };
  ui.resume = () => { if (ui.state !== 'pause') return; ui.state = 'play'; hud.show(true); menus.hidePause(); canvasFocus(); ui.saveNow(); };
  ui.toTitle = () => { ui.saveNow(); ui.state = 'title'; ui.titleFov = true; ui.veil = false; touch.releaseAll(); menus.hidePause(); hud.show(false); ui.ctx.player.group.visible = false; ui.ctx.setHour(TITLE_HOUR); ui.ctx.teleport(ui.ctx.start[0], ui.ctx.start[1]); menus.showTitle(); };
  ui.saveNow = () => { if (!ui.ctx || ui.state === 'title' || ui.state === 'loading') return; capture(Save); Save.flush(); };
  function capture(S) {
    const c = ui.ctx, p = c.player; const g = c.world.groundAt ? c.world.groundAt(p.pos.x, p.pos.z, p.pos.y) : 0;
    S.patch({ pos: { x: +p.pos.x.toFixed(2), z: +p.pos.z.toFixed(2), y: +p.pos.y.toFixed(2), heading: +p.heading.toFixed(3), alt: p.mode === 'jetpack' ? +Math.max(0, p.pos.y - g).toFixed(1) : 0 }, mode: p.mode, hour: +c.getHour().toFixed(2), freePlay: !!Save.settings.freePlay });
  }
  // title vista: a slow drift on the Liberty Bridge deck over the falls (Godot menu_vista.json)
  ui.titleCam = (camera, t) => {
    const c = ui.ctx, st = c.start, f = c.falls;
    const dx = st[0] - f.x, dz = st[1] - f.z, d0 = Math.hypot(dx, dz), base = Math.atan2(dx, dz);
    const a = base + Math.sin(t * 0.07) * 0.42 + 0.35, r = d0 + 26 + Math.sin(t * 0.05) * 6;   // a slow arc behind the deck
    const x = f.x + Math.sin(a) * r, z = f.z + Math.cos(a) * r;
    const gy = Math.max(c.hf.at(x, z), c.hf.at(st[0], st[1]));
    camera.position.set(x, gy + 13 + Math.sin(t * 0.06) * 1.5, z);
    camera.lookAt(f.x + 6, c.hf.at(f.x, f.z) + 2, f.z - 4);
    camera.fov = 46; camera.updateProjectionMatrix();
  };
  ui.leaveTitleCam = (camera) => { ui.titleFov = false; camera.fov = ui.ctx.fov(); camera.updateProjectionMatrix(); };
  // zero a polled input object (menus / title / pause own the keyboard and touch)
  ui.mute = (inp) => { for (const k in inp) { const v = inp[k]; if (typeof v === 'number') inp[k] = k === 'lastLook' ? v : 0; else if (typeof v === 'boolean') inp[k] = false; else if (v instanceof Set) v.clear(); } return inp; };

  // ---- full map --------------------------------------------------------------------------------------------
  let mv = null, mapC = null, mapR = 1100, mapCenter = null;
  ui.toggleMap = (on) => {
    if (ui.features.fullMap) { window.dispatchEvent(new CustomEvent('srs:map-toggle')); return; }
    if (ui.state !== 'play' && !ui.mapOpen) return;
    on = on ?? !ui.mapOpen; if (on === ui.mapOpen) return;
    ui.mapOpen = on; document.body.classList.toggle('map', on); touch.releaseAll(); hud.show(!on); hud.applyPrefs(Save.settings);
    if (!on) { menus.hideMap(); mapC = null; return; }
    mapC = menus.showMap(); mv = new MapView(mapC, ui.ctx.meta, ui.mapData); mapR = 1100; mapCenter = [ui.ctx.player.pos.x, ui.ctx.player.pos.z];
    const ptrs = new Map(); let pd = 0;
    const px = () => { const r = mapC.getBoundingClientRect(); return Math.min(r.width, r.height) / 2 / mapR; };
    mapC.addEventListener('pointerdown', e => { mapC.setPointerCapture(e.pointerId); ptrs.set(e.pointerId, [e.clientX, e.clientY]); pd = 0; });
    mapC.addEventListener('pointermove', e => {
      const p = ptrs.get(e.pointerId); if (!p) return;
      if (ptrs.size === 1) { const s = px(); mapCenter[0] -= (e.clientX - p[0]) / s; mapCenter[1] -= (e.clientY - p[1]) / s; }
      p[0] = e.clientX; p[1] = e.clientY;
      if (ptrs.size === 2) { const [a, b] = [...ptrs.values()], d = Math.hypot(a[0] - b[0], a[1] - b[1]); if (pd) mapR = Math.max(120, Math.min(6000, mapR * pd / d)); pd = d; }
    });
    const up = e => { ptrs.delete(e.pointerId); pd = 0; }; mapC.addEventListener('pointerup', up); mapC.addEventListener('pointercancel', up);
    mapC.addEventListener('wheel', e => { e.preventDefault(); mapR = Math.max(120, Math.min(6000, mapR * Math.exp(e.deltaY * 0.001))); }, { passive: false });
  };

  // ---- frame + events --------------------------------------------------------------------------------------
  ui.frame = (rawDt, dt) => {
    if (!ui.ctx) return;
    if (ui.state === 'title' || ui.state === 'loading') return;
    hud.frame(rawDt, dt, performance.now());
    touch.frame();
    if (ui.state === 'play') Save.tick(dt, capture);
    if (ui.mapOpen && mv && mapC?.isConnected) { const p = ui.ctx.player; mv.draw(p.pos.x, p.pos.z, p.heading, mapR, { center: mapCenter, big: true, loop: loopRoute() }); }
  };
  addEventListener('keydown', e => {
    if (e.code === 'F3') { e.preventDefault(); e.stopImmediatePropagation(); ui.setSetting('showFps', !Save.settings.showFps); const d = document.getElementById('hud'); if (d) d.style.display = Save.settings.showFps ? '' : 'none'; return; }
    if (e.code === 'Escape') {
      if (typing() && document.activeElement) { document.activeElement.blur(); return; }
      if (ui.mapOpen) ui.toggleMap(false); else if (ui.state === 'play') ui.pause(); else if (ui.state === 'pause') ui.resume();
      return;
    }
    if (typing()) return;
    if (e.code === 'KeyM' && !e.repeat && (ui.state === 'play' || ui.mapOpen)) ui.toggleMap();
  }, true);
  document.addEventListener('pointerlockchange', () => { if (!document.pointerLockElement && ui.state === 'play' && !ui.mapOpen && !touch.on) ui.pause(); });
  document.addEventListener('visibilitychange', () => { if (document.hidden) { ui.saveNow(); if (touch.on && ui.state === 'play') ui.pause(); } });
  addEventListener('pagehide', () => ui.saveNow());
  addEventListener('resize', () => applyRender());
  window.__ui = ui;
  return ui;
}
