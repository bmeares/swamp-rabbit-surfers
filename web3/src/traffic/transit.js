// Greenlink buses + the downtown trolley (game/content/content.gd _buses / _bus_tick / bus_key / board / alight, crowd/trolley.gd). Pure logic (no THREE): vehicles drive their
// route out and back (right-hand lane, so each leg has its own lane), stop at the route's stops for BUS_PAUSE s with the doors open, and the rider can board a stopped vehicle
// (E / F within BOARD_R of its footprint, on foot), ride as a passenger (the rider is parked on the vehicle, the camera follows) and get off at the next stop (E again while
// stopped gets off now, E while moving = "getting off at the next stop"). At an empty stop the prompt gives the ETA of the next bus of that route.
export const BUS = { V: 10, PAUSE: 10, HALF: [1.3, 6.05], BOARD_R: 4.5, LANE: 1.9, KERB: 5.5, TOP: 3.4, ACC: 1.6, DEC: 2.4 };
export const TROLLEY = { V: 5, PAUSE: 8, HALF: [1.2, 4.9], BOARD_R: 6, LANE: 1.8, KERB: 5.0, TOP: 3.4, ACC: 1.2, DEC: 1.6 };
const cross = (a, b) => a[0] * b[1] - a[1] * b[0];

export function makeLine(pts) {
  const n = pts.length / 2, cum = new Float64Array(n);
  for (let i = 1; i < n; i++) cum[i] = cum[i - 1] + Math.hypot(pts[2 * i] - pts[2 * i - 2], pts[2 * i + 1] - pts[2 * i - 1]);
  return { pts: Float64Array.from(pts), cum, n, len: cum[n - 1] };
}
export function at(l, s, o) {
  s = Math.max(0, Math.min(l.len, s));
  let lo = 0, hi = l.n - 1; while (hi - lo > 1) { const m = (lo + hi) >> 1; if (l.cum[m] < s) lo = m; else hi = m; }
  const d = l.cum[lo + 1] - l.cum[lo] || 1e-3, u = Math.min(1, Math.max(0, (s - l.cum[lo]) / d)), dx = l.pts[2 * lo + 2] - l.pts[2 * lo], dz = l.pts[2 * lo + 3] - l.pts[2 * lo + 1], L = Math.hypot(dx, dz) || 1;
  o.x = l.pts[2 * lo] + dx * u; o.z = l.pts[2 * lo + 1] + dz * u; o.fx = dx / L; o.fz = dz / L; return o;
}
// out and back: the line then the same line reversed (the right-hand offset puts each leg in its own lane); stops mirror onto the way back
export function outAndBack(pts, stops) {
  const n = pts.length / 2, back = new Array(pts.length);
  for (let i = 0; i < n; i++) { back[2 * i] = pts[2 * (n - 1 - i)]; back[2 * i + 1] = pts[2 * (n - 1 - i) + 1]; }
  const all = Array.from(pts).concat(back.slice(2)), line = makeLine(all), L = makeLine(pts).len;
  const st = stops.map(s => ({ s: s[0], name: s[1] })).concat(stops.slice().reverse().map(s => ({ s: 2 * L - s[0], name: s[1] })));
  return { line, stops: st.filter(s => s.s > 1 && s.s < line.len - 1), half: L };
}

