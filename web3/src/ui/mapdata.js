import lifestyle from '../../../game/data/lifestyle.json' with {type:'json'};
// Map data + the shared base-map painter (Godot ui/map_screen.gd _prepare / _draw_base / _make_relief, ui/minimap.js).
// map2.json (tools/map_data.py): roads by class, water, river, building footprints, hood / park centres, restaurants, BCycle, landmark bands.
// Geometry is kept as Path2D chunks per 400 m cell (roads by class, buildings, water) so a view only strokes the cells it can see; everything is
// drawn under a world-space canvas transform (x east, z south), widths in world units = px / scale. The hill relief is a shaded canvas of the
// heightfield made once, on first use.
import community from '../../../game/data/community.json' with { type: 'json' };

export const PAPER = '#EADFC3', PAPER_LO = '#D9C49B', PAPER_OUT = '#B9A27C', WATER = '#86BFC3', WATER_EDGE = '#5F9CA4', PARK = '#B7CB8E', PARK_EDGE = '#93AE6B',
  ROAD = '#FBF5E6', ROAD_CASE = '#B79D72', TRAIL = '#E0AD6B', TRAIL_CASE = '#6B4222', BUILD = '#D6C29B', BUILD_EDGE = '#B49C72';
const CELL = 400;
const ROAD_W = [6, 8, 10, 13, 16];        // metres by class (minor .. trunk)
const ROAD_MIN = [0.9, 1.1, 1.4, 1.8, 2.2];   // minimum screen px

