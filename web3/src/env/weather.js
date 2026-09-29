// Weather state machine: a port of game/weather/weather.gd (states, targets, seeded daily plan per season, 2-5 minute eases, wetness that
// soaks in and dries, snow cover, storm flashes). Pure (no three.js): the render side reads `cur`, `wetness`, `snowCover`, `flash`.
export const STATES = ['clear', 'hazy', 'fog', 'overcast', 'rain', 'storm', 'thunderstorm', 'snow'];
export const LABEL = { clear: 'Clear', hazy: 'Hazy afternoon', fog: 'Morning river fog', overcast: 'Overcast', rain: 'Light rain', storm: 'Distant thunderstorm', thunderstorm: 'Overhead thunderstorm', snow: 'Light snow' };
// fog: env fog multiplier, overcast 0..1, rain 0..1, snow 0..1, crowd multiplier, patch (river-fog strength)
export const TARGET = {
  clear: { fog: 1.0, overcast: 0.0, rain: 0.0, snow: 0.0, crowd: 1.0, patch: 0.0 },
  hazy: { fog: 1.6, overcast: 0.1, rain: 0.0, snow: 0.0, crowd: 1.0, patch: 0.0 },
  fog: { fog: 1.3, overcast: 0.2, rain: 0.0, snow: 0.0, crowd: 0.9, patch: 1.0 },
  overcast: { fog: 1.3, overcast: 0.7, rain: 0.0, snow: 0.0, crowd: 0.85, patch: 0.0 },
  rain: { fog: 1.8, overcast: 0.85, rain: 1.0, snow: 0.0, crowd: 0.4, patch: 0.0 },
  storm: { fog: 1.3, overcast: 0.5, rain: 0.0, snow: 0.0, crowd: 0.8, patch: 0.0 },
  thunderstorm: { fog: 1.9, overcast: 0.98, rain: 1.0, snow: 0.0, crowd: 0.2, patch: 0.0 },
  snow: { fog: 1.5, overcast: 0.6, rain: 0.0, snow: 1.0, crowd: 0.6, patch: 0.0 },
};
export const FOG_HOURS = [5.5, 8.5, 9.0];   // fog on, starts lifting, gone
export const DRY_S = 300;

