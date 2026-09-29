// Park info cards (game/data/content/parks.json + the places.json park polygons): entering a park shows its name, the kind of park, the blurb and the amenities counted from the
// streamed props inside it (benches, fountains, bike racks, bins, lamps, trees). Once per park per 3 minutes; never while another card is up.
const KIND = { regional: 'Regional park', community: 'Community park', neighborhood: 'Neighbourhood park', pocket: 'Pocket park' };
const inPoly = (ring, x, z) => { let c = false; for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) { const a = ring[i], b = ring[j]; if ((a[1] > z) !== (b[1] > z) && x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]) c = !c; } return c; };
const hash = (s) => { let h = 2166136261; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); } return (h >>> 0) / 4294967296; };
const AMEN = [['prop0', 'bench', 'benches'], ['prop5', 'water fountain', 'water fountains'], ['prop4', 'bike rack', 'bike racks'], ['prop6', 'bin', 'bins'], ['prop2', 'trail sign', 'trail signs']];

export class ParkCards {
  constructor(o) { Object.assign(this, { parks: o.data.parks, templates: o.data.templates, world: o.world, field: o.field, card: o.card, getPlaces: o.places, BASE: o.BASE }); this.cur = ''; this.t = 0; this.seen = new Map(); this.list = null; this.clock = 0; this.tried = false; }
  async loadPlaces() { this.tried = true; try { const r = await fetch(this.BASE + 'ui/places.json'); if (r.ok) this.list = (await r.json()).filter(p => p.k === 0); } catch { /* optional */ } }
  places() { const p = this.getPlaces && this.getPlaces(); if (p && p.length) return p.filter(q => q.k === 0); if (!this.list && !this.tried) this.loadPlaces(); return this.list || []; }
  parkAt(x, z) {
    let best = null, ba = 1e18;
    for (const p of this.places()) { const b = p.b; if (x < b[0] || x > b[2] || z < b[1] || z > b[3]) continue; for (const r of p.r) if (inPoly(r, x, z)) { const a = (b[2] - b[0]) * (b[3] - b[1]); if (a < ba) { ba = a; best = p; } break; } }
    return best;
  }
  info(p) {
    const e = this.parks[p.n], name = p.n, esc = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    let blurb = e ? e[0] : this.templates[Math.floor(hash(name) * this.templates.length)].replace('{name}', name);
    blurb = blurb.replace(new RegExp('^' + esc + ':\\s*'), ''); blurb = blurb.charAt(0).toUpperCase() + blurb.slice(1);
    return { name, kind: e ? KIND[e[1]] || 'Park' : 'Park', blurb, chips: this.amenities(p) };
  }
  amenities(p) {
    const b = p.b; if ((b[2] - b[0]) * (b[3] - b[1]) > 9e6) return [];   // the state parks: too big to count from the streamed ring
    const out = [], count = (id) => {
      const k = this.field.kinds.get(id); if (!k) return 0; let n = 0;
      for (const it of k.items.values()) { const m = it.mat; for (let i = 0; i < it.n; i++) { const x = m[i * 16 + 12], z = m[i * 16 + 14]; if (x < b[0] || x > b[2] || z < b[1] || z > b[3]) continue; for (const r of p.r) if (inPoly(r, x, z)) { n++; break; } } }
      return n;
    };
    let trees = 0; for (let s = 0; s < 8; s++) trees += count('tree' + s);
    if (trees) out.push(trees + (trees === 1 ? ' tree in view' : ' trees in view'));
    for (const [id, one, many] of AMEN) { const n = count(id); if (n) out.push(n + ' ' + (n === 1 ? one : many)); }
    return out.slice(0, 5);
  }
  update(dt, px, pz, playing) {
    this.clock += dt; this.t -= dt; if (this.t > 0) return; this.t = 0.5;
    const p = this.parkAt(px, pz), n = p ? p.n : '';
    if (n === this.cur) return; const prev = this.cur; this.cur = n;
    if (!p || !playing || prev === '\u0001') return;
    if (this.card.t > 0.5) return;   // an event card is up
    const last = this.seen.get(n); if (last != null && this.clock - last < 180) return; this.seen.set(n, this.clock);
    const i = this.info(p); this.card.show({ kicker: i.kind, title: i.name, body: i.blurb, chips: i.chips, secs: 6 });
  }
}