export class MapData {
  constructor(BASE, meta, hf) {
    this.BASE = BASE; this.meta = meta; this.hf = hf; this.bb = meta.bbox; this.ready = false; this.cells = new Map();
    this.hoods = []; this.parks = []; this.food = []; this.bcycle = []; this.lm = {}; this.river = null; this.search = null; this.relief = null;
    this._p = this.load();
  }
  async load() {
    try {
      const r = await fetch(this.BASE + 'ui/map2.json'); if (!r.ok) return;
      const d = await r.json(); this.build(d); setTimeout(() => this.makeRelief(), 2500);   // ~100 ms of shading, off the first frames
    } catch (e) { console.warn('map data', e); }
    this.ready = true;
  }
  cell(cx, cz) { const k = cx + ',' + cz; let c = this.cells.get(k); if (!c) this.cells.set(k, c = { roads: [null, null, null, null, null], bld: null, water: null }); return c; }
  // add the flat polyline / polygon `p` to every cell its bbox touches (fn(cell, subpath builder))
  each(p, close, put) {
    let x0 = 1e9, z0 = 1e9, x1 = -1e9, z1 = -1e9;
    for (let i = 0; i < p.length; i += 2) { x0 = Math.min(x0, p[i]); x1 = Math.max(x1, p[i]); z0 = Math.min(z0, p[i + 1]); z1 = Math.max(z1, p[i + 1]); }
    for (let cx = Math.floor(x0 / CELL); cx <= Math.floor(x1 / CELL); cx++) for (let cz = Math.floor(z0 / CELL); cz <= Math.floor(z1 / CELL); cz++) put(this.cell(cx, cz));
  }
  build(d) {
    const path = (P, p, close) => { P.moveTo(p[0], p[1]); for (let i = 2; i < p.length; i += 2) P.lineTo(p[i], p[i + 1]); if (close) P.closePath(); };
    for (const [c, p] of d.roads) this.each(p, false, cell => path(cell.roads[c] ||= new Path2D(), p, false));
    for (const p of d.bld) this.each(p, true, cell => path(cell.bld ||= new Path2D(), p, true));
    for (const p of d.water) this.each(p, true, cell => path(cell.water ||= new Path2D(), p, true));
    this.river = new Path2D(); for (const p of d.river) path(this.river, p, false);
    this.hoods = d.hoods.map(([n, x, z, a]) => ({ n, x, z, a })); this.parks = d.parks.map(([n, x, z, c, ha]) => ({ n, x, z, c, ha }));
    this.food = d.food.map(([n, x, z]) => ({ n, x, z })); this.bcycle = d.bcycle.map(([n, x, z]) => ({ n, x, z })); this.lm = d.lm || {};
  }
  // ---- point tests on the map geometry (independent of streamed tiles: safe fast-travel landings) ----
  get sc() { return this._sc ||= document.createElement('canvas').getContext('2d'); }
  inBuilding(x, z) { const c = this.cells.get(Math.floor(x / CELL) + ',' + Math.floor(z / CELL)); return !!(c && c.bld && this.sc.isPointInPath(c.bld, x, z)); }
  isWater(x, z) {
    const c = this.cells.get(Math.floor(x / CELL) + ',' + Math.floor(z / CELL));
    if (c && c.water && this.sc.isPointInPath(c.water, x, z)) return true;
    if (this.river) { this.sc.lineWidth = 16; return this.sc.isPointInStroke(this.river, x, z); }
    return false;
  }
  inside(x, z, m = 0) { const b = this.bb; return x > b[0] + m && x < b[2] - m && z > b[1] + m && z < b[3] - m; }
  // ---- search index (lazy, ~150 kB) -----------------------------------------------------------------------
  loadSearch() {
    return this.search ||= fetch(this.BASE + 'ui/search.json').then(r => r.json()).then(rows => {
      const addr = {}, other = [...lifestyle.homes.concat(lifestyle.venues).map(v => ({n:v.name,key:searchKey(v.name),k:5,x:v.x,z:v.z})), { n: community.name, key: searchKey(community.name), k: 5, x: community.center[0], z: community.center[1] }];
      for (const [n, k, x, z] of rows) { const e = { n, key: searchKey(n), k, x, z }; if (k === 0) { const w = e.key.split(' ')[0]; (addr[w] ||= []).push(e); } else other.push(e); }
      for (const l of this.meta.landmarks || []) { const e = { n: l.name, key: searchKey(l.name), k: 5, x: l.x, z: l.z }; if (!other.some(o => o.key === e.key)) other.push(e); }
      return { addr, other };
    }).catch(() => ({ addr: {}, other: [] }));
  }
  // Godot map_screen.gd _filter: exact 100, prefix 80, substring 60, all words 50, fuzzy; a number in the query searches the address table
  async find(text, cap = 40) {
    const query = searchKey(text); if (!query) return [];
    const S = await this.loadSearch(), words = query.split(' '), num = words.find(w => /^\d+$/.test(w));
    const cand = num ? (S.addr[num] || []).concat(S.other.filter(e => /\d/.test(e.key))) : S.other;
    const out = [];
    for (const e of cand) {
      const key = e.key; let s = 0;
      if (query === key) s = 100; else if (key.startsWith(query)) s = 80; else if (key.includes(query)) s = 60; else if (words.every(w => key.includes(w))) s = 50;
      else if (query.length >= 4 && key[0] === query[0] && Math.abs(key.length - query.length) < 18) { const sim = similarity(query, key); if (sim >= 0.45) s = sim * 40; }
      if (s > 0) out.push([s, e]);
    }
    out.sort((a, b) => b[0] - a[0] || (a[1].n < b[1].n ? -1 : 1));
    const seen = new Set(), res = [];
    for (const [, e] of out) { if (seen.has(e.key)) continue; seen.add(e.key); res.push(e); if (res.length >= cap) break; }
    return res;
  }
  // ---- relief: the heightfield hill-shaded on paper (a 6 m/px canvas over the web bbox) ---------------------------
  makeRelief() {
    if (this.relief || !this.hf) return this.relief;
    const [x0, z0, x1, z1] = this.bb, STEP = 6, w = Math.ceil((x1 - x0) / STEP), h = Math.ceil((z1 - z0) / STEP), hf = this.hf;
    const c = document.createElement('canvas'); c.width = w; c.height = h; const g = c.getContext('2d'), im = g.createImageData(w, h), d = im.data;
    const base = [0xEA, 0xDF, 0xC3], lo = [0xD6, 0xC9, 0xA4], hi = [0xF3, 0xEA, 0xCF];
    let ymin = 1e9, ymax = -1e9;
    for (let j = 0; j < h; j += 8) for (let i = 0; i < w; i += 8) { const y = hf.at(x0 + i * STEP, z0 + j * STEP); ymin = Math.min(ymin, y); ymax = Math.max(ymax, y); }
    const E = 16;
    for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) {
      const x = x0 + i * STEP, z = z0 + j * STEP, y = hf.at(x, z);
      const dx = hf.at(x + E, z) - hf.at(x - E, z), dz = hf.at(x, z + E) - hf.at(x, z - E);
      const lit = (-dx - dz) / (2 * E) * 1.25;                    // light from the north-west
      const sh = Math.max(0.78, Math.min(1.1, 1 + lit * 0.7));
      const t = Math.max(0, Math.min(1, (y - ymin) / Math.max(1, ymax - ymin)));
      const o = (j * w + i) * 4;
      for (let k = 0; k < 3; k++) { const tint = t < 0.5 ? lo[k] + (base[k] - lo[k]) * t * 2 : base[k] + (hi[k] - base[k]) * (t - 0.5) * 2; d[o + k] = Math.max(0, Math.min(255, tint * sh)); }
      d[o + 3] = 255;
    }
    g.putImageData(im, 0, 0); return this.relief = c;
  }
}

