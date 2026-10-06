import * as THREE from 'three';
import nativeVista from '../../../game/assets/v2/vista/menu_vista.json' with {type:'json'};
// Web UI controller: state machine (loading -> title -> play <-> pause/map), settings application, save/restore, HUD + touch + menus.
// main.js wiring (three hooks): `const ui = createUI({q, benchMode, BASE})` early, `ui.attach(ctx)` once the game exists, then per frame
//   `ui.playing` / `ui.paused` gate the simulation, `ui.frame(rawDt, dt)` after render, `ui.titleCam(camera, t)` for the vista, `ui.onReady()`.
// Any module can talk to the UI with window CustomEvents (see hud.js / touch.js headers) and register settings rows with ui.addSetting().
import './ui.css';
import { Save, isMobile } from '../save.js';
import { typing } from './hotkeys.js';
import { Hud } from './hud.js';
import { TouchControls } from './touch.js';
import { Menus } from './menus.js';
import { MapData } from './mapdata.js';
import { MapScreen } from './mapscreen.js';
import { fastTravel } from './travel.js';
import { installPhoto } from '../photo/index.js';
import { Wardrobe } from '../wardrobe/index.js';

const TITLE_HOUR = 18.5;   // late-afternoon gold (Godot: 18:30 fall)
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
    overlay: null,   // { close() }: a full-screen tool that owns the keyboard and camera (photo mode, wardrobe); pauses the world like the map
    get playing() { return this.state === 'play' && !this.mapOpen && !this.overlay; },
    get paused() { return this.state === 'pause' || this.mapOpen || !!this.overlay; },
    get clockFrozen() { return this.frozen || this.state === 'title'; },
    get freePlay() { return !!Save.settings.freePlay; },
    features: { fullMap: false },
    addSetting(d) { menus.addSetting(d); },
    markerSources: [],   // map markers: ui.addMapMarkers(() => [{ id, x, z, label, kind: 'quest' | 'event' }]); the story / events modules' mapMarkers() are probed too
    addMapMarkers(fn) { this.markerSources.push(fn); },
    travel(x, z, name) { return fastTravel(this, x, z, name); },
    setSetting(key, value) { Save.set(key, value); apply(key, value); },
  };
  const hud = ui.hud = new Hud(root, ui);
  const touch = ui.touch = new TouchControls(root, ui);
  const menus = ui.menus = new Menus(root, ui);
  document.body.dataset.ui = state;
  const loadEl = document.getElementById('load');
  if(loadEl)loadEl.style.backgroundImage=`linear-gradient(#111a2488,#111a24aa),url('${BASE}ui/loading/b7_unity_ultra.png')`;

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
    else pr = Math.min(dpr, s.quality === 'Basic' ? 480 / short : s.quality === 'Low' ? 1 : s.quality === 'Ultra' ? 2 : 1.5);
    c.renderer.setPixelRatio(Math.max(0.5, Math.min(pr, dpr)));
    const sh = !['Basic', 'Low'].includes(s.quality);
    c.world.radius = {Basic:330,Low:520,High:760,Ultra:1100}[s.quality] || 760;
    c.renderer.shadowMap.type = s.quality === 'Ultra' ? THREE.PCFSoftShadowMap : THREE.PCFShadowMap;
    if (c.renderer.shadowMap.enabled !== sh) { c.renderer.shadowMap.enabled = sh; c.scene.traverse(o => { if (o.material) (Array.isArray(o.material) ? o.material : [o.material]).forEach(m => m.needsUpdate = true); }); }
    c.renderer.setSize(innerWidth, innerHeight, false);
  }
  function apply(key, value) {
    window.dispatchEvent(new CustomEvent('srs:settings',{detail:{key,value}}));
    if (key === 'quality' || key === 'renderRes') { ui._userRender = true; applyRender(); }
    else if (key === 'showFps' || key === 'minimap') hud.applyPrefs(Save.settings);
    else if (key === 'freePlay') { ui.ctx?.player.setFreePlay?.(!!value); try { localStorage.setItem('srs.freeplay', value ? '1' : '0'); } catch { /* */ } Save.data.freePlay = !!value; Save._dirty = true; window.dispatchEvent(new CustomEvent('srs:toast', { detail: { text: value ? 'Free play: every ride and look unlocked.' : 'Free play off: rides as earned.' } })); }
    const dbg = document.getElementById('hud'); if (dbg && key === 'showFps') dbg.style.display = 'none';
  }

  // ---- attach ----------------------------------------------------------------------------------------------
  ui.attach = (ctx) => {
    ui.ctx = ctx; ctx.BASE = BASE; ctx.getSettings = () => Save.settings;
    ui.md = ui.mapData.md = new MapData(BASE, ctx.meta, ctx.hf); mapScreen = ui.mapScreen = new MapScreen(ui, menus.mapEl);
    hud.attach(ctx); touch.attach(ctx);
    ctx.start = ctx.meta.start; ctx.falls = (ctx.meta.landmarks || []).find(l => l.id === 'reedy_river_falls') || { x: 21, z: 76 };
    ctx.unstuck ||= () => { const p = ctx.player; p.place(p.pos.x, p.pos.z, p.heading); p.pos.y += 1.5; };
    if (isMobile() || 'ontouchstart' in window) touch.enable(true);
    else addEventListener('touchstart', () => touch.enable(true), { once: true, passive: true });
    hud.applyPrefs(Save.settings);
    const dbg = document.getElementById('hud'); if (dbg && !benchMode) dbg.style.display = 'none';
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
    if (!ui.tools) { const sr = window.__srs; ui.tools = true; try { ui.photo = installPhoto(ui, sr); ui.wardrobe = new Wardrobe(ui, sr); } catch (e) { console.warn('photo / wardrobe', e); } }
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
    c.player.setMode(r?.mode || 'walk');
    ui.frozen = false; c.setHour(r?.hour ?? 18.5);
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
  ui.saveNow = () => { if (!ui.ctx || ui.state === 'title' || ui.state === 'loading') return; capture(Save); if (window.__srs?.story?.lifestyle?.inside) { const s = window.__srs.story.lifestyle.outside; Save.data.pos = {x:s.x,y:s.y,z:s.z,heading:s.heading}; } Save.flush(); };
  function capture(S) {
    const c = ui.ctx, p = c.player; const g = c.world.groundAt ? c.world.groundAt(p.pos.x, p.pos.z, p.pos.y) : 0;
    S.patch({ pos: { x: +p.pos.x.toFixed(2), z: +p.pos.z.toFixed(2), y: +p.pos.y.toFixed(2), heading: +p.heading.toFixed(3), alt: p.mode === 'jetpack' ? +Math.max(0, p.pos.y - g).toFixed(1) : 0 }, mode: p.mode, hour: +c.getHour().toFixed(2), freePlay: !!Save.settings.freePlay });
  }
  // title vista: a slow drift on the Liberty Bridge deck over the falls (Godot menu_vista.json)
  ui.titleCam = (camera, t) => {
    if (ui.overlay?.camera) return;   // the wardrobe turntable owns the camera
    const meta=ui.ctx.meta,lm=meta.lm_models.find(l=>l.id==='liberty_bridge');
    const transform=point=>new THREE.Vector3(...point).applyAxisAngle(new THREE.Vector3(0,0,1),meta.liberty.angle).add(new THREE.Vector3(0,5.7,0)).applyAxisAngle(new THREE.Vector3(0,1,0),-lm.h*Math.PI/180).add(new THREE.Vector3(lm.x,meta.liberty.origin_y,lm.z));
    const at=transform(nativeVista.camera.position_m),target=transform(nativeVista.camera.look_at_m);
    at.x+=Math.sin(t*.06)*.6;at.y+=Math.sin(t*.09)*.2;
    camera.position.copy(at);camera.lookAt(target);
    camera.fov=nativeVista.camera.vertical_fov_degrees||38;camera.updateProjectionMatrix();
  };
  ui.leaveTitleCam = (camera) => { ui.titleFov = false; camera.fov = ui.ctx.fov(); camera.updateProjectionMatrix(); };
  // zero a polled input object (menus / title / pause own the keyboard and touch)
  ui.mute = (inp) => { for (const k in inp) { const v = inp[k]; if (typeof v === 'number') inp[k] = k === 'lastLook' ? v : 0; else if (typeof v === 'boolean') inp[k] = false; else if (v instanceof Set) v.clear(); } return inp; };

  // ---- full map (mapscreen.js) -------------------------------------------------------------------------------
  let mapScreen = null;
  ui.toggleMap = (on, at) => {
    if (ui.features.fullMap) { window.dispatchEvent(new CustomEvent('srs:map-toggle')); return; }
    if (ui.state !== 'play' && !ui.mapOpen) return;
    if (ui.overlay && !ui.mapOpen) return;
    on = on ?? !ui.mapOpen; if (on === ui.mapOpen) return;
    ui.mapOpen = on; document.body.classList.toggle('map', on); touch.releaseAll(); hud.show(!on); hud.applyPrefs(Save.settings);
    if (!on) { mapScreen.close(); return; }
    mapScreen.open(at);
  };
  ui.openMapAt = (x, z, zoom = 8) => { if (!ui.mapOpen) ui.toggleMap(true, [x, z, zoom]); };   // a trailhead kiosk: the map opens on it
  ui.mapMarkers = () => {
    const out = [], sr = window.__srs || {};
    for (const fn of ui.markerSources) { try { const l = fn(); if (l) out.push(...l); } catch { /* a bad source never breaks the map */ } }
    for (const k of ['story', 'quests', 'events']) { try { const l = sr[k]?.mapMarkers?.(); if (l) out.push(...l); } catch { /* */ } }
    try {   // festival closures (traffic/closures.js): each active event carries its events.json marker { at: landmark id, label }
      const act = sr.traffic?.closures?.active || [], lms = ui.ctx?.meta.landmarks || [];
      for (const e of act) { const l = e.marker && lms.find(o => o.id === e.marker.at); if (l && !out.some(m => m.id === 'ev:' + e.id)) out.push({ id: 'ev:' + e.id, x: l.x, z: l.z, label: e.marker.label || e.banner, kind: 'event' }); }
    } catch { /* */ }
    return out;
  };

  // ---- frame + events --------------------------------------------------------------------------------------
  ui.frame = (rawDt, dt) => {
    if (!ui.ctx) return;
    if (ui.state === 'title' || ui.state === 'loading') return;
    hud.frame(rawDt, dt, performance.now());
    touch.frame();
    if (ui.state === 'play') Save.tick(dt, capture);
    if (ui.mapOpen && mapScreen) mapScreen.frame(performance.now());
    ui.wardrobe?.frame(rawDt);
  };
  addEventListener('keydown', e => {
    if (e.code === 'F3') { e.preventDefault(); e.stopImmediatePropagation(); ui.setSetting('showFps', !Save.settings.showFps); const d = document.getElementById('hud'); if (d) d.style.display = 'none'; return; }
    if (e.code === 'Escape') {
      if (typing() && document.activeElement) { document.activeElement.blur(); return; }
      if (ui.overlay) { ui.overlay.close(); return; }
      if (ui.mapOpen) ui.toggleMap(false); else if (ui.state === 'play') ui.pause(); else if (ui.state === 'pause') ui.resume();
      return;
    }
    if (typing()) return;
    if (e.code === 'KeyM' && !e.repeat && (ui.state === 'play' || ui.mapOpen)) ui.toggleMap();
  }, true);
  document.addEventListener('pointerlockchange', () => { if (!document.pointerLockElement && ui.state === 'play' && !ui.mapOpen && !ui.overlay && !touch.on) ui.pause(); });
  document.addEventListener('visibilitychange', () => { if (document.hidden) { ui.saveNow(); if (touch.on && ui.state === 'play') ui.pause(); } });
  addEventListener('pagehide', () => ui.saveNow());
  addEventListener('resize', () => applyRender());
  window.__ui = ui;
  return ui;
}
