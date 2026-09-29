// Environment: the clock and calendar, sun / sky / fog, weather, seasons, night lamps. Port of game/world/env.gd + weather/weather.gd + world_builder apply_season /
// apply_night. main.js owns nothing but the frame call:  env.update(dt, center, camera, { rate, frozen, dHour })  (replaces the old hour + sky lines).
//   env.hour (getter/setter, 0..24)  env.day (int, rolls at midnight)  env.season ('spring'|'summer'|'fall'|'winter')  env.weather (state name)
//   env.advance(hours)  env.setSeason(name|'auto')  env.setWeather(name|'auto')  env.dateText()  env.forecast()  env.night (0..1)
//   window events: srs:env {season, weather, day} on season / weather / day change; srs:weather {state, rain, snow, wet, wind, night, overcast} at 2 Hz; srs:thunder {overhead}
import * as THREE from 'three';
import { Sky } from '../sky.js';
import { U, GROUND } from '../materials.js';
import { Weather, STATES, LABEL } from './weather.js';
import { Precip } from './precip.js';
import { Litter } from './litter.js';
import { LampLights } from './lamps.js';
import { applyTreeParams } from './trees.js';
import { SEASONS, SEASON_TREE, SEASON_GRASS, SEASON_MULCH, SEASON_WATER, SEASON_WIND, DECIDUOUS, seasonFor, dateOf, dateText, hoursPerSec } from './solar.js';

const lin = (hex) => { const c = new THREE.Color(hex); return [c.r, c.g, c.b]; };
const ease3 = (a, b, k) => { a[0] += (b[0] - a[0]) * k; a[1] += (b[1] - a[1]) * k; a[2] += (b[2] - a[2]) * k; };

function seasonParams(s) {
  const T = SEASON_TREE[s], tint = {}, mix = {}, desat = {}, bloom = {};
  for (const sp of DECIDUOUS) { const v = T[sp] || T.def; tint[sp] = lin(v[0]); mix[sp] = v[1]; desat[sp] = v[2]; bloom[sp] = T.bloom[sp] ?? 0; }
  return { tint, mix, desat, bloom, leaf: T.leaf, evergreenDesat: s === 'winter' ? 0.2 : 0, gA: lin(SEASON_GRASS[s][0]), gB: lin(SEASON_GRASS[s][1]), mulch: lin(SEASON_MULCH[s]),
    water: [...SEASON_WATER[s]], litter: s === 'fall' ? 1 : 0 };
}
const cloneParams = (p) => ({ tint: Object.fromEntries(Object.entries(p.tint).map(([k, v]) => [k, [...v]])), mix: { ...p.mix }, desat: { ...p.desat }, bloom: { ...p.bloom }, leaf: p.leaf,
  evergreenDesat: p.evergreenDesat, gA: [...p.gA], gB: [...p.gB], mulch: [...p.mulch], water: [...p.water], litter: p.litter });
function easeParams(c, t, k) {
  for (const sp of DECIDUOUS) { ease3(c.tint[sp], t.tint[sp], k); c.mix[sp] += (t.mix[sp] - c.mix[sp]) * k; c.desat[sp] += (t.desat[sp] - c.desat[sp]) * k; c.bloom[sp] += (t.bloom[sp] - c.bloom[sp]) * k; }
  c.leaf += (t.leaf - c.leaf) * k; c.evergreenDesat += (t.evergreenDesat - c.evergreenDesat) * k; ease3(c.gA, t.gA, k); ease3(c.gB, t.gB, k); ease3(c.mulch, t.mulch, k); ease3(c.water, t.water, k); c.litter += (t.litter - c.litter) * k;
}
const dist = (a, b) => { let d = Math.abs(a.leaf - b.leaf) + Math.abs(a.litter - b.litter) + Math.abs(a.evergreenDesat - b.evergreenDesat); for (const sp of DECIDUOUS) d += Math.abs(a.mix[sp] - b.mix[sp]) + Math.abs(a.bloom[sp] - b.bloom[sp]) + Math.abs(a.tint[sp][0] - b.tint[sp][0]) + Math.abs(a.tint[sp][1] - b.tint[sp][1]); return d + Math.abs(a.gA[1] - b.gA[1]); };