export function searchKey(v) {
  const A = { st: 'street', rd: 'road', ave: 'avenue', blvd: 'boulevard', n: 'north', s: 'south', e: 'east', w: 'west' };
  return String(v).toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim().split(' ').filter(Boolean).map(w => A[w] || w).join(' ');
}
// bigram (Dice) similarity, the same family as Godot's String.similarity
function similarity(a, b) {
  if (a === b) return 1; if (a.length < 2 || b.length < 2) return 0;
  const m = new Map(); for (let i = 0; i < a.length - 1; i++) { const g = a.substr(i, 2); m.set(g, (m.get(g) || 0) + 1); }
  let hit = 0; for (let i = 0; i < b.length - 1; i++) { const g = b.substr(i, 2), c = m.get(g); if (c > 0) { m.set(g, c - 1); hit++; } }
  return 2 * hit / (a.length + b.length - 2);
}

// Paint the base map. T = { g, w, h, cx, cz, s (device px per metre), rot (radians), dpr }; opts = { buildings, relief, places, trail, lanes, minor, fine }
export function drawBase(D, MD, T, o = {}) {
  const { g, w, h, cx, cz, s, rot = 0, dpr = 1 } = T, cr = Math.cos(rot), sr = Math.sin(rot);
  const a = s * cr, b = s * sr, c = -s * sr, d = s * cr, e = w / 2 - (a * cx + c * cz), f = h / 2 - (b * cx + d * cz);
  const hv = Math.hypot(w, h) / 2 / s;                            // world radius of the view
  const bb = MD.bb, px = 1 / s;
  const P = o.prof, mark = n => { if (P) { g.getImageData(0, 0, 1, 1); const t = performance.now(); P.push([n, t - (P.t || t)]); P.t = t; } };
  if (P) P.t = performance.now();
  g.setTransform(1, 0, 0, 1, 0, 0);
  g.fillStyle = PAPER_OUT; g.fillRect(0, 0, w, h);
  g.setTransform(a, b, c, d, e, f);
  g.save(); g.beginPath(); g.rect(bb[0], bb[1], bb[2] - bb[0], bb[3] - bb[1]); g.clip();   // nothing is drawn beyond the web map
  g.lineJoin = g.lineCap = 'round';
  const inside = (x0, z0, x1, z1) => !(x1 < cx - hv || x0 > cx + hv || z1 < cz - hv || z0 > cz + hv);
  // the paper (the relief when there is one) over the web bbox
  g.fillStyle = PAPER; g.fillRect(bb[0], bb[1], bb[2] - bb[0], bb[3] - bb[1]);
  const rel = o.relief ? MD.makeRelief() : null;
  if (rel) { g.imageSmoothingEnabled = true; g.imageSmoothingQuality = 'low'; g.drawImage(rel, bb[0], bb[1], bb[2] - bb[0], bb[3] - bb[1]); }
  mark('relief');
  // parks (places.json polygons of kind 0)
  if (o.places) {
    g.fillStyle = PARK; g.strokeStyle = PARK_EDGE; g.lineWidth = 1.3 * dpr * px; g.globalAlpha = 0.9;
    for (const p of o.places) {
      if (p.k !== 0 || !inside(p.b[0], p.b[1], p.b[2], p.b[3])) continue;
      g.beginPath(); for (const r of p.r) { g.moveTo(r[0][0], r[0][1]); for (let i = 1; i < r.length; i++) g.lineTo(r[i][0], r[i][1]); g.closePath(); } g.fill('evenodd'); g.stroke();
    }
    g.globalAlpha = 1;
  }
  mark('parks');
  const c0x = Math.floor((cx - hv) / CELL), c1x = Math.floor((cx + hv) / CELL), c0z = Math.floor((cz - hv) / CELL), c1z = Math.floor((cz + hv) / CELL);
  const vis = []; for (let i = c0x; i <= c1x; i++) for (let j = c0z; j <= c1z; j++) { const cell = MD.cells.get(i + ',' + j); if (cell) vis.push(cell); }
  // water: polygons + the river ribbon
  g.fillStyle = WATER; g.strokeStyle = WATER_EDGE; g.lineWidth = 1.2 * dpr * px;
  for (const cell of vis) if (cell.water) { g.fill(cell.water); g.stroke(cell.water); }
  if (MD.river) { g.strokeStyle = WATER_EDGE; g.lineWidth = Math.max(9, 5.5 * dpr * px); g.stroke(MD.river); g.strokeStyle = WATER; g.lineWidth = Math.max(6.5, 3.6 * dpr * px); g.stroke(MD.river); }
  mark('water');
  // buildings (close zoom only)
  if (o.buildings && s / dpr > 0.32) {
    g.fillStyle = BUILD; g.strokeStyle = BUILD_EDGE; g.lineWidth = 0.9 * dpr * px;
    for (const cell of vis) if (cell.bld) { g.fill(cell.bld); if (s / dpr > 0.9) g.stroke(cell.bld); }
  }
  mark('buildings');
  // roads: case, then fill, thinnest first so the big ones sit on top
  const minor = o.minor !== false;
  for (let pass = 0; pass < 2; pass++) for (let k = minor ? 0 : 1; k < 5; k++) {
    const wpx = Math.max(ROAD_MIN[k] * dpr, ROAD_W[k] * s * (o.fine ? 0.8 : 0.62)), wm = wpx * px;
    g.strokeStyle = pass ? ROAD : ROAD_CASE; g.lineWidth = pass ? wm : wm + 1.5 * dpr * px;
    for (const cell of vis) if (cell.roads[k]) g.stroke(cell.roads[k]);
  }
  mark('roads');
  // bike lanes, the Swamp Rabbit Trail
  if (o.lanes) {
    g.strokeStyle = 'rgba(224,173,107,.55)'; g.lineWidth = 1.5 * dpr * px; g.beginPath();
    for (const l of o.lanes) { const p0 = l[0]; if (p0[0] < cx - hv || p0[0] > cx + hv || p0[1] < cz - hv || p0[1] > cz + hv) continue; g.moveTo(l[0][0], l[0][1]); for (let i = 1; i < l.length; i++) g.lineTo(l[i][0], l[i][1]); }
    g.stroke();
  }
  if (o.trail) for (const [wd, col] of [[o.trailW || 5.4, TRAIL_CASE], [o.trailW ? o.trailW - 2.4 : 3, TRAIL]]) {
    g.strokeStyle = col; g.lineWidth = wd * dpr * px; g.beginPath();
    for (const l of o.trail) { g.moveTo(l[0][0], l[0][1]); for (let i = 1; i < l.length; i++) g.lineTo(l[i][0], l[i][1]); }
    g.stroke();
  }
  mark('lanes+trail');
  g.restore();
  return [a, b, c, d, e, f];
}