function rng(seed) { let a = seed >>> 0; return () => { a = (a + 0x6D2B79F5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
const hash = (a, b) => { let h = Math.imul((a ^ 0x9e3779b9) >>> 0, 0x85ebca6b) ^ Math.imul((b + 0x7f4a7c15) | 0, 0xc2b2ae35); h ^= h >>> 15; return h >>> 0; };

// [[start hour, state], ...] for a day; the same seed and day give the same weather everywhere
export function plan(seed, day, season) {
  const r = rng(hash(seed, day)); const p = [[0, 'clear']];
  if (season === 'spring' || season === 'fall') {
    const base = r() < 0.55 ? 'clear' : (r() < 0.55 ? 'overcast' : 'rain');
    if (r() < 0.45) p.push([FOG_HOURS[0], 'fog']);
    p.push([FOG_HOURS[1], base === 'rain' ? 'overcast' : base]);
    if (base === 'rain') { const a = 12 + r() * 4; p.push([a, 'rain']); p.push([a + 2 + r() * 3, r() < 0.4 ? 'overcast' : 'clear']); }
  } else if (season === 'summer') {
    if (r() < 0.6) p.push([12.5, 'hazy']);
    if (r() < 0.1) { p.push([15, 'rain']); p.push([16.5, 'hazy']); }
    if (r() < 0.25) p.push([19, 'storm']);
    p.push([22.5, 'clear']);
  } else {
    const base = r() < 0.5 ? 'clear' : (r() < 0.8 ? 'overcast' : 'rain');
    p.push([7, base]);
    if (r() < 0.08) { p.push([9 + r() * 3, 'snow']); p.push([15.5, 'overcast']); }
  }
  return p;
}
export const fogHoursK = (h) => (h < FOG_HOURS[0] || h >= FOG_HOURS[2]) ? 0 : (h < FOG_HOURS[1] ? 1 : 1 - (h - FOG_HOURS[1]) / (FOG_HOURS[2] - FOG_HOURS[1]));

export class Weather {
  constructor(seed = 20260925) {
    this.seed = seed; this.state = 'clear'; this.cur = { ...TARGET.clear }; this.wetness = 0; this.snowCover = 0;
    this.forced = null; this.transition = 180; this.flash = 0; this.flashes = 0; this.thunders = 0;
    this._planDay = -1e9; this._plan = []; this._ft = 5; this._pending = []; this.onThunder = null; this.hour = 12;
    // derived
    this.fog = 1; this.overcast = 0; this.rain = 0; this.snow = 0; this.crowd = 1; this.wind = 0;
  }
  planned(h, day, season) {
    if (day !== this._planDay) { this._planDay = day; this._plan = plan(this.seed, day, season); }
    let s = 'clear'; for (const e of this._plan) if (h >= e[0]) s = e[1]; return s;
  }
  // a state name or null (back to the daily plan)
  force(s, instant = true) {
    if (s != null && !STATES.includes(s)) return false;
    this.forced = s;
    if (s != null) {
      this._retarget(s, 0);
      if (instant) {
        this.cur = { ...TARGET[s] }; this.wetness = (s === 'rain' || s === 'thunderstorm') ? 1 : 0;
        if (s === 'snow') this.snowCover = Math.max(this.snowCover, 0.45); else if (s === 'clear') this.snowCover = 0;
        this._derive();
      }
    }
    return true;
  }
  _retarget(s, day) { if (s !== this.state) { this.state = s; this.transition = 120 + rng(hash(this.seed, day * 31 + STATES.indexOf(s)))() * 180; } }
  update(dt, h, day, season) {
    this.hour = h;
    let s = this.forced != null ? this.forced : this.planned(h, day, season);
    if (s === 'fog' && fogHoursK(h) <= 0 && this.forced == null) s = 'clear';
    if (s === 'snow' && season !== 'winter' && this.forced == null) s = 'overcast';
    this._retarget(s, day);
    const k = Math.min(1, Math.max(0, dt / this.transition * 4)), T = TARGET[this.state];
    for (const key in this.cur) this.cur[key] += (T[key] - this.cur[key]) * k;
    if (this.cur.rain > 0.3) this.wetness = Math.min(1, this.wetness + dt * this.cur.rain / 90); else this.wetness = Math.max(0, this.wetness - dt / DRY_S);
    const tgt = this.cur.snow > 0.02 ? 0.65 : 0, step = dt / (this.cur.snow > 0.02 ? 180 : 240);
    this.snowCover += Math.max(-step, Math.min(step, tgt - this.snowCover));
    this._derive(); this._storm(dt, h);
  }
  _derive() {
    const c = this.cur;
    this.fog = c.fog + 3.0 * c.patch * (this.forced != null ? 1 : fogHoursK(this.hour));
    this.overcast = c.overcast; this.rain = c.rain; this.snow = this.snowCover; this.crowd = c.crowd;
    this.wind = Math.min(1.6, 0.25 + c.overcast * 0.35 + c.rain * 0.35 + (this.state === 'thunderstorm' ? 0.5 : this.state === 'storm' ? 0.3 : 0));
  }
  _storm(dt, h) {
    if (this.flash > 0) this.flash = Math.max(0, this.flash - dt / (this.state === 'thunderstorm' ? 0.18 : 0.12));
    for (let i = this._pending.length - 1; i >= 0; i--) if ((this._pending[i].t -= dt) <= 0) { const o = this._pending[i].over; this._pending.splice(i, 1); this.thunders++; this.onThunder?.(o); }
    const over = this.state === 'thunderstorm';
    if (!over && (this.state !== 'storm' || h < 17)) return;
    this._ft -= dt;
    if (this._ft <= 0) {
      this._ft = over ? 4 + Math.random() * 5 : 8 + Math.random() * 12; this.flashes++;
      this.flash = over ? 2 + Math.random() * 1.5 : 0.2 + Math.random() * 0.3; this.flashAz = Math.random() * Math.PI * 2;
      this._pending.push({ t: over ? 0.5 + Math.random() * 1.5 : 3 + Math.random() * 5, over });
    }
  }
  forecast(h, day, season) {
    this.planned(h, day, season); const s = this.state;
    if (this.forced == null) for (const e of this._plan) if (e[0] > h && e[1] !== s) {
      const nx = e[1], tod = e[0] < 12 ? 'morning' : e[0] < 17 ? 'this afternoon' : e[0] < 21 ? 'evening' : 'tonight';
      if ((nx === 'clear' || nx === 'hazy') && ['rain', 'overcast', 'fog', 'snow', 'storm'].includes(s)) return `${LABEL[s]}, clearing by ${tod}`;
      return `${LABEL[s]}, ${LABEL[nx].toLowerCase()} by ${tod}`;
    }
    return LABEL[s] + (h >= 17 ? ' through tonight' : ' all day');
  }
  snapshot() { return { state: this.state, cur: { ...this.cur }, wet: this.wetness, snowCover: this.snowCover, seed: this.seed, forced: this.forced }; }
}
