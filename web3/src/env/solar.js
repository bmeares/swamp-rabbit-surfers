// Sun path, the painted LOOK palette and the calendar tables. Straight ports of game/world/env.gd (LOOK, SEASON_SKY, solar(), band clock)
// and events.gd (season_for). Pure functions: no three.js, unit-testable in Node (tools/check_env.mjs).
export const SEASONS = ['spring', 'summer', 'fall', 'winter'];
export const LAT = 34.85;
export const DECL = { spring: 8.0, summer: 22.0, fall: -8.0, winter: -21.0 };
export const NOON = { spring: 13.45, summer: 13.45, fall: 13.4, winter: 12.45 };
export const BAND_S = { day: 540, dusk: 300, dawn: 120, night: 240 };       // real seconds per band (a 20-minute day)
export const HAZE = { spring: 0.00032, summer: 0.0004, fall: 0.0003, winter: 0.00026 };
export const COVER = { spring: 0.4, summer: 0.46, fall: 0.36, winter: 0.36 };
export const CIRRUS = { spring: 0.3, summer: 0.2, fall: 0.35, winter: 0.35 };
export const FOG_TINT = { spring: [1, 1, 1], summer: [1, 0.98, 0.94], fall: [1, 0.98, 0.95], winter: [0.95, 0.97, 1.03] };
export const SEASON_SKY = { spring: [[1, 1, 1], [1, 1, 0.98]], summer: [[1.04, 1.02, 0.94], [1.02, 1, 0.94]], fall: [[0.94, 0.97, 1.02], [1.02, 0.98, 0.94]], winter: [[1.08, 1.06, 1], [0.97, 0.99, 1.04]] };
export const SEASON_WIND = { spring: 1.0, summer: 0.75, fall: 1.25, winter: 1.1 };
export const MOON_COLOR = [0.62, 0.72, 1.0];
export const SUN_WARM = [1.0, 0.79, 0.6], SUN_HIGH = [1.0, 0.97, 0.92];