export class Vehicle {
  constructor(kind, spec, id, name, color, line, stops, phase) {
    this.kind = kind; this.spec = spec; this.id = id; this.name = name; this.color = color; this.line = line; this.stops = stops;
    this.suspended = false; this.base = null;
    this.s = phase; this.v = 0; this.pause = 0; this.next = 0; this.blocked = 0; this.x = 0; this.z = 0; this.fx = 1; this.fz = 0; this.y = 0; this.wheel = 0; this.door = 0; this.steer = 0;
    while (this.next < stops.length && stops[this.next].s < this.s) this.next++;
    if (this.next >= stops.length) this.next = 0;
    this.t = {}; this.pose();
  }
  // swap in a new line / stop list (a festival closure cut the route): s = the nearest point of the new line to where the vehicle is, or its start
  configure(line, stops) {
    let best = 0, bd = 900;
    for (let i = 0; i < line.n; i++) { const d = (line.pts[2 * i] - this.x) ** 2 + (line.pts[2 * i + 1] - this.z) ** 2; if (d < bd) { bd = d; best = line.cum[i]; } }
    this.line = line; this.stops = stops; this.s = best; this.v = 0; this.pause = 2; this.blocked = 0; this.next = 0;
    while (this.next < stops.length && stops[this.next].s < this.s) this.next++;
    if (this.next >= stops.length) this.next = 0;
    this.pose();
  }
  pose() { at(this.line, this.s, this.t); this.fx = this.t.fx; this.fz = this.t.fz; this.x = this.t.x - this.fz * this.spec.LANE; this.z = this.t.z + this.fx * this.spec.LANE; }
  heading() { return Math.atan2(this.fx, -this.fz); }
  // metres from a point to the edge of the footprint (0 inside)
  dist(px, pz) {
    const dx = px - this.x, dz = pz - this.z, along = dx * this.fx + dz * this.fz, across = dx * -this.fz + dz * this.fx;
    return Math.hypot(Math.max(Math.abs(across) - this.spec.HALF[0], 0), Math.max(Math.abs(along) - this.spec.HALF[1], 0));
  }
  // seconds until this vehicle reaches stop index si (going round the line): drive time at 80 % of cruising speed + the dwell of the stops on the way; 0 while it stands there
  etaTo(si) {
    const n = this.stops.length, st = this.stops[si];
    if (this.pause > 0 && si === (this.next - 1 + n) % n) return 0;
    let d = st.s - this.s; if (d < 0) d += this.line.len;
    const between = (si - this.next + n) % n;
    return d / (this.spec.V * 0.8) + Math.max(0, this.pause) + between * this.spec.PAUSE;
  }
  step(dt, cars, player) {
    const sp = this.spec;
    if (this.pause > 0) { this.pause -= dt; this.v = 0; }
    else {
      const stop = this.stops[this.next], dStop = stop ? (stop.s >= this.s ? stop.s - this.s : this.line.len - this.s + stop.s) : 1e9;
      let target = sp.V;
      if (dStop < 1e8) target = Math.min(target, Math.sqrt(2 * sp.DEC * 0.85 * Math.max(0, dStop - 0.3)) + 0.8);
      // corners: ease off for the turn ahead (heading change over the next 10 m)
      const a = at(this.line, this.s + 2, {}), b = at(this.line, this.s + 12, {}), turn = Math.abs(Math.atan2(cross([a.fx, a.fz], [b.fx, b.fz]), a.fx * b.fx + a.fz * b.fz));
      if (turn > 0.15) target = Math.min(target, Math.max(3.5, 5 / (turn * 1.4)));
      // traffic / the rider ahead in this lane: stop within 6 m of the front, full speed from 14 m (a jam for > 8 s is crept through)
      let lim = 1e9; const halfL = sp.HALF[1];
      const scan = (ox, oz) => { const dx = ox - this.x, dz = oz - this.z, fwd = dx * this.fx + dz * this.fz - halfL, lat = dx * -this.fz + dz * this.fx; if (fwd > -0.5 && fwd < 14 && Math.abs(lat) < sp.HALF[0] + 0.6) lim = Math.min(lim, fwd < 4 ? 0 : sp.V * (fwd - 4) / 10); };
      if (cars) for (const c of cars) { if (Math.abs(c.x - this.x) > 26 || Math.abs(c.z - this.z) > 26) continue; scan(c.x, c.z); }
      if (player) scan(player.x, player.z);
      if (this.blocked > 8 && lim < 1.2) lim = 1.2;
      if (lim < 0.5) this.blocked += dt; else this.blocked = Math.max(0, this.blocked - dt * 2);
      target = Math.min(target, lim);
      const dv = target - this.v; this.v += Math.sign(dv) * Math.min(Math.abs(dv), (dv > 0 ? sp.ACC : (target < 0.5 && lim < 0.5 ? 6 : sp.DEC * 2)) * dt);
      const ds = this.v * dt;
      if (stop && ds >= dStop - 0.05 && dStop < 20) { this.s = stop.s; this.v = 0; this.pause = sp.PAUSE; this.arrived = (this.arrived || 0) + 1; this.next = (this.next + 1) % this.stops.length; this.stoppedAt = stop; }
      else this.s += ds;
      if (this.s >= this.line.len - 0.2) { this.s = 0; this.next = 0; this.pause = sp.PAUSE * 0.6; }   // the terminal: the next leg starts in its own lane
    }
    this.wheel += this.v * dt;
    this.door += ((this.pause > 0.5 ? 1 : 0) - this.door) * Math.min(1, dt * 2.5);
    this.pose();
  }
}

