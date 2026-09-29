// Street closures for festivals (game/events/events.gd match_when / active_now / closed / is_road_closed), pure logic (no THREE) so traffic, parked cars, transit and the
// crowd / festival modules share it. Bennett's rule: while a street festival is on (Fall for Greenville, Artisphere, the Christmas Parade, Saturday Market: every event in
// data/content/events.json with road_closed) there are NO cars on its stretch of Main St (moving or parked) and no buses / trolley; the closed extent is the event's own footprint
// (the Main St polyline between the two ends of its `place`, baked into traffic.json by tools/roadnet.mjs), widened by MARGIN m so the bays and junction mouths close with it.
//   const C = new Closures(data.events);  C.update({ date: (offsetDays) => ({month, day, weekday}), hour });  // calendar (env.date(), env.hour)
//   C.setForced(['artisphere'] | null);   // pause menu / ?event=id (Godot's free-play festival override); [] = nothing on
//   C.active      [{id, banner, path, closed, crowd, bounds}] all events on now         C.closed  the subset with a closed street (paths for the crowd / festival modules)
//   C.contains(x, z, margin = MARGIN)  inside the closed footprint          C.distance(x, z)  metres to the nearest closed path      C.version  bumps on every change
//   C.onChange(fn)  fn(closures) after the active list changes; window event `srs:closures {active:[ids], closed:[ids]}` is sent by traffic/index.js
export const MARGIN = 12;

const inArr = (arr, v) => arr.some(x => +x === v);
// Godot match_when: hours window (past midnight belongs to the evening before), months, weekdays, nth_weekend (Fri..Sun round the n-th Saturday), nth_weekday, dates
export function matchWhen(w, date, hour) {
  const hs = w.hours || [0, 24], a = +hs[0], b = +hs[1];
  let off = 0;
  if (a <= b && (hour < a || hour >= b)) return false;
  if (a > b) { if (hour < b) off = -1; else if (hour < a) return false; }
  const dt = date(off);
  if (w.months && !inArr(w.months, dt.month)) return false;
  if (w.weekdays && !inArr(w.weekdays, dt.weekday)) return false;
  if (w.nth_weekend) {
    const nw = w.nth_weekend, wd1 = date(off - dt.day + 1).weekday, sat = 1 + (6 - wd1 + 7) % 7 + 7 * (nw.n - 1);
    if (dt.month !== nw.month || dt.day < sat - 1 || dt.day > sat + 1) return false;
  }
  if (w.nth_weekday) {
    const n = w.nth_weekday;
    if (dt.month !== n.month || dt.weekday !== n.weekday || Math.floor((dt.day - 1) / 7) !== n.n - 1) return false;
  }
  if (w.dates) {
    const cur = dt.month * 100 + dt.day; let hit = false;
    for (const r of w.dates) { const s = +r[0].replace('-', ''), e = +r[1].replace('-', ''); hit = hit || (s <= e ? cur >= s && cur <= e : cur >= s || cur <= e); }
    if (!hit) return false;
  }
  return true;
}

export class Closures {
  constructor(events = []) {
    this.events = events.map(e => {
      const path = e.path && e.path.length >= 4 ? Float64Array.from(e.path) : null;
      let b = null; if (path) { b = [1e9, 1e9, -1e9, -1e9]; for (let i = 0; i < path.length; i += 2) { b[0] = Math.min(b[0], path[i]); b[1] = Math.min(b[1], path[i + 1]); b[2] = Math.max(b[2], path[i]); b[3] = Math.max(b[3], path[i + 1]); } }
      return { ...e, path, bounds: b };
    });
    this.active = []; this.closed = []; this.version = 0; this.forced = null; this.cbs = []; this._key = '';
  }
  onChange(fn) { this.cbs.push(fn); }
  setForced(ids) { this.forced = ids == null ? null : ids.slice(); this._recompute(this._last); }
  // calendar tick: env = { date(offsetDays) -> {month, day, weekday}, hour }
  update(env) { this._last = env; this._recompute(env); }
  _recompute(env) {
    let on;
    if (this.forced) on = this.events.filter(e => this.forced.includes(e.id));
    else if (env) on = this.events.filter(e => matchWhen(e.when, env.date, env.hour));
    else on = [];
    const key = on.map(e => e.id).join(',');
    if (key === this._key) return;
    this._key = key; this.active = on; this.closed = on.filter(e => e.closed && e.path); this.version++;
    for (const f of this.cbs) f(this);
  }
  isActive(id) { return this.active.some(e => e.id === id); }
  // metres from (x, z) to the nearest closed street path (Infinity when nothing is closed)
  distance(x, z) {
    let best = Infinity;
    for (const e of this.closed) {
      const b = e.bounds; if (x < b[0] - 200 || x > b[2] + 200 || z < b[1] - 200 || z > b[3] + 200) continue;
      const p = e.path;
      for (let i = 0; i < p.length - 2; i += 2) {
        const ax = p[i], az = p[i + 1], dx = p[i + 2] - ax, dz = p[i + 3] - az, l2 = dx * dx + dz * dz || 1e-9, u = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / l2)), d = Math.hypot(ax + dx * u - x, az + dz * u - z);
        if (d < best) best = d;
      }
    }
    return best;
  }
  contains(x, z, margin = MARGIN) { return this.closed.length > 0 && this.distance(x, z) < margin; }
  // hints for the crowd / festival modules (events.gd crowd_hints): [{id, banner, density, width_m, path (flat x,z), center}]
  hints() { return this.active.map(e => ({ id: e.id, banner: e.banner, closed: !!(e.closed && e.path), density: e.crowd ? e.crowd.density : 0, width_m: e.crowd ? e.crowd.width_m || 0 : 0, path: e.path, center: e.point || null })); }
}
