// Minimap (Godot ui/minimap.gd): a round local map painted with the shared base painter (roads, water, parks, buildings, relief, SRT, bike lanes),
// landmark dots, the Three Parks Loop and the rider arrow. World frame: +x east, +z south (screen down); heading 0 = north (-z). Hidden by default on phones.
import { drawBase } from './mapdata.js';
const TAU = Math.PI * 2;

export class MapView {
  constructor(canvas, meta, data) {
    this.data = data || {}; this.c = canvas; this.g = canvas.getContext('2d'); this.meta = meta;
    this.lm = (meta.landmarks || []).filter((l, i, a) => a.findIndex(o => o.x === l.x && o.z === l.z) === i);
    this.dpr = 1;
  }
  resize() {
    const r = this.c.getBoundingClientRect(), d = Math.min(window.devicePixelRatio || 1, 2);
    const w = Math.max(2, Math.round(r.width * d)), h = Math.max(2, Math.round(r.height * d));
    if (this.c.width !== w || this.c.height !== h) { this.c.width = w; this.c.height = h; }
    this.dpr = d; return [w, h];
  }
  // px,pz: rider; radius: metres from centre to the nearest edge; opts: {rotate, yaw, loop}
  draw(px, pz, heading, radius, opts = {}) {
    const g = this.g, [w, h] = this.resize(), s = Math.min(w, h) / 2 / radius, D = this.data, MD = D.md, dpr = this.dpr;
    const rot = opts.rotate ? -(opts.yaw || 0) : 0, cr = Math.cos(rot), sr = Math.sin(rot);
    if (MD && MD.ready) drawBase(D, MD, { g, w, h, cx: px, cz: pz, s, rot, dpr }, { relief: !!MD.relief, places: D.places, trail: D.trail, lanes: D.lanes, buildings: true, trailW: 4.4 });
    else { g.setTransform(1, 0, 0, 1, 0, 0); g.fillStyle = '#EADFC3'; g.fillRect(0, 0, w, h); }
    g.setTransform(1, 0, 0, 1, 0, 0);
    const X = (x, z) => { const dx = x - px, dz = z - pz; return w / 2 + (dx * cr - dz * sr) * s; };
    const Y = (x, z) => { const dx = x - px, dz = z - pz; return h / 2 + (dx * sr + dz * cr) * s; };
    if (opts.loop && opts.loop.length > 1) {   // the Three Parks Loop (R), a dashed white line over the trail
      g.setLineDash([7 * dpr, 6 * dpr]); g.strokeStyle = '#fffaf0'; g.lineWidth = 2 * dpr; g.beginPath();
      opts.loop.forEach((p, i) => i ? g.lineTo(X(p.x, p.z), Y(p.x, p.z)) : g.moveTo(X(p.x, p.z), Y(p.x, p.z))); g.stroke(); g.setLineDash([]);
    }
    if (opts.marks && opts.marks.length) {   // story/: quest goals (gold diamonds, clamped to the rim with the direction) and residents with a quest (silver dots)
      const R = Math.min(w, h) / 2 - 9 * dpr;
      for (const k of opts.marks) {
        let x = X(k.x, k.z) - w / 2, y = Y(k.x, k.z) - h / 2; const d = Math.hypot(x, y), out = d > R; if (out) { x *= R / d; y *= R / d; }
        x += w / 2; y += h / 2; const gold = k.k === 'goal', rr = (gold ? 6.5 : 4.2) * dpr * (out ? 0.8 : 1);
        g.fillStyle = gold ? (k.tracked === false ? '#e2b458' : '#ffcf5a') : '#e9e4d6'; g.strokeStyle = '#3a2412'; g.lineWidth = 1.7 * dpr; g.beginPath();
        if (gold) { g.moveTo(x, y - rr * 1.25); g.lineTo(x + rr, y); g.lineTo(x, y + rr * 1.25); g.lineTo(x - rr, y); g.closePath(); } else g.arc(x, y, rr, 0, TAU);
        g.fill(); g.stroke();
      }
    }
    for (const l of this.lm) {
      const x = X(l.x, l.z), y = Y(l.x, l.z); if (x < -20 || y < -20 || x > w + 20 || y > h + 20) continue;
      g.fillStyle = '#fff6e4'; g.strokeStyle = '#3a2412'; g.lineWidth = 1.6 * dpr; g.beginPath(); g.arc(x, y, 3.6 * dpr, 0, TAU); g.fill(); g.stroke();
    }
    // rider arrow
    const a = heading + rot; g.save(); g.translate(w / 2, h / 2); g.rotate(a); const r = 7.5 * dpr;
    g.fillStyle = '#ffdea3'; g.strokeStyle = '#2a1a0c'; g.lineWidth = 1.7 * dpr; g.beginPath(); g.moveTo(0, -r * 1.3); g.lineTo(r * 0.85, r); g.lineTo(0, r * 0.45); g.lineTo(-r * 0.85, r); g.closePath(); g.fill(); g.stroke(); g.restore();
    // north mark
    const nx = w / 2 + Math.sin(-rot) * (Math.min(w, h) / 2 - 13 * dpr), ny = h / 2 - Math.cos(-rot) * (Math.min(w, h) / 2 - 13 * dpr);
    g.fillStyle = '#5a3a1c'; g.font = `700 ${11 * dpr}px "Source Sans 3", system-ui, sans-serif`; g.textAlign = 'center'; g.fillText('N', nx, ny + 4 * dpr);
    // edge shade so the round frame reads on paper
    const v = g.createRadialGradient(w / 2, h / 2, Math.min(w, h) * 0.34, w / 2, h / 2, Math.min(w, h) * 0.5); v.addColorStop(0, 'rgba(40,24,10,0)'); v.addColorStop(1, 'rgba(40,24,10,.38)');
    g.fillStyle = v; g.fillRect(0, 0, w, h);
    this.last = { s, cx: px, cz: pz, w, h, cr, sr };
  }
}