const C = (r, g, b) => [r, g, b];
// rows by sun elevation (deg): zenith / band / horizon (the sky's three stops; the fog takes the horizon), glow + glowE (warm glow round the sun),
// exp (Godot camera exposure, used here to lift night ambient), amb + ambE (ambient), cLit / cDark (cloud tops / bellies). Colours sRGB.
export const LOOK = [
  { e: -18, zenith: C(0.025, 0.05, 0.16), band: C(0.04, 0.07, 0.2), horizon: C(0.09, 0.11, 0.24), glow: C(0.3, 0.2, 0.3), glowE: 0.0, exp: 2.3, amb: C(0.14, 0.2, 0.42), ambE: 0.17, cLit: C(0.1, 0.12, 0.2), cDark: C(0.07, 0.08, 0.14) },
  { e: -10, zenith: C(0.03, 0.06, 0.19), band: C(0.06, 0.09, 0.25), horizon: C(0.14, 0.14, 0.3), glow: C(0.5, 0.3, 0.4), glowE: 0.05, exp: 2.25, amb: C(0.15, 0.2, 0.42), ambE: 0.18, cLit: C(0.13, 0.14, 0.24), cDark: C(0.08, 0.09, 0.16) },
  { e: -6, zenith: C(0.05, 0.09, 0.26), band: C(0.2, 0.16, 0.36), horizon: C(0.46, 0.28, 0.36), glow: C(0.85, 0.4, 0.32), glowE: 0.3, exp: 2.0, amb: C(0.24, 0.24, 0.44), ambE: 0.22, cLit: C(0.42, 0.28, 0.38), cDark: C(0.14, 0.13, 0.24) },
  { e: -3, zenith: C(0.1, 0.16, 0.38), band: C(0.42, 0.3, 0.46), horizon: C(0.86, 0.48, 0.38), glow: C(1.0, 0.5, 0.3), glowE: 0.5, exp: 1.7, amb: C(0.4, 0.34, 0.48), ambE: 0.3, cLit: C(0.92, 0.52, 0.46), cDark: C(0.28, 0.22, 0.34) },
  { e: 0, zenith: C(0.16, 0.26, 0.52), band: C(0.58, 0.46, 0.58), horizon: C(1.0, 0.62, 0.4), glow: C(1.0, 0.56, 0.3), glowE: 0.65, exp: 1.35, amb: C(0.62, 0.5, 0.5), ambE: 0.42, cLit: C(1.0, 0.68, 0.5), cDark: C(0.42, 0.34, 0.44) },
  { e: 4, zenith: C(0.22, 0.34, 0.62), band: C(0.62, 0.58, 0.7), horizon: C(1.0, 0.76, 0.52), glow: C(1.0, 0.64, 0.35), glowE: 0.7, exp: 1.15, amb: C(0.78, 0.64, 0.54), ambE: 0.48, cLit: C(1.0, 0.8, 0.6), cDark: C(0.56, 0.48, 0.56) },
  { e: 10, zenith: C(0.22, 0.39, 0.7), band: C(0.54, 0.62, 0.8), horizon: C(0.96, 0.84, 0.7), glow: C(1.0, 0.76, 0.48), glowE: 0.5, exp: 1.05, amb: C(0.74, 0.7, 0.66), ambE: 0.5, cLit: C(1.0, 0.92, 0.8), cDark: C(0.6, 0.6, 0.68) },
  { e: 20, zenith: C(0.2, 0.41, 0.78), band: C(0.46, 0.63, 0.88), horizon: C(0.8, 0.87, 0.93), glow: C(1.0, 0.92, 0.78), glowE: 0.3, exp: 1.0, amb: C(0.66, 0.72, 0.84), ambE: 0.5, cLit: C(1.0, 0.99, 0.96), cDark: C(0.64, 0.7, 0.8) },
  { e: 45, zenith: C(0.18, 0.4, 0.8), band: C(0.42, 0.62, 0.9), horizon: C(0.76, 0.86, 0.95), glow: C(1.0, 0.96, 0.88), glowE: 0.25, exp: 1.0, amb: C(0.66, 0.73, 0.86), ambE: 0.5, cLit: C(1, 1, 1), cDark: C(0.66, 0.72, 0.82) },
];
const KEYS = ['zenith', 'band', 'horizon', 'glow', 'amb', 'cLit', 'cDark'];
const sstep = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
export const smooth = sstep;

// LOOK interpolated at sun elevation e (deg), into `out` (allocated once by the caller)
export function lookAt(e, out = {}) {
  let a = LOOK[0], b = LOOK[0], t = 0;
  if (e > LOOK[LOOK.length - 1].e) { a = b = LOOK[LOOK.length - 1]; }
  else if (e > LOOK[0].e) for (let i = 1; i < LOOK.length; i++) if (e <= LOOK[i].e) { a = LOOK[i - 1]; b = LOOK[i]; t = sstep(0, 1, (e - a.e) / (b.e - a.e)); break; }
  for (const k of KEYS) { const o = (out[k] ||= [0, 0, 0]); for (let j = 0; j < 3; j++) o[j] = a[k][j] + (b[k][j] - a[k][j]) * t; }
  for (const k of ['glowE', 'exp', 'ambE']) out[k] = a[k] + (b[k] - a[k]) * t;
  return out;
}

