// Where an event's props go (pure, no THREE): port of events.gd `_place` for the baked events (public/data/events.json). Returns plain items for events/props.js:
//   items   [{ kind, x, z, yaw, up, tint, ev, hx, hz, top, [nightOnly], [when], [parade:{pathId, off, lat}] }]   kind = the events.json prop kind (booth_tent is split by style)
//   strings [{ a:[x,z,up], b:[x,z,up], sag, gap, nightOnly }]    catenary bulb strings (cross-street, along the poles, rings, the bridge rail)
//   glows   [{ x, z, up, size, col, nightOnly }]                 lone glowing lanterns / stage lights
//   fireworks [{ x, z, up, when }]   focus {x,z,fx,fz} (stage front)   rink {cx, cz, hw, hh}   stages [{x,z,fx,fz,lift}]
// Front convention (festkit.js): the front of a prop faces +Z, yaw = atan2(fx, fz) for the direction it should face.
import { prepareZone, pathAt } from './zone.js';

const hash = (s) => { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return (h >>> 0) / 4294967296; };
export const yawOf = (fx, fz) => Math.atan2(fx, fz);
const SIZE = { food_tent: [1.8, 1.9, 3.4], booth_tent: [1.8, 1.9, 3.4], food_truck: [3.2, 1.5, 3.2], stage: [6.2, 4.0, 4.0], barrier: [1.3, .2, 1.2], art_pedestal: [.6, .6, 2.8], trash_can: [.35, .35, 1.0], festival_banner: [.15, .15, 5], stadium_lights: [.6, .6, 30], parade_float: [1.6, 3.6, 3.0] };   // half sizes hx (across), hz (along), top