export class Env {
  constructor({ scene, renderer, camera, field, ui, save, getHour, setHour, q, benchMode }) {
    this.scene = scene; this.renderer = renderer; this.getHour = getHour; this.setHourFn = setHour; this.ui = ui;
    this.mod = save ? save.mod('env', {}) : {};
    if (!this.mod.epoch) { const n = new Date(); this.mod.epoch = [n.getFullYear(), n.getMonth() + 1]; this.mod.day = this.mod.day ?? 0; }
    this.day = (this.mod.day | 0); this.mode = { season: this.mod.season || 'auto', weather: this.mod.weather || 'auto' };
    if (q?.has('season')) this.mode.season = q.get('season'); if (q?.has('weather')) this.mode.weather = q.get('weather'); if (q?.has('day')) this.day = +q.get('day') | 0;
    if (benchMode) { this.mode.season = q.get('season') || 'fall'; this.mode.weather = q.get('weather') || 'clear'; }
    this.season = this._calSeason();
    this.weatherSim = new Weather(); this.time = 0; this._emitT = 0; this._lastEmit = '';
    this.weatherSim.onThunder = (over) => { window.dispatchEvent(new CustomEvent('srs:thunder', { detail: { overhead: over } })); };
    if (this.mode.weather !== 'auto') this.weatherSim.force(this.mode.weather, true);
    else { this.weatherSim.update(0, getHour(), this.day, this.season); const p = this.weatherSim.planned(getHour(), this.day, this.season); this.weatherSim.force(p, true); this.weatherSim.forced = null; }
    this.sky = new Sky(scene, renderer, U.uNight);
    this.precip = new Precip(scene); this.litter = new Litter(scene, field); this.lamps = new LampLights(scene, field, (ui?.save?.settings || save?.settings)?.quality === 'Low' ? 3 : 6);
    this.tgt = seasonParams(this.season); this.cur = cloneParams(this.tgt); this._applySeason(); this._frames = 0; this.field = field;
    this.night = 0; this.camera = camera; this.state = null; this._nextSeasonCheck = 0;
    this._registerUI();
  }
  // ---- API ----
  get hour() { return this.getHour(); }
  set hour(h) { this.setHourFn(((h % 24) + 24) % 24); }
  get weather() { return this.weatherSim.state; }
  advance(hours) {   // skip ahead (hammock rest, N) and roll the calendar day past midnight
    const h = this.getHour() + hours, days = Math.floor(h / 24);
    this.setHourFn(h - days * 24);
    for (let i = 0; i < days; i++) this._newDay();
  }
  setSeason(s) { this.mode.season = s; this.mod.season = s; this.season = this._calSeason(); this.tgt = seasonParams(this.season); this._emit(true); }
  setWeather(s) { this.mode.weather = s; this.mod.weather = s; if (s === 'auto') { this.weatherSim.force(null); } else this.weatherSim.force(s, false); this._emit(true); }
  date() { return dateOf(this.mod.epoch, this.day); }
  dateText() { return dateText(this.date()); }
  forecast() { return this.weatherSim.forecast(this.getHour(), this.day, this.season); }
  snapshot() { return { day: this.day, season: this.mode.season, weather: this.mode.weather, w: this.weatherSim.snapshot() }; }
  _calSeason() { return this.mode.season !== 'auto' && SEASONS.includes(this.mode.season) ? this.mode.season : seasonFor(this.date().month); }
  _newDay() {
    this.day++; this.mod.day = this.day;
    const s = this._calSeason(); if (s !== this.season) { this.season = s; this.tgt = seasonParams(s); }
    this._emit(true);
  }
  _emit(force) {
    const key = this.season + '|' + this.weatherSim.state + '|' + this.day;
    if (force || key !== this._lastEmit) { this._lastEmit = key; window.dispatchEvent(new CustomEvent('srs:env', { detail: { season: this.season, weather: this.weatherSim.state, day: this.day } })); }
  }
  _applySeason() {
    const c = this.cur; applyTreeParams(c);
    GROUND.grassA.value.setRGB(c.gA[0], c.gA[1], c.gA[2]); GROUND.grassB.value.setRGB(c.gB[0], c.gB[1], c.gB[2]); GROUND.mulch.value.setRGB(c.mulch[0], c.mulch[1], c.mulch[2]);
    const oc = this.weatherSim.overcast; GROUND.water.value.setRGB(c.water[0] * (1 - 0.18 * oc), c.water[1] * (1 - 0.12 * oc), c.water[2] * (1 - 0.06 * oc));
  }
  // ---- per frame ----
  update(dt, center, camera, o = {}) {
    const rate = o.rate ?? 1;
    this.time += dt;
    // clock (a 20-minute day with a long dusk, Godot bands) and calendar
    if (!o.frozen && dt > 0 && rate > 0) { const h = this.getHour(); this.advance(dt * hoursPerSec(h, this.season) * rate); }
    if (o.dHour) this.advance(o.dHour);
    const hour = this.getHour();
    const W = this.weatherSim; if (dt > 0) W.update(dt, hour, this.day, this.season);
    // seasons ease toward the target (a few seconds), trees / ground uniforms update only while moving
    this._frames++;
    if (dist(this.cur, this.tgt) > 1e-4) { easeParams(this.cur, this.tgt, 1 - Math.exp(-Math.max(dt, 0.016) * 0.8)); this._applySeason(); }
    else if (this._frames === 2) this._applySeason();
    const st = this.state = this.sky.update({ hour, day: this.day, season: this.season, center, camera, oc: W.overcast, snow: W.snow, fog: W.fog, flash: W.flash, flashAz: W.flashAz, time: this.time });
    this.night = st.night;
    // weather -> shader uniforms
    U.uWet.value = W.wetness; U.uSnow.value = Math.min(1, W.snow * 1.3);
    U.uWind.value = W.wind * SEASON_WIND[this.season];
    const hr = st.hor; U.uSkyRefl.value.setRGB(hr[0], hr[1], hr[2], THREE.SRGBColorSpace).multiplyScalar(0.85);
    this._applyWater(W);
    const light = Math.min(1, 0.15 + st.day * 0.9);
    this.precip.update(camera.position, this.time, W.rain, W.cur.snow, U.uWind.value, light, W.state === 'thunderstorm');
    this.litter.update(center.x, center.z, this.cur.litter);
    if ((this._frames & 127) === 0) this.lamps.setCount(this.ui?.save?.settings?.quality === 'Low' ? 3 : 6);
    this.lamps.update(dt, center.x, center.z, this.night);
    if (this._frames === 90 && this.night < 0.02) this.lamps.prewarm(this.renderer, this.scene, camera);
    this._emitT -= dt; if (this._emitT <= 0) {
      this._emitT = 0.5; this._emit(false);
      window.dispatchEvent(new CustomEvent('srs:weather', { detail: { state: W.state, rain: W.rain, snow: W.snow, wet: W.wetness, wind: U.uWind.value, night: this.night, overcast: W.overcast, crowd: W.crowd } }));
    }
    return st;
  }
  _applyWater(W) { const c = this.cur, oc = W.overcast; GROUND.water.value.setRGB(c.water[0] * (1 - 0.18 * oc), c.water[1] * (1 - 0.12 * oc), c.water[2] * (1 - 0.06 * oc)); }
  // ---- settings (pause > World) ----
  _registerUI() {
    const ui = this.ui; if (!ui?.addSetting) return;
    ui.addSetting({ tab: 'World', type: 'custom', where: 'pause', build: (f) => {
      const d = document.createElement('div'); d.className = 'note'; d.style.marginTop = '.6em';
      d.innerHTML = `${this.dateText()}  ·  ${this.season[0].toUpperCase() + this.season.slice(1)}<br>${this.forecast()}`; f.appendChild(d); } });
    ui.addSetting({ tab: 'World', type: 'select', label: 'Season', where: 'pause',
      options: [['auto', 'Calendar'], ['spring', 'Spring'], ['summer', 'Summer'], ['fall', 'Fall'], ['winter', 'Winter']], get: () => this.mode.season, set: (v) => this.setSeason(v) });
    ui.addSetting({ tab: 'World', type: 'select', label: 'Weather', where: 'pause',
      options: [['auto', 'Daily plan'], ['clear', 'Clear'], ['hazy', 'Hazy'], ['fog', 'Fog'], ['overcast', 'Overcast'], ['rain', 'Rain'], ['storm', 'Distant storm'], ['thunderstorm', 'Thunderstorm'], ['snow', 'Snow']],
      get: () => this.mode.weather, set: (v) => this.setWeather(v) });
  }
}
export { STATES, LABEL, SEASONS };