// [elevation deg, azimuth deg clockwise from north] of the sun at clock hour h (solar(), env.gd)
export function solar(h, season) {
  const H = 15 * (h - NOON[season]) * Math.PI / 180, d = DECL[season] * Math.PI / 180, phi = LAT * Math.PI / 180;
  const e = Math.asin(Math.sin(phi) * Math.sin(d) + Math.cos(phi) * Math.cos(d) * Math.cos(H));
  const az = Math.atan2(Math.sin(H), Math.cos(H) * Math.sin(phi) - Math.tan(d) * Math.cos(phi)) + Math.PI;
  return [e * 180 / Math.PI, (((az * 180 / Math.PI) % 360) + 360) % 360];
}
// unit vector x east, y up, z south (north = -z)
export function dirVec(e, az, out = [0, 0, 0]) {
  const er = e * Math.PI / 180, ar = az * Math.PI / 180;
  out[0] = Math.sin(ar) * Math.cos(er); out[1] = Math.sin(er); out[2] = -Math.cos(ar) * Math.cos(er); return out;
}
export const bandOf = (h, season) => { const e = solar(h, season)[0]; return e < -2 ? 'night' : e > 15 ? 'day' : (h < NOON[season] ? 'dawn' : 'dusk'); };
const _bh = {};
export function bandHours(season) {
  if (_bh[season]) return _bh[season];
  const o = { day: 0, dusk: 0, dawn: 0, night: 0 };
  for (let i = 0; i < 480; i++) o[bandOf(i * 0.05, season)] += 0.05;
  return (_bh[season] = o);
}
// game hours per real second at clock hour h (dusk is long, night short: 20 real minutes a day)
export function hoursPerSec(h, season) { const b = bandOf(h, season); return Math.max(bandHours(season)[b], 0.05) / BAND_S[b]; }

export const moonPhase = (day) => (((0.45 + day / 29.5) % 1) + 1) % 1;   // 0 new .. 0.5 full
export const seasonFor = (month) => ['winter', 'winter', 'spring', 'spring', 'spring', 'summer', 'summer', 'summer', 'fall', 'fall', 'fall', 'winter'][month - 1];
// calendar: game day 0 = the 1st of the epoch month, one game day per calendar day (events.gd)
export function dateOf(epoch, day) {
  const d = new Date(Date.UTC(epoch[0], epoch[1] - 1, 1 + Math.floor(day), 12));
  return { year: d.getUTCFullYear(), month: d.getUTCMonth() + 1, day: d.getUTCDate(), weekday: d.getUTCDay() };
}
export const dateText = (dt) => ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][dt.weekday] + ' ' + ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][dt.month - 1] + ' ' + dt.day;

// ---- seasons: foliage / ground / water parameters (world_builder.gd SEASON_*) ----
// per season and species class: tint colour (sRGB hex), mix, desaturate; bloom (0..1) for the blossom blobs of dogwood / crepe myrtle; leaf (1 = full, 0 = bare)
export const DECIDUOUS = [0, 1, 3, 4, 6];        // crepe myrtle, dogwood, red maple, river birch, willow oak (kit.js species order)
export const SEASON_TREE = {
  spring: { def: ['#8fd35a', 0.25, 0], leaf: 1, bloom: { 0: 0.6, 1: 1 } },
  summer: { def: ['#3e7a2e', 0.3, 0], leaf: 1, bloom: { 0: 1 } },
  fall: { def: ['#b9a63a', 0.55, 0], 3: ['#e2361c', 0.85, 0], 6: ['#cf8d2c', 0.75, 0], 0: ['#f58a22', 0.8, 0], 4: ['#e8c344', 0.75, 0], 1: ['#b8434c', 0.75, 0], leaf: 1, bloom: {} },
  winter: { def: ['#8a7456', 0.3, 0.6], leaf: 0, bloom: {} },
};
export const SEASON_GRASS = {   // [dark, light] ground tints (Godot multiplies terrain textures by #7FA044 / #5E7F32 / #8A8A45 / #9A9068; these are the web palette shifted the same way)
  spring: ['#5f9440', '#94c25c'], summer: ['#4d7a34', '#82b053'], fall: ['#7a7a3e', '#a4984c'], winter: ['#857f5c', '#a49b76'] };
export const SEASON_MULCH = { spring: '#4c6b3a', summer: '#4c6b3a', fall: '#8a5c30', winter: '#7d7666' };
export const SEASON_WATER = { spring: [1.0, 1.02, 1.0], summer: [0.92, 1.0, 0.95], fall: [1.0, 0.96, 0.9], winter: [0.95, 1.0, 1.12] };