// All vehicles + stops + the boarding state machine. `player` adapter: {x, z, y, mode, busy} read by prompts; `carrier` receives set(x,y,z,heading) while riding.
export class Transit {
  constructor(data) {
    this.vehicles = []; this.stops = [];   // stops: {v, si, route, name, x, z, fx, fz, kind, detour}
    for (const r of data.routes) {
      const flat = r.pts.flat(), ob = outAndBack(flat, r.stops.length ? r.stops : []);
      if (!r.stops.length || !ob.stops.length) continue;   // no stop inside the map: not a service here
      const v = new Vehicle('bus', BUS, r.id, 'Greenlink ' + r.id + ' ' + r.name, r.color, ob.line, ob.stops, (parseInt(r.id, 10) || r.id.length * 137) % 97 / 97 * ob.line.len);
      v.route = r; v.base = { pts: flat, stops: r.stops, line: ob.line, cfg: ob }; v.cfg = ob; this.vehicles.push(v); this.addStops(v, BUS);
    }
    const lp = data.loop;
    if (lp && lp.pts.length > 8) {   // the loop is Main St out and back: one leg is the base, the way back mirrors it
      const half = lp.pts.slice(0, ((lp.pts.length / 2 + 1) >> 1) * 2), L = makeLine(half).len, single = lp.stops.filter(s => s[0] < L - 20);
      const ob = outAndBack(half, single);
      const v = new Vehicle('trolley', TROLLEY, 'Trolley', 'Greenlink Downtown Trolley', '#7a2e35', ob.line, ob.stops, 0.35 * ob.line.len);
      v.route = { id: 'Trolley', name: 'Downtown Loop' }; v.base = { pts: half, stops: single, line: ob.line, cfg: ob }; v.cfg = ob; this.vehicles.push(v); this.addStops(v, TROLLEY);
    }
    this.riding = null; this.alightNext = false; this.msg = ''; this.events = []; this.closedFn = null;
  }
  addStops(v, sp) {
    const o = {};
    v.stops.forEach((st, si) => { at(v.line, st.s, o); this.stops.push({ v, si, route: v.route.id, name: st.name, x: o.x - o.fz * sp.KERB, z: o.z + o.fx * sp.KERB, fx: o.fx, fz: o.fz, kind: v.kind, detour: false }); });
  }
  // A festival closes a stretch of street (traffic/closures.js): every vehicle whose route crosses it runs only on the longest closure-free run of its route (out and back on
  // that run, its stops outside the closure kept), or is suspended when nothing usable is left; stops inside the closure show "detour". closedFn(x, z) -> bool, or null to
  // restore the full routes. Returns true when anything changed (the caller alights a rider whose vehicle was cut).
  applyClosures(closedFn) {
    this.closedFn = closedFn; let changed = false; const tmp = {};
    for (const v of this.vehicles) {
      const base = v.base, P = base.pts, n = P.length / 2;
      let cfg = base.cfg, suspended = false, restricted = false;
      if (closedFn) {
        // a segment is closed when any sample along it (every 5 m) is closed
        const segClosed = [];
        for (let i = 0; i < n - 1; i++) {
          const ax = P[2 * i], az = P[2 * i + 1], dx = P[2 * i + 2] - ax, dz = P[2 * i + 3] - az, L = Math.hypot(dx, dz), k = Math.max(1, Math.ceil(L / 5));
          let c = false; for (let j = 0; j <= k && !c; j++) c = closedFn(ax + dx * j / k, az + dz * j / k); segClosed.push(c);
        }
        if (segClosed.some(Boolean)) {
          restricted = true;
          let best = null, i = 0;
          while (i < n - 1) {
            if (segClosed[i]) { i++; continue; }
            let j = i; while (j < n - 1 && !segClosed[j]) j++;
            let len = 0; for (let k = i; k < j; k++) len += Math.hypot(P[2 * k + 2] - P[2 * k], P[2 * k + 3] - P[2 * k + 1]);
            if (!best || len > best.len) best = { i, j, len }; i = j;
          }
          if (!best || best.len < 150) suspended = true;
          else {
            const sub = Array.from(P.slice(2 * best.i, 2 * best.j + 2)), l0 = makeLine(Array.from(P.slice(0, 2 * best.i + 2))).len, l1 = l0 + best.len;
            const stops = base.stops.filter(s => s[0] > l0 + 15 && s[0] < l1 - 15).map(s => [s[0] - l0, s[1]]);
            if (!stops.length) suspended = true; else cfg = outAndBack(sub, stops);
          }
        }
      }
      if (v.suspended !== suspended || v.cfg !== cfg || (v.restricted || false) !== restricted) {
        changed = true; v.suspended = suspended; v.restricted = restricted; v.cfg = cfg;
        if (!suspended) v.configure(cfg.line, cfg.stops);
      }
    }
    // stop flags: a stop is served when the vehicle's current stop list still has one within 3 m of it
    const o = {};
    for (const st of this.stops) {
      st.si = -1; st.detour = true;
      const v = st.v; if (v.suspended) continue;
      v.stops.forEach((vs, i) => { at(v.line, vs.s, o); const x = o.x - o.fz * v.spec.KERB, z = o.z + o.fx * v.spec.KERB; if (Math.hypot(x - st.x, z - st.z) < 3) { st.si = i; st.detour = false; } });
    }
    return changed;
  }
  update(dt, cars, player) {
    for (const v of this.vehicles) {
      if (v.suspended) continue;
      const was = v.pause > 0;
      v.step(dt, cars, player);
      if (!was && v.pause > 0) this.events.push({ type: 'stop', v, stop: v.stoppedAt });
    }
    // aboard: alight when the bus is standing at a stop and the rider asked for the next one
    if (this.riding && this.alightNext && this.riding.pause > 0) return { alight: true };
    return null;
  }
  // footprint boxes for the cars' obstacle scan (front, middle, rear points)
  obsPoints(out) {
    for (const v of this.vehicles) { if (v.suspended) continue; const h = v.spec.HALF[1] - 0.8; for (const k of [-h, -h / 3, h / 3, h]) out.push({ x: v.x + v.fx * k, z: v.z + v.fz * k }); }
    return out;
  }
  // a stopped vehicle within BOARD_R of the point
  vehicleAt(x, z) {
    let best = null, bd = 1e9;
    for (const v of this.vehicles) { if (v.suspended || v.pause <= 0) continue; const d = v.dist(x, z); if (d < v.spec.BOARD_R && d < bd) { bd = d; best = v; } }
    return best;
  }
  stopNear(x, z, r) {
    let best = null, bd = r;
    for (const s of this.stops) { const d = Math.hypot(s.x - x, s.z - z); if (d < bd) { bd = d; best = s; } }
    return best;
  }
  // seconds until the nearest vehicle of the stop's route reaches it
  eta(stop) {
    let e = Infinity; if (stop.detour || stop.si < 0) return e;
    for (const v of this.vehicles) if (v.route.id === stop.route && !v.suspended) { const t = v.etaTo(stop.si); if (t < e) e = t; }
    return e;
  }
  // E / F. Returns {action, text}: 'board' | 'alight' | 'alightNext' | 'info' | null
  key(p) {
    if (this.riding) {
      if (this.riding.pause > 0) return { action: 'alight', text: 'Off the bus.' };
      this.alightNext = true; return { action: 'alightNext', text: 'Getting off at the next stop.' };
    }
    if (p.mode !== 'walk' || p.busy) return null;
    const v = this.vehicleAt(p.x, p.z);
    if (v) return { action: 'board', v, text: `Aboard ${v.name}. E to get off (at the next stop).` };
    const st = this.stopNear(p.x, p.z, 9);
    if (!st) return null;
    if (st.detour) return { action: 'info', text: `Greenlink ${st.route === 'Trolley' ? 'Trolley' : st.route} stop${st.name ? ', ' + st.name : ''}: this street is closed for the festival, service is on detour.` };
    const eta = this.eta(st);
    return { action: 'info', text: `Greenlink ${st.route} stop${st.name ? ', ' + st.name : ''}. ${eta < Infinity ? `Next ${st.kind === 'trolley' ? 'trolley' : 'bus'} in about ${Math.max(1, Math.round(eta))} s. Press E beside it when it stops.` : 'No bus running.'}` };
  }
  board(v) { this.riding = v; this.alightNext = false; }
  // where the rider steps off: the kerb side of the vehicle, at the front door
  exitPoint(v) {
    const rx = -v.fz, rz = v.fx, k = v.spec.HALF[0] + 2.2;
    return { x: v.x + rx * k + v.fx * (v.spec.HALF[1] - 1.4), z: v.z + rz * k + v.fz * (v.spec.HALF[1] - 1.4) };
  }
  alight() { const v = this.riding; this.riding = null; this.alightNext = false; return v; }
  // the prompt to show for a rider on foot: 'Board ...' beside a stopped vehicle, the stop info at a bus stop, or nothing
  prompt(p) {
    if (this.riding) return this.riding.pause > 0 ? 'Get off the bus' : 'Get off at the next stop';
    if (p.mode !== 'walk' || p.busy) return '';
    const v = this.vehicleAt(p.x, p.z); if (v) return 'Board ' + v.name;
    const st = this.stopNear(p.x, p.z, 6); return st ? (st.detour ? 'Bus stop: detour' : 'Bus stop: arrival times') : '';
  }
}