export function placeEvent(e, defs, opts = {}) {
  const out = { id: e.id, items: [], strings: [], glows: [], fireworks: [], stages: [], focus: null, rink: null, parade: null, lampWreaths: null, treeLights: [], deckStrings: [] };
  const pathCache = {};
  const pathOf = (id) => { const d = defs[id]; if (!d || !d.path) return null; return pathCache[id] || (pathCache[id] = prepareZone({ path: Float64Array.from(d.path) })); };
  const add = (kind, x, z, yaw, o = {}) => { const s = SIZE[kind] || [0.3, 0.3, 1]; const it = { kind, x, z, yaw, up: 0, tint: 0, ev: e.id, hx: s[0], hz: s[1], top: s[2], ...o }; out.items.push(it); return it; };
  const style = (kind) => kind === 'booth_tent' ? (e.id === 'saturday_market' ? 'tent_market' : 'tent_art') : kind === 'food_tent' ? 'tent_food' : kind;
  for (const pr of e.props || []) {
    const kind = pr.kind, P = pr.pathId ? pathOf(pr.pathId) : null, c = pr.c || e.point;
    const nightOnly = !!pr.night_only, when = pr.when || null;
    if (pr.at === 'along' && P) {
      const L = P.len, n = pr.count ? +pr.count : Math.floor(L / +pr.spacing_m), sides = pr.sides || 2;
      for (let i = 0; i < n; i++) {
        const [x, z, dx, dz] = pathAt(P, (i + 0.5) * L / n);
        for (let sd = 0; sd < sides; sd++) {
          const sg = sd === 0 ? 1 : -1, lat = +pr.lateral_m, qx = x + dz * lat * sg, qz = z - dx * lat * sg;
          const yaw = yawOf(-dz * sg, dx * sg);
          if (kind === 'stage') {
            const it = add('stage', qx, qz, yaw, { tint: (i * 7) % 5, stage: true }); out.stages.push({ x: qx, z: qz, fx: -dz * sg, fz: dx * sg, yaw, lift: 1.05 });
          } else add(style(kind), qx, qz, yaw, { tint: Math.floor(hash(e.id + i + ':' + sd) * 6), vendor: (kind === 'food_tent' || kind === 'booth_tent') && hash(e.id + 'v' + i + sd) < 0.6, tent: kind === 'food_tent' || kind === 'booth_tent' });
        }
      }
    } else if (pr.at === 'ends' && P) {
      for (const [s, sgn] of [[0, -1], [P.len, 1]]) {
        const [x, z, dx, dz] = pathAt(P, s);
        for (const k of [-1, 0, 1]) add('barrier', x + dz * 2.8 * k, z - dx * 2.8 * k, yawOf(dx * sgn, dz * sgn), { tint: 0, sign: k === 0 });
      }
    } else if (pr.at === 'point' && c) {
      const facing = e.id === 'jazz_fest' && kind === 'stage' ? [0, 1] : [0, -1], yaw = yawOf(facing[0], facing[1]);
      if (kind === 'stage') { const it = add('stage', c[0], c[1], yaw, { stage: true, tint: e.id === 'jazz_fest' ? 1 : 2, movable: { hw: 6.6, hh: 4.4 } }); const st = { x: c[0], z: c[1], fx: facing[0], fz: facing[1], yaw, lift: 1.05 }; out.stages.push(st); out.focus = st; it.st = st; }
      else if (kind === 'ice_rink') { const it = add('ice_rink', c[0], c[1], 0, { hx: 15, hz: 7.5, top: 1.1, movable: { hw: 15.5, hh: 8 } }); out.rink = { cx: c[0], cz: c[1], hw: 15, hh: 7.5 }; it.rk = out.rink; }
      else if (kind === 'fireworks') out.fireworks.push({ x: c[0], z: c[1], up: pr.height_m || 60, when });
      else add(kind, c[0], c[1], yaw, { up: pr.height_m || 0 });
    } else if (pr.at === 'around' && c) {
      const n = +pr.count, R = +pr.radius_m;
      if (kind === 'string_lights') {
        const pts = []; for (let i = 0; i < n; i++) { const a = Math.PI * 2 * i / n; pts.push([c[0] + Math.cos(a) * R, c[1] + Math.sin(a) * R]); add('pole', pts[i][0], pts[i][1], 0, { hx: .1, hz: .1, top: 5 }); }
        for (let i = 0; i < n; i++) out.strings.push({ a: [...pts[i], 5.2], b: [...pts[(i + 1) % n], 5.2], sag: 1.1, gap: 1.3, nightOnly, when });
      } else for (let i = 0; i < n; i++) { const a = Math.PI * 2 * i / n, dx = Math.cos(a), dz = Math.sin(a); add(kind, c[0] + dx * R, c[1] + dz * R, yawOf(-dx, -dz), { nightOnly, when }); }
    } else if (pr.at === 'arc') out.deckStrings.push({ n: +pr.count || 16, nightOnly, up: +pr.up_m || 1.0 });
    else if (pr.at === 'trees' && c) out.treeLights.push({ c, r: +pr.radius_m, max: +pr.max, nightOnly });
    else if (pr.at === 'trees_along' && P) out.treeLights.push({ path: P, r: 14, max: +pr.max, nightOnly });
    else if (pr.at === 'lamps' && P) out.lampWreaths = { path: P, max: +pr.max };
    else if (pr.at === 'parade' && P) {
      for (let i = 0; i < +pr.count; i++) add(kind, 0, 0, 0, { parade: { P, off: i * +pr.gap_m, lat: +(pr.lateral_m || 0) * (i % 2 ? -1 : 1), i }, tint: i % 6, band: kind === 'marcher' });
    }
  }
  // festival lights: cross-street strings between the banner poles of a closed street (both rows), and along each row, for the night
  if (e.closed && e.path) {
    const poles = out.items.filter(it => it.kind === 'festival_banner'), byS = {};
    for (const p of poles) { const k = Math.round(p.x / 3) + ':' + Math.round(p.z / 3); byS[k] = p; }
    for (let i = 0; i + 1 < poles.length; i += 2) { const a = poles[i], b = poles[i + 1]; if (Math.hypot(a.x - b.x, a.z - b.z) < 30) out.strings.push({ a: [a.x, a.z, 4.9], b: [b.x, b.z, 4.9], sag: 1.5, gap: 1.4, nightOnly: true, cross: true }); }
    const rows = [poles.filter((_, i) => i % 2 === 0), poles.filter((_, i) => i % 2 === 1)];
    for (const row of rows) for (let i = 0; i + 1 < row.length; i++) { const a = row[i], b = row[i + 1]; if (Math.hypot(a.x - b.x, a.z - b.z) < 90) out.strings.push({ a: [a.x, a.z, 4.7], b: [b.x, b.z, 4.7], sag: 1.7, gap: 2.4, nightOnly: true }); }
    for (const it of out.items) if (it.tent && it.vendor) out.glows.push({ x: it.x, z: it.z, up: 1.95, size: 1.3, col: [1, .82, .5], nightOnly: true, tentLamp: true });
  }
  for (const st of out.stages) for (let i = 0; i < 6; i++) { const cols = [[1, .7, .36], [1, .44, .57], [.5, .85, 1], [.78, .6, 1], [1, .89, .48], [.55, 1, .69]]; const lx = -5 + i * 2, lz = 2.3, c = Math.cos(st.yaw), s = Math.sin(st.yaw);
    out.glows.push({ x: st.x + lx * c + lz * s, z: st.z - lx * s + lz * c, up: 7.0, size: 1.4, col: cols[i], nightOnly: true, stage: true }); }
  return out;
}
export const SIZES = SIZE;
